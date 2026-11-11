import 'package:flutter/material.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../shared/widgets/content_width.dart';
import '../../../shared/widgets/hero_band.dart';

/// Shared layout for the auth screens: a teal [HeroBand] on top, the form
/// vertically centered in the remaining space (so short forms don't leave the
/// bottom empty), and an optional pinned footer. Content is centered in a
/// phone-width column on larger screens.
class AuthScaffold extends StatelessWidget {
  const AuthScaffold({
    super.key,
    required this.hero,
    required this.body,
    this.footer,
  });

  final Widget hero;
  final Widget body;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Scaffold(
      backgroundColor: c.bg,
      resizeToAvoidBottomInset: true,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HeroBand(
            child: ContentWidth(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [hero],
              ),
            ),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, cons) => SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: cons.maxHeight),
                  child: ContentWidth(
                    alignment: Alignment.center,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                          Space.lg, Space.xl, Space.lg, Space.lg),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [body],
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
