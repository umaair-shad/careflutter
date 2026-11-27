import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/translate.dart';
import '../../../core/network/api_error.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/care_colors.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../core/util/text_format.dart';
import '../../../core/util/time_format.dart';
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
import '../domain/availability.dart';
import '../domain/caregiver_profile.dart';
import '../domain/enums.dart';

/// Pilot launch is Lahore only (matches web `CITY_OPTIONS`).
const List<String> _cities = ['Lahore'];

/// Well-known Lahore coverage zones with approximate centre coordinates
/// (exact parity with web `LAHORE_AREAS` in `shared/lib/options.ts`).
class _LahoreArea {
  const _LahoreArea(this.label, this.lat, this.lng);
  final String label;
  final double lat;
  final double lng;
}

const List<_LahoreArea> _lahoreAreas = [
  _LahoreArea('Johar Town', 31.4697, 74.2728),
  _LahoreArea('DHA (Defence)', 31.4704, 74.412),
  _LahoreArea('Gulberg', 31.5204, 74.3587),
  _LahoreArea('Model Town', 31.4818, 74.32),
  _LahoreArea('Allama Iqbal Town', 31.51, 74.28),
  _LahoreArea('Garden Town', 31.493, 74.314),
  _LahoreArea('Faisal Town', 31.485, 74.308),
  _LahoreArea('Wapda Town', 31.43, 74.26),
  _LahoreArea('Bahria Town', 31.3684, 74.181),
  _LahoreArea('Cantt', 31.5497, 74.3936),
  _LahoreArea('Township', 31.458, 74.31),
  _LahoreArea('Samanabad', 31.538, 74.302),
  _LahoreArea('Shadman', 31.544, 74.326),
  _LahoreArea('Walled City (Old Lahore)', 31.582, 74.31),
];

const List<({int value, String label})> _radiusOptions = [
  (value: 3000, label: '3 km'),
  (value: 5000, label: '5 km'),
  (value: 10000, label: '10 km'),
  (value: 15000, label: '15 km'),
];

/// Monday-first display order; backend API uses 0 = Sunday … 6 = Saturday.
const List<int> _weekDays = [1, 2, 3, 4, 5, 6, 0];

const Map<int, String> _dayLabels = {
  1: 'Monday',
  2: 'Tuesday',
  3: 'Wednesday',
  4: 'Thursday',
  5: 'Friday',
  6: 'Saturday',
  0: 'Sunday',
};

LicenseBody _defaultLicenseBody(Specialty s) => switch (s) {
      Specialty.doctor => LicenseBody.pmdc,
      Specialty.nursing || Specialty.postSurgeryCare => LicenseBody.pnc,
      Specialty.physiotherapy || Specialty.elderlyCare => LicenseBody.other,
    };

/// Formats CNIC digits as `XXXXX-XXXXXXX-X` as the caregiver types.
class _CnicFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    final digits = newValue.text.replaceAll(RegExp(r'\D'), '');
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

/// Forces uppercase letters as the caregiver types their license number.
class _UpperCaseTextFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    return newValue.copyWith(text: newValue.text.toUpperCase());
  }
}

/// 4-step Caregiver onboarding wizard (FR-CG1/CG3), matching the web flow:
///   0. About (Full name, CNIC)
///   1. Credentials (Specialty, License body, License number, Expiry, Experience)
///   2. Services & Hours (Lahore city, Lahore areas + radius, Standard/Min/Max
///      rates, Bio, Weekly availability)
///   3. Verification Documents (License, CNIC copy, Certificate)
class CaregiverOnboardingScreen extends ConsumerStatefulWidget {
  const CaregiverOnboardingScreen({super.key});

  @override
  ConsumerState<CaregiverOnboardingScreen> createState() =>
      _CaregiverOnboardingScreenState();
}

