import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/translate.dart';
import '../../../core/realtime/realtime_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/care_colors.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../core/util/time_format.dart';
import '../../../shared/motion/press_scale.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_sheet.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/home_header.dart';
import '../../../shared/widgets/states.dart';
import '../../auth/state/auth_controller.dart';
import '../data/customer_providers.dart';
import '../domain/address.dart';
import '../domain/booking.dart';
import '../domain/customer_enums.dart';
import '../domain/visit.dart';
import '../domain/visit_location.dart';
import 'emergency_screen.dart' show EmergencyRouteArgs;

/// Six quick-care service tiles (3x2 grid) matching the customer home mockup.
const _services = [
  (
    specialty: Specialty.doctor,
    labelKey: 'mobileCustomer.home.serviceDoctor',
    icon: LucideIcons.heartPulse,
  ),
  (
    specialty: Specialty.nursing,
    labelKey: 'mobileCustomer.home.serviceNursing',
    icon: LucideIcons.stethoscope,
  ),
  (
    specialty: Specialty.physiotherapy,
    labelKey: 'mobileCustomer.home.servicePhysio',
    icon: LucideIcons.activity,
  ),
  (
    specialty: Specialty.postSurgeryCare,
    labelKey: 'mobileCustomer.home.servicePostOp',
    icon: LucideIcons.heartHandshake,
  ),
  (
    specialty: Specialty.elderlyCare,
    labelKey: 'mobileCustomer.home.serviceElderly',
    icon: LucideIcons.accessibility,
  ),
  (
    specialty: null,
    labelKey: 'p4Customer.home.quickCare.allServices',
    icon: LucideIcons.layoutGrid,
  ),
];

String _period() {
  final h = DateTime.now().hour;
  return h < 12 ? 'morning' : h < 17 ? 'afternoon' : 'evening';
}

/// Customer home: greeting hero with address dropdown, quick-care service card,
/// where/when booking fields, pill CTA, and upcoming visits.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  String? _addressId;

  Future<void> _openWhereSheet(Translate t, List<Address> addresses) async {
    final picked = await showAppSheet<({String? addressId, bool add})>(
      context: context,
      title: t('p4Customer.home.quickCare.whereSheetTitle'),
      body: (sheetCtx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < addresses.length; i++) ...[
            if (i > 0) const SizedBox(height: Space.sm),
            _SheetOptionRow(
              icon: LucideIcons.mapPin,
              title: (addresses[i].label?.isNotEmpty == true)
                  ? addresses[i].label!
                  : addresses[i].city,
              subtitle: addresses[i].addressLine.isEmpty
                  ? addresses[i].city
                  : '${addresses[i].addressLine}, ${addresses[i].city}',
              selected: (_addressId ?? addresses.first.id) == addresses[i].id,
              onTap: () => Navigator.of(sheetCtx)
                  .pop((addressId: addresses[i].id, add: false)),
            ),
          ],
          if (addresses.isNotEmpty) const SizedBox(height: Space.md),
          AppButton(
            label: t('p4Customer.home.quickCare.addNewAddress'),
            variant: ButtonVariant.secondary,
            icon: LucideIcons.plus,
            block: true,
            onPressed: () =>
                Navigator.of(sheetCtx).pop((addressId: null, add: true)),
          ),
        ],
      ),
    );
    if (picked == null || !mounted) return;
    if (picked.add) {
      final newId = await context.push<String>('/customer/address-form');
      if (mounted) {
        ref.invalidate(customerAddressesProvider);
        if (newId != null && newId.isNotEmpty) {
          setState(() => _addressId = newId);
          ref.read(customerQuickDraftProvider.notifier).update(addressId: newId);
        }
      }
      return;
    }
    setState(() => _addressId = picked.addressId);
    ref
        .read(customerQuickDraftProvider.notifier)
        .update(addressId: picked.addressId);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final me = ref.watch(authControllerProvider.select((s) => s.me));
    final unread = ref.watch(customerUnreadCountProvider).value ?? 0;
    final addresses =
        ref.watch(customerAddressesProvider).asData?.value ?? const <Address>[];

    Address? resolvedAddress;
    if (addresses.isNotEmpty) {
      resolvedAddress = addresses.firstWhere(
        (a) => a.id == _addressId,
        orElse: () => addresses.first,
      );
    }

    final headerAddressLabel = resolvedAddress != null
        ? ((resolvedAddress.label?.isNotEmpty == true)
            ? '${resolvedAddress.label!}, ${resolvedAddress.city}'
            : resolvedAddress.city)
        : 'Lahore';

    return RefreshIndicator(
      color: c.brand(700),
      onRefresh: () async {
        ref.invalidate(customerBookingsProvider);
        ref.invalidate(customerAddressesProvider);
        ref.invalidate(customerPatientsProvider);
        ref.invalidate(customerUnreadCountProvider);
        await Future.wait([
          ref.read(authControllerProvider.notifier).reloadMe(),
          ref
              .read(customerBookingsProvider.future)
              .catchError((_) => <CustomerBookingListItem>[]),
        ]);
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        children: [
          HomeHeader(
            name: me?.fullName.trim() ?? '',
            greeting: t('customerA.home.greeting', {'period': _period()}),
            subtitle: '',
            unreadCount: unread,
            topPadding: MediaQuery.of(context).padding.top,
            notificationRoute: '/customer/notifications',
            trailingAction: _HeaderAddressPill(
              label: headerAddressLabel,
              onTap: () => _openWhereSheet(t, addresses),
            ),
          ),
          Padding(
              padding:
                  const EdgeInsets.fromLTRB(Space.lg, Space.lg, Space.lg, Space.xxl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _ActiveVisitBanner(t: t),
                  _QuickCareCard(
                    t: t,
                    resolvedAddress: resolvedAddress,
                    onPickWhere: () => _openWhereSheet(t, addresses),
                    onSeeAll: () {
                      ref
                          .read(customerSpecialtyFilterProvider.notifier)
                          .select(null);
                      ref.read(customerTabProvider.notifier).select(1);
                    },
                    onUrgent: (sp, addrId) => context.push(
                      '/customer/emergency',
                      extra: EmergencyRouteArgs(
                        specialty: sp,
                        addressId: addrId,
                      ),
                    ),
                    onSchedule: (sp, addrId, date, timeFrom, timeTo) {
                      ref.read(customerQuickDraftProvider.notifier).update(
                            addressId: addrId,
                            date: date,
                            timeFrom: timeFrom,
                            timeTo: timeTo,
                          );
                      ref
                          .read(customerSpecialtyFilterProvider.notifier)
                          .select(sp);
                      ref.read(customerTabProvider.notifier).select(1);
                    },
                  ),
                  _OnboardPatientCard(t: t),
                  const SizedBox(height: Space.lg),
                  SectionHeader(
                    title: t('p4Customer.home.upcomingTitle'),
                    bottomPadding: 4,
                    action: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: InkWell(
                        onTap: () =>
                            ref.read(customerTabProvider.notifier).select(2),
                        child: AppText(t('p4Customer.home.seeAll'),
                            variant: TypeVariant.small,
                            weight: AppFontWeight.bold,
                            color: c.brand(700)),
                      ),
                    ),
                  ),
                  _UpcomingVisits(t: t),
                ],
              ),
          ),
        ],
      ),
    );
  }
}

