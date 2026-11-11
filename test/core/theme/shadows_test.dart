import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:caresaath/core/theme/shadows.dart';

void main() {
  test('card shadow matches RN (blur 6, offset 0,2)', () {
    final s = Shadows.card(dark: false).single;
    expect(s.blurRadius, 6);
    expect(s.offset, const Offset(0, 2));
  });

  test('pop shadow matches RN (blur 18, offset 0,8)', () {
    final s = Shadows.pop(dark: false).single;
    expect(s.blurRadius, 18);
    expect(s.offset, const Offset(0, 8));
  });

  test('dark shadows use black', () {
    // color base is black in dark mode
    expect(Shadows.card(dark: true).single.color.red, 0);
    expect(Shadows.card(dark: true).single.color.green, 0);
    expect(Shadows.card(dark: true).single.color.blue, 0);
  });
}
