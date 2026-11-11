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

  test('dark semantic roles match colors.ts', () {
    final c = CareColors.dark();
    expect(c.surface, const Color(0xFF161E1C)); // dark ink0
    expect(c.text, const Color(0xFFEEF2F1)); // dark ink900
    expect(c.primary, const Color(0xFF25897D)); // dark brand700
  });

  test('raw scale accessors resolve per scheme', () {
    expect(CareColors.light().brand(50), const Color(0xFFEDF8F6));
    expect(CareColors.dark().brand(50), const Color(0xFF10302C));
    expect(CareColors.light().feedback('danger600'), const Color(0xFFDC2626));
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