class _HeaderAddressPill extends StatelessWidget {
  const _HeaderAddressPill({
    required this.label,
    required this.onTap,
  });

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return PressScale(
      onTap: onTap,
      scale: 0.97,
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: c.isDark ? c.headerControl : Colors.white,
          borderRadius: BorderRadius.circular(Radii.pill),
          border: Border.all(
            color: c.isDark
                ? c.headerControlBorder
                : c.border.withValues(alpha: 0.7),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: c.isDark ? 0.2 : 0.06),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              LucideIcons.mapPin,
              size: 16,
              color: c.brand(700),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: AppText(
                label,
                variant: TypeVariant.small,
                weight: AppFontWeight.bold,
                color: c.headerOn,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 4),
            Icon(LucideIcons.chevronDown, size: 15, color: c.headerMuted),
          ],
        ),
      ),
    );
  }
}

/// Top-of-home quick-care booking section:
/// 1. 3x2 service picker card ("What care do you need?")
/// 2. Where (saved address) + When (Right now Urgent / Schedule) card
/// 3. Full-width pill CTA ("Find a Professional" / "Find Urgent Care Now")
class _QuickCareCard extends StatefulWidget {
  const _QuickCareCard({
    required this.t,
    required this.resolvedAddress,
    required this.onPickWhere,
    required this.onSeeAll,
    required this.onUrgent,
    required this.onSchedule,
  });

  final Translate t;
  final Address? resolvedAddress;
  final VoidCallback onPickWhere;
  final VoidCallback onSeeAll;
  final void Function(Specialty? specialty, String? addressId) onUrgent;
  final void Function(
    Specialty? specialty,
    String? addressId,
    DateTime date,
    String? timeFrom,
    String? timeTo,
  ) onSchedule;

  @override
  State<_QuickCareCard> createState() => _QuickCareCardState();
}

class _QuickCareCardState extends State<_QuickCareCard> {
  Specialty? _selected = Specialty.doctor;
  bool _urgent = false;
  DateTime _scheduleDate = DateTime.now();
  TimeOfDay? _timeFrom;
  TimeOfDay? _timeTo;

  /// One-tap windows, so the customer never has to dial individual minutes.
  static const _quickSlots = [
    TimeOfDay(hour: 8, minute: 0),
    TimeOfDay(hour: 9, minute: 0),
    TimeOfDay(hour: 10, minute: 0),
    TimeOfDay(hour: 11, minute: 0),
    TimeOfDay(hour: 12, minute: 0),
    TimeOfDay(hour: 14, minute: 0),
    TimeOfDay(hour: 16, minute: 0),
    TimeOfDay(hour: 18, minute: 0),
    TimeOfDay(hour: 20, minute: 0),
  ];

