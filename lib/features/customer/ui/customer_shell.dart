import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/care_colors.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../shared/widgets/app_text.dart';
import '../data/customer_providers.dart';
import 'account_screen.dart';
import 'bookings_screen.dart';
import 'find_care_screen.dart';
import 'home_screen.dart';
import 'messages_screen.dart';

/// The customer app shell: five tabs behind a custom bottom navigation bar.
/// The selected tab lives in [customerTabProvider] so any screen can switch.
class CustomerShell extends ConsumerWidget {
  const CustomerShell({super.key});

  static const _tabs = [
    HomeScreen(),
    FindCareScreen(),
    BookingsScreen(),
    MessagesScreen(),
    AccountScreen(),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final index = ref.watch(customerTabProvider);
    String nav(String k) => t('customerA.shell.nav.$k');

    final items = <({IconData icon, String label})>[
      (icon: LucideIcons.home, label: nav('home')),
      (icon: LucideIcons.search, label: nav('findCare')),
      (icon: LucideIcons.calendarDays, label: nav('bookings')),
      (icon: LucideIcons.messageSquare, label: t('mobile.chat.title')),
      (icon: LucideIcons.user, label: nav('account')),
    ];

    return Scaffold(
      backgroundColor: c.bg,
      body: IndexedStack(index: index, children: _tabs),
      bottomNavigationBar: _BottomBar(
        items: items,
        index: index,
        onTap: (i) => ref.read(customerTabProvider.notifier).select(i),
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar(
      {required this.items, required this.index, required this.onTap});
  final List<({IconData icon, String label})> items;
  final int index;
  final ValueChanged<int> onTap;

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
  });
  final IconData icon;
  final String label;
  final bool selected;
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
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding:
                const EdgeInsets.symmetric(horizontal: Space.lg, vertical: 5),
            decoration: BoxDecoration(
              color: selected ? c.brand(50) : Colors.transparent,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Icon(icon, size: 22, color: color),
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
