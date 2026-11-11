# CareSaath Flutter — Phase 1 (Foundation) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Stand up the Flutter CareSaath app foundation — design system, i18n, networking with token refresh, dual session stores, navigation shell, Firebase, shared widgets, and the full phone+OTP auth flow — so a user can sign in against the live backend and land in a placeholder role home.

**Architecture:** Riverpod for state/DI, go_router with an auth-driven redirect, Dio with an auth interceptor that mirrors the RN token-refresh contract. The RN app (`carenative`) is the source of truth for design and behavior; each UI task names the exact RN file to mirror. Faithful look + motion gated on a reduce-motion flag.

**Tech Stack:** Flutter 3.47 / Dart 3.13, flutter_riverpod, go_router, dio, flutter_secure_storage, shared_preferences, firebase_core, firebase_messaging, intl, google_fonts-free (local TTFs).

**Spec:** `docs/superpowers/specs/2026-11-11-caresaath-flutter-p1-foundation-design.md`

## Global Constraints

- **No changes outside `careflutter/`.** Any needed backend change is surfaced to the user, not made.
- **App id / bundle id:** `com.caresaath` (matches existing `google-services.json` + `GoogleService-Info.plist`, project `caresaath-2e460`).
- **Platforms:** Android minSdk 26 (Android 8), iOS 13. Android-first for testing; iOS wired from the start.
- **API base URL:** from `--dart-define=API_BASE_URL`; debug default `https://reoccupy-dodge-dexterity.ngrok-free.dev/api/v1`, release default `https://caresaath-api.onrender.com/api/v1`.
- **Every request** sends header `ngrok-skip-browser-warning: 1`; `Authorization: Bearer <access>` when a token exists.
- **Session clearing:** ONLY an explicit `401`/`403` from `/auth/refresh` clears a session. Network/timeout/`5xx` must keep it.
- **Business 401s** (message matches `/check[-_]?in|checkout|otp|webhook/i`) must NOT trigger token refresh.
- **i18n:** copy `carenative/src/i18n/messages/{en,ur}/*.json` verbatim; namespacing preserved; unknown key renders as the key.
- **Firebase Admin SDK key** (in `careflutter/.env`) is NEVER bundled into the app.
- **Motion** is gated on `reduceMotion` (follows the platform "remove animations" flag); motion never changes layout.

## Review Focus

- **Cold-start / 5xx during refresh logs the user out.** Render free tier sleeps; a refresh that times out or returns 502/503 must keep the session, not clear it. (Task 9)
- **Business 401 triggers a refresh loop.** An OTP/check-in 401 must surface as a normal error, not a token refresh. (Task 9)
- **Concurrent requests during one refresh.** Many in-flight requests at token expiry must share a single refresh (single-flight), not stampede `/auth/refresh`. (Task 9)
- **Offline at launch logs the user out.** Boot `/me` failing with a network/timeout/5xx must keep the session and show retry, not drop to login. (Task 11)
- **Urdu (RTL) with embedded digits/Latin.** Phone numbers, OTP codes, money and times inside Urdu text must render LTR and legibly (Flutter bidi + Latin font for digits). (Tasks 12, 14)

---

### Task 1: Project scaffold & tooling

**Files:**
- Create: whole Flutter project at `careflutter/` (`flutter create`), `pubspec.yaml`, `analysis_options.yaml`, `.gitignore`
- Place: `android/app/google-services.json` (copy from `carenative/android/app/`), `ios/Runner/GoogleService-Info.plist` (copy from `careflutter/GoogleService-Info.plist`), fonts under `assets/fonts/` (copy from `carenative/assets/fonts/`)

**Interfaces:**
- Produces: a buildable app; `assets/fonts` + `assets/i18n` declared in `pubspec.yaml`; package deps available to later tasks.