  String _hhmm(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  int _toMinutes(TimeOfDay t) => t.hour * 60 + t.minute;

  (TimeOfDay, TimeOfDay) _defaultWindowFor(DateTime d) {
    final now = DateTime.now();
    final isToday =
        d.year == now.year && d.month == now.month && d.day == now.day;
    if (isToday) {
      // At least 10 minutes ahead, rounded up to the next 5-min multiple so the
      // time never turns stale while the user completes the booking.
      final buffered = now.add(const Duration(minutes: 10));
      final rem = buffered.minute % 5;
      final addMin = rem == 0 ? 0 : (5 - rem);
      final fromDt = DateTime(
        buffered.year,
        buffered.month,
        buffered.day,
        buffered.hour,
        buffered.minute,
      ).add(Duration(minutes: addMin));
      if (fromDt.day != now.day) {
        return (
          const TimeOfDay(hour: 23, minute: 50),
          const TimeOfDay(hour: 23, minute: 59),
        );
      }
      final toDt = fromDt.add(const Duration(hours: 1));
      return (
        TimeOfDay(hour: fromDt.hour, minute: fromDt.minute),
        toDt.day != now.day
            ? const TimeOfDay(hour: 23, minute: 59)
            : TimeOfDay(hour: toDt.hour, minute: toDt.minute),
      );
    }
    return (
      const TimeOfDay(hour: 10, minute: 0),
      const TimeOfDay(hour: 11, minute: 0),
    );
  }

  String _formatWhenValue(Translate t) {
    if (_urgent) {
      return '${t('p4Customer.home.quickCare.today')} · ${t('p4Customer.home.quickCare.rightNow')}';
    }
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final d = DateTime(
        _scheduleDate.year, _scheduleDate.month, _scheduleDate.day);
    final diff = d.difference(today).inDays;
    final String dayStr;
    if (diff == 0) {
      dayStr = t('p4Customer.home.quickCare.today');
    } else if (diff == 1) {
      dayStr = t('p4Customer.home.quickCare.tomorrow');
    } else {
      const m = [
        'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
        'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
      ];
      dayStr = '${d.day} ${m[d.month - 1]}';
    }
    if (_timeFrom == null || _timeTo == null) return dayStr;
    return '$dayStr · ${formatTimeOfDay12(_timeFrom!)} – ${formatTimeOfDay12(_timeTo!)}';
  }

  Future<void> _openWhenSheet() async {
    final t = widget.t;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = today.add(const Duration(days: 1));

    var tempUrgent = _urgent;
    var tempDate = _scheduleDate;
    final def = _defaultWindowFor(tempDate);
    var tempFrom = _timeFrom ?? def.$1;
    var tempTo = _timeTo ?? def.$2;

    final result = await showAppSheet<
        ({bool urgent, DateTime date, TimeOfDay from, TimeOfDay to})>(
      context: context,
      title: t('p4Customer.home.quickCare.whenSheetTitle'),
      body: (sheetCtx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final c = ctx.care;
          final pickedDay =
              DateTime(tempDate.year, tempDate.month, tempDate.day);
          final isToday = pickedDay == today;
          final isTomorrow = pickedDay == tomorrow;

          Widget timeBox(
            String label,
            TimeOfDay val,
            ValueChanged<TimeOfDay> onPick,
          ) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppText(
                  label,
                  variant: TypeVariant.caption,
                  weight: AppFontWeight.semibold,
                  color: c.textMuted,
                ),
                const SizedBox(height: 4),
                InkWell(
                  borderRadius: BorderRadius.circular(Radii.md),
                  onTap: () async {
                    final picked = await showTimePicker(
                      context: ctx,
                      initialTime: val,
                      builder: (pCtx, child) => Directionality(
                        textDirection: TextDirection.ltr,
                        child: child ?? const SizedBox.shrink(),
                      ),
                    );
                    if (picked != null) onPick(picked);
                  },
                  child: Container(
                    height: 46,
                    padding: const EdgeInsets.symmetric(horizontal: Space.md),
                    decoration: BoxDecoration(
                      color: c.surfaceMuted,
                      borderRadius: BorderRadius.circular(Radii.md),
                      border: Border.all(color: c.border),
                    ),
                    child: Row(
                      children: [
                        Icon(LucideIcons.clock, size: 16, color: c.brand(700)),
                        const SizedBox(width: 6),
                        Expanded(
                          child: AppText(
                            formatTimeOfDay12(val),
                            variant: TypeVariant.small,
                            weight: AppFontWeight.bold,
                            maxLines: 1,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          }

          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Option 1: Urgent / Right Now (Today only — tap to select or deselect)
              PressScale(
                onTap: () {
                  if (tempUrgent) {
                    setLocal(() => tempUrgent = false);
                  } else {
                    Navigator.of(sheetCtx).pop(
                      (urgent: true, date: today, from: tempFrom, to: tempTo),
                    );
                  }
                },
                scale: 0.98,
                child: Container(
                  padding: const EdgeInsets.all(Space.md),
                  decoration: BoxDecoration(
                    color: c.dangerSoft,
                    borderRadius: BorderRadius.circular(Radii.lg),
                    border: Border.all(
                      color: tempUrgent ? c.danger : c.feedback('danger200'),
                      width: tempUrgent ? 2 : 1,
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: c.danger,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(LucideIcons.siren,
                            color: Colors.white, size: 20),
                      ),
                      const SizedBox(width: Space.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AppText(
                              '${t('p4Customer.home.quickCare.today')} · ${t('p4Customer.home.quickCare.rightNow')}',
                              weight: AppFontWeight.extrabold,
                              color: c.feedback('danger700'),
                            ),
                            AppText(
                              t('p4Customer.home.quickCare.rightNowSub'),
                              variant: TypeVariant.small,
                              color: c.danger,
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        tempUrgent
                            ? LucideIcons.circleCheck
                            : LucideIcons.chevronRight,
                        color: c.danger,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: Space.lg),
              // Option 2: Schedule date & specific From / To time (web parity)
              AppText(
                t('p4Customer.home.quickCare.schedule'),
                variant: TypeVariant.body,
                weight: AppFontWeight.bold,
              ),
              const SizedBox(height: Space.sm),
              Wrap(
                spacing: Space.sm,
                runSpacing: Space.sm,
                children: [
                  _MiniChoiceChip(
                    label: t('p4Customer.home.quickCare.today'),
                    selected: !tempUrgent && isToday,
                    onTap: () => setLocal(() {
                      tempUrgent = false;
                      tempDate = today;
                      final w = _defaultWindowFor(today);
                      tempFrom = w.$1;
                      tempTo = w.$2;
                    }),
                  ),
                  _MiniChoiceChip(
                    label: t('p4Customer.home.quickCare.tomorrow'),
                    selected: !tempUrgent && isTomorrow,
                    onTap: () => setLocal(() {
                      tempUrgent = false;
                      tempDate = tomorrow;
                      final w = _defaultWindowFor(tomorrow);
                      tempFrom = w.$1;
                      tempTo = w.$2;
                    }),
                  ),
                  _MiniChoiceChip(
                    label: (!isToday && !isTomorrow)
                        ? '${pickedDay.day}/${pickedDay.month}'
                        : t('p4Customer.home.quickCare.pickDate'),
                    icon: LucideIcons.calendar,
                    selected: !tempUrgent && !isToday && !isTomorrow,
                    onTap: () async {
                      final d = await showDatePicker(
                        context: ctx,
                        initialDate:
                            pickedDay.isBefore(today) ? today : pickedDay,
                        firstDate: today,
                        lastDate: today.add(const Duration(days: 60)),
                      );
                      if (d != null) {
                        setLocal(() {
                          tempUrgent = false;
                          tempDate = d;
                          final w = _defaultWindowFor(d);
                          tempFrom = w.$1;
                          tempTo = w.$2;
                        });
                      }
                    },
                  ),
                ],
              ),
              const SizedBox(height: Space.md),
              Row(
                children: [
                  Expanded(
                    child: timeBox(
                      t('p4Pay.book.from'),
                      tempFrom,
                      (picked) => setLocal(() {
                        tempUrgent = false;
                        tempFrom = picked;
                        if (_toMinutes(tempTo) <= _toMinutes(picked)) {
                          final endMin =
                              (_toMinutes(picked) + 60).clamp(0, 23 * 60 + 59);
                          tempTo = TimeOfDay(
                              hour: endMin ~/ 60, minute: endMin % 60);
                        }
                      }),
                    ),
                  ),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: timeBox(
                      t('p4Pay.book.to'),
                      tempTo,
                      (picked) => setLocal(() {
                        tempUrgent = false;
                        tempTo = picked;
                      }),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Space.sm),
              Wrap(
                spacing: Space.sm,
                runSpacing: Space.sm,
                children: [
                  for (final slot in _quickSlots)
                    _MiniChoiceChip(
                      label: formatTimeOfDay12(slot),
                      selected: tempFrom == slot,
                      onTap: () => setLocal(() {
                        tempUrgent = false;
                        tempFrom = slot;
                        final endMin =
                            (_toMinutes(slot) + 60).clamp(0, 23 * 60 + 59);
                        tempTo = TimeOfDay(
                            hour: endMin ~/ 60, minute: endMin % 60);
                      }),
                    ),
                ],
              ),
              const SizedBox(height: Space.lg),
              AppButton(
                label: t('p4Customer.home.quickCare.confirmSchedule'),
                icon: LucideIcons.calendarCheck,
                block: true,
                onPressed: () => Navigator.of(sheetCtx).pop((
                  urgent: false,
                  date: tempDate,
                  from: tempFrom,
                  to: tempTo,
                )),
              ),
            ],
          );
        },
      ),
    );

    if (result == null || !mounted) return;
    setState(() {
      _urgent = result.urgent;
      _scheduleDate = result.date;
      _timeFrom = result.urgent ? null : result.from;
      _timeTo = result.urgent ? null : result.to;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final t = widget.t;
    final resolvedAddress = widget.resolvedAddress;

    final whereTitle = resolvedAddress != null
        ? ((resolvedAddress.label?.isNotEmpty == true)
            ? resolvedAddress.label!
            : resolvedAddress.city)
        : t('p4Customer.home.quickCare.whereFallback');

    final whereSub = resolvedAddress != null
        ? (resolvedAddress.addressLine.isEmpty
            ? t('p4Customer.home.quickCare.whereSavedHint')
            : '${resolvedAddress.addressLine}, ${resolvedAddress.city}')
        : t('p4Customer.home.quickCare.whereSavedHint');

    final cardShadow = [
      BoxShadow(
        color: Colors.black.withValues(alpha: c.isDark ? 0.24 : 0.045),
        blurRadius: 18,
        offset: const Offset(0, 6),
      ),
    ];

    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.xl),
        border: Border.all(color: c.border),
        boxShadow: cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Header ("What care do you need?" + subtitle + See all)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppText(
                      t('p4Customer.home.quickCare.title'),
                      variant: TypeVariant.lead,
                      weight: AppFontWeight.extrabold,
                    ),
                    const SizedBox(height: 2),
                    AppText(
                      t('p4Customer.home.quickCare.subtitle'),
                      variant: TypeVariant.caption,
                      color: c.textMuted,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: Space.sm),
              InkWell(
                onTap: widget.onSeeAll,
                borderRadius: BorderRadius.circular(Radii.pill),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppText(
                        t('p4Customer.home.seeAll'),
                        variant: TypeVariant.caption,
                        weight: AppFontWeight.bold,
                        color: c.brand(700),
                      ),
                      const SizedBox(width: 3),
                      Icon(LucideIcons.arrowRight,
                          size: 13, color: c.brand(700)),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.md),
          // 2. Single-row horizontal service strip (all existing services)
          SizedBox(
            height: 76,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _services.length,
              separatorBuilder: (_, _) => const SizedBox(width: Space.xs + 2),
              itemBuilder: (_, i) {
                final s = _services[i];
                return _ServiceGridTile(
                  icon: s.icon,
                  label: t(s.labelKey),
                  selected: _selected == s.specialty,
                  onTap: () => setState(() => _selected = s.specialty),
                );
              },
            ),
          ),
          const SizedBox(height: Space.md),
          Divider(height: 1, thickness: 1, color: c.border),
          // 3. Where row
          _QuickFieldRow(
            icon: LucideIcons.mapPin,
            iconFg: c.brand(700),
            value: whereTitle,
            subtitle: whereSub,
            onTap: widget.onPickWhere,
          ),
          Divider(height: 1, thickness: 1, color: c.border),
          // 4. When row
          _QuickFieldRow(
            icon: _urgent ? LucideIcons.siren : LucideIcons.calendar,
            iconFg: _urgent ? c.danger : c.brand(700),
            value: _formatWhenValue(t),
            valueColor: _urgent ? c.danger : null,
            subtitle: _urgent
                ? t('p4Customer.home.quickCare.rightNowSub')
                : t('p4Customer.home.quickCare.scheduleSub'),
            onTap: _openWhenSheet,
          ),
          const SizedBox(height: Space.md),
          // 5. Full-width pill CTA inside the same unified card
          PressScale(
            onTap: () {
              if (_urgent) {
                widget.onUrgent(_selected, resolvedAddress?.id);
              } else {
                widget.onSchedule(
                  _selected,
                  resolvedAddress?.id,
                  _scheduleDate,
                  _timeFrom != null ? _hhmm(_timeFrom!) : null,
                  _timeTo != null ? _hhmm(_timeTo!) : null,
                );
              }
            },
            scale: 0.985,
            child: Container(
              height: 50,
              decoration: BoxDecoration(
                color: _urgent ? c.danger : CareColors.brandFixed(700),
                borderRadius: BorderRadius.circular(Radii.pill),
                boxShadow: [
                  BoxShadow(
                    color: (_urgent ? c.danger : CareColors.brandFixed(700))
                        .withValues(alpha: 0.24),
                    blurRadius: 12,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (_urgent) ...[
                    const Icon(LucideIcons.siren,
                        color: Colors.white, size: 18),
                    const SizedBox(width: 8),
                  ],
                  AppText(
                    _urgent
                        ? t('p4Customer.home.quickCare.ctaUrgent')
                        : t('p4Customer.home.quickCare.ctaSchedule'),
                    variant: TypeVariant.body,
                    weight: AppFontWeight.extrabold,
                    color: Colors.white,
                  ),
                  const SizedBox(width: 8),
                  const Icon(LucideIcons.arrowRight,
                      color: Colors.white, size: 18),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ServiceGridTile extends StatelessWidget {
  const _ServiceGridTile({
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
    final bg = selected
        ? CareColors.brandFixed(700)
        : (c.isDark ? c.surfaceMuted : c.bg);
    final fg = selected ? Colors.white : c.brand(700);
    final textColor = selected ? Colors.white : c.text;

    return PressScale(
      onTap: onTap,
      scale: 0.95,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        width: 72,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(Radii.lg),
          border: Border.all(
            color: selected
                ? CareColors.brandFixed(700)
                : c.border.withValues(alpha: 0.45),
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: fg, size: 22),
            const SizedBox(height: 6),
            AppText(
              label,
              variant: TypeVariant.caption,
              weight:
                  selected ? AppFontWeight.bold : AppFontWeight.semibold,
              color: textColor,
              align: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickFieldRow extends StatelessWidget {
  const _QuickFieldRow({
    required this.icon,
    required this.iconFg,
    required this.value,
    required this.subtitle,
    required this.onTap,
    this.valueColor,
  });

  final IconData icon;
  final Color iconFg;
  final String value;
  final String subtitle;
  final Color? valueColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(Radii.md),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 13),
        child: Row(
          children: [
            Icon(icon, color: iconFg, size: 22),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppText(
                    value,
                    variant: TypeVariant.body,
                    weight: AppFontWeight.extrabold,
                    color: valueColor ?? c.text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  AppText(
                    subtitle,
                    variant: TypeVariant.caption,
                    color: c.textMuted,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: Space.sm),
            Icon(LucideIcons.chevronRight, size: 18, color: c.textMuted),
          ],
        ),
      ),
    );
  }
}

class _SheetOptionRow extends StatelessWidget {
  const _SheetOptionRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return PressScale(
      onTap: onTap,
      scale: 0.99,
      child: Container(
        padding: const EdgeInsets.all(Space.md),
        decoration: BoxDecoration(
          color: selected ? c.brand(50) : c.surface,
          borderRadius: BorderRadius.circular(Radii.lg),
          border: Border.all(
            color: selected ? c.brand(700) : c.border,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: selected ? c.brand(700) : c.surfaceMuted,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Icon(icon,
                  size: 18, color: selected ? Colors.white : c.brand(700)),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppText(title, weight: AppFontWeight.bold, maxLines: 1),
                  AppText(subtitle,
                      variant: TypeVariant.caption,
                      color: c.textMuted,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
            if (selected)
              Icon(LucideIcons.circleCheck, size: 18, color: c.brand(700)),
          ],
        ),
      ),
    );
  }
}

class _MiniChoiceChip extends StatelessWidget {
  const _MiniChoiceChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? c.brand(700) : c.surface,
          borderRadius: BorderRadius.circular(Radii.pill),
          border: Border.all(color: selected ? c.brand(700) : c.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon,
                  size: 14,
                  color: selected ? Colors.white : c.brand(700)),
              const SizedBox(width: 5),
            ],
            AppText(
              label,
              variant: TypeVariant.small,
              weight: AppFontWeight.semibold,
              color: selected ? Colors.white : c.text,
            ),
          ],
        ),
      ),
    );
  }
}



/// A tappable banner shown when the customer has a live visit (caregiver
/// en route or on-site), linking straight to that visit. Hidden otherwise.
class _ActiveVisitBanner extends ConsumerWidget {
  const _ActiveVisitBanner({required this.t});
  final Translate t;

  static const _active = {'EN_ROUTE', 'CHECKED_IN', 'IN_PROGRESS'};

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bookings = ref.watch(customerBookingsProvider).value;
    if (bookings == null) return const SizedBox.shrink();
    Visit? live;
    String? liveBookingId;
    for (final item in bookings) {
      for (final v in item.visits) {
        if (_active.contains(v.status)) {
          live = v;
          liveBookingId = item.booking.id;
          break;
        }
      }
      if (live != null) break;
    }
    if (live == null || liveBookingId == null) return const SizedBox.shrink();
    final v = live;
    final enRoute = v.status == 'EN_ROUTE';
    final c = context.care;

    return Padding(
      padding: const EdgeInsets.only(bottom: Space.md),
      child: PressScale(
        onTap: () => context.push('/customer/booking/$liveBookingId'),
        scale: 0.99,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(Radii.lg),
          child: Container(
            padding: const EdgeInsets.all(Space.md),
            decoration: BoxDecoration(
              color: CareColors.brandFixed(700),
              boxShadow: [
                BoxShadow(
                    color: c.brand(900).withValues(alpha: 0.22),
                    blurRadius: 16,
                    offset: const Offset(0, 7)),
              ],
            ),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.18),
                      shape: BoxShape.circle),
                  child: const Icon(LucideIcons.navigation,
                      color: Colors.white, size: 22),
                ),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: const BoxDecoration(
                                color: Colors.white, shape: BoxShape.circle),
                          ),
                          const SizedBox(width: 6),
                          AppText(t('p4Lists.home.activeTitle'),
                              variant: TypeVariant.caption,
                              weight: AppFontWeight.bold,
                              color: CareColors.brandFixed(100)),
                        ],
                      ),
                      const SizedBox(height: 2),
                      AppText(
                          enRoute
                              ? t('p4Lists.home.activeEnRoute')
                              : t('p4Lists.home.activeInProgress'),
                          weight: AppFontWeight.bold,
                          color: Colors.white,
                          // Two lines: "Your caregiver is on the way" does not
                          // fit on one beside the track pill.
                          maxLines: 2),
                    ],
                  ),
                ),
                _LiveEtaPill(
                  visitId: v.id,
                  enRoute: enRoute,
                  fallbackLabel: t('p4Lists.home.activeTrack'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Live ETA pill inside the Home "Your caregiver is on the way" banner.
/// Seeds from `GET /customer/visits/:id/location` and updates in real time on
/// `visit.location` socket events, falling back to `Track →` until a fix arrives.
class _LiveEtaPill extends ConsumerStatefulWidget {
  const _LiveEtaPill({
    required this.visitId,
    required this.enRoute,
    required this.fallbackLabel,
  });

  final String visitId;
  final bool enRoute;
  final String fallbackLabel;

  @override
  ConsumerState<_LiveEtaPill> createState() => _LiveEtaPillState();
}

class _LiveEtaPillState extends ConsumerState<_LiveEtaPill> {
  static final Map<String, VisitLocationFix> _cache = {};
  VisitLocationFix? _fix;
  bool _seeded = false;
  StreamSubscription<RealtimeEvent>? _sub;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _fix = _cache[widget.visitId];
    if (_fix != null) _seeded = true;
    if (widget.enRoute) {
      _seed();
      _sub = ref.read(realtimeServiceProvider).events.listen(_onEvent);
      _poll = Timer.periodic(const Duration(seconds: 10), (_) => _seed());
    }
  }

  @override
  void didUpdateWidget(covariant _LiveEtaPill oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.visitId != widget.visitId ||
        oldWidget.enRoute != widget.enRoute) {
      _poll?.cancel();
      _poll = null;
      _sub?.cancel();
      _sub = null;
      _fix = _cache[widget.visitId];
      _seeded = _fix != null;
      if (widget.enRoute) {
        _seed();
        _sub = ref.read(realtimeServiceProvider).events.listen(_onEvent);
        _poll = Timer.periodic(const Duration(seconds: 10), (_) => _seed());
      }
    }
  }

  Future<void> _seed() async {
    try {
      final fix =
          await ref.read(customerApiProvider).getVisitLocation(widget.visitId);
      if (!mounted) return;
      final changed = fix != null &&
          (_fix == null ||
              fix.at.isAfter(_fix!.at) ||
              fix.etaMinutes != _fix!.etaMinutes ||
              fix.lat != _fix!.lat);
      if (changed) {
        _cache[widget.visitId] = fix;
        setState(() {
          _fix = fix;
          _seeded = true;
        });
      } else if (!_seeded) {
        setState(() => _seeded = true);
      }
    } catch (_) {
      if (mounted && !_seeded) setState(() => _seeded = true);
    }
  }

  void _onEvent(RealtimeEvent e) {
    if (e.event != 'visit.location') return;
    final data = e.data;
    if (data is! Map || data['visitId'] != widget.visitId) return;
    final fix = VisitLocationFix.fromJson(Map<String, dynamic>.from(data));
    _cache[widget.visitId] = fix;
    if (mounted) {
      setState(() {
        _fix = fix;
        _seeded = true;
      });
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final eta = widget.enRoute ? _fix?.etaMinutes : null;
    final hasEta = eta != null;
    if (widget.enRoute && !_seeded && !hasEta) {
      return const SizedBox(width: 68, height: 28);
    }
    final String label;
    if (!hasEta) {
      label = widget.fallbackLabel;
    } else if (eta <= 0) {
      label = 'Arriving now';
    } else {
      final dur = formatEtaDuration(eta);
      label = (_fix?.estimate ?? false) ? '~$dur' : dur;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (hasEta) ...[
            const Icon(LucideIcons.clock, size: 13, color: Colors.white),
            const SizedBox(width: 4),
          ],
          AppText(
            label,
            variant: TypeVariant.caption,
            weight: AppFontWeight.bold,
            color: Colors.white,
          ),
          if (!hasEta) ...[
            const SizedBox(width: 3),
            const Icon(LucideIcons.arrowRight, size: 13, color: Colors.white),
          ],
        ],
      ),
    );
  }
}

/// A first-run onboarding card inviting the customer to add a patient. Shown
/// only when the patient list has loaded and is empty.
class _OnboardPatientCard extends ConsumerWidget {
  const _OnboardPatientCard({required this.t});
  final Translate t;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final patients = ref.watch(customerPatientsProvider).value;
    if (patients == null || patients.isNotEmpty) {
      return const SizedBox.shrink();
    }
    final c = context.care;
    return Padding(
      padding: const EdgeInsets.only(top: Space.md),
      child: PressScale(
        onTap: () => context.push('/customer/patient-form'),
        scale: 0.99,
        child: Container(
          padding: const EdgeInsets.all(Space.lg),
          decoration: BoxDecoration(
            color: c.brand(50),
            borderRadius: BorderRadius.circular(Radii.lg),
            border: Border.all(color: c.brand(100)),
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                    color: c.brand(700),
                    borderRadius: BorderRadius.circular(Radii.md)),
                child: const Icon(LucideIcons.userPlus,
                    color: Colors.white, size: 24),
              ),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppText(t('p4Lists.home.onboardTitle'),
                        weight: AppFontWeight.bold, maxLines: 1),
                    const SizedBox(height: 2),
                    AppText(t('p4Lists.home.onboardText'),
                        variant: TypeVariant.small,
                        color: c.textMuted,
                        maxLines: 2),
                    const SizedBox(height: Space.sm),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AppText(t('p4Lists.home.onboardCta'),
                            variant: TypeVariant.small,
                            weight: AppFontWeight.bold,
                            color: c.brand(700)),
                        const SizedBox(width: 4),
                        Icon(LucideIcons.arrowRight,
                            size: 15, color: c.brand(700)),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}



class _UpcomingVisits extends ConsumerWidget {
  const _UpcomingVisits({required this.t});
  final Translate t;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.care;
    final async = ref.watch(customerBookingsProvider);
    return async.when(
      loading: () => Column(
        children: [
          Skeleton(height: 84),
          const SizedBox(height: Space.sm),
          Skeleton(height: 84),
        ],
      ),
      error: (e, _) =>
          ErrorView(error: e, onRetry: () => ref.invalidate(customerBookingsProvider)),
      data: (bookings) {
        final now = DateTime.now();
        final rows = <({Visit v, Booking b})>[];
        for (final item in bookings) {
          for (final v in item.visits) {
            final isUpcoming =
                (v.status == 'CONFIRMED' || v.status == 'REQUESTED');
            final date = DateTime.tryParse(v.scheduledDate);
            if (isUpcoming && (date == null || date.isAfter(now.subtract(const Duration(days: 1))))) {
              rows.add((v: v, b: item.booking));
            }
          }
        }
        rows.sort((a, b) => a.v.scheduledDate.compareTo(b.v.scheduledDate));
        final upcoming = rows.take(4).toList();

        if (upcoming.isEmpty) {
          return Container(
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(Radii.lg),
              border: Border.all(color: c.border),
            ),
            child: EmptyView(
              icon: LucideIcons.calendarCheck,
              title: t('mobileCustomer.home.upcomingEmpty'),
              text: t('mobileCustomer.home.upcomingEmptyText'),
            ),
          );
        }
        return Container(
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(Radii.lg),
            border: Border.all(color: c.border),
          ),
          child: Column(
            children: [
              for (var i = 0; i < upcoming.length; i++) ...[
                if (i > 0) Divider(height: 1, color: c.border, indent: Space.lg, endIndent: Space.lg),
                _VisitRow(t: t, v: upcoming[i].v, b: upcoming[i].b),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _VisitRow extends StatelessWidget {
  const _VisitRow({required this.t, required this.v, required this.b});
  final Translate t;
  final Visit v;
  final Booking b;

  String _dayLabel(String iso) {
    final d = DateTime.tryParse(iso);
    if (d == null) return iso;
    const months = [
      'Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'
    ];
    return '${d.day} ${months[d.month - 1]}';
  }

  String _service(String s) => switch (s) {
        'NURSING' => t('p4Customer.home.service.nursing'),
        'PHYSIOTHERAPY' => t('p4Customer.home.service.physiotherapy'),
        'POST_SURGERY_CARE' => t('p4Customer.home.service.postSurgery'),
        'ELDERLY_CARE' => t('p4Customer.home.service.elderly'),
        'DOCTOR' => t.has('p4Customer.home.service.doctor')
            ? t('p4Customer.home.service.doctor')
            : (t('p4Customer.home.services.nursing') == 'نرسنگ'
                ? 'ڈاکٹر سے مشورہ'
                : 'Doctor Consultation'),
        _ => s,
      };

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final confirmed = v.status == 'CONFIRMED';
    return PressScale(
      onTap: () => context.push('/customer/booking/${b.id}'),
      scale: 0.99,
      child: Padding(
        padding: const EdgeInsets.all(Space.lg),
        child: Row(
          children: [
            Container(
              width: 52,
              height: 56,
              decoration: BoxDecoration(
                  color: c.brand(50), borderRadius: BorderRadius.circular(Radii.md)),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AppText(_dayLabel(v.scheduledDate).split(' ').first,
                      variant: TypeVariant.h2,
                      weight: AppFontWeight.extrabold,
                      color: c.brand(800)),
                  AppText(_dayLabel(v.scheduledDate).split(' ').last,
                      variant: TypeVariant.caption,
                      weight: AppFontWeight.semibold,
                      color: c.brand(600)),
                ],
              ),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppText(_service(b.serviceType),
                      weight: AppFontWeight.bold, maxLines: 1),
                  const SizedBox(height: 2),
                  AppText(formatTimeRange12(v.timeWindowStart, v.timeWindowEnd),
                      variant: TypeVariant.small, color: c.textMuted, maxLines: 1),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: c.surfaceMuted,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: AppText(
                        confirmed
                            ? t('p4Customer.home.status.confirmed')
                            : t('p4Customer.home.status.requested'),
                        variant: TypeVariant.caption,
                        weight: AppFontWeight.bold,
                        color: c.textMuted),
                  ),
                ],
              ),
            ),
            Icon(LucideIcons.chevronRight, color: c.textMuted),
          ],
        ),
      ),
    );
  }
}
