# CareSaath Flutter — Per-Screen QA Audit (UI / State / Navigation / Logic)

Scope: every file in `lib/features/*/ui/` plus `lib/app/router.dart`. Read-only audit.
Date: 2026-11-12.

## Summary

The screens are, on the whole, in good shape: every async screen has loading /
error / empty handling, routes referenced via `context.push/go` are all
registered, the `authRedirect` allowlist does not block any pushed route, and
Timers / StreamSubscriptions / controllers are cancelled in `dispose` with
`mounted` guards after awaits. **No Critical crash/blank-screen bugs were found.**

The real problems are: (1) a large, systemic **i18n gap in the whole auth +
splash flow and the caregiver bottom-nav** (hardcoded English despite the EN/UR
requirement), (2) two **unreachable edit flows** (patient & address editing are
wired in the screens but never passed by the router), and (3) a **dead email
field** on Edit Profile.

Severity: Critical = crash / blank / broken core action · High = broken feature
or clear visual break · Medium = polish.

---

## Navigation / routing (`lib/app/router.dart`)

### PatientsScreen — tapping a patient does nothing (edit unreachable) — **High**
- `router.dart:112-117` builds `PatientsScreen(onAddPatient: …)` but never
  passes `onOpenPatient`.
- `patients_screen.dart:105` wires the card tap to `onOpenPatient?.call(id)`,
  which is null → **no-op**. `PatientFormScreen` fully supports editing
  (`existing` param, and `/customer/patient-form` accepts `extra: PatientProfile`),
  but nothing ever opens it for an existing patient.
- Fix: in the router, pass
  `onOpenPatient: (id) => c.push('/customer/patient-form', extra: <the patient>)`.
  Because the route takes the whole `PatientProfile` as `extra`, either look it
  up from `customerPatientsProvider` before pushing, or change the screen to pass
  the `PatientProfile` object through its callback.

### AddressesScreen — tapping an address does nothing (edit unreachable) — **High**
- Same class of bug. `router.dart:123-128` passes only `onAddAddress`;
  `addresses_screen.dart:78` calls `onOpenAddress?.call(id)` which is null.
- `AddressFormScreen` supports editing via `existing` / `extra: Address`, but it
  is never reached for an existing address.
- Fix: wire `onOpenAddress` in the router the same way as patients.

### (Vestigial, not a bug) `VisitsScreen.onOpenVisit`
- `visits_screen.dart` declares `onOpenVisit` (never passed by the router), but
  the card tap uses `context.push('/caregiver/visit/${v.id}')` directly
  (`visits_screen.dart:196`), so it works. The `onOpenVisit` param is dead code —
  safe to remove.

### Routes & redirect — clean
- All `context.push/go` targets across customer & caregiver screens resolve to
  registered routes. `authRedirect` allows `/settings`, `/help`, `/chat*` and
  any route nested under the role home, so no pushed route bounces.

---

## State / logic bugs

### EditProfileScreen — email field is collected but silently discarded — **High**
- `edit_profile_screen.dart:43` creates `_email`, line 105-111 renders it, but
  `_save()` (55-85) never reads `_email.text`, and `UpdateProfileInput`
  (`customer/domain/profile.dart`) has **no email field** (confirmed: no `email`
  in that file). The value is also never prefilled from `me`.
- Effect: the user types an email, taps Save, and it is dropped with no feedback.
- Fix: either remove the email field, or add `email` to `UpdateProfileInput` /
  `PATCH /customer/me` and prefill + send it.

### CaregiverProfileScreen — favourite (heart) button is a no-op — **Medium**
- `caregiver_profile_screen.dart:124-127`: `IconButton(onPressed: () {} …)` for
  the heart/wishlist action. Tapping does nothing.
- Fix: implement favouriting or remove the button until it is backed.

### ReportsScreen — safety report requires manually typing a visit UUID — **Medium**
- `reports_screen.dart:289-294`: the "Visit ID" is a free-text field the
  caregiver must fill with a raw UUID. Compare `disputes_screen.dart`, which
  picks the visit from a list. Functional but effectively unusable in practice.
- Fix: replace with an `AppSelectField` populated from the caregiver's visits.

### (Polish) Star rating ternary has identical branches — **Low**
- `visit_detail_screen.dart:473-475` and `:1067-1073`, plus
  `_ReviewCard`: `i <= rating ? LucideIcons.star : LucideIcons.star` — both
  branches are the same glyph; only the colour differs, so "empty" stars render
  as grey **filled** stars rather than hollow outlines.
- Fix: use an outline icon (e.g. `LucideIcons.star` filled vs a star-off/outline)
  for the empty state.

---

## i18n gaps (hardcoded English not wrapped in `t('…')`)

The auth/splash feature and the caregiver tab bar were not localized, while the
rest of the app (p4Customer/p4Caregiver/p4Chat/p4Misc) is thorough. This is the
single biggest cluster of issues.

