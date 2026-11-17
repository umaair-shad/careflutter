import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/settings_controller.dart';
import '../../../core/i18n/translate.dart';
import '../../../core/network/api_error.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/care_colors.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_fields.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_sheet.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/document_viewer_sheet.dart';
import '../../../shared/widgets/premium.dart';
import '../../../shared/widgets/segmented.dart';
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

/// Service-area cities the caregiver can cover (mirrors onboarding).
const List<String> _kCities = [
  'Lahore',
  'Karachi',
  'Islamabad',
  'Rawalpindi',
  'Faisalabad',
  'Multan',
  'Peshawar',
  'Quetta',
];

String _rupees(int paisa) {
  final r = paisa / 100;
  final s = r == r.roundToDouble() ? r.round().toString() : r.toStringAsFixed(2);
  return 'Rs $s';
}

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
];

DateTime? _parseDate(String? iso) => iso == null ? null : DateTime.tryParse(iso);
String _fmtDate(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';
String _ymd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String _fmtSize(int bytes) {
  if (bytes >= 1024 * 1024) return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  if (bytes >= 1024) return '${(bytes / 1024).round()} KB';
  return '$bytes B';
}

String _guessMime(String name) {
  final n = name.toLowerCase();
  if (n.endsWith('.png')) return 'image/png';
  if (n.endsWith('.pdf')) return 'application/pdf';
  if (n.endsWith('.jpg') || n.endsWith('.jpeg')) return 'image/jpeg';
  return 'application/octet-stream';
}

DioMediaType _mediaType(String mime) {
  final parts = mime.split('/');
  return parts.length == 2
      ? DioMediaType(parts[0], parts[1])
      : DioMediaType('application', 'octet-stream');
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

String _docTypeLabel(Translate t, DocType d) => switch (d) {
      DocType.license => t('p4CgProfile.doc.license'),
      DocType.certificate => t('p4CgProfile.doc.certificate'),
      DocType.cnicCopy => t('p4CgProfile.doc.cnic'),
      DocType.other => t('p4CgProfile.doc.other'),
    };

String _badgeLabel(Translate t, CaregiverBadge b) => switch (b) {
      CaregiverBadge.bronze => t('p4CgProfile.badge.bronze'),
      CaregiverBadge.silver => t('p4CgProfile.badge.silver'),
      CaregiverBadge.gold => t('p4CgProfile.badge.gold'),
      CaregiverBadge.platinum => t('p4CgProfile.badge.platinum'),
    };

/// The caregiver's professional profile, with a full inline editor and inline
/// photo + document management. Mirrors the web/RN profile surface.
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
            Skeleton(height: 120, radius: Radii.xl),
            SizedBox(height: Space.lg),
            Skeleton(height: 96, radius: Radii.lg + 2),
            SizedBox(height: Space.lg),
            Skeleton(height: 140, radius: Radii.lg + 2),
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
            : _ProfileView(me: me, name: name),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// View
// ---------------------------------------------------------------------------

class _ProfileView extends ConsumerStatefulWidget {
  const _ProfileView({required this.me, required this.name});
  final MyCaregiverProfile me;
  final String name;

  @override
  ConsumerState<_ProfileView> createState() => _ProfileViewState();
}

class _ProfileViewState extends ConsumerState<_ProfileView> {
  bool _photoBusy = false;
  bool _docBusy = false;

  Translate get _t => ref.read(translateProvider);

  CaregiverProfileRow get _p => widget.me.profile;

  Future<void> _changePhoto() async {
    try {
      final x = await ImagePicker().pickImage(
          source: ImageSource.gallery, imageQuality: 85, maxWidth: 1400);
      if (x == null) return;
      setState(() => _photoBusy = true);
      final bytes = await x.readAsBytes();
      final mime = x.mimeType ?? _guessMime(x.name);
      final file = MultipartFile.fromBytes(bytes,
          filename: x.name, contentType: _mediaType(mime));
      await ref.read(caregiverApiProvider).uploadPhoto(file);
      ref.invalidate(caregiverProfileProvider);
      if (mounted) AppToast.show(context, _t('p4CgProfile.photo.updated'));
    } on ApiError catch (e) {
      if (mounted) AppToast.show(context, e.message, error: true);
    } catch (_) {
      if (mounted) {
        AppToast.show(context, _t('p4CgProfile.photo.updateError'), error: true);
      }
    } finally {
      if (mounted) setState(() => _photoBusy = false);
    }
  }

  Future<({List<int> bytes, String name, String mime})?> _pickFile() async {
    final source = await showModalBottomSheet<_PickSource>(
      context: context,
      backgroundColor: context.care.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.xl)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: Space.md),
            ListTile(
              leading: const Icon(LucideIcons.image),
              title: AppText(_t('p4CgProfile.picker.photo')),
              onTap: () => Navigator.of(ctx).pop(_PickSource.image),
            ),
            ListTile(
              leading: const Icon(LucideIcons.fileText),
              title: AppText(_t('p4CgProfile.picker.file')),
              onTap: () => Navigator.of(ctx).pop(_PickSource.file),
            ),
            const SizedBox(height: Space.sm),
          ],
        ),
      ),
    );
    if (source == null) return null;
    try {
      if (source == _PickSource.image) {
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
        AppToast.show(context, _t('p4CgProfile.picker.error'), error: true);
      }
      return null;
    }
  }

  Future<DocType?> _pickDocType() {
    return showModalBottomSheet<DocType>(
      context: context,
      backgroundColor: context.care.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.xl)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: Space.md),
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.sm),
              child: Align(
                alignment: Alignment.centerLeft,
                child: AppText(_t('p4CgProfile.documents.chooseType'),
                    variant: TypeVariant.title, weight: AppFontWeight.bold),
              ),
            ),
            for (final d in DocType.values)
              ListTile(
                title: AppText(_docTypeLabel(_t, d)),
                onTap: () => Navigator.of(ctx).pop(d),
              ),
            const SizedBox(height: Space.sm),
          ],
        ),
      ),
    );
  }

  Future<void> _uploadDoc() async {
    final picked = await _pickFile();
    if (picked == null) return;
    final type = await _pickDocType();
    if (type == null) return;
    setState(() => _docBusy = true);
    try {
      final file = MultipartFile.fromBytes(picked.bytes,
          filename: picked.name, contentType: _mediaType(picked.mime));
      await ref.read(caregiverApiProvider).uploadDocument(file, type);
      ref.invalidate(caregiverProfileProvider);
      if (mounted) AppToast.show(context, _t('p4CgProfile.documents.added'));
    } on ApiError catch (e) {
      if (mounted) AppToast.show(context, e.message, error: true);
    } catch (_) {
      if (mounted) {
        AppToast.show(context, _t('p4CgProfile.picker.error'), error: true);
      }
    } finally {
      if (mounted) setState(() => _docBusy = false);
    }
  }

  Future<void> _openDoc(CaregiverDocument doc) async {
    try {
      final url = doc.url ??
          (await ref.read(caregiverApiProvider).documentUrl(doc.id)).url;
      final isPdf = doc.mimeType.contains('pdf') ||
          url.toLowerCase().contains('.pdf') ||
          doc.fileKey.toLowerCase().endsWith('.pdf');
      if (mounted) {
        await DocumentViewerSheet.show(
          context: context,
          title: _docTypeLabel(_t, doc.type),
          subtitle: 'Verified document',
          fileUrl: url,
          isPdf: isPdf,
        );
      }
    } catch (_) {
      if (mounted) {
        AppToast.show(context, _t('p4CgProfile.documents.openError'),
            error: true);
      }
    }
  }

  Future<void> _deleteDoc(CaregiverDocument doc) async {
    final t = _t;
    final c = context.care;
    final confirm = await showAppSheet<bool>(
      context: context,
      title: t('p4CgProfile.documents.deleteTitle'),
      subtitle: t('p4CgProfile.documents.deleteMessage'),
      body: (_) => const SizedBox(height: Space.sm),
      actions: (sheetCtx) => Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () => Navigator.of(sheetCtx).pop(false),
              child: AppText(t('p4CgProfile.documents.deleteCancel')),
            ),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: FilledButton(
              onPressed: () => Navigator.of(sheetCtx).pop(true),
              style: FilledButton.styleFrom(
                backgroundColor: c.feedback('danger600'),
              ),
              child: AppText(
                t('p4CgProfile.documents.deleteConfirm'),
                color: Colors.white,
                weight: AppFontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
    if (!mounted || confirm != true) return;
    try {
      await ref.read(caregiverApiProvider).deleteDocument(doc.id);
      ref.invalidate(caregiverProfileProvider);
      if (mounted) AppToast.show(context, t('p4CgProfile.documents.deleted'));
    } on ApiError catch (e) {
      if (mounted) AppToast.show(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translateProvider);
    final me = ref.watch(authControllerProvider.select((s) => s.me));
    final c = context.care;
    final p = _p;
    final cities = p.serviceAreaCities;
    final approved = p.verificationStatus == VerificationStatus.approved;
    final canEditDocs = !approved;

    final banners = _banners(t, c, p);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The single deep-teal hero: who this caregiver is with layered gradient & watermark.
        Entrance(
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  c.isDark ? const Color(0xFF134E48) : c.brand(800),
                  c.isDark ? const Color(0xFF0F3D38) : c.brand(600),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(Radii.xl),
              boxShadow: [
                BoxShadow(
                  color: c.brand(900).withValues(alpha: 0.28),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Stack(
              children: [
                // Soft background radial watermarks matching brand theme
                Positioned(
                  top: -40,
                  right: -40,
                  child: Container(
                    width: 150,
                    height: 150,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withValues(alpha: 0.06),
                    ),
                  ),
                ),
                Positioned(
                  bottom: -30,
                  right: 40,
                  child: Container(
                    width: 100,
                    height: 100,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withValues(alpha: 0.04),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(Space.lg),
                  child: Row(
                    children: [
                      _PhotoAvatar(
                        name: widget.name,
                        photoUrl: p.photoUrl,
                        busy: _photoBusy,
                        onEdit: _photoBusy ? null : _changePhoto,
                      ),
                      const SizedBox(width: Space.lg),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (widget.name.trim().isNotEmpty) ...[
                              Row(
                                children: [
                                  Flexible(
                                    child: AppText(
                                      widget.name,
                                      variant: TypeVariant.title,
                                      weight: AppFontWeight.extrabold,
                                      color: Colors.white,
                                      maxLines: 1,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Icon(
                                    LucideIcons.badgeCheck,
                                    size: 19,
                                    color: CareColors.accentFixed(400),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                            ],
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 9, vertical: 3),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(Radii.pill),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.22),
                                ),
                              ),
                              child: AppText(
                                _specialtyLabel(t, p.specialty),
                                variant: TypeVariant.caption,
                                weight: AppFontWeight.bold,
                                color: Colors.white,
                                maxLines: 1,
                              ),
                            ),
                            const SizedBox(height: Space.sm),
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 7, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.18),
                                    borderRadius:
                                        BorderRadius.circular(Radii.sm),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(LucideIcons.star,
                                          size: 14,
                                          color: CareColors.accentFixed(400)),
                                      const SizedBox(width: 4),
                                      AppText(
                                        p.ratingAverage,
                                        variant: TypeVariant.caption,
                                        weight: AppFontWeight.extrabold,
                                        color: Colors.white,
                                        numeric: true,
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: AppText(
                                    t('p4CaregiverB.profile.reviews',
                                        {'count': p.ratingCount}),
                                    variant: TypeVariant.caption,
                                    color: Colors.white.withValues(alpha: 0.85),
                                    maxLines: 1,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: Space.lg),
        // Verification / strike banners.
        for (var i = 0; i < banners.length; i++) ...[
          Entrance(
            delay: Duration(milliseconds: 40 + i * 50),
            child: banners[i],
          ),
          const SizedBox(height: Space.lg),
        ],
        // Rate + experience: two calm cards with mint chips.
        Row(
          children: [
            Expanded(
              child: Entrance(
                delay: const Duration(milliseconds: 70),
                child: _StatCard(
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
                child: _StatCard(
                  icon: LucideIcons.award,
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
        const SizedBox(height: Space.xl),
        // Verification + pricing + credentials.
        Entrance(
          delay: const Duration(milliseconds: 180),
          child: _InfoCard(
            rows: [
              (
                icon: LucideIcons.shieldCheck,
                label: t('p4CgProfile.status.label'),
                value: _statusLabel(t, p.verificationStatus),
              ),
              if (p.badge != null)
                (
                  icon: LucideIcons.medal,
                  label: t('p4CgProfile.badge.label'),
                  value: _badgeLabel(t, p.badge!),
                ),
              (
                icon: LucideIcons.banknote,
                label: t('p4CgProfile.pricing.bracket'),
                value: _bracketText(p),
              ),
              (
                icon: LucideIcons.idCard,
                label: t('p4CaregiverB.profile.licenseNumber'),
                value: p.licenseNumber,
              ),
              (
                icon: LucideIcons.building2,
                label: t('p4CaregiverB.profile.issuingBody'),
                value: p.licenseBody.wire,
              ),
              if (_expiryFor(p) != null)
                (
                  icon: LucideIcons.calendarClock,
                  label: t('p4CgProfile.credentials.licenseExpiry'),
                  value: _fmtDate(_expiryFor(p)!),
                ),
            ],
          ),
        ),
        const SizedBox(height: Space.xl),
        // Contact & account.
        _SectionHead(title: t('p4CgProfile.contact.title')),
        const SizedBox(height: Space.md),
        Entrance(
          delay: const Duration(milliseconds: 220),
          child: _InfoCard(
            rows: [
              (
                icon: LucideIcons.mail,
                label: t('p4CgProfile.contact.email'),
                value: (me?.email == null || me!.email!.trim().isEmpty)
                    ? t('p4CgProfile.contact.emailEmpty')
                    : me.email!,
              ),
              if (me?.phone != null && me!.phone.isNotEmpty)
                (
                  icon: LucideIcons.phone,
                  label: t('p4CgProfile.contact.phone'),
                  value: me.phone,
                ),
              (
                icon: LucideIcons.languages,
                label: t('p4CgProfile.contact.language'),
                value: (me?.preferredLanguage == 'UR')
                    ? t('p4CgProfile.lang.ur')
                    : t('p4CgProfile.lang.en'),
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.xl),
        // About.
        _SectionHead(title: t('p4CaregiverB.profile.about')),
        const SizedBox(height: Space.md),
        Entrance(
          delay: const Duration(milliseconds: 240),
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
        const SizedBox(height: Space.xl),
        // Service areas.
        _SectionHead(title: t('p4CaregiverB.profile.serviceAreas')),
        const SizedBox(height: Space.md),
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
                      for (final city in cities) _CityPill(label: city),
                    ],
                  ),
          ),
        ),
        const SizedBox(height: Space.xl),
        // Documents.
        _SectionHead(
          title: t('p4CgProfile.documents.title'),
          action: _docBusy
              ? SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                      strokeWidth: 2.2, color: c.primaryText),
                )
              : _UploadAction(
                  t: t,
                  onTap: _docBusy ? null : _uploadDoc,
                ),
        ),
        const SizedBox(height: Space.md),
        Entrance(
          delay: const Duration(milliseconds: 280),
          child: _DocumentsCard(
            t: t,
            documents: widget.me.documents,
            canDelete: canEditDocs,
            onOpen: _openDoc,
            onDelete: canEditDocs ? _deleteDoc : null,
          ),
        ),
        if (approved) ...[
          const SizedBox(height: Space.sm),
          AppText(t('p4CgProfile.documents.lockedHint'),
              variant: TypeVariant.caption, color: c.textMuted),
        ],
      ],
    );
  }

  // The expiry date relevant to the caregiver's licensing body.
  DateTime? _expiryFor(CaregiverProfileRow p) => switch (p.licenseBody) {
        LicenseBody.pmdc => _parseDate(p.pmdcExpiryDate),
        LicenseBody.pnc => _parseDate(p.pncExpiryDate),
        LicenseBody.other => null,
      };

  String _bracketText(CaregiverProfileRow p) {
    final min = p.minRatePerVisit;
    final max = p.maxRatePerVisit;
    if (min == null && max == null) return _rupees(p.ratePerVisit);
    return '${_rupees(min ?? p.ratePerVisit)} – ${_rupees(max ?? p.ratePerVisit)}';
  }

  List<Widget> _banners(Translate t, CareColors c, CaregiverProfileRow p) {
    final out = <Widget>[];
    switch (p.verificationStatus) {
      case VerificationStatus.suspended:
        out.add(_Banner(
          icon: LucideIcons.octagonAlert,
          tone: _BannerTone.danger,
          title: t('p4CgProfile.banner.suspendedTitle'),
          text: t('p4CgProfile.banner.suspendedText'),
        ));
      case VerificationStatus.rejected:
        out.add(_Banner(
          icon: LucideIcons.circleX,
          tone: _BannerTone.danger,
          title: t('p4CgProfile.banner.rejectedTitle'),
          text: t('p4CgProfile.banner.rejectedText'),
        ));
      case VerificationStatus.pending:
        out.add(_Banner(
          icon: LucideIcons.clock,
          tone: _BannerTone.info,
          title: t('p4CgProfile.banner.pendingTitle'),
          text: t('p4CgProfile.banner.pendingText'),
        ));
      case VerificationStatus.approved:
        final due = _parseDate(p.reverifyDueAt);
        if (due != null &&
            due.difference(DateTime.now()).inDays <= 30) {
          out.add(_Banner(
            icon: LucideIcons.calendarClock,
            tone: _BannerTone.warning,
            title: t('p4CgProfile.banner.reverifyTitle'),
            text: t('p4CgProfile.banner.reverifyText', {'date': _fmtDate(due)}),
          ));
        }
    }
    if (p.strikeCount > 0 &&
        p.verificationStatus != VerificationStatus.suspended) {
      out.add(_Banner(
        icon: LucideIcons.triangleAlert,
        tone: _BannerTone.warning,
        title: t('p4CgProfile.banner.strikesTitle'),
        text: t('p4CgProfile.banner.strikesText', {'count': p.strikeCount}),
      ));
    }
    return out;
  }
}

String _statusLabel(Translate t, VerificationStatus s) => switch (s) {
      VerificationStatus.pending => t('p4CgProfile.status.pending'),
      VerificationStatus.approved => t('p4CgProfile.status.approved'),
      VerificationStatus.rejected => t('p4CgProfile.status.rejected'),
      VerificationStatus.suspended => t('p4CgProfile.status.suspended'),
    };

enum _PickSource { image, file }

// ---------------------------------------------------------------------------
// Editor
// ---------------------------------------------------------------------------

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
  late final TextEditingController _minRate = TextEditingController(
      text: ((widget.profile.minRatePerVisit ?? widget.profile.ratePerVisit) ~/
              100)
          .toString());
  late final TextEditingController _maxRate = TextEditingController(
      text: ((widget.profile.maxRatePerVisit ?? widget.profile.ratePerVisit) ~/
              100)
          .toString());
  late final TextEditingController _experience = TextEditingController(
      text: widget.profile.experienceYears?.toString() ?? '');
  late final TextEditingController _email;
  late final TextEditingController _bio =
      TextEditingController(text: widget.profile.bio ?? '');
  late final Set<String> _cities =
      widget.profile.serviceAreaCities.toSet();
  late DateTime? _expiry = _parseDate(
      widget.profile.licenseBody == LicenseBody.pmdc
          ? widget.profile.pmdcExpiryDate
          : widget.profile.pncExpiryDate);
  late String _lang;
  late final String _initialEmail;
  late final String _initialLang;

  bool _saving = false;
  String? _rateError;
  String? _minError;
  String? _maxError;
  String? _cityError;
  String? _emailError;

  @override
  void initState() {
    super.initState();
    final me = ref.read(authControllerProvider).me;
    _initialEmail = me?.email ?? '';
    _email = TextEditingController(text: _initialEmail);
    _initialLang = me?.preferredLanguage == 'UR' ? 'UR' : 'EN';
    _lang = _initialLang;
  }

  @override
  void dispose() {
    _rate.dispose();
    _minRate.dispose();
    _maxRate.dispose();
    _experience.dispose();
    _email.dispose();
    _bio.dispose();
    super.dispose();
  }

  bool get _showExpiry => widget.profile.licenseBody != LicenseBody.other;

  Future<void> _save() async {
    final t = ref.read(translateProvider);
    final rupees = int.tryParse(_rate.text.trim());
    final minR = int.tryParse(_minRate.text.trim());
    final maxR = int.tryParse(_maxRate.text.trim());
    final emailRaw = _email.text.trim();

    var ok = true;
    setState(() {
      _rateError = _minError = _maxError = _cityError = _emailError = null;
    });
    if (rupees == null || rupees < 10) {
      _rateError = t('p4CaregiverB.profile.editor.rateError');
      ok = false;
    }
    if (minR == null || minR < 10) {
      _minError = t('p4CgProfile.editor.minRateError');
      ok = false;
    }
    if (maxR == null || maxR < 10) {
      _maxError = t('p4CgProfile.editor.maxRateError');
      ok = false;
    }
    if (ok && minR! > maxR!) {
      _minError = t('p4CgProfile.editor.bracketOrderError');
      ok = false;
    }
    if (ok && (rupees! < minR! || rupees > maxR!)) {
      _rateError = t('p4CgProfile.editor.bracketError');
      ok = false;
    }
    if (_cities.isEmpty) {
      _cityError = t('p4CgProfile.editor.cityRequired');
      ok = false;
    }
    if (emailRaw.isNotEmpty && !_looksLikeEmail(emailRaw)) {
      _emailError = t('p4CgProfile.editor.emailError');
      ok = false;
    }
    if (!ok) {
      setState(() {});
      return;
    }

    setState(() => _saving = true);
    try {
      final expiryStr = _expiry == null ? null : _ymd(_expiry!);
      await ref.read(caregiverApiProvider).updateProfile(
            UpdateCaregiverProfileInput(
              specialty: _specialty,
              ratePerVisit: rupees! * 100,
              minRatePerVisit: minR! * 100,
              maxRatePerVisit: maxR! * 100,
              serviceCities: _cities.toList(),
              bio: _bio.text.trim(),
              experienceYears: int.tryParse(_experience.text.trim()),
              pmdcExpiryDate: widget.profile.licenseBody == LicenseBody.pmdc
                  ? expiryStr
                  : null,
              pncExpiryDate: widget.profile.licenseBody == LicenseBody.pnc
                  ? expiryStr
                  : null,
            ),
          );

      // Identity (email + app language) live on the user, not the caregiver
      // profile — persist via PATCH /customer/me when they changed.
      final emailChanged = emailRaw.isNotEmpty && emailRaw != _initialEmail;
      final langChanged = _lang != _initialLang;
      if (emailChanged || langChanged) {
        await ref.read(caregiverApiProvider).updateMe(
              email: emailChanged ? emailRaw : null,
              preferredLanguage: langChanged ? _lang : null,
            );
      }
      if (langChanged) {
        await ref.read(settingsProvider.notifier).setLocale(
            _lang == 'UR' ? AppLocale.ur : AppLocale.en);
      }
      // Keep the auth `Me` in sync (best-effort; the save already succeeded).
      try {
        await ref.read(authControllerProvider.notifier).reloadMe();
      } catch (_) {}

      if (!mounted) return;
      ref.invalidate(caregiverProfileProvider);
      AppToast.show(context, t('p4CaregiverB.profile.editor.updated'));
      widget.onDone();
    } on ApiError catch (e) {
      if (mounted) AppToast.show(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  bool _looksLikeEmail(String v) =>
      RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v);

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translateProvider);
    final c = context.care;
    final allCities = <String>{..._kCities, ..._cities}.toList();
    final now = DateTime.now();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _EditorSection(title: t('p4CgProfile.editor.professionTitle')),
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
          label: t('p4CgProfile.editor.experience'),
          hint: t('p4CgProfile.editor.experienceHint'),
          controller: _experience,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          textInputAction: TextInputAction.next,
        ),
        const SizedBox(height: Space.xl),
        _EditorSection(title: t('p4CgProfile.editor.pricingTitle')),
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
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: AppTextField(
                label: t('p4CgProfile.editor.minRate'),
                controller: _minRate,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                textInputAction: TextInputAction.next,
                errorText: _minError,
              ),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: AppTextField(
                label: t('p4CgProfile.editor.maxRate'),
                controller: _maxRate,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                textInputAction: TextInputAction.next,
                errorText: _maxError,
              ),
            ),
          ],
        ),
        const SizedBox(height: Space.xs),
        AppText(t('p4CgProfile.editor.rateBracketHint'),
            variant: TypeVariant.caption, color: c.textMuted),
        const SizedBox(height: Space.xl),
        _EditorSection(title: t('p4CgProfile.editor.coverageTitle')),
        AppText(t('p4CgProfile.editor.serviceCities'),
            variant: TypeVariant.small,
            weight: AppFontWeight.semibold,
            color: c.textMuted),
        const SizedBox(height: Space.sm),
        Wrap(
          spacing: Space.sm,
          runSpacing: Space.sm,
          children: [
            for (final city in allCities)
              _SelectableChip(
                label: city,
                selected: _cities.contains(city),
                onTap: () => setState(() {
                  if (_cities.contains(city)) {
                    _cities.remove(city);
                  } else {
                    _cities.add(city);
                  }
                }),
              ),
          ],
        ),
        if (_cityError != null) ...[
          const SizedBox(height: Space.xs),
          AppText(_cityError!,
              variant: TypeVariant.caption,
              color: c.feedback('danger700')),
        ],
        const SizedBox(height: Space.xl),
        _EditorSection(title: t('p4CgProfile.editor.credentialsTitle')),
        if (_showExpiry)
          AppDateField(
            label: t('p4CgProfile.editor.licenseExpiry'),
            placeholder: t('p4CgProfile.editor.selectDate'),
            value: _expiry,
            firstDate: DateTime(now.year - 30),
            lastDate: DateTime(now.year + 15),
            onChanged: (d) => setState(() => _expiry = d),
          )
        else
          AppText(t('p4CgProfile.editor.noExpiryNeeded'),
              variant: TypeVariant.small, color: c.textMuted),
        const SizedBox(height: Space.xl),
        _EditorSection(title: t('p4CgProfile.editor.aboutTitle')),
        AppTextField(
          label: t('p4CaregiverB.profile.editor.bio'),
          hint: t('p4CaregiverB.profile.editor.bioHint'),
          controller: _bio,
          keyboardType: TextInputType.multiline,
        ),
        const SizedBox(height: Space.xl),
        _EditorSection(title: t('p4CgProfile.editor.accountTitle')),
        AppTextField(
          label: t('p4CgProfile.editor.email'),
          hint: t('p4CgProfile.editor.emailHint'),
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          errorText: _emailError,
        ),
        const SizedBox(height: Space.lg),
        AppText(t('p4CgProfile.editor.preferredLanguage'),
            variant: TypeVariant.small,
            weight: AppFontWeight.semibold,
            color: c.textMuted),
        const SizedBox(height: Space.xs),
        Segmented<String>(
          value: _lang,
          onChanged: (v) => setState(() => _lang = v),
          options: [
            SegmentOption('EN', t('p4CgProfile.lang.en')),
            SegmentOption('UR', t('p4CgProfile.lang.ur')),
          ],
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

// ---------------------------------------------------------------------------
// Pieces
// ---------------------------------------------------------------------------

/// Hero avatar with an edit badge; shows a spinner while a photo uploads.
class _PhotoAvatar extends StatelessWidget {
  const _PhotoAvatar({
    required this.name,
    required this.photoUrl,
    required this.busy,
    required this.onEdit,
  });
  final String name;
  final String? photoUrl;
  final bool busy;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 74,
      height: 74,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white.withValues(alpha: 0.85), width: 2.5),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.22),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Avatar(name: name, photoUrl: photoUrl, onDark: true, size: 68),
          ),
          if (busy)
            const Positioned.fill(
              child: Center(
                child: SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                      strokeWidth: 2.6, color: Colors.white),
                ),
              ),
            ),
          Positioned(
            right: -2,
            bottom: -2,
            child: GestureDetector(
              onTap: onEdit,
              child: Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(
                      color: CareColors.brandFixed(700), width: 1.5),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.15),
                      blurRadius: 4,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Icon(LucideIcons.camera,
                    size: 14, color: CareColors.brandFixed(800)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

enum _BannerTone { info, warning, danger }

class _Banner extends StatelessWidget {
  const _Banner({
    required this.icon,
    required this.tone,
    required this.title,
    required this.text,
  });
  final IconData icon;
  final _BannerTone tone;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final (bg, fg) = switch (tone) {
      _BannerTone.info => (c.feedback('info50'), c.feedback('info700')),
      _BannerTone.warning => (c.feedback('warning50'), c.feedback('warning700')),
      _BannerTone.danger => (c.dangerSoft, c.feedback('danger700')),
    };
    final border = switch (tone) {
      _BannerTone.info => c.feedback('info200'),
      _BannerTone.warning => c.feedback('warning200'),
      _BannerTone.danger => c.feedback('danger200'),
    };
    return Container(
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(Radii.lg + 2),
        border: Border.all(color: border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: fg.withValues(alpha: c.isDark ? 0.22 : 0.14),
              borderRadius: BorderRadius.circular(Radii.md),
            ),
            child: Icon(icon, size: 19, color: fg),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                AppText(title, weight: AppFontWeight.bold, color: fg),
                const SizedBox(height: 2),
                AppText(text, variant: TypeVariant.small, color: c.text),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Bold section title, with an optional right-aligned action link.
class _SectionHead extends StatelessWidget {
  const _SectionHead({required this.title, this.action});
  final String title;
  final Widget? action;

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
        ?action,
      ],
    );
  }
}

/// One headline number — mint chip, value, label — on a calm surface card.
class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.icon,
    required this.label,
    required this.value,
  });
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.lg + 2),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: c.brand(50),
              borderRadius: BorderRadius.circular(Radii.md),
            ),
            child: Icon(icon, size: 19, color: c.brand(700)),
          ),
          const SizedBox(height: Space.md),
          AppText(value,
              variant: TypeVariant.lead,
              weight: AppFontWeight.extrabold,
              numeric: true,
              maxLines: 1),
          const SizedBox(height: 1),
          AppText(label,
              variant: TypeVariant.caption, color: c.textMuted, maxLines: 1),
        ],
      ),
    );
  }
}

