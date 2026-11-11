import 'package:flutter_test/flutter_test.dart';
import 'package:caresaath/core/theme/shadows.dart';

void main() {
  test('card uses soft layered shadows', () {
    final s = Shadows.card(dark: false);
    expect(s.length, 2);
    expect(s.first.blurRadius, 10);
    // Soft: low opacity in light mode.
    expect(s.first.color.a, lessThan(0.1));
  });

  test('pop uses a wide gentle wash', () {
    final s = Shadows.pop(dark: false);
    expect(s.length, 2);
    expect(s.first.blurRadius, 28);
    expect(s.first.offset.dy, 12);
  });

  test('dark shadows use black', () {
    final s = Shadows.card(dark: true).first;
    expect(s.color.r, 0);
    expect(s.color.g, 0);
    expect(s.color.b, 0);
  });
}
