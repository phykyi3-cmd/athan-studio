import 'dart:typed_data';

enum StudioMode {
  freeByok,
  proCloud,
}

enum ApiProviderType {
  nara(
    'nara',
    'Nara AI (Myanmar)',
    'မြန်မာအသံ အစစ် ၄ မျိုး (Free • Apache 2.0)',
    'https://naraaudio.app',
  ),
  openrouter(
    'openrouter',
    'OpenRouter (All-in-One)',
    'Key ၁ ခုတည်းနဲ့ Gemini + ElevenLabs + Fish (:free)',
    'https://openrouter.ai/keys',
  ),
  gemini(
    'gemini',
    'Gemini 3.8 TTS',
    'မြန်မာလေသံ အလွန်ကောင်း (Free Key ရ)',
    'https://aistudio.google.com/apikey',
  ),
  fish(
    'fish',
    'Fish Audio',
    'မြန်မာ Voice Cloning + Free Tier ရ',
    'https://fish.audio/app/developers/api-keys/',
  ),
  elevenlabs(
    'elevenlabs',
    'ElevenLabs',
    'Ultra-HD Studio & Cloning',
    'https://elevenlabs.io/app/developers/api-keys',
  ),
  localF5(
    'local-f5',
    'F5 Myanmar Clone',
    'မြန်မာ ကိုယ်ပိုင်အသံ Clone (Studio)',
    '',
  ),
  demo(
    'demo',
    'Demo Preview',
    'API Key မလိုဘဲ ချက်ချင်းစမ်းသပ်ရန်',
    '',
  );

  const ApiProviderType(this.id, this.title, this.subtitleMm, this.apiKeyUrl);
  final String id;
  final String title;
  final String subtitleMm;
  final String apiKeyUrl;

  static ApiProviderType fromId(String? raw) {
    for (final v in values) {
      if (v.id == raw?.toLowerCase()) return v;
    }
    return ApiProviderType.gemini;
  }
}

class MoodPreset {
  const MoodPreset({
    required this.id,
    required this.labelMm,
    required this.labelEn,
    required this.stylePrompt,
  });

  final String id;
  final String labelMm;
  final String labelEn;
  final String stylePrompt;

  static const List<MoodPreset> defaults = [
    MoodPreset(
      id: 'STORY',
      labelMm: 'ပုံပြော / YouTube',
      labelEn: 'Storyteller',
      stylePrompt: 'Warm charismatic young Burmese storyteller with lively natural Yangon rhythm',
    ),
    MoodPreset(
      id: 'COMEDY',
      labelMm: 'ဟာသ / သွက်လက်',
      labelEn: 'Comedy',
      stylePrompt: 'Playful witty Burmese comedian with punchy comedic timing and energetic intonation',
    ),
    MoodPreset(
      id: 'NEWS',
      labelMm: 'သတင်း / တရားဝင်',
      labelEn: 'News',
      stylePrompt: 'Clear authoritative Burmese broadcast presenter with steady crisp pronunciation',
    ),
    MoodPreset(
      id: 'EMOTIONAL',
      labelMm: 'ခံစားချက် / နူးညံ့',
      labelEn: 'Emotional',
      stylePrompt: 'Gentle heartfelt expressive Burmese narrator speaking warmly with emotional depth',
    ),
    MoodPreset(
      id: 'HYPE',
      labelMm: 'ကြော်ငြာ / စိတ်လှုပ်ရှား',
      labelEn: 'Promo Hype',
      stylePrompt: 'High-energy upbeat Burmese TikTok and commercial host with bold delivery',
    ),
    MoodPreset(
      id: 'SUSPENSE',
      labelMm: 'သည်းထိတ်ရင်ဖို',
      labelEn: 'Suspense',
      stylePrompt: 'Deep mysterious Burmese documentary narrator building dramatic tension',
    ),
  ];
}

