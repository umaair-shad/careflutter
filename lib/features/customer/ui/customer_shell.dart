import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/app_bottom_nav.dart';
import '../../chat/data/chat_providers.dart';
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

    final items = <NavItem>[
      (icon: LucideIcons.home, label: nav('home')),
      (icon: LucideIcons.search, label: nav('findCare')),
      (icon: LucideIcons.calendarDays, label: nav('bookings')),
      (icon: LucideIcons.messageSquare, label: t('mobile.chat.title')),
      (icon: LucideIcons.user, label: nav('account')),
    ];

    // Messages badge = conversations with unread messages (not total messages).
    // Bookings badge = active bookings. Both are 0 while loading / on error.
    final unread = ref.watch(unreadConversationCountProvider);
    final activeBookings = ref.watch(customerActiveBookingsCountProvider);
    final badges = <int>[0, 0, activeBookings, unread, 0];

    return Scaffold(
      backgroundColor: c.bg,
      body: IndexedStack(index: index, children: _tabs),
      bottomNavigationBar: AppBottomNav(
        items: items,
        index: index,
        badges: badges,
        onTap: (i) => ref.read(customerTabProvider.notifier).select(i),
      ),
    );
  }
}
