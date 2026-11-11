import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/network/api_error.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/care_colors.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../core/util/phone.dart';
import '../../../shared/motion/entrance.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/otp_field.dart';
import '../domain/app_role.dart';
import '../state/auth_controller.dart';
import 'auth_scaffold.dart';
import 'auth_widgets.dart';

final _emailRe = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

/// Create an account: name/email + phone, then OTP. Ported from RN `SignupScreen`
/// with inline validation and a thumb-zone CTA.
class SignupScreen extends ConsumerStatefulWidget {
  const SignupScreen({super.key});

  @override
  ConsumerState<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends ConsumerState<SignupScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  bool _otpStep = false;
  String _code = '';
  String? _e164;
  String? _error;
  String? _nameError;
  String? _emailError;
  String? _phoneError;
  bool _agreed = false;
  bool _loading = false;

  AppRole get _role {
    final extra = GoRouterState.of(context).extra;
    return extra is AppRole ? extra : AppRole.customer;
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    super.dispose();
  }

  bool _validate() {
    final name = _name.text.trim();
    final email = _email.text.trim();
    final e164 = PkPhone.toE164(_phone.text);
    setState(() {
      _nameError = name.isEmpty ? 'Please enter your name' : null;
      _emailError =
          email.isNotEmpty && !_emailRe.hasMatch(email) ? 'Enter a valid email' : null;
      _phoneError = e164 == null ? 'Enter a valid mobile number' : null;
    });
    return _nameError == null && _emailError == null && _phoneError == null;
  }

  Future<void> _submit() async {
    if (!_validate()) return;
    if (!_agreed) {
      setState(() => _error = 'Please accept the Terms & Privacy Policy');
      return;
    }
    final e164 = PkPhone.toE164(_phone.text)!;
    setState(() {
      _error = null;
      _loading = true;
    });
    try {
      await ref.read(authRepositoryProvider).authApi.signup(
            phone: e164,
            fullName: _name.text.trim(),
            email: _email.text.trim().isEmpty ? null : _email.text.trim(),
            role: _role,
          );
      setState(() {
        _e164 = e164;
        _otpStep = true;
        _code = '';
        _loading = false;
      });
    } on ApiError catch (e) {
      setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  Future<void> _verify([String? code]) async {
    final value = code ?? _code;
    if (_e164 == null || value.length != 6) return;
    setState(() {
      _error = null;
      _loading = true;
    });
    try {
      await ref.read(authControllerProvider.notifier).signUp(_e164!, value, _role);
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translateProvider);
    final c = context.care;
    final roleLabel = _role == AppRole.caregiver
        ? t('mobile.welcome.caregiverTitle')
        : t('mobile.welcome.customerTitle');

    return AuthScaffold(
      hero: AuthHero(
        title: _otpStep ? t('shared.login.checkPhone') : t('mobile.login.newAccount'),
        subtitle: _otpStep
            ? 'Sent to ${PkPhone.format(_e164 ?? '')}'
            : null,
        badge: _otpStep ? 'Security verification' : 'Create your account',
        badgeIcon: _otpStep ? LucideIcons.shieldCheck : LucideIcons.userPlus,
        onBack: () => _otpStep
            ? setState(() => _otpStep = false)
            : (context.canPop() ? context.pop() : context.go('/welcome')),
      ),
      body: _otpStep ? _otpBody(t, c) : _formBody(t, c, roleLabel),
      footer: _otpStep ? _otpFooter(t, c) : _formFooter(t, c),
    );
  }

  Widget _formBody(dynamic t, CareColors c, String roleLabel) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: staggered([
        _RolePill(label: roleLabel, caregiver: _role == AppRole.caregiver),
        const SizedBox(height: Space.lg),
        AppTextField(
          label: 'Full name',
          hint: 'e.g. Sara Khan',
          controller: _name,
          autofocus: true,
          textInputAction: TextInputAction.next,
          onChanged: (_) => setState(() => _nameError = null),
          errorText: _nameError,
        ),
        const SizedBox(height: Space.lg),
        AppTextField(
          label: 'Email (optional)',
          hint: 'you@example.com',
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          onChanged: (_) => setState(() => _emailError = null),
          errorText: _emailError,
        ),
        const SizedBox(height: Space.lg),
        AppTextField(
          label: t('shared.login.stepPhone'),
          hint: '03xx xxxxxxx',
          controller: _phone,
          keyboardType: TextInputType.phone,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(11),
          ],
          onChanged: (_) => setState(() => _phoneError = null),
          errorText: _phoneError,
        ),
      ]),
    );
  }

  Widget _formFooter(dynamic t, CareColors c) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _TermsCheck(
          value: _agreed,
          onChanged: (v) => setState(() {
            _agreed = v;
            if (v) _error = null;
          }),
        ),
        const SizedBox(height: Space.md),
        AppButton(
          label: t('shared.login.sendCode'),
          block: true,
          loading: _loading,
          onPressed: _submit,
        ),
        const SizedBox(height: Space.sm),
        TextButton(
          onPressed: () => context.go('/login', extra: _role),
          child: AppText('Already have an account? Sign in',
              variant: TypeVariant.small,
              weight: AppFontWeight.semibold,
              color: c.brand(700)),
        ),
        const TermsNote(),
      ],
    );
  }

  Widget _otpBody(dynamic t, CareColors c) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: staggered([
        OtpField(
          length: 6,
          hasError: _error != null,
          onChanged: (v) => setState(() {
            _code = v;
            _error = null;
          }),
          onCompleted: _verify,
        ),
        const SizedBox(height: Space.lg),
        if (_error != null)
          AppText(_error!,
              variant: TypeVariant.small,
              color: c.feedback('danger700'),
              align: TextAlign.center),
      ]),
    );
  }

  Widget _otpFooter(dynamic t, CareColors c) {
    return AppButton(
      label: t('shared.login.verify'),
      block: true,
      loading: _loading,
      onPressed: _code.length == 6 ? () => _verify() : null,
    );
  }
}