class VoiceProfile {
  const VoiceProfile({
    required this.id,
    required this.name,
    required this.gender,
    required this.provider,
    required this.tagMm,
    this.proOnly = false,
    this.isCloned = false,
  });

  final String id;
  final String name;
  final String gender;
  final ApiProviderType provider;
  final String tagMm;
  final bool proOnly;
  final bool isCloned;

  static const List<VoiceProfile> defaults = [
    VoiceProfile(
      id: 'shoon',
      name: 'ရွှန်း (Nara AI)',
      gender: 'female',
      provider: ApiProviderType.nara,
      tagMm: 'မြန်မာအစစ် • Free',
    ),
    VoiceProfile(
      id: 'thazin',
      name: 'သဇင် (Nara AI)',
      gender: 'female',
      provider: ApiProviderType.nara,
      tagMm: 'နူးညံ့ • Free',
    ),
    VoiceProfile(
      id: 'ko-banyar',
      name: 'ကိုဗညား (Nara AI)',
      gender: 'male',
      provider: ApiProviderType.nara,
      tagMm: 'ပုံပြော • Free',
    ),
    VoiceProfile(
      id: 'htet-myat',
      name: 'ထက်မြတ် (Nara AI)',
      gender: 'male',
      provider: ApiProviderType.nara,
      tagMm: 'သွက်လက် • Free',
    ),
    VoiceProfile(
      id: 'Puck',
      name: 'ကိုပက် (Puck)',
      gender: 'male',
      provider: ApiProviderType.gemini,
      tagMm: 'ပုံပြော • ဟာသ',
    ),
    VoiceProfile(
      id: 'Aoede',
      name: 'မအေအိုဒီ (Aoede)',
      gender: 'female',
      provider: ApiProviderType.gemini,
      tagMm: 'သွက်လက် • Reels',
    ),
    VoiceProfile(
      id: 'Charon',
      name: 'ဦးခရွန် (Charon)',
      gender: 'male',
      provider: ApiProviderType.gemini,
      tagMm: 'အသံဩဇာ • မှတ်တမ်း',
    ),
    VoiceProfile(
      id: 'Kore',
      name: 'မကိုရီ (Kore)',
      gender: 'female',
      provider: ApiProviderType.gemini,
      tagMm: 'နူးညံ့ • Audiobook',
    ),
    VoiceProfile(
      id: 'Fenrir',
      name: 'ကိုဖန်ရီ (Fenrir)',
      gender: 'male',
      provider: ApiProviderType.gemini,
      tagMm: 'ကြော်ငြာ • Hype',
      proOnly: true,
    ),
    VoiceProfile(
      id: 'fish-default',
      name: 'Fish Burmese Studio',
      gender: 'neutral',
      provider: ApiProviderType.fish,
      tagMm: 'Voice Clone Ready',
      proOnly: true,
    ),
    VoiceProfile(
      id: '21m00Tcm4TlvDq8ikWAM',
      name: 'ElevenLabs Multilingual v3',
      gender: 'female',
      provider: ApiProviderType.elevenlabs,
      tagMm: 'Ultra-HD Studio',
      proOnly: true,
    ),
  ];
}

class ClonedVoice {
  const ClonedVoice({
    required this.id,
    required this.name,
    required this.provider,
    required this.externalVoiceId,
    required this.status,
    required this.createdAt,
  });

  final String id;
  final String name;
  final ApiProviderType provider;
  final String externalVoiceId;
  final String status;
  final String createdAt;

  factory ClonedVoice.fromJson(Map<String, dynamic> json) {
    return ClonedVoice(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? 'Custom Voice',
      provider: ApiProviderType.fromId(json['provider'] as String?),
      externalVoiceId: json['externalVoiceId'] as String? ?? '',
      status: json['status'] as String? ?? 'ready',
      createdAt: json['createdAt'] as String? ?? '',
    );
  }

