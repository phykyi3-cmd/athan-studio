import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../domain/models/tts_models.dart';

class ByokSynthesisResult {
  const ByokSynthesisResult({
    required this.audioBytes,
    required this.mimeType,
    required this.durationSec,
    required this.srtContent,
    required this.provider,
  });

  final Uint8List audioBytes;
  final String mimeType;
  final double durationSec;
  final String srtContent;
  final ApiProviderType provider;
}

/// Calls AI providers DIRECTLY from the user's phone over HTTPS using the user's
/// own encrypted BYOK API key. Never routes BYOK keys through Athan Studio servers.
class ByokDirectTtsService {
  ByokDirectTtsService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  Future<ByokSynthesisResult> synthesize({
    required ApiProviderType provider,
    required String? apiKey,
    required String text,
    required VoiceProfile voice,
    required MoodPreset mood,
  }) async {
    final cleanText = text.trim();
    if (cleanText.isEmpty) {
      throw Exception('အသံပြောင်းမည့် စာသား ထည့်ပေးပါ။');
    }

    if (provider == ApiProviderType.demo || apiKey == null || apiKey.trim().isEmpty) {
      return _generateDemoPreview(cleanText);
    }

    switch (provider) {
      case ApiProviderType.openrouter:
        return _synthesizeOpenRouter(
          apiKey: apiKey.trim(),
          text: cleanText,
          voiceId: voice.id,
          mood: mood,
        );
      case ApiProviderType.gemini:
        return _synthesizeGemini(
          apiKey: apiKey.trim(),
          text: cleanText,
          voiceId: voice.id,
          mood: mood,
        );
      case ApiProviderType.fish:
        return _synthesizeFishAudio(
          apiKey: apiKey.trim(),
          text: cleanText,
          voiceId: voice.id,
        );
      case ApiProviderType.elevenlabs:
        return _synthesizeElevenLabs(
          apiKey: apiKey.trim(),
          text: cleanText,
          voiceId: voice.id,
        );
      case ApiProviderType.nara:
      case ApiProviderType.localF5:
      case ApiProviderType.demo:
        return _generateDemoPreview(cleanText);
    }
  }

  Future<String> testApiKey(ApiProviderType provider, String apiKey) async {
    final key = apiKey.trim();
    if (key.isEmpty) {
      throw Exception('API Key အရင်ထည့်ပေးပါ။');
    }

    switch (provider) {
      case ApiProviderType.openrouter:
        final res = await _client.get(
          Uri.parse('https://openrouter.ai/api/v1/key'),
          headers: {'Authorization': 'Bearer $key'},
        );
        if (res.statusCode == 200) {
          return 'OpenRouter API Key မှန်ကန်ပြီး Gemini / ElevenLabs / Fish TTS အကုန် သုံးနိုင်ပါပြီ။';
        }
        throw Exception('OpenRouter Key စစ်ဆေးမှု မအောင်မြင်ပါ (HTTP ${res.statusCode})');

      case ApiProviderType.gemini:
        final res = await _client.get(
          Uri.parse('https://generativelanguage.googleapis.com/v1beta/models'),
          headers: {'x-goog-api-key': key},
        );
        if (res.statusCode == 200) {
          return 'Gemini API Key မှန်ကန်ပြီး ချိတ်ဆက်နိုင်ပါပြီ။';
        }
        throw Exception('Gemini Key စစ်ဆေးမှု မအောင်မြင်ပါ (HTTP ${res.statusCode})');

      case ApiProviderType.fish:
        final res = await _client.get(
          Uri.parse('https://api.fish.audio/wallet/self/api-credit'),
          headers: {'Authorization': 'Bearer $key'},
        );
        if (res.statusCode == 200) {
          return 'Fish Audio API Key မှန်ကန်ပြီး ချိတ်ဆက်နိုင်ပါပြီ။';
        }
        // Scoped Fish Audio keys (e.g. tts:write only) return 403 on wallet check while being 100% valid for TTS & Inline Clone!
        if (res.statusCode == 403 && res.body.contains('api_key_scope_forbidden')) {
          return 'Fish Audio API Key (TTS Scoped) မှန်ကန်ပါပြီ — Zero-Shot Voice Clone & TTS တန်းသုံးနိုင်ပါပြီ။';
        }
        throw Exception('Fish Audio Key စစ်ဆေးမှု မအောင်မြင်ပါ (HTTP ${res.statusCode})');

      case ApiProviderType.elevenlabs:
        final res = await _client.get(
          Uri.parse('https://api.elevenlabs.io/v1/user'),
          headers: {'xi-api-key': key},
        );
        if (res.statusCode == 200) {
          return 'ElevenLabs API Key မှန်ကန်ပြီး ချိတ်ဆက်နိုင်ပါပြီ။';
        }
        throw Exception('ElevenLabs Key စစ်ဆေးမှု မအောင်မြင်ပါ (HTTP ${res.statusCode})');

      case ApiProviderType.nara:
      case ApiProviderType.localF5:
      case ApiProviderType.demo:
        return 'Demo Preview အဆင်သင့် ဖြစ်ပါပြီ။';
    }
  }

