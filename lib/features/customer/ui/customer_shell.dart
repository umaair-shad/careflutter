import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/realtime/realtime_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_bottom_nav.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/toast.dart';
import '../../chat/data/chat_providers.dart';
import '../../teleconsultation/data/teleconsult_api.dart';
import '../../teleconsultation/ui/livekit_call_screen.dart';
import '../data/customer_providers.dart';
import 'account_screen.dart';
import 'bookings_screen.dart';
import 'find_care_screen.dart';
import 'home_screen.dart';
import 'messages_screen.dart';

/// The customer app shell: five tabs behind a custom bottom navigation bar.
/// Also listens globally for `teleconsult.call_started` so when a doctor starts
/// a LiveKit video consultation, the customer immediately gets an incoming call dialog.
class CustomerShell extends ConsumerStatefulWidget {
  const CustomerShell({super.key});

  @override
  ConsumerState<CustomerShell> createState() => _CustomerShellState();
}

class _CustomerShellState extends ConsumerState<CustomerShell> {
  static const _tabs = [
    HomeScreen(),
    FindCareScreen(),
    BookingsScreen(),
    MessagesScreen(),
    AccountScreen(),
  ];

  StreamSubscription<RealtimeEvent>? _rtSub;
  String? _activeAlertId;

  @override
  void initState() {
    super.initState();
    _rtSub = ref
        .read(realtimeServiceProvider)
        .events
        .listen(_onRealtimeEvent);
  }

  @override
  void dispose() {
    _rtSub?.cancel();
    super.dispose();
  }

  void _onRealtimeEvent(RealtimeEvent event) {
    if (!mounted || event.event != 'teleconsult.call_started') return;
    final data = event.data is Map
        ? Map<String, dynamic>.from(event.data as Map)
        : const <String, dynamic>{};
    final id = data['teleconsultationId']?.toString();
    if (id == null ||
        id.isEmpty ||
        _activeAlertId == id ||
        activeLiveKitTeleconsultId == id) {
      return;
    }
    _activeAlertId = id;
    final peerName = data['joinedByName']?.toString() ?? 'Doctor';
    unawaited(HapticFeedback.heavyImpact());
    final vibeTimer = Timer.periodic(
      const Duration(seconds: 2),
      (_) => HapticFeedback.heavyImpact(),
    );
    var dialogOpen = true;
    final autoDismiss = Timer(const Duration(seconds: 55), () {
      if (dialogOpen && mounted) {
        Navigator.of(context, rootNavigator: true).maybePop();
      }
    });

    showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) {
        final c = ctx.care;
        return AlertDialog(
          backgroundColor: c.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.xl),
          ),
          title: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: c.brand(50),
                  borderRadius: BorderRadius.circular(Radii.md),
                ),
                child: Icon(LucideIcons.video, color: c.brand(700), size: 22),
              ),
              const SizedBox(width: Space.sm),
              const Expanded(
                child: AppText(
                  'Incoming Video Call',
                  variant: TypeVariant.title,
                  weight: AppFontWeight.extrabold,
                ),
              ),
            ],
          ),
          content: AppText(
            '$peerName started your video consultation room. Tap Answer to join now.',
            variant: TypeVariant.body,
            color: c.text,
          ),
          actions: [
            TextButton(
              onPressed: () {
                _activeAlertId = null;
                Navigator.of(ctx).pop();
              },
              child: const Text('Decline'),
            ),
            AppButton(
              label: 'Answer & Join',
              icon: LucideIcons.video,
              onPressed: () async {
                Navigator.of(ctx).pop();
                try {
                  final creds = await ref
                      .read(customerTeleconsultApiProvider)
                      .getVideoToken(id);
                  if (!mounted) return;
                  final url = creds['url']?.toString() ?? '';
                  final token = creds['token']?.toString() ?? '';
                  if (url.isNotEmpty && token.isNotEmpty) {
                    await Navigator.of(context, rootNavigator: true).push(
                      MaterialPageRoute<void>(
                        fullscreenDialog: true,
                        builder: (_) => LiveKitTeleconsultCallScreen(
                          teleconsultationId: id,
                          serverUrl: url,
                          token: token,
                          peerName: peerName,
                        ),
                      ),
                    );
                  }
                } catch (e) {
                  if (mounted) {
                    AppToast.show(context, e.toString(), error: true);
                  }
                } finally {
                  _activeAlertId = null;
                }
              },
            ),
          ],
        );
      },
    ).then((_) {
      dialogOpen = false;
      vibeTimer.cancel();
      autoDismiss.cancel();
      if (_activeAlertId == id) _activeAlertId = null;
    });
  }

  @override
  Widget build(BuildContext context) {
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