### Auth + splash flow — **High** (entry screens, user-facing)
- `welcome_screen.dart`
  - `:42-43` **main CTA** `'Continue as Care Seeker'` / `'Continue as Care Provider'`
  - `:67` `'HOME HEALTH'`
  - `:113` `'CHOOSE YOUR JOURNEY'` overline
  - `:166` `'Already have an account? '` + `:170` `'Sign In'`
  - `:408` `'Selected'` badge
- `login_screen.dart`
  - `:69` `'Enter a valid Pakistani mobile number (03xx xxxxxxx)'`
  - `:123` `'Sent to …'`
  - `:130` badge `'Verify your number'` / `'Care at your doorstep'`
  - `:154` `'Enter your mobile number'`
  - `:157` `'We'll text you a one-time code to confirm it's you.'`
- `signup_screen.dart`
  - `:66` `'Please enter your name'`, `:68` `'Enter a valid email'`,
    `:69` `'Enter a valid mobile number'`, `:77` `'Please accept the Terms & Privacy Policy'`
  - `:134` `'Sent to …'`, `:136` badge `'Security verification'` / `'Create your account'`
  - `:154-155` `'Full name'` / `'e.g. Sara Khan'`, `:164-165` `'Email (optional)'`
  - `:210` `'Already have an account? Sign in'`
  - `:327/330` `'I agree to the '` / `'Terms & Privacy Policy'`
- `auth_widgets.dart:141` `TermsNote`: `'By continuing you agree to our Terms & Privacy Policy'`
- `splash_screen.dart:32/35/39` `"Couldn't reach CareSaath."` / `'Check your connection and try again.'` / `'Retry'`
- Fix: route all of the above through `translateProvider` keys (the login/signup
  screens already use `shared.login.*` / `mobile.login.*` for *some* strings, so
  add the missing keys to EN + UR).

### Caregiver bottom-nav labels hardcoded — **High** (visible on every caregiver screen)
- `caregiver_shell.dart:31-37`: `const items` with `'Today'`, `'Requests'`,
  `'Visits'`, `'Messages'`, `'More'`. The customer shell localizes these via
  `t('customerA.shell.nav.$k')` — the caregiver shell does not.
- Fix: mirror `customer_shell.dart` and read each label from `t(...)`.

### Reschedule bottom-sheet hardcoded — **High**
- `booking_detail_screen.dart` `_RescheduleSheet`: `:838` `'Pick a new date'`,
  `:862` `'Visit rescheduled'`, `:898` `'Reschedule visit'`, `:901`
  `'Pick a new date and time. Your caregiver is notified.'`, `:907`
  `'Which visit?'` / `'Select a visit'`, `:923` `'New date'`, `:931`
  `'Time window'`, `:982` `'Confirm new time'`. (The slot names at `:965` *do*
  use `t()`, so the gap is inconsistent within the same widget.)
- Fix: add `p4Customer.bookingDetail.reschedule.*` keys and use them.

### Minor i18n — **Medium / Low**
- Currency prefix `'Rs '` is hardcoded in every money formatter
  (`book_screen.dart:162`, `booking_detail_screen.dart:417/432`,
  `caregiver_profile_screen.dart:190`, `payments_screen.dart:51`,
  `today_screen.dart:73`, `requests_screen.dart:55`, `earnings_screen.dart:44`,
  `cg_profile_screen.dart:31`). Acceptable as a symbol, but not localizable.
- Month abbreviations (`Jan…Dec`) are hardcoded English in the date helpers of
  `home_screen`, `bookings_screen`, `booking_detail_screen`, `visit_detail_screen`,
  `notifications_screen`, `payments_screen`, `disputes_screen`, `reports_screen`,
  `earnings_screen`, `visits_screen`, `cg_visit_detail_screen`,
  `cg_notifications_screen` — so dates stay English even in Urdu. Note
  `chat/ui/chat_format.dart` *does* localize months (`p4Chat.time.months.*`); the
  other screens could reuse that approach. (Low — dates still read, just not
  translated.)

---

## Overflow / layout risks — **Low/Medium**

- Header date/time rows lack `Flexible` on the text:
  `visit_detail_screen.dart:790-799` and `cg_visit_detail_screen.dart:696-705`
  (`Icon + AppText(date) + Icon + AppText(time)`, no `Expanded`/`Flexible`, no
  `maxLines`). Date/time strings are short and fixed-format so overflow is
  unlikely today, but a longer localized date would overflow. Low.
- `caregiver_profile_screen.dart:187-197` `_Header` price row:
  `AppText('Rs …') + AppText(perVisit)` inside a `Row` with neither child
  constrained; a long translated "per visit" label could overflow. Low.

Most other Rows correctly use `Expanded`/`Flexible` with `maxLines` + ellipsis.

---

## Consistency (theming) — generally good
- Screens consistently use `context.care.*` tokens and redefine for dark mode;
  the intentional fixed-brand surfaces (`call_screen.dart`, hero bands, bell
  badges) are documented as such. No stray hardcoded `Color(...)` breaking dark
  mode was found in the content screens (the few literal colours in
  `call_screen.dart` are deliberate for the immersive dark call UI).
