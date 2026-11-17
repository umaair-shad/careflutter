import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:caresaath/core/theme/care_colors.dart';

void main() {
  test('light semantic roles match colors.ts', () {
    final c = CareColors.light();
    expect(c.primary, const Color(0xFF135C54)); // brand700
    expect(c.bg, const Color(0xFFF7F9F8)); // ink25
    expect(c.surface, const Color(0xFFFFFFFF)); // ink0
    expect(c.onPrimary, const Color(0xFFFFFFFF));
    expect(c.text, const Color(0xFF141A18)); // ink900
  });

  test('dark semantic roles use the vivid, high-contrast palette', () {
    final c = CareColors.dark();
    expect(c.surface, const Color(0xFF182521)); // dark ink0
    expect(c.text, const Color(0xFFF4F9F7)); // dark ink900
    // The dark brand ramp is brightened for contrast, while `primary` pins to
    // a deep teal fill so white button labels keep a 4.5:1 contrast ratio.
    expect(c.primary, const Color(0xFF158475));
    expect(c.brand(700), const Color(0xFF8AE5D7));
  });

  test('raw scale accessors resolve per scheme', () {
    expect(CareColors.light().brand(50), const Color(0xFFEDF8F6));
    expect(CareColors.dark().brand(50), const Color(0xFF103A34));
    expect(CareColors.light().feedback('danger600'), const Color(0xFFDC2626));
  });

  test('textSubtle is distinct from textMuted and header tokens adapt', () {
    for (final c in [CareColors.light(), CareColors.dark()]) {
      expect(c.textSubtle, isNot(c.textMuted));
      expect(c.headerOn, isNot(c.headerBg));
      expect(c.headerControlBorder, isNot(c.headerBg));
      expect(c.headerBadgeText, const Color(0xFFFFFFFF));
    }
    expect(CareColors.light().headerBg, const Color(0xFFEDF8F6));
    expect(CareColors.dark().headerBg, const Color(0xFF0F4039));
  });

  test('brandFixed is the light brand scale in both schemes', () {
    expect(CareColors.brandFixed(700), const Color(0xFF135C54));
  });

  test('lerp and copyWith are implemented', () {
    final c = CareColors.light();
    expect(c.copyWith(), isA<CareColors>());
    expect(c.lerp(CareColors.dark(), 1.0), isA<CareColors>());
  });
}
