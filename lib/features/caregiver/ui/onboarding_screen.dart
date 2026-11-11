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
import '../../../shared/widgets/toast.dart';
import '../../auth/state/auth_controller.dart';
import '../data/caregiver_providers.dart';
import '../domain/caregiver_profile.dart';
import '../domain/enums.dart';

/// Major service-area cities offered on registration.
const List<String> _cities = [
  'Lahore',
  'Karachi',
  'Islamabad',
  'Rawalpindi',
  'Faisalabad',
  'Multan',
  'Peshawar',
  'Quetta',
];

/// Formats CNIC digits as `XXXXX-XXXXXXX-X` as the caregiver types.
class _CnicFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    final digits =
        newValue.text.replaceAll(RegExp(r'\D'), '');
    final d = digits.length > 13 ? digits.substring(0, 13) : digits;
    final b = StringBuffer();
    for (var i = 0; i < d.length; i++) {
      if (i == 5 || i == 12) b.write('-');
      b.write(d[i]);
    }
    final text = b.toString();
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}

/// Caregiver registration (FR-CG1/CG3): collects identity, credentials, service
/// details and a rate, then submits for admin verification.
class CaregiverOnboardingScreen extends ConsumerStatefulWidget {
  const CaregiverOnboardingScreen({super.key});

  @override
  ConsumerState<CaregiverOnboardingScreen> createState() =>
      _CaregiverOnboardingScreenState();
}

