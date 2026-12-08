import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/translate.dart';
import '../../../core/network/api_error.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/care_colors.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../core/util/phone.dart';
import '../../../shared/motion/entrance.dart';
import '../../../shared/motion/press_scale.dart';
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
  int _otpGeneration = 0;
  AppRole? _roleSel;

  /// Role picked in the form's radio group; falls back to the route's extra
  /// (when opened from Login) and finally to the customer default.
  AppRole get _role {
    final extra = GoRouterState.of(context).extra;
    final base = extra is AppRole ? extra : AppRole.customer;
    return _roleSel ?? base;
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    super.dispose();
  }

  bool _validate() {
    final t = ref.read(translateProvider);
    final name = _name.text.trim();
    final email = _email.text.trim();
    final e164 = PkPhone.toE164(_phone.text);
    setState(() {
      _nameError = name.isEmpty ? t('p4Auth.signup.nameRequired') : null;
      _emailError = email.isNotEmpty && !_emailRe.hasMatch(email)
          ? t('p4Auth.signup.invalidEmail')
          : null;
      _phoneError = e164 == null ? t('p4Auth.signup.invalidPhone') : null;
    });
    return _nameError == null && _emailError == null && _phoneError == null;
  }

  Future<void> _submit() async {
    if (!_validate()) return;
    if (!_agreed) {
      setState(() =>
          _error = ref.read(translateProvider)('p4Auth.signup.acceptTerms'));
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
        _otpGeneration++;
        _loading = false;
      });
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

    return AuthScaffold(
      hero: AuthHero(
        title: _otpStep
            ? t('shared.login.checkPhone')
            : t('mobile.login.createAccount'),
        subtitle: _otpStep
            ? (_e164 == null
                ? null
                : t('p4Auth.login.sentTo', {'phone': PkPhone.format(_e164!)}))
            : t('mobile.signup.description'),
        onBack: _otpStep
            ? () => setState(() => _otpStep = false)
            : (context.canPop() ? () => context.pop() : null),
      ),
      body: _otpStep ? _otpBody(t, c) : _formBody(t, c),
      footer: _otpStep ? _otpFooter(t, c) : _formFooter(t, c),
    );
  }

  Widget _formBody(Translate t, CareColors c) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: staggered([
        _FormCard(
          children: [
            _RoleSelector(
              label: t('p4Auth.signup.chooseRole'),
              customerLabel: t('p4Auth.signup.roleCustomer'),
              caregiverLabel: t('p4Auth.signup.roleCaregiver'),
              selected: _role,
              onChanged: (r) => setState(() => _roleSel = r),
            ),
            const SizedBox(height: Space.lg),
            AppTextField(
              label: t('p4Auth.signup.fullName'),
              hint: t('p4Auth.signup.fullNameHint'),
              controller: _name,
              autofocus: true,
              textInputAction: TextInputAction.next,
              onChanged: (_) => setState(() => _nameError = null),
              errorText: _nameError,
            ),
            const SizedBox(height: Space.lg),
            AppTextField(
              label: t('p4Auth.signup.emailOptional'),
              hint: t('p4Auth.signup.emailHint'),
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              onChanged: (_) => setState(() => _emailError = null),
              errorText: _emailError,
            ),
            const SizedBox(height: Space.lg),
            AppTextField(
              label: t('shared.login.stepPhone'),
              hint: '300 xxxxxxx',
              controller: _phone,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(11),
              ],
              onChanged: (_) => setState(() => _phoneError = null),
              errorText: _phoneError,
              prefix: const _FlagPrefix(),
            ),
            const SizedBox(height: Space.lg),
            _TermsCheck(
              agreePrefix: t('p4Auth.signup.agreePrefix'),
              termsWord: t('p4Legal.terms.word'),
              andWord: t('p4Legal.common.and'),
              privacyWord: t('p4Legal.privacy.word'),
              subtitleNote: t('p4Auth.terms.note'),
              value: _agreed,
              onChanged: (v) => setState(() {
                _agreed = v;
                if (v) _error = null;
              }),
              onTapTerms: () => context.push('/legal/terms'),
              onTapPrivacy: () => context.push('/legal/privacy'),
            ),
            if (_error != null) ...[
              const SizedBox(height: Space.sm),
              AppText(
                _error!,
                variant: TypeVariant.small,
                color: c.feedback('danger700'),
              ),
            ],
          ],
        ),
      ]),
    );
  }

  Widget _formFooter(Translate t, CareColors c) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppButton(
          label: t('shared.login.sendCode'),
          block: true,
          loading: _loading,
          onPressed: _submit,
        ),
        const SizedBox(height: Space.sm),
        TextButton(
          onPressed: () => context.go('/login', extra: _role),
          child: AppText(t('p4Auth.signup.haveAccount'),
              variant: TypeVariant.small,
              weight: AppFontWeight.semibold,
              color: c.primaryText),
        ),
      ],
    );
  }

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

