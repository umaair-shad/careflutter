import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../app/router.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/settings_controller.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/care_colors.dart';
import '../../../core/theme/shadows.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/hero_band.dart';
import '../../../shared/widgets/logo.dart';

class _Slide {
  const _Slide(this.key, this.icon, this.chipKey);
  final String key;
  final IconData icon;
  final String chipKey;
}

/// First-launch intro: three promises that matter to a family. Ported from RN
/// `IntroScreen` (swipe or Next; Skip any time).
class IntroScreen extends ConsumerStatefulWidget {
  const IntroScreen({super.key});

  @override
  ConsumerState<IntroScreen> createState() => _IntroScreenState();
}

class _IntroScreenState extends ConsumerState<IntroScreen> {
  final _controller = PageController();
  int _index = 0;

  static const _slides = [
    _Slide('verified', Icons.verified_user_rounded, 'chipVerified'),
    _Slide('track', Icons.navigation_rounded, 'chipOnTheWay'),
    _Slide('safety', Icons.emergency_rounded, 'chipSos'),
  ];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    final sp = ref.read(sharedPreferencesProvider);
    await sp.setBool(introSeenKey, true);
    if (mounted) context.go('/login');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final last = _index == _slides.length - 1;

    return Scaffold(
      backgroundColor: c.bg,
      body: Column(
        children: [
          Expanded(
            flex: 11,
            child: HeroBand(
              child: Column(
                children: [
                  Row(
                    children: [
                      const LogoMark(size: 36, variant: LogoVariant.onDark),
                      const Spacer(),
                      if (!last)
                        TextButton(
                          onPressed: _finish,
                          child: AppText(t('mobile.intro.skip'),
                              weight: AppFontWeight.semibold,
                              color: CareColors.brandFixed(100)),
                        ),
                    ],
                  ),
                  Expanded(
                    child: PageView.builder(
                      controller: _controller,
                      itemCount: _slides.length,
                      onPageChanged: (i) => setState(() => _index = i),
                      itemBuilder: (_, i) => _SlideArt(
                        icon: _slides[i].icon,
                        chip: t('mobile.intro.${_slides[i].chipKey}'),
                        danger: _slides[i].key == 'safety',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            flex: 9,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                  Space.xl, Space.xxl, Space.xl, Space.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AppText(
                            t('customerA.login.features.${_slides[_index].key}.title'),
                            variant: TypeVariant.h1,
                            weight: AppFontWeight.extrabold,
                          ),
                          const SizedBox(height: Space.md),
                          AppText(
                            t('customerA.login.features.${_slides[_index].key}.text'),
                            variant: TypeVariant.lead,
                            color: c.textMuted,
                          ),
                        ],
                      ),
                    ),
                  ),
                  Row(
                    children: List.generate(_slides.length, (i) {
                      final on = i == _index;
                      final done = i < _index;
                      return Container(
                        margin: const EdgeInsets.only(right: Space.sm),
                        width: on ? 40 : 18,
                        height: 6,
                        decoration: BoxDecoration(
                          color: on
                              ? c.brand(700)
                              : done
                                  ? c.brand(300)
                                  : c.ink(200),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: Space.lg),
                  AppButton(
                    label: last ? t('mobile.intro.start') : t('mobile.intro.next'),
                    block: true,
                    onPressed: () {
                      if (last) {
                        _finish();
                      } else {
                        _controller.nextPage(
                          duration: const Duration(milliseconds: 320),
                          curve: Curves.easeOutCubic,
                        );
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SlideArt extends StatelessWidget {
  const _SlideArt({required this.icon, required this.chip, required this.danger});
  final IconData icon;
  final String chip;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SizedBox(
        width: 240,
        height: 240,
        child: Stack(
          alignment: Alignment.center,
          children: [
            for (final r in [118.0, 88.0, 60.0])
              Container(
                width: r * 2,
                height: r * 2,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withOpacity(r == 60.0 ? 0.10 : 0.06),
                ),
              ),
            Container(
              width: 112,
              height: 112,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                boxShadow: Shadows.pop(dark: false),
              ),
              child: Icon(icon, size: 52, color: CareColors.brandFixed(800)),
            ),
            Positioned(
              bottom: 22,
              left: 0,
              child: Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: Space.md, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(Radii.pill),
                  boxShadow: Shadows.pop(dark: false),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      danger ? Icons.emergency_rounded : Icons.check_circle_rounded,
                      size: 16,
                      color: danger
                          ? const Color(0xFFDC2626)
                          : CareColors.brandFixed(700),
                    ),
                    const SizedBox(width: 6),
                    AppText(chip,
                        variant: TypeVariant.small,
                        weight: AppFontWeight.bold,
                        color: CareColors.inkFixed(800),
                        maxLines: 1),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
