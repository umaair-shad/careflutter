# SDD ledger — plan: docs/superpowers/plans/2026-11-11-caresaath-flutter-p1-foundation.md

Pre-flight: shared interfaces checked — CareColors(4)->5,12; tokens(3)->5; Session(8)->9,10,11; Dio(9)->10; AuthApi/Repo(10)->11; Translate(6)->14; settings(7)->12,13; authController(11)->13,14; buildRouter(13)->15. All consistent.
Ruling: ledger maintained manually (workspace bash scripts are POSIX; Windows session). Format matches SDD. Cost if wrong: none (informational record).
Ruling: work on branch p1-foundation off a fresh git init (new project, user said go). Cost if wrong: trivial rebranch.
Task 1: Ruling: Riverpod 3.5.0 — use modern Notifier/NotifierProvider (StateNotifierProvider is legacy in RP3). SessionStore becomes a ChangeNotifier (plain, wrapped in a Provider), controllers use Notifier<T>. Method surfaces from the plan unchanged. Cost if wrong: mechanical rename.
Task 1: Ruling: copied i18n JSON into assets/i18n now (Task 6 owns the loader) — declared asset dirs must be non-empty for pub get. Cost if wrong: none.
Task 1: BLOCKER: Smart App Control ENFORCED blocks flutter_tester.exe → `flutter test` cannot run. analyze passes (no engine). Chrome-platform test (`flutter test --platform chrome`) hung with no output in 5m (web first-run). STOPPED to ask user: disable SAC (one-way) vs chrome-test route. Task 1 code steps done; verification (test) pending resolution.
