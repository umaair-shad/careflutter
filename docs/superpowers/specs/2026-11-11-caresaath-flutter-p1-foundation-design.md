# CareSaath Flutter — Phase 1 (Foundation) Design Spec

**Date:** 2026-11-11
**Status:** Draft for review
**Author:** Sajid + Claude
**Source app:** `C:\Users\Sajid\Desktop\carenative` (React Native, source of truth for design & behavior)
**Target:** `C:\Users\Sajid\Desktop\careflutter` (new Flutter app)

---

## 1. Context & goal

Port the CareSaath React Native app (`carenative`) to Flutter with a **faithful mirror** of its design and layout, adding tasteful motion/animation on top (no redesign). CareSaath is a two-sided home-nursing/physiotherapy marketplace for Pakistan with **Customer** and **Caregiver** roles in one app, talking to a NestJS backend (`/api/v1`).

Because the app is ~40 screens plus heavy subsystems (realtime chat, WebRTC calling, FCM push, maps, payments), it is built in **phases**, each with its own spec → plan → implementation cycle:

| Phase | Scope |
|------|-------|
| **P1 — Foundation (this spec)** | Project scaffold, design-system port, i18n, HTTP+token-refresh, dual session stores, navigation shell, Firebase init, shared widgets, and the full **auth flow** (Splash → Intro → Welcome → Login → Signup). |
| P2 — Customer app | Customer tabs + stack screens, incl. Maps picker and payments. |
| P3 — Caregiver app | Caregiver onboarding gate, tabs + stack screens. |
| P4 — Realtime & calling | Socket.io realtime, FCM push, WebRTC voice/video. |

**P1 is "done" when:** the app launches to a branded splash, renders Intro → Welcome → Login/Signup faithfully in light/dark and en/ur (RTL), and a real phone + OTP sign-in against the running backend lands the user in a placeholder role home.

### Constraints & rules
- **No changes outside the Flutter project.** Any required backend change is surfaced to Sajid for a decision, not made directly.
- Backend (local dev) is reached via the **ngrok tunnel**; the Render URL is the release default.
- The **Firebase Admin SDK key** in `careflutter/.env` is a server secret and is **never** bundled into the app. The app uses `google-services.json` (already present in `carenative/android/app/`) / `GoogleService-Info.plist` only.
- Reuse the existing **en/ur i18n JSON** message files verbatim.

---

## 2. Tech stack & key packages

| Concern | Choice |
|--------|--------|
| State / DI | **flutter_riverpod** (+ riverpod_annotation optional) |
| Navigation | **go_router** (declarative, role-driven redirect) |
| HTTP | **dio** (interceptors for auth + token refresh) |
| Secure token storage | **flutter_secure_storage** (Keystore/Keychain) |
| Settings / kv | **shared_preferences** |
| i18n | **intl** + custom ICU loader reading the ported JSON (next-intl-style namespacing) |
| Firebase | **firebase_core**, **firebase_messaging** (push wired in P4) |
| Fonts | Plus Jakarta Sans TTFs copied from `carenative/assets/fonts` |
| Env/flavors | `--dart-define` (+ a small `Env` class) |
| Maps (P2) | google_maps_flutter |
| Lint | flutter_lints |

Exact versions are pinned during P1 scaffolding (latest stable compatible with Flutter 3.47 / Dart 3.13). No package is added that P1 does not use; P2–P4 packages are added in their phases.

---

## 3. Project structure (`lib/`)