- [ ] **Step 1:** Run `flutter create --org com.caresaath --project-name caresaath --platforms android,ios .` in `careflutter/` (keep existing `docs/`, `.env`, plist). Resolve any "directory not empty" by creating into a temp dir and merging, preserving `docs/`.
- [ ] **Step 2:** Set Android `minSdkVersion 26` and `applicationId "com.caresaath"` in `android/app/build.gradle`; set iOS deployment target 13 in `ios/Podfile` + Xcode project; set iOS bundle id `com.caresaath`.
- [ ] **Step 3:** Add deps to `pubspec.yaml` (pinned latest-stable compatible): `flutter_riverpod`, `go_router`, `dio`, `flutter_secure_storage`, `shared_preferences`, `firebase_core`, `firebase_messaging`, `intl`; dev: `flutter_lints`, `mocktail`. Declare `assets/fonts/` (PlusJakartaSans family, 5 weights) and `assets/i18n/` as assets.
- [ ] **Step 4:** Copy `google-services.json` → `android/app/`, `GoogleService-Info.plist` → `ios/Runner/` (and add to the Xcode `Runner` target), fonts → `assets/fonts/`.
- [ ] **Step 5:** `git init`, add a Flutter `.gitignore` (keep `android/app/google-services.json` and the plist tracked locally but note they hold keys), initial commit.
- [ ] **Step 6:** Run `flutter pub get`, then `flutter analyze`. Expected: no issues. Run `flutter test`. Expected: the default widget test passes (or is removed).
- [ ] **Step 7:** Commit.

---

### Task 2: Env & API config

**Files:**
- Create: `lib/core/config/env.dart`, `test/core/config/env_test.dart`

**Interfaces:**
- Produces: `class Env { static String get apiBaseUrl; static bool get isRelease; }`

