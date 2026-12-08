import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/translate.dart';
import '../../../core/network/api_error.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../core/util/time_format.dart';
import '../../../shared/motion/press_scale.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_fields.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_sheet.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/premium.dart';
import '../../../shared/widgets/segmented.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/toast.dart';
import '../data/customer_providers.dart';
import '../domain/address.dart';
import '../domain/booking.dart';
import '../domain/caregiver_directory.dart'
    show BusySlot, CaregiverSearchItem, PromoQuote, PublicCaregiver;
import '../domain/customer_enums.dart';
import '../domain/patient.dart';
import 'caregiver_profile_screen.dart'
    show caregiverProfileProvider, specialtyLabel;

/// The three booking shapes the web offers.
enum _BookType { single, recurring, immediate }

String _guessMime(String name) {
  final n = name.toLowerCase();
  if (n.endsWith('.png')) return 'image/png';
  if (n.endsWith('.pdf')) return 'application/pdf';
  if (n.endsWith('.jpg') || n.endsWith('.jpeg')) return 'image/jpeg';
  return 'application/octet-stream';
}

String _ymd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String _hhmm(TimeOfDay t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

typedef _Picked = ({List<int> bytes, String name, String mime});

/// Route arguments when opening [BookScreen] with pre-selected options (e.g.
/// from Urgent Care / Emergency).
class BookRouteArgs {
  const BookRouteArgs({
    this.ratePerVisit,
    this.immediate = false,
    this.addressId,
  });

  final int? ratePerVisit;
  final bool immediate;
  final String? addressId;
}

/// Create a booking for a caregiver. Supports the single-visit, recurring and
/// ASAP (immediate) shapes the web offers: patient, address, a date (or a
/// date-range + weekdays for recurring), a preset or custom time window, an
/// optional promo code and an optional prescription upload.
class BookScreen extends ConsumerStatefulWidget {
  const BookScreen({
    super.key,
    required this.caregiverId,
    this.ratePerVisit,
    this.initialImmediate = false,
    this.initialAddressId,
    this.onAddPatient,
    this.onAddAddress,
    this.onBooked,
  });

  final String caregiverId;
  final int? ratePerVisit;
  final bool initialImmediate;
  final String? initialAddressId;
  /// Adding a patient/address returns the new id so it can be selected at once.
  final Future<String?> Function()? onAddPatient;
  final Future<String?> Function()? onAddAddress;
  final ValueChanged<String>? onBooked;

  @override
  ConsumerState<BookScreen> createState() => _BookScreenState();
}

class _BookScreenState extends ConsumerState<BookScreen> {
  int _step = 0;
  String? _patientId;
  String? _addressId;
  late _BookType _type =
      widget.initialImmediate ? _BookType.immediate : _BookType.single;

  @override
  void initState() {
    super.initState();
    if (widget.ratePerVisit != null && widget.ratePerVisit! > 0) {
      _offeredRateCtrl.text = (widget.ratePerVisit! / 100).round().toString();
    }
    final draft = ref.read(customerQuickDraftProvider);
    _addressId = widget.initialAddressId ?? draft.addressId;
    if (!widget.initialImmediate) {
      if (draft.date != null) _date = draft.date!;
      final hasDraftTime =
          (draft.timeFrom ?? '').isNotEmpty && (draft.timeTo ?? '').isNotEmpty;
      if (hasDraftTime) {
        final parsedFrom = _parseTime(draft.timeFrom!);
        final parsedTo = _parseTime(draft.timeTo!);
        final now = ServerClock.pktNow();
        final isToday = _date.year == now.year &&
            _date.month == now.month &&
            _date.day == now.day;
        // If the draft time from Home is now in the past (or < 3 min away),
        // bump it forward automatically so Confirm never fails with "past time".
        if (isToday &&
            _toMinutes(parsedFrom) <= now.hour * 60 + now.minute + 2) {
          _syncTimeForDate(_date);
        } else {
          _from = parsedFrom;
          _to = parsedTo;
        }
      } else {
        _syncTimeForDate(_date);
      }
    }
  }

  TimeOfDay _parseTime(String hhmm) {
    final p = hhmm.split(':');
    return TimeOfDay(
      hour: int.tryParse(p.first) ?? 10,
      minute: int.tryParse(p.length > 1 ? p[1] : '0') ?? 0,
    );
  }

  /// Pre-fills a safe future window when Today is picked: current time + 10 min
  /// rounded up to the next 5-minute multiple (+1 hour duration) so the user
  /// never hits "choose a future time" while filling out the form.
  void _syncTimeForDate(DateTime d, {bool preserveIfFuture = false}) {
    final now = ServerClock.pktNow();
    final isToday =
        d.year == now.year && d.month == now.month && d.day == now.day;
    if (isToday) {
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
        _from = const TimeOfDay(hour: 23, minute: 50);
        _to = const TimeOfDay(hour: 23, minute: 59);
        return;
      }
      final toDt = fromDt.add(const Duration(hours: 1));
      _from = TimeOfDay(hour: fromDt.hour, minute: fromDt.minute);
      _to = toDt.day != now.day
          ? const TimeOfDay(hour: 23, minute: 59)
          : TimeOfDay(hour: toDt.hour, minute: toDt.minute);
    } else if (!preserveIfFuture) {
      _from = const TimeOfDay(hour: 10, minute: 0);
      _to = const TimeOfDay(hour: 11, minute: 0);
    }
  }

  // Single / immediate date.
  DateTime _date = ServerClock.pktNow();
  // Recurring range.
  DateTime? _startDate;
  DateTime? _endDate;
  final Set<int> _weekdays = {1, 2, 3, 4, 5}; // 1 = Mon … 7 = Sun (ISO)

  // Specific arrival time window (matches web TimePicker From / To).
  TimeOfDay _from = const TimeOfDay(hour: 10, minute: 0);
  TimeOfDay _to = const TimeOfDay(hour: 11, minute: 0);

  final _promo = TextEditingController();
  final _offeredRateCtrl = TextEditingController();
  PromoQuote? _promoQuote;
  bool _quotingPromo = false;
  _Picked? _prescription;

  bool _saving = false;
  bool _submitted = false;

  @override
  void dispose() {
    _promo.dispose();
    _offeredRateCtrl.dispose();
    super.dispose();
  }

  (String start, String end) get _window => (_hhmm(_from), _hhmm(_to));

  /// Preselect the person/address before the user has to hunt for them. SELF is
  /// the safe default because most bookings are for the account owner.
  void _preselect(List<PatientProfile> patients, List<Address> addresses) {
    if (patients.isNotEmpty && _patientId == null) {
      PatientProfile? self;
      for (final p in patients) {
        if (p.relationship == 'SELF') {
          self = p;
          break;
        }
      }
      _patientId = (self ?? patients.first).id;
    }
    if (addresses.isNotEmpty && _addressId == null) {
      _addressId = addresses.first.id;
    }
  }

  int _visitCount() {
    if (_type != _BookType.recurring || _startDate == null || _endDate == null) {
      return 1;
    }
    var count = 0;
    for (var d = DateTime(_startDate!.year, _startDate!.month, _startDate!.day);
        !d.isAfter(DateTime(_endDate!.year, _endDate!.month, _endDate!.day));
        d = d.add(const Duration(days: 1))) {
      if (_weekdays.contains(d.weekday)) count++;
    }
    return count < 1 ? 1 : count;
  }

  String _patientName(List<PatientProfile> patients) {
    for (final p in patients) {
      if (p.id == _patientId) return p.name;
    }
    return '—';
  }

  String _addressFull(List<Address> addresses) {
    for (final a in addresses) {
      if (a.id == _addressId) {
        final label = (a.label ?? '').trim();
        final line = a.addressLine.trim();
        if (label.isNotEmpty && line.isNotEmpty && label != line) {
          return '$label — $line, ${a.city}';
        }
        return line.isNotEmpty ? '$line, ${a.city}' : a.city;
      }
    }
    return '—';
  }

  String _scheduleSummary(Translate t) {
    final window = _window;
    final time = formatTimeRange12(window.$1, window.$2);
    switch (_type) {
      case _BookType.recurring:
        if (_startDate == null || _endDate == null) return time;
        return '${_ymd(_startDate!)} → ${_ymd(_endDate!)} · $time';
      case _BookType.immediate:
        // ASAP uses the current clock at submit time, so no stale slot is shown.
        return t('p4Pay.book.type.immediate');
      case _BookType.single:
        return '${_ymd(_date)} · $time';
    }
  }

  Future<void> _pickPrescription() async {
    final t = ref.read(translateProvider);
    final c = context.care;
    final source = await showAppSheet<String>(
      context: context,
      title: t('p4Pay.book.addPrescription'),
      subtitle: t('p4Pay.book.prescriptionHint'),
      body: (sheetCtx) => Container(
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(Radii.card),
          border: Border.all(color: c.border),
        ),
        child: Column(
          children: [
            _SourceRow(
              icon: LucideIcons.image,
              label: t('p4Pay.book.fromGallery'),
              onTap: () => Navigator.of(sheetCtx).pop('image'),
            ),
            Divider(
                height: 1,
                thickness: 1,
                color: c.border,
                indent: Space.md,
                endIndent: Space.md),
            _SourceRow(
              icon: LucideIcons.fileText,
              label: t('p4Pay.book.fromFiles'),
              onTap: () => Navigator.of(sheetCtx).pop('file'),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;
    try {
      _Picked? picked;
      if (source == 'image') {
        final x = await ImagePicker()
            .pickImage(source: ImageSource.gallery, imageQuality: 85);
        if (x == null) return;
        final bytes = await x.readAsBytes();
        picked = (bytes: bytes, name: x.name, mime: x.mimeType ?? _guessMime(x.name));
      } else {
        final f = await FilePicker.pickFile(
          type: FileType.custom,
          allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png'],
        );
        if (f == null) return;
        final bytes = await f.readAsBytes();
        picked = (bytes: bytes, name: f.name, mime: _guessMime(f.name));
      }
      if (mounted) setState(() => _prescription = picked);
    } catch (_) {
      if (mounted) {
        AppToast.show(context, t('p4Pay.book.pickError'), error: true);
      }
    }
  }

  String? _validate(
    Translate t,
    List<String> caregiverCities,
    List<Address> addresses,
  ) {
    if (_patientId == null || _addressId == null) {
      return t('p4Customer.book.selectPatientAddress');
    }
    // Web parity: a caregiver with a city restriction cannot be booked for an
    // address outside it. An empty list means whole-city coverage, so no block.
    if (caregiverCities.isNotEmpty) {
      Address? selected;
      for (final a in addresses) {
        if (a.id == _addressId) {
          selected = a;
          break;
        }
      }
      if (selected != null && !caregiverCities.contains(selected.city)) {
        return t('p4Customer.book.outOfArea');
      }
    }
    if (_type == _BookType.recurring) {
      if (_startDate == null || _endDate == null) {
        return t('p4Pay.book.pickRange');
      }
      if (_endDate!.isBefore(_startDate!)) {
        return t('p4Pay.book.endBeforeStart');
      }
      if (_endDate!.difference(_startDate!).inDays > 60) {
        return t('p4Customer.book.rangeTooLong');
      }
      if (_weekdays.isEmpty) return t('p4Pay.book.pickWeekday');
    } else if (_type == _BookType.single) {
      final today = ServerClock.pktNow();
      final chosen = DateTime(_date.year, _date.month, _date.day);
      if (chosen.isBefore(DateTime(today.year, today.month, today.day))) {
        return t('p4Customer.book.pastDate');
      }
      final window = _window;
      if (isPktSlotInPast(pktDateKey(_date), window.$2) ||
          (chosen.year == today.year &&
              chosen.month == today.month &&
              chosen.day == today.day &&
              _minutesFromHhmm(window.$1) <= today.hour * 60 + today.minute)) {
        return t('p4Customer.book.pastTime');
      }
    }
    if (_type != _BookType.immediate &&
        _toMinutes(_to) <= _toMinutes(_from)) {
      return t('p4Pay.book.endBeforeStartTime');
    }
    return null;
  }

  int _minutesFromHhmm(String value) {
    final parts = value.split(':');
    return (int.tryParse(parts.first) ?? 0) * 60 +
        (int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0);
  }

  /// Every date this booking would create — used for busy-slot overlap checks.
  List<String> _occurrences() {
    if (_type == _BookType.immediate) return const [];
    if (_type == _BookType.single) return [_ymd(_date)];
    if (_startDate == null || _endDate == null) return const [];
    final out = <String>[];
    for (var d = DateTime(_startDate!.year, _startDate!.month, _startDate!.day);
        !d.isAfter(DateTime(_endDate!.year, _endDate!.month, _endDate!.day));
        d = d.add(const Duration(days: 1))) {
      if (_weekdays.contains(d.weekday)) out.add(_ymd(d));
    }
    return out;
  }

  /// Checks committed [BusySlot]s on the caregiver's schedule for any overlap.
  String? _busySlotsError(List<BusySlot> busySlots) {
    if (_type == _BookType.immediate || busySlots.isEmpty) return null;
    final w = _window;
    final dates = _occurrences();
    for (final slot in busySlots) {
      if (dates.contains(slot.date) &&
          w.$1.compareTo(slot.timeWindowEnd) < 0 &&
          w.$2.compareTo(slot.timeWindowStart) > 0) {
        return 'Caregiver already has a booking on ${slot.date} (${formatTimeRange12(slot.timeWindowStart, slot.timeWindowEnd)}).';
      }
    }
    return null;
  }

  int? _effectiveOfferedRatePaisa(PublicCaregiver? profile) {
    final raw = int.tryParse(_offeredRateCtrl.text.trim());
    if (raw != null && raw > 0) return raw * 100;
    return profile?.caregiver.ratePerVisit ?? widget.ratePerVisit;
  }

  List<int> _buildRatePresets(int ratePerVisit, int minRate, int? maxRate) {
    final out = <int>{minRate, ratePerVisit};
    if (maxRate != null && maxRate > minRate) {
      final span = maxRate - minRate;
      if (span >= 40000) {
        final rawStep = (span / 3 / 10000).round() * 10000;
        final step = rawStep < 10000 ? 10000 : rawStep;
        for (var v = minRate + step; v < maxRate; v += step) {
          if (out.length >= 4) break;
          out.add(v);
        }
      }
      out.add(maxRate);
    } else if (maxRate == null) {
      final base = minRate > ratePerVisit ? minRate : ratePerVisit;
      out.add(base + 20000);
      out.add(base + 50000);
      out.add(base + 100000);
    }
    return out.toList()..sort();
  }

  String? _rateBracketError(Translate t, PublicCaregiver? profile) {
    if (profile == null) return null;
    final ratePaisa = _effectiveOfferedRatePaisa(profile);
    if (ratePaisa == null) return null;
    final minRate =
        profile.caregiver.minRatePerVisit ?? profile.caregiver.ratePerVisit;
    final maxRate = profile.caregiver.maxRatePerVisit;
    if (ratePaisa < minRate) {
      return maxRate != null
          ? t('p4Customer.book.rateOutOfRange', {
              'min': '${(minRate / 100).round()}',
              'max': '${(maxRate / 100).round()}',
            })
          : t('p4Customer.book.rateBelowMin', {
              'min': '${(minRate / 100).round()}',
            });
    }
    if (maxRate != null && ratePaisa > maxRate) {
      return t('p4Customer.book.rateOutOfRange', {
        'min': '${(minRate / 100).round()}',
        'max': '${(maxRate / 100).round()}',
      });
    }
    if (ratePaisa > 50000000) {
      return t('p4Customer.book.rateTooHigh');
    }
    return null;
  }

  Future<void> _previewPromo(PublicCaregiver? profile) async {
    final code = _promo.text.trim();
    if (code.isEmpty || _quotingPromo) {
      setState(() => _promoQuote = null);
      return;
    }
    setState(() => _quotingPromo = true);
    try {
      final quote = await ref.read(customerApiProvider).promoQuote(
            code,
            widget.caregiverId,
            offeredRate: _effectiveOfferedRatePaisa(profile),
          );
      if (mounted) setState(() => _promoQuote = quote);
    } on ApiError catch (e) {
      if (mounted) {
        setState(() => _promoQuote = null);
        AppToast.show(context, e.message, error: true);
      }
    } finally {
      if (mounted) setState(() => _quotingPromo = false);
    }
  }

  String? _validateStep(
    int step,
    Translate t,
    List<String> caregiverCities,
    List<Address> addresses,
    List<BusySlot> busySlots,
    PublicCaregiver? profile,
  ) {
    if (step == 0) {
      if (_patientId == null) return t('p4Customer.book.selectPatient');
      if (_addressId == null) return t('p4Customer.book.selectAddress');
      if (caregiverCities.isNotEmpty) {
        for (final a in addresses) {
          if (a.id == _addressId && !caregiverCities.contains(a.city)) {
            return t('p4Customer.book.outOfArea');
          }
        }
      }
      return null;
    }
    final baseErr = _validate(t, caregiverCities, addresses);
    if (baseErr != null) return baseErr;
    final rateErr = _rateBracketError(t, profile);
    if (rateErr != null) return rateErr;
    return _busySlotsError(busySlots);
  }

  void _goToStep(
    int target,
    Translate t,
    List<String> caregiverCities,
    List<Address> addresses,
    List<BusySlot> busySlots,
    PublicCaregiver? profile,
  ) {
    if (target == _step || _saving) return;
    if (target < _step) {
      setState(() {
        _submitted = false;
        _step = target;
      });
      return;
    }
    setState(() => _submitted = true);
    for (var s = _step; s < target; s++) {
      final err = _validateStep(
          s, t, caregiverCities, addresses, busySlots, profile);
      if (err != null) {
        AppToast.show(context, err, error: true);
        if (s != _step) setState(() => _step = s);
        return;
      }
    }
    setState(() {
      _submitted = false;
      _step = target;
    });
  }

  void _next(
    Translate t,
    List<String> caregiverCities,
    List<Address> addresses,
    List<BusySlot> busySlots,
    PublicCaregiver? profile,
  ) =>
      _goToStep(
          _step + 1, t, caregiverCities, addresses, busySlots, profile);

  int _toMinutes(TimeOfDay t) => t.hour * 60 + t.minute;

  Future<void> _confirm({String? replaceExistingBookingId}) async {
    final t = ref.read(translateProvider);
    setState(() => _submitted = true);
    final profile =
        ref.read(caregiverProfileProvider(widget.caregiverId)).asData?.value;
    final caregiverCities =
        profile?.caregiver.serviceArea.cities ?? const <String>[];
    final addresses =
        ref.read(customerAddressesProvider).asData?.value ?? const <Address>[];
    final err = _validate(t, caregiverCities, addresses);
    if (err != null) {
      AppToast.show(context, err, error: true);
      return;
    }
    final rateErr = _rateBracketError(t, profile);
    if (rateErr != null) {
      AppToast.show(context, rateErr, error: true);
      return;
    }
    final busyErr = _busySlotsError(profile?.busySlots ?? const <BusySlot>[]);
    if (busyErr != null) {
      AppToast.show(context, busyErr, error: true);
      return;
    }
    setState(() => _saving = true);
    var window = _window;
    final String start;
    final String end;
    List<int>? weekdays;
    bool? immediate;
    switch (_type) {
      case _BookType.recurring:
        start = _ymd(_startDate!);
        end = _ymd(_endDate!);
        weekdays = _weekdays.toList()..sort();
      case _BookType.immediate:
        final now = ServerClock.pktNow();
        final later = now.add(const Duration(hours: 1));
        _date = now;
        window = (
          _hhmm(TimeOfDay(hour: now.hour, minute: now.minute)),
          later.day == now.day
              ? _hhmm(TimeOfDay(hour: later.hour, minute: later.minute))
              : '23:59',
        );
        start = _ymd(now);
        end = start;
        immediate = true;
      case _BookType.single:
        start = _ymd(_date);
        end = start;
    }
    final promo = _promo.text.trim();
    final offeredRate = _effectiveOfferedRatePaisa(profile);
    try {
      final booking =
          await ref.read(customerApiProvider).createBooking(CreateBookingInput(
                patientId: _patientId!,
                caregiverId: widget.caregiverId,
                addressId: _addressId!,
                type: _type == _BookType.recurring
                    ? BookingType.recurring
                    : BookingType.single,
                isImmediate: immediate,
                startDate: start,
                endDate: end,
                timeWindowStart: window.$1,
                timeWindowEnd: window.$2,
                weekdays: weekdays,
                offeredRate: offeredRate,
                promoCode: promo.isEmpty ? null : promo,
                replaceExistingBookingId: replaceExistingBookingId,
              ));
      // Best-effort prescription upload against the fresh booking.
      final file = _prescription;
      if (file != null) {
        try {
          await ref.read(customerApiProvider).uploadPrescription(
                booking.booking.id,
                bytes: file.bytes,
                filename: file.name,
                contentType: file.mime,
              );
        } catch (_) {
          if (mounted) {
            AppToast.show(context, t('p4Pay.book.prescriptionFailed'),
                error: true);
          }
        }
      }
      ref.invalidate(customerBookingsProvider);
      ref.read(customerTabProvider.notifier).select(2);
      if (mounted) {
        AppToast.show(context, t('p4Customer.book.requested'));
        if (widget.onBooked != null) {
          widget.onBooked!(booking.booking.id);
        } else {
          context.go('/customer');
          context.push('/customer/booking/${booking.booking.id}');
        }
      }
    } on ApiError catch (e) {
      if (!mounted) return;
      final visitId = e.details?['visitId'] as String?;
      // `POST /customer/bookings` returns `existingBooking.id`; accept both the
      // nested shape and a flat `blockingBookingId` for forward compatibility.
      final existingBooking = e.details?['existingBooking'];
      final blockingBookingId = (e.details?['blockingBookingId'] as String?) ??
          (existingBooking is Map<String, dynamic>
              ? existingBooking['id'] as String?
              : null);
      if (e.code == 'UNPAID_VISIT_PENDING' && visitId != null) {
        final goPay = await showDialog<bool>(
          context: context,
          builder: (dCtx) => AlertDialog(
            title: Text(t('p4Customer.liveRadar.unpaidBlockedTitle')),
            content: Text(e.message),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dCtx).pop(false),
                child: Text(t('common.actions.cancel')),
              ),
              TextButton(
                onPressed: () => Navigator.of(dCtx).pop(true),
                child: Text(t('p4Customer.liveRadar.payNowCta')),
              ),
            ],
          ),
        );
        if (goPay == true && mounted) {
          context.push('/customer/visit/$visitId');
        }
      } else if (e.code == 'LIVE_VISIT_IN_PROGRESS' && visitId != null) {
        final goVisit = await showDialog<bool>(
          context: context,
          builder: (dCtx) => AlertDialog(
            title: Text(t('p4Customer.liveRadar.liveBlockedTitle')),
            content: Text(e.message),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dCtx).pop(false),
                child: Text(t('common.actions.cancel')),
              ),
              TextButton(
                onPressed: () => Navigator.of(dCtx).pop(true),
                child: Text(t('p4Customer.liveRadar.openVisitCta')),
              ),
            ],
          ),
        );
        if (goVisit == true && mounted) {
          context.push('/customer/visit/$visitId');
        }
      } else if (e.code == 'REPLACEABLE_BOOKING_EXISTS' &&
          blockingBookingId != null) {
        final replace = await showDialog<bool>(
          context: context,
          builder: (dCtx) => AlertDialog(
            title: Text(t('p4Customer.book.replaceBookingTitle')),
            content: Text(e.message),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dCtx).pop(false),
                child: Text(t('common.actions.cancel')),
              ),
              TextButton(
                onPressed: () => Navigator.of(dCtx).pop(true),
                child: Text(t('p4Customer.book.replaceBookingCta')),
              ),
            ],
          ),
        );
        if (replace == true && mounted) {
          setState(() => _saving = false);
          await _confirm(replaceExistingBookingId: blockingBookingId);
          return;
        }
      } else {
        AppToast.show(context, e.message, error: true);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translateProvider);
    final patients = ref.watch(customerPatientsProvider);
    final addresses = ref.watch(customerAddressesProvider);
    final profile = ref
        .watch(caregiverProfileProvider(widget.caregiverId))
        .asData
        ?.value;
    final caregiverCities =
        profile?.caregiver.serviceArea.cities ?? const <String>[];
    final busySlots = profile?.busySlots ?? const <BusySlot>[];
    final canBookImmediate =
        widget.initialImmediate || (profile?.availableNow ?? false);
    final busyWarning = _busySlotsError(busySlots);
    final rateErr = _rateBracketError(t, profile);
    final onActiveVisit = profile?.caregiver.onActiveVisit ?? false;
    final perVisitPaisa = _effectiveOfferedRatePaisa(profile);
    final discountPaisa = _promoQuote?.discountAmount ?? 0;
    final netPerVisitPaisa = perVisitPaisa == null
        ? null
        : (perVisitPaisa - discountPaisa).clamp(0, perVisitPaisa);
    final c = context.care;
    final patientList = patients.asData?.value ?? const <PatientProfile>[];
    final addressList = addresses.asData?.value ?? const <Address>[];
    if (_offeredRateCtrl.text.isEmpty && profile != null) {
      _offeredRateCtrl.text =
          (profile.caregiver.ratePerVisit / 100).round().toString();
    }
    if ((_patientId == null && patientList.isNotEmpty) ||
        (_addressId == null && addressList.isNotEmpty)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _preselect(patientList, addressList));
      });
    }

    return AppScreen(
      title: t('p4Customer.book.title'),
      showBack: true,
      scroll: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: Space.md),
            child: Row(
              children: [
                _StepPill(
                  number: 1,
                  label: t('p4Customer.book.stepWho'),
                  active: _step == 0,
                  done: _step > 0,
                  onTap: () => _goToStep(
                      0, t, caregiverCities, addressList, busySlots, profile),
                ),
                const SizedBox(width: Space.sm),
                _StepPill(
                  number: 2,
                  label: t('p4Customer.book.stepWhen'),
                  active: _step == 1,
                  done: _step > 1,
                  onTap: () => _goToStep(
                      1, t, caregiverCities, addressList, busySlots, profile),
                ),
                const SizedBox(width: Space.sm),
                _StepPill(
                  number: 3,
                  label: t('p4Customer.book.stepReview'),
                  active: _step == 2,
                  done: false,
                  onTap: () => _goToStep(
                      2, t, caregiverCities, addressList, busySlots, profile),
                ),
              ],
            ),
          ),
          if (onActiveVisit && _step != 2) ...[
            _AvailabilityBanner(
              text: t('p4Customer.caregiverProfile.onActiveVisitNotice'),
              isWarning: false,
            ),
            const SizedBox(height: Space.sm),
          ],
          if ((busyWarning ?? rateErr) != null && _step != 2) ...[
            _AvailabilityBanner(
              text: (busyWarning ?? rateErr)!,
              isWarning: true,
            ),
            const SizedBox(height: Space.md),
          ],
          Expanded(
            child: RefreshIndicator(
              color: c.brand(700),
              onRefresh: () async {
                ref.invalidate(customerPatientsProvider);
                ref.invalidate(customerAddressesProvider);
                ref.invalidate(caregiverProfileProvider(widget.caregiverId));
                await Future.wait([
                  ref
                      .read(customerPatientsProvider.future)
                      .catchError((_) => <PatientProfile>[]),
                  ref
                      .read(customerAddressesProvider.future)
                      .catchError((_) => <Address>[]),
                ]);
              },
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                if (_step == 0) ...[
                  if (profile != null) ...[
                    _CaregiverMiniCard(t: t, cg: profile.caregiver),
                    const SizedBox(height: Space.lg),
                  ],
                  Container(
                    padding: const EdgeInsets.all(Space.lg),
                    decoration: BoxDecoration(
                      color: c.surface,
                      borderRadius: BorderRadius.circular(Radii.xl),
                      border: Border.all(color: c.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _SectionHeadWithAction(
                          title: t('p4Customer.book.whoNeedsCare'),
                          actionLabel: widget.onAddPatient == null
                              ? null
                              : t('p4Customer.emergency.add'),
                          onAction: widget.onAddPatient == null
                              ? null
                              : () async {
                                  final id = await widget.onAddPatient!();
                                  if (id != null && mounted) {
                                    ref.invalidate(customerPatientsProvider);
                                    setState(() => _patientId = id);
                                  }
                                },
                        ),
                        patients.when(
                          loading: () => const Skeleton(height: 54),
                          error: (e, _) => ErrorView(
                              error: e,
                              onRetry: () =>
                                  ref.invalidate(customerPatientsProvider)),
                          data: (list) => list.isEmpty
                              ? _AddPrompt(
                                  label: t('p4Customer.book.addPatient'),
                                  icon: LucideIcons.userPlus,
                                  onTap: widget.onAddPatient == null
                                      ? null
                                      : () async {
                                          final id =
                                              await widget.onAddPatient!();
                                          if (id != null && mounted) {
                                            ref.invalidate(
                                                customerPatientsProvider);
                                            setState(() => _patientId = id);
                                          }
                                        },
                                )
                              : Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    AppSelectField<String>(
                                      title: t('p4Customer.book.whoNeedsCare'),
                                      icon: LucideIcons.user,
                                      value: list.any((p) => p.id == _patientId)
                                          ? _patientId
                                          : list.first.id,
                                      options: [
                                        for (final p in list)
                                          (
                                            value: p.id,
                                            label:
                                                '${p.name} · ${p.relationship == 'SELF' ? t('p4Customer.book.you') : t('p4Customer.book.family')}',
                                          ),
                                      ],
                                      onChanged: (id) =>
                                          setState(() => _patientId = id),
                                    ),
                                    if (_submitted && _patientId == null)
                                      _FieldError(
                                          t('p4Customer.book.selectPatient')),
                                  ],
                                ),
                        ),
                        const SizedBox(height: Space.lg),
                        Divider(height: 1, color: c.border),
                        const SizedBox(height: Space.lg),
                        _SectionHeadWithAction(
                          title: t('p4Customer.book.where'),
                          actionLabel: widget.onAddAddress == null
                              ? null
                              : t('p4Customer.emergency.add'),
                          onAction: widget.onAddAddress == null
                              ? null
                              : () async {
                                  final id = await widget.onAddAddress!();
                                  if (id != null && mounted) {
                                    ref.invalidate(customerAddressesProvider);
                                    setState(() => _addressId = id);
                                  }
                                },
                        ),
                        addresses.when(
                          loading: () => const Skeleton(height: 54),
                          error: (e, _) => ErrorView(
                              error: e,
                              onRetry: () =>
                                  ref.invalidate(customerAddressesProvider)),
                          data: (list) {
                            if (list.isEmpty) {
                              return _AddPrompt(
                                label: t('p4Customer.book.addAddress'),
                                icon: LucideIcons.mapPinPlus,
                                onTap: widget.onAddAddress == null
                                    ? null
                                    : () async {
                                        final id = await widget.onAddAddress!();
                                        if (id != null && mounted) {
                                          ref.invalidate(
                                              customerAddressesProvider);
                                          setState(() => _addressId = id);
                                        }
                                      },
                              );
                            }
                            final selectedAddr = list.firstWhere(
                              (a) => a.id == _addressId,
                              orElse: () => list.first,
                            );
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                AppSelectField<String>(
                                  title: t('p4Customer.book.where'),
                                  icon: LucideIcons.mapPin,
                                  value: selectedAddr.id,
                                  options: [
                                    for (final a in list)
                                      (
                                        value: a.id,
                                        label: caregiverCities.isNotEmpty &&
                                                !caregiverCities
                                                    .contains(a.city)
                                            ? '${a.label ?? a.addressLine} (${a.city} · ${t('p4Customer.book.outOfArea')})'
                                            : '${a.label ?? a.addressLine} · ${a.city}',
                                      ),
                                  ],
                                  onChanged: (id) =>
                                      setState(() => _addressId = id),
                                ),
                                if (selectedAddr.addressLine.isNotEmpty) ...[
                                  const SizedBox(height: Space.xs + 2),
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Icon(LucideIcons.navigation,
                                          size: 13, color: c.textMuted),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: AppText(
                                          '${selectedAddr.addressLine}, ${selectedAddr.city}',
                                          variant: TypeVariant.caption,
                                          color: c.textMuted,
                                          maxLines: 2,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                                if (_submitted && _addressId == null)
                                  _FieldError(
                                      t('p4Customer.book.selectAddress')),
                              ],
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: Space.lg),
                  _BookingAssuranceCard(),
                ],
                if (_step == 1) ...[
                _SectionHead(t('p4Pay.book.bookingType')),
                Segmented<_BookType>(
                  value: _type,
                  onChanged: (v) => setState(() => _type = v),
                  options: [
                    SegmentOption(_BookType.single, t('p4Pay.book.type.single')),
                    SegmentOption(
                        _BookType.recurring, t('p4Pay.book.type.recurring')),
                    if (canBookImmediate)
                      SegmentOption(
                          _BookType.immediate, t('p4Pay.book.type.immediate')),
                  ],
                ),
                if (_type == _BookType.immediate) ...[
                  const SizedBox(height: Space.md),
                  _InfoBanner(
                    icon: LucideIcons.zap,
                    text: t('p4Pay.book.asapNote'),
                  ),
                ],
                const SizedBox(height: Space.xl),
                if (_type == _BookType.recurring) ...[
                  _SectionHead(t('p4Pay.book.dateRange')),
                  Row(
                    children: [
                      Expanded(
                        child: AppDateField(
                          label: t('p4Pay.book.startDate'),
                          value: _startDate,
                          firstDate: DateTime.now(),
                          lastDate: DateTime.now().add(const Duration(days: 60)),
                          errorText: _submitted && _startDate == null
                              ? t('p4Pay.book.required')
                              : null,
                          onChanged: (d) => setState(() {
                            _startDate = d;
                            if (_endDate != null && _endDate!.isBefore(d)) {
                              _endDate = d;
                            }
                          }),
                        ),
                      ),
                      const SizedBox(width: Space.md),
                      Expanded(
                        child: AppDateField(
                          label: t('p4Pay.book.endDate'),
                          value: _endDate,
                          firstDate: _startDate ?? DateTime.now(),
                          lastDate: DateTime.now().add(const Duration(days: 60)),
                          errorText: _submitted && _endDate == null
                              ? t('p4Pay.book.required')
                              : null,
                          onChanged: (d) => setState(() => _endDate = d),
                        ),
                      ),
                    ],
                  ),
                  if (_submitted &&
                      (_startDate == null || _endDate == null))
                    _FieldError(t('p4Pay.book.pickRange'))
                  else if (_submitted &&
                      _startDate != null &&
                      _endDate != null &&
                      _endDate!.isBefore(_startDate!))
                    _FieldError(t('p4Pay.book.endBeforeStart'))
                  else if (_submitted &&
                      _startDate != null &&
                      _endDate != null &&
                      _endDate!.difference(_startDate!).inDays > 60)
                    _FieldError(t('p4Customer.book.rangeTooLong')),
                  const SizedBox(height: Space.xl),
                  _SectionHead(t('p4Pay.book.whichDays')),
                  _WeekdayPicker(
                    t: t,
                    selected: _weekdays,
                    onToggle: (d) => setState(() {
                      _weekdays.contains(d)
                          ? _weekdays.remove(d)
                          : _weekdays.add(d);
                    }),
                  ),
                  if (_submitted && _weekdays.isEmpty)
                    _FieldError(t('p4Pay.book.pickWeekday')),
                ] else if (_type != _BookType.immediate) ...[
                  _SectionHead(t('p4Customer.book.chooseDate')),
                  _SingleDateField(
                    date: _date,
                    onChanged: (d) => setState(() {
                      _date = d;
                      _syncTimeForDate(d);
                    }),
                  ),
                ],
                if (_type != _BookType.immediate) ...[
                  const SizedBox(height: Space.xl),
                  _SectionHead(t('p4Customer.book.chooseTime')),
                  _CustomTimeRow(
                    t: t,
                    from: _from,
                    to: _to,
                    onFrom: (v) => setState(() {
                      _from = v;
                      if (_toMinutes(_to) <= _toMinutes(v)) {
                        final endMin = (_toMinutes(v) + 60).clamp(0, 23 * 60 + 59);
                        _to = TimeOfDay(hour: endMin ~/ 60, minute: endMin % 60);
                      }
                    }),
                    onTo: (v) => setState(() => _to = v),
                  ),
                ],
                if (profile != null) ...[
                  const SizedBox(height: Space.xl),
                  _SectionHead(t('p4Customer.book.offeredRateTitle')),
                  Builder(builder: (context) {
                    final minRate = profile.caregiver.minRatePerVisit ??
                        profile.caregiver.ratePerVisit;
                    final maxRate = profile.caregiver.maxRatePerVisit;
                    final presets = _buildRatePresets(
                      profile.caregiver.ratePerVisit,
                      minRate,
                      maxRate,
                    );
                    if (presets.length <= 1) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.only(bottom: Space.sm),
                      child: Wrap(
                        spacing: Space.xs,
                        runSpacing: Space.xs,
                        children: presets.map((presetPaisa) {
                          final selected = perVisitPaisa == presetPaisa;
                          final pkr = (presetPaisa / 100).round();
                          return ChoiceChip(
                            label: AppText(
                              'PKR $pkr',
                              variant: TypeVariant.caption,
                              weight: AppFontWeight.bold,
                              numeric: true,
                              color: selected ? Colors.white : c.text,
                            ),
                            selected: selected,
                            selectedColor: c.brand(600),
                            backgroundColor: c.surface,
                            side: BorderSide(
                              color: selected ? c.brand(600) : c.border,
                            ),
                            showCheckmark: false,
                            onSelected: (_) {
                              setState(() {
                                _offeredRateCtrl.text = '$pkr';
                                _promoQuote = null;
                              });
                            },
                          );
                        }).toList(growable: false),
                      ),
                    );
                  }),
                  AppTextField(
                    hint: 'PKR',
                    controller: _offeredRateCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    errorText: _submitted ? rateErr : null,
                    onChanged: (_) => setState(() => _promoQuote = null),
                  ),
                  const SizedBox(height: 4),
                  AppText(
                    profile.caregiver.maxRatePerVisit != null
                        ? t('p4Customer.book.offeredRateRange', {
                            'min':
                                '${((profile.caregiver.minRatePerVisit ?? profile.caregiver.ratePerVisit) / 100).round()}',
                            'max':
                                '${(profile.caregiver.maxRatePerVisit! / 100).round()}',
                          })
                        : t('p4Customer.book.offeredRateMinHint', {
                            'min':
                                '${((profile.caregiver.minRatePerVisit ?? profile.caregiver.ratePerVisit) / 100).round()}',
                          }),
                    variant: TypeVariant.caption,
                    color: c.textMuted,
                  ),
                ],
                const SizedBox(height: Space.xl),
                _SectionHead(t('p4Pay.book.promoCode')),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: AppTextField(
                        hint: t('p4Pay.book.promoHint'),
                        controller: _promo,
                        prefix: Icon(LucideIcons.ticket,
                            size: 18, color: c.textMuted),
                        textInputAction: TextInputAction.done,
                        onChanged: (_) => setState(() => _promoQuote = null),
                      ),
                    ),
                    const SizedBox(width: Space.sm),
                    AppButton(
                      label: t('p4Customer.book.applyPromo'),
                      variant: ButtonVariant.secondary,
                      loading: _quotingPromo,
                      onPressed:
                          _quotingPromo ? null : () => _previewPromo(profile),
                    ),
                  ],
                ),
                if (_promoQuote != null) ...[
                  const SizedBox(height: 4),
                  AppText(
                    t('p4Customer.book.promoApplied', {
                      'code': _promoQuote!.code,
                      'discount':
                          '${(_promoQuote!.discountAmount / 100).round()}',
                    }),
                    variant: TypeVariant.caption,
                    weight: AppFontWeight.bold,
                    color: c.feedback('success700'),
                  ),
                ],
                const SizedBox(height: Space.xl),
                _SectionHead(t('p4Pay.book.prescription')),
                _PrescriptionPicker(
                  t: t,
                  name: _prescription?.name,
                  onPick: _pickPrescription,
                  onClear: () => setState(() => _prescription = null),
                ),
                const SizedBox(height: Space.lg),
                ],
                if (_step == 2) ...[
                  if (profile != null) ...[
                    _CaregiverMiniCard(t: t, cg: profile.caregiver),
                    const SizedBox(height: Space.lg),
                  ],
                  _SectionHead(t('p4Customer.book.reviewTitle')),
                  Container(
                    decoration: BoxDecoration(
                      color: c.surface,
                      borderRadius: BorderRadius.circular(Radii.xl),
                      border: Border.all(color: c.border),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black
                              .withValues(alpha: c.isDark ? 0.22 : 0.04),
                          blurRadius: 14,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      children: [
                        _ReviewTile(
                          icon: LucideIcons.user,
                          label: t('p4Customer.book.patient'),
                          value: _patientName(patientList),
                          onEdit: () => setState(() => _step = 0),
                        ),
                        Divider(
                            height: 1,
                            color: c.border,
                            indent: Space.md,
                            endIndent: Space.md),
                        _ReviewTile(
                          icon: LucideIcons.mapPin,
                          label: t('p4Customer.book.address'),
                          value: _addressFull(addressList),
                          onEdit: () => setState(() => _step = 0),
                        ),
                        Divider(
                            height: 1,
                            color: c.border,
                            indent: Space.md,
                            endIndent: Space.md),
                        _ReviewTile(
                          icon: LucideIcons.calendarClock,
                          label: t('p4Customer.book.schedule'),
                          value: _scheduleSummary(t),
                          onEdit: () => setState(() => _step = 1),
                        ),
                        Divider(
                            height: 1,
                            color: c.border,
                            indent: Space.md,
                            endIndent: Space.md),
                        _ReviewTile(
                          icon: _type == _BookType.immediate
                              ? LucideIcons.zap
                              : (_type == _BookType.recurring
                                  ? LucideIcons.repeat
                                  : LucideIcons.calendarCheck),
                          label: t('p4Pay.book.bookingType'),
                          value:
                              '${t('p4Pay.book.type.${_type.name}')} · ${t('p4Customer.book.visits', {'n': _visitCount()})}',
                        ),
                        if (_promo.text.trim().isNotEmpty) ...[
                          Divider(
                              height: 1,
                              color: c.border,
                              indent: Space.md,
                              endIndent: Space.md),
                          _ReviewTile(
                            icon: LucideIcons.ticket,
                            label: t('p4Pay.book.promoCode'),
                            value: _promo.text.trim().toUpperCase(),
                            onEdit: () => setState(() => _step = 1),
                          ),
                        ],
                        if (_prescription != null) ...[
                          Divider(
                              height: 1,
                              color: c.border,
                              indent: Space.md,
                              endIndent: Space.md),
                          _ReviewTile(
                            icon: LucideIcons.fileText,
                            label: t('p4Pay.book.prescription'),
                            value: _prescription!.name,
                            onEdit: () => setState(() => _step = 1),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: Space.md),
                  Container(
                    padding: const EdgeInsets.all(Space.md),
                    decoration: BoxDecoration(
                      color: c.brand(50).withValues(alpha: c.isDark ? 0.16 : 0.7),
                      borderRadius: BorderRadius.circular(Radii.lg),
                      border: Border.all(
                          color: c.brand(200).withValues(alpha: 0.7)),
                    ),
                    child: Row(
                      children: [
                        Icon(LucideIcons.shieldCheck,
                            size: 18, color: c.brand(700)),
                        const SizedBox(width: Space.sm),
                        Expanded(
                          child: AppText(
                            'No upfront charge — pay by Cash or Card after your visit is completed.',
                            variant: TypeVariant.caption,
                            weight: AppFontWeight.semibold,
                            color: c.brand(800),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: Space.lg),
                ],
              ],
            ),
            ),
          ),
          // The figure that matters, on a soft mint panel — the Confirm button
          // below stays the only solid teal element on the screen.
          if (netPerVisitPaisa != null)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.md),
              child: Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: Space.md, vertical: Space.md),
                decoration: BoxDecoration(
                  color: c.brand(50),
                  borderRadius: BorderRadius.circular(Radii.card),
                ),
                child: Row(
                  children: [
                    Icon(LucideIcons.receipt, size: 18, color: c.brand(700)),
                    const SizedBox(width: Space.sm),
                    AppText(t('p4Customer.book.estimate'),
                        variant: TypeVariant.small,
                        weight: AppFontWeight.semibold,
                        color: c.brand(800)),
                    const Spacer(),
                    AppText(
                        'Rs ${((netPerVisitPaisa / 100) * _visitCount()).round()}',
                        variant: TypeVariant.title,
                        weight: AppFontWeight.extrabold,
                        color: c.brand(800),
                        numeric: true),
                  ],
                ),
              ),
            ),
          Row(
            children: [
              if (_step > 0) ...[
                Expanded(
                  child: AppButton(
                    label: t('common.actions.back'),
                    variant: ButtonVariant.secondary,
                    onPressed: _saving
                        ? null
                        : () => setState(() {
                              _submitted = false;
                              _step -= 1;
                            }),
                  ),
                ),
                const SizedBox(width: Space.md),
              ],
              Expanded(
                child: AppButton(
                  label: _step == 2
                      ? t('p4Customer.book.confirm')
                      : t('common.actions.continue'),
                  block: true,
                  loading: _saving,
                  onPressed: _saving
                      ? null
                      : () {
                          if (_step == 2) {
                            _confirm();
                          } else {
                            _next(t, caregiverCities, addressList,
                                busySlots, profile);
                          }
                        },
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.sm),
        ],
      ),
    );
  }
}

