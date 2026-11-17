import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/spacing.dart';
import '../../core/theme/typography.dart';

/// The single search field used by every list/inbox screen.
///
/// Adds the two things the generic [TextField] wrappers were missing: a clear
/// button (so filtering can be undone in one tap) and stable search styling /
/// semantics. Placement is owned by [AppScreen] + the caller's `SizedBox`,
/// so every screen gets the same 16px top offset and 12px gap below.
class AppSearchField extends StatefulWidget {
  const AppSearchField({
    super.key,
    required this.controller,
    required this.hint,
    this.onChanged,
    this.onSubmitted,
    this.onClear,
    this.autofocus = false,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onClear;
  final bool autofocus;

  @override
  State<AppSearchField> createState() => _AppSearchFieldState();
}

class _AppSearchFieldState extends State<AppSearchField> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_rebuild);
  }

  @override
  void didUpdateWidget(AppSearchField old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_rebuild);
      widget.controller.addListener(_rebuild);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_rebuild);
    super.dispose();
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Semantics(
      label: widget.hint,
      textField: true,
      child: TextField(
        controller: widget.controller,
        autofocus: widget.autofocus,
        textInputAction: TextInputAction.search,
        onChanged: widget.onChanged,
        onSubmitted: widget.onSubmitted,
        style: TextStyle(
            fontFamily: kFontFamily, fontSize: 15, color: c.text),
        decoration: InputDecoration(
          hintText: widget.hint,
          isDense: true,
          prefixIcon: Padding(
            padding: const EdgeInsets.only(left: Space.sm, right: Space.xs),
            child: Icon(LucideIcons.search, size: 20, color: c.textMuted),
          ),
          suffixIcon: widget.controller.text.isEmpty
              ? null
              : IconButton(
                  icon: Icon(Icons.close, size: 18, color: c.textMuted),
                  tooltip: 'Clear',
                  onPressed: () {
                    widget.controller.clear();
                    widget.onClear?.call();
                    widget.onChanged?.call('');
                  },
                ),
        ),
      ),
    );
  }
}