class _DocumentsCard extends StatelessWidget {
  const _DocumentsCard({
    required this.t,
    required this.documents,
    required this.canDelete,
    required this.onOpen,
    required this.onDelete,
  });
  final Translate t;
  final List<CaregiverDocument> documents;
  final bool canDelete;
  final ValueChanged<CaregiverDocument> onOpen;
  final ValueChanged<CaregiverDocument>? onDelete;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    if (documents.isEmpty) {
      return _BlockCard(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: Space.sm),
            Container(
              width: 72,
              height: 72,
              alignment: Alignment.center,
              decoration:
                  BoxDecoration(color: c.brand(50), shape: BoxShape.circle),
              child:
                  Icon(LucideIcons.fileText, size: 30, color: c.brand(700)),
            ),
            const SizedBox(height: Space.md),
            AppText(t('p4CgProfile.documents.empty'),
                variant: TypeVariant.small,
                color: c.textMuted,
                align: TextAlign.center),
            const SizedBox(height: Space.sm),
          ],
        ),
      );
    }
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.lg + 2),
        border: Border.all(color: c.border),
      ),
      child: Column(
        children: [
          for (var i = 0; i < documents.length; i++) ...[
            if (i > 0)
              Divider(
                  height: 1,
                  thickness: 1,
                  color: c.border,
                  indent: Space.md,
                  endIndent: Space.md),
            _DocRow(
              t: t,
              doc: documents[i],
              onOpen: () => onOpen(documents[i]),
              onDelete:
                  onDelete == null ? null : () => onDelete!(documents[i]),
            ),
          ],
        ],
      ),
    );
  }
}

