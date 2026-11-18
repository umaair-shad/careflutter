import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:caresaath/core/i18n/settings_controller.dart';
import 'package:caresaath/core/theme/app_theme.dart';
import 'package:caresaath/shared/widgets/app_listing_filter_sheet.dart';

Future<void> pumpTestApp(WidgetTester tester, Widget child) async {
  SharedPreferences.setMockInitialValues({});
  final sp = await SharedPreferences.getInstance();
  await tester.pumpWidget(ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(sp),
    ],
    child: MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(body: child),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('showAppListingFilterSheet opens as bottom sheet and applies selection',
      (tester) async {
    ListingFilterResult<String, String>? appliedResult;

    await pumpTestApp(
      tester,
      Builder(
        builder: (context) => ElevatedButton(
          onPressed: () async {
            appliedResult = await showAppListingFilterSheet<String, String>(
              context: context,
              title: 'Filter Tests',
              showSearch: true,
              searchHint: 'Search test...',
              statusLabel: 'Status',
              statusOptions: const [
                FilterOption('active', 'Active'),
                FilterOption('pending', 'Pending'),
              ],
              sortLabel: 'Sort',
              sortOptions: const [
                FilterOption('newest', 'Newest'),
                FilterOption('oldest', 'Oldest'),
              ],
            );
          },
          child: const Text('Open Filters'),
        ),
      ),
    );

    // Tap button to open sheet
    await tester.tap(find.text('Open Filters'));
    await tester.pumpAndSettle();

    // Verify sheet is open
    expect(find.text('Filter Tests'), findsOneWidget);
    expect(find.text('Status'), findsOneWidget);
    expect(find.text('Active'), findsOneWidget);
    expect(find.text('Pending'), findsOneWidget);
    expect(find.text('Newest'), findsOneWidget);
    expect(find.text('Oldest'), findsOneWidget);
    expect(find.text('Apply Filters'), findsOneWidget);
    expect(find.text('Reset'), findsOneWidget);

    // Select Active status and Oldest sort
    await tester.tap(find.text('Active'));
    await tester.pump();
    await tester.tap(find.text('Oldest'));
    await tester.pump();

    // Enter search text
    await tester.enterText(find.byType(TextField), 'nurse');
    await tester.pump();

    // Tap Apply Filters
    await tester.tap(find.text('Apply Filters'));
    await tester.pumpAndSettle();

    // Verify result was passed back
    expect(appliedResult, isNotNull);
    expect(appliedResult!.status, 'active');
    expect(appliedResult!.sort, 'oldest');
    expect(appliedResult!.query, 'nurse');
  });

  testWidgets('showAppListingFilterSheet reset returns an explicit reset result',
      (tester) async {
    ListingFilterResult<String, String>? appliedResult;

    await pumpTestApp(
      tester,
      Builder(
        builder: (context) => ElevatedButton(
          onPressed: () async {
            appliedResult = await showAppListingFilterSheet<String, String>(
              context: context,
              title: 'Filter Tests',
              initialStatus: 'active',
              initialSort: 'newest',
              statusOptions: const [
                FilterOption('active', 'Active'),
                FilterOption('pending', 'Pending'),
              ],
              sortOptions: const [
                FilterOption('newest', 'Newest'),
                FilterOption('oldest', 'Oldest'),
              ],
            );
          },
          child: const Text('Open Filters'),
        ),
      ),
    );

    await tester.tap(find.text('Open Filters'));
    await tester.pumpAndSettle();

    // Tap Reset — it closes the sheet and tells the caller to restore defaults.
    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();

    expect(appliedResult, isNotNull);
    expect(appliedResult!.reset, isTrue);
    expect(appliedResult!.status, isNull);
    expect(appliedResult!.sort, isNull);
  });
}
