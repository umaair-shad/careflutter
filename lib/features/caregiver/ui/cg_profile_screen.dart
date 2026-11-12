import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/translate.dart';
import '../../../core/network/api_error.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/care_colors.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_fields.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/premium.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/toast.dart';
import '../../auth/state/auth_controller.dart';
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

String _specialtyLabel(Translate t, Specialty s) => switch (s) {
      Specialty.nursing => t('p4CaregiverB.profile.specialty.nursing'),
      Specialty.physiotherapy =>
        t('p4CaregiverB.profile.specialty.physiotherapy'),
      Specialty.postSurgeryCare =>
        t('p4CaregiverB.profile.specialty.postSurgeryCare'),
      Specialty.elderlyCare => t('p4CaregiverB.profile.specialty.elderlyCare'),
      Specialty.doctor => t('p4CaregiverB.profile.specialty.doctor'),
    };

List<({Specialty value, String label})> _specialtyOptions(Translate t) => [
      (value: Specialty.nursing, label: t('p4CaregiverB.profile.specialty.nursing')),
      (
        value: Specialty.physiotherapy,
        label: t('p4CaregiverB.profile.specialty.physiotherapy')
      ),
      (
        value: Specialty.postSurgeryCare,
        label: t('p4CaregiverB.profile.specialty.postSurgeryCare')
      ),
      (
        value: Specialty.elderlyCare,
        label: t('p4CaregiverB.profile.specialty.elderlyCare')
      ),
      (value: Specialty.doctor, label: t('p4CaregiverB.profile.specialty.doctor')),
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
    final t = ref.watch(translateProvider);
    final async = ref.watch(caregiverProfileProvider);
    final name =
        ref.watch(authControllerProvider.select((s) => s.me?.fullName)) ?? '';
    return AppScreen(
      title: t('p4CaregiverB.profile.title'),
      showBack: true,
      trailing: async.hasValue && !_editing
          ? _EditAction(t: t, onTap: () => setState(() => _editing = true))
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
            : _ProfileView(t: t, me: me, name: name),
      ),
    );
  }
}

/// A deep teal hero gradient, contrast-safe for white text in both themes.
LinearGradient _heroGradient(CareColors c) => LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [c.brand(700), c.brand(900)],
    );