```
lib/
  main.dart                       # bootstrap: ensureInitialized, Firebase, ProviderScope, hydrate
  core/
    config/        env.dart, api_config.dart        # ngrok vs prod base URL
    theme/         care_colors.dart, typography.dart, spacing.dart,
                   shadows.dart, app_theme.dart     # ported from carenative/src/theme
    network/       dio_client.dart, auth_interceptor.dart,
                   api_error.dart, api_result.dart
    session/       session_store.dart, secure_storage.dart   # customer + caregiver stores
    i18n/          messages/ (en/ ur/ JSON copied), icu.dart,
                   locale_controller.dart, settings_controller.dart, translate.dart
    firebase/      firebase_init.dart
  app/
    router.dart                   # go_router config + auth redirect
    app.dart                      # MaterialApp.router, theme, locale, Directionality
    providers.dart                # top-level providers (settings, auth, dio)
  features/
    auth/
      data/        auth_api.dart, auth_repository.dart
      domain/      me.dart, session.dart, app_role.dart, caregiver_stage.dart
      state/       auth_controller.dart
      ui/          splash_screen.dart, intro_screen.dart, welcome_screen.dart,
                   login_screen.dart, signup_screen.dart
  shared/
    widgets/       app_button.dart, app_card.dart, app_text.dart, app_screen.dart,
                   toast.dart, logo.dart, tier_badge.dart, form_field.dart
    motion/        press_scale.dart, page_transitions.dart, skeleton.dart
```

Each file has one clear purpose and a public surface small enough to test in isolation. Screens read semantic colors via a `CareColors` theme extension, never raw hex.

---

## 4. Design-system port (faithful)

Ported 1:1 from `carenative/src/theme/{colors.ts,index.ts}`:

- **Palettes:** teal `brand`, marigold `accent`, green-tinted `ink` neutrals, and `feedback` (success/warning/danger/info) scales — each with **light and dark** values. Mapped into a `CareColors` `ThemeExtension` exposing the same **semantic roles** as RN (`bg, surface, surfaceMuted, border, borderStrong, text, textMuted, textSubtle, primary, primaryPressed, primarySoft, primaryText, onPrimary, live, liveSoft, danger, dangerSoft, focus, ring, shadow, scrim, ripple`). `brandFixed/accentFixed/inkFixed` kept for brand chrome that is teal in both schemes.
- **Typography:** Plus Jakarta Sans (Regular→ExtraBold). Type scale (`caption…display` with size/line) ported; a global **textScale** multiplier (0.9 / 1.0 / 1.2) mirrors the small/medium/large setting.
- **Spacing** (4-pt: xs…xxxl), **radius** (sm/md/lg/xl/pill), **shadows** (card/pop) ported.
- `app_theme.dart` builds a light and a dark `ThemeData`, each carrying the `CareColors` extension, Plus Jakarta text theme, and component defaults (buttons, inputs, cards) tuned to match RN.

**Theme switching:** `themePref` = system | light | dark (persisted). Resolved against the platform brightness. No per-scheme remounting hack needed (Flutter rebuilds on `ThemeData` change).

---

## 5. i18n (en + ur, RTL, text scaling)

- **Messages:** copy `carenative/src/i18n/messages/{en,ur}/*.json` into `lib/core/i18n/messages/` unchanged, bundled as assets (or merged per-locale maps). Namespacing preserved (`customerA.shell.nav.home`, etc.).
- **ICU:** port `icu.ts` formatting (`formatIcu`, `stripTags`, `raw`/`has`) so interpolation and `<b>` handling match. A `Translate` object scoped by namespace, like RN `useT('customerA')`; unknown keys render as the key (visible gaps).
- **Locale/RTL:** `locale` = en | ur (persisted). `ur` ⇒ `Directionality.rtl` app-wide and `MaterialApp.locale`. Switching is immediate (no restart), matching RN's `direction` flip.
- **Settings controller** (Riverpod) holds `{ locale, isRTL, textSize, textScale, themePref, scheme, reduceMotion }` and persists each via shared_preferences, mirroring `SettingsProvider`. `reduceMotion` follows the platform "remove animations" / `disableAnimations` flag.

---

## 6. Networking & session (faithful to `api/http.ts` + `api/session.ts`)

