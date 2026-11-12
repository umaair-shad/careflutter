# Caregiver + Public/Auth/Legal — Feature-Parity Gap (Web → Flutter)

Deep audit comparing the **Next.js web app** (source of truth) against the **Flutter app** for the
caregiver side plus the public/auth/legal pages. Only items the web has that the Flutter app is
**missing or materially simpler** are listed. Severity: **High** (core function / money / safety),
**Medium** (meaningful feature gap), **Low** (polish / marketing).

Web source: `careSath/frontend/src/app/caregiver`, `src/features/caregiver`, `src/app/{about,contact,privacy,terms}`.
Flutter source: `careflutter/lib/features/{caregiver,auth,support}/ui`.

---

## TOP-LEVEL SUMMARY

### Missing pages (no Flutter screen at all)
| Web page | Flutter | Severity | Notes |
|---|---|---|---|
| `/privacy` (`app/privacy/page.tsx`) | **NONE** | High | No privacy screen and the signup "terms" link is dead text (no tap, no nav). App-store compliance risk. |
| `/terms` (`app/terms/page.tsx`) | **NONE** | High | Same — no terms screen; signup checkbox links to nothing. |
| `/about` (`app/about/page.tsx`) | **NONE** | Low/Med | Marketing/trust content (verification, safety, Pakistan, roadmap). Not app-critical. |
| `/contact` (`app/contact/page.tsx`) | **Partial** → `support/help_screen.dart` | Low | help_screen covers phone/WhatsApp/email + FAQ. Missing the per-channel split (support vs caregiver-onboarding vs press) and the "not an emergency service / call 1122" notice. |
| Landing `/` (`app/page.tsx`) | `auth/welcome_screen.dart` (not audited in depth) | Low | Mobile uses a welcome screen instead of a marketing landing; acceptable. |

> `/login` and `/signup` **do** exist in Flutter (`auth/login_screen.dart`, `auth/signup_screen.dart`).

