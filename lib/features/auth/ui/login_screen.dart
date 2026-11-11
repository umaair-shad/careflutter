import 'dart:async';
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

/// Phone number + 6-digit OTP, no password (FR-C1 / FR-CG1). Ported from RN
/// `LoginScreen`.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _phone = TextEditingController();
  bool _otpStep = false;
  String? _e164;
  String? _error;
  bool _loading = false;
  int _resendIn = 0;
  Timer? _timer;

  AppRole? get _intent {
    final extra = GoRouterState.of(context).extra;
    return extra is AppRole ? extra : null;
  }

  @override
  void dispose() {
    _phone.dispose();
    _timer?.cancel();
    super.dispose();
  }

  void _startResend() {
    setState(() => _resendIn = 30);
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_resendIn <= 1) t.cancel();
      setState(() => _resendIn = (_resendIn - 1).clamp(0, 30));
    });
  }

  Future<void> _sendCode() async {
    setState(() => _error = null);
    final e164 = PkPhone.toE164(_phone.text);
    if (e164 == null) {
      setState(() => _error = 'Enter a valid mobile number');
      return;
    }
    setState(() => _loading = true);
    try {
      await ref.read(authRepositoryProvider).authApi.otpRequest(e164);
      setState(() {
        _e164 = e164;
        _otpStep = true;
        _loading = false;
      });
      _startResend();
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
      final msg = await ref
          .read(authControllerProvider.notifier)
          .signIn(_e164!, code, intent: _intent);
      // On success the router redirect swaps to the role app.
      if (msg != null && mounted) setState(() => _error = msg);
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
    final joining = _intent == AppRole.caregiver;
    final title = _otpStep
        ? t('shared.login.checkPhone')
        : joining
            ? t('mobile.login.caregiverTitle')
            : t('mobile.login.title');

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
                    _CircleButton(
                      icon: Icons.arrow_back_rounded,
                      onTap: () {
                        if (_otpStep) {
                          setState(() => _otpStep = false);
                        } else if (context.canPop()) {
                          context.pop();
                        } else {
                          context.go('/welcome');
                        }
                      },
                    ),
                    const Spacer(),
                    const LogoMark(size: 36, variant: LogoVariant.onDark),
                  ],
                ),
                const SizedBox(height: Space.lg),
                AppText(title,
                    variant: TypeVariant.h1,
                    weight: AppFontWeight.extrabold,
                    color: Colors.white),
                const SizedBox(height: Space.sm),
                AppText(
                  _otpStep
                      ? '${t('shared.login.stepVerify')} · ${PkPhone.format(_e164 ?? '')}'
                      : t('mobile.login.description'),
                  color: CareColors.brandFixed(100),
                ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(Space.lg),
              child: _otpStep ? _otpBody(t, c) : _phoneBody(t, c),
            ),
          ),
        ],
      ),
    );
  }

  Widget _phoneBody(t, CareColors c) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppTextField(
          label: t('shared.login.stepPhone'),
          hint: '03xx xxxxxxx',
          controller: _phone,
          keyboardType: TextInputType.phone,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          autofocus: true,
          onChanged: (_) => setState(() => _error = null),
          onSubmitted: (_) => _sendCode(),
          errorText: _error,
          prefix: const Padding(
            padding: EdgeInsets.symmetric(horizontal: Space.md),
            child: Center(widthFactor: 1, child: Text('🇵🇰 +92')),
          ),
        ),
        const SizedBox(height: Space.sm),
        AppText(t('customerA.login.footerNote'),
            variant: TypeVariant.small, color: c.textMuted),
        const SizedBox(height: Space.xl),
        AppButton(
          label: t('shared.login.sendCode'),
          block: true,
          loading: _loading,
          onPressed: _phone.text.isEmpty ? null : _sendCode,
        ),
        const SizedBox(height: Space.sm),
        Center(
          child: TextButton(
            onPressed: () => context.push('/signup',
                extra: _intent ?? AppRole.customer),
            child: Text.rich(
              TextSpan(children: [
                TextSpan(
                    text: '${t('mobile.login.newHere')} ',
                    style: TextStyle(
                        color: c.textMuted, fontFamily: 'PlusJakartaSans')),
                TextSpan(
                    text: t('mobile.login.createAccount'),
                    style: TextStyle(
                        color: c.brand(700),
                        fontWeight: FontWeight.w700,
                        fontFamily: 'PlusJakartaSans')),
              ]),
            ),
          ),
        ),
      ],
    );
  }

  Widget _otpBody(t, CareColors c) {
    return Column(
      children: [
        OtpField(
          length: 6,
          onCompleted: _verify,
          onChanged: (_) => setState(() => _error = null),
        ),
        if (_error != null) ...[
          const SizedBox(height: Space.sm),
          AppText(_error!,
              variant: TypeVariant.small,
              color: c.feedback('danger700'),
              align: TextAlign.center),
        ],
        const SizedBox(height: Space.lg),
        if (_resendIn > 0)
          AppText(
            t('shared.login.resendIn', {'time': '0:${_resendIn.toString().padLeft(2, '0')}'}),
            variant: TypeVariant.small,
            color: c.textMuted,
          )
        else
          TextButton(
            onPressed: _sendCode,
            child: AppText(t('shared.login.resend'),
                variant: TypeVariant.small,
                weight: AppFontWeight.bold,
                color: c.brand(700)),
          ),
        const SizedBox(height: Space.xl),
        AppButton(
          label: t('shared.login.verify'),
          block: true,
          loading: _loading,
          onPressed: () {
            // The OTP field auto-verifies on the 6th digit; this is a fallback.
          },
        ),
      ],
    );
  }
}

class _CircleButton extends StatelessWidget {
  const _CircleButton({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkResponse(
      onTap: onTap,
      radius: 24,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.12),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: Colors.white, size: 24),
      ),
    );
  }
}
