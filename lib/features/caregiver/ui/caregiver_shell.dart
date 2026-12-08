import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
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
import '../data/caregiver_providers.dart';
import 'cg_messages_screen.dart';
import 'more_screen.dart';
import 'requests_screen.dart';
import 'today_screen.dart';
import 'visits_screen.dart';

/// The caregiver app shell (post-approval): five tabs behind the shared bottom
/// navigation bar. Selected tab in [caregiverTabProvider].
class CaregiverShell extends ConsumerStatefulWidget {
  const CaregiverShell({super.key});

  @override
  ConsumerState<CaregiverShell> createState() => _CaregiverShellState();
}

class _CaregiverShellState extends ConsumerState<CaregiverShell> {
  static const _tabs = [
    TodayScreen(),
    RequestsScreen(),
    VisitsScreen(),
    CgMessagesScreen(),
    MoreScreen(),
  ];

  StreamSubscription<RealtimeEvent>? _rtSub;
  final Set<String> _shownTeleconsultIds = {};
  String? _activeCallAlertId;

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
    if (!mounted) return;
    if (event.event == 'teleconsult.call_started') {
      final data = event.data is Map
          ? Map<String, dynamic>.from(event.data as Map)
          : const <String, dynamic>{};
      final id = data['teleconsultationId']?.toString();
      if (id == null ||
          id.isEmpty ||
          _activeCallAlertId == id ||
          activeLiveKitTeleconsultId == id) {
        return;
      }
      _activeCallAlertId = id;
      final peerName = data['joinedByName']?.toString() ?? 'Patient';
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
              '$peerName joined the video consultation room. Tap Answer to join now.',
              variant: TypeVariant.body,
              color: c.text,
            ),
            actions: [
              TextButton(
                onPressed: () {
                  _activeCallAlertId = null;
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
                        .read(caregiverTeleconsultApiProvider)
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
                      try {
                        await ref
                            .read(caregiverTeleconsultApiProvider)
                            .endCall(id);
                      } catch (_) {}
                    }
                  } catch (e) {
                    if (mounted) {
                      AppToast.show(context, e.toString(), error: true);
                    }
                  } finally {
                    _activeCallAlertId = null;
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
        if (_activeCallAlertId == id) _activeCallAlertId = null;
      });
      return;
    }
    if (event.event != 'teleconsult.requested') return;
    final data = event.data is Map
        ? Map<String, dynamic>.from(event.data as Map)
        : const <String, dynamic>{};
    final id = data['teleconsultationId']?.toString();
    if (id == null || id.isEmpty || _shownTeleconsultIds.contains(id)) return;
    _shownTeleconsultIds.add(id);

    final patientName = data['patientName']?.toString() ?? 'Patient';
    final amountPaisa = (data['amount'] as num?)?.toInt() ?? 0;
    final mode = data['mode']?.toString() ?? 'INSTANT';
    final isInstant = mode == 'INSTANT';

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
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: c.brand(50),
                  borderRadius: BorderRadius.circular(Radii.md),
                ),
                child: Icon(LucideIcons.video, color: c.brand(700), size: 20),
              ),
              const SizedBox(width: Space.sm),
              Expanded(
                child: AppText(
                  isInstant
                      ? 'Incoming Teleconsult'
                      : 'New Scheduled Consult',
                  variant: TypeVariant.title,
                  weight: AppFontWeight.extrabold,
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppText(
                '$patientName booked a paid teleconsultation (PKR ${(amountPaisa / 100).round()}).',
                variant: TypeVariant.body,
                color: c.text,
              ),
              const SizedBox(height: Space.xs),
              AppText(
                isInstant
                    ? 'Accept now to open the consultation room and start the video call.'
                    : 'Open the consultation room to review details.',
                variant: TypeVariant.small,
                color: c.textMuted,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Later'),
            ),
            AppButton(
              label: isInstant ? 'Accept & Open' : 'Open Room',
              icon: LucideIcons.video,
              onPressed: () async {
                Navigator.of(ctx).pop();
                if (isInstant) {
                  try {
                    await ref
                        .read(caregiverTeleconsultApiProvider)
                        .accept(id);
                  } catch (e) {
                    if (mounted) {
                      AppToast.show(context, e.toString(), error: true);
                    }
                  }
                }
                if (mounted) context.push('/caregiver/teleconsults/$id');
              },
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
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

    final pending =
        ref.watch(caregiverPendingRequestsCountProvider).asData?.value ?? 0;
    final unread = ref.watch(unreadConversationCountProvider);
    final visits =
        ref.watch(caregiverUpcomingVisitsCountProvider).asData?.value ?? 0;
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
