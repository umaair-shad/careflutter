# Care Saath — Flutter App

Care Saath is a two-sided home‑healthcare marketplace for Pakistan: families book verified **nurses and physiotherapists** for at‑home visits, and caregivers manage their visits, availability and earnings — all in **one app**, with **English + Urdu (RTL)** support.

This repository is the **Flutter client**. It talks to the CareSaath NestJS backend (`/api/v1`) and a Socket.IO realtime gateway.

---

## Features

**Customer**
- Phone + OTP sign‑in (passwordless; no social login)
- Find Care (search/filter caregivers), caregiver profiles, booking flow
- Patients & addresses (with map pin + GPS), payments, notifications
- Live visit tracking with caregiver **ETA** ("arrives in ~X min") on a map
- Reschedule, disputes, Safety & **SOS**

**Caregiver**
- Verification onboarding (license/CNIC document upload)
- Today / Requests (accept‑decline) / Visits
- Visit lifecycle: en‑route → check‑in (OTP) → check‑out → notes, with live GPS sharing
- Earnings & payouts, availability editor, profile, safety reports

**Shared / realtime**
- **Chat** per booking: text + images/files/voice notes, reactions, typing, read receipts
- **Voice calling** (WebRTC, audio‑only) with incoming‑call overlay
- Push notifications (FCM)
- Light + dark themes, English + Urdu

---

## Tech stack

- **Flutter** (Dart 3) · **Riverpod 3** (Notifier / FutureProvider) · **go_router**
- **Dio** (REST, token refresh) · **socket_io_client** (realtime) · **flutter_webrtc** (calls)
- **firebase_core / firebase_messaging** (FCM) · **webview_flutter** (keyless Google‑Maps embed) · **geolocator**
- **image_picker / file_picker** (chat media) · **url_launcher** · **pinput‑free** custom OTP field

---

## Project layout

```
lib/
  app/            # router, root app widget
  core/           # theme, i18n, network (dio), session, realtime (socket), push, location, config
  features/
    auth/  customer/  caregiver/  chat/  calling/  support/  settings/
  shared/         # design-system widgets (AppText, AppButton, AppScreen, MapEmbed, …)
assets/
  i18n/en  i18n/ur # translation namespaces (one JSON per namespace per locale)
  fonts/ icon/
docs/
  p4-contracts.md # backend REST + socket contracts (chat, calling, ETA, notifications)
```

---

## Getting started

### 1. Prerequisites
- Flutter SDK (Dart 3), Android SDK **platform 37** installed (`compileSdk = 37`)
- An Android device/emulator (min SDK 26)

### 2. Firebase config (not committed — you must add these)
For security, the Firebase config files are **git‑ignored** and are **not** in this repo. Obtain them from the Firebase project (`caresaath-2e460`) and place:

| File | Path |
|------|------|
| `google-services.json` | `android/app/google-services.json` |
| `GoogleService-Info.plist` | `ios/Runner/GoogleService-Info.plist` |
| `firebase_options.dart` | `lib/firebase_options.dart` (generate with `flutterfire configure`) |

> These contain **client** Firebase keys (not secrets), but keep them out of source control and **restrict the API key** (package name + SHA‑1) in Google Cloud Console.

### 3. Install & run
The app talks to the **live** backend only — there is no in-app mock/fixture layer. Copy the config template and fill in the API access key:

```bash
flutter pub get
cp config/env.example.json config/env.json   # Windows: copy the file in Explorer
# edit config/env.json → set API_ACCESS_KEY
flutter run -d <device> --dart-define-from-file=config/env.json
```

`config/env.json` is git‑ignored. The key is sent as the `x-api-key` header (REST) and `apiKey` query param (Socket.IO).

### 4. Point at a different backend
`lib/core/config/env.dart` defaults to the Render deployment for every build mode. Override with the config file or a direct define:
```bash
flutter run --dart-define=API_BASE_URL=https://your-host/api/v1 --dart-define=API_ACCESS_KEY=...
```
The Socket.IO gateway is reached at the same host **origin** (the `/api/v1` suffix stripped).

### 5. Build a release APK
```bash
flutter build apk --release --dart-define-from-file=config/env.json
```

---

## Localization

Strings live in `assets/i18n/<locale>/<namespace>.json` and are looked up with `t('namespace.key')` via `translateProvider`. Urdu (`ur`) deep‑merges over English (`en`), so any untranslated key falls back to English. Add a namespace by creating its EN/UR JSON files and listing it in `kMessageNamespaces` (`lib/core/i18n/messages.dart`).

---

## Notes

- **Android install on Xiaomi/MIUI:** enable Developer options → *Install via USB* (and *USB debugging (Security settings)*) or the install is refused (`INSTALL_FAILED_USER_RESTRICTED`).
- Backend API & socket contracts are documented in [`docs/p4-contracts.md`](docs/p4-contracts.md).
