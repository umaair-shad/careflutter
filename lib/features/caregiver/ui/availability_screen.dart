import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/translate.dart';
import '../../../core/network/api_error.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_fields.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/premium.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/toast.dart';
import '../data/caregiver_providers.dart';
import '../domain/availability.dart';

/// GET /caregiver/availability — the caregiver's weekly rules and blocks.
final caregiverAvailabilityProvider =
    FutureProvider.autoDispose<Availability>((ref) async {
  return ref.watch(caregiverApiProvider).getAvailability();
});

/// Display order Mon..Sun, mapped to the API's `dayOfWeek` (0 = Sunday).
const _days = <({int dow, String key})>[
  (dow: 1, key: 'monday'),
  (dow: 2, key: 'tuesday'),
  (dow: 3, key: 'wednesday'),
  (dow: 4, key: 'thursday'),
  (dow: 5, key: 'friday'),
  (dow: 6, key: 'saturday'),
  (dow: 0, key: 'sunday'),
];

/// Half-hour time slots, "00:00".."23:30".
final List<({String value, String label})> _timeSlots = () {
  final out = <({String value, String label})>[];
  for (var h = 0; h < 24; h++) {
    for (final m in const [0, 30]) {
      final hh = h.toString().padLeft(2, '0');
      final mm = m.toString().padLeft(2, '0');
      out.add((value: '$hh:$mm', label: _pretty(h, m)));
    }
  }
  return out;
}();

String _pretty(int h, int m) {
  final period = h < 12 ? 'AM' : 'PM';
  final h12 = h % 12 == 0 ? 12 : h % 12;
  final mm = m.toString().padLeft(2, '0');
  return '$h12:$mm $period';
}

/// Weekly availability editor. 7 day rows (toggle + time window) plus an
/// "Available now" switch. Clean and calm, matching the customer screens.
class AvailabilityScreen extends ConsumerWidget {
  const AvailabilityScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translateProvider);
    final async = ref.watch(caregiverAvailabilityProvider);
    return AppScreen(
      title: t('p4CaregiverB.availability.title'),
      showBack: true,
      child: async.when(
        loading: () => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: const [
            Skeleton(height: 76),
            SizedBox(height: Space.lg),
            Skeleton(height: 280),
          ],
        ),
        error: (e, _) => ErrorView(
          error: e,
          onRetry: () => ref.invalidate(caregiverAvailabilityProvider),
        ),
        data: (availability) => _AvailabilityEditor(initial: availability),
      ),
    );
  }
}

class _DayState {
  _DayState({required this.on, required this.start, required this.end});
  bool on;
  String start;
  String end;
}

class _AvailabilityEditor extends ConsumerStatefulWidget {
  const _AvailabilityEditor({required this.initial});
  final Availability initial;

  @override
  ConsumerState<_AvailabilityEditor> createState() => _AvailabilityEditorState();
}

class _AvailabilityEditorState extends ConsumerState<_AvailabilityEditor> {
  late final Map<int, _DayState> _state;
  bool _availableNow = false;
  bool _saving = false;
  bool _togglingNow = false;

  @override
  void initState() {
    super.initState();
    _state = {
      for (final d in _days) d.dow: _DayState(on: false, start: '09:00', end: '17:00'),
    };
    for (final r in widget.initial.rules) {
      final s = _state[r.dayOfWeek];
      if (s != null) {
        s.on = true;
        s.start = r.startTime;
        s.end = r.endTime;
      }
    }
    // TODO: GET /caregiver/availability does not return the accepting-immediate
    // flag (it lives on MyCaregiverProfile). Seed optimistically; the switch is
    // authoritative once toggled.
  }

