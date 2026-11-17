import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/app_bottom_nav.dart';
import '../../chat/data/chat_providers.dart';
import '../data/caregiver_providers.dart';
import 'cg_messages_screen.dart';
import 'more_screen.dart';
import 'requests_screen.dart';
import 'today_screen.dart';
import 'visits_screen.dart';

/// The caregiver app shell (post-approval): five tabs behind the shared bottom
/// navigation bar. Selected tab in [caregiverTabProvider].
class CaregiverShell extends ConsumerWidget {
  const CaregiverShell({super.key});

  static const _tabs = [
    TodayScreen(),
    RequestsScreen(),
    VisitsScreen(),
    CgMessagesScreen(),
    MoreScreen(),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final index = ref.watch(caregiverTabProvider);
    String nav(String k) => t('p4Caregiver.nav.$k');

    final items = <NavItem>[
      (icon: LucideIcons.house, label: nav('today')),
      (icon: LucideIcons.clipboardList, label: nav('requests')),
      (icon: LucideIcons.calendarDays, label: nav('visits')),
      (icon: LucideIcons.messageSquare, label: nav('messages')),
      (icon: LucideIcons.user, label: nav('account')),
    ];

    // Pending-requests badge on Requests (index 1) and unread-chat badge on
    // Messages (index 3); 0 while loading / on error.
    final pending =
        ref.watch(caregiverPendingRequestsCountProvider).asData?.value ?? 0;
    // Unread badge counts conversations, not individual messages.
    final unread = ref.watch(unreadConversationCountProvider);
    final visits = ref.watch(caregiverUpcomingVisitsCountProvider).asData?.value ?? 0;
    final badges = <int>[0, pending, visits, unread, 0];

    return Scaffold(
      backgroundColor: c.bg,
      body: IndexedStack(index: index, children: _tabs),
      bottomNavigationBar: AppBottomNav(
        items: items,
        index: index,
        badges: badges,
        onTap: (i) => ref.read(caregiverTabProvider.notifier).select(i),
      ),
    );
  }
}