class _DocRow extends StatelessWidget {
  const _DocRow({
    required this.t,
    required this.doc,
    required this.onOpen,
    required this.onDelete,
  });
  final Translate t;
  final CaregiverDocument doc;
  final VoidCallback onOpen;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final isPdf = doc.mimeType.contains('pdf');
    final created = _parseDate(doc.createdAt);
    return InkWell(
      onTap: onOpen,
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
              child: Icon(isPdf ? LucideIcons.fileText : LucideIcons.image,
                  size: 19, color: c.brand(700)),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppText(_docTypeLabel(t, doc.type),
                      weight: AppFontWeight.bold, maxLines: 1),
                  const SizedBox(height: 2),
                  AppText(
                    created == null
                        ? _fmtSize(doc.sizeBytes)
                        : '${t('p4CgProfile.documents.uploadedOn', {
                            'date': _fmtDate(created)
                          })}  ·  ${_fmtSize(doc.sizeBytes)}',
                    variant: TypeVariant.caption,
                    color: c.textMuted,
                    maxLines: 1,
                  ),
                ],
              ),
            ),
            if (onDelete != null)
              IconButton(
                icon: Icon(LucideIcons.trash2,
                    size: 18, color: c.feedback('danger600')),
                onPressed: onDelete,
                tooltip: t('p4CgProfile.documents.delete'),
              )
            else
              Icon(LucideIcons.externalLink, size: 18, color: c.textSubtle),
          ],
        ),
      ),
    );
  }
}