class _CaregiverOnboardingScreenState
    extends ConsumerState<CaregiverOnboardingScreen> {
  late final TextEditingController _name;
  final _cnic = TextEditingController();
  final _license = TextEditingController();
  final _experience = TextEditingController();
  final _rate = TextEditingController();
  final _bio = TextEditingController();

  LicenseBody? _licenseBody;
  Specialty? _specialty;
  String? _city;

  final Set<String> _touched = {};
  bool _submitted = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final me = ref.read(authControllerProvider).me;
    _name = TextEditingController(text: me?.fullName ?? '');
  }

  @override
  void dispose() {
    _name.dispose();
    _cnic.dispose();
    _license.dispose();
    _experience.dispose();
    _rate.dispose();
    _bio.dispose();
    super.dispose();
  }

  String get _cnicDigits => _cnic.text.replaceAll(RegExp(r'\D'), '');
  int? get _ratePkr => int.tryParse(_rate.text.trim());

  String? get _nameError =>
      _name.text.trim().isEmpty ? 'Enter your full name' : null;
  String? get _cnicError =>
      _cnicDigits.length != 13 ? 'CNIC must be 13 digits' : null;
  String? get _licenseError =>
      _license.text.trim().isEmpty ? 'Enter your license number' : null;
  String? get _licenseBodyError =>
      _licenseBody == null ? 'Select a license body' : null;
  String? get _specialtyError =>
      _specialty == null ? 'Select a specialty' : null;
  String? get _rateError {
    final r = _ratePkr;
    if (r == null) return 'Enter a rate in PKR';
    if (r < 10) return 'Rate must be at least Rs 10';
    return null;
  }

  String? get _cityError => _city == null ? 'Select a service city' : null;

  /// Show a field's error only after the field is touched or the form submitted.
  String? _shown(String key, String? error) =>
      (_submitted || _touched.contains(key)) ? error : null;

  void _mark(String key) {
    if (!_touched.contains(key)) setState(() => _touched.add(key));
  }

  bool get _valid =>
      _nameError == null &&
      _cnicError == null &&
      _licenseError == null &&
      _licenseBodyError == null &&
      _specialtyError == null &&
      _rateError == null &&
      _cityError == null;

  Future<void> _submit() async {
    setState(() => _submitted = true);
    if (!_valid) {
      AppToast.show(context, 'Please fix the highlighted fields', error: true);
      return;
    }
    setState(() => _saving = true);

    final d = _cnicDigits;
    final cnic = '${d.substring(0, 5)}-${d.substring(5, 12)}-${d.substring(12)}';
    final bio = _bio.text.trim();
    final years = int.tryParse(_experience.text.trim());

    final input = RegisterCaregiverInput(
      cnic: cnic,
      licenseNumber: _license.text.trim(),
      licenseBody: _licenseBody!,
      specialty: _specialty!,
      experienceYears: years,
      bio: bio.isEmpty ? null : bio,
      serviceCities: [_city!],
      ratePerVisit: _ratePkr! * 100, // PKR → paisa
    );

    try {
      await ref.read(caregiverApiProvider).register(input);
      // After /caregiver/register the token still says CUSTOMER; reloadMe
      // refreshes it and moves the caregiver into the pending stage.
      await ref.read(authControllerProvider.notifier).reloadMe();
      if (!mounted) return;
      AppToast.show(context, 'Submitted for review');
    } on ApiError catch (e) {
      if (!mounted) return;
      AppToast.show(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;

    return AppScreen(
      title: 'Get verified',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _IntroCard(),
          const SizedBox(height: Space.xl),
          AppTextField(
            label: 'Full name',
            hint: 'Your full name',
            controller: _name,
            textInputAction: TextInputAction.next,
            errorText: _shown('name', _nameError),
            onChanged: (_) => _mark('name'),
          ),
          const SizedBox(height: Space.lg),
          AppTextField(
            label: 'CNIC',
            hint: '35201-1234567-1',
            controller: _cnic,
            keyboardType: TextInputType.number,
            inputFormatters: [_CnicFormatter()],
            textInputAction: TextInputAction.next,
            errorText: _shown('cnic', _cnicError),
            onChanged: (_) => _mark('cnic'),
          ),
          const SizedBox(height: Space.lg),
          AppTextField(
            label: 'License number',
            hint: 'As printed on your license',
            controller: _license,
            textInputAction: TextInputAction.next,
            errorText: _shown('license', _licenseError),
            onChanged: (_) => _mark('license'),
          ),
          const SizedBox(height: Space.lg),
          AppSelectField<LicenseBody>(
            label: 'License body',
            title: 'License body',
            placeholder: 'Select license body',
            value: _licenseBody,
            errorText: _shown('licenseBody', _licenseBodyError),
            options: const [
              (value: LicenseBody.pmdc, label: 'PMDC'),
              (value: LicenseBody.pnc, label: 'PNC'),
            ],
            onChanged: (v) {
              _mark('licenseBody');
              setState(() => _licenseBody = v);
            },
          ),
          const SizedBox(height: Space.lg),
          AppSelectField<Specialty>(
            label: 'Specialty',
            title: 'Specialty',
            placeholder: 'Select specialty',
            value: _specialty,
            errorText: _shown('specialty', _specialtyError),
            options: const [
              (value: Specialty.nursing, label: 'Nursing'),
              (value: Specialty.physiotherapy, label: 'Physiotherapy'),
              (value: Specialty.postSurgeryCare, label: 'Post-surgery care'),
              (value: Specialty.elderlyCare, label: 'Elderly care'),
            ],
            onChanged: (v) {
              _mark('specialty');
              setState(() => _specialty = v);
            },
          ),
          const SizedBox(height: Space.lg),
          AppTextField(
            label: 'Experience (years)',
            hint: 'Optional',
            controller: _experience,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            textInputAction: TextInputAction.next,
          ),
          const SizedBox(height: Space.lg),
          AppTextField(
            label: 'Rate per visit (PKR)',
            hint: 'e.g. 1500',
            controller: _rate,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            textInputAction: TextInputAction.next,
            errorText: _shown('rate', _rateError),
            onChanged: (_) => _mark('rate'),
          ),
          const SizedBox(height: Space.lg),
          AppSelectField<String>(
            label: 'Service-area city',
            title: 'Service-area city',
            placeholder: 'Select city',
            value: _city,
            errorText: _shown('city', _cityError),
            options: [
              for (final city in _cities) (value: city, label: city),
            ],
            onChanged: (v) {
              _mark('city');
              setState(() => _city = v);
            },
          ),
          const SizedBox(height: Space.lg),
          AppTextField(
            label: 'Short bio',
            hint: 'Tell families about your experience (optional)',
            controller: _bio,
            keyboardType: TextInputType.multiline,
          ),
          const SizedBox(height: Space.xl),
          // Document upload is a later phase; show a disabled placeholder.
          // TODO(P3 upload): capture license / CNIC / certificate images.
          Opacity(
            opacity: 0.6,
            child: Container(
              padding: const EdgeInsets.all(Space.lg),
              decoration: BoxDecoration(
                color: c.surfaceMuted,
                borderRadius: BorderRadius.circular(Radii.lg),
                border: Border.all(color: c.border),
              ),
              child: Row(
                children: [
                  Icon(LucideIcons.upload, color: c.textMuted, size: 20),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AppText('Upload documents',
                            weight: AppFontWeight.semibold),
                        const SizedBox(height: 2),
                        AppText('Available soon — add this after submitting.',
                            variant: TypeVariant.caption, color: c.textMuted),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: Space.xl),
          AppButton(
            label: 'Submit for review',
            icon: LucideIcons.badgeCheck,
            block: true,
            loading: _saving,
            onPressed: _saving ? null : _submit,
          ),
          const SizedBox(height: Space.md),
          AppText(
            'We review credentials within 1–2 business days.',
            variant: TypeVariant.caption,
            color: c.textMuted,
            align: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _IntroCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        color: c.brand(50),
        borderRadius: BorderRadius.circular(Radii.lg),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(LucideIcons.shield, color: c.brand(600), size: 22),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppText('Join as a verified caregiver',
                    weight: AppFontWeight.bold, color: c.brand(800)),
                const SizedBox(height: 2),
                AppText(
                  'Share your credentials and service details. Our team verifies '
                  'every caregiver before they appear to families.',
                  variant: TypeVariant.small,
                  color: c.brand(800),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
