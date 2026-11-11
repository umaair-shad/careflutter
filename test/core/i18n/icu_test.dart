import 'package:flutter_test/flutter_test.dart';
import 'package:caresaath/core/i18n/icu.dart';

void main() {
  group('formatIcu', () {
    test('substitutes a named argument', () {
      expect(formatIcu('Hi {name}', {'name': 'Sara'}), 'Hi Sara');
    });

    test('missing argument renders empty', () {
      expect(formatIcu('Hi {name}', {}), 'Hi ');
    });

    test('plural picks one/other with # substitution', () {
      const src = '{n, plural, one {# visit} other {# visits}}';
      expect(formatIcu(src, {'n': 1}), '1 visit');
      expect(formatIcu(src, {'n': 3}), '3 visits');
    });

    test('plural honors explicit =0', () {
      const src = '{n, plural, =0 {no visits} one {# visit} other {# visits}}';
      expect(formatIcu(src, {'n': 0}), 'no visits');
    });

    test('select picks the matching option, else other', () {
      const src = '{role, select, caregiver {Caregiver} other {Customer}}';
      expect(formatIcu(src, {'role': 'caregiver'}), 'Caregiver');
      expect(formatIcu(src, {'role': 'x'}), 'Customer');
    });
  });

  test('stripTags removes html-ish tags', () {
    expect(stripTags('a <b>b</b> <i>c</i>'), 'a b c');
  });

  test('splitRich splits bold runs and drops other tags', () {
    final parts = splitRich('Code <b>123456</b> sent');
    expect(parts.length, 3);
    expect(parts[0], (text: 'Code ', bold: false));
    expect(parts[1], (text: '123456', bold: true));
    expect(parts[2], (text: ' sent', bold: false));
  });
}
