import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:cross_file/cross_file.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../domain/models/tts_models.dart';
import '../../../core/app_theme.dart';
import '../view_models/voice_clone_view_model.dart';

class VoiceCloneView extends StatefulWidget {
  const VoiceCloneView({
    super.key,
    required this.viewModel,
    required this.onUseClonedVoice,
    required this.onOpenTopUp,
  });

  final VoiceCloneViewModel viewModel;
  final ValueChanged<VoiceProfile> onUseClonedVoice;
  final VoidCallback onOpenTopUp;

  @override
  State<VoiceCloneView> createState() => _VoiceCloneViewState();
}

class _VoiceCloneViewState extends State<VoiceCloneView> {
  static const _guidedSampleScript =
      'မင်္ဂလာပါ ခင်ဗျာ။ ဒါက ကျွန်တော့်ရဲ့ ကိုယ်ပိုင်အသံ နမူနာ ဖြစ်ပါတယ်။ ဒီနေ့တော့ အသံ စတူဒီယို မှာ စမ်းသပ်နေပါတယ်။';
  static const _geminiConsentScript =
      'I am the owner of this voice and I consent to Google using this voice to create a synthetic voice model.';

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _refTextController = TextEditingController(
    text: _guidedSampleScript,
  );
  final TextEditingController _inlineKeyController = TextEditingController();
  bool _showInlineKeyEditor = false;

  final AudioRecorder _recorder = AudioRecorder();
  final AudioPlayer _previewPlayer = AudioPlayer();

  bool _isRecording = false;
  String _recordingTarget = 'sample';
  int _recordSeconds = 0;
  String _activeRecordExt = 'wav';
  Timer? _recordTimer;
  String? _playingTag;
  StreamSubscription<PlayerState>? _playerSub;

  @override
  void initState() {
    super.initState();
    _playerSub = _previewPlayer.onPlayerStateChanged.listen((state) {
      if (!mounted) return;
      if (state == PlayerState.completed || state == PlayerState.stopped) {
        if (_playingTag != null) {
          setState(() => _playingTag = null);
        }
      }
    });
  }

  @override
  void dispose() {
    _recordTimer?.cancel();
    _playerSub?.cancel();
    _recorder.dispose();
    _previewPlayer.dispose();
    _nameController.dispose();
    _refTextController.dispose();
    _inlineKeyController.dispose();
    super.dispose();
  }

  String _inferAudioMimeType(String? fileName) {
    final lower = (fileName ?? '').toLowerCase();
    if (lower.endsWith('.webm')) return 'audio/webm';
    if (lower.endsWith('.m4a') || lower.endsWith('.mp4')) return 'audio/mp4';
    if (lower.endsWith('.mp3')) return 'audio/mpeg';
    if (lower.endsWith('.ogg') || lower.endsWith('.opus')) return 'audio/ogg';
    return 'audio/wav';
  }

  bool get _isWebInsecureHttp {
    if (!kIsWeb) return false;
    final uri = Uri.base;
    if (uri.scheme == 'https') return false;
    if (uri.host == 'localhost' || uri.host == '127.0.0.1') return false;
    return true;
  }

