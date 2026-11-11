/// Minimal Pakistan mobile-number handling (ported intent of RN `lib/phone.ts`).
///
/// Accepts local forms (`03001234567`, `3001234567`, `+923001234567`) and
/// normalises to E.164 `+923XXXXXXXXX`. A valid PK mobile is 10 digits starting
/// with 3 after the country code.
class PkPhone {
  const PkPhone._();

  static String _digits(String s) => s.replaceAll(RegExp(r'\D'), '');

  /// Returns the E.164 number, or null if it isn't a valid PK mobile.
  static String? toE164(String input) {
    var d = _digits(input);
    if (d.startsWith('92')) d = d.substring(2);
    if (d.startsWith('0')) d = d.substring(1);
    if (d.length == 10 && d.startsWith('3')) return '+92$d';
    return null;
  }

  static bool isValid(String input) => toE164(input) != null;

  /// Pretty national format: `0300 1234567`.
  static String format(String e164) {
    final d = _digits(e164);
    final local = d.startsWith('92') ? d.substring(2) : d;
    if (local.length != 10) return e164;
    return '0${local.substring(0, 3)} ${local.substring(3)}';
  }
}
