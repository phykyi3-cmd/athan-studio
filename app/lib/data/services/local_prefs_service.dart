import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class LocalPrefsService {
  static const _kDeviceId = 'athan_device_id';
  static const _kBackendUrl = 'athan_backend_url';
  static const _kDailyByokChars = 'athan_daily_byok_chars';
  static const _kDailyByokDate = 'athan_daily_byok_date';
  static const _kDisplayName = 'athan_display_name';

  static const _compileTimeBackendUrl = String.fromEnvironment(
    'ATHAN_BACKEND_URL',
    defaultValue: '',
  );

  String get defaultBackendUrl {
    if (kIsWeb) {
      final origin = Uri.base.origin;
      if (origin.startsWith('http://') || origin.startsWith('https://')) {
        return origin;
      }
      return 'http://localhost:8799';
    }
    if (_compileTimeBackendUrl.trim().isNotEmpty) {
      return _compileTimeBackendUrl.trim().replaceAll(RegExp(r'/+$'), '');
    }
    if (defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:8799';
    }
    return 'http://localhost:8799';
  }

  Future<String> getOrCreateDeviceId() async {
    final prefs = await SharedPreferences.getInstance();
    var id = prefs.getString(_kDeviceId);
    if (id == null || id.isEmpty) {
      final rng = Random.secure();
      final hex = List.generate(12, (_) => rng.nextInt(16).toRadixString(16)).join();
      id = 'athan_android_$hex';
      await prefs.setString(_kDeviceId, id);
    }
    return id;
  }

  Future<String> getBackendUrl() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_kBackendUrl);
    if (kIsWeb && saved != null) {
      final currentHost = Uri.base.host;
      final isPublicOrLan = currentHost.isNotEmpty &&
          currentHost != 'localhost' &&
          currentHost != '127.0.0.1';
      if (isPublicOrLan &&
          (saved.contains('localhost') || saved.contains('127.0.0.1'))) {
        return defaultBackendUrl;
      }
    }
    if (saved == null || saved.trim().isEmpty) return defaultBackendUrl;
    return saved.trim().replaceAll(RegExp(r'/+$'), '');
  }

  Future<void> setBackendUrl(String url) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kBackendUrl, url.trim().replaceAll(RegExp(r'/+$'), ''));
  }

  Future<String> getDisplayName() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_kDisplayName) ?? 'Myanmar Creator';
  }

  Future<void> setDisplayName(String name) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kDisplayName, name.trim());
  }

  Future<int> getTodayByokChars() async {
    final prefs = await SharedPreferences.getInstance();
    final today = DateTime.now().toIso8601String().substring(0, 10);
    if (prefs.getString(_kDailyByokDate) != today) {
      await prefs.setString(_kDailyByokDate, today);
      await prefs.setInt(_kDailyByokChars, 0);
      return 0;
    }
    return prefs.getInt(_kDailyByokChars) ?? 0;
  }

  Future<int> recordByokChars(int addedChars) async {
    final prefs = await SharedPreferences.getInstance();
    final current = await getTodayByokChars();
    final updated = current + addedChars;
    await prefs.setInt(_kDailyByokChars, updated);
    return updated;
  }
}
