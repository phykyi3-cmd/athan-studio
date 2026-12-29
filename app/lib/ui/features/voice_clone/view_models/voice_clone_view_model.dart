import 'package:flutter/foundation.dart';

import '../../../../data/repositories/studio_repository.dart';
import '../../../../domain/models/tts_models.dart';

class VoiceCloneViewModel extends ChangeNotifier {
  VoiceCloneViewModel({required StudioRepository repository}) : _repo = repository {
    _repo.addListener(_onRepoChanged);
  }

  final StudioRepository _repo;

  ApiProviderType _provider = ApiProviderType.gemini;
  ApiProviderType get provider => _provider;

  Uint8List? _sampleBytes;
  Uint8List? get sampleBytes => _sampleBytes;

  String? _sampleFileName;
  String? get sampleFileName => _sampleFileName;
  bool get hasSample => _sampleBytes != null && _sampleBytes!.isNotEmpty;

  Uint8List? _consentBytes;
  Uint8List? get consentBytes => _consentBytes;

  String? _consentFileName;
  String? get consentFileName => _consentFileName;
  bool get hasConsent => _consentBytes != null && _consentBytes!.isNotEmpty;

  String _filterStrength = 'studio';
  String get filterStrength => _filterStrength;

  bool _autoApplyFilter = true;
  bool get autoApplyFilter => _autoApplyFilter;

  bool _isCleaning = false;
  bool get isCleaning => _isCleaning;

  CleanedSamplePreview? _cleanedPreview;
  CleanedSamplePreview? get cleanedPreview => _cleanedPreview;

  bool _isUploading = false;
  bool get isUploading => _isUploading;

  bool _isSavingKey = false;
  bool get isSavingKey => _isSavingKey;

  String? _keyFeedback;
  String? get keyFeedback => _keyFeedback;
  bool _keyFeedbackIsError = false;
  bool get keyFeedbackIsError => _keyFeedbackIsError;

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  String? _successMessage;
  String? get successMessage => _successMessage;

  List<ClonedVoice> get clonedVoices => _repo.clonedVoices;
  UserAccount get account => _repo.account;
  bool get isBackendConnected => _repo.isBackendConnected;
  bool hasProviderKey(ApiProviderType p) => _repo.configuredByokKeys[p] == true;
  String? maskedProviderKey(ApiProviderType p) => _repo.maskedByokKeys[p];

  void _onRepoChanged() => notifyListeners();

  void setProvider(ApiProviderType p) {
    _provider = p;
    _keyFeedback = null;
    _errorMessage = null;
    notifyListeners();
  }

  Future<bool> saveAndTestProviderKey(ApiProviderType provider, String rawKey) async {
    final clean = rawKey.trim();
    if (clean.isEmpty) {
      _keyFeedback = '${provider.title} API Key ကို Copy ကူးပြီး ထည့်ပေးပါ။';
      _keyFeedbackIsError = true;
      notifyListeners();
      return false;
    }

    _isSavingKey = true;
    _keyFeedback = null;
    notifyListeners();
    try {
      await _repo.saveByokKey(provider, clean);
      final msg = await _repo.testByokKey(provider, clean);
      _keyFeedback = '✓ $msg';
      _keyFeedbackIsError = false;
      return true;
    } catch (e) {
      // Key is still saved locally if user wants to retry, but report exact verify status!
      _keyFeedback = e.toString().replaceFirst('Exception: ', '');
      _keyFeedbackIsError = true;
      return false;
    } finally {
      _isSavingKey = false;
      notifyListeners();
    }
  }

  void setFilterStrength(String strength) {
    _filterStrength = strength;
    _cleanedPreview = null;
    notifyListeners();
  }

  void setAutoApplyFilter(bool val) {
    _autoApplyFilter = val;
    notifyListeners();
  }

  void setSampleFile(Uint8List bytes, String filename) {
    _sampleBytes = bytes;
    _sampleFileName = filename;
    _cleanedPreview = null;
    _errorMessage = null;
    _successMessage = null;
    notifyListeners();
  }

  void setConsentFile(Uint8List bytes, String filename) {
    _consentBytes = bytes;
    _consentFileName = filename;
    _errorMessage = null;
    _successMessage = null;
    notifyListeners();
  }