### Session stores
Two independent stores (`customerSession`, `caregiverSession`), each keyed separately in `flutter_secure_storage`, holding `{ accessToken, refreshToken, phone }`. A `ChangeNotifier`/`StateNotifier` notifies subscribers on every change (incl. background refresh), so a cleared session redirects to login. JWT decoded (unverified) to read `role` claim and `exp`; `isTokenExpired(token, skew=30s)` ported.

### Dio client (per role)
`createDio(store)` returns a Dio bound to one session store, with an **auth interceptor** replicating the RN logic exactly:
- **Preemptive refresh:** before non-`/auth/` requests, if access token is expired/near-expiry (≤30s), refresh first. One in-flight refresh shared across concurrent requests.
- **Reactive 401:** on a 401 that is an *auth-token* error, refresh (rotating the pair) and retry once. **Business 401s** (matching `/check[-_]?in|checkout|otp|webhook/i`) are **not** treated as auth failures.
- **Refresh rules (critical):** network drop / timeout / 5xx on `/auth/refresh` **must not** clear the session; only an explicit **401/403** clears it. Cold-start-friendly timeouts (45s refresh; 25s JSON; 60s multipart).
- **Headers:** always send `ngrok-skip-browser-warning: 1`; `Authorization: Bearer` when a token exists; let Dio set multipart boundaries.
- **Errors:** `ApiError(status, message)` parsing the NestJS `AllExceptionsFilter` shape (`message: string | string[]`). A dedicated `NETWORK_ERROR` for unreachable server.
- `uploadFile`, `openFile` (download+open PDF), and `raw` (resumable chunk) equivalents are introduced when their consumers land (P2+), but the interceptor contract is set here.

### Config
`Env` resolves `API_BASE_URL` from `--dart-define=API_BASE_URL=...`, defaulting to the **ngrok tunnel** `https://reoccupy-dodge-dexterity.ngrok-free.dev/api/v1` in debug and the Render URL in release. A `GET /health` probe is available.

---

## 7. Auth flow (faithful to `auth/AuthContext.tsx`)

**Backend contract (from OpenAPI `/docs-json`):**
- `POST /auth/otp/request { phone }` → send OTP (dev OTP also printed to backend console).
- `POST /auth/otp/verify { phone, code, audience? }` → `{ accessToken, refreshToken }`.
- `POST /auth/signup { phone, fullName, email?, role }` then `POST /auth/signup/verify { phone, code }` → tokens. (`/auth/signup/precheck { phone, email? }` available.)
- `POST /auth/refresh { refreshToken }` → rotated tokens. `POST /auth/logout { refreshToken }`.
- `GET /customer/me`, `GET /caregiver/me` → `Me` profile.

**Behavior ported:**
- **One OTP endpoint for everyone.** After verify, decode the JWT `role` claim: `ADMIN` ⇒ blocked (logout + show the admin-uses-web message); `CAREGIVER` or caller `intent==caregiver` ⇒ caregiver; else customer. Store the pair in that role's session, fetch `/me`, persist `role` + `lastRole`.
- **Signup:** send `{ fullName, email?, role }` + OTP, verify, store tokens for the chosen role, fetch `/me`.
- **Caregiver stage:** `onboarding` (no `caregiverProfile`), `pending` (`verificationStatus != APPROVED`), `approved`. Used by P3's navigator; computed here.
- **Boot restore:** on launch, read saved `role` + that store's session; fetch `/me`. **Only 401/403 clears the session**; offline/timeout/5xx keep it and show a retry boot-error screen.
- **Sign-out:** unregister push (P4 no-op stub in P1), clear both stores + cached queries, best-effort `logout(refreshToken)`.
- **reloadMe:** caregiver path refreshes the token first (post-register the access token still says CUSTOMER).

**Auth screens** (mirrored from `carenative/src/screens/auth/`): `IntroScreen` (first-launch walkthrough; sets INTRO_SEEN), `WelcomeScreen` (role choice → Login/Signup), `LoginScreen` (phone + OTP), `SignupScreen` (name/email/role + phone + OTP). Pixel/layout details are read from the RN source at implementation time. A `BrandLoader`/splash shows the logo while hydrating.

