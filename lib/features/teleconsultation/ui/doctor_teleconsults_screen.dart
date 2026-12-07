import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/network/api_error.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/toast.dart';
import '../data/teleconsult_api.dart';
import '../domain/teleconsult_models.dart';

/// Doctor Video Teleconsultations Hub — mirrors web
/// `/caregiver/teleconsultations` + `TeleconsultToggleCard`.
class DoctorTeleconsultsScreen extends ConsumerStatefulWidget {
  const DoctorTeleconsultsScreen({super.key});

  @override
  ConsumerState<DoctorTeleconsultsScreen> createState() =>
      _DoctorTeleconsultsScreenState();
}

class _DoctorTeleconsultsScreenState
    extends ConsumerState<DoctorTeleconsultsScreen> {
  List<TeleconsultDetail> _items = const [];
  List<DoctorTeleconsultWeeklySlot> _slots = const [];
  bool _loading = true;
  String? _error;
  bool _savingSettings = false;
  bool _busyAction = false;

  bool _accepting = false;
  final _feeCtrl = TextEditingController(text: '500');
  final _durationCtrl = TextEditingController(text: '20');
  int _newDay = 1;
  final _newStartCtrl = TextEditingController(text: '10:00');
  final _newEndCtrl = TextEditingController(text: '14:00');

  Timer? _heartbeat;

  static const _dayNames = [
    '',
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  @override
  void initState() {
    super.initState();
    _load();
    _heartbeat = Timer.periodic(const Duration(seconds: 45), (_) {
      if (_accepting) {
        ref.read(caregiverTeleconsultApiProvider).heartbeat().catchError((_) {});
      }
    });
  }

  @override
  void dispose() {
    _heartbeat?.cancel();
    _feeCtrl.dispose();
    _durationCtrl.dispose();
    _newStartCtrl.dispose();
    _newEndCtrl.dispose();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() { _loading = true; _error = null; });
    try {
      final api = ref.read(caregiverTeleconsultApiProvider);
      final results = await Future.wait([
        api.list(limit: 40),
        api.getSlots(),
      ]);
      if (!mounted) return;
      setState(() {
        _items = results[0] as List<TeleconsultDetail>;
        _slots = results[1] as List<DoctorTeleconsultWeeklySlot>;
        _loading = false;
      });
    } on ApiError catch (e) {
      if (!mounted) return;
      if (!silent) setState(() { _error = e.message; _loading = false; });
    } catch (e) {
      if (!mounted) return;
      if (!silent) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  Future<void> _saveAvailability({bool? nextAccepting}) async {
    final acceptingVal = nextAccepting ?? _accepting;
    final feePkr = int.tryParse(_feeCtrl.text.trim()) ?? 500;
    if (feePkr < 100 || feePkr > 500) {
      AppToast.show(
        context,
        'Teleconsultation fee must be between PKR 100 and PKR 500.',
        error: true,
      );
      return;
    }
    final duration = int.tryParse(_durationCtrl.text.trim()) ?? 20;
    setState(() => _savingSettings = true);
    try {
      await ref.read(caregiverTeleconsultApiProvider).updateAvailability(
            acceptingTeleconsult: acceptingVal,
            teleconsultRate: feePkr * 100,
            teleconsultDurationMin: duration.clamp(10, 60),
          );
      if (!mounted) return;
      setState(() => _accepting = acceptingVal);
      AppToast.show(context, 'Teleconsultation settings saved.');
    } on ApiError catch (e) {
      if (mounted) AppToast.show(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _savingSettings = false);
    }
  }

  Future<void> _addWeeklySlot() async {
    final next = [
      ..._slots,
      DoctorTeleconsultWeeklySlot(
        dayOfWeek: _newDay,
        startTime: _newStartCtrl.text.trim(),
        endTime: _newEndCtrl.text.trim(),
        slotMinutes: int.tryParse(_durationCtrl.text.trim()) ?? 20,
      ),
    ];
    setState(() => _savingSettings = true);
    try {
      final saved =
          await ref.read(caregiverTeleconsultApiProvider).saveSlots(next);
      if (!mounted) return;
      setState(() => _slots = saved);
      AppToast.show(context, 'Weekly slot added.');
    } on ApiError catch (e) {
      if (mounted) AppToast.show(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _savingSettings = false);
    }
  }

  Future<void> _removeSlot(int index) async {
    final next = [..._slots]..removeAt(index);
    setState(() => _savingSettings = true);
    try {
      final saved =
          await ref.read(caregiverTeleconsultApiProvider).saveSlots(next);
      if (!mounted) return;
      setState(() => _slots = saved);
    } on ApiError catch (e) {
      if (mounted) AppToast.show(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _savingSettings = false);
    }
  }

  Future<void> _accept(String id) async {
    setState(() => _busyAction = true);
    try {
      await ref.read(caregiverTeleconsultApiProvider).accept(id);
      if (!mounted) return;
      AppToast.show(context, 'Teleconsultation accepted.');
      await _load(silent: true);
      if (mounted) context.push('/caregiver/teleconsultation/$id');
    } on ApiError catch (e) {
      if (mounted) AppToast.show(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busyAction = false);
    }
  }

  Future<void> _decline(String id) async {
    setState(() => _busyAction = true);
    try {
      await ref
          .read(caregiverTeleconsultApiProvider)
          .decline(id, reason: 'Unavailable');
      if (!mounted) return;
      AppToast.show(context, 'Teleconsultation declined.');
      await _load(silent: true);
    } on ApiError catch (e) {
      if (mounted) AppToast.show(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busyAction = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return AppScreen(
      title: 'Teleconsultations',
      showBack: true,
      onRefresh: () => _load(silent: true),
      child: _loading
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(Space.xl),
                child: CircularProgressIndicator(),
              ),
            )
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(Space.xl),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AppText(_error!,
                            align: TextAlign.center, color: c.textMuted),
                        const SizedBox(height: Space.md),
                        AppButton(label: 'Retry', onPressed: _load),
                      ],
                    ),
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                      // Availability & fee card
                      Container(
                        padding: const EdgeInsets.all(Space.lg),
                        decoration: BoxDecoration(
                          color: c.surface,
                          borderRadius: BorderRadius.circular(Radii.card),
                          border: Border.all(color: c.border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(LucideIcons.video,
                                    size: 20, color: c.brand(700)),
                                const SizedBox(width: Space.sm),
                                const Expanded(
                                  child: AppText(
                                    'Teleconsultation Availability',
                                    variant: TypeVariant.lead,
                                    weight: AppFontWeight.bold,
                                  ),
                                ),
                                Switch.adaptive(
                                  value: _accepting,
                                  onChanged: _savingSettings
                                      ? null
                                      : (v) =>
                                          _saveAvailability(nextAccepting: v),
                                ),
                              ],
                            ),
                            const SizedBox(height: Space.md),
                            Row(
                              children: [
                                Expanded(
                                  child: AppTextField(
                                    label: 'Fee (PKR 100–500)',
                                    controller: _feeCtrl,
                                    keyboardType: TextInputType.number,
                                    inputFormatters: [
                                      FilteringTextInputFormatter.digitsOnly,
                                    ],
                                  ),
                                ),
                                const SizedBox(width: Space.sm),
                                Expanded(
                                  child: AppTextField(
                                    label: 'Duration (min)',
                                    controller: _durationCtrl,
                                    keyboardType: TextInputType.number,
                                    inputFormatters: [
                                      FilteringTextInputFormatter.digitsOnly,
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: Space.md),
                            AppButton(
                              label: 'Save Settings',
                              block: true,
                              loading: _savingSettings,
                              onPressed:
                                  _savingSettings ? null : _saveAvailability,
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: Space.lg),

                      // Weekly scheduled slots card
                      Container(
                        padding: const EdgeInsets.all(Space.lg),
                        decoration: BoxDecoration(
                          color: c.surface,
                          borderRadius: BorderRadius.circular(Radii.card),
                          border: Border.all(color: c.border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const AppText(
                              'Scheduled Weekly Slots',
                              variant: TypeVariant.lead,
                              weight: AppFontWeight.bold,
                            ),
                            const SizedBox(height: Space.sm),
                            if (_slots.isEmpty)
                              AppText(
                                'No weekly windows configured yet.',
                                variant: TypeVariant.small,
                                color: c.textMuted,
                              )
                            else
                              ...List.generate(_slots.length, (i) {
                                final s = _slots[i];
                                return Padding(
                                  padding:
                                      const EdgeInsets.only(bottom: Space.xs),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: AppText(
                                          '${_dayNames[s.dayOfWeek.clamp(1, 7)]} · ${s.startTime} – ${s.endTime}',
                                          variant: TypeVariant.small,
                                          weight: AppFontWeight.semibold,
                                        ),
                                      ),
                                      IconButton(
                                        icon: Icon(LucideIcons.trash2,
                                            size: 16,
                                            color: c.feedback('danger700')),
                                        onPressed: _savingSettings
                                            ? null
                                            : () => _removeSlot(i),
                                      ),
                                    ],
                                  ),
                                );
                              }),
                            const SizedBox(height: Space.sm),
                            DropdownButtonFormField<int>(
                              initialValue: _newDay,
                              decoration: const InputDecoration(
                                labelText: 'Day',
                                border: OutlineInputBorder(),
                                isDense: true,
                              ),
                              items: List.generate(
                                7,
                                (i) => DropdownMenuItem(
                                  value: i + 1,
                                  child: Text(_dayNames[i + 1]),
                                ),
                              ),
                              onChanged: (v) {
                                if (v != null) setState(() => _newDay = v);
                              },
                            ),
                            const SizedBox(height: Space.sm),
                            Row(
                              children: [
                                Expanded(
                                  child: AppTextField(
                                    label: 'Start (HH:mm)',
                                    controller: _newStartCtrl,
                                  ),
                                ),
                                const SizedBox(width: Space.sm),
                                Expanded(
                                  child: AppTextField(
                                    label: 'End (HH:mm)',
                                    controller: _newEndCtrl,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: Space.sm),
                            AppButton(
                              label: 'Add Weekly Window',
                              icon: LucideIcons.plus,
                              variant: ButtonVariant.secondary,
                              block: true,
                              loading: _savingSettings,
                              onPressed:
                                  _savingSettings ? null : _addWeeklySlot,
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: Space.xl),
                      const AppText(
                        'Your Teleconsultations',
                        variant: TypeVariant.lead,
                        weight: AppFontWeight.bold,
                      ),
                      const SizedBox(height: Space.sm),
                      if (_items.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(Space.lg),
                          decoration: BoxDecoration(
                            color: c.surface,
                            borderRadius: BorderRadius.circular(Radii.card),
                            border: Border.all(color: c.border),
                          ),
                          child: AppText(
                            'No teleconsultation requests yet.',
                            variant: TypeVariant.small,
                            color: c.textMuted,
                          ),
                        )
                      else
                        ..._items.map((tc) => Padding(
                              padding: const EdgeInsets.only(bottom: Space.md),
                              child: Container(
                                padding: const EdgeInsets.all(Space.md),
                                decoration: BoxDecoration(
                                  color: c.surface,
                                  borderRadius:
                                      BorderRadius.circular(Radii.card),
                                  border: Border.all(color: c.border),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: AppText(
                                            tc.patientName,
                                            variant: TypeVariant.body,
                                            weight: AppFontWeight.bold,
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: Space.sm,
                                              vertical: 3),
                                          decoration: BoxDecoration(
                                            color: c.brand(50),
                                            borderRadius:
                                                BorderRadius.circular(999),
                                          ),
                                          child: AppText(
                                            tc.status.replaceAll('_', ' '),
                                            variant: TypeVariant.caption,
                                            weight: AppFontWeight.bold,
                                            color: c.brand(700),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    AppText(
                                      '${tc.mode} · PKR ${(tc.rateSnapshot / 100).round()} · ${tc.chiefComplaint}',
                                      variant: TypeVariant.caption,
                                      color: c.textMuted,
                                    ),
                                    const SizedBox(height: Space.sm),
                                    if (tc.status == 'REQUESTED')
                                      Row(
                                        children: [
                                          Expanded(
                                            child: AppButton(
                                              label: 'Decline',
                                              variant: ButtonVariant.ghost,
                                              loading: _busyAction,
                                              onPressed: _busyAction
                                                  ? null
                                                  : () => _decline(tc.id),
                                            ),
                                          ),
                                          const SizedBox(width: Space.sm),
                                          Expanded(
                                            child: AppButton(
                                              label: 'Accept',
                                              loading: _busyAction,
                                              onPressed: _busyAction
                                                  ? null
                                                  : () => _accept(tc.id),
                                            ),
                                          ),
                                        ],
                                      )
                                    else
                                      AppButton(
                                        label: 'Open Consultation Room',
                                        icon: LucideIcons.video,
                                        variant: ButtonVariant.secondary,
                                        block: true,
                                        onPressed: () => context.push(
                                          '/caregiver/teleconsultation/${tc.id}',
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            )),
                      const SizedBox(height: Space.xxl),
                    ],
                  ),
    );
  }
}
