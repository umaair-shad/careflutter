import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../core/i18n/settings_controller.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/motion/entrance.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/content_width.dart';
import '../../../shared/widgets/logo.dart';

/// 3-slide introduction to CareSaath with rich sculpted feature cards and
/// gentle breathing animations. No cluttered toggles in header.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen>
    with SingleTickerProviderStateMixin {
  final PageController _pageController = PageController();
  int _currentIndex = 0;
  late final AnimationController _pulseController;

  static const _slides = [
    _SlideContent(
      titleEn: 'Verified Healthcare\nat Your Doorstep',
      titleUr: 'گھر پر تصدیق شدہ\nطبی دیکھ بھال',
      descEn:
          'Compassionate clinical care by background-verified nurses, certified physiotherapists, and trained attendants.',
      descUr:
          'پی این سی سے تصدیق شدہ نرسز، ماہر فزیو تھراپسٹس اور تربیت یافتہ اٹینڈنٹس اب آپ کے گھر پر۔',
      heroIcon: LucideIcons.stethoscope,
      chip1Icon: LucideIcons.shieldCheck,
      chip1LabelEn: 'PNC Verified',
      chip1LabelUr: 'پی این سی تصدیق شدہ',
      chip2Icon: LucideIcons.star,
      chip2LabelEn: '5 Star Rated',
      chip2LabelUr: '5 سٹار ریٹنگ',
      feature1Icon: LucideIcons.userCheck,
      feature1TitleEn: '100% Background-Checked Staff',
      feature1TitleUr: 'مکمل تصدیق شدہ طبی عملہ',
      feature1DescEn: 'Police and licence verification on every caregiver.',
      feature1DescUr: 'ہر کیئر گیور کی نادرا، پولیس اور لائسنس تصدیق۔',
      feature2Icon: LucideIcons.activity,
      feature2TitleEn: 'Hospital-Grade Home Care',
      feature2TitleUr: 'ہسپتال کے معیار کی نگہداشت',
      feature2DescEn: 'Injections, wound dressing, vitals, post-op recovery.',
      feature2DescUr: 'انجیکشن، ڈریسنگ، وائٹلز اور آپریشن کے بعد دیکھ بھال۔',
      isTeal: true,
    ),
    _SlideContent(
      titleEn: 'Live GPS Tracking\n& Real-Time ETA',
      titleUr: 'لائیو جی پی ایس ٹریکنگ\nاور لمحہ بہ لمحہ آگاہی',
      descEn:
          'Watch your caregiver arrive in real time, view step-by-step visit progress, and chat or call securely in-app.',
      descUr:
          'کیئر گیور کی روانگی سے لے کر آمد تک لائیو ٹریک کریں اور ایپ میں محفوظ چیٹ اور کال کریں۔',
      heroIcon: LucideIcons.navigation,
      chip1Icon: LucideIcons.mapPin,
      chip1LabelEn: 'Live ETA ~12m',
      chip1LabelUr: 'آمد ~12 منٹ',
      chip2Icon: LucideIcons.messageCircle,
      chip2LabelEn: 'Secure In-App Chat',
      chip2LabelUr: 'محفوظ چیٹ',
      feature1Icon: LucideIcons.radar,
      feature1TitleEn: 'Live Caregiver Arrival',
      feature1TitleUr: 'روانگی اور آمد کی لائیو خبر',
      feature1DescEn: 'Accurate navigation and instant notification alerts.',
      feature1DescUr: 'نقشے پر درست لوکیشن اور فوری الرٹس۔',
      feature2Icon: LucideIcons.phoneCall,
      feature2TitleEn: 'Encrypted Chat & Calls',
      feature2TitleUr: 'محفوظ آڈیو کالز اور چیٹ',
      feature2DescEn: 'Connect directly without sharing your private number.',
      feature2DescUr: 'ذاتی نمبر شیئر کیے بغیر محفوظ رابطہ۔',
      isTeal: false,
    ),
    _SlideContent(
      titleEn: 'Safe & Transparent\nWith Upfront Pricing',
      titleUr: 'محفوظ اور شفاف سروس\nطے شدہ مناسب فیس',
      descEn:
          'No surprise charges. Pay after the visit with cash or digital payment, backed by 24/7 dedicated support.',
      descUr:
          'بغیر کسی اضافی چارجز کے طے شدہ فیس۔ وزٹ کے بعد کیش یا آن لائن ادائیگی۔',
      heroIcon: LucideIcons.heartHandshake,
      chip1Icon: LucideIcons.wallet,
      chip1LabelEn: 'Cash on Visit',
      chip1LabelUr: 'وزٹ پر کیش ادائیگی',
      chip2Icon: LucideIcons.lifeBuoy,
      chip2LabelEn: '24/7 SOS Support',
      chip2LabelUr: '24 گھنٹے مدد',
      feature1Icon: LucideIcons.badgePercent,
      feature1TitleEn: 'Transparent Fixed Pricing',
      feature1TitleUr: 'طے شدہ فکسڈ ریٹس',
      feature1DescEn: 'Know the exact cost before you confirm the booking.',
      feature1DescUr: 'بکنگ سے پہلے ہی وزٹ کی حتمی فیس جانیں۔',
      feature2Icon: LucideIcons.shieldAlert,
      feature2TitleEn: 'Emergency SOS & Helpline',
      feature2TitleUr: 'ایمرجنسی ایس او ایس سپورٹ',
      feature2DescEn: 'Instant one-tap medical emergency coordination.',
      feature2DescUr: 'ایمرجنسی کی صورت میں 1122 اور سپورٹ سے فوری رابطہ۔',
      isTeal: true,
    ),
  ];

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    )..repeat(reverse: true);
  }

  void _finish() {
    ref
        .read(sharedPreferencesProvider)
        .setBool('caresaath.app.seenOnboard', true);
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/welcome');
    }
  }

  void _next() {
    if (_currentIndex < _slides.length - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeInOutCubic,
      );
    } else {
      _finish();
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final locale = ref.watch(settingsProvider.select((s) => s.locale));
    final isUrdu = locale == AppLocale.ur;

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: Column(
          children: [
            // Clean Minimal Header: Logo on Left, Skip on Right (No clutter)
            Padding(
              padding: const EdgeInsets.symmetric(
                  horizontal: Space.xl, vertical: Space.md),
              child: Row(
                children: [
                  const LogoMark(size: 38),
                  const SizedBox(width: Space.sm + 2),
                  const Wordmark(size: 20),
                  const Spacer(),
                  TextButton(
                    onPressed: _finish,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                          horizontal: Space.md, vertical: Space.xs),
                    ),
                    child: AppText(
                      isUrdu ? 'چھوڑیں' : 'Skip',
                      variant: TypeVariant.small,
                      weight: AppFontWeight.bold,
                      color: c.textMuted,
                    ),
                  ),
                ],
              ),
            ),

            // Carousel Pages
            Expanded(
              child: PageView.builder(
                controller: _pageController,
                itemCount: _slides.length,
                onPageChanged: (i) => setState(() => _currentIndex = i),
                itemBuilder: (ctx, i) {
                  return _SlideView(
                    data: _slides[i],
                    isUrdu: isUrdu,
                    pulseAnimation: _pulseController,
                  );
                },
              ),
            ),

            // Bottom CTA row: 3-dot animated indicators + Action Button
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  Space.xl, Space.xs, Space.xl, Space.lg),
              child: ContentWidth(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Animated Dot Indicators
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(_slides.length, (i) {
                        final active = i == _currentIndex;
                        return AnimatedContainer(
                          duration: const Duration(milliseconds: 260),
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          width: active ? 32 : 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: active ? c.brand(700) : c.borderStrong,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        );
                      }),
                    ),
                    const SizedBox(height: Space.lg),
                    // Action button
                    AppButton(
                      label: _currentIndex == _slides.length - 1
                          ? (isUrdu ? 'شروع کریں' : 'Get Started')
                          : (isUrdu ? 'اگلا' : 'Continue'),
                      icon: _currentIndex == _slides.length - 1
                          ? LucideIcons.sparkles
                          : (isUrdu ? LucideIcons.arrowLeft : LucideIcons.arrowRight),
                      block: true,
                      onPressed: _next,
                    ),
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

