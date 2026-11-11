import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_error.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_fields.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/toast.dart';
import '../data/caregiver_providers.dart';
import '../domain/caregiver_profile.dart';
import '../domain/enums.dart';

/// GET /caregiver/profile — the signed-in caregiver's profile.
final caregiverProfileProvider =
    FutureProvider.autoDispose<MyCaregiverProfile>((ref) async {
  return ref.watch(caregiverApiProvider).getProfile();
});

String _rupees(int paisa) {
  final r = paisa / 100;
  final s = r == r.roundToDouble() ? r.round().toString() : r.toStringAsFixed(2);
  return 'Rs $s';
}

String _specialtyLabel(Specialty s) => switch (s) {
      Specialty.nursing => 'Nursing',
      Specialty.physiotherapy => 'Physiotherapy',
      Specialty.postSurgeryCare => 'Post-surgery care',
      Specialty.elderlyCare => 'Elderly care',
      Specialty.doctor => 'Doctor',
    };

const _specialtyOptions = <({Specialty value, String label})>[
  (value: Specialty.nursing, label: 'Nursing'),
  (value: Specialty.physiotherapy, label: 'Physiotherapy'),
  (value: Specialty.postSurgeryCare, label: 'Post-surgery care'),
  (value: Specialty.elderlyCare, label: 'Elderly care'),
  (value: Specialty.doctor, label: 'Doctor'),
];

/// The caregiver's professional profile, with an inline edit mode for the rate,
/// bio and specialty. Mirrors the customer `EditProfileScreen` patterns.
class CgProfileScreen extends ConsumerStatefulWidget {
  const CgProfileScreen({super.key});

  @override
  ConsumerState<CgProfileScreen> createState() => _CgProfileScreenState();
}

class _CgProfileScreenState extends ConsumerState<CgProfileScreen> {
  bool _editing = false;

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(caregiverProfileProvider);
    return AppScreen(
      title: 'My profile',
      showBack: true,
      trailing: async.hasValue && !_editing
          ? _EditAction(onTap: () => setState(() => _editing = true))
          : null,
      child: async.when(
        loading: () => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: const [
            Skeleton(height: 120),
            SizedBox(height: Space.md),
            Skeleton(height: 96),
            SizedBox(height: Space.md),
            Skeleton(height: 140),
          ],
        ),
        error: (e, _) => ErrorView(
          error: e,
          onRetry: () => ref.invalidate(caregiverProfileProvider),
        ),
        data: (me) => _editing
            ? _ProfileEditor(
                profile: me.profile,
                onDone: () => setState(() => _editing = false),
              )
            : _ProfileView(me: me),
      ),
    );
  }
}