class _CaregiverOnboardingScreenState
    extends ConsumerState<CaregiverOnboardingScreen> {
  static const _totalSteps = 4;

  int _step = 0;
  bool _stepTouched = false;
  bool _saving = false;

  // Step 0 — About
  late final TextEditingController _name;
  final _cnic = TextEditingController();

  // Step 1 — Credentials
  Specialty? _specialty;
  LicenseBody? _licenseBody;
  final _license = TextEditingController();
  DateTime? _licenseExpiry;
  final _experience = TextEditingController();

  // Step 2 — Services, Rates & Availability
  String _city = 'Lahore';
  final Set<String> _selectedAreas = {};
  int _radiusMeters = 5000;
  final _rate = TextEditingController();
  final _minRate = TextEditingController();
  final _maxRate = TextEditingController();
  final _bio = TextEditingController();
  final Map<int, ({String start, String end})?> _week = {
    for (final d in _weekDays) d: null,
  };

  // Step 3 — Documents
  final List<CaregiverDocument> _docs = [];
  DocType? _uploadingDoc;

  @override
  void initState() {
    super.initState();
    final me = ref.read(authControllerProvider).me;
    _name = TextEditingController(text: capitalizeName(me?.fullName ?? ''));
  }

  @override
  void dispose() {
    _name.dispose();
    _cnic.dispose();
    _license.dispose();
    _experience.dispose();
    _rate.dispose();
    _minRate.dispose();
    _maxRate.dispose();
    _bio.dispose();
    super.dispose();
  }

  Translate get _t => ref.read(translateProvider);

  String get _cnicDigits => _cnic.text.replaceAll(RegExp(r'\D'), '');
  int? get _ratePkr => int.tryParse(_rate.text.trim());
  int? get _minRatePkr =>
      _minRate.text.trim().isEmpty ? null : int.tryParse(_minRate.text.trim());
  int? get _maxRatePkr =>
      _maxRate.text.trim().isEmpty ? null : int.tryParse(_maxRate.text.trim());
  int? get _years => _experience.text.trim().isEmpty
      ? null
      : int.tryParse(_experience.text.trim());

  // ---- Per-step validation ------------------------------------------------

  String? get _nameError => _name.text.trim().length < 2
      ? _t('p4Caregiver.onboarding.errName')
      : null;

  String? get _cnicError => _cnicDigits.length != 13
      ? _t('p4Caregiver.onboarding.errCnic')
      : null;

  String? get _specialtyError =>
      _specialty == null ? _t('p4Caregiver.onboarding.errSpecialty') : null;

  String? get _licenseBodyError =>
      _licenseBody == null ? _t('p4Caregiver.onboarding.errLicenseBody') : null;

  String? get _licenseError {
    final len = _license.text.trim().length;
    if (len < 3 || len > 40) return _t('p4Caregiver.onboarding.errLicense');
    return null;
  }

  String? get _experienceError {
    if (_experience.text.trim().isEmpty) return null;
    final y = _years;
    if (y == null || y < 0 || y > 60) {
      return _t('p4Caregiver.onboarding.errExperience');
    }
    return null;
  }

  String? get _cityError =>
      _city.isEmpty ? _t('p4Caregiver.onboarding.errCity') : null;

  String? get _rateError {
    final r = _ratePkr;
    if (r == null) return _t('p4Caregiver.onboarding.errRate');
    if (r < 10) return _t('p4Caregiver.onboarding.errRateMin');
    return null;
  }

  String? get _rateBracketError {
    final hasMin = _minRate.text.trim().isNotEmpty;
    final hasMax = _maxRate.text.trim().isNotEmpty;
    if (!hasMin && !hasMax) return null;
    final r = _ratePkr;
    if (r == null) return null;
    final minV = hasMin ? _minRatePkr : r;
    final maxV = hasMax ? _maxRatePkr : r;
    if (minV == null || maxV == null || minV < 10 || maxV < 10) {
      return _t('p4Caregiver.onboarding.errRateMin');
    }
    if (maxV > r) {
      return _t('p4Caregiver.onboarding.errMaxExceedsRate');
    }
    if (minV > maxV || minV > r) {
      return _t('p4Caregiver.onboarding.errRateBracket');
    }
    return null;
  }

  bool _isStepValid(int s) => switch (s) {
        0 => _nameError == null && _cnicError == null,
        1 => _specialtyError == null &&
            _licenseBodyError == null &&
            _licenseError == null &&
            _experienceError == null,
        2 => _cityError == null &&
            _rateError == null &&
            _rateBracketError == null,
        _ => true,
      };

  String? _err(String? error) => _stepTouched ? error : null;

  // ---- Step navigation ----------------------------------------------------

  void _goToStep(int target) {
    if (target == _step || _saving || _step >= 3 || target > 2) return;
    if (target < _step) {
      setState(() {
        _stepTouched = false;
        _step = target;
      });
      return;
    }
    for (var s = _step; s < target; s++) {
      if (!_isStepValid(s)) {
        setState(() {
          _step = s;
          _stepTouched = true;
        });
        return;
      }
    }
    setState(() {
      _stepTouched = false;
      _step = target;
    });
  }

  Future<void> _handleNext() async {
    if (!_isStepValid(_step)) {
      setState(() => _stepTouched = true);
      AppToast.show(context, _t('p4Caregiver.onboarding.fixFields'),
          error: true);
      return;
    }
    setState(() => _stepTouched = false);
    if (_step < 2) {
      setState(() => _step++);
    } else if (_step == 2) {
      await _registerProfile();
    }
  }

  /// Registers the caregiver profile, refreshes the JWT to CAREGIVER (without
  /// leaving onboarding yet), persists Lahore service areas + weekly hours, and
  /// advances to Step 4 (Documents).
  Future<void> _registerProfile() async {
    setState(() => _saving = true);

    final d = _cnicDigits;
    final cnic = '${d.substring(0, 5)}-${d.substring(5, 12)}-${d.substring(12)}';
    final bio = _bio.text.trim();
    final rate = _ratePkr!;
    final minRate = _minRatePkr ?? rate;
    final maxRate = _maxRatePkr ?? rate;
    final expiryIso = _licenseExpiry == null
        ? null
        : '${_licenseExpiry!.year.toString().padLeft(4, '0')}-'
            '${_licenseExpiry!.month.toString().padLeft(2, '0')}-'
            '${_licenseExpiry!.day.toString().padLeft(2, '0')}';

    final api = ref.read(caregiverApiProvider);
    final input = RegisterCaregiverInput(
      cnic: cnic,
      licenseNumber: _license.text.trim().toUpperCase(),
      licenseBody: _licenseBody!,
      pmdcExpiryDate:
          _licenseBody == LicenseBody.pmdc ? expiryIso : null,
      pncExpiryDate:
          _licenseBody == LicenseBody.pnc ? expiryIso : null,
      specialty: _specialty!,
      experienceYears: _years,
      bio: bio.isEmpty ? null : bio,
      serviceCities: [_city],
      ratePerVisit: rate * 100,
      minRatePerVisit: minRate * 100,
      maxRatePerVisit: maxRate * 100,
    );

    try {
      // 1. Update display name (capitalized)
      await api.updateMe(fullName: capitalizeName(_name.text));

      // 2. Create caregiver profile (gracefully continue if already created on retry)
      try {
        await api.register(input);
      } on ApiError catch (e) {
        if (!e.message.toLowerCase().contains('already exists')) rethrow;
      }

      // 3. Refresh caregiver session token so subsequent CAREGIVER-only routes
      //    (service-areas, availability, documents) carry the CAREGIVER claim,
      //    without calling reloadMe() yet (which would swap away Step 4).
      final repo = ref.read(authRepositoryProvider);
      final currentSession = repo.caregiverStore.get();
      if (currentSession != null) {
        final refreshed =
            await repo.authApi.refresh(currentSession.refreshToken);
        await repo.caregiverStore.set(currentSession.copyWith(
          accessToken: refreshed.accessToken,
          refreshToken: refreshed.refreshToken,
        ));
      }

      // 4. Persist selected Lahore sub-city areas & weekly availability
      //    (best-effort — can also be refined later in Profile / Availability).
      try {
        if (_city == 'Lahore' && _selectedAreas.isNotEmpty) {
          final areaInputs = _selectedAreas
              .map((label) => _lahoreAreas.firstWhere((a) => a.label == label))
              .map((a) => ServiceAreaInput(
                    city: 'Lahore',
                    label: a.label,
                    lat: a.lat,
                    lng: a.lng,
                    radiusMeters: _radiusMeters,
                  ))
              .toList();
          await api.setServiceAreas(areaInputs);
        }
        final rules = <AvailabilityRuleInput>[];
        for (final dow in _weekDays) {
          final win = _week[dow];
          if (win != null) {
            rules.add(AvailabilityRuleInput(
              dayOfWeek: dow,
              startTime: win.start,
              endTime: win.end,
            ));
          }
        }
        if (rules.isNotEmpty) {
          await api.putAvailability(rules);
        }
      } catch (_) {
        // Non-fatal: caregiver can edit areas/hours later from their profile.
      }

      if (!mounted) return;
      AppToast.show(context, _t('p4Caregiver.onboarding.profileCreated'));
      setState(() {
        _step = 3;
        _stepTouched = false;
      });
    } on ApiError catch (e) {
      if (!mounted) return;
      AppToast.show(context, e.message, error: true);
    } catch (_) {
      if (!mounted) return;
      AppToast.show(context, kNetworkErrorMessage, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _finishOnboarding() async {
    if (!_docs.any((d) => d.type == DocType.license)) {
      AppToast.show(context, _t('p4Caregiver.onboarding.errLicenseDocRequired'),
          error: true);
      return;
    }
    setState(() => _saving = true);
    try {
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

  // ---- Pickers (Expiry Date, Time, Documents) -----------------------------

  Future<void> _pickExpiryDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _licenseExpiry ?? DateTime(now.year + 1, now.month, now.day),
      firstDate: now,
      lastDate: DateTime(now.year + 25),
    );
    if (picked != null && mounted) {
      setState(() => _licenseExpiry = picked);
    }
  }

  Future<void> _pickDayTime(int dow, bool isStart) async {
    final current = _week[dow];
    if (current == null) return;
    final parts = (isStart ? current.start : current.end).split(':');
    final initial = TimeOfDay(
      hour: int.tryParse(parts[0]) ?? (isStart ? 9 : 17),
      minute: int.tryParse(parts[1]) ?? 0,
    );
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked == null || !mounted) return;
    final formatted =
        '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
    setState(() {
      _week[dow] = isStart
          ? (start: formatted, end: current.end)
          : (start: current.start, end: formatted);
    });
  }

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
      final doc =
          await ref.read(caregiverApiProvider).uploadDocument(file, type);
      if (!mounted) return;
      setState(() {
        _uploadingDoc = null;
        _docs
          ..removeWhere((d) => d.type == type)
          ..add(doc);
      });
      AppToast.show(
        context,
        _t('p4Caregiver.onboarding.docUploaded', {'doc': _docLabel(_t, type)}),
      );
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

  Future<({List<int> bytes, String name, String mime})?> _pickFile() async {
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
        return (
          bytes: bytes,
          name: x.name,
          mime: x.mimeType ?? _guessMime(x.name),
        );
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

  // ---- Build --------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translateProvider);
    final c = context.care;

    final stepLabels = [
      t('p4Caregiver.onboarding.stepAbout'),
      t('p4Caregiver.onboarding.stepCredentials'),
      t('p4Caregiver.onboarding.stepServices'),
      t('p4Caregiver.onboarding.stepDocuments'),
    ];
    final stepTitles = [
      t('p4Caregiver.onboarding.titleAbout'),
      t('p4Caregiver.onboarding.titleCredentials'),
      t('p4Caregiver.onboarding.titleServices'),
      t('p4Caregiver.onboarding.titleDocuments'),
    ];
    final stepDescs = [
      t('p4Caregiver.onboarding.descAbout'),
      t('p4Caregiver.onboarding.descCredentials'),
      t('p4Caregiver.onboarding.descServices'),
      t('p4Caregiver.onboarding.descDocuments'),
    ];

    return AppScreen(
      title: t('p4Caregiver.onboarding.title'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _StepProgressBar(
            current: _step,
            labels: stepLabels,
            onStepTap: _goToStep,
          ),
          const SizedBox(height: Space.lg),
          AppText(
            t('p4Caregiver.onboarding.stepOf', {
              'step': '${_step + 1}',
              'total': '$_totalSteps',
            }),
            variant: TypeVariant.caption,
            weight: AppFontWeight.bold,
            color: c.brand(700),
          ),
          const SizedBox(height: 2),
          AppText(
            stepTitles[_step],
            variant: TypeVariant.title,
            weight: AppFontWeight.extrabold,
          ),
          const SizedBox(height: Space.xs),
          AppText(
            stepDescs[_step],
            variant: TypeVariant.small,
            color: c.textMuted,
          ),
          const SizedBox(height: Space.lg),

          Entrance(
            key: ValueKey(_step),
            child: switch (_step) {
              0 => _buildAboutStep(t),
              1 => _buildCredentialsStep(t, c),
              2 => _buildServicesStep(t, c),
              _ => _buildDocumentsStep(t),
            },
          ),

          const SizedBox(height: Space.xl),

          // Navigation buttons
          if (_step < 3)
            Row(
              children: [
                if (_step > 0) ...[
                  Expanded(
                    flex: 2,
                    child: AppButton(
                      label: t('p4Caregiver.onboarding.back'),
                      variant: ButtonVariant.secondary,
                      onPressed: _saving
                          ? null
                          : () => setState(() {
                                _stepTouched = false;
                                _step--;
                              }),
                    ),
                  ),
                  const SizedBox(width: Space.sm),
                ],
                Expanded(
                  flex: 3,
                  child: AppButton(
                    label: _step == 2
                        ? t('p4Caregiver.onboarding.createProfile')
                        : t('p4Caregiver.onboarding.next'),
                    icon: LucideIcons.arrowRight,
                    block: true,
                    loading: _saving,
                    onPressed: _saving ? null : _handleNext,
                  ),
                ),
              ],
            )
          else ...[
            AppButton(
              label: t('p4Caregiver.onboarding.submit'),
              icon: LucideIcons.badgeCheck,
              block: true,
              loading: _saving,
              onPressed: _saving ? null : _finishOnboarding,
            ),
            const SizedBox(height: Space.sm),
            AppText(
              t('p4Caregiver.onboarding.reviewNote'),
              variant: TypeVariant.caption,
              color: c.textMuted,
              align: TextAlign.center,
            ),
          ],
        ],
      ),
    );
  }

  // ---- Step 0: About ------------------------------------------------------

  Widget _buildAboutStep(Translate t) {
    return _FormCard(
      children: [
        AppTextField(
          label: t('p4Caregiver.onboarding.fullName'),
          hint: t('p4Caregiver.onboarding.fullNameHint'),
          controller: _name,
          textInputAction: TextInputAction.next,
          errorText: _err(_nameError),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: Space.lg),
        AppTextField(
          label: t('p4Caregiver.onboarding.cnic'),
          hint: '35201-1234567-1',
          controller: _cnic,
          keyboardType: TextInputType.number,
          inputFormatters: [_CnicFormatter()],
          textInputAction: TextInputAction.done,
          errorText: _err(_cnicError),
          onChanged: (_) => setState(() {}),
        ),
      ],
    );
  }

  // ---- Step 1: Credentials ------------------------------------------------

  Widget _buildCredentialsStep(Translate t, CareColors c) {
    final showExpiry =
        _licenseBody == LicenseBody.pmdc || _licenseBody == LicenseBody.pnc;
    final expiryText = _licenseExpiry == null
        ? null
        : '${_licenseExpiry!.year}-${_licenseExpiry!.month.toString().padLeft(2, '0')}-${_licenseExpiry!.day.toString().padLeft(2, '0')}';

    return _FormCard(
      children: [
        AppSelectField<Specialty>(
          label: t('p4Caregiver.onboarding.specialty'),
          title: t('p4Caregiver.onboarding.specialty'),
          placeholder: t('p4Caregiver.onboarding.specialtyPlaceholder'),
          value: _specialty,
          errorText: _err(_specialtyError),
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
            (value: Specialty.doctor, label: t('p4Caregiver.service.doctor')),
          ],
          onChanged: (v) {
            setState(() {
              _specialty = v;
              _licenseBody ??= _defaultLicenseBody(v);
            });
          },
        ),
        const SizedBox(height: Space.lg),
        AppSelectField<LicenseBody>(
          label: t('p4Caregiver.onboarding.licenseBody'),
          title: t('p4Caregiver.onboarding.licenseBody'),
          placeholder: t('p4Caregiver.onboarding.licenseBodyPlaceholder'),
          value: _licenseBody,
          errorText: _err(_licenseBodyError),
          options: [
            const (value: LicenseBody.pnc, label: 'PNC'),
            const (value: LicenseBody.pmdc, label: 'PMDC'),
            (
              value: LicenseBody.other,
              label: t('p4Caregiver.onboarding.licenseBodyOther')
            ),
          ],
          onChanged: (v) => setState(() => _licenseBody = v),
        ),
        const SizedBox(height: Space.lg),
        AppTextField(
          label: t('p4Caregiver.onboarding.licenseNumber'),
          hint: t('p4Caregiver.onboarding.licenseNumberHint'),
          controller: _license,
          textCapitalization: TextCapitalization.characters,
          inputFormatters: [_UpperCaseTextFormatter()],
          textInputAction: TextInputAction.next,
          errorText: _err(_licenseError),
          onChanged: (_) => setState(() {}),
        ),
        if (showExpiry) ...[
          const SizedBox(height: Space.lg),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppText(
                _licenseBody == LicenseBody.pmdc
                    ? t('p4Caregiver.onboarding.pmdcExpiry')
                    : t('p4Caregiver.onboarding.pncExpiry'),
                variant: TypeVariant.small,
                weight: AppFontWeight.semibold,
              ),
              const SizedBox(height: Space.xs),
              InkWell(
                onTap: _pickExpiryDate,
                borderRadius: BorderRadius.circular(Radii.md),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: Space.md, vertical: 14),
                  decoration: BoxDecoration(
                    color: c.surfaceMuted,
                    borderRadius: BorderRadius.circular(Radii.md),
                    border: Border.all(color: c.border),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: AppText(
                          expiryText ??
                              t('p4Caregiver.onboarding.expiryPlaceholder'),
                          color: expiryText != null ? c.text : c.textMuted,
                        ),
                      ),
                      Icon(LucideIcons.calendar, size: 18, color: c.textMuted),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: Space.lg),
        AppTextField(
          label: t('p4Caregiver.onboarding.experience'),
          hint: t('p4Caregiver.onboarding.experienceHint'),
          controller: _experience,
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(2),
          ],
          textInputAction: TextInputAction.done,
          errorText: _err(_experienceError),
          onChanged: (_) => setState(() {}),
        ),
      ],
    );
  }

  // ---- Step 2: Services, Rates & Availability -----------------------------

  Widget _buildServicesStep(Translate t, CareColors c) {
    final bracketError = _err(_rateBracketError);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Card 1: City & Lahore Areas
        _FormCard(
          children: [
            AppSelectField<String>(
              label: t('p4Caregiver.onboarding.serviceCity'),
              title: t('p4Caregiver.onboarding.serviceCity'),
              placeholder: t('p4Caregiver.onboarding.serviceCityPlaceholder'),
              value: _city,
              errorText: _err(_cityError),
              options: [
                for (final city in _cities) (value: city, label: city),
              ],
              onChanged: (v) => setState(() => _city = v),
            ),
            if (_city == 'Lahore') ...[
              const SizedBox(height: Space.lg),
              AppText(
                t('p4Caregiver.onboarding.serviceAreas'),
                variant: TypeVariant.small,
                weight: AppFontWeight.semibold,
              ),
              const SizedBox(height: 2),
              AppText(
                t('p4Caregiver.onboarding.serviceAreasHint'),
                variant: TypeVariant.caption,
                color: c.textMuted,
              ),
              const SizedBox(height: Space.sm),
              Wrap(
                spacing: Space.xs,
                runSpacing: Space.xs,
                children: [
                  for (final area in _lahoreAreas)
                    _AreaChip(
                      label: area.label,
                      selected: _selectedAreas.contains(area.label),
                      onTap: () => setState(() {
                        if (!_selectedAreas.add(area.label)) {
                          _selectedAreas.remove(area.label);
                        }
                      }),
                    ),
                ],
              ),
              if (_selectedAreas.isNotEmpty) ...[
                const SizedBox(height: Space.lg),
                AppSelectField<int>(
                  label: t('p4Caregiver.onboarding.serviceRadius'),
                  title: t('p4Caregiver.onboarding.serviceRadius'),
                  placeholder: '5 km',
                  value: _radiusMeters,
                  options: _radiusOptions,
                  onChanged: (v) => setState(() => _radiusMeters = v),
                ),
              ],
            ],
          ],
        ),

        const SizedBox(height: Space.lg),

        // Card 2: Rates (Standard + Min / Max) & Bio
        _FormCard(
          children: [
            AppTextField(
              label: t('p4Caregiver.onboarding.rate'),
              hint: t('p4Caregiver.onboarding.rateHint'),
              controller: _rate,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              textInputAction: TextInputAction.next,
              errorText: _err(_rateError),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: Space.md),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: AppTextField(
                    label: t('p4Caregiver.onboarding.minRate'),
                    hint: _rate.text.trim().isNotEmpty
                        ? _rate.text.trim()
                        : t('p4Caregiver.onboarding.minRateHint'),
                    controller: _minRate,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    textInputAction: TextInputAction.next,
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: Space.sm),
                Expanded(
                  child: AppTextField(
                    label: t('p4Caregiver.onboarding.maxRate'),
                    hint: _rate.text.trim().isNotEmpty
                        ? _rate.text.trim()
                        : t('p4Caregiver.onboarding.maxRateHint'),
                    controller: _maxRate,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    textInputAction: TextInputAction.next,
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ],
            ),
            const SizedBox(height: Space.xs),
            AppText(
              bracketError ?? t('p4Caregiver.onboarding.rateBracketHint'),
              variant: TypeVariant.caption,
              color:
                  bracketError != null ? c.feedback('danger700') : c.textMuted,
            ),
            const SizedBox(height: Space.lg),
            AppTextField(
              label: t('p4Caregiver.onboarding.bio'),
              hint: t('p4Caregiver.onboarding.bioHint'),
              controller: _bio,
              keyboardType: TextInputType.multiline,
            ),
          ],
        ),

        const SizedBox(height: Space.lg),

        // Card 3: Weekly Availability
        _FormCard(
          children: [
            AppText(
              t('p4Caregiver.onboarding.weeklyHours'),
              variant: TypeVariant.small,
              weight: AppFontWeight.bold,
            ),
            const SizedBox(height: 2),
            AppText(
              t('p4Caregiver.onboarding.weeklyHoursHint'),
              variant: TypeVariant.caption,
              color: c.textMuted,
            ),
            const SizedBox(height: Space.md),
            for (var i = 0; i < _weekDays.length; i++) ...[
              if (i > 0) Divider(height: 1, thickness: 1, color: c.border),
              _DayHoursRow(
                day: _dayLabels[_weekDays[i]]!,
                window: _week[_weekDays[i]],
                dayOffLabel: t('p4Caregiver.onboarding.dayOff'),
                onToggle: (on) => setState(() {
                  _week[_weekDays[i]] =
                      on ? (start: '09:00', end: '17:00') : null;
                }),
                onTapStart: () => _pickDayTime(_weekDays[i], true),
                onTapEnd: () => _pickDayTime(_weekDays[i], false),
              ),
            ],
          ],
        ),
      ],
    );
  }

  // ---- Step 3: Documents --------------------------------------------------

  Widget _buildDocumentsStep(Translate t) {
    return _FormCard(
      children: [
        _DocsSection(
          docs: _docs,
          uploading: _uploadingDoc,
          onUpload: _addDocument,
        ),
      ],
    );
  }
}