class _SlideContent {
  const _SlideContent({
    required this.titleEn,
    required this.titleUr,
    required this.descEn,
    required this.descUr,
    required this.heroIcon,
    required this.chip1Icon,
    required this.chip1LabelEn,
    required this.chip1LabelUr,
    required this.chip2Icon,
    required this.chip2LabelEn,
    required this.chip2LabelUr,
    required this.feature1Icon,
    required this.feature1TitleEn,
    required this.feature1TitleUr,
    required this.feature1DescEn,
    required this.feature1DescUr,
    required this.feature2Icon,
    required this.feature2TitleEn,
    required this.feature2TitleUr,
    required this.feature2DescEn,
    required this.feature2DescUr,
    required this.isTeal,
  });

  final String titleEn;
  final String titleUr;
  final String descEn;
  final String descUr;
  final IconData heroIcon;
  final IconData chip1Icon;
  final String chip1LabelEn;
  final String chip1LabelUr;
  final IconData chip2Icon;
  final String chip2LabelEn;
  final String chip2LabelUr;
  final IconData feature1Icon;
  final String feature1TitleEn;
  final String feature1TitleUr;
  final String feature1DescEn;
  final String feature1DescUr;
  final IconData feature2Icon;
  final String feature2TitleEn;
  final String feature2TitleUr;
  final String feature2DescEn;
  final String feature2DescUr;
  final bool isTeal;
}