  VoiceProfile toVoiceProfile() {
    return VoiceProfile(
      id: id,
      name: '$name (Clone)',
      gender: 'custom',
      provider: provider,
      tagMm: 'ကိုယ်ပိုင်အသံ Clone',
      proOnly: true,
      isCloned: true,
    );
  }
}

class UserAccount {
  const UserAccount({
    required this.id,
    required this.displayName,
    required this.tier,
    required this.proCredits,
    required this.dailyFreeUsed,
    required this.dailyFreeLimit,
    this.isOfflineFallback = false,
    this.unlimitedTestingMode = false,
  });

  final String id;
  final String displayName;
  final String tier;
  final int proCredits;
  final int dailyFreeUsed;
  final int dailyFreeLimit;
  final bool isOfflineFallback;
  final bool unlimitedTestingMode;

  bool get isPro => tier == 'pro';
  int get dailyFreeRemaining => (dailyFreeLimit - dailyFreeUsed).clamp(0, dailyFreeLimit);

  factory UserAccount.offlineGuest() {
    return const UserAccount(
      id: 'local_guest',
      displayName: 'Myanmar Creator',
      tier: 'free',
      proCredits: 0,
      dailyFreeUsed: 0,
      dailyFreeLimit: 1000,
      isOfflineFallback: true,
    );
  }

  factory UserAccount.fromJson(Map<String, dynamic> json) {
    return UserAccount(
      id: json['id'] as String? ?? 'local_guest',
      displayName: json['displayName'] as String? ?? 'Myanmar Creator',
      tier: json['tier'] as String? ?? 'free',
      proCredits: (json['proCredits'] as num?)?.toInt() ?? 0,
      dailyFreeUsed: (json['dailyFreeUsed'] as num?)?.toInt() ?? 0,
      dailyFreeLimit: (json['dailyFreeLimit'] as num?)?.toInt() ?? 1000,
      isOfflineFallback: false,
      unlimitedTestingMode: json['unlimitedTestingMode'] == true,
    );
  }
}

class QueueProgress {
  const QueueProgress({
    required this.jobId,
    required this.status,
    required this.queuePosition,
    required this.estimatedWaitSec,
    required this.priority,
    this.coalesced = false,
  });

  final String jobId;
  final String status;
  final int queuePosition;
  final int estimatedWaitSec;
  final String priority;
  final bool coalesced;
}

class GeneratedClip {
  const GeneratedClip({
    required this.id,
    required this.text,
    required this.voiceName,
    required this.moodLabel,
    required this.provider,
    required this.mode,
    required this.mimeType,
    required this.durationSec,
    required this.createdAt,
    required this.srtContent,
    this.audioUrl,
    this.srtUrl,
    this.audioBytes,
    this.cacheHit = false,
    this.chargedCredits = 0,
    this.serverAudioId,
  });

  final String id;
  final String text;
  final String voiceName;
  final String moodLabel;
  final ApiProviderType provider;
  final StudioMode mode;
  final String mimeType;
  final double durationSec;
  final DateTime createdAt;
  final String srtContent;
  final String? audioUrl;
  final String? srtUrl;
  final Uint8List? audioBytes;
  final bool cacheHit;
  final int chargedCredits;
  final String? serverAudioId;
}

class CleanedSamplePreview {
  const CleanedSamplePreview({
    required this.cleanedSampleId,
    required this.previewUrl,
    required this.durationSec,
    required this.strength,
    this.detectedRefText = '',
  });

  final String cleanedSampleId;
  final String previewUrl;
  final double durationSec;
  final String strength;
  final String detectedRefText;

  factory CleanedSamplePreview.fromJson(Map<String, dynamic> json) {
    return CleanedSamplePreview(
      cleanedSampleId: json['cleanedSampleId'] as String? ?? '',
      previewUrl: json['previewUrl'] as String? ?? '',
      durationSec: (json['durationSec'] as num?)?.toDouble() ?? 0.0,
      strength: json['strength'] as String? ?? 'studio',
      detectedRefText: json['detectedRefText'] as String? ?? '',
    );
  }
}
