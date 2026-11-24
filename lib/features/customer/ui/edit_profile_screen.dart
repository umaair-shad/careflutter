import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/network/api_error.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/photo_picker_avatar.dart';
import '../../../shared/widgets/toast.dart';
import '../../auth/state/auth_controller.dart';
import '../data/customer_providers.dart';
import '../domain/profile.dart';

/// Accepted photo MIME types mirror the backend's image validation.
String _photoMime(XFile x) {
  final m = x.mimeType;
  if (m != null && (m == 'image/jpeg' || m == 'image/png' || m == 'image/webp')) {
    return m;
  }
  final n = x.name.toLowerCase();
  if (n.endsWith('.png')) return 'image/png';
  if (n.endsWith('.webp')) return 'image/webp';
  return 'image/jpeg';
}

/// Edit the signed-in customer's profile.
/// Allows updating Full Name, Email and Photo. Phone number is locked/read-only.
/// Saves via `PATCH /customer/me` / `POST /customer/me/photo`.
class EditProfileScreen extends ConsumerStatefulWidget {
  const EditProfileScreen({super.key, this.onDone});

  /// Called after a successful save (e.g. to pop the route).
  final VoidCallback? onDone;

  @override
  ConsumerState<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen> {
  late final TextEditingController _name;
  late final TextEditingController _email;
  late final TextEditingController _phone;
  bool _saving = false;
  bool _photoBusy = false;
  bool _removeBusy = false;
  String? _nameError;

  @override
  void initState() {
    super.initState();
    final me = ref.read(authControllerProvider).me;
    _name = TextEditingController(text: me?.fullName ?? '');
    _email = TextEditingController(text: me?.email ?? '');
    _phone = TextEditingController(text: me?.phone ?? '');
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final t = ref.read(translateProvider);
    final name = _name.text.trim();
    final email = _email.text.trim();
    if (name.isEmpty) {
      setState(() => _nameError = t('p4CustomerB.editProfile.nameRequired'));
      return;
    }
    setState(() {
      _nameError = null;
      _saving = true;
    });
    try {
      await ref.read(customerApiProvider).updateMe(
            UpdateProfileInput(
              fullName: name,
              email: email.isNotEmpty ? email : null,
            ),
          );
      // Keep the auth `Me` (and the Account screen) in sync. Best-effort.
      await _reloadMe();
      if (!mounted) return;
      AppToast.show(context, t('p4CustomerB.editProfile.saved'));
      widget.onDone?.call();
    } catch (_) {
      if (mounted) {
        AppToast.show(context, t('p4CustomerB.editProfile.saveError'),
            error: true);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Best-effort refresh so the Account card and this avatar pick up the photo.
  Future<void> _reloadMe() async {
    try {
      await ref.read(authControllerProvider.notifier).reloadMe();
    } catch (_) {/* the save/upload already succeeded */}
  }

  Future<void> _uploadPhoto(XFile x) async {
    final t = ref.read(translateProvider);
    setState(() => _photoBusy = true);
    try {
      final bytes = await x.readAsBytes();
      await ref.read(customerApiProvider).uploadMePhoto(
            bytes: bytes,
            filename: x.name,
            contentType: _photoMime(x),
          );
      await _reloadMe();
      if (!mounted) return;
      AppToast.show(context, t('p4CustomerB.editProfile.photoUpdated'));
    } on ApiError catch (e) {
      if (mounted) AppToast.show(context, e.message, error: true);
    } catch (_) {
      if (mounted) {
        AppToast.show(context, t('p4CustomerB.editProfile.photoError'),
            error: true);
      }
    } finally {
      if (mounted) setState(() => _photoBusy = false);
    }
  }

  Future<void> _removePhoto() async {
    final t = ref.read(translateProvider);
    setState(() => _removeBusy = true);
    try {
      await ref.read(customerApiProvider).removeMePhoto();
      await _reloadMe();
      if (!mounted) return;
      AppToast.show(context, t('p4CustomerB.editProfile.photoRemoved'));
    } on ApiError catch (e) {
      if (mounted) AppToast.show(context, e.message, error: true);
    } catch (_) {
      if (mounted) {
        AppToast.show(context, t('p4CustomerB.editProfile.photoError'),
            error: true);
      }
    } finally {
      if (mounted) setState(() => _removeBusy = false);
    }
  }

  /// The form is valid once a name is present.
  bool get _canSave => _name.text.trim().isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final me = ref.watch(authControllerProvider).me;

    return AppScreen(
      title: t('p4CustomerB.editProfile.title'),
      showBack: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Same camera-badged photo control the caregiver profile uses.
          Center(
            child: PhotoPickerAvatar(
              name: me?.fullName ?? 'User',
              photoUrl: me?.photoUrl,
              size: 88,
              busy: _photoBusy,
              removeBusy: _removeBusy,
              onPick: _uploadPhoto,
              onRemove: _removePhoto,
            ),
          ),
          const SizedBox(height: Space.lg),

          Container(
            padding: const EdgeInsets.all(Space.md),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(Radii.card),
              border: Border.all(color: c.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Full Name Field (Editable)
                AppTextField(
                  label: t('p4CustomerB.editProfile.nameLabel'),
                  hint: t('p4CustomerB.editProfile.nameHint'),
                  controller: _name,
                  textInputAction: TextInputAction.next,
                  errorText: _nameError,
                  onChanged: (_) => setState(() {
                    if (_nameError != null) _nameError = null;
                  }),
                ),
                const SizedBox(height: Space.md),

                // Email Field (Editable)
                AppTextField(
                  label: 'Email address',
                  hint: 'name@example.com',
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                ),
                const SizedBox(height: Space.md),

                // Phone Number Field (Read-Only / Disabled)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        AppText(
                          'Phone number',
                          variant: TypeVariant.small,
                          weight: AppFontWeight.semibold,
                          color: c.textMuted,
                        ),
                        const SizedBox(width: 6),
                        Icon(LucideIcons.lock, size: 13, color: c.textMuted),
                      ],
                    ),
                    const SizedBox(height: Space.xs),
                    TextField(
                      controller: _phone,
                      readOnly: true,
                      enabled: false,
                      style: TextStyle(
                        color: c.textMuted,
                        fontSize: 14,
                        fontFamily: kFontFamily,
                        fontWeight: FontWeight.w600,
                      ),
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: c.isDark
                            ? c.surfaceMuted
                            : const Color(0xFFF1F5F9),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: Space.md, vertical: Space.sm + 4),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(Radii.md),
                          borderSide: BorderSide(color: c.border),
                        ),
                        disabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(Radii.md),
                          borderSide: BorderSide(color: c.border),
                        ),
                        suffixIcon: Icon(LucideIcons.lock,
                            size: 16, color: c.textMuted),
                      ),
                    ),
                    const SizedBox(height: 4),
                    AppText(
                      'Phone number is linked to your verified account and cannot be changed.',
                      variant: TypeVariant.caption,
                      color: c.textMuted,
                    ),
                  ],
                ),
                const SizedBox(height: Space.md),

                // Account Role Badge (Read-Only)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppText(
                      'Account role',
                      variant: TypeVariant.small,
                      weight: AppFontWeight.semibold,
                      color: c.textMuted,
                    ),
                    const SizedBox(height: Space.xs),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: Space.md, vertical: 12),
                      decoration: BoxDecoration(
                        color: c.isDark
                            ? c.surfaceMuted
                            : const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(Radii.md),
                        border: Border.all(color: c.border),
                      ),
                      child: Row(
                        children: [
                          Icon(LucideIcons.stethoscope,
                              size: 16, color: c.brand(700)),
                          const SizedBox(width: Space.sm),
                          AppText(
                            'Care Seeker / Patient',
                            variant: TypeVariant.body,
                            weight: AppFontWeight.bold,
                            color: c.text,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Space.md),
              ],
            ),
          ),
          const SizedBox(height: Space.xl),
          AppButton(
            label: t('p4CustomerB.editProfile.saveChanges'),
            icon: LucideIcons.check,
            block: true,
            loading: _saving,
            onPressed: (_saving || !_canSave) ? null : _save,
          ),
        ],
      ),
    );
  }
}
