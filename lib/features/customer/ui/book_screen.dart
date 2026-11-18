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
  final VoidCallback? onAddPatient;
  final VoidCallback? onAddAddress;
  final VoidCallback? onBooked;

  @override
  ConsumerState<BookScreen> createState() => _BookScreenState();
}

class _BookScreenState extends ConsumerState<BookScreen> {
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
      if (_weekdays.isEmpty) return t('p4Pay.book.pickWeekday');
    }
    if (_customTime && _toMinutes(_to) <= _toMinutes(_from)) {
      return t('p4Pay.book.endBeforeStartTime');
    }
    return null;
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
    final window = _window;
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
        start = _ymd(_date);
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
          widget.onBooked!.call();
        } else {
          context.go('/customer/booking/${booking.booking.id}');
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

    return AppScreen(
      title: t('p4Customer.book.title'),
      showBack: true,
      scroll: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ListView(
              children: [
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
                          onTap: widget.onAddPatient)
                      : _ChoiceWrap(
                          options: [
                            for (final p in list) (id: p.id, label: p.name)
                          ],
                          selected: _patientId,
                          onSelect: (id) => setState(() => _patientId = id),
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
                          onTap: widget.onAddAddress)
                      : _ChoiceColumn(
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
                          onSelect: (id) => setState(() => _addressId = id),
                        ),
                ),
                const SizedBox(height: Space.xl),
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
                          lastDate: DateTime.now().add(const Duration(days: 365)),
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
                          lastDate: DateTime.now().add(const Duration(days: 365)),
                          errorText: _submitted && _endDate == null
                              ? t('p4Pay.book.required')
                              : null,
                          onChanged: (d) => setState(() => _endDate = d),
                        ),
                      ),
                    ],
                  ),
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
                ] else ...[
                  _SectionHead(t('p4Customer.book.chooseDate')),
                  _DatePicker(
                      date: _date, onSelect: (d) => setState(() => _date = d)),
                ],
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
                    AppText(t('p4Customer.book.total'),
                        variant: TypeVariant.small,
                        weight: AppFontWeight.semibold,
                        color: c.brand(800)),
                    const Spacer(),
                    AppText('Rs ${(widget.ratePerVisit! / 100).round()}',
                        variant: TypeVariant.title,
                        weight: AppFontWeight.extrabold,
                        color: c.brand(800),
                        numeric: true),
                  ],
                ),
              ),
            ),
          AppButton(
            label: t('p4Customer.book.confirm'),
            block: true,
            loading: _saving,
            onPressed: _saving ? null : _confirm,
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
  final List<({String id, String label})> options;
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
              child: AppText(o.label,
                  variant: TypeVariant.small,
                  weight: AppFontWeight.semibold,
                  color: selected == o.id
                      ? (c.isDark ? c.brand(950) : Colors.white)
                      : c.text),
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
      height: 76,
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
