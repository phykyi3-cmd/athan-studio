import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/models/tts_models.dart';

/// Stores user-provided BYOK API keys STRICTLY on-device.
/// - On Android / iOS / HTTPS Web: uses hardware-backed Android Keystore / WebCrypto via
///   [FlutterSecureStorage].
/// - On plain-HTTP LAN Web testing (e.g. http://192.168.x.x:8799 where browsers disable
///   WebCrypto `isSecureContext`): falls back cleanly to browser-local [SharedPreferences]
///   so keys persist reliably across reloads and app rebuilds.
/// Keys stored here are NEVER transmitted to the Athan Studio backend server.
class SecureKeyVaultService {
  SecureKeyVaultService({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(),
            );

  final FlutterSecureStorage _storage;

  static const _prefix = 'athan_byok_key_';
  static const _fallbackPrefix = 'athan_local_vault_';
  static const _authTokenKey = 'athan_backend_auth_token';

  String _keyName(ApiProviderType provider) => '$_prefix${provider.id}';

  Future<void> _writeRaw(String key, String value) async {
    var wrotePrimary = false;
    try {
      await _storage.write(key: key, value: value);
      wrotePrimary = true;
    } catch (_) {
      // Fallback below (e.g., plain HTTP LAN Web where WebCrypto is unavailable)
    }
    // On Web, also mirror to SharedPreferences (localStorage) so keys survive
    // mobile browser WebCrypto resets across reloads/rebuilds.
    // On native Android/iOS, keep keys strictly inside hardware Keystore/Keychain.
    if (kIsWeb || !wrotePrimary) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('$_fallbackPrefix$key', value);
      } catch (_) {
        // ignore
      }
    }
  }

  Future<String?> _readRaw(String key) async {
    try {
      final val = await _storage.read(key: key);
      if (val != null && val.trim().isNotEmpty) return val.trim();
    } catch (_) {
      // Fall through to browser-local persistent fallback on non-HTTPS LAN Web
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final fallback = prefs.getString('$_fallbackPrefix$key');
      if (fallback != null && fallback.trim().isNotEmpty) return fallback.trim();
    } catch (_) {
      // ignore
    }
    return null;
  }

  Future<void> _deleteRaw(String key) async {
    try {
      await _storage.delete(key: key);
    } catch (_) {
      // ignore
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('$_fallbackPrefix$key');
    } catch (_) {
      // ignore
    }
  }

  Future<void> saveByokKey(ApiProviderType provider, String apiKey) async {
    final clean = apiKey.trim();
    if (clean.isEmpty) {
      await deleteByokKey(provider);
      return;
    }
    await _writeRaw(_keyName(provider), clean);
  }

  Future<String?> readByokKey(ApiProviderType provider) {
    return _readRaw(_keyName(provider));
  }

  Future<void> deleteByokKey(ApiProviderType provider) {
    return _deleteRaw(_keyName(provider));
  }

  Future<void> clearAllByokKeys() async {
    for (final provider in ApiProviderType.values) {
      if (provider != ApiProviderType.demo && provider != ApiProviderType.localF5) {
        await deleteByokKey(provider);
      }
    }
  }

  Future<Map<ApiProviderType, bool>> getConfiguredKeyMap() async {
    final result = <ApiProviderType, bool>{};
    for (final provider in [
      ApiProviderType.openrouter,
      ApiProviderType.gemini,
      ApiProviderType.fish,
      ApiProviderType.elevenlabs,
    ]) {
      final k = await readByokKey(provider);
      result[provider] = k != null && k.isNotEmpty;
    }
    return result;
  }

  Future<Map<ApiProviderType, String>> getMaskedKeyMap() async {
    final result = <ApiProviderType, String>{};
    for (final provider in [
      ApiProviderType.openrouter,
      ApiProviderType.gemini,
      ApiProviderType.fish,
      ApiProviderType.elevenlabs,
    ]) {
      final k = await readByokKey(provider);
      if (k != null && k.isNotEmpty) {
        result[provider] = maskKey(k);
      }
    }
    return result;
  }

  Future<void> saveBackendToken(String token) async {
    await _writeRaw(_authTokenKey, token);
  }

  Future<String?> readBackendToken() {
    return _readRaw(_authTokenKey);
  }

  static String maskKey(String? raw) {
    if (raw == null || raw.isEmpty) return '';
    if (raw.length <= 8) return '••••••••';
    return '${raw.substring(0, 4)}••••••••${raw.substring(raw.length - 4)}';
  }
}