class _ProfileView extends StatelessWidget {
  const _ProfileView({required this.me});
  final MyCaregiverProfile me;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final p = me.profile;
    final cities = p.serviceAreaCities;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Header: specialty + rating.
        Container(
          padding: const EdgeInsets.all(Space.lg),
          decoration: BoxDecoration(
            color: c.brand(700),
            borderRadius: BorderRadius.circular(Radii.lg),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppText(_specialtyLabel(p.specialty),
                  variant: TypeVariant.title,
                  weight: AppFontWeight.extrabold,
                  color: Colors.white),
              const SizedBox(height: Space.xs),
              Row(
                children: [
                  Icon(LucideIcons.star, size: 18, color: c.accent(400)),
                  const SizedBox(width: 4),
                  AppText(p.ratingAverage,
                      weight: AppFontWeight.bold,
                      color: Colors.white,
                      numeric: true),
                  const SizedBox(width: 6),
                  AppText('(${p.ratingCount} '
                      'review${p.ratingCount == 1 ? '' : 's'})',
                      variant: TypeVariant.small, color: c.brand(100)),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.lg),
        _InfoCard(
          rows: [
            (label: 'Rate per visit', value: _rupees(p.ratePerVisit)),
            (
              label: 'Experience',
              value: p.experienceYears == null
                  ? '—'
                  : '${p.experienceYears} '
                      'year${p.experienceYears == 1 ? '' : 's'}'
            ),
          ],
        ),
        const SizedBox(height: Space.md),
        _InfoCard(
          rows: [
            (label: 'License number', value: p.licenseNumber),
            (label: 'Issuing body', value: p.licenseBody.wire),
          ],
        ),
        const SizedBox(height: Space.lg),
        const SectionHeader(title: 'About'),
        _BlockCard(
          child: AppText(
            (p.bio == null || p.bio!.trim().isEmpty)
                ? 'No bio yet. Tap Edit to introduce yourself to families.'
                : p.bio!,
            color: (p.bio == null || p.bio!.trim().isEmpty)
                ? c.textMuted
                : c.text,
          ),
        ),
        const SizedBox(height: Space.lg),
        const SectionHeader(title: 'Service areas'),
        _BlockCard(
          child: cities.isEmpty
              ? AppText('No service areas set.', color: c.textMuted)
              : Wrap(
                  spacing: Space.sm,
                  runSpacing: Space.sm,
                  children: [
                    for (final city in cities)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: Space.md, vertical: 6),
                        decoration: BoxDecoration(
                          color: c.brand(50),
                          borderRadius: BorderRadius.circular(Radii.pill),
                        ),
                        child: AppText(city,
                            variant: TypeVariant.small,
                            weight: AppFontWeight.semibold,
                            color: c.brand(700)),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _ProfileEditor extends ConsumerStatefulWidget {
  const _ProfileEditor({required this.profile, required this.onDone});
  final CaregiverProfileRow profile;
  final VoidCallback onDone;

  @override
  ConsumerState<_ProfileEditor> createState() => _ProfileEditorState();
}

class _ProfileEditorState extends ConsumerState<_ProfileEditor> {
  late Specialty _specialty = widget.profile.specialty;
  late final TextEditingController _rate = TextEditingController(
      text: (widget.profile.ratePerVisit ~/ 100).toString());
  late final TextEditingController _bio =
      TextEditingController(text: widget.profile.bio ?? '');
  bool _saving = false;
  String? _rateError;

  @override
  void dispose() {
    _rate.dispose();
    _bio.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final rupees = int.tryParse(_rate.text.trim());
    if (rupees == null || rupees < 10) {
      setState(() => _rateError = 'Enter a rate of at least Rs 10');
      return;
    }
    setState(() {
      _rateError = null;
      _saving = true;
    });
    try {
      await ref.read(caregiverApiProvider).updateProfile(
            UpdateCaregiverProfileInput(
              specialty: _specialty,
              ratePerVisit: rupees * 100,
              bio: _bio.text.trim(),
            ),
          );
      if (!mounted) return;
      ref.invalidate(caregiverProfileProvider);
      AppToast.show(context, 'Profile updated');
      widget.onDone();
    } on ApiError catch (e) {
      if (mounted) AppToast.show(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSelectField<Specialty>(
          label: 'Specialty',
          value: _specialty,
          title: 'Choose specialty',
          icon: LucideIcons.stethoscope,
          options: _specialtyOptions,
          onChanged: (v) => setState(() => _specialty = v),
        ),
        const SizedBox(height: Space.lg),
        AppTextField(
          label: 'Rate per visit (Rs)',
          hint: 'e.g. 1500',
          controller: _rate,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          textInputAction: TextInputAction.next,
          errorText: _rateError,
        ),
        const SizedBox(height: Space.lg),
        AppTextField(
          label: 'Bio',
          hint: 'Tell families about your experience and approach',
          controller: _bio,
          keyboardType: TextInputType.multiline,
        ),
        const SizedBox(height: Space.xxl),
        Row(
          children: [
            Expanded(
              child: AppButton(
                label: 'Cancel',
                variant: ButtonVariant.secondary,
                block: true,
                onPressed: _saving ? null : widget.onDone,
              ),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: AppButton(
                label: 'Save',
                icon: LucideIcons.check,
                block: true,
                loading: _saving,
                onPressed: _saving ? null : _save,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.rows});
  final List<({String label, String value})> rows;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      padding: const EdgeInsets.symmetric(
          horizontal: Space.lg, vertical: Space.xs),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.lg),
        border: Border.all(color: c.border),
      ),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) Divider(height: 1, color: c.border),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Row(
                children: [
                  Expanded(
                    child: AppText(rows[i].label, color: c.textMuted),
                  ),
                  const SizedBox(width: Space.md),
                  AppText(rows[i].value,
                      weight: AppFontWeight.bold, maxLines: 1),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _BlockCard extends StatelessWidget {
  const _BlockCard({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.lg),
        border: Border.all(color: c.border),
      ),
      child: child,
    );
  }
}

class _EditAction extends StatelessWidget {
  const _EditAction({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(Radii.sm),
      child: Padding(
        padding: const EdgeInsets.symmetric(
            horizontal: Space.md, vertical: Space.sm),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.pencil, size: 18, color: c.brand(700)),
            const SizedBox(width: 4),
            AppText('Edit',
                variant: TypeVariant.small,
                weight: AppFontWeight.bold,
                color: c.brand(700)),
          ],
        ),
      ),
    );
  }
}
