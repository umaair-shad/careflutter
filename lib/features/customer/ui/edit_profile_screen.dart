import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/segmented.dart';
import '../../../shared/widgets/toast.dart';
import '../../auth/state/auth_controller.dart';
import '../data/customer_providers.dart';
import '../domain/profile.dart';

/// Edit the signed-in customer's profile. Prefilled from the auth `Me`. Mirrors
/// the RN `EditProfileScreen`: full name, an optional email, and a preferred
/// language segmented control. Saves via `PATCH /customer/me`.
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
  late String _lang; // 'EN' | 'UR'
  bool _saving = false;
  String? _nameError;

  @override
  void initState() {
    super.initState();
    final me = ref.read(authControllerProvider).me;
    _name = TextEditingController(text: me?.fullName ?? '');
    _email = TextEditingController();
    final pref = me?.preferredLanguage;
    _lang = pref == 'UR' ? 'UR' : 'EN';
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final t = ref.read(translateProvider);
    final name = _name.text.trim();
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
            UpdateProfileInput(fullName: name, preferredLanguage: _lang),
          );
      // Keep the auth `Me` (and the Account screen) in sync. Best-effort.
      try {
        await ref.read(authControllerProvider.notifier).reloadMe();
      } catch (_) {/* the save already succeeded */}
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

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    return AppScreen(
      title: t('p4CustomerB.editProfile.title'),
      showBack: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTextField(
            label: t('p4CustomerB.editProfile.nameLabel'),
            hint: t('p4CustomerB.editProfile.nameHint'),
            controller: _name,
            textInputAction: TextInputAction.next,
            errorText: _nameError,
          ),
          const SizedBox(height: Space.lg),
          AppTextField(
            label: t('p4CustomerB.editProfile.emailLabel'),
            hint: 'you@example.com',
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
          ),
          const SizedBox(height: Space.lg),
          AppText(t('p4CustomerB.editProfile.preferredLanguage'),
              variant: TypeVariant.small,
              weight: AppFontWeight.semibold,
              color: c.textMuted),
          const SizedBox(height: Space.xs),
          Segmented<String>(
            value: _lang,
            onChanged: (v) => setState(() => _lang = v),
            options: const [
              SegmentOption('EN', 'English'),
              SegmentOption('UR', 'اردو'),
            ],
          ),
          const SizedBox(height: Space.xxl),
          AppButton(
            label: t('p4CustomerB.editProfile.saveChanges'),
            icon: LucideIcons.check,
            block: true,
            loading: _saving,
            onPressed: _saving ? null : _save,
          ),
        ],
      ),
    );
  }
}
