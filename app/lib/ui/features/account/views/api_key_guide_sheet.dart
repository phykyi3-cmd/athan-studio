import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../domain/models/tts_models.dart';
import '../../../core/app_theme.dart';

class ApiKeyGuideSheet extends StatelessWidget {
  const ApiKeyGuideSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surfaceCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => const ApiKeyGuideSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.74,
      minChildSize: 0.45,
      maxChildSize: 0.9,
      builder: (context, controller) {
        return ListView(
          controller: controller,
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: AppTheme.borderSubtle,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'အခမဲ့ API Key ၁ မိနစ်အတွင်း ယူနည်း',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 6),
            const Text(
              'သင့်ကိုယ်ပိုင် API Key ကို ဖုန်းထဲမှာပဲ Encrypt လုပ်သိမ်းထားပြီး ကျွန်တော်တို့ Server ပေါ် လုံးဝ မပို့ပါ။',
              style: TextStyle(fontSize: 12.5, color: AppTheme.neonGreen, height: 1.4),
            ),
            const SizedBox(height: 18),
            _GuideCard(
              badge: 'အစုံဆုံး • Key ၁ ခုတည်း (All-in-One)',
              badgeColor: AppTheme.neonGreen,
              title: '၁။ OpenRouter API Key (Gemini + ElevenLabs + Fish :free)',
              steps: const [
                'အောက်က ခလုတ်ကို နှိပ်ပြီး openrouter.ai မှာ ဝင်ကာ "Create Key" နှိပ်ပါ။',
                'Key ၁ ခုတည်းနဲ့ Fish Audio (:free) ကို အခမဲ့ စမ်းနိုင်သလို၊ Credit ဖြည့်ရင် Gemini 3.8 နဲ့ ElevenLabs v4 ပါ အကုန်သုံးနိုင်ပါတယ်။',
              ],
              actionLabel: 'OpenRouter Keys ဖွင့်မယ်',
              actionUrl: ApiProviderType.openrouter.apiKeyUrl,
            ),
            const SizedBox(height: 12),
            _GuideCard(
              badge: 'အလွယ်ဆုံး • ဘဏ်ကတ်မလို (FREE)',
              badgeColor: AppTheme.neonGreen,
              title: '၂။ Google Gemini API Key (အခမဲ့)',
              steps: const [
                'အောက်က ခလုတ်ကို နှိပ်ပြီး Google AI Studio ကို Gmail နဲ့ တန်းဝင်ပါ။',
                '"Create API Key" ကို နှိပ်ပြီး ပေါ်လာတဲ့ AIza... ကုဒ်ကို Copy ကူးပါ။',
                'Athan Studio ရဲ့ Gemini Key အကွက်မှာ Paste လုပ်ပြီး သိမ်းလိုက်ရုံပါပဲ။',
              ],
              actionLabel: 'Gemini Key စာမျက်နှာ တန်းဖွင့်မယ်',
              actionUrl: ApiProviderType.gemini.apiKeyUrl,
            ),
            const SizedBox(height: 12),
            _GuideCard(
              badge: 'မြန်မာ Voice Clone (PRO)',
              badgeColor: AppTheme.neonOrange,
              title: '၂။ Fish Audio API Key',
              steps: const [
                'အောက်က ခလုတ်ကို နှိပ်ပြီး fish.audio မှာ အကောင့်ဝင်ပါ။',
                'API Key အသစ် Create လုပ်ပြီး Copy ကူးကာ Fish Audio အကွက်မှာ ထည့်သိမ်းပါ။',
              ],
              actionLabel: 'Fish Audio API Keys ဖွင့်မယ်',
              actionUrl: ApiProviderType.fish.apiKeyUrl,
            ),
            const SizedBox(height: 12),
            _GuideCard(
              badge: 'Ultra-HD Studio (PRO)',
              badgeColor: AppTheme.neonOrange,
              title: '၃။ ElevenLabs API Key',
              steps: const [
                'ElevenLabs Settings > API Keys စာမျက်နှာသို့ တန်းသွားပြီး Key အသစ် ထုတ်ယူနိုင်ပါတယ်။',
              ],
              actionLabel: 'ElevenLabs API Keys ဖွင့်မယ်',
              actionUrl: ApiProviderType.elevenlabs.apiKeyUrl,
            ),
            const SizedBox(height: 12),
            const _GuideCard(
              badge: 'API Key မရှာချင်ဘူးလား? (PRO)',
              badgeColor: AppTheme.neonOrange,
              title: '၄။ Pro Cloud (KBZPay / WavePay)',
              steps: [
                'API Key ရှာစရာမလိုဘဲ KBZPay / WavePay Top-Up Code တစ်ချက်ဖြည့်ရုံနဲ့ Fast-Track AI အသံထုတ်ခြင်းနဲ့ Voice Cloning အားလုံး တန်းသုံးနိုင်ပါတယ်။',
              ],
            ),
            const SizedBox(height: 18),
            SizedBox(
              height: 48,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.neonGreen,
                  foregroundColor: AppTheme.bgDark,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('နားလည်ပါပြီ', style: TextStyle(fontWeight: FontWeight.w900)),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _GuideCard extends StatelessWidget {
  const _GuideCard({
    required this.badge,
    required this.badgeColor,
    required this.title,
    required this.steps,
    this.actionLabel,
    this.actionUrl,
  });

  final String badge;
  final Color badgeColor;
  final String title;
  final List<String> steps;
  final String? actionLabel;
  final String? actionUrl;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surfaceElevated,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: badgeColor.withValues(alpha: 0.32)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: badgeColor.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              badge,
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: badgeColor),
            ),
          ),
          const SizedBox(height: 8),
          Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
          const SizedBox(height: 8),
          ...steps.map(
            (s) => Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: Text(
                '• $s',
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AppTheme.textSecondary,
                  height: 1.4,
                ),
              ),
            ),
          ),
          if (actionLabel != null && actionUrl != null && actionUrl!.isNotEmpty) ...[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: badgeColor,
                  side: BorderSide(color: badgeColor.withValues(alpha: 0.55)),
                ),
                onPressed: () => launchUrl(
                  Uri.parse(actionUrl!),
                  mode: LaunchMode.externalApplication,
                ),
                icon: const Icon(Icons.open_in_new_rounded, size: 15),
                label: Text(
                  actionLabel!,
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