/// Bold section title, with no decorative icon beside the heading.
class _SectionHead extends StatelessWidget {
  const _SectionHead(this.title);
  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.md),
      child: AppText(title,
          variant: TypeVariant.lead,
          weight: AppFontWeight.extrabold,
          color: context.care.text,
          maxLines: 1),
    );
  }
}

/// A settings-style row (mint icon chip + bold label + chevron) used by the
/// "where is the prescription from" sheet.
class _SourceRow extends StatelessWidget {
  const _SourceRow(
      {required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return PressScale(
      onTap: onTap,
      scale: 0.995,
      child: Padding(
        padding: const EdgeInsets.all(Space.md),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: c.brand(50),
                borderRadius: BorderRadius.circular(Radii.md),
              ),
              child: Icon(icon, size: 20, color: c.brand(700)),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: AppText(label,
                  variant: TypeVariant.body,
                  weight: AppFontWeight.bold,
                  maxLines: 1),
            ),
            Icon(LucideIcons.chevronRight, size: 18, color: c.textSubtle),
          ],
        ),
      ),
    );
  }
}

class _InfoBanner extends StatelessWidget {
  const _InfoBanner({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(
        color: c.accent(50),
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: c.accent(200)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: c.accent(700)),
          const SizedBox(width: Space.sm),
          Expanded(
            child: AppText(text,
                variant: TypeVariant.small,
                weight: AppFontWeight.semibold,
                color: c.accent(700)),
          ),
        ],
      ),
    );
  }
}

