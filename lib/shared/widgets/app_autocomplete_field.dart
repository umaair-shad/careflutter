import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/spacing.dart';
import '../../core/theme/typography.dart';
import 'app_text.dart';

/// Flutter equivalent of the web app's `<input list="...">` template.
///
/// Suggestions are opt-in hints only: nothing is ever written into the form
/// unless the doctor explicitly picks an option or types it themselves.
class AppAutocompleteField extends StatefulWidget {
  const AppAutocompleteField({
    super.key,
    this.label,
    this.hint,
    this.controller,
    this.suggestions = const [],
    this.prefix,
    this.keyboardType,
    this.inputFormatters,
    this.textInputAction,
    this.maxLines = 1,
    this.minLines,
  });

  final String? label;
  final String? hint;
  final TextEditingController? controller;
  final List<String> suggestions;
  final Widget? prefix;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final TextInputAction? textInputAction;
  final int maxLines;
  final int? minLines;

  @override
  State<AppAutocompleteField> createState() => _AppAutocompleteFieldState();
}

class _AppAutocompleteFieldState extends State<AppAutocompleteField> {
  /// RawAutocomplete asserts that focusNode and textEditingController are
  /// either both null or both provided. Callers pass a controller so their
  /// medicine fields can be read on submit — so we must supply a focus node.
  final _focusNode = FocusNode();

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.label != null) ...[
          AppText(widget.label!,
              variant: TypeVariant.small,
              weight: AppFontWeight.semibold,
              color: c.textMuted),
          const SizedBox(height: Space.xs),
        ],
        RawAutocomplete<String>(
          // Both must be null or both non-null (RawAutocomplete assertion).
          focusNode: widget.controller != null ? _focusNode : null,
          textEditingController: widget.controller,
          optionsBuilder: (value) {
            final query = value.text.trim().toLowerCase();
            if (query.isEmpty) return const Iterable<String>.empty();
            return widget.suggestions
                .where((s) => s.toLowerCase().contains(query));
          },
          onSelected: (selection) {
            widget.controller?.value = TextEditingValue(
              text: selection,
              selection: TextSelection.collapsed(offset: selection.length),
            );
          },
          fieldViewBuilder:
              (context, fieldController, focusNode, onFieldSubmitted) => TextField(
            controller: fieldController,
            focusNode: focusNode,
            keyboardType: widget.keyboardType,
            inputFormatters: widget.inputFormatters,
            textInputAction: widget.textInputAction ??
                (widget.maxLines > 1
                    ? TextInputAction.newline
                    : TextInputAction.next),
            onSubmitted: (_) => onFieldSubmitted(),
            maxLines: widget.maxLines,
            minLines: widget.minLines,
            style: TextStyle(
                fontFamily: kFontFamily, fontSize: 16, color: c.text),
            decoration: InputDecoration(
              hintText: widget.hint,
              prefixIcon: widget.prefix,
            ),
          ),
          optionsViewBuilder: (context, onSelected, options) => LayoutBuilder(
            builder: (context, constraints) => Align(
              alignment: Alignment.topLeft,
              child: Material(
                elevation: 4,
                color: c.surface,
                borderRadius: BorderRadius.circular(Radii.md),
                child: SizedBox(
                  width: constraints.maxWidth,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 220),
                    child: ListView.separated(
                      padding: const EdgeInsets.symmetric(vertical: Space.xs),
                      shrinkWrap: true,
                      itemCount: options.length,
                      separatorBuilder: (_, _) =>
                          Divider(height: 1, color: c.border),
                      itemBuilder: (_, index) {
                        final option = options.elementAt(index);
                        return ListTile(
                          dense: true,
                          title: AppText(option,
                              variant: TypeVariant.small, color: c.text),
                          onTap: () => onSelected(option),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
