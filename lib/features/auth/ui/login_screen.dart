import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/translate.dart';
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

/// Phone number + 6-digit OTP, no password (FR-C1 / FR-CG1). Ported from RN
/// `LoginScreen`, with inline validation and a thumb-zone CTA.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _phone = TextEditingController();
  bool _otpStep = false;
  String _code = '';
  String? _e164;
  String? _error;
  bool _loading = false;
  int _resendIn = 0;
  int _otpGeneration = 0;
  Timer? _timer;

  AppRole? get _intent {
    final extra = GoRouterState.of(context).extra;
    return extra is AppRole ? extra : null;
  }

  bool get _phoneValid => PkPhone.isValid(_phone.text);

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
      if (mounted) setState(() => _resendIn = (_resendIn - 1).clamp(0, 30));
    });
  }

  Future<void> _sendCode() async {
    final e164 = PkPhone.toE164(_phone.text);
    if (e164 == null) {
      setState(() =>
          _error = ref.read(translateProvider)('p4Auth.login.invalidPhone'));
      return;
    }
    setState(() {
      _error = null;
      _loading = true;
      if (_otpStep) {
        _code = '';
        _otpGeneration++;
      }
    });
    try {
      await ref.read(authRepositoryProvider).authApi.otpRequest(e164);
      setState(() {
        _e164 = e164;
        _otpStep = true;
        _code = '';
        _otpGeneration++;
        _loading = false;
      });
      _startResend();
    } on ApiError catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = kNetworkErrorMessage;
          _loading = false;
        });
      }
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
      final msg = await ref
          .read(authControllerProvider.notifier)
          .signIn(_e164!, value, intent: _intent);
      if (msg != null && mounted) {
        // Admin account: OTP itself was valid — show a calm info dialog
        // instead of shaking the OTP boxes red like an invalid code.
        setState(() => _loading = false);
        await _showAdminAccountDialog();
        return;
      }
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _showAdminAccountDialog() async {
    final c = context.care;
    final t = ref.read(translateProvider);
    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => Dialog(
        backgroundColor: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.card),
        ),
        child: Padding(
          padding: const EdgeInsets.all(Space.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: c.brand(50),
                  shape: BoxShape.circle,
                  border: Border.all(color: c.brand(200)),
                ),
                child: Icon(
                  LucideIcons.monitor,
                  size: 26,
                  color: c.brand(700),
                ),
              ),
              const SizedBox(height: Space.md),
              AppText(
                t('p4Auth.login.adminDialogTitle'),
                variant: TypeVariant.title,
                weight: AppFontWeight.extrabold,
                align: TextAlign.center,
              ),
              const SizedBox(height: Space.sm),
              AppText(
                t('p4Auth.login.adminDialogBody'),
                variant: TypeVariant.small,
                color: c.textMuted,
                align: TextAlign.center,
              ),
              const SizedBox(height: Space.xl),
              AppButton(
                label: t('p4Auth.login.adminDialogAction'),
                block: true,
                onPressed: () => Navigator.of(ctx).pop(),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted) return;
    setState(() {
      _otpStep = false;
      _code = '';
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translateProvider);
    final c = context.care;
    final joining = _intent == AppRole.caregiver;
    final title = _otpStep
        ? t('shared.login.checkPhone')
        : joining
            ? t('mobile.login.caregiverTitle')
            : t('mobile.login.title');
    return AuthScaffold(
      hero: AuthHero(
        title: title,
        subtitle: _otpStep
            ? (_e164 == null
                ? null
                : t('p4Auth.login.sentTo', {'phone': PkPhone.format(_e164!)}))
            : t('mobile.login.description'),
        onBack: _otpStep
            ? () => setState(() => _otpStep = false)
            : (context.canPop() ? () => context.pop() : null),
      ),
      body: _otpStep ? _otpBody(t, c) : _phoneBody(t, c),
      footer: _otpStep ? _otpFooter(t, c) : _phoneFooter(t, c),
    );
  }

  // ---- phone step ----------------------------------------------------------

  Widget _phoneBody(Translate t, CareColors c) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: staggered([
        _FormCard(
          children: [
            AppText(t('p4Auth.login.enterMobile'),
                variant: TypeVariant.lead, weight: AppFontWeight.extrabold),
            const SizedBox(height: Space.lg),
            AppTextField(
              label: t('shared.login.stepPhone'),
              hint: '300 xxxxxxx',
              controller: _phone,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.done,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(11),
              ],
              autofocus: true,
              onChanged: (_) => setState(() => _error = null),
              onSubmitted: (_) => _sendCode(),
              errorText: _error,
              prefix: const _FlagPrefix(),
            ),
          ],
        ),
      ]),
    );
  }

  Widget _phoneFooter(Translate t, CareColors c) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppButton(
          label: t('shared.login.sendCode'),
          block: true,
          loading: _loading,
          onPressed: _phoneValid ? _sendCode : null,
        ),
        const SizedBox(height: Space.sm),
        TextButton(
          onPressed: () =>
              context.push('/signup', extra: _intent ?? AppRole.customer),
          child: Text.rich(
            TextSpan(children: [
              TextSpan(
                  text: '${t('mobile.login.newHere')} ',
                  style: TextStyle(
                      color: c.textMuted, fontFamily: kFontFamily)),
              TextSpan(
                  text: t('mobile.login.createAccount'),
                  style: TextStyle(
                      color: c.primaryText,
                      fontWeight: FontWeight.w700,
                      fontFamily: kFontFamily)),
            ]),
          ),
        ),
      ],
    );
  }

  // ---- otp step ------------------------------------------------------------

  Widget _otpBody(Translate t, CareColors c) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: staggered([
        _FormCard(
          children: [
            Row(
              children: [
                Expanded(
                  child: AppText(t('shared.login.stepVerify'),
                      variant: TypeVariant.small,
                      weight: AppFontWeight.semibold,
                      color: c.textMuted),
                ),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _otpStep = false),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: Space.xs, vertical: Space.xs),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(LucideIcons.pencil,
                            size: 13, color: c.primaryText),
                        const SizedBox(width: 4),
                        AppText(
                          t('mobile.login.editNumber'),
                          variant: TypeVariant.caption,
                          weight: AppFontWeight.bold,
                          color: c.primaryText,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: Space.md),
            OtpField(
              key: ValueKey(_otpGeneration),
              length: 6,
              hasError: _error != null,
              onChanged: (v) => setState(() {
                _code = v;
                _error = null;
              }),
              onCompleted: _verify,
            ),
            if (_error != null) ...[
              const SizedBox(height: Space.md),
              AppText(_error!,
                  variant: TypeVariant.small,
                  color: c.feedback('danger700'),
                  align: TextAlign.center),
            ],
            const SizedBox(height: Space.lg),
            _ResendRow(
              seconds: _resendIn,
              onResend: _sendCode,
              t: t,
            ),
          ],
        ),
      ]),
    );
  }

  Widget _otpFooter(Translate t, CareColors c) {
    return AppButton(
      label: t('shared.login.verify'),
      block: true,
      loading: _loading,
      onPressed: _code.length == 6 ? () => _verify() : null,
    );
  }
}

