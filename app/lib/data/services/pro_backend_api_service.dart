import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../domain/models/tts_models.dart';

class ProSessionResponse {
  const ProSessionResponse({
    required this.token,
    required this.user,
    required this.clonedVoices,
  });

  final String token;
  final UserAccount user;
  final List<ClonedVoice> clonedVoices;
}

class ProSynthesisResponse {
  const ProSynthesisResponse({
    required this.clip,
    required this.updatedUser,
  });

  final GeneratedClip clip;
  final UserAccount updatedUser;
}

/// Communicates with the Athan Studio commercial backend (which holds owner's
/// paid API keys safely server-side, manages priority queues, SHA-256 caching,
/// quota enforcement, Voice Cloning, and FFmpeg video export).
class ProBackendApiService {
  ProBackendApiService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  Future<ProSessionResponse> initSession({
    required String baseUrl,
    required String deviceId,
    required String displayName,
  }) async {
    final res = await _client
        .post(
          Uri.parse('$baseUrl/api/v1/auth/session'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'deviceId': deviceId,
            'displayName': displayName,
          }),
        )
        .timeout(const Duration(seconds: 8));

    final body = _decodeJson(res);
    if (res.statusCode != 200) {
      throw Exception(body['error'] ?? 'Server ချိတ်ဆက်မှု မအောင်မြင်ပါ။');
    }

