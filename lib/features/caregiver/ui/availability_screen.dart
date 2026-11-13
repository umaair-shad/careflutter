import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/translate.dart';
import '../../../core/network/api_error.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/motion/press_scale.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_fields.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/app_text_field.dart';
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

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// Formats a block date (stored as UTC midnight) as its calendar day.
String _fmtBlockDate(String iso) {
  final d = DateTime.tryParse(iso);
  if (d == null) return iso;
  final u = d.toUtc();
  return '${u.day} ${_months[u.month - 1]} ${u.year}';
}

String _ymd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Weekly availability editor: day rows with one or more time windows, a
/// "copy Monday to all" shortcut, an "available now" switch, and a time-off
/// (blocked dates) section. Mint surfaces, bordered lists, dark-mode aware.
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
            Skeleton(height: 80, radius: Radii.lg + 2),
            SizedBox(height: Space.xl),
            Skeleton(height: 18, width: 140),
            SizedBox(height: Space.md),
            Skeleton(height: 320, radius: Radii.lg + 2),
            SizedBox(height: Space.xl),
            Skeleton(height: 18, width: 110),
            SizedBox(height: Space.md),
            Skeleton(height: 96, radius: Radii.lg + 2),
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

class _Window {
  _Window({required this.start, required this.end});
  String start;
  String end;
}

class _DayState {
  _DayState({required this.on, required this.windows});
  bool on;
  List<_Window> windows;
}

class _AvailabilityEditor extends ConsumerStatefulWidget {
  const _AvailabilityEditor({required this.initial});
  final Availability initial;

  @override
  ConsumerState<_AvailabilityEditor> createState() => _AvailabilityEditorState();
}

class _AvailabilityEditorState extends ConsumerState<_AvailabilityEditor> {
  late final Map<int, _DayState> _state;
  late final List<AvailabilityBlock> _blocks;
  bool _availableNow = false;
  bool _saving = false;
  bool _togglingNow = false;

