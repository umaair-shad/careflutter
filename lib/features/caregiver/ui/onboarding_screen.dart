import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/translate.dart';
import '../../../core/network/api_error.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/care_colors.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/motion/entrance.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_fields.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_sheet.dart';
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

  /// Uploaded verification documents, newest wins per type.
  final List<CaregiverDocument> _docs = [];

  /// The document type currently uploading (shows an inline spinner), or null.
  DocType? _uploadingDoc;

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

  Translate get _t => ref.read(translateProvider);

  String get _cnicDigits => _cnic.text.replaceAll(RegExp(r'\D'), '');
  int? get _ratePkr => int.tryParse(_rate.text.trim());

  String? get _nameError => _name.text.trim().isEmpty
      ? _t('p4Caregiver.onboarding.errName')
      : null;
  String? get _cnicError => _cnicDigits.length != 13
      ? _t('p4Caregiver.onboarding.errCnic')
      : null;
  String? get _licenseError => _license.text.trim().isEmpty
      ? _t('p4Caregiver.onboarding.errLicense')
      : null;
  String? get _licenseBodyError =>
      _licenseBody == null ? _t('p4Caregiver.onboarding.errLicenseBody') : null;
  String? get _specialtyError =>
      _specialty == null ? _t('p4Caregiver.onboarding.errSpecialty') : null;
  String? get _rateError {
    final r = _ratePkr;
    if (r == null) return _t('p4Caregiver.onboarding.errRate');
    if (r < 10) return _t('p4Caregiver.onboarding.errRateMin');
    return null;
  }

  String? get _cityError =>
      _city == null ? _t('p4Caregiver.onboarding.errCity') : null;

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

  /// Pick an image or PDF for [type] and upload it to /caregiver/documents.
  Future<void> _addDocument(DocType type) async {
    if (_uploadingDoc != null) return;
    final picked = await _pickFile();
    if (picked == null || !mounted) return;
    setState(() => _uploadingDoc = type);
    try {
      final file = MultipartFile.fromBytes(
        picked.bytes,
        filename: picked.name,
        contentType: DioMediaType.parse(picked.mime),
      );
      final doc = await ref.read(caregiverApiProvider).uploadDocument(file, type);
      if (!mounted) return;
      setState(() {
        _uploadingDoc = null;
        _docs
          ..removeWhere((d) => d.type == type)
          ..add(doc);
      });
      AppToast.show(
          context,
          _t('p4Caregiver.onboarding.docUploaded',
              {'doc': _docLabel(_t, type)}));
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() => _uploadingDoc = null);
      AppToast.show(context, e.message, error: true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _uploadingDoc = null);
      AppToast.show(context, _t('p4Caregiver.onboarding.couldntUpload'),
          error: true);
    }
  }

  /// Lets the caregiver choose a photo or a PDF, returning its bytes + metadata.
  Future<({List<int> bytes, String name, String mime})?> _pickFile() async {
    // The app's sheet idiom (grab handle, title, subtitle) rather than a
    // centred dialog or a bare list of tiles.
    final source = await showAppSheet<_DocSource>(
      context: context,
      title: _t('p4Caregiver.onboarding.verificationDocuments'),
      subtitle: _t('p4Caregiver.onboarding.verificationDocumentsText'),
      body: (ctx) => _SourceGroup(
        children: [
          _SourceRow(
            icon: LucideIcons.image,
            label: _t('p4Caregiver.onboarding.choosePhoto'),
            onTap: () => Navigator.of(ctx).pop(_DocSource.image),
          ),
          _SourceRow(
            icon: LucideIcons.fileText,
            label: _t('p4Caregiver.onboarding.chooseFile'),
            onTap: () => Navigator.of(ctx).pop(_DocSource.file),
          ),
        ],
      ),
    );
    if (source == null) return null;
    try {
      if (source == _DocSource.image) {
        final x = await ImagePicker()
            .pickImage(source: ImageSource.gallery, imageQuality: 85);
        if (x == null) return null;
        final bytes = await x.readAsBytes();
        return (bytes: bytes, name: x.name, mime: x.mimeType ?? _guessMime(x.name));
      } else {
        final f = await FilePicker.pickFile(
          type: FileType.custom,
          allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png'],
        );
        if (f == null) return null;
        final bytes = await f.readAsBytes();
        return (bytes: bytes, name: f.name, mime: _guessMime(f.name));
      }
    } catch (_) {
      if (mounted) {
        AppToast.show(context, _t('p4Caregiver.onboarding.couldntOpenFile'),
            error: true);
      }
      return null;
    }
  }

  Future<void> _submit() async {
    setState(() => _submitted = true);
    if (!_valid) {
      AppToast.show(context, _t('p4Caregiver.onboarding.fixFields'),
          error: true);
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
      AppToast.show(context, _t('p4Caregiver.onboarding.submitted'));
    } on ApiError catch (e) {
      if (!mounted) return;
      AppToast.show(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translateProvider);
    final c = context.care;

    return AppScreen(
      title: t('p4Caregiver.onboarding.title'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Entrance(child: _IntroCard()),
          const SizedBox(height: Space.xl),
          Entrance(
            delay: const Duration(milliseconds: 60),
            child: _FormCard(children: [
              AppTextField(
                label: t('p4Caregiver.onboarding.fullName'),
                hint: t('p4Caregiver.onboarding.fullNameHint'),
                controller: _name,
                textInputAction: TextInputAction.next,
                errorText: _shown('name', _nameError),
                onChanged: (_) => _mark('name'),
              ),
              const SizedBox(height: Space.lg),
              AppTextField(
                label: t('p4Caregiver.onboarding.cnic'),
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
                label: t('p4Caregiver.onboarding.licenseNumber'),
                hint: t('p4Caregiver.onboarding.licenseNumberHint'),
                controller: _license,
                textInputAction: TextInputAction.next,
                errorText: _shown('license', _licenseError),
                onChanged: (_) => _mark('license'),
              ),
              const SizedBox(height: Space.lg),
              AppSelectField<LicenseBody>(
                label: t('p4Caregiver.onboarding.licenseBody'),
                title: t('p4Caregiver.onboarding.licenseBody'),
                placeholder: t('p4Caregiver.onboarding.licenseBodyPlaceholder'),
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
                label: t('p4Caregiver.onboarding.specialty'),
                title: t('p4Caregiver.onboarding.specialty'),
                placeholder: t('p4Caregiver.onboarding.specialtyPlaceholder'),
                value: _specialty,
                errorText: _shown('specialty', _specialtyError),
                options: [
                  (value: Specialty.nursing, label: t('p4Caregiver.service.nursing')),
                  (
                    value: Specialty.physiotherapy,
                    label: t('p4Caregiver.service.physiotherapy')
                  ),
                  (
                    value: Specialty.postSurgeryCare,
                    label: t('p4Caregiver.service.postSurgeryCare')
                  ),
                  (
                    value: Specialty.elderlyCare,
                    label: t('p4Caregiver.service.elderlyCare')
                  ),
                ],
                onChanged: (v) {
                  _mark('specialty');
                  setState(() => _specialty = v);
                },
              ),
              const SizedBox(height: Space.lg),
              AppTextField(
                label: t('p4Caregiver.onboarding.experience'),
                hint: t('p4Caregiver.onboarding.experienceHint'),
                controller: _experience,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: Space.lg),
              AppTextField(
                label: t('p4Caregiver.onboarding.rate'),
                hint: t('p4Caregiver.onboarding.rateHint'),
                controller: _rate,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                textInputAction: TextInputAction.next,
                errorText: _shown('rate', _rateError),
                onChanged: (_) => _mark('rate'),
              ),
              const SizedBox(height: Space.lg),
              AppSelectField<String>(
                label: t('p4Caregiver.onboarding.serviceCity'),
                title: t('p4Caregiver.onboarding.serviceCity'),
                placeholder: t('p4Caregiver.onboarding.serviceCityPlaceholder'),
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
                label: t('p4Caregiver.onboarding.bio'),
                hint: t('p4Caregiver.onboarding.bioHint'),
                controller: _bio,
                keyboardType: TextInputType.multiline,
              ),
            ]),
          ),
          const SizedBox(height: Space.xl),
          Entrance(
            delay: const Duration(milliseconds: 120),
            child: _DocsSection(
              docs: _docs,
              uploading: _uploadingDoc,
              onUpload: _addDocument,
            ),
          ),
          const SizedBox(height: Space.xl),
          AppButton(
            label: t('p4Caregiver.onboarding.submit'),
            icon: LucideIcons.badgeCheck,
            block: true,
            loading: _saving,
            onPressed: _saving ? null : _submit,
          ),
          const SizedBox(height: Space.md),
          AppText(
            t('p4Caregiver.onboarding.reviewNote'),
            variant: TypeVariant.caption,
            color: c.textMuted,
            align: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

enum _DocSource { image, file }

/// The bordered panel the registration fields sit in — one calm surface
/// instead of a long run of loose inputs.
class _FormCard extends StatelessWidget {
  const _FormCard({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.lg + 2),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: children,
      ),
    );
  }
}

/// The bordered group of choices inside the document-source sheet.
class _SourceGroup extends StatelessWidget {
  const _SourceGroup({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.lg + 2),
        border: Border.all(color: c.border),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(Radii.lg + 1),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0)
                Divider(
                  height: 1,
                  thickness: 1,
                  color: c.border,
                  indent: Space.md,
                  endIndent: Space.md,
                ),
              children[i],
            ],
          ],
        ),
      ),
    );
  }
}

