import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:caresaath/core/theme/app_theme.dart';
import 'package:caresaath/core/theme/care_colors.dart';

void main() {
  testWidgets('light theme carries CareColors and Plus Jakarta font',
      (tester) async {
    late BuildContext ctx;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Builder(builder: (c) {
          ctx = c;
          return const SizedBox();
        }),
      ),
    );

    final care = Theme.of(ctx).extension<CareColors>()!;
    expect(care.primary, CareColors.light().primary);
    expect(Theme.of(ctx).textTheme.bodyMedium!.fontFamily, 'PlusJakartaSans');
    expect(ctx.care.primary, CareColors.light().primary);
  });

  testWidgets('dark theme carries the dark CareColors', (tester) async {
    late BuildContext ctx;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Builder(builder: (c) {
          ctx = c;
          return const SizedBox();
        }),
      ),
    );
    expect(ctx.care.surface, CareColors.dark().surface);
    expect(Theme.of(ctx).brightness, Brightness.dark);
  });
}