enum _DocSource { image, file }

// ---- Supporting UI widgets ------------------------------------------------

class _StepProgressBar extends StatelessWidget {
  const _StepProgressBar({
    required this.current,
    required this.labels,
    required this.onStepTap,
  });

  final int current;
  final List<String> labels;
  final ValueChanged<int> onStepTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Row(
      children: [
        for (var i = 0; i < labels.length; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: GestureDetector(
              onTap: (current < 3 && i <= 2) ? () => onStepTap(i) : null,
              behavior: HitTestBehavior.opaque,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    height: 5,
                    decoration: BoxDecoration(
                      color: i <= current ? c.brand(600) : c.border,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                  const SizedBox(height: 6),
                  AppText(
                    labels[i],
                    variant: TypeVariant.caption,
                    weight: i == current
                        ? AppFontWeight.bold
                        : AppFontWeight.semibold,
                    color: i <= current ? c.text : c.textMuted,
                    maxLines: 1,
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _AreaChip extends StatelessWidget {
  const _AreaChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? c.brand(600) : c.surfaceMuted,
          borderRadius: BorderRadius.circular(Radii.pill),
          border: Border.all(
            color: selected ? c.brand(600) : c.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (selected) ...[
              const Icon(LucideIcons.check, size: 13, color: Colors.white),
              const SizedBox(width: 4),
            ],
            AppText(
              label,
              variant: TypeVariant.caption,
              weight: AppFontWeight.semibold,
              color: selected ? Colors.white : c.text,
            ),
          ],
        ),
      ),
    );
  }
}

class _DayHoursRow extends StatelessWidget {
  const _DayHoursRow({
    required this.day,
    required this.window,
    required this.dayOffLabel,
    required this.onToggle,
    required this.onTapStart,
    required this.onTapEnd,
  });

  final String day;
  final ({String start, String end})? window;
  final String dayOffLabel;
  final ValueChanged<bool> onToggle;
  final VoidCallback onTapStart;
  final VoidCallback onTapEnd;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final on = window != null;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Switch.adaptive(
            value: on,
            activeTrackColor: c.brand(600),
            onChanged: onToggle,
          ),
          const SizedBox(width: 4),
          SizedBox(
            width: 86,
            child: AppText(
              day,
              variant: TypeVariant.small,
              weight: AppFontWeight.semibold,
              color: on ? c.text : c.textMuted,
              maxLines: 1,
            ),
          ),
          const Spacer(),
          if (on) ...[
            _TimePill(label: formatTime12(window!.start), onTap: onTapStart),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: AppText('–', variant: TypeVariant.small, color: c.textMuted),
            ),
            _TimePill(label: formatTime12(window!.end), onTap: onTapEnd),
          ] else
            AppText(dayOffLabel,
                variant: TypeVariant.caption, color: c.textMuted),
        ],
      ),
    );
  }
}