    final voicesRaw = (body['clonedVoices'] as List<dynamic>? ?? []);
    return ProSessionResponse(
      token: body['token'] as String,
      user: UserAccount.fromJson(body['user'] as Map<String, dynamic>),
      clonedVoices: voicesRaw
          .map((e) => ClonedVoice.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  Future<({UserAccount user, List<ClonedVoice> clonedVoices})> fetchAccount({
    required String baseUrl,
    required String token,
  }) async {
    final res = await _client
        .get(
          Uri.parse('$baseUrl/api/v1/account/me'),
          headers: {'Authorization': 'Bearer $token'},
        )
        .timeout(const Duration(seconds: 8));

    final body = _decodeJson(res);
    if (res.statusCode != 200) {
      throw Exception(body['error'] ?? 'အကောင့်အချက်အလက် ရယူ၍မရပါ။');
    }

    final voicesRaw = (body['clonedVoices'] as List<dynamic>? ?? []);
    return (
      user: UserAccount.fromJson(body['user'] as Map<String, dynamic>),
      clonedVoices: voicesRaw
          .map((e) => ClonedVoice.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  Future<({UserAccount user, String message})> redeemTopupCode({
    required String baseUrl,
    required String token,
    required String code,
  }) async {
    final res = await _client
        .post(
          Uri.parse('$baseUrl/api/v1/account/redeem'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
          body: jsonEncode({'code': code.trim()}),
        )
        .timeout(const Duration(seconds: 10));

    final body = _decodeJson(res);
    if (res.statusCode != 200) {
      throw Exception(body['error'] ?? 'Top-Up Code ဖြည့်သွင်းမှု မအောင်မြင်ပါ။');
    }

    return (
      user: UserAccount.fromJson(body['user'] as Map<String, dynamic>),
      message: body['message'] as String? ?? 'Credit ဖြည့်သွင်းပြီးပါပြီ။',
    );
  }

  Future<ProSynthesisResponse> synthesizeQueued({
    required String baseUrl,
    required String token,
    required String text,
    required VoiceProfile voice,
    required MoodPreset mood,
    required bool useProTier,
    String? transientByokKey,
    void Function(QueueProgress progress)? onQueueUpdate,
  }) async {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $token',
    };
    if (transientByokKey != null && transientByokKey.trim().isNotEmpty) {
      headers['x-byok-provider-key'] = transientByokKey.trim();
    }

    final res = await _client
        .post(
          Uri.parse('$baseUrl/api/v1/tts/synthesize'),
          headers: headers,
          body: jsonEncode({
            'text': text,
            'provider': voice.provider.id,
            'voiceId': voice.isCloned ? null : voice.id,
            'clonedVoiceId': voice.isCloned ? voice.id : null,
            'mood': mood.id,
            'mode': useProTier ? 'pro' : 'free',
          }),
        )
        .timeout(const Duration(seconds: 15));

    final body = _decodeJson(res);
    if (res.statusCode == 200 && body['status'] == 'completed') {
      // Instant SHA-256 Cache Hit!
      return _parseCompletedTts(body, text, voice, mood);
    }

    if (res.statusCode != 202) {
      throw Exception(body['error'] ?? 'အသံထုတ်ရာတွင် အမှားဖြစ်ပွားပါသည် (HTTP ${res.statusCode})');
    }

    final jobId = body['jobId'] as String;
    onQueueUpdate?.call(_toQueueProgress(body));

    // Poll cleanly until Fast-Track Queue completes (allows extra time for first GPU voice-clone warmup)
    final deadline = DateTime.now().add(const Duration(seconds: 150));
    while (DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
      final pollRes = await _client.get(
        Uri.parse('$baseUrl/api/v1/jobs/$jobId'),
        headers: {'Authorization': 'Bearer $token'},
      );
      final pollBody = _decodeJson(pollRes);
      if (pollRes.statusCode != 200) {
        throw Exception(pollBody['error'] ?? 'Job အခြေအနေ စစ်၍မရပါ။');
      }

      onQueueUpdate?.call(_toQueueProgress(pollBody));
      final status = pollBody['status'] as String?;
      if (status == 'completed') {
        return _parseCompletedTts(pollBody, text, voice, mood);
      }
      if (status == 'failed') {
        throw Exception(pollBody['error'] ?? 'အသံထုတ်မှု မအောင်မြင်ပါ။');
      }
    }

    throw Exception('Server အသံထုတ်ချိန် ကျော်လွန်သွားပါသည်။ ပြန်ကြိုးစားပေးပါ။');
  }

  Future<CleanedSamplePreview> cleanVoiceSample({
    required String baseUrl,
    required String token,
    required Uint8List sampleBytes,
    required String sampleFilename,
    required String strength,
  }) async {
    final req = http.MultipartRequest('POST', Uri.parse('$baseUrl/api/v1/voices/clean-sample'))
      ..headers['Authorization'] = 'Bearer $token'
      ..fields['strength'] = strength
      ..files.add(
        http.MultipartFile.fromBytes('sample', sampleBytes, filename: sampleFilename),
      );

    final streamed = await _client.send(req).timeout(const Duration(seconds: 45));
    final res = await http.Response.fromStream(streamed);
    final body = _decodeJson(res);
    if (res.statusCode != 200) {
      throw Exception(body['error'] ?? 'အသံရှင်းလင်းရေး Filter မအောင်မြင်ပါ။');
    }
    return CleanedSamplePreview.fromJson(body);
  }

  Future<({ClonedVoice voice, UserAccount user})> uploadVoiceClone({
    required String baseUrl,
    required String token,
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
    String? transientByokKey,
  }) async {
    final req = http.MultipartRequest('POST', Uri.parse('$baseUrl/api/v1/voices/clone'))
      ..headers['Authorization'] = 'Bearer $token'
      ..fields['name'] = name.trim()
      ..fields['provider'] = provider.id
      ..fields['refText'] = refText.trim()
      ..fields['applyFilter'] = applyFilter.toString()
      ..fields['filterStrength'] = filterStrength;

    if (transientByokKey != null && transientByokKey.trim().isNotEmpty) {
      req.headers['x-byok-provider-key'] = transientByokKey.trim();
    }

    if (cleanedSampleId != null && cleanedSampleId.isNotEmpty) {
      req.fields['cleanedSampleId'] = cleanedSampleId;
    } else if (sampleBytes != null && sampleBytes.isNotEmpty) {
      req.files.add(
        http.MultipartFile.fromBytes(
          'sample',
          sampleBytes,
          filename: sampleFilename ?? 'sample.wav',
        ),
      );
    }

    if (consentBytes != null && consentBytes.isNotEmpty) {
      req.files.add(
        http.MultipartFile.fromBytes(
          'consent',
          consentBytes,
          filename: consentFilename ?? 'consent.wav',
        ),
      );
    }

    final streamed = await _client.send(req).timeout(const Duration(seconds: 60));
    final res = await http.Response.fromStream(streamed);
    final body = _decodeJson(res);
    if (res.statusCode != 201) {
      throw Exception(body['error'] ?? 'Voice Clone ပြုလုပ်မှု မအောင်မြင်ပါ။');
    }

    return (
      voice: ClonedVoice.fromJson(body['voice'] as Map<String, dynamic>),
      user: UserAccount.fromJson(body['user'] as Map<String, dynamic>),
    );
  }

  Future<void> deleteClonedVoice({
    required String baseUrl,
    required String token,
    required String voiceId,
  }) async {
    final res = await _client.delete(
      Uri.parse('$baseUrl/api/v1/voices/cloned/$voiceId'),
      headers: {'Authorization': 'Bearer $token'},
    );
    if (res.statusCode != 200) {
      final body = _decodeJson(res);
      throw Exception(body['error'] ?? 'Cloned Voice ဖျက်၍မရပါ။');
    }
  }

  ProSynthesisResponse _parseCompletedTts(
    Map<String, dynamic> body,
    String text,
    VoiceProfile voice,
    MoodPreset mood,
  ) {
    final result = body['result'] as Map<String, dynamic>;
    final userJson = (result['user'] ?? body['user']) as Map<String, dynamic>;
    final durationSec = (result['durationSec'] as num?)?.toDouble() ?? 3.0;
    final audioId = result['audioId'] as String? ?? DateTime.now().millisecondsSinceEpoch.toString();

    final clip = GeneratedClip(
      id: '${audioId}_${DateTime.now().millisecondsSinceEpoch}',
      serverAudioId: audioId,
      text: text,
      voiceName: voice.name,
      moodLabel: mood.labelMm,
      provider: ApiProviderType.fromId(result['provider'] as String?),
      mode: StudioMode.proCloud,
      mimeType: result['mimeType'] as String? ?? 'audio/wav',
      durationSec: durationSec,
      createdAt: DateTime.now(),
      srtContent: '',
      audioUrl: result['audioUrl'] as String?,
      srtUrl: result['srtUrl'] as String?,
      cacheHit: (result['cacheHit'] as bool?) ?? (body['cacheHit'] as bool? ?? false),
      chargedCredits: ((result['chargedCredits'] ?? body['chargedCredits']) as num?)?.toInt() ?? 0,
    );

    return ProSynthesisResponse(
      clip: clip,
      updatedUser: UserAccount.fromJson(userJson),
    );
  }

  QueueProgress _toQueueProgress(Map<String, dynamic> body) {
    return QueueProgress(
      jobId: body['jobId'] as String? ?? '',
      status: body['status'] as String? ?? 'queued',
      queuePosition: (body['queuePosition'] as num?)?.toInt() ?? 0,
      estimatedWaitSec: (body['estimatedWaitSec'] as num?)?.toInt() ?? 1,
      priority: body['priority'] as String? ?? 'standard',
      coalesced: body['coalesced'] as bool? ?? false,
    );
  }

  Map<String, dynamic> _decodeJson(http.Response res) {
    try {
      final decoded = jsonDecode(res.body);
      if (decoded is Map<String, dynamic>) return decoded;
      return {'data': decoded};
    } catch (_) {
      final raw = res.body.trim();
      if (raw.startsWith('<!DOCTYPE') || raw.startsWith('<html') || raw.startsWith('<HTML')) {
        return {
          'error':
              'Server ခဏ Restart ချနေချိန် သို့မဟုတ် ကွန်ရက် ပြတ်တောက်သွားပါသည် (HTTP ${res.statusCode}) — စက္ကန့်အနည်းငယ် စောင့်ပြီး ပြန်နှိပ်ပေးပါ။',
        };
      }
      return {'error': raw.isEmpty ? 'HTTP ${res.statusCode}' : raw};
    }
  }
}