class _SlideView extends StatelessWidget {
  const _SlideView({
    required this.data,
    required this.isUrdu,
    required this.pulseAnimation,
  });

  final _SlideContent data;
  final bool isUrdu;
  final Animation<double> pulseAnimation;

  @override
  Widget build(BuildContext context) {
    final c = context.care;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: Space.xl),
      child: ContentWidth(
        child: Column(
          children: [
            const SizedBox(height: Space.sm),
            // Hero Visual with Floating Chips & Gentle Breathing Animation
            AnimatedBuilder(
              animation: pulseAnimation,
              builder: (ctx, child) {
                final floatOffset = math.sin(pulseAnimation.value * math.pi) * 6;
                return Transform.translate(
                  offset: Offset(0, floatOffset),
                  child: child,
                );
              },
              child: SizedBox(
                height: 170,
                child: Stack(
                  alignment: Alignment.center,
                  clipBehavior: Clip.none,
                  children: [
                    // Concentric soft glow rings
                    Container(
                      width: 140,
                      height: 140,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: (data.isTeal ? c.brand(500) : c.accent(400))
                            .withValues(alpha: 0.10),
                      ),
                    ),
                    Container(
                      width: 108,
                      height: 108,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: (data.isTeal ? c.brand(500) : c.accent(400))
                            .withValues(alpha: 0.18),
                      ),
                    ),
                    // Main Squircle Icon
                    Container(
                      width: 76,
                      height: 76,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: data.isTeal
                              ? [c.brand(600), c.primary]
                              : [c.accent(400), c.accent(600)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(24),
                        boxShadow: [
                          BoxShadow(
                            color: (data.isTeal ? c.primary : c.accent(500))
                                .withValues(alpha: 0.35),
                            blurRadius: 18,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: Icon(data.heroIcon, size: 36, color: Colors.white),
                    ),
                    // Floating Badge Chip 1 (Top-Right)
                    Positioned(
                      top: 14,
                      right: 18,
                      child: _FloatingPill(
                        icon: data.chip1Icon,
                        label: isUrdu ? data.chip1LabelUr : data.chip1LabelEn,
                        color: data.isTeal ? c.brand(700) : c.accent(600),
                        bg: data.isTeal ? c.brand(50) : c.accent(50),
                      ),
                    ),
                    // Floating Badge Chip 2 (Bottom-Left)
                    Positioned(
                      bottom: 14,
                      left: 18,
                      child: _FloatingPill(
                        icon: data.chip2Icon,
                        label: isUrdu ? data.chip2LabelUr : data.chip2LabelEn,
                        color: c.brand(700),
                        bg: c.surface,
                        hasBorder: true,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: Space.md),

            // Title
            AppText(
              isUrdu ? data.titleUr : data.titleEn,
              variant: TypeVariant.h1,
              weight: AppFontWeight.extrabold,
              align: TextAlign.center,
              color: c.text,
            ),
            const SizedBox(height: Space.xs + 2),

            // Description
            AppText(
              isUrdu ? data.descUr : data.descEn,
              variant: TypeVariant.body,
              color: c.textMuted,
              align: TextAlign.center,
              maxLines: 3,
            ),
            const SizedBox(height: Space.lg),

            // Sculpted Feature Cards (Crafted like Home & Role cards)
            ...staggered([
              _FeatureCard(
                icon: data.feature1Icon,
                title: isUrdu ? data.feature1TitleUr : data.feature1TitleEn,
                desc: isUrdu ? data.feature1DescUr : data.feature1DescEn,
                tint: data.isTeal ? c.brand(700) : c.accent(600),
                tintBg: data.isTeal ? c.brand(50) : c.accent(50),
              ),
              const SizedBox(height: Space.sm),
              _FeatureCard(
                icon: data.feature2Icon,
                title: isUrdu ? data.feature2TitleUr : data.feature2TitleEn,
                desc: isUrdu ? data.feature2DescUr : data.feature2DescEn,
                tint: c.brand(700),
                tintBg: c.brand(50),
              ),
            ], start: const Duration(milliseconds: 100)),
          ],
        ),
      ),
    );
  }
}

/// Floating Pill around the hero visual (e.g. "PNC Verified", "Live ETA ~12m")
class _FloatingPill extends StatelessWidget {
  const _FloatingPill({
    required this.icon,
    required this.label,
    required this.color,
    required this.bg,
    this.hasBorder = false,
  });

  final IconData icon;
  final String label;
  final Color color;
  final Color bg;
  final bool hasBorder;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(Radii.pill),
        border: Border.all(
          color: hasBorder ? c.border : color.withValues(alpha: 0.25),
        ),
        boxShadow: [
          BoxShadow(
            color: c.shadow.withValues(alpha: 0.08),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 5),
          AppText(
            label,
            variant: TypeVariant.caption,
            weight: AppFontWeight.bold,
            color: c.isDark ? c.text : color,
          ),
        ],
      ),
    );
  }
}

/// A crafted feature card with squircle icon chip (matching Home & Select Role design)
class _FeatureCard extends StatelessWidget {
  const _FeatureCard({
    required this.icon,
    required this.title,
    required this.desc,
    required this.tint,
    required this.tintBg,
  });

  final IconData icon;
  final String title;
  final String desc;
  final Color tint;
  final Color tintBg;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.lg),
        border: Border.all(color: c.border),
        boxShadow: [
          BoxShadow(
            color: c.shadow.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: tintBg,
              borderRadius: BorderRadius.circular(Radii.md),
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: 22, color: tint),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                AppText(
                  title,
                  variant: TypeVariant.body,
                  weight: AppFontWeight.bold,
                  maxLines: 1,
                  color: c.text,
                ),
                const SizedBox(height: 2),
                AppText(
                  desc,
                  variant: TypeVariant.small,
                  color: c.textMuted,
                  maxLines: 2,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
