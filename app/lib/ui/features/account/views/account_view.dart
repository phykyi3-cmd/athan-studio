import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../domain/models/tts_models.dart';
import '../../../core/app_theme.dart';
import '../view_models/account_view_model.dart';
import 'api_key_guide_sheet.dart';

class AccountView extends StatefulWidget {
  const AccountView({super.key, required this.viewModel});

  final AccountViewModel viewModel;

  @override
  State<AccountView> createState() => _AccountViewState();
}

class _AccountViewState extends State<AccountView> {
  final TextEditingController _topupController = TextEditingController();
  final TextEditingController _openrouterKeyController = TextEditingController();
  final TextEditingController _geminiKeyController = TextEditingController();
  final TextEditingController _fishKeyController = TextEditingController();
  final TextEditingController _elevenKeyController = TextEditingController();

  @override
  void dispose() {
    _topupController.dispose();
    _openrouterKeyController.dispose();
    _geminiKeyController.dispose();
    _fishKeyController.dispose();
    _elevenKeyController.dispose();
    super.dispose();
  }

  Future<void> _openApiKeyPortal(ApiProviderType provider) async {
    if (provider.apiKeyUrl.isEmpty) return;
    final uri = Uri.parse(provider.apiKeyUrl);
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Browser ဖွင့်၍မရပါ — ${provider.apiKeyUrl}')),
      );
    }
  }

  Future<void> _openDevServerDialog() async {
    final ctrl = TextEditingController(text: widget.viewModel.backendUrl);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surfaceCard,
        title: const Text('Developer Server URL', style: TextStyle(fontSize: 16)),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(hintText: 'https://api.yourdomain.com'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('ပိတ်မယ်'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              widget.viewModel.reconnectServer(ctrl.text);
            },
            child: const Text('ချိတ်မယ်'),
          ),
        ],
      ),
    );
    ctrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (context, _) {
        final vm = widget.viewModel;
        final account = vm.account;

        return StudioScaffoldBody(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'အကောင့်၊ Credit နှင့် API Key',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 14),

              if (vm.feedback != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 14),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: (vm.feedbackIsError ? AppTheme.dangerRed : AppTheme.neonGreen)
                        .withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: vm.feedbackIsError ? AppTheme.dangerRed : AppTheme.neonGreen,
                    ),
                  ),
                  child: Text(
                    vm.feedback!,
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                ),

              // 1. Account & Quota Card
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  account.displayName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16.5),
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    Icon(
                                      Icons.circle,
                                      size: 8.5,
                                      color: vm.isBackendConnected
                                          ? AppTheme.neonGreen
                                          : AppTheme.neonOrange,
                                    ),
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: Text(
                                        vm.isBackendConnected
                                            ? 'Cloud Server ချိတ်ဆက်ပြီး'
                                            : 'Offline / Local BYOK Mode',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: AppTheme.textSecondary,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                            decoration: BoxDecoration(
                              color: account.isPro
                                  ? AppTheme.neonOrange
                                  : AppTheme.neonGreenSoft,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: account.isPro ? AppTheme.neonOrange : AppTheme.neonGreen,
                              ),
                            ),
                            child: Text(
                              account.isPro ? 'PRO CREATOR' : 'FREE PLAN',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w900,
                                color: account.isPro ? AppTheme.bgDark : AppTheme.neonGreen,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: _StatBox(
                              label: 'Pro Credits (Premium)',
                              value: '${account.proCredits}',
                              accent: AppTheme.neonOrange,
                              softBg: AppTheme.neonOrangeSoft,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _StatBox(
                              label: 'Free နေ့စဉ်လက်ကျန်',
                              value: '${account.dailyFreeRemaining}',
                              accent: AppTheme.neonGreen,
                              softBg: AppTheme.neonGreenSoft,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // 2. Premium KBZPay / WavePay Top-Up Card (Neon Orange Vibe)
              Container(
                decoration: BoxDecoration(
                  color: AppTheme.surfaceCard,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppTheme.neonOrange.withValues(alpha: 0.55)),
                  boxShadow: [
                    BoxShadow(
                      color: AppTheme.neonOrange.withValues(alpha: 0.1),
                      blurRadius: 20,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(7),
                            decoration: BoxDecoration(
                              color: AppTheme.neonOrange,
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: const Icon(
                              Icons.workspace_premium_rounded,
                              color: AppTheme.bgDark,
                              size: 18,
                            ),
                          ),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Text(
                              'Pro Top-Up (KBZPay / WavePay)',
                              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Premium Fast-Track Cloud TTS နဲ့ Voice Cloning ဖွင့်ရန် Top-Up Code ထည့်ပါ။ (စမ်းသပ်ကုဒ်: ATHAN-PRO-DEMO)',
                        style: TextStyle(fontSize: 12, color: AppTheme.textSecondary, height: 1.4),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _topupController,
                              textCapitalization: TextCapitalization.characters,
                              decoration: InputDecoration(
                                hintText: 'ဥပမာ - ATHAN-PRO-DEMO',
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(14),
                                  borderSide:
                                      const BorderSide(color: AppTheme.neonOrange, width: 1.6),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            height: 48,
                            child: FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: AppTheme.neonOrange,
                                foregroundColor: AppTheme.bgDark,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              onPressed: vm.isBusy
                                  ? null
                                  : () => vm.redeemCode(_topupController.text),
                              child: const Text(
                                'ဖြည့်မယ်',
                                style: TextStyle(fontWeight: FontWeight.w900),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // 3. Free BYOK Encrypted Key Vault (Neon Green Vibe)
              Container(
                decoration: BoxDecoration(
                  color: AppTheme.surfaceCard,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppTheme.neonGreen.withValues(alpha: 0.35)),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.verified_user_rounded,
                              color: AppTheme.neonGreen, size: 20),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              'ကိုယ်ပိုင် API Key (Free BYOK)',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                            ),
                          ),
                          TextButton.icon(
                            style: TextButton.styleFrom(
                              foregroundColor: AppTheme.neonGreen,
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                            ),
                            onPressed: () => ApiKeyGuideSheet.show(context),
                            icon: const Icon(Icons.help_outline_rounded, size: 16),
                            label: const Text(
                              'ယူနည်း',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                            ),
                          ),
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.all(11),
                        decoration: BoxDecoration(
                          color: AppTheme.neonGreenSoft.withValues(alpha: 0.75),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppTheme.neonGreen.withValues(alpha: 0.28)),
                        ),
                        child: Text(
                          kIsWeb
                              ? '🔒 API Key များကို ဤ Browser Link (${Uri.base.origin}) ထဲမှာပဲ သိမ်းထားပြီး Server ဆီ လုံးဝ မသိမ်းပါ။ (http:// နဲ့ https:// Link မတူရင် Browser က သီးခြားစီ သိမ်းတာမို့ HTTPS Link တစ်ခုတည်းကို အမြဲသုံးပေးပါ။)'
                              : '🔒 သင့် API Key ကို ဖုန်းထဲက Android Keystore မှာပဲ Encrypt လုပ်သိမ်းထားပြီး Server ဆီ လုံးဝ မပို့ပါ။',
                          style: const TextStyle(fontSize: 11.5, color: AppTheme.textPrimary, height: 1.4),
                        ),
                      ),
                      const SizedBox(height: 15),
                      _ByokField(
                        provider: ApiProviderType.openrouter,
                        controller: _openrouterKeyController,
                        isSaved: vm.configuredKeys[ApiProviderType.openrouter] == true,
                        maskedKey: vm.maskedKeys[ApiProviderType.openrouter],
                        isBusy: vm.isBusy,
                        badgeText: 'All-in-One',
                        accent: AppTheme.neonGreen,
                        onOpenPortal: () => _openApiKeyPortal(ApiProviderType.openrouter),
                        onSaveTest: (k) =>
                            vm.saveAndTestKey(ApiProviderType.openrouter, k, testNow: true),
                        onClear: () {
                          _openrouterKeyController.clear();
                          vm.clearKey(ApiProviderType.openrouter);
                        },
                      ),
                      const SizedBox(height: 14),
                      _ByokField(
                        provider: ApiProviderType.gemini,
                        controller: _geminiKeyController,
                        isSaved: vm.configuredKeys[ApiProviderType.gemini] == true,
                        maskedKey: vm.maskedKeys[ApiProviderType.gemini],
                        isBusy: vm.isBusy,
                        badgeText: 'အခမဲ့ ရနိုင်',
                        accent: AppTheme.neonGreen,
                        onOpenPortal: () => _openApiKeyPortal(ApiProviderType.gemini),
                        onSaveTest: (k) =>
                            vm.saveAndTestKey(ApiProviderType.gemini, k, testNow: true),
                        onClear: () {
                          _geminiKeyController.clear();
                          vm.clearKey(ApiProviderType.gemini);
                        },
                      ),
                      const SizedBox(height: 14),
                      _ByokField(
                        provider: ApiProviderType.fish,
                        controller: _fishKeyController,
                        isSaved: vm.configuredKeys[ApiProviderType.fish] == true,
                        maskedKey: vm.maskedKeys[ApiProviderType.fish],
                        isBusy: vm.isBusy,
                        badgeText: 'Cloning',
                        accent: AppTheme.neonOrange,
                        onOpenPortal: () => _openApiKeyPortal(ApiProviderType.fish),
                        onSaveTest: (k) =>
                            vm.saveAndTestKey(ApiProviderType.fish, k, testNow: true),
                        onClear: () {
                          _fishKeyController.clear();
                          vm.clearKey(ApiProviderType.fish);
                        },
                      ),
                      const SizedBox(height: 14),
                      _ByokField(
                        provider: ApiProviderType.elevenlabs,
                        controller: _elevenKeyController,
                        isSaved: vm.configuredKeys[ApiProviderType.elevenlabs] == true,
                        maskedKey: vm.maskedKeys[ApiProviderType.elevenlabs],
                        isBusy: vm.isBusy,
                        badgeText: 'Ultra-HD',
                        accent: AppTheme.neonOrange,
                        onOpenPortal: () => _openApiKeyPortal(ApiProviderType.elevenlabs),
                        onSaveTest: (k) =>
                            vm.saveAndTestKey(ApiProviderType.elevenlabs, k, testNow: true),
                        onClear: () {
                          _elevenKeyController.clear();
                          vm.clearKey(ApiProviderType.elevenlabs);
                        },
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // Clean Minimal Footer (Long-press opens hidden Developer Server URL dialog)
              GestureDetector(
                onLongPress: _openDevServerDialog,
                child: Center(
                  child: Text(
                    'Athan Studio • v1.0 • Nara Mini v1 (naraaudio.app • Apache 2.0)',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11,
                      color: AppTheme.textSecondary.withValues(alpha: 0.65),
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

class _StatBox extends StatelessWidget {
  const _StatBox({
    required this.label,
    required this.value,
    required this.accent,
    required this.softBg,
  });

  final String label;
  final String value;
  final Color accent;
  final Color softBg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: softBg.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 11, color: AppTheme.textSecondary)),
          const SizedBox(height: 5),
          Text(
            value,
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: accent),
          ),
        ],
      ),
    );
  }
}

class _ByokField extends StatelessWidget {
  const _ByokField({
    required this.provider,
    required this.controller,
    required this.isSaved,
    required this.isBusy,
    required this.accent,
    required this.onOpenPortal,
    required this.onSaveTest,
    required this.onClear,
    this.maskedKey,
    this.badgeText,
  });

  final ApiProviderType provider;
  final TextEditingController controller;
  final bool isSaved;
  final String? maskedKey;
  final bool isBusy;
  final Color accent;
  final VoidCallback onOpenPortal;
  final ValueChanged<String> onSaveTest;
  final VoidCallback onClear;
  final String? badgeText;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      provider.title,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                    ),
                  ),
                  if (badgeText != null && !isSaved) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        badgeText!,
                        style: TextStyle(
                          fontSize: 10,
                          color: accent,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                  if (isSaved) ...[
                    const SizedBox(width: 6),
                    const Text(
                      '✓ သိမ်းပြီး',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppTheme.neonGreen,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            InkWell(
              borderRadius: BorderRadius.circular(9),
              onTap: onOpenPortal,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: accent.withValues(alpha: 0.55)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Key သွားယူမယ်',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: accent,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(Icons.open_in_new_rounded, size: 13, color: accent),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 7),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                obscureText: true,
                decoration: InputDecoration(
                  hintText: isSaved
                      ? '${maskedKey ?? '••••••••'} (သိမ်းပြီး — အသစ်ပြောင်းမှသာ ရိုက်ပါ)'
                      : '${provider.title} Key ထည့်ပါ',
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(color: accent, width: 1.5),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 7),
            SizedBox(
              height: 46,
              width: 46,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: AppTheme.bgDark,
                  padding: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                ),
                onPressed: isBusy ? null : () => onSaveTest(controller.text),
                child: const Icon(Icons.check_rounded, size: 20),
              ),
            ),
            if (isSaved)
              IconButton(
                tooltip: 'Key ဖျက်မယ်',
                onPressed: isBusy ? null : onClear,
                icon: const Icon(Icons.delete_outline, color: AppTheme.dangerRed, size: 20),
              ),
          ],
        ),
      ],
    );
  }
}
