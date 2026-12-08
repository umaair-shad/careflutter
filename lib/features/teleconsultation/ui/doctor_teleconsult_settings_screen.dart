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

/// Dedicated Teleconsultation Settings page (synced with Home toggle via
/// `caregiverProfileProvider`): On-demand availability switch, read-only
/// Admin-fixed platform fee, and session duration. No weekly slot management.
class DoctorTeleconsultSettingsScreen extends ConsumerStatefulWidget {
  const DoctorTeleconsultSettingsScreen({super.key});

  @override
  ConsumerState<DoctorTeleconsultSettingsScreen> createState() =>
      _DoctorTeleconsultSettingsScreenState();
}

class _DoctorTeleconsultSettingsScreenState
    extends ConsumerState<DoctorTeleconsultSettingsScreen> {
  bool _saving = false;
  bool? _optimisticAccepting;
  bool _hydrated = false;

  final _durationCtrl = TextEditingController(text: '20');
  Timer? _heartbeat;

  @override
  void initState() {
    super.initState();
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
    _durationCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveAvailability({bool? nextAccepting}) async {
    final currentOn = _optimisticAccepting ??
        (ref.read(caregiverProfileProvider).value?.acceptingTeleconsult ??
            false);
    final acceptingVal = nextAccepting ?? currentOn;
    final duration = int.tryParse(_durationCtrl.text.trim()) ?? 20;
    setState(() {
      _saving = true;
      _optimisticAccepting = acceptingVal;
    });
    try {
      await ref.read(caregiverTeleconsultApiProvider).updateAvailability(
            acceptingTeleconsult: acceptingVal,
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

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final profile = ref.watch(caregiverProfileProvider).value;
    if (profile != null && !_hydrated) {
      _hydrated = true;
      _durationCtrl.text = '${profile.teleconsultDurationMin}';
    }
    final accepting =
        _optimisticAccepting ?? (profile?.acceptingTeleconsult ?? false);
    final fixedPkr =
        ((profile?.teleconsultRate ?? 50000) / 100).round();

    return AppScreen(
      title: 'Teleconsultation Settings',
      showBack: true,
      onRefresh: () async {
        ref.invalidate(caregiverProfileProvider);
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
                        'Available for Video Consults',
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
                const SizedBox(height: Space.xs),
                AppText(
                  'Turn this ON whenever you are available to accept instant on-demand patient video consultations.',
                  variant: TypeVariant.small,
                  color: c.textMuted,
                ),
                const SizedBox(height: Space.md),
                Container(
                  padding: const EdgeInsets.all(Space.md),
                  decoration: BoxDecoration(
                    color: c.surfaceMuted,
                    borderRadius: BorderRadius.circular(Radii.md),
                    border: Border.all(color: c.border),
                  ),
                  child: Row(
                    children: [
                      Icon(LucideIcons.lock, size: 16, color: c.brand(700)),
                      const SizedBox(width: Space.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const AppText(
                              'Platform-Fixed Consultation Fee',
                              variant: TypeVariant.caption,
                              weight: AppFontWeight.bold,
                            ),
                            AppText(
                              'PKR $fixedPkr per consultation (set by CareSaath Admin)',
                              variant: TypeVariant.small,
                              color: c.textMuted,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: Space.md),
                AppTextField(
                  label: 'Session Duration (minutes)',
                  controller: _durationCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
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
          const SizedBox(height: Space.xxl),
        ],
      ),
    );
  }
}
