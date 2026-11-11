import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_error.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/toast.dart';
import '../data/customer_providers.dart';
import '../domain/booking.dart';

const _slots = [
  (label: 'Morning', start: '09:00', end: '11:00', icon: Icons.wb_twilight_rounded),
  (label: 'Midday', start: '11:00', end: '13:00', icon: Icons.light_mode_rounded),
  (label: 'Afternoon', start: '14:00', end: '16:00', icon: Icons.wb_sunny_rounded),
  (label: 'Evening', start: '17:00', end: '19:00', icon: Icons.nights_stay_rounded),
];

/// Create a single-visit booking for a caregiver: patient, address, date, time.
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
  DateTime _date = DateTime.now();
  int _slot = 0;
  bool _saving = false;

  Future<void> _confirm() async {
    if (_patientId == null || _addressId == null) {
      AppToast.show(context, 'Select a patient and address', error: true);
      return;
    }
    setState(() => _saving = true);
    final d =
        '${_date.year.toString().padLeft(4, '0')}-${_date.month.toString().padLeft(2, '0')}-${_date.day.toString().padLeft(2, '0')}';
    try {
      await ref.read(customerApiProvider).createBooking(CreateBookingInput(
            patientId: _patientId!,
            caregiverId: widget.caregiverId,
            addressId: _addressId!,
            startDate: d,
            endDate: d,
            timeWindowStart: _slots[_slot].start,
            timeWindowEnd: _slots[_slot].end,
          ));
      if (mounted) {
        AppToast.show(context, 'Booking requested');
        widget.onBooked?.call();
      }
    } on ApiError catch (e) {
      if (mounted) AppToast.show(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final patients = ref.watch(customerPatientsProvider);
    final addresses = ref.watch(customerAddressesProvider);

    return AppScreen(
      title: 'Book a visit',
      showBack: true,
      scroll: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ListView(
              children: [
                const SectionHeader(title: 'Who needs care?'),
                patients.when(
                  loading: () => const Skeleton(height: 56),
                  error: (e, _) => ErrorView(
                      error: e,
                      onRetry: () => ref.invalidate(customerPatientsProvider)),
                  data: (list) => list.isEmpty
                      ? _AddPrompt(
                          label: 'Add a patient',
                          icon: Icons.person_add_alt_1_rounded,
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
                const SectionHeader(title: 'Where?'),
                addresses.when(
                  loading: () => const Skeleton(height: 56),
                  error: (e, _) => ErrorView(
                      error: e,
                      onRetry: () => ref.invalidate(customerAddressesProvider)),
                  data: (list) => list.isEmpty
                      ? _AddPrompt(
                          label: 'Add an address',
                          icon: Icons.add_location_alt_rounded,
                          onTap: widget.onAddAddress)
                      : _ChoiceColumn(
                          options: [
                            for (final a in list)
                              (id: a.id, label: a.label ?? a.addressLine, sub: a.city)
                          ],
                          selected: _addressId,
                          onSelect: (id) => setState(() => _addressId = id),
                        ),
                ),
                const SizedBox(height: Space.xl),
                const SectionHeader(title: 'Choose a date'),
                _DatePicker(
                    date: _date, onSelect: (d) => setState(() => _date = d)),
                const SizedBox(height: Space.xl),
                const SectionHeader(title: 'Choose a time'),
                _SlotPicker(
                    selected: _slot, onSelect: (i) => setState(() => _slot = i)),
                const SizedBox(height: Space.lg),
              ],
            ),
          ),
          if (widget.ratePerVisit != null)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.sm),
              child: Row(
                children: [
                  AppText('Total', color: context.care.textMuted),
                  const Spacer(),
                  AppText('Rs ${(widget.ratePerVisit! / 100).round()}',
                      variant: TypeVariant.title, weight: AppFontWeight.extrabold),
                ],
              ),
            ),
          AppButton(
            label: 'Confirm booking',
            block: true,
            loading: _saving,
            onPressed: _confirm,
          ),
          const SizedBox(height: Space.sm),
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
                  color: selected == o.id ? Colors.white : c.text),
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
                    Icon(Icons.location_on_rounded,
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
                      Icon(Icons.check_circle_rounded, color: c.brand(700), size: 20),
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
        separatorBuilder: (_, __) => const SizedBox(width: Space.sm),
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
                      color: on ? Colors.white : c.textMuted),
                  const SizedBox(height: 4),
                  AppText('${d.day}',
                      variant: TypeVariant.title,
                      weight: AppFontWeight.extrabold,
                      color: on ? Colors.white : c.text),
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
  const _SlotPicker({required this.selected, required this.onSelect});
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
                      AppText(_slots[i].label,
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
