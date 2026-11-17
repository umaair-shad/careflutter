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
class AppAutocompleteField extends StatelessWidget {
  const AppAutocompleteField({
    super.key,
    this.label,
    this.hint,
    this.controller,
    this.suggestions = const [],
    this.prefix,
    this.keyboardType,
    this.inputFormatters,
    this.textInputAction = TextInputAction.next,
    this.maxLines = 1,
  });

  final String? label;
  final String? hint;
  final TextEditingController? controller;
  final List<String> suggestions;
  final Widget? prefix;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final TextInputAction textInputAction;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (label != null) ...[
          AppText(label!,
              variant: TypeVariant.small,
              weight: AppFontWeight.semibold,
              color: c.textMuted),
          const SizedBox(height: Space.xs),
        ],
        RawAutocomplete<String>(
          textEditingController: controller,
          optionsBuilder: (value) {
            final query = value.text.trim().toLowerCase();
            if (query.isEmpty) return const Iterable<String>.empty();
            return suggestions.where((s) => s.toLowerCase().contains(query));
          },
          onSelected: (selection) {
            controller?.value = TextEditingValue(
              text: selection,
              selection: TextSelection.collapsed(offset: selection.length),
            );
          },
          fieldViewBuilder:
              (context, fieldController, focusNode, onFieldSubmitted) => TextField(
            controller: fieldController,
            focusNode: focusNode,
            keyboardType: keyboardType,
            inputFormatters: inputFormatters,
            textInputAction: textInputAction,
            onSubmitted: (_) => onFieldSubmitted(),
            maxLines: maxLines,
            style: TextStyle(
                fontFamily: kFontFamily, fontSize: 16, color: c.text),
            decoration: InputDecoration(
              hintText: hint,
              prefixIcon: prefix,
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
