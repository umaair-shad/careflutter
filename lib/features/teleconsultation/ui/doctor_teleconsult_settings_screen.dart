import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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
import '../../caregiver/ui/cg_profile_screen.dart';
import '../data/teleconsult_api.dart';
import '../domain/teleconsult_models.dart';

/// Dedicated Teleconsultation Settings page (synced with Home toggle via
/// `caregiverProfileProvider`): Availability switch, Fee (PKR 100–500),
/// Duration, and Scheduled Weekly Slots.
class DoctorTeleconsultSettingsScreen extends ConsumerStatefulWidget {
  const DoctorTeleconsultSettingsScreen({super.key});

  @override
  ConsumerState<DoctorTeleconsultSettingsScreen> createState() =>
      _DoctorTeleconsultSettingsScreenState();
}

class _DoctorTeleconsultSettingsScreenState
    extends ConsumerState<DoctorTeleconsultSettingsScreen> {
  List<DoctorTeleconsultWeeklySlot> _slots = const [];
  bool _loadingSlots = true;
  bool _saving = false;
  bool? _optimisticAccepting;
  bool _hydrated = false;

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
    _loadSlots();
    _heartbeat = Timer.periodic(const Duration(seconds: 45), (_) {
      final on = _optimisticAccepting ??
          (ref.read(caregiverProfileProvider).value?.acceptingTeleconsult ??
              false);
      if (on) {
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

  Future<void> _loadSlots() async {
    try {
      final slots =
          await ref.read(caregiverTeleconsultApiProvider).getSlots();
      if (!mounted) return;
      setState(() {
        _slots = slots;
        _loadingSlots = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingSlots = false);
    }
  }

  Future<void> _saveAvailability({bool? nextAccepting}) async {
    final currentOn = _optimisticAccepting ??
        (ref.read(caregiverProfileProvider).value?.acceptingTeleconsult ??
            false);
    final acceptingVal = nextAccepting ?? currentOn;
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
    setState(() {
      _saving = true;
      _optimisticAccepting = acceptingVal;
    });
    try {
      await ref.read(caregiverTeleconsultApiProvider).updateAvailability(
            acceptingTeleconsult: acceptingVal,
            teleconsultRate: feePkr * 100,
            teleconsultDurationMin: duration.clamp(10, 60),
          );
      if (!mounted) return;
      ref.invalidate(caregiverProfileProvider);
      AppToast.show(context, 'Teleconsultation settings saved.');
    } on ApiError catch (e) {
      if (mounted) {
        setState(() => _optimisticAccepting = null);
        AppToast.show(context, e.message, error: true);
      }
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
          _optimisticAccepting = null;
        });
      }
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
    setState(() => _saving = true);
    try {
      final saved =
          await ref.read(caregiverTeleconsultApiProvider).saveSlots(next);
      if (!mounted) return;
      setState(() => _slots = saved);
      AppToast.show(context, 'Weekly slot added.');
    } on ApiError catch (e) {
      if (mounted) AppToast.show(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _removeSlot(int index) async {
    final next = [..._slots]..removeAt(index);
    setState(() => _saving = true);
    try {
      final saved =
          await ref.read(caregiverTeleconsultApiProvider).saveSlots(next);
      if (!mounted) return;
      setState(() => _slots = saved);
    } on ApiError catch (e) {
      if (mounted) AppToast.show(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final profile = ref.watch(caregiverProfileProvider).value;
    if (profile != null && !_hydrated) {
      _hydrated = true;
      if (profile.teleconsultRate != null && profile.teleconsultRate! > 0) {
        final pkr = (profile.teleconsultRate! / 100).round().clamp(100, 500);
        _feeCtrl.text = '$pkr';
      }
      _durationCtrl.text = '${profile.teleconsultDurationMin}';
    }
    final accepting =
        _optimisticAccepting ?? (profile?.acceptingTeleconsult ?? false);

    return AppScreen(
      title: 'Teleconsultation Settings',
      showBack: true,
      onRefresh: () async {
        ref.invalidate(caregiverProfileProvider);
        await _loadSlots();
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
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
                    Icon(LucideIcons.video, size: 20, color: c.brand(700)),
                    const SizedBox(width: Space.sm),
                    const Expanded(
                      child: AppText(
                        'Teleconsultation Availability',
                        variant: TypeVariant.lead,
                        weight: AppFontWeight.bold,
                      ),
                    ),
                    Switch.adaptive(
                      value: accepting,
                      activeTrackColor: c.brand(700),
                      onChanged: _saving
                          ? null
                          : (v) => _saveAvailability(nextAccepting: v),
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
                  loading: _saving,
                  onPressed: _saving ? null : _saveAvailability,
                ),
              ],
            ),
          ),
          const SizedBox(height: Space.lg),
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
                if (_loadingSlots)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: Space.md),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_slots.isEmpty)
                  AppText(
                    'No weekly windows configured yet.',
                    variant: TypeVariant.small,
                    color: c.textMuted,
                  )
                else
                  ...List.generate(_slots.length, (i) {
                    final s = _slots[i];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: Space.xs),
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
                                size: 16, color: c.feedback('danger700')),
                            onPressed: _saving ? null : () => _removeSlot(i),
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
                  loading: _saving,
                  onPressed: _saving ? null : _addWeeklySlot,
                ),
              ],
            ),
          ),
          const SizedBox(height: Space.xxl),
        ],
      ),
    );
  }
}
