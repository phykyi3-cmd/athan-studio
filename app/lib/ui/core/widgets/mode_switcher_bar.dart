import 'package:material_ui/material_ui.dart';

import '../../../domain/models/tts_models.dart';
import '../app_theme.dart';

class ModeSwitcherBar extends StatelessWidget {
  const ModeSwitcherBar({
    super.key,
    required this.selectedMode,
    required this.hasByokKey,
    required this.proCredits,
    required this.onModeChanged,
  });

  final StudioMode selectedMode;
  final bool hasByokKey;
  final int proCredits;
  final ValueChanged<StudioMode> onModeChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: AppTheme.surfaceCard,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.borderSubtle),
      ),
      child: Row(
        children: [
          Expanded(
            child: _ModeOption(
              title: 'Free (ကိုယ်ပိုင် Key)',
              subtitle: hasByokKey ? 'BYOK ချိတ်ပြီး • အခမဲ့' : 'နေ့စဉ် အခမဲ့ / BYOK',
              icon: Icons.key_rounded,
              selected: selectedMode == StudioMode.freeByok,
              accent: AppTheme.neonGreen,
              softFill: AppTheme.neonGreenSoft,
              onTap: () => onModeChanged(StudioMode.freeByok),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: _ModeOption(
              title: 'Pro Cloud (မြန်ဆန်)',
              subtitle: 'Premium • $proCredits Credit',
              icon: Icons.bolt_rounded,
              selected: selectedMode == StudioMode.proCloud,
              accent: AppTheme.neonOrange,
              softFill: AppTheme.neonOrangeSoft,
              onTap: () => onModeChanged(StudioMode.proCloud),
            ),
          ),
        ],
      ),
    );
  }
}

class _ModeOption extends StatelessWidget {
  const _ModeOption({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.accent,
    required this.softFill,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final Color accent;
  final Color softFill;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(13),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 11),
        decoration: BoxDecoration(
          color: selected ? softFill : Colors.transparent,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(
            color: selected ? accent : Colors.transparent,
            width: 1.4,
          ),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: accent.withValues(alpha: 0.22),
                    blurRadius: 14,
                    offset: const Offset(0, 2),
                  ),
                ]
              : const [],
        ),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: selected ? accent : AppTheme.surfaceElevated,
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(
                icon,
                size: 17,
                color: selected ? AppTheme.bgDark : AppTheme.textSecondary,
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: selected ? AppTheme.textPrimary : AppTheme.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      color: selected ? accent : AppTheme.textSecondary.withValues(alpha: 0.72),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