  Future<ByokSynthesisResult> _synthesizeOpenRouter({
    required String apiKey,
    required String text,
    required String voiceId,
    required MoodPreset mood,
  }) async {
    const geminiVoices = {'Puck', 'Aoede', 'Charon', 'Kore', 'Fenrir'};
    final candidates = <Map<String, dynamic>>[
      if (geminiVoices.contains(voiceId))
        {
          'model': 'google/gemini-3.8-flash-tts',
          'voice': voiceId,
          'instructions': mood.stylePrompt,
          'response_format': 'wav',
          'mime': 'audio/wav',
        },
      {
        'model': 'fish-audio/s3-pro',
        'response_format': 'mp3',
        'mime': 'audio/mpeg',
      },
      {
        'model': 'fish-audio/s3-pro:free',
        'response_format': 'mp3',
        'mime': 'audio/mpeg',
      },
      {
        'model': 'fish-audio/s2.1-pro-free:free',
        'response_format': 'mp3',
        'mime': 'audio/mpeg',
      },
    ];

    Object? lastError;
    for (final c in candidates) {
      final body = <String, dynamic>{
        'model': c['model'],
        'input': text,
        'response_format': c['response_format'],
      };
      if (c['voice'] != null) body['voice'] = c['voice'];
      if (c['instructions'] != null) body['instructions'] = c['instructions'];

      final res = await _client.post(
        Uri.parse('https://openrouter.ai/api/v1/audio/speech'),
        headers: {
          'Authorization': 'Bearer $apiKey',
          'Content-Type': 'application/json',
          'X-Title': 'Athan Studio Myanmar TTS',
        },
        body: jsonEncode(body),
      );

      if (res.statusCode == 200) {
        final estDur = _estimateDurationSec(text);
        final contentType = (res.headers['content-type'] ?? c['mime'] as String).split(';').first.trim();
        return ByokSynthesisResult(
          audioBytes: res.bodyBytes,
          mimeType: contentType.startsWith('audio/') ? contentType : c['mime'] as String,
          durationSec: estDur,
          srtContent: buildBurmeseSrt(text, estDur),
          provider: ApiProviderType.openrouter,
        );
      }

      lastError = Exception('OpenRouter (${c['model']}) HTTP ${res.statusCode}: ${_shortBody(res.body)}');
      if (res.statusCode == 401) break;
      if (![400, 402, 403, 404, 429, 500, 502, 503].contains(res.statusCode)) break;
    }

    throw lastError ?? Exception('OpenRouter TTS မအောင်မြင်ပါ။');
  }

  Future<ByokSynthesisResult> _synthesizeGemini({
    required String apiKey,
    required String text,
    required String voiceId,
    required MoodPreset mood,
  }) async {
    const models = ['gemini-3.8-flash-tts', 'gemini-3.8-flash-lite-tts'];
    Object? lastError;

    for (final model in models) {
      final payload = {
        'model': model,
        'input': [
          {
            'type': 'user_input',
            'content': [
              {
                'type': 'text',
                'text': text.replaceAll(RegExp(r'\[pause\]', caseSensitive: false), '...'),
                'annotations': [
                  {
                    'type': 'speech_metadata',
                    'style': mood.stylePrompt,
                  },
                ],
              },
            ],
          },
        ],
        'response_format': {'type': 'audio'},
        'generation_config': {
          'speech_config': [
            {'voice': voiceId.isEmpty ? 'Puck' : voiceId},
          ],
        },
      };

      final res = await _client.post(
        Uri.parse('https://generativelanguage.googleapis.com/v1beta/interactions'),
        headers: {
          'Content-Type': 'application/json',
          'x-goog-api-key': apiKey,
        },
        body: jsonEncode(payload),
      );

      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body) as Map<String, dynamic>;
        final b64 = _extractGeminiAudioBase64(decoded);
        if (b64 == null) {
          throw Exception('Gemini API မှ အသံဖိုင် ပြန်မရပါ။');
        }
        final bytes = base64Decode(b64);
        final estDur = _estimateDurationSec(text);
        return ByokSynthesisResult(
          audioBytes: bytes,
          mimeType: 'audio/wav',
          durationSec: estDur,
          srtContent: buildBurmeseSrt(text, estDur),
          provider: ApiProviderType.gemini,
        );
      }

