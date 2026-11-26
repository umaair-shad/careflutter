// String formatting helpers shared across models and UI widgets.

/// Title-cases a person's display name (e.g. `"sajid khan"` → `"Sajid Khan"`).
/// Preserves non-Latin scripts (such as Urdu) and collapses extra whitespace.
String capitalizeName(String input) {
  final trimmed = input.trim();
  if (trimmed.isEmpty) return '';
  return trimmed
      .split(RegExp(r'\s+'))
      .map((word) => word.isEmpty
          ? ''
          : '${word[0].toUpperCase()}${word.length > 1 ? word.substring(1).toLowerCase() : ''}')
      .join(' ');
}

/// Nullable variant of [capitalizeName].
String? capitalizeNameOrNull(String? input) {
  if (input == null) return null;
  final out = capitalizeName(input);
  return out.isEmpty ? null : out;
}
