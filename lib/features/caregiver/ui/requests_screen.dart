import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/translate.dart';
import '../../../core/location/location_service.dart';
import '../../../core/network/api_error.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../core/util/time_format.dart';
import '../../../shared/motion/press_scale.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_listing_filter_sheet.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_sheet.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/app_search_field.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/map_embed.dart';
import '../../../shared/widgets/premium.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/toast.dart';
import '../data/caregiver_providers.dart';
import '../domain/booking.dart';
import '../domain/enums.dart';
import 'caregiver_radar_panel.dart';

/// Incoming bookings still awaiting the caregiver's response.
final caregiverPendingRequestsProvider =
    FutureProvider.autoDispose<List<CaregiverBookingListItem>>((ref) async {
  final api = ref.watch(caregiverApiProvider);
  final res = await api.listBookings(
      status: CaregiverBookingStatus.requested, limit: 50);
  return res.items;
});

// Requests shows only what still needs a decision. Past bookings live in the
// Visits / Bookings tabs — no request history here.
// Removed _Tab in favor of unified search & header bottom-sheet filters.

String _service(Translate t, Specialty s) => switch (s) {
      Specialty.nursing => t('p4Caregiver.service.nursing'),
      Specialty.physiotherapy => t('p4Caregiver.service.physiotherapy'),
      Specialty.postSurgeryCare => t('p4Caregiver.service.postSurgeryCare'),
      Specialty.elderlyCare => t('p4Caregiver.service.elderlyCare'),
      Specialty.doctor => t('p4Caregiver.service.doctor'),
    };

String _rupees(int paisa) {
  final r = (paisa / 100).round();
  final s = r.abs().toString();
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
    buf.write(s[i]);
  }
  return 'Rs ${buf.toString()}';
}

String _ymd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String _formatDate(String iso) {
  final d = DateTime.tryParse(iso);
  if (d == null) return iso;
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
  ];
  final now = ServerClock.pktNow();
  final isToday = d.year == now.year && d.month == now.month && d.day == now.day;
  final tomorrow = now.add(const Duration(days: 1));
  final isTomorrow =
      d.year == tomorrow.year && d.month == tomorrow.month && d.day == tomorrow.day;
  if (isToday) return 'Today, ${d.day} ${months[d.month - 1]}';
  if (isTomorrow) return 'Tomorrow, ${d.day} ${months[d.month - 1]}';
  return '${d.day} ${months[d.month - 1]} ${d.year}';
}