**Firebase phone-auth** (`/auth/firebase/verify`) exists on the backend but the RN app uses direct OTP; P1 mirrors **direct OTP**. Firebase phone-auth can be added later if desired.

---

## 8. Navigation shell (go_router)

- A single `GoRouter` whose `redirect` reads `authController`:
  - `booting` ⇒ splash; `bootError` ⇒ boot-error/retry.
  - `role == null` ⇒ auth stack (`/intro` on first launch else `/welcome`, `/login`, `/signup`).
  - `role == customer` ⇒ `/customer` (P1: placeholder home).
  - `role == caregiver` ⇒ caregiver stage gate (P1: placeholder; real tabs/onboarding in P3).
- Switching role trees resets history. go_router `refreshListenable` bound to the auth controller so session changes redirect immediately.
- Role-specific tab/stack routers are filled in P2/P3; P1 provides the shell + placeholders so sign-in has a destination.

---

## 9. Shared widgets & motion

**Widgets** (ported from `carenative/src/components`): `AppText` (type variants + scale + weight), `AppButton` (primary/secondary/ghost/danger, sizes, loading, press-scale), `AppCard`, `AppScreen` (safe-area + header + scroll + error/empty states), `Toast`/overlay provider, `Logo`/`LogoMark`, `TierBadge`, and form field primitives.

**Motion (the "enhancements")**, all gated by `reduceMotion`:
- Press-scale on tappables; shared-axis / fade-through page transitions; hero on logo/avatars; list stagger on first paint; skeleton shimmer for loading; subtle OTP-field and toast animations. Nothing alters layout or the faithful look.

---

## 10. Firebase & assets

- `firebase_init.dart` calls `Firebase.initializeApp` using platform config files. Android `google-services.json` is copied/placed from `carenative`; iOS `GoogleService-Info.plist` added when iOS is set up. FlutterFire config (`firebase_options.dart`) generated for project `caresaath-2e460`.
- `firebase_messaging` is initialized but push handlers are **stubbed** in P1 (full registration against `POST /notifications/devices` lands in P4).
- Fonts and any brand assets copied into `assets/` and declared in `pubspec.yaml`.

---

## 11. Testing strategy (P1)

- **Unit:** JWT decode/expiry; auth interceptor refresh logic (preemptive, reactive 401, business-401 skip, 5xx-keeps-session, rotation race); session store get/set/clear/notify; ICU format/stripTags; token/role routing in the auth controller (admin blocked, caregiver intent, stage computation). Backend calls mocked.
- **Widget:** auth screens render in light/dark and en/ur(RTL); theme extension resolves semantic colors; text scaling.
- **Integration (manual, documented):** real phone + OTP against the ngrok backend using the console-printed dev OTP, landing in the placeholder home; relaunch restores session; airplane-mode launch keeps session and shows retry.
- TDD per the test-driven-development skill where practical (logic-first units before UI).

---

## 12. Out of scope for P1 (later phases)
Customer/caregiver feature screens (P2/P3), chat UI & realtime transport (P2 shell / P4 live), WebRTC calling (P4), FCM push registration (P4), maps picker (P2), payments (P2), file/media upload UI (P2), medical orders, disputes, earnings, availability, reports.

---

## 13. Open questions
1. **iOS now or later?** Resolved — **both platforms configured.** `google-services.json` (Android) and `GoogleService-Info.plist` (iOS, bundle `com.caresaath`, project `caresaath-2e460`) are both present in the repo root. Build/test Android-first, but iOS config is wired from the start.
2. **Package manager for secrets:** Resolved — **`--dart-define`** for the API base URL / env (not a bundled `.env`).
3. **App id / package name:** Resolved — use **`com.caresaath`** (the RN app's `applicationId`, which is what the existing `google-services.json` is keyed to). The Flutter Android `applicationId` must match this for Firebase to work.