  @override
  void initState() {
    super.initState();
    _state = {
      for (final d in _days) d.dow: _DayState(on: false, windows: []),
    };
    for (final r in widget.initial.rules) {
      final s = _state[r.dayOfWeek];
      if (s != null) {
        s.on = true;
        s.windows.add(_Window(start: r.startTime, end: r.endTime));
      }
    }
    // Any day with no stored windows gets a sensible default (kept off).
    for (final s in _state.values) {
      if (s.windows.isEmpty) {
        s.windows.add(_Window(start: '09:00', end: '17:00'));
      }
    }
    _blocks = [...widget.initial.blocks];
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

  void _copyMondayToAll() {
    final t = ref.read(translateProvider);
    final monday = _state[1]!;
    for (final d in _days) {
      if (d.dow == 1) continue;
      _state[d.dow]!
        ..on = monday.on
        ..windows = [
          for (final w in monday.windows)
            _Window(start: w.start, end: w.end),
        ];
    }
    setState(() {});
    AppToast.show(context, t('p4CgAvail.copiedMonday'));
  }

  int _minutes(String hhmm) {
    final parts = hhmm.split(':');
    if (parts.length != 2) return 0;
    return (int.tryParse(parts[0]) ?? 0) * 60 + (int.tryParse(parts[1]) ?? 0);
  }

  Future<void> _save() async {
    final t = ref.read(translateProvider);
    final rules = <AvailabilityRuleInput>[];
    for (final d in _days) {
      final s = _state[d.dow]!;
      if (!s.on) continue;
      final seenStarts = <String>{};
      for (final w in s.windows) {
        if (_minutes(w.end) <= _minutes(w.start)) {
          AppToast.show(
              context,
              t('p4CaregiverB.availability.endAfterStart', {
                'day': t('p4CaregiverB.availability.days.${d.key}'),
              }),
              error: true);
          return;
        }
        if (!seenStarts.add(w.start)) {
          AppToast.show(
              context,
              t('p4CgAvail.duplicateWindow', {
                'day': t('p4CaregiverB.availability.days.${d.key}'),
              }),
              error: true);
          return;
        }
        rules.add(AvailabilityRuleInput(
            dayOfWeek: d.dow, startTime: w.start, endTime: w.end));
      }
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

  Future<void> _addTimeOff() async {
    final t = ref.read(translateProvider);
    final res = await showDialog<({String start, String end, String? reason})>(
      context: context,
      builder: (_) => const _AddTimeOffDialog(),
    );
    if (res == null || !mounted) return;
    try {
      final block = await ref.read(caregiverApiProvider).addAvailabilityBlock(
            startDate: res.start,
            endDate: res.end,
            reason: res.reason,
          );
      if (!mounted) return;
      setState(() => _blocks
        ..add(block)
        ..sort((a, b) => a.startDate.compareTo(b.startDate)));
      AppToast.show(context, t('p4CgAvail.timeOffAdded'));
    } on ApiError catch (e) {
      if (mounted) AppToast.show(context, e.message, error: true);
    }
  }

  Future<void> _removeTimeOff(AvailabilityBlock block) async {
    final t = ref.read(translateProvider);
    try {
      await ref.read(caregiverApiProvider).deleteAvailabilityBlock(block.id);
      if (!mounted) return;
      setState(() => _blocks.removeWhere((b) => b.id == block.id));
      AppToast.show(context, t('p4CgAvail.timeOffRemoved'));
    } on ApiError catch (e) {
      if (mounted) AppToast.show(context, e.message, error: true);
    }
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
        // Available now — a mint panel with a teal tile; the chip carries the
        // live state so the switch stays the only control.
        Entrance(
          child: Container(
            padding: const EdgeInsets.all(Space.md),
            decoration: BoxDecoration(
              color: c.brand(50),
              borderRadius: BorderRadius.circular(Radii.lg + 2),
            ),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                      color: c.surface,
                      borderRadius: BorderRadius.circular(Radii.md)),
                  child: Icon(LucideIcons.zap, color: c.brand(700), size: 22),
                ),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: AppText(
                                t('p4CaregiverB.availability.availableNow'),
                                weight: AppFontWeight.bold,
                                color: c.text,
                                maxLines: 1),
                          ),
                          const SizedBox(width: Space.sm),
                          _StateChip(
                            label: on
                                ? t('p4CaregiverB.availability.available')
                                : t('p4CaregiverB.availability.off'),
                            on: on,
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      AppText(
                          t('p4CaregiverB.availability.availableNowSubtitle'),
                          variant: TypeVariant.small,
                          color: c.textMuted,
                          maxLines: 2),
                    ],
                  ),
                ),
                Switch(
                  value: _availableNow,
                  activeThumbColor: c.brand(700),
                  activeTrackColor: c.brand(200),
                  onChanged: _togglingNow ? null : _toggleNow,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: Space.xl),
        _SectionHead(
          title: t('p4CaregiverB.availability.weeklyHours'),
          trailing: _CountPill(label: '$activeDays / 7'),
        ),
        const SizedBox(height: Space.sm),
        // Copy Monday to all days.
        Align(
          alignment: Alignment.centerLeft,
          child: _TextLink(
            icon: LucideIcons.copy,
            label: t('p4CgAvail.copyMonday'),
            onTap: _copyMondayToAll,
          ),
        ),
        const SizedBox(height: Space.sm),
        Entrance(
          delay: const Duration(milliseconds: 90),
          child: _ListCard(
            children: [
              for (var i = 0; i < _days.length; i++)
                _DayRow(
                  t: t,
                  label: t('p4CaregiverB.availability.days.${_days[i].key}'),
                  state: _state[_days[i].dow]!,
                  onChanged: () => setState(() {}),
                ),
            ],
          ),
        ),
        const SizedBox(height: Space.xl),
        AppButton(
          label: t('p4CaregiverB.availability.save'),
          icon: LucideIcons.check,
          block: true,
          loading: _saving,
          onPressed: _saving ? null : _save,
        ),
        const SizedBox(height: Space.xxl),

        // ---- Time off (blocked dates) --------------------------------------
        _SectionHead(
          title: t('p4CgAvail.timeOffTitle'),
          trailing: _TextLink(
            icon: LucideIcons.plus,
            label: t('p4CgAvail.addTimeOff'),
            onTap: _addTimeOff,
          ),
        ),
        const SizedBox(height: Space.md),
        if (_blocks.isEmpty)
          _InfoPanel(
            icon: LucideIcons.calendarOff,
            text: t('p4CgAvail.noTimeOff'),
          )
        else
          _ListCard(
            children: [
              for (var i = 0; i < _blocks.length; i++)
                Entrance(
                  delay: Duration(milliseconds: 60 * i),
                  child: _TimeOffRow(
                    t: t,
                    block: _blocks[i],
                    onRemove: () => _removeTimeOff(_blocks[i]),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

/// A plain surface card: the base for every block on this screen.
class _Card extends StatelessWidget {
  const _Card({
    required this.child,
    this.padding = const EdgeInsets.all(Space.md),
  });
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.lg + 2),
        border: Border.all(color: c.border),
        boxShadow: [
          BoxShadow(
            color: c.shadow.withValues(alpha: c.isDark ? 0.4 : 0.05),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: child,
    );
  }
}

/// A bordered container whose rows are hairline-separated.
class _ListCard extends StatelessWidget {
  const _ListCard({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return _Card(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0)
              Divider(
                  height: 1,
                  thickness: 1,
                  color: c.border,
                  indent: Space.md,
                  endIndent: Space.md),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// Bold section title with optional content on the right.
class _SectionHead extends StatelessWidget {
  const _SectionHead({required this.title, this.trailing});
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: AppText(title,
              variant: TypeVariant.lead,
              weight: AppFontWeight.extrabold,
              maxLines: 1),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

/// A plain text link: label plus a small leading-intent icon.
class _TextLink extends StatelessWidget {
  const _TextLink(
      {required this.label, required this.icon, required this.onTap});
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return PressScale(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppText(label,
                variant: TypeVariant.small,
                weight: AppFontWeight.bold,
                color: c.primaryText),
            const SizedBox(width: 3),
            Icon(icon, size: 16, color: c.primaryText),
          ],
        ),
      ),
    );
  }
}

/// How many days of the week are switched on.
class _CountPill extends StatelessWidget {
  const _CountPill({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: c.brand(50),
        borderRadius: BorderRadius.circular(Radii.pill),
      ),
      child: AppText(label,
          variant: TypeVariant.caption,
          weight: AppFontWeight.bold,
          numeric: true,
          color: c.brand(700)),
    );
  }
}

/// On / off state pill — green while available, quiet when not.
class _StateChip extends StatelessWidget {
  const _StateChip({required this.label, required this.on});
  final String label;
  final bool on;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: on ? c.feedback('success50') : c.surfaceMuted,
        borderRadius: BorderRadius.circular(Radii.pill),
      ),
      child: AppText(label,
          variant: TypeVariant.caption,
          weight: AppFontWeight.bold,
          color: on ? c.feedback('success600') : c.textMuted),
    );
  }
}

/// A soft mint panel — where this screen says something rather than shows it.
class _InfoPanel extends StatelessWidget {
  const _InfoPanel({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(
        color: c.brand(50),
        borderRadius: BorderRadius.circular(Radii.lg),
      ),
      child: Row(
        children: [
          Icon(icon, size: 24, color: c.brand(700)),
          const SizedBox(width: Space.md),
          Expanded(
            child: AppText(text,
                variant: TypeVariant.small, color: c.textMuted),
          ),
        ],
      ),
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
      padding: const EdgeInsets.fromLTRB(Space.md, Space.sm, Space.md, Space.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: AppText(label,
                    weight: AppFontWeight.bold,
                    color: state.on ? c.text : c.textMuted,
                    maxLines: 1),
              ),
              _StateChip(
                label: state.on
                    ? t('p4CaregiverB.availability.available')
                    : t('p4CaregiverB.availability.off'),
                on: state.on,
              ),
              const SizedBox(width: Space.sm),
              Switch(
                value: state.on,
                activeThumbColor: c.brand(700),
                activeTrackColor: c.brand(200),
                onChanged: (v) {
                  state.on = v;
                  onChanged();
                },
              ),
            ],
          ),
          if (state.on) ...[
            const SizedBox(height: Space.xs),
            for (var i = 0; i < state.windows.length; i++) ...[
              if (i > 0) const SizedBox(height: Space.sm),
              Row(
                children: [
                  Expanded(
                    child: AppSelectField<String>(
                      value: state.windows[i].start,
                      title: t('p4CaregiverB.availability.startTime'),
                      icon: LucideIcons.clock,
                      options: _timeSlots,
                      onChanged: (v) {
                        state.windows[i].start = v;
                        onChanged();
                      },
                    ),
                  ),
                  const SizedBox(width: Space.sm),
                  Expanded(
                    child: AppSelectField<String>(
                      value: state.windows[i].end,
                      title: t('p4CaregiverB.availability.endTime'),
                      icon: LucideIcons.clock,
                      options: _timeSlots,
                      onChanged: (v) {
                        state.windows[i].end = v;
                        onChanged();
                      },
                    ),
                  ),
                  if (state.windows.length > 1) ...[
                    const SizedBox(width: Space.xs),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: t('p4CgAvail.removeWindow'),
                      icon: Icon(LucideIcons.x,
                          size: 18, color: c.feedback('danger600')),
                      onPressed: () {
                        state.windows.removeAt(i);
                        onChanged();
                      },
                    ),
                  ],
                ],
              ),
            ],
            const SizedBox(height: Space.xs),
            Align(
              alignment: Alignment.centerLeft,
              child: InkWell(
                onTap: () {
                  final last = state.windows.isNotEmpty
                      ? state.windows.last
                      : _Window(start: '09:00', end: '17:00');
                  state.windows
                      .add(_Window(start: last.start, end: last.end));
                  onChanged();
                },
                borderRadius: BorderRadius.circular(Radii.sm),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 6, vertical: 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(LucideIcons.plus, size: 16, color: c.brand(700)),
                      const SizedBox(width: 4),
                      AppText(t('p4CgAvail.addWindow'),
                          variant: TypeVariant.caption,
                          weight: AppFontWeight.bold,
                          color: c.brand(700)),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: Space.xs),
          ],
        ],
      ),
    );
  }
}

