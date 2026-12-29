import 'package:flutter/foundation.dart';

import '../../domain/models/tts_models.dart';
import '../services/byok_direct_tts_service.dart';
import '../services/local_prefs_service.dart';
import '../services/pro_backend_api_service.dart';
import '../services/secure_key_vault_service.dart';

/// Single Source of Truth coordinating:
/// 1) Free BYOK Mode (strictly on-device encrypted keys -> direct HTTPS to provider, zero server cost)
/// 2) Zero-Key Demo Mode (instant Play Store review & first-launch test)
/// 3) Paid Pro Cloud Mode (owner's server-side API keys, Fast-Track Priority Queue, SHA-256 Cache,
///    Voice Cloning, and FFmpeg MP4 Video Rendering)
class StudioRepository extends ChangeNotifier {
  StudioRepository({
    required this._keyVault,
    required this._byokService,
    required this._proService,
    required this._prefsService,
  });

  final SecureKeyVaultService _keyVault;
  final ByokDirectTtsService _byokService;
  final ProBackendApiService _proService;
  final LocalPrefsService _prefsService;

  UserAccount _account = UserAccount.offlineGuest();
  UserAccount get account => _account;

  String _backendUrl = 'http://localhost:8799';
  String get backendUrl => _backendUrl;

  String? _backendToken;
  bool get isBackendConnected => _backendToken != null && !_account.isOfflineFallback;

  Map<ApiProviderType, bool> _configuredByokKeys = const {
    ApiProviderType.openrouter: false,
    ApiProviderType.gemini: false,
    ApiProviderType.fish: false,
    ApiProviderType.elevenlabs: false,
  };
  Map<ApiProviderType, bool> get configuredByokKeys => _configuredByokKeys;
  bool get hasAnyByokKey => _configuredByokKeys.values.any((v) => v);

  Map<ApiProviderType, String> _maskedByokKeys = const {};
  Map<ApiProviderType, String> get maskedByokKeys => _maskedByokKeys;

  int _todayByokChars = 0;
  int get todayByokChars => _todayByokChars;

  List<ClonedVoice> _clonedVoices = const [];
  List<ClonedVoice> get clonedVoices => _clonedVoices;

  final List<GeneratedClip> _history = [];
  List<GeneratedClip> get history => List.unmodifiable(_history);

  List<VoiceProfile> get allVoices => [
        ..._clonedVoices.map((c) => c.toVoiceProfile()),
        ...VoiceProfile.defaults,
      ];

  Future<void> initialize() async {
    _backendUrl = await _prefsService.getBackendUrl();
    _configuredByokKeys = await _keyVault.getConfiguredKeyMap();
    _maskedByokKeys = await _keyVault.getMaskedKeyMap();
    _todayByokChars = await _prefsService.getTodayByokChars();
    _backendToken = await _keyVault.readBackendToken();
    notifyListeners();

    await connectBackend();
  }

  Future<bool> connectBackend({String? customUrl}) async {
    if (customUrl != null && customUrl.trim().isNotEmpty) {
      await _prefsService.setBackendUrl(customUrl);
      _backendUrl = await _prefsService.getBackendUrl();
    }

    try {
      final deviceId = await _prefsService.getOrCreateDeviceId();
      final displayName = await _prefsService.getDisplayName();
      final session = await _proService.initSession(
        baseUrl: _backendUrl,
        deviceId: deviceId,
        displayName: displayName,
      );
      _backendToken = session.token;
      await _keyVault.saveBackendToken(session.token);
      _account = session.user;
      _clonedVoices = session.clonedVoices;
      notifyListeners();
      return true;
    } catch (_) {
      _account = UserAccount.offlineGuest();
      notifyListeners();
      return false;
    }
  }

  Future<void> refreshAccount() async {
    if (_backendToken == null) {
      await connectBackend();
      return;
    }
    try {
      final data = await _proService.fetchAccount(
        baseUrl: _backendUrl,
        token: _backendToken!,
      );
      _account = data.user;
      _clonedVoices = data.clonedVoices;
      notifyListeners();
    } catch (_) {
      // Keep last known state gracefully
    }
  }

  Future<void> saveByokKey(ApiProviderType provider, String apiKey) async {
    await _keyVault.saveByokKey(provider, apiKey);
    _configuredByokKeys = await _keyVault.getConfiguredKeyMap();
    _maskedByokKeys = await _keyVault.getMaskedKeyMap();
    notifyListeners();
  }