class _TimePill extends StatelessWidget {
  const _TimePill({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: c.surfaceMuted,
          borderRadius: BorderRadius.circular(Radii.sm),
          border: Border.all(color: c.border),
        ),
        child: AppText(
          label,
          variant: TypeVariant.caption,
          weight: AppFontWeight.bold,
          numeric: true,
        ),
      ),
    );
  }
}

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
        borderRadius: BorderRadius.circular(Radii.card),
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

class _SourceGroup extends StatelessWidget {
  const _SourceGroup({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: c.border),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(Radii.card),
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
    const types = [DocType.license, DocType.cnicCopy, DocType.certificate];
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
            requiredDoc: types[i] == DocType.license,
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
    required this.requiredDoc,
    required this.uploaded,
    required this.busy,
    required this.enabled,
    required this.onTap,
  });

  final DocType type;
  final bool requiredDoc;
  final CaregiverDocument? uploaded;
  final bool busy;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translateProvider);
    final c = context.care;
    final done = uploaded != null;
    final label = requiredDoc ? '${_docLabel(t, type)} *' : _docLabel(t, type);
    return InkWell(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(Radii.md),
      child: Container(
        padding: const EdgeInsets.all(Space.md),
        decoration: BoxDecoration(
          color: done ? c.feedback('success50') : c.surfaceMuted,
          borderRadius: BorderRadius.circular(Radii.md),
          border:
              Border.all(color: done ? c.feedback('success200') : c.border),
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
              child: Icon(done ? LucideIcons.check : LucideIcons.idCard,
                  size: 18,
                  color: done ? c.feedback('success700') : c.brand(700)),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppText(label, weight: AppFontWeight.semibold, maxLines: 1),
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