  Future<void> _toggleNow(bool v) async {
    setState(() {
      _availableNow = v;
      _togglingNow = true;
    });
    try {
      final res = await ref.read(caregiverApiProvider).setAvailableNow(v);
      if (!mounted) return;
      setState(() => _availableNow = res.acceptingImmediate);
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() => _availableNow = !v);
      AppToast.show(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _togglingNow = false);
    }
  }

  Future<void> _save() async {
    final t = ref.read(translateProvider);
    final rules = <AvailabilityRuleInput>[];
    for (final d in _days) {
      final s = _state[d.dow]!;
      if (!s.on) continue;
      if (_minutes(s.end) <= _minutes(s.start)) {
        AppToast.show(
            context,
            t('p4CaregiverB.availability.endAfterStart', {
              'day': t('p4CaregiverB.availability.days.${d.key}'),
            }),
            error: true);
        return;
      }
      rules.add(AvailabilityRuleInput(
          dayOfWeek: d.dow, startTime: s.start, endTime: s.end));
    }
    setState(() => _saving = true);
    try {
      await ref.read(caregiverApiProvider).putAvailability(rules);
      if (!mounted) return;
      ref.invalidate(caregiverAvailabilityProvider);
      AppToast.show(context, t('p4CaregiverB.availability.saved'));
    } on ApiError catch (e) {
      if (mounted) AppToast.show(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  int _minutes(String hhmm) {
    final parts = hhmm.split(':');
    if (parts.length != 2) return 0;
    return (int.tryParse(parts[0]) ?? 0) * 60 + (int.tryParse(parts[1]) ?? 0);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final activeDays = _days.where((d) => _state[d.dow]!.on).length;
    final on = _availableNow;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Available now — a vibrant gradient card when live.
        Entrance(
          child: PremiumCard(
            padding: const EdgeInsets.symmetric(
                horizontal: Space.lg, vertical: Space.md),
            gradient: on
                ? LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [c.accent(500), c.accent(700)],
                  )
                : null,
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                      color: on
                          ? Colors.white.withValues(alpha: 0.22)
                          : c.liveSoft,
                      borderRadius: BorderRadius.circular(Radii.md)),
                  child: Icon(LucideIcons.zap,
                      color: on ? Colors.white : c.accent(600), size: 22),
                ),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppText(t('p4CaregiverB.availability.availableNow'),
                          weight: AppFontWeight.bold,
                          color: on ? Colors.white : c.text),
                      const SizedBox(height: 2),
                      AppText(
                          t('p4CaregiverB.availability.availableNowSubtitle'),
                          variant: TypeVariant.small,
                          color: on
                              ? Colors.white.withValues(alpha: 0.85)
                              : c.textMuted),
                    ],
                  ),
                ),
                Switch(
                  value: _availableNow,
                  activeThumbColor: Colors.white,
                  activeTrackColor: Colors.white.withValues(alpha: 0.4),
                  onChanged: _togglingNow ? null : _toggleNow,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: Space.xl),
        SectionHeader(
          title: t('p4CaregiverB.availability.weeklyHours'),
          action: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: c.brand(50),
              borderRadius: BorderRadius.circular(Radii.pill),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(LucideIcons.calendarCheck, size: 13, color: c.brand(700)),
                const SizedBox(width: 5),
                AppText('$activeDays / 7',
                    variant: TypeVariant.caption,
                    weight: AppFontWeight.bold,
                    numeric: true,
                    color: c.brand(700)),
              ],
            ),
          ),
        ),
        Entrance(
          delay: const Duration(milliseconds: 90),
          child: PremiumCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < _days.length; i++) ...[
                  if (i > 0)
                    Divider(
                        height: 1,
                        color: c.border,
                        indent: Space.lg,
                        endIndent: Space.lg),
                  _DayRow(
                    t: t,
                    label: t('p4CaregiverB.availability.days.${_days[i].key}'),
                    state: _state[_days[i].dow]!,
                    onChanged: () => setState(() {}),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: Space.xxl),
        AppButton(
          label: t('p4CaregiverB.availability.save'),
          icon: LucideIcons.check,
          block: true,
          loading: _saving,
          onPressed: _saving ? null : _save,
        ),
      ],
    );
  }
}

class _DayRow extends StatelessWidget {
  const _DayRow(
      {required this.t,
      required this.label,
      required this.state,
      required this.onChanged});
  final Translate t;
  final String label;
  final _DayState state;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Padding(
      padding: const EdgeInsets.symmetric(
          horizontal: Space.lg, vertical: Space.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: AppText(label,
                    weight: AppFontWeight.semibold,
                    color: state.on ? c.text : c.textMuted),
              ),
              AppText(
                  state.on
                      ? t('p4CaregiverB.availability.available')
                      : t('p4CaregiverB.availability.off'),
                  variant: TypeVariant.caption,
                  weight: AppFontWeight.bold,
                  color: state.on ? c.brand(700) : c.textMuted),
              const SizedBox(width: Space.sm),
              Switch(
                value: state.on,
                activeThumbColor: c.brand(700),
                onChanged: (v) {
                  state.on = v;
                  onChanged();
                },
              ),
            ],
          ),
          if (state.on) ...[
            const SizedBox(height: Space.xs),
            Row(
              children: [
                Expanded(
                  child: AppSelectField<String>(
                    value: state.start,
                    title: t('p4CaregiverB.availability.startTime'),
                    icon: LucideIcons.clock,
                    options: _timeSlots,
                    onChanged: (v) {
                      state.start = v;
                      onChanged();
                    },
                  ),
                ),
                const SizedBox(width: Space.md),
                Expanded(
                  child: AppSelectField<String>(
                    value: state.end,
                    title: t('p4CaregiverB.availability.endTime'),
                    icon: LucideIcons.clock,
                    options: _timeSlots,
                    onChanged: (v) {
                      state.end = v;
                      onChanged();
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: Space.sm),
          ],
        ],
      ),
    );
  }
}
