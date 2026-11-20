import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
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
import '../../../shared/widgets/segmented.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/toast.dart';
import '../data/customer_providers.dart';
import '../domain/address.dart';
import '../domain/booking.dart';
import '../domain/customer_enums.dart';
import '../domain/patient.dart';
import 'caregiver_profile_screen.dart' show caregiverProfileProvider;

const _slots = [
  (nameKey: 'morning', start: '09:00', end: '11:00', icon: LucideIcons.sunrise),
  (nameKey: 'midday', start: '11:00', end: '13:00', icon: LucideIcons.sun),
  (nameKey: 'afternoon', start: '14:00', end: '16:00', icon: LucideIcons.sun),
  (nameKey: 'evening', start: '17:00', end: '19:00', icon: LucideIcons.moon),
];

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

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

typedef _Picked = ({List<int> bytes, String name, String mime});

/// Create a booking for a caregiver. Supports the single-visit, recurring and
/// ASAP (immediate) shapes the web offers: patient, address, a date (or a
/// date-range + weekdays for recurring), a preset or custom time window, an
/// optional promo code and an optional prescription upload.
class BookScreen extends ConsumerStatefulWidget {
  const BookScreen({
    super.key,
    required this.caregiverId,
    this.ratePerVisit,
    this.onAddPatient,
    this.onAddAddress,
    this.onBooked,
  });

  final String caregiverId;
  final int? ratePerVisit;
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
  _BookType _type = _BookType.single;

  // Single / immediate date.
  DateTime _date = DateTime.now();
  // Recurring range.
  DateTime? _startDate;
  DateTime? _endDate;
  final Set<int> _weekdays = {}; // 1 = Mon … 7 = Sun (ISO)

  // Time window.
  bool _customTime = false;
  int _slot = 0;
  TimeOfDay _from = const TimeOfDay(hour: 9, minute: 0);
  TimeOfDay _to = const TimeOfDay(hour: 11, minute: 0);

  final _promo = TextEditingController();
  _Picked? _prescription;

  bool _saving = false;
  bool _submitted = false;

  @override
  void dispose() {
    _promo.dispose();
    super.dispose();
  }

  (String start, String end) get _window => _customTime
      ? (_hhmm(_from), _hhmm(_to))
      : (_slots[_slot].start, _slots[_slot].end);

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

