import 'package:material_ui/material_ui.dart';

import '../../data/repositories/studio_repository.dart';
import '../../domain/models/tts_models.dart';
import '../core/app_theme.dart';
import 'account/view_models/account_view_model.dart';
import 'account/views/account_view.dart';
import 'studio/view_models/studio_view_model.dart';
import 'studio/views/studio_view.dart';
import 'voice_clone/view_models/voice_clone_view_model.dart';
import 'voice_clone/views/voice_clone_view.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.repository});

  final StudioRepository repository;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _tabIndex = 0;

  late final StudioViewModel _studioVm;
  late final VoiceCloneViewModel _cloneVm;
  late final AccountViewModel _accountVm;

  @override
  void initState() {
    super.initState();
    _studioVm = StudioViewModel(repository: widget.repository);
    _cloneVm = VoiceCloneViewModel(repository: widget.repository);
    _accountVm = AccountViewModel(repository: widget.repository);
    widget.repository.initialize();
  }

  @override
  void dispose() {
    _studioVm.dispose();
    _cloneVm.dispose();
    _accountVm.dispose();
    super.dispose();
  }

  void _useClonedVoiceInStudio(VoiceProfile voice) {
    _studioVm.selectVoice(voice);
    setState(() => _tabIndex = 0);
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      StudioView(
        viewModel: _studioVm,
        onOpenAccountTab: () => setState(() => _tabIndex = 2),
      ),
      VoiceCloneView(
        viewModel: _cloneVm,
        onUseClonedVoice: _useClonedVoiceInStudio,
        onOpenTopUp: () => setState(() => _tabIndex = 2),
      ),
      AccountView(viewModel: _accountVm),
    ];

    return Scaffold(
      body: IndexedStack(
        index: _tabIndex,
        children: pages,
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: AppTheme.surfaceCard,
          border: Border(top: BorderSide(color: AppTheme.borderSubtle, width: 1)),
        ),
        child: SafeArea(
          top: false,
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: AppTheme.maxContentWidth),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: _NavTab(
                        label: 'အသံထုတ်',
                        icon: Icons.graphic_eq_rounded,
                        selected: _tabIndex == 0,
                        accent: AppTheme.neonGreen,
                        softBg: AppTheme.neonGreenSoft,
                        onTap: () => setState(() => _tabIndex = 0),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _NavTab(
                        label: 'အသံပွား',
                        icon: Icons.auto_awesome_rounded,
                        selected: _tabIndex == 1,
                        accent: AppTheme.neonOrange,
                        softBg: AppTheme.neonOrangeSoft,
                        isPremium: true,
                        onTap: () => setState(() => _tabIndex = 1),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _NavTab(
                        label: 'အကောင့်/Key',
                        icon: Icons.key_rounded,
                        selected: _tabIndex == 2,
                        accent: AppTheme.neonGreen,
                        softBg: AppTheme.neonGreenSoft,
                        onTap: () => setState(() => _tabIndex = 2),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavTab extends StatelessWidget {
  const _NavTab({
    required this.label,
    required this.icon,
    required this.selected,
    required this.accent,
    required this.softBg,
    required this.onTap,
    this.isPremium = false,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final Color accent;
  final Color softBg;
  final VoidCallback onTap;
  final bool isPremium;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
        decoration: BoxDecoration(
          color: selected ? softBg : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? accent.withValues(alpha: 0.85) : Colors.transparent,
            width: 1.2,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 20,
                  color: selected
                      ? accent
                      : (isPremium
                          ? AppTheme.neonOrange.withValues(alpha: 0.72)
                          : AppTheme.textSecondary),
                ),
                if (isPremium) ...[
                  const SizedBox(width: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 4.5, vertical: 1),
                    decoration: BoxDecoration(
                      color: AppTheme.neonOrange,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Text(
                      'PRO',
                      style: TextStyle(
                        fontSize: 8.5,
                        fontWeight: FontWeight.w900,
                        color: AppTheme.bgDark,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 3),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                color: selected ? accent : AppTheme.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
