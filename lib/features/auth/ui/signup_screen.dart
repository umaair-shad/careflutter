import 'package:flutter/material.dart';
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
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/hero_band.dart';
import '../../../shared/widgets/logo.dart';
import '../../../shared/widgets/otp_field.dart';
import '../data/auth_repository.dart';
import '../domain/app_role.dart';
import '../state/auth_controller.dart';

/// Create an account: name/email + phone, then OTP. Ported from RN `SignupScreen`.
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
  String? _e164;
  String? _error;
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

  Future<void> _submit() async {
    setState(() => _error = null);
    final e164 = PkPhone.toE164(_phone.text);
    if (_name.text.trim().isEmpty) {
      setState(() => _error = 'Please enter your name');
      return;
    }
    if (e164 == null) {
      setState(() => _error = 'Enter a valid mobile number');
      return;
    }
    setState(() => _loading = true);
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
        _loading = false;
      });
    } on ApiError catch (e) {
      setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  Future<void> _verify(String code) async {
    if (_e164 == null || code.length != 6) return;
    setState(() {
      _error = null;
      _loading = true;
    });
    try {
      await ref.read(authControllerProvider.notifier).signUp(_e164!, code, _role);
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final roleLabel = _role == AppRole.caregiver
        ? t('mobile.welcome.caregiverTitle')
        : t('mobile.welcome.customerTitle');

    return Scaffold(
      backgroundColor: c.bg,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HeroBand(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    IconButton(
                      onPressed: () => _otpStep
                          ? setState(() => _otpStep = false)
                          : (context.canPop() ? context.pop() : context.go('/welcome')),
                      icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                    ),
                    const Spacer(),
                    const LogoMark(size: 36, variant: LogoVariant.onDark),
                  ],
                ),
                const SizedBox(height: Space.sm),
                AppText(
                  _otpStep ? t('shared.login.checkPhone') : t('mobile.login.newAccount'),
                  variant: TypeVariant.h1,
                  weight: AppFontWeight.extrabold,
                  color: Colors.white,
                ),
                const SizedBox(height: Space.sm),
                AppText(roleLabel, color: CareColors.brandFixed(100)),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(Space.lg),
              child: _otpStep ? _otpBody(t, c) : _formBody(t, c),
            ),
          ),
        ],
      ),
    );
  }

  Widget _formBody(t, CareColors c) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppTextField(
            label: 'Full name',
            controller: _name,
            autofocus: true,
            onChanged: (_) => setState(() => _error = null)),
        const SizedBox(height: Space.lg),
        AppTextField(
            label: 'Email (optional)',
            controller: _email,
            keyboardType: TextInputType.emailAddress),
        const SizedBox(height: Space.lg),
        AppTextField(
          label: t('shared.login.stepPhone'),
          hint: '03xx xxxxxxx',
          controller: _phone,
          keyboardType: TextInputType.phone,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          errorText: _error,
        ),
        const SizedBox(height: Space.xl),
        AppButton(
          label: t('shared.login.sendCode'),
          block: true,
          loading: _loading,
          onPressed: _submit,
        ),
        const SizedBox(height: Space.sm),
        Center(
          child: TextButton(
            onPressed: () => context.go('/login', extra: _role),
            child: AppText('Already have an account? Sign in',
                variant: TypeVariant.small,
                weight: AppFontWeight.semibold,
                color: c.brand(700)),
          ),
        ),
      ],
    );
  }

  Widget _otpBody(t, CareColors c) {
    return Column(
      children: [
        OtpField(length: 6, onCompleted: _verify, onChanged: (_) => setState(() => _error = null)),
        if (_error != null) ...[
          const SizedBox(height: Space.sm),
          AppText(_error!,
              variant: TypeVariant.small,
              color: c.feedback('danger700'),
              align: TextAlign.center),
        ],
        const SizedBox(height: Space.xl),
        if (_loading) const CircularProgressIndicator(),
      ],
    );
  }
}