class _WeekdayPicker extends StatelessWidget {
  const _WeekdayPicker(
      {required this.t, required this.selected, required this.onToggle});
  final Translate t;
  final Set<int> selected;
  final ValueChanged<int> onToggle;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    const keys = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];
    return Row(
      children: [
        for (var i = 0; i < 7; i++) ...[
          if (i > 0) const SizedBox(width: Space.xs),
          Expanded(
            child: GestureDetector(
              onTap: () => onToggle(i + 1),
              behavior: HitTestBehavior.opaque,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                height: 46,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected.contains(i + 1) ? c.brand(700) : c.surface,
                  borderRadius: BorderRadius.circular(Radii.md),
                  border: Border.all(
                      color: selected.contains(i + 1) ? c.brand(700) : c.border),
                ),
                child: AppText(
                  t('p4Pay.book.weekday.${keys[i]}'),
                  variant: TypeVariant.caption,
                  weight: AppFontWeight.bold,
                  color: selected.contains(i + 1)
                      ? (c.isDark ? c.brand(950) : Colors.white)
                      : c.textMuted,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _CustomTimeRow extends StatelessWidget {
  const _CustomTimeRow({
    required this.t,
    required this.from,
    required this.to,
    required this.onFrom,
    required this.onTo,
  });
  final Translate t;
  final TimeOfDay from;
  final TimeOfDay to;
  final ValueChanged<TimeOfDay> onFrom;
  final ValueChanged<TimeOfDay> onTo;

  /// One tap picks a whole one-hour window instead of dialling every minute.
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

  void _applyQuickSlot(TimeOfDay slot) {
    onFrom(slot);
    final end = (slot.hour * 60 + slot.minute + 60).clamp(0, 23 * 60 + 59);
    onTo(TimeOfDay(hour: end ~/ 60, minute: end % 60));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: _TimeButton(
                  label: t('p4Pay.book.from'), value: from, onChanged: onFrom),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: _TimeButton(
                  label: t('p4Pay.book.to'), value: to, onChanged: onTo),
            ),
          ],
        ),
        const SizedBox(height: Space.sm),
        AppText('Quick 1-hour slots',
            variant: TypeVariant.caption, color: c.textMuted),
        const SizedBox(height: Space.xs),
        Wrap(
          spacing: Space.xs,
          runSpacing: Space.xs,
          children: [
            for (final slot in _quickSlots)
              InkWell(
                onTap: () => _applyQuickSlot(slot),
                borderRadius: BorderRadius.circular(Radii.md),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: Space.sm, vertical: Space.xs),
                  decoration: BoxDecoration(
                    color: c.surfaceMuted,
                    borderRadius: BorderRadius.circular(Radii.md),
                    border: Border.all(color: c.border),
                  ),
                  child: AppText(formatTimeOfDay12(slot),
                      variant: TypeVariant.small,
                      weight: AppFontWeight.semibold,
                      color: c.brand(700)),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _TimeButton extends StatelessWidget {
  const _TimeButton(
      {required this.label, required this.value, required this.onChanged});
  final String label;
  final TimeOfDay value;
  final ValueChanged<TimeOfDay> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppText(label,
            variant: TypeVariant.small,
            weight: AppFontWeight.semibold,
            color: c.textMuted),
        const SizedBox(height: Space.xs),
        InkWell(
          borderRadius: BorderRadius.circular(Radii.md),
          onTap: () async {
            final picked = await showTimePicker(
              context: context,
              initialTime: value,
              builder: (pickerCtx, child) => Directionality(
                textDirection: TextDirection.ltr,
                child: child ?? const SizedBox.shrink(),
              ),
            );
            if (picked != null) onChanged(picked);
          },
          child: Container(
            height: 52,
            padding: const EdgeInsets.symmetric(horizontal: Space.lg),
            decoration: BoxDecoration(
              color: c.surfaceMuted,
              borderRadius: BorderRadius.circular(Radii.md),
              border: Border.all(color: c.border),
            ),
            child: Row(
              children: [
                Icon(LucideIcons.clock, size: 18, color: c.textMuted),
                const SizedBox(width: Space.sm),
                AppText(formatTimeOfDay12(value), weight: AppFontWeight.semibold),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _PrescriptionPicker extends StatelessWidget {
  const _PrescriptionPicker({
    required this.t,
    required this.name,
    required this.onPick,
    required this.onClear,
  });
  final Translate t;
  final String? name;
  final VoidCallback onPick;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    if (name == null) {
      return GestureDetector(
        onTap: onPick,
        behavior: HitTestBehavior.opaque,
        child: Container(
          padding: const EdgeInsets.all(Space.lg),
          decoration: BoxDecoration(
            color: c.surfaceMuted,
            borderRadius: BorderRadius.circular(Radii.md),
            border: Border.all(
                color: c.border, style: BorderStyle.solid, width: 1),
          ),
          child: Row(
            children: [
              Icon(LucideIcons.paperclip, size: 20, color: c.brand(700)),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppText(t('p4Pay.book.addPrescription'),
                        weight: AppFontWeight.semibold),
                    AppText(t('p4Pay.book.prescriptionHint'),
                        variant: TypeVariant.caption, color: c.textMuted),
                  ],
                ),
              ),
              Icon(LucideIcons.plus, size: 18, color: c.textMuted),
            ],
          ),
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(
        color: c.brand(50),
        borderRadius: BorderRadius.circular(Radii.md),
        border: Border.all(color: c.brand(200)),
      ),
      child: Row(
        children: [
          Icon(LucideIcons.fileCheck, size: 20, color: c.brand(700)),
          const SizedBox(width: Space.md),
          Expanded(
            child: AppText(name!,
                weight: AppFontWeight.semibold, maxLines: 1, color: c.brand(800)),
          ),
          IconButton(
            onPressed: onClear,
            icon: Icon(LucideIcons.x, size: 18, color: c.textMuted),
            tooltip: t('p4Pay.book.removeFile'),
          ),
        ],
      ),
    );
  }
}

class _SectionHeadWithAction extends StatelessWidget {
  const _SectionHeadWithAction({
    required this.title,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.sm),
      child: Row(
        children: [
          Expanded(
            child: AppText(
              title,
              variant: TypeVariant.lead,
              weight: AppFontWeight.extrabold,
              color: c.text,
              maxLines: 1,
            ),
          ),
          if (actionLabel != null && onAction != null)
            PressScale(
              onTap: onAction,
              scale: 0.96,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: c.brand(50),
                  borderRadius: BorderRadius.circular(Radii.pill),
                  border: Border.all(color: c.brand(200)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(LucideIcons.plus, size: 13, color: c.brand(700)),
                    const SizedBox(width: 4),
                    AppText(
                      actionLabel!,
                      variant: TypeVariant.caption,
                      weight: AppFontWeight.bold,
                      color: c.brand(700),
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

class _AvailabilityBanner extends StatelessWidget {
  const _AvailabilityBanner({required this.text, required this.isWarning});
  final String text;
  final bool isWarning;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final bg = isWarning ? c.dangerSoft : c.brand(50);
    final border = isWarning ? c.feedback('danger200') : c.brand(200);
    final fg = isWarning ? c.feedback('danger700') : c.brand(700);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(Radii.md),
        border: Border.all(color: border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            isWarning ? LucideIcons.clockAlert : LucideIcons.clock,
            size: 16,
            color: fg,
          ),
          const SizedBox(width: Space.sm),
          Expanded(
            child: AppText(
              text,
              variant: TypeVariant.small,
              weight: AppFontWeight.semibold,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}

class _AddPrompt extends StatelessWidget {
  const _AddPrompt({required this.label, required this.icon, required this.onTap});
  final String label;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return AppButton(
      label: label,
      icon: icon,
      variant: ButtonVariant.secondary,
      onPressed: onTap,
    );
  }
}

/// Clean calendar date picker matching web parity + quick Today / Tomorrow
/// shortcuts so the user never scrolls through tall bulky date cards.
class _SingleDateField extends StatelessWidget {
  const _SingleDateField({required this.date, required this.onChanged});
  final DateTime date;
  final ValueChanged<DateTime> onChanged;

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = today.add(const Duration(days: 1));
    final isToday = _sameDay(date, today);
    final isTomorrow = _sameDay(date, tomorrow);

    Widget quickChip(String label, bool active, VoidCallback onTap) {
      return PressScale(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: active ? c.brand(700) : c.surface,
            borderRadius: BorderRadius.circular(Radii.pill),
            border: Border.all(color: active ? c.brand(700) : c.border),
          ),
          child: AppText(
            label,
            variant: TypeVariant.caption,
            weight: AppFontWeight.bold,
            color: active ? Colors.white : c.text,
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppDateField(
          value: date,
          firstDate: today,
          lastDate: today.add(const Duration(days: 60)),
          onChanged: onChanged,
        ),
        const SizedBox(height: Space.sm),
        Row(
          children: [
            quickChip('Today', isToday, () => onChanged(today)),
            const SizedBox(width: Space.xs + 2),
            quickChip('Tomorrow', isTomorrow, () => onChanged(tomorrow)),
          ],
        ),
      ],
    );
  }
}

/// Compact 3-step progress. Tappable so users can jump between steps cleanly.
class _StepPill extends StatelessWidget {
  const _StepPill({
    required this.number,
    required this.label,
    required this.active,
    required this.done,
    this.onTap,
  });

  final int number;
  final String label;
  final bool active;
  final bool done;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final color = active ? c.brand(700) : (done ? c.brand(400) : c.border);
    return Expanded(
      child: PressScale(
        onTap: onTap,
        scale: 0.97,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: Space.sm),
          decoration: BoxDecoration(
            color: active ? c.brand(50) : c.surface,
            borderRadius: BorderRadius.circular(Radii.md),
            border: Border.all(color: color),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 18,
                height: 18,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: active || done ? color : c.surfaceMuted,
                  shape: BoxShape.circle,
                ),
                child: AppText(
                  done ? '✓' : '$number',
                  variant: TypeVariant.caption,
                  weight: AppFontWeight.bold,
                  numeric: true,
                  color: active || done
                      ? (c.isDark ? c.brand(950) : Colors.white)
                      : c.textMuted,
                ),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: AppText(
                  label,
                  variant: TypeVariant.caption,
                  weight: active ? AppFontWeight.bold : AppFontWeight.medium,
                  color: active ? c.brand(800) : c.textMuted,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FieldError extends StatelessWidget {
  const _FieldError(this.message);
  final String message;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Padding(
      padding: const EdgeInsets.only(top: Space.sm),
      child: AppText(
        message,
        variant: TypeVariant.small,
        weight: AppFontWeight.semibold,
        color: c.feedback('danger600'),
      ),
    );
  }
}

class _ReviewTile extends StatelessWidget {
  const _ReviewTile({
    required this.icon,
    required this.label,
    required this.value,
    this.onEdit,
  });

  final IconData icon;
  final String label;
  final String value;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Padding(
      padding: const EdgeInsets.all(Space.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: c.brand(50),
              borderRadius: BorderRadius.circular(Radii.md),
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: 17, color: c.brand(700)),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                AppText(
                  label,
                  variant: TypeVariant.caption,
                  color: c.textMuted,
                ),
                const SizedBox(height: 2),
                AppText(
                  value,
                  variant: TypeVariant.small,
                  weight: AppFontWeight.bold,
                  color: c.text,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          if (onEdit != null) ...[
            const SizedBox(width: Space.sm),
            GestureDetector(
              onTap: onEdit,
              behavior: HitTestBehavior.opaque,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                child: AppText(
                  'Edit',
                  variant: TypeVariant.caption,
                  weight: AppFontWeight.bold,
                  color: c.brand(700),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _CaregiverMiniCard extends StatelessWidget {
  const _CaregiverMiniCard({required this.t, required this.cg});
  final Translate t;
  final CaregiverSearchItem cg;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final name = cg.user.fullName.isEmpty
        ? t('p4Customer.caregiverProfile.caregiverFallback')
        : cg.user.fullName;
    final role = specialtyLabel(t, cg.specialty);
    final rate = (cg.ratePerVisit / 100).round();

    return Container(
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.xl),
        border: Border.all(color: c.border),
      ),
      child: Row(
        children: [
          Avatar(
            name: name,
            photoUrl: cg.photoUrl,
            size: 46,
            colorful: true,
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                AppText(
                  name,
                  variant: TypeVariant.body,
                  weight: AppFontWeight.extrabold,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    AppText(
                      role,
                      variant: TypeVariant.caption,
                      color: c.textMuted,
                    ),
                    const SizedBox(width: 6),
                    Icon(Icons.star_rounded, size: 13, color: c.accent(500)),
                    const SizedBox(width: 2),
                    AppText(
                      cg.ratingAverage,
                      variant: TypeVariant.caption,
                      weight: AppFontWeight.bold,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: Space.sm),
          AppText(
            'Rs $rate',
            variant: TypeVariant.body,
            weight: AppFontWeight.extrabold,
            color: c.brand(700),
            numeric: true,
          ),
        ],
      ),
    );
  }
}

class _BookingAssuranceCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final c = context.care;
    const items = [
      (
        icon: LucideIcons.shieldCheck,
        title: 'Verified care professional',
        sub: 'Licensed & background checked by CareSaath',
      ),
      (
        icon: LucideIcons.wallet,
        title: 'Pay after your visit',
        sub: 'Cash or Card once your visit is completed',
      ),
      (
        icon: LucideIcons.clock,
        title: 'Live visit updates',
        sub: 'Track confirmation, arrival & care notes in real time',
      ),
    ];

    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        color: c.brand(50).withValues(alpha: c.isDark ? 0.16 : 0.65),
        borderRadius: BorderRadius.circular(Radii.xl),
        border: Border.all(color: c.brand(200).withValues(alpha: 0.7)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(height: Space.md),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: c.surface,
                    borderRadius: BorderRadius.circular(Radii.md),
                  ),
                  alignment: Alignment.center,
                  child: Icon(items[i].icon, size: 15, color: c.brand(700)),
                ),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AppText(
                        items[i].title,
                        variant: TypeVariant.small,
                        weight: AppFontWeight.bold,
                        color: c.text,
                      ),
                      const SizedBox(height: 1),
                      AppText(
                        items[i].sub,
                        variant: TypeVariant.caption,
                        color: c.textMuted,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
