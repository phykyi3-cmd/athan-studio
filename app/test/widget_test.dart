import 'package:athan_tts_studio/data/repositories/studio_repository.dart';
import 'package:athan_tts_studio/data/services/byok_direct_tts_service.dart';
import 'package:athan_tts_studio/data/services/local_prefs_service.dart';
import 'package:athan_tts_studio/data/services/pro_backend_api_service.dart';
import 'package:athan_tts_studio/data/services/secure_key_vault_service.dart';
import 'package:athan_tts_studio/domain/models/tts_models.dart';
import 'package:athan_tts_studio/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _InMemoryKeyVault extends SecureKeyVaultService {
  final Map<ApiProviderType, String> _keys = {};
  String? _token;

  @override
  Future<void> saveByokKey(ApiProviderType provider, String apiKey) async {
    if (apiKey.trim().isEmpty) {
      _keys.remove(provider);
    } else {
      _keys[provider] = apiKey.trim();
    }
  }

  @override
  Future<String?> readByokKey(ApiProviderType provider) async => _keys[provider];

  @override
  Future<void> deleteByokKey(ApiProviderType provider) async => _keys.remove(provider);

  @override
  Future<Map<ApiProviderType, bool>> getConfiguredKeyMap() async => {
        ApiProviderType.gemini: _keys.containsKey(ApiProviderType.gemini),
        ApiProviderType.fish: _keys.containsKey(ApiProviderType.fish),
        ApiProviderType.elevenlabs: _keys.containsKey(ApiProviderType.elevenlabs),
      };

  @override
  Future<void> saveBackendToken(String token) async => _token = token;

  @override
  Future<String?> readBackendToken() async => _token;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('SecureKeyVaultService masks sensitive API keys properly', () {
    expect(SecureKeyVaultService.maskKey('AIzaSyD1234567890XYZ'), 'AIza••••••••0XYZ');
    expect(SecureKeyVaultService.maskKey('short'), '••••••••');
    expect(SecureKeyVaultService.maskKey(''), '');
  });

  test('SecureKeyVaultService persists keys across reloads even when SecureStorage throws', () async {
    SharedPreferences.setMockInitialValues({});
    final vault = SecureKeyVaultService();
    await vault.saveByokKey(ApiProviderType.gemini, 'AIzaSyTestPersistKey9988');
    expect(await vault.readByokKey(ApiProviderType.gemini), 'AIzaSyTestPersistKey9988');
    final masked = await vault.getMaskedKeyMap();
    expect(masked[ApiProviderType.gemini], 'AIza••••••••9988');
  });

  test('ByokDirectTtsService zero-key demo mode produces valid WAV bytes and Burmese SRT', () async {
    final service = ByokDirectTtsService();
    final res = await service.synthesize(
      provider: ApiProviderType.demo,
      apiKey: null,
      text: 'မင်္ဂလာပါ ခင်ဗျာ။ ဒါက စမ်းသပ်မှုပါ။',
      voice: VoiceProfile.defaults.first,
      mood: MoodPreset.defaults.first,
    );

    expect(res.mimeType, 'audio/wav');
    expect(res.audioBytes.length, greaterThan(1000));
    expect(String.fromCharCodes(res.audioBytes.sublist(0, 4)), 'RIFF');
    expect(res.srtContent, contains('-->'));
    expect(res.srtContent, contains('မင်္ဂလာပါ'));
  });

  testWidgets('AthanStudioApp renders 3 Burmese tabs without Video Studio', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final repo = StudioRepository(
      keyVault: _InMemoryKeyVault(),
      byokService: ByokDirectTtsService(),
      proService: ProBackendApiService(),
      prefsService: LocalPrefsService(),
    );

    await tester.pumpWidget(AthanStudioApp(repository: repo));
    await tester.pump();

    expect(find.text('အသံ Studio'), findsOneWidget);
    expect(find.text('Free (ကိုယ်ပိုင် Key)'), findsOneWidget);
    expect(find.text('Pro Cloud (မြန်ဆန်)'), findsOneWidget);
    expect(find.text('အသံထုတ်'), findsOneWidget);
    expect(find.text('အသံပွား'), findsOneWidget);
    expect(find.text('အကောင့်/Key'), findsOneWidget);
    expect(find.text('ဗီဒီယို'), findsNothing);

    await tester.tap(find.text('အသံပွား'));
    await tester.pumpAndSettle();
    expect(find.text('ကိုယ်ပိုင်အသံ ပွားယူရန်'), findsOneWidget);
    expect(find.text('Mic ဖြင့် အသံဖမ်းမယ်'), findsOneWidget);
    expect(find.text('အသံရှင်းပြီး စမ်းနားထောင်မယ်'), findsOneWidget);

    await tester.tap(find.text('အကောင့်/Key'));
    await tester.pumpAndSettle();
    expect(find.text('Key သွားယူမယ်'), findsNWidgets(4));
    expect(find.text('Pro Backend Server URL'), findsNothing);
  });
}
