import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/spacing.dart';
import '../../core/theme/typography.dart';
import 'app_text.dart';

typedef NavItem = ({IconData icon, String label});

/// The shared custom bottom navigation bar (teal selected pill), used by both
/// the customer and caregiver shells.
class AppBottomNav extends StatelessWidget {
  const AppBottomNav({
    super.key,
    required this.items,
    required this.index,
    required this.onTap,
    this.badges,
  });

  final List<NavItem> items;
  final int index;
  final ValueChanged<int> onTap;

  /// Optional per-tab count badges, aligned to [items] by position. A value of
  /// 0 (or a shorter/absent list) shows no badge; values above 9 render as "9+".
  final List<int>? badges;

  int _badgeAt(int i) {
    final b = badges;
    return (b != null && i < b.length) ? b[i] : 0;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(top: BorderSide(color: c.border)),
        boxShadow: [
          BoxShadow(
              color: c.shadow.withValues(alpha: 0.06),
              blurRadius: 16,
              offset: const Offset(0, -2)),
        ],
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 62,
          child: Row(
            children: [
              for (var i = 0; i < items.length; i++)
                Expanded(
                  child: _NavItem(
                    icon: items[i].icon,
                    label: items[i].label,
                    selected: i == index,
                    badge: _badgeAt(i),
                    onTap: () => onTap(i),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.badge = 0,
  });
  final IconData icon;
  final String label;
  final bool selected;
  final int badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final color = selected ? c.brand(700) : c.textMuted;
    return InkResponse(
      onTap: onTap,
      radius: 40,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(
                    horizontal: Space.lg, vertical: 5),
                decoration: BoxDecoration(
                  color: selected ? c.brand(50) : Colors.transparent,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Icon(icon, size: 22, color: color),
              ),
              if (badge > 0)
                Positioned(
                  right: -1,
                  top: -5,
                  child: _NavBadge(count: badge),
                ),
            ],
          ),
          const SizedBox(height: 3),
          AppText(label,
              variant: TypeVariant.caption,
              weight: selected ? AppFontWeight.bold : AppFontWeight.medium,
              color: color,
              maxLines: 1),
        ],
      ),
    );
  }
}

/// A small danger pill carrying a tab's count ("9+" above nine), ringed in the
/// surface colour so it reads cleanly over the active-tab chip.
class _NavBadge extends StatelessWidget {
  const _NavBadge({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
      padding: const EdgeInsets.symmetric(horizontal: 5),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: c.danger,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: c.surface, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: c.danger.withValues(alpha: 0.35),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: AppText(
        count > 9 ? '9+' : '$count',
        variant: TypeVariant.caption,
        weight: AppFontWeight.extrabold,
        numeric: true,
        maxLines: 1,
        color: const Color(0xFFFFFFFF),
      ),
    );
  }
}