- [ ] **Step 1: Write the failing test** — `env_test.dart`: `test('apiBaseUrl falls back to ngrok default in debug', () { expect(Env.apiBaseUrl, contains('/api/v1')); });` and a test that a provided `String.fromEnvironment('API_BASE_URL')` is returned when set (document that `--dart-define` can't be injected at test time; assert the default branch and the getter shape).
- [ ] **Step 2:** Run `flutter test test/core/config/env_test.dart`. Expected: FAIL (Env undefined).
- [ ] **Step 3:** Implement `Env.apiBaseUrl` reading `const String.fromEnvironment('API_BASE_URL', defaultValue: <debug ngrok>)`; use `kReleaseMode` to pick the Render default when the define is empty in release.
- [ ] **Step 4:** Run the test. Expected: PASS.
- [ ] **Step 5:** Commit.

---

### Task 3: Design tokens (spacing, radius, type scale, shadows)

**Files:**
- Create: `lib/core/theme/spacing.dart`, `lib/core/theme/typography.dart`, `lib/core/theme/shadows.dart`, `test/core/theme/tokens_test.dart`
- Reference: `carenative/src/theme/index.ts`

**Interfaces:**
- Produces: `class Space { static const xs=4, sm=8, md=12, lg=16, xl=20, xxl=24, xxxl=32; }`; `class Radii { static const sm=8, md=12, lg=16, xl=24, pill=999; }`; `class TypeScale { static const Map<TypeVariant,(double size,double line)> … }` with `enum TypeVariant { caption, small, body, lead, title, h2, h1, display }`; `class Shadows { static List<BoxShadow> card(bool dark); static List<BoxShadow> pop(bool dark); }`; `const kTouch = 48.0; const kButtonHeight = 46.0;`

- [ ] **Step 1: Write the failing test** — assert `Space.lg == 16`, `Radii.pill == 999`, `TypeScale.of(TypeVariant.h1) == (30, 38)`, `TypeScale.of(TypeVariant.body) == (16, 24)` (values from `index.ts`).
- [ ] **Step 2:** Run `flutter test test/core/theme/tokens_test.dart`. Expected: FAIL.
- [ ] **Step 3:** Implement the token classes with the exact values from `carenative/src/theme/index.ts`.
- [ ] **Step 4:** Run the test. Expected: PASS.
- [ ] **Step 5:** Commit.

---

### Task 4: CareColors theme extension (light + dark palettes + semantic roles)

**Files:**
- Create: `lib/core/theme/care_colors.dart`, `test/core/theme/care_colors_test.dart`
- Reference: `carenative/src/theme/colors.ts`

**Interfaces:**
- Produces: `class CareColors extends ThemeExtension<CareColors>` with semantic fields matching RN `semantic()`: `bg, surface, surfaceMuted, border, borderStrong, text, textMuted, textSubtle, primary, primaryPressed, primarySoft, primaryText, onPrimary, live, liveSoft, danger, dangerSoft, focus, ring, shadow, scrim, ripple` (all `Color`). Plus raw scale access needed by widgets: `brand(int), accent(int), ink(int), feedback(String)` for the current scheme, and `static const brandFixed/accentFixed/inkFixed` maps (light scale). Factories `CareColors.light()` / `CareColors.dark()`; `lerp` + `copyWith` implemented.

- [ ] **Step 1: Write the failing test** — `CareColors.light().primary == Color(0xFF135C54)` (brand700), `CareColors.light().bg == Color(0xFFF7F9F8)` (ink25), `CareColors.dark().surface == Color(0xFF161E1C)` (dark ink0), `CareColors.light().onPrimary == Color(0xFFFFFFFF)`. (Hex from `colors.ts`.)
- [ ] **Step 2:** Run `flutter test test/core/theme/care_colors_test.dart`. Expected: FAIL.
- [ ] **Step 3:** Port the full light/dark `brand/accent/ink/feedback` scales and the `semantic()` mapping from `colors.ts` into `CareColors.light()`/`.dark()`. Implement `lerp`/`copyWith` (lerp may snap at t<0.5 for non-animated switch).
- [ ] **Step 4:** Run the test. Expected: PASS.
- [ ] **Step 5:** Commit.

---

### Task 5: App theme (ThemeData light/dark)

**Files:**
- Create: `lib/core/theme/app_theme.dart`, `test/core/theme/app_theme_test.dart`

**Interfaces:**
- Consumes: Task 3 tokens, Task 4 `CareColors`.
- Produces: `class AppTheme { static ThemeData light(); static ThemeData dark(); }` — each carries the matching `CareColors` extension, `fontFamily: 'PlusJakartaSans'`, a `TextTheme` from `TypeScale`, and component themes (ElevatedButton/OutlinedButton height `kButtonHeight`, radius `Radii.md`; InputDecoration; CardTheme radius `Radii.lg`) tuned to the RN look. Helper `context.care` extension → `Theme.of(context).extension<CareColors>()!`.

- [ ] **Step 1: Write the failing test** — build a `MaterialApp(theme: AppTheme.light())`, pump, and assert `Theme.of(context).extension<CareColors>()!.primary == CareColors.light().primary` and `Theme.of(context).textTheme.bodyMedium!.fontFamily == 'PlusJakartaSans'`.
- [ ] **Step 2:** Run `flutter test test/core/theme/app_theme_test.dart`. Expected: FAIL.
- [ ] **Step 3:** Implement `AppTheme.light()/.dark()` and the `context.care` extension.
- [ ] **Step 4:** Run the test. Expected: PASS.
- [ ] **Step 5:** Commit.

---

### Task 6: i18n — messages, ICU formatter, Translate

**Files:**
- Create: `assets/i18n/en/*.json` + `assets/i18n/ur/*.json` (copied verbatim from `carenative/src/i18n/messages/`), `lib/core/i18n/icu.dart`, `lib/core/i18n/messages.dart` (loader), `lib/core/i18n/translate.dart`, `test/core/i18n/icu_test.dart`, `test/core/i18n/translate_test.dart`
- Reference: `carenative/src/i18n/icu.ts`, `index.tsx`

**Interfaces:**
- Produces: `String formatIcu(String src, [Map<String,Object?> values])`; `String stripTags(String s)`; `List<({String text, bool bold})> splitRich(String s)`; `Future<Map<String,Map<String,dynamic>>> loadMessages()` (locale → merged namespaced tree); `class Translate { Translate(this._tree, {this.namespace}); String call(String key, [Map<String,Object?> v]); String raw(String key, [Map<String,Object?> v]); bool has(String key); }` — unknown key returns the full key.

- [ ] **Step 1: Write the failing tests** — `icu_test`: `formatIcu('Hi {name}', {'name':'Sara'}) == 'Hi Sara'`; ICU plural/select cases present in the message files (grep for `plural`/`select` and cover one of each); `stripTags('a <b>b</b> c') == 'a b c'`; `splitRich('a <b>b</b>')` yields `[(a,false),(b,true)]`. `translate_test`: `Translate(tree, namespace:'customerA').call('shell.nav.home')` returns the en value; missing key returns `'customerA.shell.nav.missing'`.
- [ ] **Step 2:** Run the i18n tests. Expected: FAIL.
- [ ] **Step 3:** Copy the JSON files into `assets/i18n/`. Implement `icu.dart` (port `formatIcu`/`stripTags`/`splitRich` from `icu.ts`; use `intl` only if it simplifies plural/select, else a direct port), `messages.dart` (load + merge per-locale namespaced files), and `translate.dart`.
- [ ] **Step 4:** Run the tests. Expected: PASS.
- [ ] **Step 5:** Commit.

---

### Task 7: Settings controller (locale, theme, text size, reduce motion)

**Files:**
- Create: `lib/core/i18n/settings_controller.dart`, `lib/app/providers.dart` (add `settingsProvider`), `test/core/i18n/settings_controller_test.dart`
- Reference: `carenative/src/i18n/index.tsx` (`SettingsProvider`)

**Interfaces:**
- Consumes: shared_preferences.
- Produces: `class Settings { Locale locale; bool isRTL; TextSize textSize; double textScale; ThemePref themePref; Brightness scheme; bool reduceMotion; }` with `enum TextSize {small,medium,large}` (scale 0.9/1.0/1.2) and `enum ThemePref {system,light,dark}`; `class SettingsController extends StateNotifier<Settings>` with `setLocale/setTextSize/setThemePref` persisting to prefs; `scheme` resolves `themePref` against platform brightness. `final settingsProvider = StateNotifierProvider<SettingsController,Settings>`.

- [ ] **Step 1: Write the failing test** — with a mocked `SharedPreferences`: default locale `en`, `isRTL==false`; `setLocale(ur)` ⇒ `isRTL==true` and persisted key `caresaath.settings.lang=ur`; `textScale` for `large==1.2`; `themePref==light` ⇒ `scheme==Brightness.light` regardless of platform.
- [ ] **Step 2:** Run `flutter test test/core/i18n/settings_controller_test.dart`. Expected: FAIL.
- [ ] **Step 3:** Implement `SettingsController` with the same storage keys as RN (`caresaath.settings.lang|textSize|theme`). Platform brightness via `WidgetsBinding.instance.platformDispatcher`; reduceMotion via `disableAnimations`.
- [ ] **Step 4:** Run the test. Expected: PASS.
- [ ] **Step 5:** Commit.

---

### Task 8: Secure storage, session store, JWT utils

**Files:**
- Create: `lib/core/session/secure_storage.dart`, `lib/core/session/jwt.dart`, `lib/core/session/session_store.dart`, `test/core/session/jwt_test.dart`, `test/core/session/session_store_test.dart`
- Reference: `carenative/src/api/session.ts`

**Interfaces:**
- Produces: `class Session { final String accessToken, refreshToken, phone; }` with json; `Map<String,dynamic>? decodeToken(String jwt)`; `bool isTokenExpired(String? jwt, {int skewSeconds=30})`; `class SessionStore extends StateNotifier<Session?>` with `String key; Session? get(); void set(Session); void clear();` backed by `flutter_secure_storage` (async load hydrated at construction via a `static Future<SessionStore> create(key)`), notifying listeners on change. Keys: `caresaath.customer.session`, `caresaath.caregiver.session`.

- [ ] **Step 1: Write the failing tests** — `jwt_test`: `decodeToken(<sample JWT with role+exp>)['role']=='CAREGIVER'`; `isTokenExpired(<exp in past>)==true`; `isTokenExpired(<exp in 10min>, skewSeconds:30)==false`; `isTokenExpired(null)==true`. `session_store_test` (mock storage): `set` then `get` round-trips; `clear` empties and notifies; state updates fire listeners.
- [ ] **Step 2:** Run the session tests. Expected: FAIL.
- [ ] **Step 3:** Implement base64url-safe decode (port `safeBase64Decode`), `isTokenExpired`, and `SessionStore`.
- [ ] **Step 4:** Run the tests. Expected: PASS.
- [ ] **Step 5:** Commit.

---

### Task 9: Dio client + auth interceptor (token refresh)

**Files:**
- Create: `lib/core/network/api_error.dart`, `lib/core/network/auth_interceptor.dart`, `lib/core/network/dio_client.dart`, `test/core/network/auth_interceptor_test.dart`
- Reference: `carenative/src/api/http.ts`

**Interfaces:**
- Consumes: Task 8 `SessionStore`, Task 2 `Env`.
- Produces: `class ApiError implements Exception { final int status; final String message; }` + `const networkError`; `Dio createDio(SessionStore store)` wiring `AuthInterceptor`. The interceptor: preemptive refresh before non-`/auth/` requests when access token expired/≤30s; reactive single-flight refresh on auth-token 401 then retry once; business-401 passthrough; refresh clears session only on 401/403, keeps it on network/timeout/5xx; sets `ngrok-skip-browser-warning` + Bearer headers; timeouts 25s JSON / 45s refresh / 60s multipart.

- [ ] **Step 1: Write the failing tests** (Dio `MockAdapter` / mocktail), each asserting one Review-Focus behavior:
  - preemptive refresh: expired access ⇒ a `/auth/refresh` call precedes the real request; new token used.
  - reactive 401 (auth): first call 401 → refresh → retry succeeds; store holds rotated tokens.
  - **business 401:** 401 with message `"Invalid check-in OTP"` ⇒ NO `/auth/refresh`; throws `ApiError(401, …)`.
  - **5xx on refresh keeps session:** refresh returns 503 ⇒ session NOT cleared; throws `networkError`.
  - **401/403 on refresh clears session:** refresh returns 401 ⇒ session cleared; original error thrown.
  - **single-flight:** two concurrent expired-token requests ⇒ exactly one `/auth/refresh`.
- [ ] **Step 2:** Run `flutter test test/core/network/auth_interceptor_test.dart`. Expected: FAIL.
- [ ] **Step 3:** Implement `ApiError`, `AuthInterceptor` (single-flight via a shared `Future<bool>? _refreshing`), and `createDio`. Port the `isAuthTokenError` regex and refresh rules from `http.ts` verbatim.
- [ ] **Step 4:** Run the tests. Expected: PASS.
- [ ] **Step 5:** Commit.

---

### Task 10: Auth data layer — models, API, repository

**Files:**
- Create: `lib/features/auth/domain/{app_role,caregiver_stage,me,token_pair}.dart`, `lib/features/auth/data/auth_api.dart`, `lib/features/auth/data/auth_repository.dart`, `test/features/auth/auth_api_test.dart`, `test/features/auth/me_test.dart`
- Reference: `carenative/src/api/{customer,caregiver}/api.ts`, `src/api/types/*`, `docs/api/openapi.json` (`/auth/*`, `/customer/me`, `/caregiver/me`)

**Interfaces:**
- Consumes: Task 9 Dio, Task 8 Session.
- Produces: `enum AppRole {customer,caregiver}`; `enum CaregiverStage {onboarding,pending,approved}`; `class Me { final String id, fullName, phone; final String? email; final CaregiverProfile? caregiverProfile; … }` (fields mirrored from the openapi `me` schemas); `class TokenPair { accessToken, refreshToken; }`; `class AuthApi { Future<void> otpRequest(phone); Future<TokenPair> otpVerify(phone, code, {String? audience}); Future<void> signup({phone, fullName, email, role}); Future<TokenPair> signupVerify(phone, code); Future<TokenPair> refresh(refreshToken); Future<void> logout(refreshToken); Future<Me> getMe(AppRole role); }` (paths exactly as in openapi, `/customer/me` vs `/caregiver/me`).

- [ ] **Step 1: Write the failing tests** — `me_test`: `Me.fromJson(<customer me sample>)` parses id/fullName/phone; a caregiver sample with `caregiverProfile.verificationStatus:'APPROVED'` parses. `auth_api_test` (MockAdapter): `otpVerify` POSTs `/auth/otp/verify` with `{phone,code}` and returns `TokenPair`; `getMe(caregiver)` GETs `/caregiver/me`.
- [ ] **Step 2:** Run the auth data tests. Expected: FAIL.
- [ ] **Step 3:** Implement the models (from openapi schemas) and `AuthApi` using the Task-9 Dio. `AuthRepository` wraps `AuthApi` + both session stores for the controller.
- [ ] **Step 4:** Run the tests. Expected: PASS.
- [ ] **Step 5:** Commit.

---

### Task 11: Auth controller (boot, signIn, signUp, signOut, reloadMe)

**Files:**
- Create: `lib/features/auth/state/auth_controller.dart`, add `authControllerProvider` to `lib/app/providers.dart`, `test/features/auth/auth_controller_test.dart`
- Reference: `carenative/src/auth/AuthContext.tsx`

**Interfaces:**
- Consumes: Task 10 `AuthRepository`, both `SessionStore`s, Task 8 `decodeToken`.
- Produces: `class AuthState { bool booting; Object? bootError; AppRole? role; Me? me; CaregiverStage? caregiverStage; }`; `class AuthController extends StateNotifier<AuthState>` with `Future<void> boot(); Future<String?> signIn(String phone, String code, {AppRole? intent}); Future<String?> signUp(String phone, String code, AppRole role); Future<void> signOut(); Future<void> reloadMe(); void retryBoot();` — returns an error message string or null, mirroring `AuthContext`. `stageFor(Me)` helper. `final authControllerProvider = StateNotifierProvider<AuthController,AuthState>`.

- [ ] **Step 1: Write the failing tests** (mock repository):
  - signIn with a token whose role claim is `ADMIN` ⇒ returns the admin-blocked message, role stays null, logout called.
  - signIn where claim is `CUSTOMER` but `intent==caregiver` ⇒ role `caregiver`, caregiver store set, `/caregiver/me` fetched.
  - `stageFor`: no `caregiverProfile` ⇒ `onboarding`; `verificationStatus!='APPROVED'` ⇒ `pending`; `'APPROVED'` ⇒ `approved`.
  - **boot offline:** saved customer session, `getMe` throws `networkError` ⇒ `bootError` set, role preserved as from store load, session NOT cleared.
  - boot with `getMe` throwing `ApiError(401)` ⇒ both sessions cleared, role null.
  - signOut ⇒ both stores cleared.
- [ ] **Step 2:** Run `flutter test test/features/auth/auth_controller_test.dart`. Expected: FAIL.
- [ ] **Step 3:** Implement `AuthController`, porting the role-routing and boot/clear rules from `AuthContext.tsx`. Persist `role` + `lastRole` in prefs (keys `caresaath.app.role|lastRole`). Push registration call is a no-op stub (P4).
- [ ] **Step 4:** Run the tests. Expected: PASS.
- [ ] **Step 5:** Commit.

---

### Task 12: Shared widgets + motion primitives

**Files:**
- Create: `lib/shared/motion/{press_scale,page_transitions,skeleton}.dart`; `lib/shared/widgets/{app_text,app_button,app_card,app_screen,toast,logo,app_text_field,otp_field,segmented}.dart`; tests `test/shared/widgets/{app_text_test,app_button_test,app_text_field_test}.dart`
- Reference: `carenative/src/components/{ui.tsx,Text.tsx,Logo.tsx,screen.tsx,overlay.tsx,form.tsx}`

**Interfaces:**
- Consumes: Task 4/5 theme, Task 7 settings (textScale, isRTL, reduceMotion).
- Produces (faithful to RN props):
  - `AppText(String data, {TypeVariant variant, FontWeight weight, Color? color, TextAlign? align, bool tabular, bool numeric, int? maxLines})` — Urdu path uses system font + the size/line rules from `Text.tsx`; `numeric` forces LTR + Latin font + autosize-to-fit when single line.
  - `AppButton({required String label, ButtonVariant variant=primary, IconData? icon, bool loading, bool block, bool mirrorIcon, VoidCallback? onPressed})` with `enum ButtonVariant {primary,secondary,ghost,danger,dangerOutline,success,live}`; height `kButtonHeight` (+8 when largeText); wraps `PressScale`.
  - `AppCard`, `AppScreen({String? title, Widget? trailing, required Widget child, bool scroll})` (SafeArea + header + optional scroll + error/empty slots), `showToast`/`ToastHost`, `Logo`/`LogoMark({double size})`, `AppTextField`, `OtpField({int length=6, ValueChanged<String> onCompleted})`, `Segmented<T>`.
  - `PressScale({required Widget child, VoidCallback? onTap, bool enabled=true})` — spring scale to 0.97 unless `reduceMotion`.
- [ ] **Step 1: Write the failing tests** — `app_text_test`: renders text; `numeric` sets `textDirection: ltr`. `app_button_test`: tapping calls `onPressed`; `loading` shows a spinner and disables; variant `danger` uses `care.danger` background. `app_text_field_test`: `OtpField` calls `onCompleted` after N digits. Add a `PressScale` test: with `reduceMotion==true` the child does not scale on tap down.
- [ ] **Step 2:** Run the widget tests. Expected: FAIL.
- [ ] **Step 3:** Implement the primitives, mirroring the RN styles/variants. (Flutter's text engine handles most bidi; still force LTR + Latin font for `numeric`.)
- [ ] **Step 4:** Run the tests. Expected: PASS.
- [ ] **Step 5:** Commit.

---

### Task 13: Navigation shell (go_router) + placeholders

**Files:**
- Create: `lib/app/router.dart`, `lib/features/_placeholder/role_home_placeholder.dart`, `test/app/router_test.dart`
- Reference: `carenative/src/navigation/RootNavigator.tsx`

**Interfaces:**
- Consumes: Task 11 `authControllerProvider`, Task 7 settings.
- Produces: `GoRouter buildRouter(Ref ref)` with routes `/splash`, `/intro`, `/welcome`, `/login`, `/signup`, `/customer` (placeholder), `/caregiver` (placeholder); `redirect` maps auth state → location (booting→/splash; bootError→/splash with retry; role null→ `/intro` if first-launch else `/welcome`; customer→/customer; caregiver→/caregiver); `refreshListenable` bound to the auth controller. Flag `caresaath.introSeen` in prefs.

- [ ] **Step 1: Write the failing test** — unit-test the redirect function: `(booting:true)` → `/splash`; `(role:null, introSeen:false)` → `/intro`; `(role:null, introSeen:true)` → `/welcome`; `(role:customer)` → `/customer`; `(role:caregiver)` → `/caregiver`.
- [ ] **Step 2:** Run `flutter test test/app/router_test.dart`. Expected: FAIL.
- [ ] **Step 3:** Implement `buildRouter` and a minimal role-home placeholder (shows role + a sign-out button wired to `authController.signOut`).
- [ ] **Step 4:** Run the test. Expected: PASS.
- [ ] **Step 5:** Commit.

---

### Task 14: Auth screens (Splash, Intro, Welcome, Login, Signup)

**Files:**
- Create: `lib/features/auth/ui/{splash_screen,intro_screen,welcome_screen,login_screen,signup_screen}.dart`, widget tests `test/features/auth/ui/{welcome_screen_test,login_screen_test}.dart`
- Reference: `carenative/src/screens/auth/{IntroScreen,WelcomeScreen,LoginScreen,SignupScreen}.tsx`, `components/Logo.tsx`

**Interfaces:**
- Consumes: Task 12 widgets, Task 11 auth controller, Task 6 `Translate` (namespaces from the RN screens), Task 13 router.
- Produces: the five screens wired to `authController.signIn/signUp` and OTP request; faithful layout to the RN screens, motion gated by reduceMotion.

- [ ] **Step 1:** Read each RN auth screen and list its sections/strings (namespaces, fields, buttons) before coding, so the port is faithful.
- [ ] **Step 2: Write the failing widget tests** — `welcome_screen_test`: renders the two role choices and navigates to `/login` / `/signup` on tap. `login_screen_test`: entering a phone and tapping "send" calls `authApi.otpRequest`; entering the OTP calls `authController.signIn`. (Backend mocked.)
- [ ] **Step 3:** Run the auth UI tests. Expected: FAIL.
- [ ] **Step 4:** Implement the five screens faithfully (Splash = `LogoMark` on `care.bg`; Intro = walkthrough + "get started" setting `introSeen`; Welcome = role choice; Login = phone→OTP; Signup = name/email/role→phone→OTP). Add tasteful motion (hero logo, field/entrance transitions) gated by reduceMotion.
- [ ] **Step 5:** Run the tests. Expected: PASS.
- [ ] **Step 6:** Commit.

---

### Task 15: Bootstrap (main.dart), Firebase init, app wiring

**Files:**
- Create: `lib/main.dart`, `lib/app/app.dart`, `lib/core/firebase/firebase_init.dart`, `lib/firebase_options.dart`
- Reference: `carenative/App.tsx`

**Interfaces:**
- Consumes: all prior tasks.
- Produces: a runnable app — `main()` → `WidgetsFlutterBinding.ensureInitialized()`, `Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform)`, hydrate session stores + settings, `runApp(ProviderScope(child: CareSaathApp()))`. `CareSaathApp` = `MaterialApp.router(theme: AppTheme.light(), darkTheme: AppTheme.dark(), themeMode: from settings, locale: from settings, builder: wrap in Directionality for RTL, routerConfig: buildRouter)`.

- [ ] **Step 1:** Generate `firebase_options.dart`. Prefer `flutterfire configure` (interactive — if unavailable, hand-write `DefaultFirebaseOptions` for android+ios from `google-services.json` + `GoogleService-Info.plist` values: apiKey, appId, messagingSenderId `54012558222`, projectId `caresaath-2e460`, storageBucket). **If `flutterfire configure` is the chosen path, pause and ask the user to run the login step** (no changes outside Flutter are needed, but the CLI login is interactive).
- [ ] **Step 2:** Implement `firebase_init.dart`, `app.dart`, `main.dart`. firebase_messaging initialized but handlers stubbed (P4).
- [ ] **Step 3:** Run `flutter analyze`. Expected: no issues. `flutter run` on an Android emulator/device: app launches to Splash → Intro/Welcome.
- [ ] **Step 4:** Commit.

---

### Task 16: Manual integration verification (real OTP sign-in)

**Files:**
- Create: `docs/superpowers/plans/p1-verification.md` (steps + results)

**Interfaces:**
- Consumes: the running app + the live backend via ngrok.

- [ ] **Step 1:** With the backend running, launch the app with `flutter run --dart-define=API_BASE_URL=https://reoccupy-dodge-dexterity.ngrok-free.dev/api/v1`.
- [ ] **Step 2:** Enter a test phone, tap send; read the OTP from the backend console (`[DEV-SMS] OTP for +92…`), enter it, verify sign-in lands in the role placeholder home. Record the result.
- [ ] **Step 3:** Kill and relaunch the app: confirm the session is restored (goes straight to the role home).
- [ ] **Step 4:** Enable airplane mode and relaunch: confirm the session is kept and a retry/boot-error path shows (not a drop to login).
- [ ] **Step 5:** Sign out: confirm return to Welcome and both stores cleared. Record all results in the verification doc and commit.

---

## Notes for the executor
- When a task needs a field or endpoint detail, consult `docs/api/openapi.json` and the named RN source file — do not invent shapes.
- Keep each file to one responsibility; if an RN file mixes many widgets (e.g. `ui.tsx`), port only the widgets P1 screens use now and leave the rest for P2.
- Surface any backend gap (missing field, unexpected error shape) to the user rather than changing the backend.