  void setError(String message) {
    _errorMessage = message;
    notifyListeners();
  }

  Future<CleanedSamplePreview?> runNoiseFilter() async {
    if (!hasSample) {
      _errorMessage = 'အရင်ဆုံး Mic ဖြင့် အသံဖမ်းပါ သို့မဟုတ် အသံဖိုင် တင်ပေးပါ။';
      notifyListeners();
      return null;
    }

    _isCleaning = true;
    _errorMessage = null;
    _successMessage = null;
    notifyListeners();

    try {
      final preview = await _repo.cleanVoiceSample(
        sampleBytes: _sampleBytes!,
        sampleFilename: _sampleFileName ?? 'recording.wav',
        strength: _filterStrength,
      );
      _cleanedPreview = preview;
      _successMessage =
          '✨ Studio Noise Filter ရှင်းပြီးပါပြီ (${preview.durationSec.toStringAsFixed(1)}s) — နားထောင်စစ်ဆေးပြီး Voice Clone လုပ်နိုင်ပါပြီ!';
      return preview;
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      return null;
    } finally {
      _isCleaning = false;
      notifyListeners();
    }
  }

  Future<ClonedVoice?> submitClone(String name, {String refText = ''}) async {
    if (name.trim().isEmpty) {
      _errorMessage = 'ပွားယူမည့် အသံအမည် ထည့်ပေးပါ။';
      notifyListeners();
      return null;
    }
    if (!hasSample && _cleanedPreview == null) {
      _errorMessage = 'Mic ဖြင့် အသံဖမ်းပါ သို့မဟုတ် ၁၀–၃၀ စက္ကန့် အသံဖိုင် ရွေးချယ်ပေးပါ။';
      notifyListeners();
      return null;
    }
    if (_provider == ApiProviderType.gemini && !hasConsent) {
      _errorMessage =
          'Gemini 3.8 Native Burmese Clone အတွက် အောက်က ခွင့်ပြုချက်အသံ (Consent Audio — 5s) ကိုပါ Mic ဖြင့် ဖမ်းပေးပါ။';
      notifyListeners();
      return null;
    }

    _isUploading = true;
    _errorMessage = null;
    _successMessage = null;
    notifyListeners();

    try {
      final voice = await _repo.createClonedVoice(
        name: name.trim(),
        provider: _provider,
        sampleBytes: _cleanedPreview == null ? _sampleBytes : null,
        sampleFilename: _sampleFileName ?? 'sample.wav',
        consentBytes: _provider == ApiProviderType.gemini ? _consentBytes : null,
        consentFilename: _consentFileName,
        cleanedSampleId: _cleanedPreview?.cleanedSampleId,
        refText: refText.trim(),
        applyFilter: _autoApplyFilter,
        filterStrength: _filterStrength,
      );
      _successMessage = voice.status == 'ready_gemini_native'
          ? '✓ "${voice.name}" ကို Gemini 3.8 Native Burmese Voice Clone ဖြင့် သိမ်းပြီးပါပြီ! အောက်က "သုံးမယ်" ကို နှိပ်ပြီး မြန်မာလို ပီပီသသ စမ်းနိုင်ပါပြီ။'
          : (voice.status == 'ready_fish_inline' || voice.status == 'ready_openrouter_clone')
              ? '✓ "${voice.name}" ကို Zero-Shot Voice Clone (Free Tier Compatible) ဖြင့် သိမ်းပြီးပါပြီ! အောက်က "သုံးမယ်" ကို နှိပ်ပြီး စမ်းနိုင်ပါပြီ။'
              : '✓ "${voice.name}" ကို အောင်မြင်စွာ Voice Clone လုပ်ပြီးပါပြီ! အောက်က "သုံးမယ်" ကို နှိပ်ပြီး စမ်းနိုင်ပါပြီ။';
      _sampleBytes = null;
      _sampleFileName = null;
      _consentBytes = null;
      _consentFileName = null;
      _cleanedPreview = null;
      return voice;
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      return null;
    } finally {
      _isUploading = false;
      notifyListeners();
    }
  }

  Future<void> deleteVoice(String voiceId) async {
    try {
      await _repo.deleteClonedVoice(voiceId);
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _repo.removeListener(_onRepoChanged);
    super.dispose();
  }
}
