import 'package:flutter_test/flutter_test.dart';
import 'package:caresaath/core/theme/spacing.dart';
import 'package:caresaath/core/theme/typography.dart';

void main() {
  test('spacing scale matches the RN 4-pt scale', () {
    expect(Space.xs, 4);
    expect(Space.sm, 8);
    expect(Space.md, 12);
    expect(Space.lg, 16);
    expect(Space.xl, 20);
    expect(Space.xxl, 24);
    expect(Space.xxxl, 32);
  });

  test('radius scale matches RN', () {
    expect(Radii.sm, 8);
    expect(Radii.md, 12);
    expect(Radii.lg, 16);
    expect(Radii.xl, 24);
    expect(Radii.pill, 999);
  });

  test('touch and button heights meet the 48dp minimum', () {
    // Deliberate divergence from the RN theme: buttons moved from 46 to 48 so
    // every tappable control clears the Android 48dp / iOS 44pt minimum.
    expect(kTouch, 48);
    expect(kButtonHeight, 48);
  });

  test('type scale (size/line) matches RN theme/index.ts', () {
    expect(TypeScale.of(TypeVariant.caption), (size: 12.0, line: 16.0));
    expect(TypeScale.of(TypeVariant.small), (size: 14.0, line: 20.0));
    expect(TypeScale.of(TypeVariant.body), (size: 16.0, line: 24.0));
    expect(TypeScale.of(TypeVariant.lead), (size: 18.0, line: 26.0));
    expect(TypeScale.of(TypeVariant.title), (size: 20.0, line: 28.0));
    expect(TypeScale.of(TypeVariant.h2), (size: 24.0, line: 32.0));
    expect(TypeScale.of(TypeVariant.h1), (size: 30.0, line: 38.0));
    expect(TypeScale.of(TypeVariant.display), (size: 36.0, line: 42.0));
  });
}