/// One choice row in the document-source sheet.
class _SourceRow extends StatelessWidget {
  const _SourceRow(
      {required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(Space.md),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: c.brand(50),
                borderRadius: BorderRadius.circular(Radii.md),
              ),
              child: Icon(icon, size: 20, color: c.brand(700)),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: AppText(label,
                  variant: TypeVariant.body,
                  weight: AppFontWeight.bold,
                  maxLines: 1),
            ),
            Icon(LucideIcons.chevronRight, size: 18, color: c.textSubtle),
          ],
        ),
      ),
    );
  }
}

String _docLabel(Translate t, DocType type) => switch (type) {
      DocType.license => t('p4Caregiver.onboarding.docLicense'),
      DocType.cnicCopy => t('p4Caregiver.onboarding.docCnic'),
      DocType.certificate => t('p4Caregiver.onboarding.docCertificate'),
      DocType.other => t('p4Caregiver.onboarding.docOther'),
    };

String _guessMime(String filename) {
  final dot = filename.lastIndexOf('.');
  final ext = dot == -1 ? '' : filename.substring(dot + 1).toLowerCase();
  return switch (ext) {
    'pdf' => 'application/pdf',
    'png' => 'image/png',
    'jpg' || 'jpeg' => 'image/jpeg',
    'webp' => 'image/webp',
    'heic' => 'image/heic',
    _ => 'application/octet-stream',
  };
}