/// The white form panel the signup fields sit in: a bordered surface with a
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

/// In-form role picker: two radio-style cards (Care Taker / Caregiver) so the
/// account is created with the role the user picks here.
class _RoleSelector extends StatelessWidget {
  const _RoleSelector({
    required this.label,
    required this.customerLabel,
    required this.caregiverLabel,
    required this.selected,
    required this.onChanged,
  });

  final String label;
  final String customerLabel;
  final String caregiverLabel;
  final AppRole selected;
  final ValueChanged<AppRole> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        AppText(label,
            variant: TypeVariant.small,
            weight: AppFontWeight.semibold,
            color: c.textMuted),
        const SizedBox(height: Space.sm),
        Row(
          children: [
            Expanded(
              child: _RoleOption(
                icon: LucideIcons.stethoscope,
                label: customerLabel,
                selected: selected == AppRole.customer,
                onTap: () => onChanged(AppRole.customer),
              ),
            ),
            const SizedBox(width: Space.sm),
            Expanded(
              child: _RoleOption(
                icon: LucideIcons.heartHandshake,
                label: caregiverLabel,
                selected: selected == AppRole.caregiver,
                onTap: () => onChanged(AppRole.caregiver),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// A single selectable role card with a trailing radio dot.
class _RoleOption extends StatelessWidget {
  const _RoleOption({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return PressScale(
      onTap: onTap,
      scale: 0.98,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: 12),
        decoration: BoxDecoration(
          color: selected ? c.brand(50) : c.surface,
          borderRadius: BorderRadius.circular(Radii.lg),
          border: Border.all(
            color: selected ? c.brand(400) : c.borderStrong,
            width: selected ? 2 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon,
                size: 17, color: selected ? c.brand(700) : c.textMuted),
            const SizedBox(width: Space.xs + 2),
            Expanded(
              child: AppText(
                label,
                variant: TypeVariant.small,
                weight: AppFontWeight.bold,
                color: selected ? c.brand(700) : c.text,
                maxLines: 1,
              ),
            ),
            const SizedBox(width: Space.xs),
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: selected ? c.brand(700) : c.surface,
                border: Border.all(
                  color: selected ? c.brand(700) : c.borderStrong,
                  width: selected ? 5 : 1.5,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The agree-to-terms checkbox. The "Terms" and "Privacy" words are tappable
/// and route to the legal pages; tapping the rest toggles the checkbox.
class _TermsCheck extends StatefulWidget {
  const _TermsCheck({
    required this.agreePrefix,
    required this.termsWord,
    required this.andWord,
    required this.privacyWord,
    required this.value,
    required this.onChanged,
    required this.onTapTerms,
    required this.onTapPrivacy,
    this.subtitleNote,
  });
  final String agreePrefix;
  final String termsWord;
  final String andWord;
  final String privacyWord;
  final bool value;
  final ValueChanged<bool> onChanged;
  final VoidCallback onTapTerms;
  final VoidCallback onTapPrivacy;
  final String? subtitleNote;

  @override
  State<_TermsCheck> createState() => _TermsCheckState();
}

class _TermsCheckState extends State<_TermsCheck> {
  late final TapGestureRecognizer _terms =
      TapGestureRecognizer()..onTap = widget.onTapTerms;
  late final TapGestureRecognizer _privacy =
      TapGestureRecognizer()..onTap = widget.onTapPrivacy;

  @override
  void dispose() {
    _terms.dispose();
    _privacy.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final base = TextStyle(
        color: c.textMuted, fontFamily: kFontFamily, fontSize: 13);
    final link = TextStyle(
        color: c.primaryText,
        fontWeight: FontWeight.w700,
        fontFamily: kFontFamily,
        fontSize: 13);
    return GestureDetector(
      onTap: () => widget.onChanged(!widget.value),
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
              color: widget.value ? c.brand(700) : c.surface,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                  color: widget.value ? c.brand(700) : c.borderStrong,
                  width: 1.5),
            ),
            child: widget.value
                ? Icon(LucideIcons.check,
                    size: 15, color: c.isDark ? c.brand(950) : Colors.white)
                : null,
          ),
          const SizedBox(width: Space.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Text.rich(TextSpan(children: [
                    TextSpan(text: widget.agreePrefix, style: base),
                    TextSpan(
                        text: widget.termsWord,
                        style: link,
                        recognizer: _terms),
                    TextSpan(text: ' ${widget.andWord} ', style: base),
                    TextSpan(
                        text: widget.privacyWord,
                        style: link,
                        recognizer: _privacy),
                  ])),
                ),
                if (widget.subtitleNote != null) ...[
                  const SizedBox(height: 3),
                  AppText(
                    widget.subtitleNote!,
                    variant: TypeVariant.caption,
                    color: c.textSubtle,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
