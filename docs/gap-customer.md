# Customer-side feature-parity audit — Web (Next.js) vs Flutter

Source of truth: `careSath/frontend/src/app/customer` + `src/features/customer` (+ `src/shared`).
Under test: `careflutter/lib/features/customer/ui` (+ `lib/features/auth` for signup).

Severity key: **High** = whole page / core input / core action missing · **Medium** = a modal, banner, secondary field or filter missing · **Low** = cosmetic / minor.

Backend note: every "missing" feature below that needs an API already has one — the gaps are client-side only (see per-item notes).

---

## TOP-LEVEL SUMMARY

### Missing pages / screens (High)
1. **Emergency Contacts** (`/account/contacts`) — NO Flutter screen at all. Full CRUD on web (list + add + remove, empty-state warning). Backend ready: `GET/POST/DELETE /customer/emergency-contacts` (`backend/src/users/users.module.ts:255-275`). Not reachable from the Flutter account menu or anywhere else.

### Missing whole sub-features (High)
2. **Recurring bookings** — the Flutter Book screen only creates a SINGLE visit. Web offers SINGLE / RECURRING / IMMEDIATE with date-range + weekday multi-select + custom time window.
3. **Prescription upload** — on web you can upload a prescription both at booking time and from Booking Detail. Flutter can only *list* prescriptions (and the tiles aren't even openable); no upload, no view.
4. **Pay-a-visit flow with method choice** — web Visit Detail has a Payment Panel (choose Cash/Card, Stripe checkout, confirm-cash, abandon pending). Flutter can only *confirm* an already-pending cash/card payment on the Payments list; it can't initiate a payment or choose a method.

### Missing per-page items (consolidated, Medium unless noted)
- **Account:** Notification-preferences card (per-channel PUSH/SMS/WhatsApp/EMAIL toggles) — absent. Email field in profile edit — absent (note: appears intentionally dropped per git log).
- **Bookings list:** search box, group filter (active/waiting/past), payment-due badge, caregiver name+avatar on card.
- **Booking Detail:** cancel-reason textarea, payment-due banner + per-visit paid/pending/due badges, waiting-for-caregiver banner + respond countdown, declined notice + "find another", real caregiver card (name/photo/rating/link) + "Message caregiver", address map + open-in-maps.
- **Visit Detail:** Payment Panel (see #4), Report-a-Concern dialog (priority + description), review **comment** field (Flutter is stars-only), Arrival-code notice, caregiver name/rating/profile-link + Message link, "Call 1122", reschedule-from-visit, raise-dispute-from-visit, medical-order PDF download.
- **Payments:** receipt detail modal (caregiver share / commission / gateway ref / receipt no / dates), PDF download, search, status filter, pagination.
- **Find Care:** city filter, DOCTOR specialty filter, pagination, tier badge + verified tag + rate-per-visit on cards; search field looks non-wired.
- **Caregiver Profile:** weekly availability hours, recent-visits-with-this-caregiver, "safe hands" safety card, availableNow badge, tier badge, service-area list.
- **Disputes / Patients / Addresses:** search + filter + pagination (lists); **delete** action on Patients and Addresses (with confirm) is absent in Flutter.
- **Home:** active-visit tracking banner, first-time "no patients" onboarding card, DOCTOR service tile.
- **Everywhere:** Flutter uses a 4-specialty set (NURSING / PHYSIO / POST_SURGERY / ELDERLY) and omits **DOCTOR** in home grid + find-care/emergency filters, even though its detail screens already localize DOCTOR.

### Nav / shell
Web desktop sidebar + mobile bottom-nav expose: Home, Messages, Find Care, Bookings, Emergency, Patients, Addresses, **Contacts**, Payments, Disputes, Notifications, Profile. Flutter bottom-nav (Home / Find Care / Bookings / Messages / Account) + Account menu covers all **except Emergency Contacts** (missing entirely) — High. (Account also adds Settings + Help rows not present on web — extra, fine.)

---

## PER-PAGE DETAIL

### 1. Home — web `(app)/page.tsx` ↔ Flutter `home_screen.dart`
Web: greeting, **active-visit "Track" banner** (links to live visit), emergency CTA, **first-time "add a patient" onboarding card** (when 0 patients), services grid (**5** incl. DOCTOR), upcoming-visits list, header notification bell.
Flutter: greeting hero + bell, search shortcut card, emergency card, services grid (**4**, no DOCTOR), upcoming-visits list.
**MISSING IN APP:**
- Active-visit tracking banner — Medium.
- First-time / no-patients onboarding card + CTA — Medium.
- DOCTOR service tile — Low.

### 2. Account — web `account/page.tsx` ↔ Flutter `account_screen.dart`
Web: avatar + member-since, inline profile form (full name, **email**, language select), **Notification-preferences card** (per-event channel toggles), mobile quick-links.
Flutter: avatar header, menu rows (patients / addresses / payments / disputes; edit-profile / language / settings / help), sign-out.
**MISSING IN APP:**
- Notification-preferences UI (channels per event) — Medium/High (whole card; backend `notificationsApi.prefs/setPref`). Verify it isn't hidden under Flutter `/settings`.
- Email field in profile (web `account` form + `edit_profile` has none) — Medium (git log says deliberately removed — treat as Low/intentional).
- Contacts entry — see Emergency Contacts below.

### 3. Emergency Contacts — web `account/contacts/page.tsx` ↔ Flutter **NONE**
Web: list (avatar, name, tap-to-call phone, remove button), add form (name + phone w/ PK validation), empty-state warning banner.
**MISSING IN APP: the entire screen — High.** Backend ready (`/customer/emergency-contacts`). No Flutter route, provider, domain model, or account-menu entry. (Flutter only references "contacts" as SOS `notifiedContacts` counts.)

### 4. Addresses — web `account/addresses/page.tsx` + `components/forms.tsx` ↔ Flutter `addresses_screen.dart` + `address_form_screen.dart`
Web: DataTable list, **search**, add, edit modal, **delete + ConfirmDialog** ("referenced by bookings" error), empty state. Form: label, city select, address line, map pin with use-my-location **and city-centre fallback pin**.
Flutter: card list, add, edit (full screen; parity form), GPS map.
**MISSING IN APP:**
- Delete address + confirm dialog — Medium (backend `addressesApi.remove`).
- Search box — Low.
- City-centre fallback pin before GPS capture — Low.

### 5. Patients — web `account/patients/page.tsx` ↔ Flutter `patients_screen.dart` + `patient_form_screen.dart`
Web: DataTable, **search**, **relationship filter**, add, edit modal, **delete + ConfirmDialog**, columns age + medical. Form parity (relationship segmented, name, DOB, gender, medical context).
Flutter: card list, add, edit (parity form).
**MISSING IN APP:**
- Delete patient + confirm dialog — Medium (backend `patientsApi.remove`).
- Search box — Low.
- Relationship filter — Low.

### 6. Payments — web `account/payments/page.tsx` ↔ Flutter `payments_screen.dart`
Web: DataTable, **search**, **status filter**, **pagination**, **Receipt modal** (amount, status, method, visit date, **caregiver share**, **commission**, **gateway ref**, paid-at, created-at, **receipt no**, pending note, view-visit link, **Download PDF**).
Flutter: card list with inline **confirm-cash / confirm-card** action + confirm dialog (this is an *extra* vs the web list — keep it).
**MISSING IN APP:**
- Receipt detail modal (full breakdown) — Medium (backend `paymentsApi.get`).
- Download PDF receipt — Medium (backend `paymentsApi.receipt`).
- Search / status filter / pagination — Low.

### 7. Disputes — web `account/disputes/page.tsx` ↔ Flutter `disputes_screen.dart`
Web: DataTable (date / description / status / resolution), **search**, **status filter** (ALL/OPEN/RESOLVED), **pagination**, row → visit. (Raising happens on the Visit page, not here.)
Flutter: dispute cards + **Raise-dispute bottom sheet** (visit select + description) — an *extra* vs web list.
**MISSING IN APP:**
- Search / status filter / pagination — Low.
- Row tap → open related visit — Low.

### 8. Bookings list — web `bookings/page.tsx` ↔ Flutter `bookings_screen.dart`
Web: DataTable, **search**, **group filter** (all/active/waiting/past), **pagination**, columns: caregiver (avatar + name), patient/service, schedule (recurrence weekdays), status + **payment-due badge**.
Flutter: card list (service icon, status chip, date + time, visit count). No caregiver, no patient.
**MISSING IN APP:**
- Search — Medium.
- Group / status filter — Medium.
- Payment-due badge — Medium.
- Caregiver name + avatar (and patient) on card — Medium.
- Pagination — Low.

### 9. Booking Detail — web `bookings/[id]/page.tsx` ↔ Flutter `booking_detail_screen.dart`
Web: header + status pill, **cancel with reason textarea** (AlertDialog), **waiting-for-caregiver banner + RespondCountdown**, **declined notice + "find another"**, **cancelled notice**, **payment-due banner ("Pay now")**, visits list with **per-visit paid/pending/due badges** + per-visit **reschedule**, **prescriptions upload + view (FileViewer)**, caregiver card (**name, rating, link to profile, "Message caregiver", repeat-visits badge**), address (**LocationMap + open-in-maps**), price breakdown.
Flutter: summary card (total + discount), cancelled-reason notice, schedule info, patient tile, address tile (no map), **generic** caregiver tile ("assigned caregiver" — no name/photo/rating/message), visits list (status only), prescriptions **list only (not openable, no upload)**, reschedule bottom sheet, cancel (**no reason input**).
**MISSING IN APP:**
- Prescription **upload** — High (backend `bookingsApi.uploadPrescription`).
- Prescription **view/open** (tiles aren't tappable; no file viewer) — Medium.
- Cancel-reason textarea — Medium.
- Payment-due banner + per-visit paid/pending/due badges — Medium.
- Waiting-for-caregiver banner + respond-by countdown — Medium.
- Declined notice + "find another caregiver" link — Medium.
- Real caregiver card (name/photo/rating/profile link) + **Message caregiver** link — Medium.
- Address map + open-in-maps — Low.
- Repeat-visits-with-caregiver badge; "view note" affordance — Low.
(Flutter reschedule uses fixed slots; web reschedule is a date+time dialog — roughly equivalent.)

### 10. Find Care — web `caregivers/page.tsx` + `components/caregiver-bits` ↔ Flutter `find_care_screen.dart`
Web: specialty FilterTabs (incl. **DOCTOR**), **city select**, **pagination**, result count, cards with **tier badge + verified tag + rating + rate-per-visit**, geo-narrowed by saved address.
Flutter: search field, specialty chips (**no DOCTOR**), cards (name, specialty, experience, rating).
**MISSING IN APP:**
- City filter — Medium.
- DOCTOR specialty filter — Low.
- Pagination (loads 30) — Low.
- Tier badge + verified tag on card — Low.
- Rate-per-visit on card — Low.
- Search field present but has **no onChanged handler — likely non-functional** — Low (verify/wire).

### 11. Caregiver Profile — web `caregivers/[id]/page.tsx` ↔ Flutter `caregiver_profile_screen.dart`
Web: header (avatar, name, specialty, **availableNow**, **tier badge**, rating, **visits-together**, rate), **license-verified card**, experience / **cities / service-areas**, bio, **weekly availability hours (per day)**, Book CTA, **"you're in safe hands" card** (identity / notified / SOS), **recent visits with this caregiver**.
Flutter: header (photo, specialty pill, name, rate), stat row (experience / reviews / rating), bio, license card, pinned Book bar.
**MISSING IN APP:**
- Weekly availability hours (per-day schedule) — Medium.
- Recent-visits-with-this-caregiver list — Medium.
- "Safe hands" safety reassurance card — Low.
- availableNow badge — Low.
- Tier badge — Low.
- Service-area / cities-covered list — Low.
- Visits-together badge — Low.

### 12. Book a visit — web `caregivers/[id]/book/page.tsx` ↔ Flutter `book_screen.dart`
Web: 4-step wizard (who / where / when / review). Who: patient choice (shows medical context) + add inline. Where: address choice + **out-of-area warning** + add inline. When: **IMMEDIATE / SINGLE / RECURRING** toggle; SINGLE = date + **custom time window (from/to pickers)**; RECURRING = **start+end date range + weekday multi-select** + time window + **off-hours warning** + visit-count summary. Review: summary, **prescription upload**, **promo code (apply + quote + discount)**, price breakdown.
Flutter: single screen — patient chips + add, address column + add, 14-day date strip, **4 fixed time slots**, flat total, confirm. **SINGLE visit only.**
**MISSING IN APP:**
- **RECURRING** booking (date range + weekday select) — High.
- **IMMEDIATE / ASAP** booking type — Medium.
- Custom time-window picker (exact from/to) vs 4 fixed slots — Medium.
- Prescription upload at booking — Medium.
- Promo code apply + discount — Medium.
- Out-of-area address warning — Low.
- Off-hours warning — Low.
- Patient medical-context preview in choice — Low.
- Price breakdown with discount / per-visit × count — Low.

### 13. Visit Detail — web `visits/[id]/page.tsx` + `components/visit-panels.tsx` ↔ Flutter `visit_detail_screen.dart`
Web: header + status badge (pulse while active), SOS button, **VisitTracker**, **LiveLocationMap** (ETA), **ArrivalCodeNotice**, **PaymentPanel** (choose Cash/Card, Stripe checkout, confirm-cash, abandon), visit note, **MedicalOrders + PDF download**, **ReviewPanel (stars + comment)**, caregiver card (**name/rating/profile-link/Message/check-ID**), dispute items, status-history, action rail (**reschedule-this / Call 1122 / Report Concern / Raise Dispute**).
Flutter: status tracker (with timestamps), on-the-way live map + ETA, caregiver **audio call** (extra), **SOS sheet** (note + confirm + who-notified) (extra depth), generic caregiver tile, patient tile, visit note, medical orders (no PDF), review via **star-only** picker (completed).
**MISSING IN APP:**
- **Payment Panel** — initiate/pay a visit + method choice (Cash/Card) — Medium/High (Flutter can only confirm pre-pending payments on the Payments list).
- Review **comment** field (Flutter rate picker is stars only) — Medium.
- Report-a-Concern dialog (incident priority + description) — Medium (backend `visitsApi.report`).
- Arrival-code notice — Low/Medium.
- Caregiver name/rating/profile-link + **Message caregiver** link — Medium.
- Reschedule-this-visit action — Low (exists on Booking Detail).
- Raise-dispute-from-visit — Low (exists on Disputes screen).
- "Call 1122" emergency link — Low.
- Medical-order PDF download — Low.
(Flutter *adds* a direct audio call to the caregiver + a richer SOS success state — both good, keep.)

### 14. Notifications — web `notifications/page.tsx` ↔ Flutter `notifications_screen.dart`
Web: list (tone dot, new highlight, relative time, tappable → target), PUSH-only filter, "seen" tracking.
Flutter: list (unread dot/highlight, relative time) + **Mark-all-read** action (an extra vs web).
**MISSING IN APP:**
- Per-notification deep-link navigation on tap (web rows link to the target; Flutter cards are static) — Low/Medium (verify tap handling).

### 15. Emergency ("need care now") — web `emergency/page.tsx` ↔ Flutter `emergency_screen.dart`
Web: disclaimer, address select (or single-address hint), **specialty FilterTabs incl. DOCTOR**, nearby cards with **tier badge, verified tag, rating, rate-per-visit**, distance+ETA, Book-now → book?immediate=1.
Flutter: disclaimer banner, patient + address chips, **use-my-location GPS override + map** (extra), specialty chips (**no DOCTOR**), nearby cards (distance, ETA, available-now) → onBook.
**MISSING IN APP:**
- Rating / tier badge / verified tag / rate-per-visit on nearby cards — Low/Medium.
- DOCTOR specialty filter — Low.
- Book-now goes through the standard Book flow, not an immediate booking (ties to the missing IMMEDIATE type) — Medium.
(Flutter *adds* live-GPS origin + map preview — good.)

### 16. Messages (inbox + thread) — web `messages/*` ↔ Flutter `messages_screen.dart`
Both use a shared chat module (web `@shared/chat/messages-shell`, Flutter `chat/ui/conversations_list`). Inbox + conversation screen present on both. **No notable customer-specific gap found** (deeper chat-feature parity is out of scope of this customer audit).

### 17. Signup — web `customer/signup` → `/signup` (`app/signup/signup-form.tsx`) ↔ Flutter `auth/ui/signup_screen.dart`
Web: role toggle (I need care / I provide care), full name, email (optional), phone, OTP verify, phone/email precheck (reject taken number before OTP).
Flutter: role pill, full name, email (optional), phone (PK), **terms checkbox**, OTP verify.
**MISSING IN APP:**
- Signup precheck for already-registered phone/email before sending OTP — Low (backend `authApi.signupPrecheck`; Flutter surfaces the clash after OTP request instead).
Otherwise at parity.

---

## Notes / verify
- Flutter `patients_screen` / `addresses_screen` pass `onAddPatient`/`onOpenPatient` as `// TODO(route)` callbacks — confirm the host actually wires add/edit navigation (forms exist as full screens).
- Confirm whether Notification-preferences live under Flutter `/settings` (account menu "Settings" row) before treating as fully missing.
- The DOCTOR specialty is consistently dropped from Flutter's *filter/grid* lists but supported in detail/label code — a quick, high-value consistency fix.