class _ProfileView extends StatelessWidget {
  const _ProfileView({required this.t, required this.me, required this.name});
  final Translate t;
  final MyCaregiverProfile me;
  final String name;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final p = me.profile;
    final cities = p.serviceAreaCities;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Hero: avatar, name, specialty + rating.
        Entrance(
          child: PremiumCard(
            gradient: _heroGradient(c),
            child: Row(
              children: [
                Avatar(name: name, onDark: true, size: 60),
                const SizedBox(width: Space.lg),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (name.trim().isNotEmpty) ...[
                        AppText(name,
                            variant: TypeVariant.title,
                            weight: AppFontWeight.extrabold,
                            color: Colors.white,
                            maxLines: 1),
                        const SizedBox(height: 2),
                      ],
                      AppText(_specialtyLabel(t, p.specialty),
                          variant: name.trim().isEmpty
                              ? TypeVariant.title
                              : TypeVariant.small,
                          weight: name.trim().isEmpty
                              ? AppFontWeight.extrabold
                              : AppFontWeight.semibold,
                          color: name.trim().isEmpty
                              ? Colors.white
                              : CareColors.brandFixed(100),
                          maxLines: 1),
                      const SizedBox(height: Space.sm),
                      Row(
                        children: [
                          Icon(LucideIcons.star,
                              size: 16, color: CareColors.accentFixed(400)),
                          const SizedBox(width: 4),
                          AppText(p.ratingAverage,
                              weight: AppFontWeight.bold,
                              color: Colors.white,
                              numeric: true),
                          const SizedBox(width: 6),
                          Flexible(
                            child: AppText(
                                t('p4CaregiverB.profile.reviews',
                                    {'count': p.ratingCount}),
                                variant: TypeVariant.small,
                                color: CareColors.brandFixed(100),
                                maxLines: 1),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: Space.lg),
        // Rate + experience as vibrant stat tiles.
        Row(
          children: [
            Expanded(
              child: Entrance(
                delay: const Duration(milliseconds: 70),
                child: StatTile(
                  icon: LucideIcons.wallet,
                  label: t('p4CaregiverB.profile.ratePerVisit'),
                  value: _rupees(p.ratePerVisit),
                ),
              ),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: Entrance(
                delay: const Duration(milliseconds: 140),
                child: StatTile(
                  icon: LucideIcons.award,
                  tint: c.feedback('info600'),
                  label: t('p4CaregiverB.profile.experience'),
                  value: p.experienceYears == null
                      ? t('p4CaregiverB.profile.none')
                      : t('p4CaregiverB.profile.experienceYears',
                          {'years': p.experienceYears}),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: Space.lg),
        Entrance(
          delay: const Duration(milliseconds: 180),
          child: _InfoCard(
            rows: [
              (
                icon: LucideIcons.idCard,
                label: t('p4CaregiverB.profile.licenseNumber'),
                value: p.licenseNumber
              ),
              (
                icon: LucideIcons.building2,
                label: t('p4CaregiverB.profile.issuingBody'),
                value: p.licenseBody.wire
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.lg),
        SectionHeader(title: t('p4CaregiverB.profile.about')),
        Entrance(
          delay: const Duration(milliseconds: 220),
          child: _BlockCard(
            child: AppText(
              (p.bio == null || p.bio!.trim().isEmpty)
                  ? t('p4CaregiverB.profile.noBio')
                  : p.bio!,
              color: (p.bio == null || p.bio!.trim().isEmpty)
                  ? c.textMuted
                  : c.text,
            ),
          ),
        ),
        const SizedBox(height: Space.lg),
        SectionHeader(title: t('p4CaregiverB.profile.serviceAreas')),
        Entrance(
          delay: const Duration(milliseconds: 260),
          child: _BlockCard(
            child: cities.isEmpty
                ? AppText(t('p4CaregiverB.profile.noServiceAreas'),
                    color: c.textMuted)
                : Wrap(
                    spacing: Space.sm,
                    runSpacing: Space.sm,
                    children: [
                      for (final city in cities)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: Space.md, vertical: 7),
                          decoration: BoxDecoration(
                            color: c.accent(500)
                                .withValues(alpha: c.isDark ? 0.22 : 0.12),
                            borderRadius: BorderRadius.circular(Radii.pill),
                          ),
                          child: AppText(city,
                              variant: TypeVariant.small,
                              weight: AppFontWeight.semibold,
                              color: c.isDark
                                  ? c.accent(400)
                                  : c.accent(700)),
                        ),
                    ],
                  ),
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
      setState(() => _rateError =
          ref.read(translateProvider)('p4CaregiverB.profile.editor.rateError'));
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
      AppToast.show(
          context, ref.read(translateProvider)('p4CaregiverB.profile.editor.updated'));
      widget.onDone();
    } on ApiError catch (e) {
      if (mounted) AppToast.show(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translateProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSelectField<Specialty>(
          label: t('p4CaregiverB.profile.editor.specialty'),
          value: _specialty,
          title: t('p4CaregiverB.profile.editor.chooseSpecialty'),
          icon: LucideIcons.stethoscope,
          options: _specialtyOptions(t),
          onChanged: (v) => setState(() => _specialty = v),
        ),
        const SizedBox(height: Space.lg),
        AppTextField(
          label: t('p4CaregiverB.profile.editor.ratePerVisit'),
          hint: t('p4CaregiverB.profile.editor.ratePerVisitHint'),
          controller: _rate,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          textInputAction: TextInputAction.next,
          errorText: _rateError,
        ),
        const SizedBox(height: Space.lg),
        AppTextField(
          label: t('p4CaregiverB.profile.editor.bio'),
          hint: t('p4CaregiverB.profile.editor.bioHint'),
          controller: _bio,
          keyboardType: TextInputType.multiline,
        ),
        const SizedBox(height: Space.xxl),
        Row(
          children: [
            Expanded(
              child: AppButton(
                label: t('p4CaregiverB.profile.editor.cancel'),
                variant: ButtonVariant.secondary,
                block: true,
                onPressed: _saving ? null : widget.onDone,
              ),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: AppButton(
                label: t('p4CaregiverB.profile.editor.save'),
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
  final List<({IconData icon, String label, String value})> rows;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return PremiumCard(
      padding: const EdgeInsets.symmetric(
          horizontal: Space.lg, vertical: Space.xs),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) Divider(height: 1, color: c.border),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: c.brand(600)
                          .withValues(alpha: c.isDark ? 0.24 : 0.12),
                      borderRadius: BorderRadius.circular(Radii.sm + 2),
                    ),
                    child: Icon(rows[i].icon, size: 17, color: c.brand(600)),
                  ),
                  const SizedBox(width: Space.md),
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
    return PremiumCard(
      child: SizedBox(width: double.infinity, child: child),
    );
  }
}

class _EditAction extends StatelessWidget {
  const _EditAction({required this.t, required this.onTap});
  final Translate t;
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
            AppText(t('p4CaregiverB.profile.edit'),
                variant: TypeVariant.small,
                weight: AppFontWeight.bold,
                color: c.brand(700)),
          ],
        ),
      ),
    );
  }
}
