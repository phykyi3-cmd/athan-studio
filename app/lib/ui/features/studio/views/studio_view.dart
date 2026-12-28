import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/tts_models.dart';
import '../../../core/app_theme.dart';
import '../../../core/widgets/audio_player_card.dart';
import '../../../core/widgets/mode_switcher_bar.dart';
import '../view_models/studio_view_model.dart';

class StudioView extends StatefulWidget {
  const StudioView({
    super.key,
    required this.viewModel,
    required this.onOpenAccountTab,
  });

  final StudioViewModel viewModel;
  final VoidCallback onOpenAccountTab;

  @override
  State<StudioView> createState() => _StudioViewState();
}

class _StudioViewState extends State<StudioView> {
  final TextEditingController _textController = TextEditingController(
    text: 'မင်္ဂလာပါ ခင်ဗျာ။ ဒီနေ့တော့ အသံ Studio နဲ့ မြန်မာစာသားကနေ သဘာဝကျတဲ့ AI အသံ ဘယ်လိုထုတ်မလဲ စမ်းကြည့်ရအောင်။',
  );

  static const _quickTemplates = [
    (
      'YouTube ပုံပြော',
      'သမိုင်းထဲက အရမ်းထူးဆန်းတဲ့ အဖြစ်အပျက်တစ်ခုကို သိပြီးပြီလား? ဒီနေ့ အတူတူ ကြည့်လိုက်ရအောင်။',
      'STORY',
    ),
    (
      'TikTok ကြော်ငြာ',
      'ဟေ့လူတို့! ဒီနေ့ ပရိုမိုးရှင်း အထူးလျှော့ဈေး ရှိတယ်နော်... အချိန်မီ လာယူလိုက်တော့!',
      'HYPE',
    ),
    (
      'ဟာသ Banter',
      'တကယ်ကြီးလားကွာ... အဲ့လိုကြီး လုပ်လိုက်တာ ငါ့မှာ ရယ်ရမလို ငိုရမလို ဖြစ်သွားပြီ!',
      'COMEDY',
    ),
  ];

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (context, _) {
        final vm = widget.viewModel;
        final isProMode = vm.mode == StudioMode.proCloud;
        final activeAccent = isProMode ? AppTheme.neonOrange : AppTheme.neonGreen;
        final activeSoft = isProMode ? AppTheme.neonOrangeSoft : AppTheme.neonGreenSoft;
        final charCount = _textController.text.trim().length;

        return StudioScaffoldBody(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Clean Hardware-Studio Header
              Row(
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: activeAccent,
                      borderRadius: BorderRadius.circular(13),
                      boxShadow: [
                        BoxShadow(
                          color: activeAccent.withValues(alpha: 0.35),
                          blurRadius: 16,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Icon(
                      isProMode ? Icons.bolt_rounded : Icons.graphic_eq_rounded,
                      color: AppTheme.bgDark,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'အသံ Studio',
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.3,
                          ),
                        ),
                        SizedBox(height: 1),
                        Text(
                          'Myanmar AI Voice & Cloning Studio',
                          style: TextStyle(fontSize: 11.5, color: AppTheme.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: widget.onOpenAccountTab,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                      decoration: BoxDecoration(
                        color: vm.account.isPro ? AppTheme.neonOrangeSoft : AppTheme.neonGreenSoft,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: vm.account.isPro ? AppTheme.neonOrange : AppTheme.neonGreen,
                          width: 1.2,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            vm.account.isPro
                                ? Icons.workspace_premium_rounded
                                : Icons.person_outline_rounded,
                            size: 15,
                            color: vm.account.isPro ? AppTheme.neonOrange : AppTheme.neonGreen,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            vm.account.isPro ? 'PRO • ${vm.account.proCredits}' : 'FREE',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: vm.account.isPro ? AppTheme.neonOrange : AppTheme.neonGreen,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Neon Green (Free) vs Neon Orange (Pro) Mode Switcher
              ModeSwitcherBar(
                selectedMode: vm.mode,
                hasByokKey: vm.hasAnyByokKey,
                proCredits: vm.account.proCredits,
                onModeChanged: vm.setMode,
              ),
              const SizedBox(height: 12),

              // Free Tip Strip (Neon Green)
              if (!isProMode && !vm.hasAnyByokKey)
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
                  decoration: BoxDecoration(
                    color: AppTheme.neonGreenSoft.withValues(alpha: 0.7),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppTheme.neonGreen.withValues(alpha: 0.38)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.tips_and_updates_outlined,
                          color: AppTheme.neonGreen, size: 18),
                      const SizedBox(width: 9),
                      const Expanded(
                        child: Text(
                          'API Key မလိုဘဲ နေ့စဉ် စာလုံး ၁,၀၀၀ မြန်မာ AI အသံ အခမဲ့ တန်းစမ်းနိုင်ပါတယ်။',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppTheme.textPrimary,
                            height: 1.35,
                          ),
                        ),
                      ),
                      TextButton(
                        style: TextButton.styleFrom(
                          foregroundColor: AppTheme.neonGreen,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        onPressed: widget.onOpenAccountTab,
                        child: const Text(
                          'Key ထည့်မယ်',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ],
                  ),
                ),

              // Script Input Console
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(15),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: activeAccent,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 8),
                              const Text(
                                'အသံပြောင်းမည့် စာသား',
                                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                              ),
                            ],
                          ),
                          TextButton.icon(
                            style: TextButton.styleFrom(
                              foregroundColor: AppTheme.textSecondary,
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            ),
                            onPressed: () {
                              _textController.clear();
                              setState(() {});
                            },
                            icon: const Icon(Icons.clear_all_rounded, size: 16),
                            label: const Text('ရှင်းမယ်', style: TextStyle(fontSize: 12)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _textController,
                        maxLines: 5,
                        minLines: 4,
                        maxLength: 5000,
                        onChanged: (_) => setState(() {}),
                        style: const TextStyle(fontSize: 14.5, height: 1.6),
                        decoration: InputDecoration(
                          hintText: 'မြန်မာစာ သို့မဟုတ် အင်္ဂလိပ်စာ ရိုက်ထည့်ပါ...',
                          counterText: '',
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(color: activeAccent, width: 1.6),
                          ),
                        ),
                      ),
                      const SizedBox(height: 11),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: _quickTemplates.map((tpl) {
                            return Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(20),
                                onTap: () {
                                  _textController.text = tpl.$2;
                                  final matchingMood = MoodPreset.defaults.firstWhere(
                                    (m) => m.id == tpl.$3,
                                    orElse: () => MoodPreset.defaults.first,
                                  );
                                  vm.selectMood(matchingMood);
                                  setState(() {});
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: AppTheme.surfaceElevated,
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(color: AppTheme.borderSubtle),
                                  ),
                                  child: Text(
                                    tpl.$1,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: AppTheme.textPrimary,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'စာလုံးရေ: $charCount / 5000',
                            style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                          ),
                          Text(
                            isProMode
                                ? 'ခန့်မှန်း: $charCount Credit (Cache ဆို 0)'
                                : 'ယနေ့ BYOK: ${vm.todayByokChars} စာလုံး',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: activeAccent,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 18),

              // Voice Selector (Standard = Neon Green, Pro/Cloned = Neon Orange)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'အသံရွေးချယ်ရန်',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
                  ),
                  Row(
                    children: [
                      _LegendDot(color: AppTheme.neonGreen, label: 'Free'),
                      const SizedBox(width: 10),
                      _LegendDot(color: AppTheme.neonOrange, label: 'Premium'),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 112,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: vm.voices.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemBuilder: (context, idx) {
                    final voice = vm.voices[idx];
                    final selected = voice.id == vm.selectedVoice.id;
                    final isPremiumVoice = voice.isCloned || voice.proOnly;
                    final accent = isPremiumVoice ? AppTheme.neonOrange : AppTheme.neonGreen;
                    final soft = isPremiumVoice ? AppTheme.neonOrangeSoft : AppTheme.neonGreenSoft;

                    return InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => vm.selectVoice(voice),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        width: 168,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: selected ? soft : AppTheme.surfaceCard,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: selected ? accent : AppTheme.borderSubtle,
                            width: selected ? 1.5 : 1,
                          ),
                          boxShadow: selected
                              ? [
                                  BoxShadow(
                                    color: accent.withValues(alpha: 0.2),
                                    blurRadius: 12,
                                    offset: const Offset(0, 3),
                                  ),
                                ]
                              : const [],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  voice.isCloned
                                      ? Icons.auto_awesome_rounded
                                      : (voice.gender == 'female'
                                          ? Icons.record_voice_over_rounded
                                          : Icons.mic_rounded),
                                  size: 16,
                                  color: selected ? accent : AppTheme.textSecondary,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    voice.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            Text(
                              voice.tagMm,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Flexible(
                                  child: Text(
                                    voice.provider.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: accent,
                                    ),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 5.5, vertical: 1.5),
                                  decoration: BoxDecoration(
                                    color: isPremiumVoice
                                        ? AppTheme.neonOrange
                                        : AppTheme.neonGreen.withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                  child: Text(
                                    isPremiumVoice ? 'PRO' : 'FREE',
                                    style: TextStyle(
                                      fontSize: 9,
                                      fontWeight: FontWeight.w900,
                                      color: isPremiumVoice
                                          ? AppTheme.bgDark
                                          : AppTheme.neonGreen,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 18),

              // Mood / Intonation Picker
              const Text(
                'လေယူလေသိမ်း / ခံစားချက်',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: MoodPreset.defaults.map((mood) {
                  final selected = mood.id == vm.selectedMood.id;
                  return InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => vm.selectMood(mood),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 140),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: selected ? activeSoft : AppTheme.surfaceCard,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: selected ? activeAccent : AppTheme.borderSubtle,
                          width: selected ? 1.3 : 1,
                        ),
                      ),
                      child: Text(
                        mood.labelMm,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                          color: selected ? activeAccent : AppTheme.textPrimary,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 20),

              // Queue Status Banner (Pro = Neon Orange, Free = Neon Green)
              if (vm.isGenerating && vm.queueProgress != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(13),
                  decoration: BoxDecoration(
                    color: activeSoft,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: activeAccent.withValues(alpha: 0.7)),
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.3,
                          color: activeAccent,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          vm.queueProgress!.status == 'queued'
                              ? 'တန်းစီအမှတ် #${vm.queueProgress!.queuePosition} • ခန့်မှန်း ${vm.queueProgress!.estimatedWaitSec} စက္ကန့် (${vm.queueProgress!.priority == 'fast_track' ? 'Pro Fast-Track' : 'Standard'})'
                              : 'AI အသံ ထုတ်လုပ်နေပါပြီ... (ခန့်မှန်း ${vm.queueProgress!.estimatedWaitSec} စက္ကန့်)',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

              // Primary Synthesize CTA
              Container(
                height: 54,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: vm.isGenerating
                      ? const []
                      : [
                          BoxShadow(
                            color: activeAccent.withValues(alpha: 0.34),
                            blurRadius: 20,
                            offset: const Offset(0, 4),
                          ),
                        ],
                ),
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: activeAccent,
                    foregroundColor: AppTheme.bgDark,
                    disabledBackgroundColor: activeAccent.withValues(alpha: 0.45),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                  onPressed: vm.isGenerating ? null : () => vm.generate(_textController.text),
                  icon: vm.isGenerating
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.4,
                            color: AppTheme.bgDark,
                          ),
                        )
                      : Icon(
                          isProMode ? Icons.bolt_rounded : Icons.play_circle_fill_rounded,
                          size: 23,
                        ),
                  label: Text(
                    vm.isGenerating
                        ? 'အသံထုတ်နေပါသည်...'
                        : (isProMode ? 'Pro Cloud ဖြင့် အသံထုတ်မယ်' : 'အသံထုတ်မယ်'),
                    style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w900),
                  ),
                ),
              ),

              if (vm.errorMessage != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.dangerRed.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppTheme.dangerRed.withValues(alpha: 0.55)),
                  ),
                  child: Text(
                    vm.errorMessage!,
                    style: const TextStyle(color: Color(0xFFFCA5A5), fontSize: 12.5),
                  ),
                ),
              ],

              if (vm.statusNote != null && vm.errorMessage == null) ...[
                const SizedBox(height: 10),
                Text(
                  vm.statusNote!,
                  style: TextStyle(
                    fontSize: 12,
                    color: activeAccent,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],

              if (vm.latestClip != null) ...[
                const SizedBox(height: 18),
                const Text(
                  'နောက်ဆုံးထုတ်ထားသော အသံ',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
                ),
                const SizedBox(height: 10),
                AudioPlayerCard(clip: vm.latestClip!),
              ],

              if (vm.history.length > 1) ...[
                const SizedBox(height: 18),
                const Text(
                  'အရင်ထုတ်ထားသော အသံများ',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
                ),
                const SizedBox(height: 10),
                ...vm.history.skip(1).take(5).map(
                      (clip) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: AudioPlayerCard(clip: clip),
                      ),
                    ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color),
        ),
      ],
    );
  }
}
