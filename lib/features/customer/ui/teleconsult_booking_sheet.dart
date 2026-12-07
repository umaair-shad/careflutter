import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/network/api_error.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/hosted_checkout_sheet.dart';
import '../../../shared/widgets/toast.dart';
import '../data/customer_providers.dart';
import '../domain/teleconsultation.dart';

String _fmtPkr(int paisa) {
  final r = (paisa / 100).round();
  final s = r.abs().toString();
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
    buf.write(s[i]);
  }
  return 'Rs $buf';
}

/// Clean bottom-sheet form for booking a Video Teleconsultation right from the
/// Doctor Profile screen (Instant or Scheduled + JazzCash / Bank Card).
class TeleconsultBookingSheet extends ConsumerStatefulWidget {
  const TeleconsultBookingSheet({super.key, required this.doctor});

  final TeleconsultDoctor doctor;

  @override
  ConsumerState<TeleconsultBookingSheet> createState() =>
      _TeleconsultBookingSheetState();
}

class _TeleconsultBookingSheetState
    extends ConsumerState<TeleconsultBookingSheet> {
  late String _mode =
      widget.doctor.teleconsultAvailableNow ? 'INSTANT' : 'SCHEDULED';
  late String _selectedSlot = widget.doctor.upcomingSlots.isNotEmpty
      ? widget.doctor.upcomingSlots.first.startAt
      : '';
  DateTime _customDateTime =
      DateTime.now().add(const Duration(minutes: 30));
  String _patientId = '';
  String _paymentMethod = 'JAZZCASH';
  final _complaint = TextEditingController();
  final _mobile = TextEditingController();
  final _cnic = TextEditingController();
  final _promo = TextEditingController();
  bool _consent = false;
  bool _busy = false;

  @override
  void dispose() {
    _complaint.dispose();
    _mobile.dispose();
    _cnic.dispose();
    _promo.dispose();
    super.dispose();
  }

  Future<void> _pickCustomDateTime() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _customDateTime.isAfter(now) ? _customDateTime : now,
      firstDate: now,
      lastDate: now.add(const Duration(days: 30)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_customDateTime),
    );
    if (time == null || !mounted) return;
    setState(() {
      _customDateTime =
          DateTime(date.year, date.month, date.day, time.hour, time.minute);
    });
  }

  Future<void> _submit() async {
    if (_patientId.isEmpty) {
      AppToast.show(context, 'Please add or select a patient first.',
          error: true);
      return;
    }
    if (_complaint.text.trim().length < 5) {
      AppToast.show(context, 'Please briefly describe your symptoms.',
          error: true);
      return;
    }
    if (!_consent) {
      AppToast.show(context, 'Please accept telemedicine consent first.',
          error: true);
      return;
    }
    final mobileDigits = _mobile.text.replaceAll(RegExp(r'\D'), '');
    final cnicDigits = _cnic.text.replaceAll(RegExp(r'\D'), '');
    if (_paymentMethod == 'JAZZCASH' &&
        (mobileDigits.length < 10 || cnicDigits.length != 6)) {
      AppToast.show(
        context,
        'Enter your JazzCash mobile (03XXXXXXXXX) and last 6 digits of CNIC.',
        error: true,
      );
      return;
    }

    final scheduledIso = widget.doctor.upcomingSlots.isNotEmpty
        ? _selectedSlot
        : _customDateTime.toUtc().toIso8601String();

    setState(() => _busy = true);
    try {
      final res = await ref.read(customerApiProvider).createTeleconsultation(
            doctorId: widget.doctor.id,
            patientId: _patientId,
            mode: _mode,
            scheduledStartAt: _mode == 'SCHEDULED' ? scheduledIso : null,
            chiefComplaint: _complaint.text.trim(),
            consentAccepted: _consent,
            paymentMethod: _paymentMethod,
            promoCode: _promo.text.trim().isEmpty ? null : _promo.text.trim(),
            mobileNumber: _paymentMethod == 'JAZZCASH' ? mobileDigits : null,
            cnicLast6: _paymentMethod == 'JAZZCASH' ? cnicDigits : null,
          );
      if (!mounted) return;

      if (res.gatewayMode == 'jazzcash_hosted' &&
          res.checkoutUrl != null &&
          res.hostedFields != null) {
        final paid = await HostedCheckoutSheet.open(
          context,
          actionUrl: res.checkoutUrl!,
          fields: res.hostedFields!,
          title: 'JazzCash Card Checkout',
        );
        if (!mounted) return;
        if (paid == true) {
          AppToast.show(context, 'Teleconsultation booked & paid!');
          Navigator.of(context).pop(true);
        } else if (paid == false) {
          AppToast.show(context, 'Card payment was not completed.',
              error: true);
        }
        return;
      }

      AppToast.show(context, 'Video teleconsultation booked & paid!');
      Navigator.of(context).pop(true);
    } on ApiError catch (e) {
      if (mounted) AppToast.show(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final patientsAsync = ref.watch(customerPatientsProvider);
    final patients = patientsAsync.asData?.value ?? const [];
    if (_patientId.isEmpty && patients.isNotEmpty) {
      _patientId = patients.first.id;
    }
    final hasSlots = widget.doctor.upcomingSlots.isNotEmpty;

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          AppText(
            '${widget.doctor.fullName} · ${_fmtPkr(widget.doctor.teleconsultRate)} · ${widget.doctor.teleconsultDurationMin} min',
            variant: TypeVariant.small,
            color: c.textMuted,
          ),
          const SizedBox(height: Space.md),
          Row(
            children: [
              Expanded(
                child: _ChoicePill(
                  icon: LucideIcons.zap,
                  label: 'Instant call',
                  selected: _mode == 'INSTANT',
                  enabled: widget.doctor.teleconsultAvailableNow,
                  onTap: () => setState(() => _mode = 'INSTANT'),
                ),
              ),
              const SizedBox(width: Space.sm),
              Expanded(
                child: _ChoicePill(
                  icon: LucideIcons.calendar,
                  label: 'Scheduled',
                  selected: _mode == 'SCHEDULED',
                  enabled: true,
                  onTap: () => setState(() => _mode = 'SCHEDULED'),
                ),
              ),
            ],
          ),
          if (_mode == 'SCHEDULED') ...[
            const SizedBox(height: Space.md),
            if (hasSlots)
              DropdownButtonFormField<String>(
                initialValue: _selectedSlot.isNotEmpty ? _selectedSlot : null,
                decoration: const InputDecoration(labelText: 'Choose slot'),
                items: widget.doctor.upcomingSlots
                    .map((s) => DropdownMenuItem(
                          value: s.startAt,
                          child: Text(
                            DateTime.tryParse(s.startAt)
                                    ?.toLocal()
                                    .toString()
                                    .substring(0, 16) ??
                                s.startAt,
                          ),
                        ))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _selectedSlot = v);
                },
              )
            else
              AppButton(
                label:
                    'Time: ${_customDateTime.day}/${_customDateTime.month} at ${_customDateTime.hour.toString().padLeft(2, '0')}:${_customDateTime.minute.toString().padLeft(2, '0')}',
                icon: LucideIcons.clock,
                variant: ButtonVariant.secondary,
                block: true,
                onPressed: _pickCustomDateTime,
              ),
          ],
          const SizedBox(height: Space.md),
          if (patients.isNotEmpty)
            DropdownButtonFormField<String>(
              initialValue: _patientId.isNotEmpty ? _patientId : null,
              decoration: const InputDecoration(labelText: 'Patient'),
              items: patients
                  .map((pt) => DropdownMenuItem(
                        value: pt.id,
                        child: Text(pt.name),
                      ))
                  .toList(),
              onChanged: (v) {
                if (v != null) setState(() => _patientId = v);
              },
            ),
          const SizedBox(height: Space.md),
          AppTextField(
            label: 'Symptoms / Chief Complaint',
            hint: 'Describe symptoms, duration, and current medications…',
            controller: _complaint,
            maxLines: 2,
          ),
          const SizedBox(height: Space.md),
          Row(
            children: [
              Expanded(
                child: _ChoicePill(
                  icon: LucideIcons.smartphone,
                  label: 'JazzCash',
                  selected: _paymentMethod == 'JAZZCASH',
                  enabled: true,
                  onTap: () => setState(() => _paymentMethod = 'JAZZCASH'),
                ),
              ),
              const SizedBox(width: Space.sm),
              Expanded(
                child: _ChoicePill(
                  icon: LucideIcons.creditCard,
                  label: 'Bank Card',
                  selected: _paymentMethod == 'CARD',
                  enabled: true,
                  onTap: () => setState(() => _paymentMethod = 'CARD'),
                ),
              ),
            ],
          ),
          if (_paymentMethod == 'JAZZCASH') ...[
            const SizedBox(height: Space.sm),
            AppTextField(
              label: 'JazzCash Mobile',
              hint: '03123456789',
              controller: _mobile,
              keyboardType: TextInputType.phone,
            ),
            const SizedBox(height: Space.sm),
            AppTextField(
              label: 'CNIC Last 6 Digits',
              hint: '345678',
              controller: _cnic,
              keyboardType: TextInputType.number,
            ),
          ],
          const SizedBox(height: Space.sm),
          AppTextField(
            label: 'Promo Code (optional)',
            hint: 'Enter promo code',
            controller: _promo,
          ),
          const SizedBox(height: Space.sm),
          CheckboxListTile(
            value: _consent,
            onChanged: (v) => setState(() => _consent = v ?? false),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: AppText(
              'I consent to an online video consultation (for emergencies call 1122).',
              variant: TypeVariant.caption,
              color: c.textMuted,
            ),
          ),
          const SizedBox(height: Space.md),
          AppButton(
            label:
                'Pay ${_fmtPkr(widget.doctor.teleconsultRate)} & Book',
            icon: LucideIcons.video,
            block: true,
            loading: _busy,
            onPressed: _busy ? null : _submit,
          ),
        ],
      ),
    );
  }
}

class _ChoicePill extends StatelessWidget {
  const _ChoicePill({
    required this.icon,
    required this.label,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return InkWell(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(Radii.md),
      child: Opacity(
        opacity: enabled ? 1 : 0.45,
        child: Container(
          padding: const EdgeInsets.symmetric(
              horizontal: Space.md, vertical: Space.sm + 2),
          decoration: BoxDecoration(
            color: selected ? c.brand(50) : c.surface,
            borderRadius: BorderRadius.circular(Radii.md),
            border: Border.all(
              color: selected ? c.brand(600) : c.border,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon,
                  size: 16, color: selected ? c.brand(700) : c.textMuted),
              const SizedBox(width: 6),
              AppText(
                label,
                variant: TypeVariant.small,
                weight: AppFontWeight.bold,
                color: selected ? c.brand(800) : c.textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