  String _addressLabel(List<Address> addresses) {
    for (final a in addresses) {
      if (a.id == _addressId) return a.label ?? a.addressLine;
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
      final today = DateTime.now();
      final chosen = DateTime(_date.year, _date.month, _date.day);
      if (chosen.isBefore(DateTime(today.year, today.month, today.day))) {
        return t('p4Customer.book.pastDate');
      }
      final window = _window;
      final startMinutes = _minutesFromHhmm(window.$1);
      if (chosen.year == today.year &&
          chosen.month == today.month &&
          chosen.day == today.day &&
          startMinutes <= today.hour * 60 + today.minute) {
        return t('p4Customer.book.pastTime');
      }
    }
    if (_type != _BookType.immediate &&
        _customTime &&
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

  String? _validateStep(
    int step,
    Translate t,
    List<String> caregiverCities,
    List<Address> addresses,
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
    if (step == 1) return _validate(t, caregiverCities, addresses);
    return _validate(t, caregiverCities, addresses);
  }

  void _next(
    Translate t,
    List<String> caregiverCities,
    List<Address> addresses,
  ) {
    setState(() => _submitted = true);
    final err = _validateStep(_step, t, caregiverCities, addresses);
    if (err != null) {
      AppToast.show(context, err, error: true);
      return;
    }
    setState(() {
      _submitted = false;
      _step += 1;
    });
  }


  int _toMinutes(TimeOfDay t) => t.hour * 60 + t.minute;

  Future<void> _confirm() async {
    final t = ref.read(translateProvider);
    setState(() => _submitted = true);
    final caregiverCities = ref
            .read(caregiverProfileProvider(widget.caregiverId))
            .asData
            ?.value
            .caregiver
            .serviceArea
            .cities ??
        const <String>[];
    final addresses =
        ref.read(customerAddressesProvider).asData?.value ?? const <Address>[];
    final err = _validate(t, caregiverCities, addresses);
    if (err != null) {
      AppToast.show(context, err, error: true);
      return;
    }
    setState(() => _saving = true);
    // ASAP must use the current clock, not a stale slot chosen minutes ago.
    // Web does the same: now → now + 1 hour.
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
        final now = DateTime.now();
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
                promoCode: promo.isEmpty ? null : promo,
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
      if (mounted) AppToast.show(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translateProvider);
    final patients = ref.watch(customerPatientsProvider);
    final addresses = ref.watch(customerAddressesProvider);
    // Non-blocking: the guard only needs the cities, and an empty list (or a
    // still-loading/error profile) means no restriction, matching the web.
    final caregiverCities = ref
            .watch(caregiverProfileProvider(widget.caregiverId))
            .asData
            ?.value
            .caregiver
            .serviceArea
            .cities ??
        const <String>[];
    final c = context.care;
    final patientList = patients.asData?.value ?? const <PatientProfile>[];
    final addressList = addresses.asData?.value ?? const <Address>[];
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
                    done: _step > 0),
                const SizedBox(width: Space.sm),
                _StepPill(
                    number: 2,
                    label: t('p4Customer.book.stepWhen'),
                    active: _step == 1,
                    done: _step > 1),
                const SizedBox(width: Space.sm),
                _StepPill(
                    number: 3,
                    label: t('p4Customer.book.stepReview'),
                    active: _step == 2,
                    done: false),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              children: [
                if (_step == 0) ...[
                _SectionHead(t('p4Customer.book.whoNeedsCare')),
                patients.when(
                  loading: () => const Skeleton(height: 56),
                  error: (e, _) => ErrorView(
                      error: e,
                      onRetry: () => ref.invalidate(customerPatientsProvider)),
                  data: (list) => list.isEmpty
                      ? _AddPrompt(
                          label: t('p4Customer.book.addPatient'),
                          icon: LucideIcons.userPlus,
                          onTap: widget.onAddPatient == null
                              ? null
                              : () async {
                                  final id = await widget.onAddPatient!();
                                  if (id != null && mounted) {
                                    setState(() => _patientId = id);
                                  }
                                })
                      : Column(
                          children: [
                            _ChoiceWrap(
                              options: [
                                for (final p in list)
                                  (
                                    id: p.id,
                                    label: '${p.name} · ${p.relationship == 'SELF' ? t('p4Customer.book.you') : t('p4Customer.book.family')}',
                                    sub: (p.medicalContext ?? '').trim(),
                                  )
                              ],
                              selected: _patientId,
                              onSelect: (id) =>
                                  setState(() => _patientId = id),
                            ),
                            if (_submitted && _patientId == null)
                              _FieldError(t('p4Customer.book.selectPatient')),
                            if (widget.onAddPatient != null) ...[
                              const SizedBox(height: Space.sm),
                              AppButton(
                                label: t('p4Customer.book.addPatient'),
                                icon: LucideIcons.userPlus,
                                variant: ButtonVariant.secondary,
                                onPressed: () async {
                                  final id = await widget.onAddPatient!();
                                  if (id != null && mounted) {
                                    setState(() => _patientId = id);
                                  }
                                },
                              ),
                            ],
                          ],
                        ),
                ),
                const SizedBox(height: Space.xl),
                _SectionHead(t('p4Customer.book.where')),
                addresses.when(
                  loading: () => const Skeleton(height: 56),
                  error: (e, _) => ErrorView(
                      error: e,
                      onRetry: () => ref.invalidate(customerAddressesProvider)),
                  data: (list) => list.isEmpty
                      ? _AddPrompt(
                          label: t('p4Customer.book.addAddress'),
                          icon: LucideIcons.mapPinPlus,
                          onTap: widget.onAddAddress == null
                              ? null
                              : () async {
                                  final id = await widget.onAddAddress!();
                                  if (id != null && mounted) {
                                    setState(() => _addressId = id);
                                  }
                                })
                      : Column(
                          children: [
                            _ChoiceColumn(
                              options: [
                                for (final a in list)
                                  (
                                    id: a.id,
                                    label: a.label ?? a.addressLine,
                                    sub: caregiverCities.isNotEmpty &&
                                            !caregiverCities.contains(a.city)
                                        ? '${a.city} · ${t('p4Customer.book.outOfArea')}'
                                        : a.city,
                                  )
                              ],
                              selected: _addressId,
                              onSelect: (id) =>
                                  setState(() => _addressId = id),
                            ),
                            if (_submitted && _addressId == null)
                              _FieldError(t('p4Customer.book.selectAddress')),
                            if (widget.onAddAddress != null) ...[
                              const SizedBox(height: Space.sm),
                              AppButton(
                                label: t('p4Customer.book.addAddress'),
                                icon: LucideIcons.mapPinPlus,
                                variant: ButtonVariant.secondary,
                                onPressed: () async {
                                  final id = await widget.onAddAddress!();
                                  if (id != null && mounted) {
                                    setState(() => _addressId = id);
                                  }
                                },
                              ),
                            ],
                          ],
                        ),
                ),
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
                  _DatePicker(
                      date: _date, onSelect: (d) => setState(() => _date = d)),
                ],
                if (_type != _BookType.immediate) ...[
                  const SizedBox(height: Space.xl),
                  Row(
                    children: [
                      Expanded(
                        child: AppText(t('p4Customer.book.chooseTime'),
                            variant: TypeVariant.lead,
                            weight: AppFontWeight.extrabold,
                            color: c.text,
                            maxLines: 1),
                      ),
                      GestureDetector(
                        onTap: () => setState(() => _customTime = !_customTime),
                        behavior: HitTestBehavior.opaque,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(_customTime ? LucideIcons.clock : LucideIcons.sliders,
                                size: 15, color: c.brand(700)),
                            const SizedBox(width: 4),
                            AppText(
                              _customTime
                                  ? t('p4Pay.book.usePresets')
                                  : t('p4Pay.book.custom'),
                              variant: TypeVariant.small,
                              weight: AppFontWeight.bold,
                              color: c.brand(700),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: Space.md),
                  if (_customTime)
                    _CustomTimeRow(
                      t: t,
                      from: _from,
                      to: _to,
                      onFrom: (v) => setState(() => _from = v),
                      onTo: (v) => setState(() => _to = v),
                    )
                  else
                    _SlotPicker(
                        t: t,
                        selected: _slot,
                        onSelect: (i) => setState(() => _slot = i)),
                ],
                const SizedBox(height: Space.xl),
                _SectionHead(t('p4Pay.book.promoCode')),
                AppTextField(
                  hint: t('p4Pay.book.promoHint'),
                  controller: _promo,
                  prefix: Icon(LucideIcons.ticket, size: 18, color: c.textMuted),
                  textInputAction: TextInputAction.done,
                ),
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
                  _SectionHead(t('p4Customer.book.reviewTitle')),
                  _ReviewRow(
                      label: t('p4Customer.book.patient'),
                      value: _patientName(patientList)),
                  _ReviewRow(
                      label: t('p4Customer.book.address'),
                      value: _addressLabel(addressList)),
                  _ReviewRow(
                      label: t('p4Customer.book.schedule'),
                      value: _scheduleSummary(t)),
                  _ReviewRow(
                      label: t('p4Customer.book.visits', {'n': _visitCount()}),
                      value: t('p4Pay.book.type.${_type.name}')),
                  if (_prescription != null)
                    _ReviewRow(
                        label: t('p4Pay.book.prescription'),
                        value: _prescription!.name),
                  const SizedBox(height: Space.lg),
                ],
              ],
            ),
          ),
          // The figure that matters, on a soft mint panel — the Confirm button
          // below stays the only solid teal element on the screen.
          if (widget.ratePerVisit != null)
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
                        'Rs ${((widget.ratePerVisit! / 100) * _visitCount()).round()}',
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
                            _next(t, caregiverCities, addressList);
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

  @override
  Widget build(BuildContext context) {
    return Row(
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
            final picked =
                await showTimePicker(context: context, initialTime: value);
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

class _ChoiceWrap extends StatelessWidget {
  const _ChoiceWrap(
      {required this.options, required this.selected, required this.onSelect});
  final List<({String id, String label, String sub})> options;
  final String? selected;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Wrap(
      spacing: Space.sm,
      runSpacing: Space.sm,
      children: [
        for (final o in options)
          GestureDetector(
            onTap: () => onSelect(o.id),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: 10),
              decoration: BoxDecoration(
                color: selected == o.id ? c.brand(700) : c.surface,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                    color: selected == o.id ? c.brand(700) : c.border),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppText(o.label,
                      variant: TypeVariant.small,
                      weight: AppFontWeight.semibold,
                      color: selected == o.id
                          ? (c.isDark ? c.brand(950) : Colors.white)
                          : c.text),
                  if (o.sub.isNotEmpty)
                    AppText(o.sub,
                        variant: TypeVariant.caption,
                        color: selected == o.id
                            ? (c.isDark ? c.brand(950) : c.brand(50))
                            : c.textMuted,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _ChoiceColumn extends StatelessWidget {
  const _ChoiceColumn(
      {required this.options, required this.selected, required this.onSelect});
  final List<({String id, String label, String sub})> options;
  final String? selected;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Column(
      children: [
        for (final o in options)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.sm),
            child: GestureDetector(
              onTap: () => onSelect(o.id),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.all(Space.md),
                decoration: BoxDecoration(
                  color: selected == o.id ? c.brand(50) : c.surface,
                  borderRadius: BorderRadius.circular(Radii.md),
                  border: Border.all(
                      color: selected == o.id ? c.brand(400) : c.border,
                      width: selected == o.id ? 2 : 1),
                ),
                child: Row(
                  children: [
                    Icon(LucideIcons.mapPin,
                        size: 20, color: c.brand(700)),
                    const SizedBox(width: Space.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AppText(o.label, weight: AppFontWeight.semibold, maxLines: 1),
                          AppText(o.sub,
                              variant: TypeVariant.small,
                              color: c.textMuted,
                              maxLines: 1),
                        ],
                      ),
                    ),
                    if (selected == o.id)
                      Icon(LucideIcons.circleCheck, color: c.brand(700), size: 20),
                  ],
                ),
              ),
            ),
          ),
      ],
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

class _DatePicker extends StatelessWidget {
  const _DatePicker({required this.date, required this.onSelect});
  final DateTime date;
  final ValueChanged<DateTime> onSelect;

  static const _wd = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final today = DateTime.now();
    return SizedBox(
      height: 96,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: 14,
        separatorBuilder: (_, _) => const SizedBox(width: Space.sm),
        itemBuilder: (_, i) {
          final d = DateTime(today.year, today.month, today.day + i);
          final on = d.year == date.year && d.month == date.month && d.day == date.day;
          return GestureDetector(
            onTap: () => onSelect(d),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: 58,
              decoration: BoxDecoration(
                color: on ? c.brand(700) : c.surface,
                borderRadius: BorderRadius.circular(Radii.md),
                border: Border.all(color: on ? c.brand(700) : c.border),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AppText(_wd[d.weekday - 1],
                      variant: TypeVariant.caption,
                      weight: AppFontWeight.semibold,
                      color: on
                          ? (c.isDark ? c.brand(950) : Colors.white)
                          : c.textMuted),
                  const SizedBox(height: 4),
                  AppText('${d.day}',
                      variant: TypeVariant.title,
                      weight: AppFontWeight.extrabold,
                      color: on
                          ? (c.isDark ? c.brand(950) : Colors.white)
                          : c.text),
                  AppText('${_months[d.month - 1]} ${d.year}',
                      variant: TypeVariant.caption,
                      color: on
                          ? (c.isDark ? c.brand(950) : Colors.white)
                          : c.textMuted),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _SlotPicker extends StatelessWidget {
  const _SlotPicker(
      {required this.t, required this.selected, required this.onSelect});
  final Translate t;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Wrap(
      spacing: Space.sm,
      runSpacing: Space.sm,
      children: [
        for (var i = 0; i < _slots.length; i++)
          GestureDetector(
            onTap: () => onSelect(i),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: 12),
              decoration: BoxDecoration(
                color: selected == i ? c.brand(50) : c.surface,
                borderRadius: BorderRadius.circular(Radii.md),
                border: Border.all(
                    color: selected == i ? c.brand(400) : c.border,
                    width: selected == i ? 2 : 1),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(_slots[i].icon, size: 18, color: c.brand(700)),
                  const SizedBox(width: Space.sm),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppText(t('p4Customer.book.slots.${_slots[i].nameKey}'),
                          variant: TypeVariant.small, weight: AppFontWeight.bold),
                      AppText('${_slots[i].start}–${_slots[i].end}',
                          variant: TypeVariant.caption, color: c.textMuted),
                    ],
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Compact 3-step progress. Each pill takes equal width so Urdu/English labels
/// cannot push the row into an overflow.
class _StepPill extends StatelessWidget {
  const _StepPill({
    required this.number,
    required this.label,
    required this.active,
    required this.done,
  });

  final int number;
  final String label;
  final bool active;
  final bool done;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final color = active ? c.brand(700) : (done ? c.brand(400) : c.border);
    return Expanded(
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

class _ReviewRow extends StatelessWidget {
  const _ReviewRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 96,
            child: AppText(
              label,
              variant: TypeVariant.small,
              color: c.textMuted,
            ),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: AppText(
              value,
              variant: TypeVariant.body,
              weight: AppFontWeight.semibold,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
