import 'package:flutter/material.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../shared/widgets/content_width.dart';
import '../../../shared/widgets/hero_band.dart';

/// Shared layout for the auth screens: a tall teal [HeroBand] scaled to the
/// screen, the form top-anchored in a sheet below it, and a pinned footer CTA
/// in the thumb zone. Content is centered in a phone-width column on larger
/// screens.
class AuthScaffold extends StatelessWidget {
  const AuthScaffold({
    super.key,
    required this.hero,
    required this.body,
    this.footer,
    this.heroFraction = 0.32,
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
        ? 120.0
        : (screenH * heroFraction).clamp(180.0, 320.0);

    return Scaffold(
      backgroundColor: c.bg,
      resizeToAvoidBottomInset: true,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HeroBand(
            minHeight: bannerH,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: kMaxContentWidth),
                child: SizedBox(width: double.infinity, child: hero),
              ),
            ),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, cons) => SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: cons.maxHeight),
                  // The auth screens have no ambient Material; a transparent
                  // Material over the whole form body provides one for any
                  // material widgets, without changing visuals.
                  child: Material(
                    type: MaterialType.transparency,
                    child: ContentWidth(
                      alignment: Alignment.topCenter,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(
                            Space.lg, Space.xl, Space.lg, Space.lg),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [body],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (footer != null)
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                    Space.lg, 0, Space.lg, Space.md),
                child: ContentWidth(child: footer!),
              ),
            ),
        ],
      ),
    );
  }
}