class _RolePill extends StatelessWidget {
  const _RolePill({required this.label, required this.caregiver});
  final String label;
  final bool caregiver;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final tint = caregiver ? c.accent(600) : c.brand(700);
    final bg = caregiver ? c.accent(50) : c.brand(50);
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: 6),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
                caregiver
                    ? LucideIcons.heartHandshake
                    : LucideIcons.stethoscope,
                size: 15,
                color: tint),
            const SizedBox(width: 6),
            AppText(label,
                variant: TypeVariant.small,
                weight: AppFontWeight.bold,
                color: tint),
          ],
        ),
      ),
    );
  }
}

class _TermsCheck extends StatelessWidget {
  const _TermsCheck({required this.value, required this.onChanged});
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return GestureDetector(
      onTap: () => onChanged(!value),
      behavior: HitTestBehavior.opaque,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: 22,
            height: 22,
            margin: const EdgeInsets.only(top: 1),
            decoration: BoxDecoration(
              color: value ? c.brand(700) : c.surface,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                  color: value ? c.brand(700) : c.borderStrong, width: 1.5),
            ),
            child: value
                ? const Icon(LucideIcons.check, size: 15, color: Colors.white)
                : null,
          ),
          const SizedBox(width: Space.sm),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Text.rich(TextSpan(children: [
                TextSpan(
                    text: 'I agree to the ',
                    style: TextStyle(color: c.textMuted, fontFamily: kFontFamily, fontSize: 13)),
                TextSpan(
                    text: 'Terms & Privacy Policy',
                    style: TextStyle(
                        color: c.brand(700),
                        fontWeight: FontWeight.w700,
                        fontFamily: kFontFamily,
                        fontSize: 13)),
              ])),
            ),
          ),
        ],
      ),
    );
  }
}
