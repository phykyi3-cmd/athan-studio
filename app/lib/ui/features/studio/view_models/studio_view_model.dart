import 'package:flutter/foundation.dart';

import '../../../../data/repositories/studio_repository.dart';
import '../../../../domain/models/tts_models.dart';

class StudioViewModel extends ChangeNotifier {
  StudioViewModel({required StudioRepository repository}) : _repo = repository {
    _repo.addListener(_onRepoChanged);
  }

  final StudioRepository _repo;

  StudioMode _mode = StudioMode.freeByok;
  StudioMode get mode => _mode;

  VoiceProfile _selectedVoice = VoiceProfile.defaults.first;
  VoiceProfile get selectedVoice => _selectedVoice;

  MoodPreset _selectedMood = MoodPreset.defaults.first;
  MoodPreset get selectedMood => _selectedMood;

  bool _isGenerating = false;
  bool get isGenerating => _isGenerating;

  QueueProgress? _queueProgress;
  QueueProgress? get queueProgress => _queueProgress;

  GeneratedClip? _latestClip;
  GeneratedClip? get latestClip => _latestClip;

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  String? _statusNote;
  String? get statusNote => _statusNote;

  UserAccount get account => _repo.account;
  bool get hasAnyByokKey => _repo.hasAnyByokKey;
  int get todayByokChars => _repo.todayByokChars;
  List<VoiceProfile> get voices => _repo.allVoices;
  List<GeneratedClip> get history => _repo.history;

  void _onRepoChanged() {
    notifyListeners();
  }

  void setMode(StudioMode next) {
    _mode = next;
    _errorMessage = null;
    notifyListeners();
  }

  void selectVoice(VoiceProfile voice) {
    _selectedVoice = voice;
    if (voice.isCloned) {
      _mode = StudioMode.proCloud;
    }
    notifyListeners();
  }

  void selectMood(MoodPreset mood) {
    _selectedMood = mood;
    notifyListeners();
  }

  Future<GeneratedClip?> generate(String text) async {
    final clean = text.trim();
    if (clean.isEmpty) {
      _errorMessage = 'အသံပြောင်းမည့် စာသား အရင်ရိုက်ထည့်ပေးပါ။';
      notifyListeners();
      return null;
    }

    _isGenerating = true;
    _errorMessage = null;
    _statusNote = null;
    _queueProgress = null;
    notifyListeners();

    try {
      final clip = await _repo.generateSpeech(
        mode: _mode,
        text: clean,
        voice: _selectedVoice,
        mood: _selectedMood,
        onQueueUpdate: (progress) {
          _queueProgress = progress;
          notifyListeners();
        },
      );
      _latestClip = clip;
      if (clip.cacheHit) {
        _statusNote = '⚡ Cache မှ ချက်ချင်းထုတ်ပေးပြီး (0 Credit ကုန်ကျ)';
      } else if (clip.provider == ApiProviderType.demo && _mode == StudioMode.freeByok) {
        _statusNote = 'Demo Preview အသံ ထုတ်ပြီးပါပြီ — Account Tab တွင် အခမဲ့ API Key ထည့်ပြီး AI အသံအစစ် သုံးနိုင်ပါတယ်။';
      } else {
        _statusNote = 'အသံထုတ်မှု အောင်မြင်ပါတယ်!';
      }
      return clip;
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      return null;
    } finally {
      _isGenerating = false;
      _queueProgress = null;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _repo.removeListener(_onRepoChanged);
    super.dispose();
  }
}