Future<void> _openMaps(BuildContext context, double lat, double lng) async {
  final uri =
      Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$lat,$lng');
  try {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {}
}

/// Caregiver requests inbox: only the pending requests that still need an
/// Accept / Decline decision. Past bookings live in the Visits tab.
class RequestsScreen extends ConsumerStatefulWidget {
  const RequestsScreen({super.key});

  @override
  ConsumerState<RequestsScreen> createState() => _RequestsScreenState();
}

class _RequestsScreenState extends ConsumerState<RequestsScreen> {
  final _searchCtrl = TextEditingController();
  String _query = '';
  String _sort = 'newest';
  DateTime? _date;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _openFilters() async {
    final t = ref.read(translateProvider);
    final res = await showAppListingFilterSheet<CaregiverBookingStatus, String>(
      context: context,
      title: t('p4Caregiver.requests.title'),
      showSearch: false,
      showSingleDate: true,
      dateLabel: t('p4CgReq.filterDate'),
      initialDate: _date,
      sortLabel: 'Sort Order',
      sortOptions: const [
        FilterOption('newest', 'Newest first'),
        FilterOption('oldest', 'Oldest first'),
      ],
      initialSort: _sort,
    );
    if (res != null && mounted) {
      setState(() {
        if (res.reset) {
          _date = null;
          _sort = 'newest';
          _query = '';
          _searchCtrl.clear();
          return;
        }
        _date = res.date;
        _sort = res.sort ?? 'newest';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translateProvider);
    final hasActiveFilters =
        _query.isNotEmpty || _date != null || _sort != 'newest';

    return AppScreen(
      title: t('p4Caregiver.requests.title'),
      showBack: true,
      trailing: IconButton(
        icon: Icon(
          LucideIcons.slidersHorizontal,
          color:
              hasActiveFilters ? context.care.brand(700) : context.care.text,
        ),
        onPressed: _openFilters,
        tooltip: 'Filter',
      ),
      scroll: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSearchField(
            controller: _searchCtrl,
            hint: t('p4CgReq.searchHint'),
            onChanged: (v) => setState(() => _query = v),
          ),
          if (_date != null || _sort != 'newest') ...[
            const SizedBox(height: Space.xs + 2),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  if (_date != null)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: context.care.brand(50),
                          borderRadius: BorderRadius.circular(Radii.pill),
                          border: Border.all(color: context.care.brand(200)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(LucideIcons.calendar,
                                size: 12, color: context.care.brand(700)),
                            const SizedBox(width: 4),
                            Text(
                              _ymd(_date!),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: context.care.brand(700),
                              ),
                            ),
                            const SizedBox(width: 4),
                            InkWell(
                              onTap: () => setState(() => _date = null),
                              child: Icon(LucideIcons.x,
                                  size: 13, color: context.care.brand(700)),
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (_sort != 'newest')
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: context.care.brand(50),
                          borderRadius: BorderRadius.circular(Radii.pill),
                          border: Border.all(color: context.care.brand(200)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(LucideIcons.arrowUpDown,
                                size: 12, color: context.care.brand(700)),
                            const SizedBox(width: 4),
                            Text(
                              'Oldest first',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: context.care.brand(700),
                              ),
                            ),
                            const SizedBox(width: 4),
                            InkWell(
                              onTap: () => setState(() => _sort = 'newest'),
                              child: Icon(LucideIcons.x,
                                  size: 13, color: context.care.brand(700)),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: Space.md),
          Expanded(
            child: _CombinedRequestsView(
              query: _query,
              date: _date,
              sort: _sort,
            ),
          ),
        ],
      ),
    );
  }
}

class _CombinedRequestsView extends ConsumerWidget {
  const _CombinedRequestsView({
    required this.query,
    this.date,
    required this.sort,
  });

  final String query;
  final DateTime? date;
  final String sort;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translateProvider);
    final c = context.care;
    final pendingAsync = ref.watch(caregiverPendingRequestsProvider);

    if (pendingAsync.isLoading) {
      return ListView(
        children: List.generate(
          4,
          (_) => const Padding(
            padding: EdgeInsets.only(bottom: Space.md),
            child: Skeleton(height: 120),
          ),
        ),
      );
    }

    if (pendingAsync.hasError) {
      return ErrorView(
        error: pendingAsync.error!,
        onRetry: () => ref.invalidate(caregiverPendingRequestsProvider),
      );
    }

    final q = query.trim().toLowerCase();
    final dateKey = date == null ? null : pktDateKey(date!);
    final hasFilters = q.isNotEmpty || dateKey != null;

    final items = (pendingAsync.value ?? []).where((it) {
      final qOk = q.isEmpty ||
          it.patient.name.toLowerCase().contains(q) ||
          it.booking.serviceType.name.toLowerCase().contains(q);
      final dateOk =
          dateKey == null || it.booking.startDate.startsWith(dateKey);
      return qOk && dateOk;
    }).toList();

    items.sort((a, b) => sort == 'oldest'
        ? a.booking.createdAt.compareTo(b.booking.createdAt)
        : b.booking.createdAt.compareTo(a.booking.createdAt));

    final radarAsync = ref.watch(caregiverRadarProvider);
    final radarOnline = radarAsync.value?.online ?? false;
    final radarCount = radarAsync.value?.items.length ?? 0;

    return RefreshIndicator(
      color: c.brand(700),
      onRefresh: () async {
        ref.invalidate(caregiverPendingRequestsProvider);
        ref.invalidate(caregiverRadarProvider);
        ref.invalidate(caregiverHasLiveVisitProvider);
      },
      child: ListView(
        padding: const EdgeInsets.only(bottom: Space.xl),
        children: [
          const CaregiverRadarStatusCards(),
          if (radarOnline) ...[
            const SizedBox(height: Space.lg),
            const CaregiverLiveRadarPanel(),
          ],
          const SizedBox(height: Space.lg),
          if (items.isNotEmpty) ...[
            AppText(
              t('p4Caregiver.radar.directRequestsTitle'),
              variant: TypeVariant.small,
              weight: AppFontWeight.bold,
              color: c.textMuted,
            ),
            const SizedBox(height: Space.sm),
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) const SizedBox(height: Space.md),
              Entrance(
                delay: Duration(milliseconds: 50 * (i.clamp(0, 5))),
                child: _RequestCard(item: items[i]),
              ),
            ],
          ] else if (radarCount == 0 || hasFilters) ...[
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: Space.lg,
                vertical: Space.xl,
              ),
              child: EmptyView(
                icon: hasFilters ? LucideIcons.searchX : LucideIcons.inbox,
                title: t(hasFilters ? 'p4CgReq.noMatches' : 'p4CgReq.emptyTitle'),
                text: t(hasFilters
                    ? 'p4CgReq.noMatchesText'
                    : 'p4CgReq.emptyText'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _RequestCard extends ConsumerStatefulWidget {
  const _RequestCard({required this.item});
  final CaregiverBookingListItem item;

  @override
  ConsumerState<_RequestCard> createState() => _RequestCardState();
}

class _RequestCardState extends ConsumerState<_RequestCard> {
  bool _accepting = false;
  bool _declining = false;

  bool get _busy => _accepting || _declining;

  Future<void> _accept() async {
    setState(() => _accepting = true);
    try {
      final detail = await ref
          .read(caregiverApiProvider)
          .acceptBooking(widget.item.booking.id);
      if (!mounted) return;
      AppToast.show(
          context, ref.read(translateProvider)('p4Caregiver.requests.accepted'));
      ref.invalidate(caregiverPendingRequestsProvider);
      // Route into the created visit when the backend returned one.
      final visitId =
          detail.visits.isNotEmpty ? detail.visits.first.id : null;
      if (visitId != null) context.push('/caregiver/visit/$visitId');
    } on ApiError catch (e) {
      if (!mounted) return;
      AppToast.show(context, e.message, error: true);
      setState(() => _accepting = false);
    }
  }

  Future<void> _openDeclineSheet() async {
    final reason = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.care.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.xl)),
      ),
      builder: (_) => _DeclineSheet(patientName: widget.item.patient.name),
    );
    if (reason == null || !mounted) return;
    await _decline(reason.isEmpty ? null : reason);
  }

  Future<void> _decline(String? reason) async {
    setState(() => _declining = true);
    try {
      await ref
          .read(caregiverApiProvider)
          .declineBooking(widget.item.booking.id, reason: reason);
      if (!mounted) return;
      AppToast.show(
          context, ref.read(translateProvider)('p4Caregiver.requests.declined'));
      ref.invalidate(caregiverPendingRequestsProvider);
    } on ApiError catch (e) {
      if (!mounted) return;
      AppToast.show(context, e.message, error: true);
      setState(() => _declining = false);
    }
  }

  void _openDetails() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RequestDetailScreen(item: widget.item),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translateProvider);
    final c = context.care;
    final b = widget.item.booking;
    final patient = widget.item.patient;
    final addr = widget.item.address;

    final locParts = <String>[];
    if (addr.addressLine.trim().isNotEmpty) {
      locParts.add(addr.addressLine.trim());
    }
    if (addr.city.trim().isNotEmpty &&
        !addr.addressLine.toLowerCase().contains(addr.city.toLowerCase())) {
      locParts.add(addr.city.trim());
    }
    final locText = locParts.isNotEmpty ? locParts.join(', ') : '';

    return PressScale(
      onTap: _openDetails,
      child: Container(
        padding: const EdgeInsets.all(Space.md),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(Radii.xl),
          border: Border.all(color: c.border),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: c.isDark ? 0.16 : 0.04),
              blurRadius: 14,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Avatar(name: patient.name, size: 44),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AppText(
                        patient.name,
                        variant: TypeVariant.body,
                        weight: AppFontWeight.bold,
                        maxLines: 1,
                      ),
                      const SizedBox(height: 2),
                      AppText(
                        _service(t, b.serviceType),
                        variant: TypeVariant.small,
                        color: c.textMuted,
                        maxLines: 1,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: Space.sm),
                AppText(
                  _rupees(b.rateSnapshot),
                  variant: TypeVariant.body,
                  weight: AppFontWeight.extrabold,
                  color: c.brand(700),
                  numeric: true,
                ),
              ],
            ),
            const SizedBox(height: Space.sm + 2),
            Row(
              children: [
                Icon(LucideIcons.calendar, size: 14, color: c.brand(700)),
                const SizedBox(width: 6),
                Expanded(
                  child: AppText(
                    '${_formatDate(b.startDate)} · ${formatTimeRange12(b.timeWindowStart, b.timeWindowEnd)}',
                    variant: TypeVariant.small,
                    weight: AppFontWeight.semibold,
                    color: c.text,
                    numeric: true,
                    maxLines: 2,
                  ),
                ),
              ],
            ),
            if (locText.isNotEmpty) ...[
              const SizedBox(height: 4),
              Row(
                children: [
                  Icon(LucideIcons.mapPin, size: 14, color: c.textMuted),
                  const SizedBox(width: 6),
                  Expanded(
                    child: AppText(
                      locText,
                      variant: TypeVariant.caption,
                      color: c.textMuted,
                      maxLines: 1,
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: Space.md),
            Row(
              children: [
                Expanded(
                  child: AppButton(
                    label: 'Reject',
                    variant: ButtonVariant.secondary,
                    onPressed: _busy ? null : _openDeclineSheet,
                  ),
                ),
                const SizedBox(width: Space.sm),
                Expanded(
                  child: AppButton(
                    label: 'Accept',
                    icon: LucideIcons.check,
                    loading: _accepting,
                    onPressed: _busy ? null : _accept,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Dedicated full page for reviewing an incoming booking request, complete with
/// an interactive Doctor → Patient OSRM road route map, expandable zoom drawer,
/// and single-word Reject / Accept actions.
class RequestDetailScreen extends ConsumerStatefulWidget {
  const RequestDetailScreen({super.key, required this.item});

  final CaregiverBookingListItem item;

  @override
  ConsumerState<RequestDetailScreen> createState() =>
      _RequestDetailScreenState();
}

class _RequestDetailScreenState extends ConsumerState<RequestDetailScreen> {
  bool _accepting = false;
  bool _declining = false;
  double? _myLat;
  double? _myLng;

  bool get _busy => _accepting || _declining;

  @override
  void initState() {
    super.initState();
    _loadMyLocation();
  }

  Future<void> _loadMyLocation() async {
    final loc = await ref.read(locationServiceProvider).current();
    if (!mounted || loc == null) return;
    setState(() {
      _myLat = loc.lat;
      _myLng = loc.lng;
    });
  }

  Future<void> _accept() async {
    setState(() => _accepting = true);
    try {
      final detail = await ref
          .read(caregiverApiProvider)
          .acceptBooking(widget.item.booking.id);
      if (!mounted) return;
      AppToast.show(
          context, ref.read(translateProvider)('p4Caregiver.requests.accepted'));
      ref.invalidate(caregiverPendingRequestsProvider);
      final visitId = detail.visits.isNotEmpty ? detail.visits.first.id : null;
      Navigator.of(context).pop();
      if (visitId != null) context.push('/caregiver/visit/$visitId');
    } on ApiError catch (e) {
      if (!mounted) return;
      AppToast.show(context, e.message, error: true);
      setState(() => _accepting = false);
    }
  }

  Future<void> _openDeclineSheet() async {
    final reason = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.care.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.xl)),
      ),
      builder: (_) => _DeclineSheet(patientName: widget.item.patient.name),
    );
    if (reason == null || !mounted) return;
    setState(() => _declining = true);
    try {
      await ref.read(caregiverApiProvider).declineBooking(
            widget.item.booking.id,
            reason: reason.isEmpty ? null : reason,
          );
      if (!mounted) return;
      AppToast.show(
          context, ref.read(translateProvider)('p4Caregiver.requests.declined'));
      ref.invalidate(caregiverPendingRequestsProvider);
      Navigator.of(context).pop();
    } on ApiError catch (e) {
      if (!mounted) return;
      AppToast.show(context, e.message, error: true);
      setState(() => _declining = false);
    }
  }

  void _openFullMap(double lat, double lng, bool showRoute) {
    final h = (MediaQuery.of(context).size.height * 0.65).clamp(380.0, 580.0);
    showAppSheet<void>(
      context: context,
      title: 'Patient location',
      body: (_) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MapEmbed(
            lat: showRoute ? _myLat! : lat,
            lng: showRoute ? _myLng! : lng,
            destLat: showRoute ? lat : null,
            destLng: showRoute ? lng : null,
            originLabel: showRoute ? 'You' : 'Patient',
            destLabel: 'Patient',
            height: h,
            radius: Radii.lg,
            interactive: true,
          ),
          const SizedBox(height: Space.md),
          AppButton(
            label: 'Directions',
            icon: LucideIcons.navigation,
            variant: ButtonVariant.secondary,
            block: true,
            onPressed: () => _openMaps(context, lat, lng),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translateProvider);
    final c = context.care;
    final item = widget.item;
    final b = item.booking;
    final patient = item.patient;
    final addr = item.address;

    final lat = double.tryParse(addr.latitude);
    final lng = double.tryParse(addr.longitude);
    final hasCoords = lat != null && lng != null && lat != 0 && lng != 0;
    final showRoute = hasCoords &&
        _myLat != null &&
        _myLng != null &&
        ((_myLat! - lat).abs() > 0.0002 || (_myLng! - lng).abs() > 0.0002);

    final locParts = <String>[];
    if (addr.addressLine.trim().isNotEmpty) {
      locParts.add(addr.addressLine.trim());
    }
    if (addr.city.trim().isNotEmpty &&
        !addr.addressLine.toLowerCase().contains(addr.city.toLowerCase())) {
      locParts.add(addr.city.trim());
    }
    final locText =
        locParts.isNotEmpty ? locParts.join(', ') : 'Address recorded on file';

    return AppScreen(
      title: 'Request details',
      showBack: true,
      scroll: false,
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                Space.lg,
                Space.lg,
                Space.lg,
                Space.xl,
              ),
              children: [
                // Top Hero Card
                Container(
                  padding: const EdgeInsets.all(Space.md),
                  decoration: BoxDecoration(
                    color: c.surface,
                    borderRadius: BorderRadius.circular(Radii.xl),
                    border: Border.all(color: c.border),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black
                            .withValues(alpha: c.isDark ? 0.16 : 0.04),
                        blurRadius: 14,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Avatar(name: patient.name, size: 50),
                          const SizedBox(width: Space.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                AppText(
                                  patient.name,
                                  variant: TypeVariant.title,
                                  weight: AppFontWeight.bold,
                                  maxLines: 1,
                                ),
                                const SizedBox(height: 2),
                                AppText(
                                  _service(t, b.serviceType),
                                  variant: TypeVariant.small,
                                  color: c.textMuted,
                                  maxLines: 1,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: Space.sm),
                          AppText(
                            _rupees(b.rateSnapshot),
                            variant: TypeVariant.lead,
                            weight: AppFontWeight.extrabold,
                            color: c.brand(700),
                            numeric: true,
                          ),
                        ],
                      ),
                      Padding(
                        padding:
                            const EdgeInsets.symmetric(vertical: Space.md),
                        child: Divider(height: 1, thickness: 1, color: c.border),
                      ),
                      _DetailRow(
                        label: 'Date',
                        value: _formatDate(b.startDate),
                        icon: LucideIcons.calendarDays,
                      ),
                      const SizedBox(height: Space.sm),
                      _DetailRow(
                        label: 'Time',
                        value: formatTimeRange12(
                            b.timeWindowStart, b.timeWindowEnd),
                        icon: LucideIcons.clock,
                      ),
                      const SizedBox(height: Space.sm),
                      _DetailRow(
                        label: 'Type',
                        value: b.type == BookingType.recurring
                            ? 'Recurring'
                            : 'Single visit',
                        icon: LucideIcons.repeat,
                      ),
                      if (item.visits.isNotEmpty) ...[
                        const SizedBox(height: Space.sm),
                        _DetailRow(
                          label: 'Visits',
                          value: '${item.visits.length}',
                          icon: LucideIcons.listOrdered,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: Space.lg),

                // Patient Address + OSRM Route Map Card
                Container(
                  padding: const EdgeInsets.all(Space.md),
                  decoration: BoxDecoration(
                    color: c.surface,
                    borderRadius: BorderRadius.circular(Radii.xl),
                    border: Border.all(color: c.border),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black
                            .withValues(alpha: c.isDark ? 0.16 : 0.04),
                        blurRadius: 14,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Icon(LucideIcons.mapPin,
                              size: 16, color: c.brand(700)),
                          const SizedBox(width: 6),
                          AppText(
                            'Patient address',
                            variant: TypeVariant.body,
                            weight: AppFontWeight.extrabold,
                          ),
                          const Spacer(),
                          if (addr.label != null && addr.label!.isNotEmpty)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 9, vertical: 3),
                              decoration: BoxDecoration(
                                color: c.brand(50),
                                borderRadius: BorderRadius.circular(Radii.pill),
                              ),
                              child: AppText(
                                addr.label!,
                                variant: TypeVariant.caption,
                                weight: AppFontWeight.bold,
                                color: c.brand(700),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: Space.sm),
                      AppText(
                        locText,
                        variant: TypeVariant.small,
                        color: c.textMuted,
                      ),
                      if (hasCoords) ...[
                        const SizedBox(height: Space.md),
                        MapEmbed(
                          lat: showRoute ? _myLat! : lat,
                          lng: showRoute ? _myLng! : lng,
                          destLat: showRoute ? lat : null,
                          destLng: showRoute ? lng : null,
                          originLabel: showRoute ? 'You' : 'Patient',
                          destLabel: 'Patient',
                          height: 200,
                          radius: Radii.lg,
                          interactive: false,
                          onExpand: () => _openFullMap(lat, lng, showRoute),
                        ),
                        const SizedBox(height: Space.md),
                        Row(
                          children: [
                            Expanded(
                              child: AppButton(
                                label: 'Expand',
                                icon: LucideIcons.maximize2,
                                variant: ButtonVariant.secondary,
                                onPressed: () =>
                                    _openFullMap(lat, lng, showRoute),
                              ),
                            ),
                            const SizedBox(width: Space.sm),
                            Expanded(
                              child: AppButton(
                                label: 'Directions',
                                icon: LucideIcons.navigation,
                                variant: ButtonVariant.secondary,
                                onPressed: () => _openMaps(context, lat, lng),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Pinned Bottom Single-Word Actions
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(
                  Space.lg, Space.md, Space.lg, Space.md),
              decoration: BoxDecoration(
                color: c.surface,
                border: Border(top: BorderSide(color: c.border)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: AppButton(
                      label: 'Reject',
                      variant: ButtonVariant.secondary,
                      loading: _declining,
                      onPressed: _busy ? null : _openDeclineSheet,
                    ),
                  ),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: AppButton(
                      label: 'Accept',
                      icon: LucideIcons.check,
                      loading: _accepting,
                      onPressed: _busy ? null : _accept,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow(
      {required this.label, required this.value, required this.icon});
  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Row(
      children: [
        Icon(icon, size: 14, color: c.textMuted),
        const SizedBox(width: 6),
        AppText(label, variant: TypeVariant.small, color: c.textMuted),
        const Spacer(),
        AppText(value,
            variant: TypeVariant.small,
            weight: AppFontWeight.bold,
            color: c.text),
      ],
    );
  }
}


/// A live chip that counts down to the request's respond-by deadline.
class _CountdownChip extends ConsumerStatefulWidget {
  const _CountdownChip({required this.deadline});
  final DateTime deadline;

  @override
  ConsumerState<_CountdownChip> createState() => _CountdownChipState();
}

class _CountdownChipState extends ConsumerState<_CountdownChip> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translateProvider);
    final c = context.care;
    final remaining = widget.deadline.difference(DateTime.now());
    final expired = remaining.isNegative;

    final String label;
    if (expired) {
      label = t('p4CgReq.expired');
    } else {
      final h = remaining.inHours;
      final m = remaining.inMinutes % 60;
      final s = remaining.inSeconds % 60;
      label = h > 0
          ? t('p4CgReq.countdownHms', {'h': h, 'm': m})
          : t('p4CgReq.countdownMs', {'m': m, 's': s});
    }

    final fg = expired ? c.feedback('danger700') : c.feedback('warning700');
    final bg = expired ? c.dangerSoft : c.feedback('warning50');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
          color: bg, borderRadius: BorderRadius.circular(Radii.pill)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(expired ? LucideIcons.timerOff : LucideIcons.timer,
              size: 13, color: fg),
          const SizedBox(width: 5),
          AppText(label,
              variant: TypeVariant.caption,
              weight: AppFontWeight.bold,
              color: fg,
              numeric: true),
        ],
      ),
    );
  }
}



/// Decline-reason bottom sheet: a set of reason chips plus an optional note.
/// Pops the composed reason string (empty when nothing was chosen).
class _DeclineSheet extends ConsumerStatefulWidget {
  const _DeclineSheet({required this.patientName});
  final String patientName;

  @override
  ConsumerState<_DeclineSheet> createState() => _DeclineSheetState();
}

class _DeclineSheetState extends ConsumerState<_DeclineSheet> {
  String? _selected;
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translateProvider);
    final c = context.care;
    final reasons = <({String key, String label})>[
      (key: 'tooFar', label: t('p4CgReq.reasonTooFar')),
      (key: 'notAvailable', label: t('p4CgReq.reasonNotAvailable')),
      (key: 'rateLow', label: t('p4CgReq.reasonRateLow')),
      (key: 'other', label: t('p4CgReq.reasonOther')),
    ];

    return Padding(
      padding: EdgeInsets.only(
        left: Space.lg,
        right: Space.lg,
        top: Space.md,
        bottom: MediaQuery.of(context).viewInsets.bottom + Space.lg,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                  color: c.borderStrong,
                  borderRadius: BorderRadius.circular(2)),
            ),
          ),
          const SizedBox(height: Space.lg),
          AppText(t('p4CgReq.declineTitle'),
              variant: TypeVariant.title, weight: AppFontWeight.bold),
          const SizedBox(height: 2),
          AppText(t('p4CgReq.declineSubtitle'),
              variant: TypeVariant.small, color: c.textMuted),
          const SizedBox(height: Space.lg),
          Wrap(
            spacing: Space.sm,
            runSpacing: Space.sm,
            children: [
              for (final r in reasons)
                _ReasonChip(
                  label: r.label,
                  selected: _selected == r.key,
                  onTap: () => setState(
                      () => _selected = _selected == r.key ? null : r.key),
                ),
            ],
          ),
          const SizedBox(height: Space.lg),
          AppTextField(
            label: t('p4CgReq.noteLabel'),
            hint: t('p4CgReq.noteHint'),
            controller: _note,
            textInputAction: TextInputAction.done,
          ),
          const SizedBox(height: Space.lg),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: t('p4CgReq.cancel'),
                  variant: ButtonVariant.secondary,
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
              const SizedBox(width: Space.md),
              Expanded(
                child: AppButton(
                  label: t('p4CgReq.declineConfirm'),
                  variant: ButtonVariant.danger,
                  icon: LucideIcons.x,
                  onPressed: () {
                    final label = _selected == null
                        ? null
                        : reasons.firstWhere((r) => r.key == _selected).label;
                    final note = _note.text.trim();
                    final composed = [
                      ?label,
                      if (note.isNotEmpty) note,
                    ].join(' — ');
                    Navigator.of(context).pop(composed);
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ReasonChip extends StatelessWidget {
  const _ReasonChip(
      {required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? c.brand(600) : c.surfaceMuted,
          borderRadius: BorderRadius.circular(Radii.pill),
          border: Border.all(color: selected ? c.brand(600) : c.border),
        ),
        child: AppText(label,
            variant: TypeVariant.small,
            weight: AppFontWeight.semibold,
            color: selected
                ? (c.isDark ? c.brand(950) : Colors.white)
                : c.text),
      ),
    );
  }
}