class _TimeOffCard extends StatelessWidget {
  const _TimeOffCard(
      {required this.t, required this.block, required this.onRemove});
  final Translate t;
  final AvailabilityBlock block;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final sameDay = _fmtBlockDate(block.startDate) == _fmtBlockDate(block.endDate);
    final range = sameDay
        ? _fmtBlockDate(block.startDate)
        : t('p4CgAvail.timeOffRange', {
            'start': _fmtBlockDate(block.startDate),
            'end': _fmtBlockDate(block.endDate),
          });
    return PremiumCard(
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
                color: c.accent(50),
                borderRadius: BorderRadius.circular(Radii.md)),
            child: Icon(LucideIcons.calendarOff, color: c.accent(600), size: 22),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                AppText(range,
                    weight: AppFontWeight.bold, numeric: true, maxLines: 1),
                if (block.reason != null && block.reason!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  AppText(block.reason!,
                      variant: TypeVariant.small,
                      color: c.textMuted,
                      maxLines: 2),
                ],
              ],
            ),
          ),
          IconButton(
            tooltip: t('p4CgAvail.removeTimeOff'),
            icon: Icon(LucideIcons.trash2,
                size: 19, color: c.feedback('danger600')),
            onPressed: onRemove,
          ),
        ],
      ),
    );
  }
}