  Future<String?> readByokKey(ApiProviderType provider) {
    return _keyVault.readByokKey(provider);
  }

  Future<void> deleteByokKey(ApiProviderType provider) async {
    await _keyVault.deleteByokKey(provider);
    _configuredByokKeys = await _keyVault.getConfiguredKeyMap();
    _maskedByokKeys = await _keyVault.getMaskedKeyMap();
    notifyListeners();
  }

  Future<String> testByokKey(ApiProviderType provider, String key) {
    return _byokService.testApiKey(provider, key);
  }

  Future<String> redeemTopupCode(String code) async {
    if (_backendToken == null) {
      final ok = await connectBackend();
      if (!ok || _backendToken == null) {
        throw Exception('Pro Backend Server နှင့် မချိတ်ဆက်နိုင်သေးပါ။');
      }
    }
    final res = await _proService.redeemTopupCode(
      baseUrl: _backendUrl,
      token: _backendToken!,
      code: code,
    );
    _account = res.user;
    notifyListeners();
    return res.message;
  }

  Future<GeneratedClip> generateSpeech({
    required StudioMode mode,
    required String text,
    required VoiceProfile voice,
    required MoodPreset mood,
    ApiProviderType? byokProviderOverride,
    void Function(QueueProgress progress)? onQueueUpdate,
  }) async {
    if (mode == StudioMode.freeByok && !voice.isCloned) {
      var targetProvider = byokProviderOverride ?? voice.provider;
      // Nara AI (YeeNyunn/nara-mini-v1) runs directly on our backend at $0 API cost — no user key needed!
      var savedKey = (targetProvider == ApiProviderType.demo ||
              targetProvider == ApiProviderType.nara)
          ? null
          : await _keyVault.readByokKey(targetProvider);

      // If no direct provider key is saved, automatically use user's all-in-one OpenRouter BYOK key!
      if ((savedKey == null || savedKey.isEmpty) &&
          targetProvider != ApiProviderType.demo &&
          targetProvider != ApiProviderType.nara) {
        final orKey = await _keyVault.readByokKey(ApiProviderType.openrouter);
        if (orKey != null && orKey.isNotEmpty) {
          targetProvider = ApiProviderType.openrouter;
          savedKey = orKey;
        }
      }

      // If user has their own BYOK key, call provider DIRECTLY from phone (zero server hop!)
      if (savedKey != null && savedKey.isNotEmpty) {
        final res = await _byokService.synthesize(
          provider: targetProvider,
          apiKey: savedKey,
          text: text,
          voice: voice,
          mood: mood,
        );
        _todayByokChars = await _prefsService.recordByokChars(text.trim().length);

        final clip = GeneratedClip(
          id: 'byok_${DateTime.now().millisecondsSinceEpoch}',
          text: text.trim(),
          voiceName: '${voice.name} (BYOK)',
          moodLabel: mood.labelMm,
          provider: targetProvider,
          mode: StudioMode.freeByok,
          mimeType: res.mimeType,
          durationSec: res.durationSec,
          createdAt: DateTime.now(),
          srtContent: res.srtContent,
          audioBytes: res.audioBytes,
        );

        _history.insert(0, clip);
        notifyListeners();
        return clip;
      }

      // No BYOK key yet: use server's FREE daily quota (Real Burmese Neural Voice!) if online
      if (_backendToken == null) {
        await connectBackend();
      }
      if (_backendToken != null && !_account.isOfflineFallback) {
        final freeCloudRes = await _proService.synthesizeQueued(
          baseUrl: _backendUrl,
          token: _backendToken!,
          text: text.trim(),
          voice: voice,
          mood: mood,
          useProTier: false,
          onQueueUpdate: onQueueUpdate,
        );
        _account = freeCloudRes.updatedUser;
        _history.insert(0, freeCloudRes.clip);
        notifyListeners();
        return freeCloudRes.clip;
      }

      // Completely offline fallback -> zero-key local Demo Preview WAV
      final res = await _byokService.synthesize(
        provider: ApiProviderType.demo,
        apiKey: null,
        text: text,
        voice: voice,
        mood: mood,
      );

      final clip = GeneratedClip(
        id: 'demo_${DateTime.now().millisecondsSinceEpoch}',
        text: text.trim(),
        voiceName: '${voice.name} (Offline Demo)',
        moodLabel: mood.labelMm,
        provider: ApiProviderType.demo,
        mode: StudioMode.freeByok,
        mimeType: res.mimeType,
        durationSec: res.durationSec,
        createdAt: DateTime.now(),
        srtContent: res.srtContent,
        audioBytes: res.audioBytes,
      );

      _history.insert(0, clip);
      notifyListeners();
      return clip;
    }

    // Paid / Pro Cloud Mode -> Fast-Track Priority Queue + SHA-256 Cache on owner's server
    if (_backendToken == null) {
      final ok = await connectBackend();
      if (!ok || _backendToken == null) {
        throw Exception(
          'Pro Cloud Server ($_backendUrl) နှင့် မချိတ်ဆက်နိုင်ပါ။ '
          'Account Tab တွင် Server URL စစ်ဆေးပါ သို့မဟုတ် Free (BYOK) Mode သို့ ပြောင်းသုံးပါ။',
        );
      }
    }

    final optionalByokKey = (voice.provider == ApiProviderType.openrouter ||
            voice.provider == ApiProviderType.fish ||
            voice.provider == ApiProviderType.elevenlabs ||
            voice.provider == ApiProviderType.gemini)
        ? await _keyVault.readByokKey(voice.provider)
        : null;

    final proRes = await _proService.synthesizeQueued(
      baseUrl: _backendUrl,
      token: _backendToken!,
      text: text.trim(),
      voice: voice,
      mood: mood,
      useProTier: _account.isPro || _account.proCredits >= text.trim().length,
      transientByokKey: optionalByokKey,
      onQueueUpdate: onQueueUpdate,
    );

    _account = proRes.updatedUser;
    _history.insert(0, proRes.clip);
    notifyListeners();
    return proRes.clip;
  }