      lastError = Exception('Gemini HTTP ${res.statusCode}: ${_shortBody(res.body)}');
      if (![429, 500, 503, 504].contains(res.statusCode)) break;
    }

    throw lastError ?? Exception('Gemini TTS မအောင်မြင်ပါ။');
  }

  Future<ByokSynthesisResult> _synthesizeFishAudio({
    required String apiKey,
    required String text,
    required String voiceId,
  }) async {
    final body = <String, dynamic>{
      'text': text,
      'format': 'mp3',
      'mp3_bitrate': 128,
      'latency': 'balanced',
    };
    if (voiceId.isNotEmpty && voiceId != 'fish-default' && !voiceId.startsWith('Puck')) {
      body['reference_id'] = voiceId;
    }

    // Try paid s3-pro first; automatically fall back to $0 free tier models if wallet balance is 0!
    const models = ['s3-pro', 's3-pro-free', 's2.1-pro-free'];
    Object? lastError;

    for (final model in models) {
      final res = await _client.post(
        Uri.parse('https://api.fish.audio/v1/tts'),
        headers: {
          'Authorization': 'Bearer $apiKey',
          'Content-Type': 'application/json',
          'model': model,
        },
        body: jsonEncode(body),
      );

      if (res.statusCode == 200) {
        final estDur = _estimateDurationSec(text);
        return ByokSynthesisResult(
          audioBytes: res.bodyBytes,
          mimeType: 'audio/mpeg',
          durationSec: estDur,
          srtContent: buildBurmeseSrt(text, estDur),
          provider: ApiProviderType.fish,
        );
      }

      lastError = Exception('Fish Audio ($model) HTTP ${res.statusCode}: ${_shortBody(res.body)}');
      if (![400, 402, 403, 429].contains(res.statusCode)) break;
    }

    throw lastError ?? Exception('Fish Audio TTS မအောင်မြင်ပါ။');
  }

  Future<ByokSynthesisResult> _synthesizeElevenLabs({
    required String apiKey,
    required String text,
    required String voiceId,
  }) async {
    final targetVoice = voiceId.length > 10 ? voiceId : '21m00Tcm4TlvDq8ikWAM';
    final res = await _client.post(
      Uri.parse('https://api.elevenlabs.io/v1/text-to-speech/$targetVoice'),
      headers: {
        'xi-api-key': apiKey,
        'Content-Type': 'application/json',
        'Accept': 'audio/mpeg',
      },
      body: jsonEncode({
        'text': text,
        'model_id': 'eleven_v3',
        'voice_settings': {
          'stability': 0.45,
          'similarity_boost': 0.8,
        },
      }),
    );

    if (res.statusCode != 200) {
      throw Exception('ElevenLabs HTTP ${res.statusCode}: ${_shortBody(res.body)}');
    }

    final estDur = _estimateDurationSec(text);
    return ByokSynthesisResult(
      audioBytes: res.bodyBytes,
      mimeType: 'audio/mpeg',
      durationSec: estDur,
      srtContent: buildBurmeseSrt(text, estDur),
      provider: ApiProviderType.elevenlabs,
    );
  }

  /// Zero-key on-device WAV preview so new Myanmar users & Play Store reviewers
  /// can immediately test playback, waveform, and SRT export before entering any key.
  ByokSynthesisResult _generateDemoPreview(String text) {
    final dur = _estimateDurationSec(text).clamp(2.2, 8.0);
    const sampleRate = 22050;
    final sampleCount = (sampleRate * dur).round();
    final dataBytes = sampleCount * 2;
    final buffer = ByteData(44 + dataBytes);

    void writeAscii(int offset, String s) {
      for (var i = 0; i < s.length; i++) {
        buffer.setUint8(offset + i, s.codeUnitAt(i));
      }
    }

    writeAscii(0, 'RIFF');
    buffer.setUint32(4, 36 + dataBytes, Endian.little);
    writeAscii(8, 'WAVE');
    writeAscii(12, 'fmt ');
    buffer.setUint32(16, 16, Endian.little);
    buffer.setUint16(20, 1, Endian.little);
    buffer.setUint16(22, 1, Endian.little);
    buffer.setUint32(24, sampleRate, Endian.little);
    buffer.setUint32(28, sampleRate * 2, Endian.little);
    buffer.setUint16(32, 2, Endian.little);
    buffer.setUint16(34, 16, Endian.little);
    writeAscii(36, 'data');
    buffer.setUint32(40, dataBytes, Endian.little);

    for (var i = 0; i < sampleCount; i++) {
      final t = i / sampleRate;
      final env = (t < 0.15 ? t / 0.15 : (t > dur - 0.2 ? (dur - t) / 0.2 : 1.0)).clamp(0.0, 1.0);
      final cadence = 0.55 + 0.45 * math.sin(2 * math.pi * 2.8 * t);
      final wave = (0.22 * math.sin(2 * math.pi * 240 * t) +
              0.12 * math.sin(2 * math.pi * 360 * t)) *
          env *
          cadence;
      final pcm = (wave * 32767).round().clamp(-32768, 32767);
      buffer.setInt16(44 + i * 2, pcm, Endian.little);
    }

    return ByokSynthesisResult(
      audioBytes: buffer.buffer.asUint8List(),
      mimeType: 'audio/wav',
      durationSec: dur,
      srtContent: buildBurmeseSrt(text, dur),
      provider: ApiProviderType.demo,
    );
  }

  static String? _extractGeminiAudioBase64(Map<String, dynamic> body) {
    final steps = body['steps'];
    if (steps is List) {
      for (final step in steps) {
        if (step is Map<String, dynamic> && step['content'] is List) {
          for (final part in (step['content'] as List)) {
            if (part is Map<String, dynamic> && part['type'] == 'audio' && part['data'] is String) {
              return part['data'] as String;
            }
          }
        }
      }
    }
    final outputs = body['outputs'];
    if (outputs is List) {
      for (final out in outputs) {
        if (out is Map<String, dynamic> && out['type'] == 'audio' && out['data'] is String) {
          return out['data'] as String;
        }
      }
    }
    final direct = body['output_audio'];
    if (direct is Map<String, dynamic> && direct['data'] is String) {
      return direct['data'] as String;
    }
    return null;
  }

  static double _estimateDurationSec(String text) {
    return (text.trim().length * 0.085).clamp(2.0, 120.0);
  }

  static String _shortBody(String body) {
    final trimmed = body.trim();
    return trimmed.length <= 160 ? trimmed : '${trimmed.substring(0, 160)}...';
  }

  static String buildBurmeseSrt(String text, double totalDurationSec) {
    final raw = text.trim();
    if (raw.isEmpty) return '';
    final segments = raw
        .split(RegExp(r'(?<=[။?!\n])'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    if (segments.isEmpty) return '';

    final totalWeight = segments.fold<int>(0, (sum, s) => sum + math.max(4, s.length));
    var cursor = 0.0;
    final out = StringBuffer();

    for (var i = 0; i < segments.length; i++) {
      final seg = segments[i];
      final share = (math.max(4, seg.length) / totalWeight) * totalDurationSec;
      final start = cursor;
      final end = i == segments.length - 1 ? totalDurationSec : math.min(totalDurationSec, cursor + share);
      cursor = end;
      out
        ..writeln('${i + 1}')
        ..writeln('${_fmtSrt(start)} --> ${_fmtSrt(end)}')
        ..writeln(seg)
        ..writeln();
    }
    return out.toString();
  }

  static String _fmtSrt(double sec) {
    final clamped = math.max(0.0, sec);
    final h = clamped ~/ 3600;
    final m = (clamped % 3600) ~/ 60;
    final s = (clamped % 60).floor();
    final ms = ((clamped - clamped.floor()) * 1000).round().clamp(0, 999);
    String pad2(int n) => n.toString().padLeft(2, '0');
    return '${pad2(h)}:${pad2(m)}:${pad2(s)},${ms.toString().padLeft(3, '0')}';
  }
}