/// The white form panel the auth fields sit in: a bordered surface with a
/// soft lift shadow (the teal hero above is the screen's only filled element).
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
        boxShadow: [
          BoxShadow(
            color: c.shadow.withValues(alpha: 0.06),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: children,
      ),
    );
  }
}

/// The `+92` dial-code affordance pinned inside the phone field. Pinned to LTR
/// so the flag and the dial code never swap places in Urdu.
class _FlagPrefix extends StatelessWidget {
  const _FlagPrefix();

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Padding(
        padding: const EdgeInsets.only(left: Space.md, right: Space.sm),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('🇵🇰', style: TextStyle(fontSize: 18)),
            const SizedBox(width: 6),
            AppText('+92',
                weight: AppFontWeight.semibold, color: context.care.text),
            const SizedBox(width: 4),
            Container(width: 1, height: 22, color: context.care.border),
          ],
        ),
      ),
    );
  }
}

class _ResendRow extends StatelessWidget {
  const _ResendRow(
      {required this.seconds, required this.onResend, required this.t});
  final int seconds;
  final VoidCallback onResend;
  final Translate t;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Flexible(
          child: AppText(t('shared.login.didntGet'),
              variant: TypeVariant.small, color: c.textMuted, maxLines: 1),
        ),
        const SizedBox(width: Space.sm),
        if (seconds > 0)
          Flexible(
            child: AppText(
              t('shared.login.resendIn',
                  {'time': '0:${seconds.toString().padLeft(2, '0')}'}),
              variant: TypeVariant.small,
              weight: AppFontWeight.semibold,
              color: c.textMuted,
              maxLines: 1,
            ),
          )
        else
          Flexible(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onResend,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: Space.sm),
                child: AppText(t('shared.login.resend'),
                    variant: TypeVariant.small,
                    weight: AppFontWeight.bold,
                    color: c.primaryText,
                    maxLines: 1),
              ),
            ),
          ),
      ],
    );
  }
}