### Missing per-page items (highest value first)
1. **Requests** — decline-reason dialog, pending/**history** tabs, respond countdown, returning/ASAP/recurring/promo/**you-earn** badges, auto-route into visit on accept. (High)
2. **Availability** — multiple time windows/day + add/remove, copy-Mon-to-weekdays, **Blocked dates / time-off** section (add/list/remove). (High)
3. **Profile** — email, min/max rate bracket, years, license-expiry, service-cities edit, app language, **photo upload**, CNIC, commission, approved/reverify dates, **documents list + uploader**, strikes warning. (High)
4. **Earnings** — **withdraw amount entry** + half/full (app withdraws full only), paidOut & commission stat cards, payout **receipt** download, **confirm-received / report-not-received**, **edit/delete** account, account-number validation + bank picker. (High)
5. **Visit detail** — **SOS** button, **Report issue** + **Raise dispute** dialogs, **GPS** check-in (app is OTP-only), OTP-fallback checkout, note templates + counter, elapsed timer, **family review** display, cash-payment confirm. (High/Med)
6. **Visits list** — all/upcoming/past tabs, date filter, search. (Medium)
7. **More** — live-location sharing toggle, inline notification-preferences card. (Medium)
8. **Reports** — **Disputes** list (app shows safety reports only). (Medium)
9. **Onboarding** — min/max rate, license-expiry, multi-city, Lahore sub-areas + radius, weekly hours, certificate doc type. (Medium)
10. **Status** — rejected / suspended states (reason, strikes), details card, doc re-upload. (Medium)
11. **Today** — dedicated next-visit card with directions, respond countdown. (Low/Med)

---

## PER-PAGE DETAIL

### 1. Today — web `(app)/page.tsx` → `today_screen.dart`
Web inputs/sections: active-visit banner; **Next visit** card (patient, service, time, address, **Directions** maps link, Open visit); Requests count card w/ **RespondCountdown**; Earnings card; Today's schedule list.
Flutter has: greeting hero, balance card (available + pending/lifetime/visits ministats), 2 metric cards (today's visits, new requests), quick actions, active-visit card, today schedule.

**MISSING IN APP**
- Dedicated **Next-visit** card with **Directions** (maps) + Open-visit CTA — the app only surfaces the active visit and a flat schedule list. (Low/Med)
- **Respond countdown** on the requests tile (web shows soonest `respondBy` timer). (Low)
- Address line on schedule rows (web next-visit shows address). (Low)

### 2. Requests — web `(app)/requests/page.tsx` → `requests_screen.dart`
Web: **FilterTabs** pending/history; `RequestCard` with RespondCountdown, returning-vs-new-customer badge, **ASAP/immediate** badge, per-visit price, recurring schedule (weekdays + date range), promo/discount badge, **"You earn" commission** badge; **DeclineDialog** (reason chips `notAvailable/tooFar/outsideSpecialty/fullyBooked` + free-text note, max 500); Accept **auto-starts travel for immediate bookings and routes into the visit**. History **DataTable** with status filter + search.

**MISSING IN APP** (app is a flat pending-only list with plain Accept/Decline toasts)
- **Decline reason dialog** (chips + note) — app declines with no reason. Backend `declineBooking` accepts an optional reason. (High)
- **History tab** + responded-requests table w/ status filter. (High)
- **Respond countdown** timer per card. (High)
- **Returning / new-customer** badge, **ASAP** badge, **recurring** schedule block, **promo** badge, **"You earn (commission %)"** badge. (High)
- Per-visit **net earnings** calc (rate − discount − commission). App shows raw `rateSnapshot` only. (Med)
- **Auto-route into the visit on accept** (+ auto en-route for immediate). App just invalidates the list. (High)

### 3. Visits — web `(app)/visits/page.tsx` → `visits_screen.dart`
Web: DataTable with columns (patient/address, service, date, time, status); **tab Select** all/upcoming/past; **DatePicker** on-date filter + clear; **search**.

**MISSING IN APP** (app = upcoming/past sections only)
- **All / Upcoming / Past** tab switch. (Medium)
- **Date filter** (visits on a chosen day). Backend `listVisits(date:)` supported. (Medium)
- **Search** box. (Low/Med)

### 4. Visit detail — web `(app)/visits/[id]/page.tsx` (+ `visit-flow`, `safety-actions`, `cash-payment`, `doctor-orders`) → `cg_visit_detail_screen.dart`
Web surfaces: header w/ returning badge; **SOS** button (active); 4-step stepper (travel→check-in→check-out→note); **Start travel** + Directions; **Check-in GPS _or_ family-code OTP** (tabbed); in-progress **elapsed timer**; **Check-out GPS _or_ OTP**; **Note form** with prompt chips (vitals/medication/care/observations/advice) + 4000 char counter + payment-required gate; completed state with note + **family review stars/comment**; patient card (medical context, prescriptions viewer); **family/customer card + "Message customer"**; address map + directions; booking service/type card; **other-visits-with-this-customer** history; status timeline; **Report issue** + **Raise dispute** rows; **Cash payment** confirm + receipt; doctor orders.

Flutter has: teal hero w/ status, patient card + map + navigate, prescriptions (copy link), vertical step tracker, lifecycle CTA, add-note dialog, visit note card, **medical orders**, **call button**.

**MISSING IN APP**
- **SOS emergency button + dialog** (shared SOS, posts GPS + note). Backend `safetyApi.sos`. (High — safety)
- **Report issue** dialog (priority + description). (High)
- **Raise dispute** dialog. Backend `disputesApi.raise`. (Med)
- **GPS check-in** path — app forces **OTP-only** check-in; no "check in by location" option. (High)
- **OTP-fallback checkout** — app checkout is a plain GPS confirm dialog; no family-code fallback when GPS unavailable. (Med)
- **Note templates / prompt chips + character counter** — app note is a single free-text field. (Low/Med)
- **Elapsed timer** while in progress. (Low)
- **Family review** (stars + comment) on completed visits. (Med)
- **"Message customer"** link + family/customer card. (Med — app relies on the global call button instead of chat deep-link.)
- **Booking service/type card** and **other-visits-with-customer** history list + returning badge. (Low/Med)
- **Status timeline** as a separate list (app folds times into the tracker — acceptable). (Low)
- **Cash payment** confirm + receipt. (Low — web `cash-payment.tsx` itself renders nothing today because the visit payload lacks a payment id; not functional on either side.)

### 5. Earnings — web `(app)/earnings/page.tsx` (+ `payout-account-form`) → `earnings_screen.dart`
Web: gradient available-hero + Withdraw; **4 stat cards** (pending, **paid out**, total, **commission**); payout **history** rows with **status badge + receipt download + confirm-received / report-not-received (note)** for TRANSFERRED; **accounts** list with **edit + delete**; **RequestPayout modal** = amount **Input** (Rs) + **half/full** quick buttons + account Select; **PayoutAccountForm** = type toggle, **provider Select** (searchable **bank list** / wallet list), account title, **IBAN/wallet-number input with validation** (PK IBAN regex, PK mobile parse), edit keeps existing number.

Flutter: hero + request-payout; **2 stat cards** (total earned, pending); accounts list (view only); recent payouts (view only); request-payout dialog = **account select only, withdraws full available** (no amount field); add-account dialog = **free-text** provider/title/number, no validation, no bank dropdown.

**MISSING IN APP**
- **Withdraw amount entry** + **half/full** quick-fill — app can only withdraw the full available amount. (High)
- **Paid-out** and **Commission (lifetime)** stat cards (app shows 2 of 4). (Med)
- Payout **receipt** download (`payoutReceipt`). (Med)
- **Confirm-received** / **report-not-received (with note)** on TRANSFERRED payouts (`confirmPayoutReceived`, `reportPayoutNotReceived`). (High — money reconciliation)
- Payout-account **edit** and **delete**. (Med)
- Account-number **validation** (IBAN / PK mobile) and **bank/wallet provider dropdown** — app accepts free text. (Med)
- Payout **status badge** on history rows (app shows status but not the full web status set styling incl. requested/processing). (Low)

### 6. Availability — web `(app)/availability/page.tsx` (+ `available-now-card`) → `availability_screen.dart`
Web: summary header; **Available-now** card (approved only); **WeeklyEditor** with **multiple time windows per day** (add window / remove window), per-day validation (overlap/order), **"Copy Monday → Tue–Fri"**, sticky save w/ dirty state; **BlockedDates / time-off** card (from/to DatePicker + reason Input, add, list blocks, remove).

Flutter: available-now switch; 7 day rows each with a **single** start/end window; save.

**MISSING IN APP**
- **Multiple windows per day** + add/remove window. App is one window per day. (High — a caregiver with a split schedule can't represent it.)
- **Copy Monday to weekdays** shortcut. (Low)
- **Blocked dates / time-off** entirely absent — add date range + reason, list, delete. Backend `addBlock`/`deleteBlock` exist. (High)
- Per-day overlap/duplicate validation (app only checks end>start). (Low)
- Dirty/unsaved indicator + sticky save bar. (Low)

### 7. Profile — web `(app)/profile/page.tsx` (+ `documents-panel`, `profile-photo`, `service-areas-card`) → `cg_profile_screen.dart`
Web **ProfileForm** fields: full name, **email**, specialty, rate, **min rate**, **max rate** (bracket), **years experience**, **license-expiry date** (PMDC/PNC), **service cities (MultiSelect)**, bio, **app language**. Plus: **photo upload** (camera, type/size validation); credentials card (license #, body, **CNIC**, **commission %**, **approved date**, **reverify-due date**); **documents list + uploader**; **ServiceAreas** card; **strikes warning** banner; verified/tier/rating badges.

Flutter edit mode: **specialty, rate, bio only**. View: hero (name/specialty/rating), rate + experience tiles, license #/body, bio, service-area chips (read-only).

**MISSING IN APP**
- Edit **email**, **min/max rate bracket**, **years experience**, **license-expiry date**, **service cities**, **app language**. (High — the app can only change 3 of ~11 fields; backend `updateProfile`/`meApi.update` accept all of these.)
- **Profile photo upload** (`uploadPhoto`). (High)
- Credentials: **CNIC**, **commission %**, **approved date**, **reverify-due date**. (Med)
- **Documents list + uploader** on profile. (Med)
- **Service-areas management** card (view/edit areas + radius). (Med)
- **Strikes warning** banner. (Med)
- Verified / **tier** badge, rating-count badge. (Low)

### 8. More — web `(app)/more/page.tsx` → `more_screen.dart`
Web: profile summary; secondary nav links; inline **language toggle**; **location-sharing switch**; **NotificationPrefsCard** (channel prefs inline); sign out.

Flutter: profile summary; nav rows (earnings, availability, profile, reports, notifications, **settings**, **help**); sign out.

**MISSING IN APP**
- **Location-sharing toggle** on the menu. (Medium — drives live-location for immediate bookings.)
- **Inline notification-preferences** card (app defers to `/settings`). (Low/Med)
- Inline **language toggle** (app likely under /settings). (Low)

### 9. Notifications — web `(app)/notifications/page.tsx` → `cg_notifications_screen.dart`
Largely at parity (PUSH feed, tones, new/seen highlighting, deep-links). No significant gap flagged. (Low)

### 10. Reports — web `(app)/reports/page.tsx` → `reports_screen.dart`
Web shows **two** lists: **Safety reports** (priority + status + view-visit) **and Disputes** (raised-by, status, resolution note, view-visit). Report/dispute creation lives in the visit-detail dialogs.

Flutter shows **safety reports only**, and **adds a create "Report an issue" dialog** on this screen (visit picker + priority + description).

**MISSING IN APP**
- **Disputes list** (status, resolution note, link to visit). Backend `disputesApi.list`. (Medium)
- Per-report **view-visit** deep-link + incident **source** label. (Low)

### 11. Messages — web `(app)/messages` + `[conversationId]` → `cg_messages_screen.dart`
Both use a shared chat stack (conversations list + thread, media upload, reactions, reply, delete). At parity for this audit. (Low)

### 12. Onboarding — web `(setup)/onboarding/page.tsx` → `onboarding_screen.dart`
Web is a **4-step wizard** (about → credentials → services → documents) with progress stepper: name, CNIC, specialty, **license body**, license #, **license-expiry date**, years, **cities (multi)** + **Lahore sub-areas + service radius**, rate + **min/max bracket**, bio, **weekly hours grid**, document uploader with **LICENSE/CNIC/CERTIFICATE** checklist; submit gated on LICENSE doc.

Flutter is a **single scrolling form**: name, CNIC (formatted), license #, license body, specialty, experience, rate, **single city**, bio, docs (LICENSE + CNIC only).

**MISSING IN APP**
- **Min/max rate bracket**, **license-expiry date**. (Medium)
- **Multiple service cities** + **Lahore sub-areas + radius**. App collects one city. (Medium)
- **Weekly availability** during onboarding. (Low/Med — can be set later.)
- **Certificate** document type (app offers only license + CNIC). (Low/Med)
- Multi-step wizard w/ progress + per-step validation (app validates all at submit). (Low)

### 13. Status — web `(setup)/status/page.tsx` → `status_screen.dart`
Web handles **PENDING / REJECTED / SUSPENDED**: hero per-state, **rejection reason + date**, **suspension strikes**, profile **details card** (specialty/license/rate/cities), **document list + re-upload while pending**, timeline, poll + manual refresh.

Flutter shows a single **"under review"** (PENDING) screen with a 3-step tracker + check-status button.

**MISSING IN APP**
- **REJECTED** state (reason + decided date) and **SUSPENDED** state (strikes). (Medium — a rejected caregiver sees only "under review".)
- **Profile details** card and **document re-upload** on the status screen. (Medium)

### 14. Shell / nav — web `features/caregiver/components/shell/{app-shell,nav}` → `caregiver_shell.dart` + `more_screen.dart`
Web mobile bottom nav: **Today, Requests, Visits, Earnings, More** (+ desktop sidebar with grouped sections, collapse, notification bell, request/unread count badges, profile menu, language toggle).
Flutter bottom nav: **Today, Requests, Visits, Messages, More** (Earnings moved into More).

**MISSING IN APP**
- **Unread / pending-request count badges** on tabs (web shows danger-dot counts on Requests + Notifications). (Medium)
- Top-bar **notification bell** with dropdown (app has a bell button on Today only → full-screen list). (Low)
- Earnings as a first-class tab (app relegates it to More; design choice). (Low)

---

## PUBLIC / AUTH / LEGAL

- **`/privacy`, `/terms`** — **absent** in Flutter. The signup screen renders a styled "terms" link that has **no tap handler and navigates nowhere** (`signup_screen.dart` `_TermsCheck`). The checkbox gates signup but points to no document. **High** (store compliance).
- **`/about`** — absent; marketing/trust content (verification steps, safety, built-for-Pakistan, roadmap). **Low/Med**.
- **`/contact`** — replaced by `help_screen.dart` (phone/WhatsApp/email + FAQ accordion + version). Missing: per-channel split (support / caregiver onboarding / business-press) and the **"not an emergency service — call 1122"** notice. **Low**.
- Landing `/` — replaced by a welcome screen (acceptable for a mobile app). **Low**.
- `/login`, `/signup` — present in Flutter. (Not deeply audited here; OTP auth confirmed working per repo history.)

---

## BACKEND AVAILABILITY NOTES (for the missing features)
All of the following endpoints the web uses **already exist** and are reachable from the Flutter API layer or trivially addable — the gap is UI, not backend:
- Time-off blocks: `availabilityApi.addBlock` / `deleteBlock`.
- Rate bracket & full profile edit: `profileApi.update` (min/max rate, cities, experience, license expiry), `meApi.update` (email, name, language).
- Profile photo: `profileApi.uploadPhoto`; documents: `uploadDocument` (already used in onboarding).
- Payouts: partial amount `requestPayout({amount})`, `payoutReceipt`, `confirmPayoutReceived`, `reportPayoutNotReceived`; account `updateAccount` / `deleteAccount`.
- Safety/dispute: `safetyApi.sos`, `safetyApi.report`, `disputesApi.raise` / `disputesApi.list`.
- Check-in GPS: `visitsApi.checkIn({method:"GPS"})` + `checkInOtp` for checkout fallback.
- Decline reason: `declineBooking(id, reason)`.
- **Not functional today (skip):** cash-payment confirm — the caregiver visit payload does not return a payment id, so `cash-payment.tsx` renders nothing on web too.