  void _showNotice(String msg, {bool isError = false}) {
    if (isError) {
      widget.viewModel.setError(msg);
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? const Color(0xFF3F1215) : AppTheme.surfaceElevated,
      ),
    );
  }

  Future<void> _toggleRecording({String target = 'sample'}) async {
    if (_isRecording) {
      await _stopRecording();
      return;
    }
    _recordingTarget = target;

    // Browsers block navigator.mediaDevices on plain http:// LAN IPs (only https:// or localhost allowed)
    if (_isWebInsecureHttp) {
      _showNotice(
        'Browser Mic ဖမ်းရန် HTTPS Link (trycloudflare.com) ဖြင့် ဖွင့်ပေးပါ — http:// LAN IP မှာ Chrome/Safari က Mic ပိတ်ထားပါတယ်။',
        isError: true,
      );
      return;
    }

    try {
      if (_playingTag != null) {
        await _previewPlayer.stop();
        if (mounted) setState(() => _playingTag = null);
      }

      // On native Android/iOS request OS permission; on Web skip record_web 2.2.1's buggy
      // hasPermission() ({true}.toJSBox) and let start() request browser Mic permission directly!
      if (!kIsWeb) {
        final permitted = await _recorder.hasPermission();
        if (!permitted) {
          _showNotice(
            'Microphone ခွင့်ပြုချက် မရသေးပါ။ Phone Settings မှာ Mic Permission ဖွင့်ပေးပါ။',
            isError: true,
          );
          return;
        }
      }

      AudioEncoder encoder = AudioEncoder.wav;
      _activeRecordExt = 'wav';
      var targetPath = '';

      if (kIsWeb) {
        // Use browser native MediaRecorder (Opus WebM on Chrome/Android, AAC M4A on Safari/iOS)
        if (await _recorder.isEncoderSupported(AudioEncoder.opus)) {
          encoder = AudioEncoder.opus;
          _activeRecordExt = 'webm';
        } else if (await _recorder.isEncoderSupported(AudioEncoder.aacLc)) {
          encoder = AudioEncoder.aacLc;
          _activeRecordExt = 'm4a';
        } else {
          encoder = AudioEncoder.wav;
          _activeRecordExt = 'wav';
        }
      } else {
        final dir = await getTemporaryDirectory();
        targetPath = '${dir.path}/athan_voice_${DateTime.now().millisecondsSinceEpoch}.wav';
      }

      await _recorder.start(
        RecordConfig(
          encoder: encoder,
          sampleRate: 44100,
          numChannels: 1,
          noiseSuppress: true,
          echoCancel: true,
          autoGain: true,
        ),
        path: targetPath,
      );

      _recordSeconds = 0;
      _recordTimer?.cancel();
      _recordTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() => _recordSeconds += 1);
        if (_recordSeconds >= 25) {
          _stopRecording();
        }
      });

      setState(() => _isRecording = true);
    } catch (e) {
      _showNotice(
        'Mic အသံဖမ်း၍မရပါ — Browser popup မှာ "Allow Microphone" နှိပ်ပေးပါ။ ($e)',
        isError: true,
      );
    }
  }

  Future<void> _stopRecording() async {
    _recordTimer?.cancel();
    setState(() => _isRecording = false);

    try {
      final path = await _recorder.stop();
      if (path == null || path.isEmpty) {
        _showNotice('အသံဖမ်းယူမှု မသိမ်းနိုင်ပါ။ ပြန်ကြိုးစားပေးပါ။', isError: true);
        return;
      }

      Uint8List bytes;
      if (kIsWeb) {
        final res = await http.get(Uri.parse(path));
        bytes = res.bodyBytes;
      } else {
        bytes = await XFile(path).readAsBytes();
      }

      if (bytes.isEmpty) {
        _showNotice('အသံဖိုင် အလွတ်ဖြစ်နေပါသည်။ ထပ်မံဖမ်းယူပေးပါ။', isError: true);
        return;
      }

      final secs = _recordSeconds > 0 ? _recordSeconds : 1;
      if (_recordingTarget == 'consent') {
        widget.viewModel.setConsentFile(
          bytes,
          'consent_${secs}s.$_activeRecordExt',
        );
        _showNotice('✓ Consent ခွင့်ပြုချက်အသံ ဖမ်းပြီးပါပြီ (${secs}s)!');
      } else {
        widget.viewModel.setSampleFile(
          bytes,
          'mic_recording_${secs}s.$_activeRecordExt',
        );
        _showNotice('✓ Mic အသံဖမ်းပြီးပါပြီ (${secs}s) — အသံရှင်းပြီး Voice Clone လုပ်နိုင်ပါပြီ!');
      }
    } catch (e) {
      _showNotice('အသံဖိုင် သိမ်းရာတွင် အမှားဖြစ်ပွားပါသည်: $e', isError: true);
    }
  }

  Future<void> _pickAudioSample({bool isConsent = false}) async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['mp3', 'wav', 'm4a', 'ogg', 'webm'],
    );
    if (files.isEmpty) return;
    final file = files.first;
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('အသံဖိုင် ဖတ်၍မရပါ။ တခြားဖိုင် ရွေးပေးပါ။')),
      );
      return;
    }
    if (isConsent) {
      widget.viewModel.setConsentFile(bytes, file.name);
    } else {
      widget.viewModel.setSampleFile(bytes, file.name);
    }
  }

  Future<void> _togglePreviewRaw() async {
    if (_playingTag == 'raw') {
      await _previewPlayer.stop();
      setState(() => _playingTag = null);
      return;
    }
    final bytes = widget.viewModel.sampleBytes;
    if (bytes == null || bytes.isEmpty) return;
    try {
      await _previewPlayer.stop();
      setState(() => _playingTag = 'raw');
      final mime = _inferAudioMimeType(widget.viewModel.sampleFileName);
      await _previewPlayer.play(BytesSource(bytes, mimeType: mime));
    } catch (e) {
      if (mounted) setState(() => _playingTag = null);
      _showNotice('အသံနမူနာ ဖွင့်၍မရပါ ($e)', isError: true);
    }
  }

  Future<void> _togglePreviewCleaned() async {
    if (_playingTag == 'cleaned') {
      await _previewPlayer.stop();
      setState(() => _playingTag = null);
      return;
    }
    final url = widget.viewModel.cleanedPreview?.previewUrl;
    if (url == null || url.isEmpty) return;
    try {
      await _previewPlayer.stop();
      setState(() => _playingTag = 'cleaned');
      await _previewPlayer.play(UrlSource(url));
    } catch (e) {
      if (mounted) setState(() => _playingTag = null);
      _showNotice('ရှင်းထားသောအသံ ဖွင့်၍မရပါ ($e)', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (context, _) {
        final vm = widget.viewModel;
        final cleaned = vm.cleanedPreview;

        return StudioScaffoldBody(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Premium Neon Orange Header
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: AppTheme.neonOrange,
                      borderRadius: BorderRadius.circular(13),
                      boxShadow: [
                        BoxShadow(
                          color: AppTheme.neonOrange.withValues(alpha: 0.4),
                          blurRadius: 16,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.auto_awesome_rounded,
                      color: AppTheme.bgDark,
                      size: 23,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Flexible(
                              child: Text(
                                'ကိုယ်ပိုင်အသံ ပွားယူရန်',
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                              ),
                            ),
                            const SizedBox(width: 7),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: AppTheme.neonOrange,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Text(
                                'PRO',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w900,
                                  color: AppTheme.bgDark,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          'Mic ဖြင့် အသံဖမ်း + Noise Filter ရှင်း + မြန်မာ Voice Clone',
                          style: TextStyle(fontSize: 11.5, color: AppTheme.textSecondary),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Pro Credit Status / Testing Mode Banner (automatically adapts to production vs local dev)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                decoration: BoxDecoration(
                  color: AppTheme.neonOrangeSoft,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppTheme.neonOrange.withValues(alpha: 0.6)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.workspace_premium_rounded, color: AppTheme.neonOrange),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        vm.account.unlimitedTestingMode
                            ? 'Testing Mode • Credit ကန့်သတ်ချက် ခဏပိတ်ထားပါတယ် — အကန့်အသတ်မဲ့ စမ်းနိုင်ပါပြီ'
                            : 'Pro Voice Clone • 500 Credits / Voice • လက်ကျန်: ${vm.account.proCredits} Credits',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                    ),
                    if (!vm.account.unlimitedTestingMode) ...[
                      const SizedBox(width: 8),
                      TextButton(
                        style: TextButton.styleFrom(
                          backgroundColor: AppTheme.neonOrange,
                          foregroundColor: AppTheme.bgDark,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: widget.onOpenTopUp,
                        child: const Text(
                          'Credit ဖြည့်',
                          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Main Voice Clone Studio Card
              Container(
                decoration: BoxDecoration(
                  color: AppTheme.surfaceCard,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppTheme.neonOrange.withValues(alpha: 0.35)),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Step 1: Engine & Voice Name
                      const Text(
                        '၁။ Voice Clone Engine နှင့် အသံအမည်',
                        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: _EngineTile(
                              title: 'Gemini 3.8 ✨',
                              subtitle: 'မြန်မာ ၁၀၀% ပီသ (Best)',
                              selected: vm.provider == ApiProviderType.gemini,
                              onTap: () {
                                setState(() => _showInlineKeyEditor = false);
                                vm.setProvider(ApiProviderType.gemini);
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _EngineTile(
                              title: 'OpenRouter',
                              subtitle: vm.hasProviderKey(ApiProviderType.openrouter)
                                  ? '✓ Key ချိတ်ပြီး'
                                  : 'All-in-One',
                              selected: vm.provider == ApiProviderType.openrouter,
                              onTap: () {
                                setState(() => _showInlineKeyEditor = false);
                                vm.setProvider(ApiProviderType.openrouter);
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: _EngineTile(
                              title: 'Fish Audio',
                              subtitle: vm.hasProviderKey(ApiProviderType.fish)
                                  ? '✓ Key ချိတ်ပြီး'
                                  : 'Zero-Shot Clone',
                              selected: vm.provider == ApiProviderType.fish,
                              onTap: () {
                                setState(() => _showInlineKeyEditor = false);
                                vm.setProvider(ApiProviderType.fish);
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _EngineTile(
                              title: 'ElevenLabs',
                              subtitle: vm.hasProviderKey(ApiProviderType.elevenlabs)
                                  ? '✓ Key ချိတ်ပြီး'
                                  : 'Ultra-HD Pro',
                              selected: vm.provider == ApiProviderType.elevenlabs,
                              onTap: () {
                                setState(() => _showInlineKeyEditor = false);
                                vm.setProvider(ApiProviderType.elevenlabs);
                              },
                            ),
                          ),
                        ],
                      ),

                      if (vm.provider == ApiProviderType.gemini ||
                          vm.provider == ApiProviderType.openrouter ||
                          vm.provider == ApiProviderType.fish ||
                          vm.provider == ApiProviderType.elevenlabs) ...[
                        const SizedBox(height: 12),
                        _InlineProviderKeyBox(
                          provider: vm.provider,
                          isSaved: vm.hasProviderKey(vm.provider),
                          maskedKey: vm.maskedProviderKey(vm.provider),
                          showEditor: _showInlineKeyEditor || !vm.hasProviderKey(vm.provider),
                          isSaving: vm.isSavingKey,
                          feedback: vm.keyFeedback,
                          feedbackIsError: vm.keyFeedbackIsError,
                          controller: _inlineKeyController,
                          onOpenPortal: () async {
                            final uri = Uri.tryParse(vm.provider.apiKeyUrl);
                            if (uri != null) {
                              await launchUrl(uri, mode: LaunchMode.externalApplication);
                            }
                          },
                          onToggleEdit: () => setState(
                            () => _showInlineKeyEditor = !_showInlineKeyEditor,
                          ),
                          onSaveKey: () async {
                            final ok = await vm.saveAndTestProviderKey(
                              vm.provider,
                              _inlineKeyController.text,
                            );
                            if (ok && mounted) {
                              _inlineKeyController.clear();
                              setState(() => _showInlineKeyEditor = false);
                            }
                          },
                        ),
                      ],
                      const SizedBox(height: 12),
                      TextField(
                        controller: _nameController,
                        decoration: InputDecoration(
                          hintText: 'အသံအမည် (ဥပမာ - ကိုစည်သူ YouTube အသံ)',
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: const BorderSide(color: AppTheme.neonOrange, width: 1.6),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Step 2: Record with Mic OR Upload File + Guided Burmese Prompt
                      const Text(
                        '၂။ Mic ဖြင့် အသံဖမ်းပါ (သို့) အသံဖိုင် တင်ပါ',
                        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppTheme.surfaceElevated,
                          borderRadius: BorderRadius.circular(13),
                          border: Border.all(color: AppTheme.borderSubtle),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'အသံနမူနာ စာသား (Auto-Detect ဖြင့် အလိုအလျောက် ဖြည့်ပေးပါသည်)',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.neonOrange,
                              ),
                            ),
                            const SizedBox(height: 6),
                            TextField(
                              controller: _refTextController,
                              maxLines: 2,
                              style: const TextStyle(fontSize: 12.5, height: 1.45),
                              decoration: const InputDecoration(
                                isDense: true,
                                contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                hintText: 'သင်ပြောထားတဲ့ မြန်မာစာသားကို ရိုက်ထည့်ပါ...',
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),

                      Row(
                        children: [
                          Expanded(
                            child: SizedBox(
                              height: 48,
                              child: FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  backgroundColor:
                                      (_isRecording && _recordingTarget == 'sample')
                                          ? AppTheme.dangerRed
                                          : AppTheme.neonOrange,
                                  foregroundColor:
                                      (_isRecording && _recordingTarget == 'sample')
                                          ? Colors.white
                                          : AppTheme.bgDark,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(13),
                                  ),
                                ),
                                onPressed: (_isRecording && _recordingTarget != 'sample')
                                    ? null
                                    : () => _toggleRecording(target: 'sample'),
                                icon: Icon(
                                  (_isRecording && _recordingTarget == 'sample')
                                      ? Icons.stop_rounded
                                      : Icons.mic_rounded,
                                  size: 20,
                                ),
                                label: Text(
                                  (_isRecording && _recordingTarget == 'sample')
                                      ? 'ရပ်မယ် (00:${_recordSeconds.toString().padLeft(2, '0')})'
                                      : 'Mic ဖြင့် အသံဖမ်းမယ်',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            height: 48,
                            child: OutlinedButton.icon(
                              onPressed: _isRecording ? null : _pickAudioSample,
                              icon: const Icon(Icons.upload_file_rounded, size: 18),
                              label: const Text('ဖိုင်တင်မယ်', style: TextStyle(fontSize: 12.5)),
                            ),
                          ),
                        ],
                      ),

                      if (_isWebInsecureHttp) ...[
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
                          decoration: BoxDecoration(
                            color: AppTheme.neonOrangeSoft,
                            borderRadius: BorderRadius.circular(11),
                            border: Border.all(color: AppTheme.neonOrange.withValues(alpha: 0.6)),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.lock_open_rounded,
                                  color: AppTheme.neonOrange, size: 18),
                              const SizedBox(width: 8),
                              const Expanded(
                                child: Text(
                                  'Browser Mic သုံးရန် HTTPS Link ဖြင့် ဖွင့်မှ ရပါမည် (http:// မှာ Browser က Mic ပိတ်ထားသည်)။',
                                  style: TextStyle(fontSize: 11.5, color: AppTheme.textPrimary),
                                ),
                              ),
                              TextButton(
                                style: TextButton.styleFrom(
                                  foregroundColor: AppTheme.neonOrange,
                                  padding: const EdgeInsets.symmetric(horizontal: 6),
                                ),
                                onPressed: () => launchUrl(
                                  Uri.parse(
                                    'https://bibliographic-equity-belt-alphabetical.trycloudflare.com',
                                  ),
                                  mode: LaunchMode.platformDefault,
                                  webOnlyWindowName: '_self',
                                ),
                                child: const Text(
                                  'HTTPS ဖွင့် ↗',
                                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],

                      if (vm.hasSample) ...[
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                          decoration: BoxDecoration(
                            color: AppTheme.surfaceElevated,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppTheme.borderSubtle),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.audio_file_rounded,
                                  color: AppTheme.neonOrange, size: 19),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  vm.sampleFileName ?? 'recording.wav',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              TextButton.icon(
                                style: TextButton.styleFrom(
                                  foregroundColor: AppTheme.textPrimary,
                                  padding: const EdgeInsets.symmetric(horizontal: 8),
                                ),
                                onPressed: _togglePreviewRaw,
                                icon: Icon(
                                  _playingTag == 'raw'
                                      ? Icons.stop_circle_outlined
                                      : Icons.play_circle_outline,
                                  size: 18,
                                ),
                                label: Text(
                                  _playingTag == 'raw' ? 'ရပ်မယ်' : 'မူရင်းနားထောင်',
                                  style: const TextStyle(fontSize: 11.5),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (vm.provider == ApiProviderType.gemini) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppTheme.neonOrangeSoft.withValues(alpha: 0.6),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: vm.hasConsent
                                  ? AppTheme.neonGreen
                                  : AppTheme.neonOrange.withValues(alpha: 0.6),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    vm.hasConsent
                                        ? Icons.verified_rounded
                                        : Icons.record_voice_over_rounded,
                                    color: vm.hasConsent
                                        ? AppTheme.neonGreen
                                        : AppTheme.neonOrange,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 8),
                                  const Expanded(
                                    child: Text(
                                      'Gemini 3.8 ခွင့်ပြုချက်အသံ (Consent Audio — 5s)',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 12.5,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              const Text(
                                'Google ၏ အသံပိုင်ရှင် စစ်ဆေးမှုအတွက် အောက်ပါ စာကြောင်းကို ၅ စက္ကန့် ဖတ်ပြီး ဖမ်းပေးပါ —',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: AppTheme.textSecondary,
                                  height: 1.35,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Container(
                                padding: const EdgeInsets.all(9),
                                decoration: BoxDecoration(
                                  color: AppTheme.surfaceCard,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: AppTheme.borderSubtle),
                                ),
                                child: const SelectableText(
                                  '"$_geminiConsentScript"',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.neonGreen,
                                    height: 1.35,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 9),
                              Row(
                                children: [
                                  Expanded(
                                    child: SizedBox(
                                      height: 42,
                                      child: FilledButton.icon(
                                        style: FilledButton.styleFrom(
                                          backgroundColor:
                                              (_isRecording && _recordingTarget == 'consent')
                                                  ? AppTheme.dangerRed
                                                  : AppTheme.neonOrange,
                                          foregroundColor:
                                              (_isRecording && _recordingTarget == 'consent')
                                                  ? Colors.white
                                                  : AppTheme.bgDark,
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(11),
                                          ),
                                        ),
                                        onPressed: (_isRecording && _recordingTarget != 'consent')
                                            ? null
                                            : () => _toggleRecording(target: 'consent'),
                                        icon: Icon(
                                          (_isRecording && _recordingTarget == 'consent')
                                              ? Icons.stop_rounded
                                              : Icons.mic_rounded,
                                          size: 18,
                                        ),
                                        label: Text(
                                          (_isRecording && _recordingTarget == 'consent')
                                              ? 'ရပ်မယ် (00:${_recordSeconds.toString().padLeft(2, '0')})'
                                              : (vm.hasConsent
                                                  ? '✓ Consent ပြန်ဖမ်းမယ်'
                                                  : 'Consent Mic ဖမ်းမယ်'),
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w900,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  SizedBox(
                                    height: 42,
                                    child: OutlinedButton.icon(
                                      onPressed: _isRecording
                                          ? null
                                          : () => _pickAudioSample(isConsent: true),
                                      icon: const Icon(Icons.upload_file_rounded, size: 17),
                                      label: const Text('ဖိုင်', style: TextStyle(fontSize: 12)),
                                    ),
                                  ),
                                ],
                              ),
                              if (vm.hasConsent) ...[
                                const SizedBox(height: 6),
                                Text(
                                  '✓ သိမ်းပြီး: ${vm.consentFileName}',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.neonGreen,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),

                      // Step 3: Studio Noise-Reduction & Clarity Filter!
                      Container(
                        padding: const EdgeInsets.all(13),
                        decoration: BoxDecoration(
                          color: AppTheme.neonGreenSoft.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(15),
                          border: Border.all(color: AppTheme.neonGreen.withValues(alpha: 0.45)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Row(
                              children: [
                                Icon(Icons.auto_fix_high_rounded,
                                    color: AppTheme.neonGreen, size: 19),
                                SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    '၃။ အသံရှင်းလင်းရေး Filter (Noise Reduction)',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13,
                                      color: AppTheme.textPrimary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'ပန်ကာသံ၊ လေသံနဲ့ အခန်းဆူညံသံတွေ ဖယ်ထုတ်ပြီး အသံကြည်လင်အောင် ရှင်းပေးပါတယ်။',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: AppTheme.textSecondary,
                                height: 1.35,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                ('light', 'Light (နည်းနည်း)'),
                                ('studio', 'Studio (အကောင်းဆုံး)'),
                                ('strong', 'Strong (ဆူညံသံပြင်း)'),
                              ].map((opt) {
                                final selected = vm.filterStrength == opt.$1;
                                return InkWell(
                                  borderRadius: BorderRadius.circular(10),
                                  onTap: () => vm.setFilterStrength(opt.$1),
                                  child: Container(
                                    padding:
                                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                    decoration: BoxDecoration(
                                      color: selected
                                          ? AppTheme.neonGreen
                                          : AppTheme.surfaceCard,
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: selected
                                            ? AppTheme.neonGreen
                                            : AppTheme.borderSubtle,
                                      ),
                                    ),
                                    child: Text(
                                      opt.$2,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800,
                                        color: selected
                                            ? AppTheme.bgDark
                                            : AppTheme.textPrimary,
                                      ),
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: FilledButton.icon(
                                    style: FilledButton.styleFrom(
                                      backgroundColor: AppTheme.neonGreen,
                                      foregroundColor: AppTheme.bgDark,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                    ),
                                    onPressed: (vm.isCleaning || !vm.hasSample)
                                        ? null
                                        : () async {
                                            final preview = await vm.runNoiseFilter();
                                            if (preview != null &&
                                                preview.detectedRefText.isNotEmpty) {
                                              _refTextController.text = preview.detectedRefText;
                                            }
                                          },
                                    icon: vm.isCleaning
                                        ? const SizedBox(
                                            width: 15,
                                            height: 15,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: AppTheme.bgDark,
                                            ),
                                          )
                                        : const Icon(Icons.cleaning_services_rounded, size: 17),
                                    label: Text(
                                      vm.isCleaning
                                          ? 'အသံရှင်းနေပါသည်...'
                                          : 'အသံရှင်းပြီး စမ်းနားထောင်မယ်',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                  ),
                                ),
                                if (cleaned != null) ...[
                                  const SizedBox(width: 8),
                                  OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: AppTheme.neonGreen,
                                      side: const BorderSide(color: AppTheme.neonGreen),
                                    ),
                                    onPressed: _togglePreviewCleaned,
                                    icon: Icon(
                                      _playingTag == 'cleaned'
                                          ? Icons.stop_rounded
                                          : Icons.play_arrow_rounded,
                                      size: 18,
                                    ),
                                    label: Text(
                                      _playingTag == 'cleaned' ? 'ရပ်' : 'ဖွင့်',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),

                      // Final Neon Orange Clone CTA
                      Container(
                        height: 52,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(15),
                          boxShadow: vm.isUploading
                              ? const []
                              : [
                                  BoxShadow(
                                    color: AppTheme.neonOrange.withValues(alpha: 0.38),
                                    blurRadius: 20,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                        ),
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppTheme.neonOrange,
                            foregroundColor: AppTheme.bgDark,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(15),
                            ),
                          ),
                          onPressed: vm.isUploading
                              ? null
                              : () async {
                                  final created = await vm.submitClone(
                                    _nameController.text,
                                    refText: _refTextController.text,
                                  );
                                  if (created != null) {
                                    _nameController.clear();
                                    _showNotice(vm.successMessage ?? 'Voice Clone အောင်မြင်ပါပြီ!');
                                  } else if (vm.errorMessage != null) {
                                    _showNotice(vm.errorMessage!, isError: true);
                                  }
                                },
                          icon: vm.isUploading
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.3,
                                    color: AppTheme.bgDark,
                                  ),
                                )
                              : const Icon(Icons.auto_awesome_rounded),
                          label: Text(
                            vm.isUploading
                                ? 'Voice Clone သိမ်းနေပါသည်...'
                                : 'ကိုယ်ပိုင်အသံ ပွားယူမယ် (Voice Clone)',
                            style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w900),
                          ),
                        ),
                      ),
                      if (vm.errorMessage != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          vm.errorMessage!,
                          style: const TextStyle(color: Color(0xFFFCA5A5), fontSize: 12.5),
                        ),
                      ],
                      if (vm.successMessage != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          vm.successMessage!,
                          style: const TextStyle(
                            color: AppTheme.neonGreen,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // Saved Cloned Voices
              const Text(
                'သိမ်းထားသော ကိုယ်ပိုင်အသံများ',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
              ),
              const SizedBox(height: 10),
              if (vm.clonedVoices.isEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(22),
                    child: Column(
                      children: [
                        Icon(
                          Icons.record_voice_over_outlined,
                          size: 36,
                          color: AppTheme.neonOrange.withValues(alpha: 0.55),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'ပွားထားသော အသံ မရှိသေးပါ။',
                          style: TextStyle(color: AppTheme.textSecondary, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                )
              else
                ...vm.clonedVoices.map(
                  (cv) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Container(
                      decoration: BoxDecoration(
                        color: AppTheme.surfaceCard,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppTheme.neonOrange.withValues(alpha: 0.35)),
                      ),
                      child: ListTile(
                        leading: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: AppTheme.neonOrangeSoft,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppTheme.neonOrange.withValues(alpha: 0.6)),
                          ),
                          child: const Icon(
                            Icons.auto_awesome_rounded,
                            color: AppTheme.neonOrange,
                            size: 19,
                          ),
                        ),
                        title: Text(
                          cv.name,
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                        ),
                        subtitle: Text(
                          '${cv.provider.title} • Ready',
                          style: const TextStyle(fontSize: 11.5, color: AppTheme.textSecondary),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: AppTheme.neonOrange,
                                foregroundColor: AppTheme.bgDark,
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              ),
                              onPressed: () => widget.onUseClonedVoice(cv.toVoiceProfile()),
                              child: const Text(
                                'သုံးမယ်',
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete_outline, color: AppTheme.textSecondary),
                              onPressed: () => vm.deleteVoice(cv.id),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _EngineTile extends StatelessWidget {
  const _EngineTile({
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? AppTheme.neonOrangeSoft : AppTheme.surfaceElevated,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? AppTheme.neonOrange : AppTheme.borderSubtle,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 12,
                color: selected ? AppTheme.neonOrange : AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 10, color: AppTheme.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

class _InlineProviderKeyBox extends StatelessWidget {
  const _InlineProviderKeyBox({
    required this.provider,
    required this.isSaved,
    required this.showEditor,
    required this.isSaving,
    required this.feedbackIsError,
    required this.controller,
    required this.onOpenPortal,
    required this.onToggleEdit,
    required this.onSaveKey,
    this.maskedKey,
    this.feedback,
  });

  final ApiProviderType provider;
  final bool isSaved;
  final String? maskedKey;
  final bool showEditor;
  final bool isSaving;
  final String? feedback;
  final bool feedbackIsError;
  final TextEditingController controller;
  final VoidCallback onOpenPortal;
  final VoidCallback onToggleEdit;
  final VoidCallback onSaveKey;

  @override
  Widget build(BuildContext context) {
    final accent = isSaved ? AppTheme.neonGreen : AppTheme.neonOrange;
    final softBg = isSaved ? AppTheme.neonGreenSoft : AppTheme.neonOrangeSoft;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: softBg.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: 0.55)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                isSaved ? Icons.verified_rounded : Icons.vpn_key_rounded,
                color: accent,
                size: 18,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  isSaved
                      ? '${provider.title} Key ချိတ်ဆက်ပြီး (${maskedKey ?? '••••'})'
                      : '${provider.title} API Key ထည့်ရန် လိုအပ်ပါသည်',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: isSaved ? AppTheme.neonGreen : AppTheme.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              TextButton.icon(
                style: TextButton.styleFrom(
                  foregroundColor: accent,
                  backgroundColor: accent.withValues(alpha: 0.14),
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: onOpenPortal,
                icon: const Icon(Icons.open_in_new_rounded, size: 13),
                label: const Text(
                  'Key သွားယူ ↗',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                ),
              ),
              if (isSaved) ...[
                const SizedBox(width: 4),
                TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: AppTheme.textSecondary,
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: onToggleEdit,
                  child: Text(
                    showEditor ? 'ပိတ်' : 'ပြောင်း',
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ],
          ),
          if (showEditor) ...[
            const SizedBox(height: 6),
            Text(
              provider == ApiProviderType.gemini
                  ? 'အပေါ်က "Key သွားယူ ↗" ကိုနှိပ်ပြီး Gemini API Key ထည့်ပါ — မြန်မာလေယူလေသိမ်း ၁၀၀% ပီသတဲ့ Google Native Voice Clone ရပါမယ်။'
                  : provider == ApiProviderType.openrouter
                      ? 'Backend Server မှာ OPENROUTER_API_KEY ထည့်ထားပြီးရင် Key ထပ်ထည့်စရာမလိုဘဲ Pro Credits နဲ့ တန်းသုံးနိုင်ပါတယ် (ကိုယ်ပိုင် Key သုံးချင်ရင်တော့ "Key သွားယူ ↗" မှ ယူထည့်နိုင်ပါတယ်)။'
                      : provider == ApiProviderType.fish
                          ? 'အပေါ်က "Key သွားယူ ↗" ကိုနှိပ်ပြီး Fish Audio API Key ကူးထည့်ပါ — ငွေမဖြည့်ရသေးရင်လည်း Free Tier (s3-pro-free) နဲ့ စမ်းသုံးနိုင်ပါတယ်။'
                          : 'အပေါ်က "Key သွားယူ ↗" ကိုနှိပ်ပြီး ElevenLabs API Key ကို ကူးထည့်သိမ်းဆည်းပါ။',
              style: const TextStyle(
                fontSize: 11,
                color: AppTheme.textSecondary,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 9),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: controller,
                    obscureText: true,
                    autocorrect: false,
                    enableSuggestions: false,
                    style: const TextStyle(fontSize: 12.5),
                    decoration: InputDecoration(
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
                      hintText: '${provider.title} API Key ထည့်ပါ...',
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(11),
                        borderSide: BorderSide(color: accent, width: 1.5),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  height: 40,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: accent,
                      foregroundColor: AppTheme.bgDark,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(11),
                      ),
                    ),
                    onPressed: isSaving ? null : onSaveKey,
                    child: isSaving
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppTheme.bgDark,
                            ),
                          )
                        : const Text(
                            'သိမ်း/စစ်မယ်',
                            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900),
                          ),
                  ),
                ),
              ],
            ),
          ],
          if (feedback != null) ...[
            const SizedBox(height: 7),
            Text(
              feedback!,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: feedbackIsError ? AppTheme.dangerRed : AppTheme.neonGreen,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
