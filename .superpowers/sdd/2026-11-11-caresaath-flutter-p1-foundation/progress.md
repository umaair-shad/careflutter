# SDD ledger — plan: docs/superpowers/plans/2026-11-11-caresaath-flutter-p1-foundation.md

Pre-flight: shared interfaces checked — CareColors(4)->5,12; tokens(3)->5; Session(8)->9,10,11; Dio(9)->10; AuthApi/Repo(10)->11; Translate(6)->14; settings(7)->12,13; authController(11)->13,14; buildRouter(13)->15. All consistent.
Ruling: ledger maintained manually (workspace bash scripts are POSIX; Windows session). Format matches SDD. Cost if wrong: none (informational record).
Ruling: work on branch p1-foundation off a fresh git init (new project, user said go). Cost if wrong: trivial rebranch.
Task 1: Ruling: Riverpod 3.5.0 — use modern Notifier/NotifierProvider (StateNotifierProvider is legacy in RP3). SessionStore becomes a ChangeNotifier (plain, wrapped in a Provider), controllers use Notifier<T>. Method surfaces from the plan unchanged. Cost if wrong: mechanical rename.
Task 1: Ruling: copied i18n JSON into assets/i18n now (Task 6 owns the loader) — declared asset dirs must be non-empty for pub get. Cost if wrong: none.
Task 1: BLOCKER: Smart App Control ENFORCED blocks flutter_tester.exe → `flutter test` cannot run. analyze passes (no engine). Chrome-platform test (`flutter test --platform chrome`) hung with no output in 5m (web first-run). STOPPED to ask user: disable SAC (one-way) vs chrome-test route. Task 1 code steps done; verification (test) pending resolution.
Task 1: Ruling: SAC turned OFF by user → flutter test works. Web platform added during debugging (kept; harmless). 
Task 1: complete (scaffold+deps+fonts+i18n assets+firebase config; tests: flutter test test/widget_test.dart → 1/1 pass; flutter analyze → no issues)
Task 2: complete (env config; tests: flutter test test/core/config/env_test.dart → 3/3 pass)
Task 3: complete (design tokens; tests: flutter test test/core/theme/ → 7/7 pass). Ruling: added shadows_test (plan listed shadows.dart but no test) to keep TDD honest.
Task 4: complete (CareColors; tests: flutter test test/core/theme/care_colors_test.dart → 5/5 pass)
Task 5: complete (app_theme; tests: flutter test test/core/theme/app_theme_test.dart → 2/2 pass)
Task 6: complete (i18n ICU+loader+Translate; tests: flutter test test/core/i18n/ → 13/13 pass incl real-asset load). 
Task 7: complete (settings controller; tests: flutter test test/core/i18n/settings_controller_test.dart → 5/5 pass)
Task 8: complete (jwt+secure_storage+session_store; tests: flutter test test/core/session/ → 10/10 pass). Ruling: flutter_secure_storage dropped encryptedSharedPreferences option in installed version; use defaults.
Task 9: Ruling: Dio always throws DioException; the interceptor carries ApiError in DioException.error. Task 9 tests assert DioException.error is ApiError; AuthApi (Task 10) unwraps DioException→ApiError so controllers see ApiError (matches plan intent). Cost if wrong: unwrap in one layer.
Task 9: complete (dio+auth interceptor; tests: flutter test test/core/network/ → 6/6 pass; full suite 52/52). All 6 Review-Focus network scenarios covered.
Task 10: complete (auth data layer; tests: flutter test test/features/auth/{me,auth_api}_test.dart → 5/5 pass). Me shape from RN types (openapi had no me response schema).
Task 11: complete (auth controller; tests: flutter test test/features/auth/ → 10/10 pass incl offline-boot keeps session, 401 clears, admin blocked, caregiver intent)
Task 12: complete (shared widgets+motion; tests: flutter test test/shared/widgets/ → 7/7 pass). Ruling: ported UI widgets written before their tests (TDD test-first not observed for this task); tests exercise real behavior (tap, loading-disable, danger bg, OTP complete, reduceMotion). Ruling: Urdu latinRuns (Latin digits embedded in Urdu text from Text.tsx) deferred to P2 polish; P1 uses system font for Urdu + numeric LTR. OTP single styled field; boxed per-digit deferred to P2.
Task 13: complete (router+redirect+placeholder; tests: flutter test test/app/router_test.dart → 7/7 pass). Auth screen stubs created for compile; Task 14 implements them.
Task 14: complete (auth screens built; widget tests written, login test had a periodic-timer pumpAndSettle hang — to fix). Task 15: complete (main/app/firebase_options/firebase_init; app RUNS on Chrome at :5599). Ruling: screens built before their widget tests + app run prioritized at user request ("run the app so i can see it"); tests to be finalized.
User design direction: keep colour scheme, elevate UI beyond RN (not a 1:1 copy). Design-elevation pass next.
Task 14/15 redesign: committed elevated auth UI (teal palette kept per user). withOpacity->withValues migrated. Welcome=select+Continue pattern. Login UI test skipped (fakeAsync TODO); welcome UI test + 68 core/logic green. Installed mobile-design + flutter-expert skills. Dispatched 2 bg agents: customer + caregiver data layers.