  Future<CleanedSamplePreview> cleanVoiceSample({
    required Uint8List sampleBytes,
    required String sampleFilename,
    required String strength,
  }) async {
    if (_backendToken == null) {
      final ok = await connectBackend();
      if (!ok || _backendToken == null) {
        throw Exception('အသံရှင်းလင်းရေး Filter သုံးရန် Server နှင့် ချိတ်ဆက်ထားရန် လိုအပ်ပါသည်။');
      }
    }
    return _proService.cleanVoiceSample(
      baseUrl: _backendUrl,
      token: _backendToken!,
      sampleBytes: sampleBytes,
      sampleFilename: sampleFilename,
      strength: strength,
    );
  }

  Future<ClonedVoice> createClonedVoice({
    required String name,
    required ApiProviderType provider,
    Uint8List? sampleBytes,
    String? sampleFilename,
    Uint8List? consentBytes,
    String? consentFilename,
    String? cleanedSampleId,
    String refText = '',
    bool applyFilter = true,
    String filterStrength = 'studio',
  }) async {
    if (_backendToken == null) {
      final ok = await connectBackend();
      if (!ok || _backendToken == null) {
        throw Exception('Voice Clone ပြုလုပ်ရန် Pro Cloud Server နှင့် ချိတ်ဆက်ထားရန် လိုအပ်ပါသည်။');
      }
    }

    final optionalByokKey = (provider == ApiProviderType.gemini ||
            provider == ApiProviderType.openrouter ||
            provider == ApiProviderType.fish ||
            provider == ApiProviderType.elevenlabs)
        ? await _keyVault.readByokKey(provider)
        : null;

    final res = await _proService.uploadVoiceClone(
      baseUrl: _backendUrl,
      token: _backendToken!,
      name: name,
      provider: provider,
      sampleBytes: sampleBytes,
      sampleFilename: sampleFilename,
      consentBytes: consentBytes,
      consentFilename: consentFilename,
      cleanedSampleId: cleanedSampleId,
      refText: refText,
      applyFilter: applyFilter,
      filterStrength: filterStrength,
      transientByokKey: optionalByokKey,
    );
    _account = res.user;
    _clonedVoices = [res.voice, ..._clonedVoices];
    notifyListeners();
    return res.voice;
  }

  Future<void> deleteClonedVoice(String voiceId) async {
    if (_backendToken == null) return;
    await _proService.deleteClonedVoice(
      baseUrl: _backendUrl,
      token: _backendToken!,
      voiceId: voiceId,
    );
    _clonedVoices = _clonedVoices.where((v) => v.id != voiceId).toList();
    notifyListeners();
  }
}
