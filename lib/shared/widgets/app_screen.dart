import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/spacing.dart';
import '../../core/theme/typography.dart';
import 'app_text.dart';

/// Screen scaffold, ported from RN `screen.tsx`: safe area, optional header,
/// and an optionally scrolling body on the app background.
class AppScreen extends StatelessWidget {
  const AppScreen({
    super.key,
    required this.child,
    this.title,
    this.showBack = false,
    this.onBack,
    this.trailing,
    this.scroll = true,
    this.padding = const EdgeInsets.all(Space.lg),
  });

  final Widget child;
  final String? title;
  final bool showBack;
  final VoidCallback? onBack;
  final Widget? trailing;
  final bool scroll;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final hasHeader = title != null || showBack || trailing != null;

    final body = Padding(padding: padding, child: child);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: c.isDark ? kLightStatusBar : kDarkStatusBar,
      child: Scaffold(
        backgroundColor: c.bg,
        appBar: hasHeader
            ? AppBar(
                automaticallyImplyLeading: showBack,
                leading: showBack && onBack != null
                    ? BackButton(onPressed: onBack)
                    : null,
                systemOverlayStyle: c.isDark ? kLightStatusBar : kDarkStatusBar,
                title: title != null
                    ? AppText(title!,
                        variant: TypeVariant.title, weight: AppFontWeight.bold)
                    : null,
                actions: trailing != null ? [trailing!] : null,
              )
            : null,
        body: SafeArea(
          child: scroll ? SingleChildScrollView(child: body) : body,
        ),
      ),
    );
  }
}
