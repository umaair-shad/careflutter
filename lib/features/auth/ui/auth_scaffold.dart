import 'package:flutter/material.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../shared/widgets/content_width.dart';
import '../../../shared/widgets/hero_band.dart';

/// Shared layout for the auth screens: a tall teal [HeroBand] scaled to the
/// screen, the form top-anchored in a sheet below it, and a footer CTA
/// in the thumb zone.
///
/// When the keyboard opens, the entire layout (hero + form + footer) scrolls
/// gracefully together instead of pinning the footer over the keyboard and
/// squishing/hiding the form inputs.
class AuthScaffold extends StatelessWidget {
  const AuthScaffold({
    super.key,
    required this.hero,
    required this.body,
    this.footer,
    this.heroFraction = 0.22,
  });

  final Widget hero;
  final Widget body;
  final Widget? footer;

  /// Banner height as a fraction of the screen height (bounded to a sensible
  /// min/max), so the banner reads well on tall and short screens alike.
  final double heroFraction;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final screenH = MediaQuery.sizeOf(context).height;
    final keyboardH = MediaQuery.viewInsetsOf(context).bottom;
    final hasKeyboard = keyboardH > 0;
    final bannerH = hasKeyboard
        ? 100.0
        : (screenH * heroFraction).clamp(140.0, 200.0);

    return Scaffold(
      backgroundColor: c.bg,
      resizeToAvoidBottomInset: true,
      body: GestureDetector(
        onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
        behavior: HitTestBehavior.translucent,
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              keyboardDismissBehavior:
                  ScrollViewKeyboardDismissBehavior.onDrag,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight,
                ),
                child: IntrinsicHeight(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      HeroBand(
                        minHeight: bannerH,
                        child: Center(
                          child: ConstrainedBox(
                            constraints:
                                const BoxConstraints(maxWidth: kMaxContentWidth),
                            child: SizedBox(
                              width: double.infinity,
                              child: hero,
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          Space.lg,
                          Space.md,
                          Space.lg,
                          Space.xl,
                        ),
                        child: ContentWidth(
                          alignment: Alignment.topCenter,
                          child: Material(
                            type: MaterialType.transparency,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                body,
                                if (footer != null) ...[
                                  const SizedBox(height: Space.lg),
                                  footer!,
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