/// The verification-documents uploader: a short hint plus a row per document
/// type (license, CNIC) that picks an image/PDF and uploads it.
class _DocsSection extends ConsumerWidget {
  const _DocsSection({
    required this.docs,
    required this.uploading,
    required this.onUpload,
  });

  final List<CaregiverDocument> docs;
  final DocType? uploading;
  final ValueChanged<DocType> onUpload;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translateProvider);
    final c = context.care;
    const types = [DocType.license, DocType.cnicCopy];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppText(t('p4Caregiver.onboarding.verificationDocuments'),
            variant: TypeVariant.lead, weight: AppFontWeight.extrabold),
        const SizedBox(height: Space.xs),
        AppText(t('p4Caregiver.onboarding.verificationDocumentsText'),
            variant: TypeVariant.small, color: c.textMuted),
        const SizedBox(height: Space.md),
        for (var i = 0; i < types.length; i++) ...[
          if (i > 0) const SizedBox(height: Space.sm),
          _DocRow(
            type: types[i],
            uploaded: _found(types[i]),
            busy: uploading == types[i],
            enabled: uploading == null,
            onTap: () => onUpload(types[i]),
          ),
        ],
      ],
    );
  }

  CaregiverDocument? _found(DocType type) {
    for (final d in docs) {
      if (d.type == type) return d;
    }
    return null;
  }
}

class _DocRow extends ConsumerWidget {
  const _DocRow({
    required this.type,
    required this.uploaded,
    required this.busy,
    required this.enabled,
    required this.onTap,
  });

  final DocType type;
  final CaregiverDocument? uploaded;
  final bool busy;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translateProvider);
    final c = context.care;
    final done = uploaded != null;
    return InkWell(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(Radii.md),
      child: Container(
        padding: const EdgeInsets.all(Space.md),
        decoration: BoxDecoration(
          color: done ? c.feedback('success50') : c.surfaceMuted,
          borderRadius: BorderRadius.circular(Radii.md),
          border: Border.all(
              color: done ? c.feedback('success200') : c.border),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                  color: done ? c.feedback('success50') : c.brand(50),
                  borderRadius: BorderRadius.circular(Radii.sm)),
              child: Icon(
                  done ? LucideIcons.check : LucideIcons.idCard,
                  size: 18,
                  color: done ? c.feedback('success700') : c.brand(700)),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppText(_docLabel(t, type),
                      weight: AppFontWeight.semibold, maxLines: 1),
                  const SizedBox(height: 2),
                  AppText(
                      done
                          ? t('p4Caregiver.onboarding.uploaded')
                          : t('p4Caregiver.onboarding.tapToUpload'),
                      variant: TypeVariant.caption,
                      color: c.textMuted,
                      maxLines: 1),
                ],
              ),
            ),
            if (busy)
              SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                    strokeWidth: 2.2, color: c.brand(700)),
              )
            else
              Icon(done ? LucideIcons.refreshCw : LucideIcons.plus,
                  size: 18, color: c.textMuted),
          ],
        ),
      ),
    );
  }
}

/// The screen's single filled element: a solid teal panel that explains why
/// these credentials are being asked for. Pinned to the fixed brand teal so it
/// matches the onboarding green in dark mode too.
class _IntroCard extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translateProvider);
    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        color: CareColors.brandFixed(700),
        borderRadius: BorderRadius.circular(Radii.lg + 2),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 46,
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(Radii.md),
            ),
            child: const Icon(LucideIcons.shieldCheck,
                color: Colors.white, size: 24),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppText(t('p4Caregiver.onboarding.introTitle'),
                    variant: TypeVariant.lead,
                    weight: AppFontWeight.extrabold,
                    color: Colors.white),
                const SizedBox(height: 3),
                AppText(
                  t('p4Caregiver.onboarding.introText'),
                  variant: TypeVariant.small,
                  color: CareColors.brandFixed(100),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