class _TextAction extends StatelessWidget {
  const _TextAction(
      {required this.label, required this.icon, required this.onTap});
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(Radii.sm),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18, color: c.brand(700)),
            const SizedBox(width: 4),
            AppText(label,
                variant: TypeVariant.small,
                weight: AppFontWeight.bold,
                color: c.brand(700)),
          ],
        ),
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return PremiumCard(
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: c.feedback('info600')
                  .withValues(alpha: c.isDark ? 0.24 : 0.12),
              borderRadius: BorderRadius.circular(Radii.md),
            ),
            child: Icon(icon, size: 19, color: c.feedback('info600')),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: AppText(text, variant: TypeVariant.small, color: c.textMuted),
          ),
        ],
      ),
    );
  }
}

/// Collects a date range (and optional reason) for a new time-off block.
class _AddTimeOffDialog extends ConsumerStatefulWidget {
  const _AddTimeOffDialog();

  @override
  ConsumerState<_AddTimeOffDialog> createState() => _AddTimeOffDialogState();
}

class _AddTimeOffDialogState extends ConsumerState<_AddTimeOffDialog> {
  late DateTime _from;
  late DateTime _to;
  final _reason = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _from = DateTime(now.year, now.month, now.day);
    _to = _from;
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  void _submit() {
    final t = ref.read(translateProvider);
    final fromDay = DateTime(_from.year, _from.month, _from.day);
    final toDay = DateTime(_to.year, _to.month, _to.day);
    if (toDay.isBefore(fromDay)) {
      setState(() => _error = t('p4CgAvail.endBeforeStart'));
      return;
    }
    final reason = _reason.text.trim();
    Navigator.of(context).pop((
      start: _ymd(fromDay),
      end: _ymd(toDay),
      reason: reason.isEmpty ? null : reason,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final now = DateTime.now();
    final first = DateTime(now.year, now.month, now.day);
    final last = DateTime(now.year + 1, now.month, now.day);
    return AlertDialog(
      backgroundColor: c.surface,
      shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.lg)),
      title: AppText(t('p4CgAvail.addTimeOffTitle'),
          variant: TypeVariant.lead, weight: AppFontWeight.bold),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppDateField(
              label: t('p4CgAvail.timeOffStart'),
              value: _from,
              firstDate: first,
              lastDate: last,
              onChanged: (d) => setState(() {
                _from = d;
                if (_to.isBefore(_from)) _to = _from;
                _error = null;
              }),
            ),
            const SizedBox(height: Space.md),
            AppDateField(
              label: t('p4CgAvail.timeOffEnd'),
              value: _to,
              firstDate: first,
              lastDate: last,
              errorText: _error,
              onChanged: (d) => setState(() {
                _to = d;
                _error = null;
              }),
            ),
            const SizedBox(height: Space.md),
            AppTextField(
              label: t('p4CgAvail.reason'),
              hint: t('p4CgAvail.reasonHint'),
              controller: _reason,
              textInputAction: TextInputAction.done,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: AppText(t('p4CgAvail.cancel'),
              weight: AppFontWeight.semibold, color: c.textMuted),
        ),
        TextButton(
          onPressed: _submit,
          child: AppText(t('p4CgAvail.add'),
              weight: AppFontWeight.bold, color: c.brand(700)),
        ),
      ],
    );
  }
}