class _SelectableChip extends StatelessWidget {
  const _SelectableChip({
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
        duration: const Duration(milliseconds: 120),
        padding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? c.brand(600) : c.surfaceMuted,
          borderRadius: BorderRadius.circular(Radii.pill),
          border: Border.all(color: selected ? c.brand(600) : c.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (selected) ...[
              Icon(LucideIcons.check,
                  size: 15, color: c.isDark ? c.brand(950) : Colors.white),
              const SizedBox(width: 5),
            ],
            AppText(label,
                variant: TypeVariant.small,
                weight: AppFontWeight.semibold,
                color: selected
                    ? (c.isDark ? c.brand(950) : Colors.white)
                    : c.text),
          ],
        ),
      ),
    );
  }
}

class _CityPill extends StatelessWidget {
  const _CityPill({required this.label});
  final String label;
  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: 7),
      decoration: BoxDecoration(
        color: c.brand(50),
        borderRadius: BorderRadius.circular(Radii.pill),
      ),
      child: AppText(label,
          variant: TypeVariant.small,
          weight: AppFontWeight.bold,
          color: c.brand(700)),
    );
  }
}

class _EditorSection extends StatelessWidget {
  const _EditorSection({required this.title});
  final String title;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.md),
      child: AppText(title,
          variant: TypeVariant.lead, weight: AppFontWeight.extrabold),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.rows});
  final List<({IconData icon, String label, String value})> rows;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.lg + 2),
        border: Border.all(color: c.border),
      ),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0)
              Divider(
                  height: 1,
                  thickness: 1,
                  color: c.border,
                  indent: Space.md,
                  endIndent: Space.md),
            Padding(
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
                    child: Icon(rows[i].icon, size: 19, color: c.brand(700)),
                  ),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AppText(rows[i].label,
                            variant: TypeVariant.small,
                            color: c.textMuted,
                            maxLines: 1),
                        const SizedBox(height: 1),
                        AppText(rows[i].value,
                            weight: AppFontWeight.bold, maxLines: 1),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// A single bordered surface panel for free-form content (bio, city pills).
class _BlockCard extends StatelessWidget {
  const _BlockCard({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.lg + 2),
        border: Border.all(color: c.border),
      ),
      child: child,
    );
  }
}

class _UploadAction extends StatelessWidget {
  const _UploadAction({required this.t, required this.onTap});
  final Translate t;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(Radii.sm),
      child: Padding(
        padding:
            const EdgeInsets.symmetric(horizontal: Space.sm, vertical: Space.xs),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.upload, size: 16, color: c.primaryText),
            const SizedBox(width: 4),
            AppText(t('p4CgProfile.documents.upload'),
                variant: TypeVariant.small,
                weight: AppFontWeight.bold,
                color: c.primaryText),
          ],
        ),
      ),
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
            Icon(LucideIcons.pencil, size: 18, color: c.primaryText),
            const SizedBox(width: 4),
            AppText(t('p4CaregiverB.profile.edit'),
                variant: TypeVariant.small,
                weight: AppFontWeight.bold,
                color: c.primaryText),
          ],
        ),
      ),
    );
  }
}
