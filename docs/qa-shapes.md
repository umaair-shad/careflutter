# QA — Request/Response data-shape audit (Flutter ⇄ NestJS backend)

Scope: domain `fromJson`/`toJson` in `lib/features/*/domain/*.dart` vs the backend's actual
response shaping (`*.module.ts` services/`select`/`include`, `present*()` helpers, Prisma scalar
types, enums in `generated/prisma/enums.ts`), cross-checked against the RN TS types in
`carenative/src/api/types/*`.

Method note: Prisma `Decimal` columns serialize to JSON **strings** (`Decimal.toJSON()`), and money
columns are Prisma `Int` → JSON **numbers** (paisa). The Flutter models mostly handle this correctly
(`ratingAverage`, lat/lng read as `String`; money read as `num.toInt()`), so those are **not** bugs.
Only the genuine mismatches are listed below. Fields that already match are omitted.

---

## CRITICAL (crash / parse-fail on a core flow)

### C1. Caregiver visit detail — `customer.phone` is stripped by the backend but required non-null in Flutter
- **Endpoint:** `GET /caregiver/visits/:id` and `POST /caregiver/visits/:id/note`
- **Model:** `lib/features/caregiver/domain/visit.dart` → `CustomerRef.fromJson` (used by `CaregiverVisitDetail`)
- **Flutter expects:** `phone: j['phone'] as String` (non-null), plus `id`/`fullName` non-null.
- **Backend sends:** `visits.module.ts` `omitCustomerPhone()` deletes `phone` from the customer object
  for every caregiver-facing visit response (privacy: caregiver never sees the customer's number).
  Response customer = `{ id, fullName, email }` — **no `phone` key**.
- **Consequence:** `null as String` throws `TypeError` → the whole visit-detail parse fails every time
  a caregiver opens an assigned visit or submits a note. Core caregiver flow is broken.
- **Note:** The RN type (`caregiver.ts` `CaregiverVisitDetail.customer: { id, phone, fullName }`) also
  declares `phone`, but TS doesn't enforce it at runtime (undefined, unused) — only Dart's non-null
  cast crashes. The customer-side `CustomerRef` in `lib/features/customer/domain/refs.dart` is lenient
  (`phone as String? ?? ''`) and does not crash; the caregiver-side copy is the problem.
- **Fix:** In caregiver `CustomerRef.fromJson`, make phone nullable:
  `phone: j['phone'] as String? ?? ''` (and ideally the field `String?`).

---

## HIGH / MEDIUM (wrong data shown, or latent/feature-level break)

### H1. Public caregiver profile — Flutter expects `licenseNumber`, backend never sends it
- **Endpoint:** `GET /caregivers/:id`
- **Model:** `lib/features/customer/domain/caregiver_directory.dart` → `PublicCaregiver.fromJson`
- **Flutter expects:** `licenseNumber` (required String, falls back to `''`).
- **Backend sends:** `caregivers.module.ts` `getPublic()` deliberately omits `licenseNumber` (privacy —
  only `licenseBody` is exposed to customers). The key is absent.
- **Consequence:** No crash (defaults to `''`), but the public profile's license number is **always blank**.
- **Fix:** Drop `licenseNumber` from `PublicCaregiver` (display `licenseBody` instead), or document it as
  intentionally empty.

### H2. `NotificationChannel` enum missing `EMAIL` (caregiver) — latent fromWire crash
- **Model:** `lib/features/caregiver/domain/enums.dart` → `NotificationChannel` (SMS/WHATSAPP/PUSH)
  used by `lib/features/caregiver/domain/notification.dart` → `AppNotification.fromJson` via
  `NotificationChannel.fromWire(...)` (throws `ArgumentError` on an unknown value).
- **Backend sends:** `enums.ts` `NotificationChannel` includes **`EMAIL`** (4 values). The notifications
  feed (`GET /notifications`) defaults `channel` to `PUSH` server-side and no Flutter caller currently
  passes another channel, so today only `'PUSH'` reaches the parser — **no crash in practice**.
- **Consequence (latent):** Any request with `?channel=EMAIL`, or a future notification-preferences
  screen that parses the `listPreferences` rows (which return all 4 channels incl. EMAIL) through this
  enum, will throw and fail the list. Genuine contract drift.
- **Fix:** Add `email('EMAIL')` to the caregiver `NotificationChannel` enum. (The customer
  `AppNotification` keeps `channel` as a raw String and is already safe.)

### M1. Payout account — `accountNumber` can be null, Flutter requires non-null
- **Endpoints:** `GET /caregiver/payout-accounts`, `POST`/`PATCH` payout-accounts, `GET /caregiver/payouts`
  (embedded `payoutAccount`), payout confirm/report responses.
- **Model:** `lib/features/caregiver/domain/earnings.dart` → `PayoutAccount.fromJson`
- **Flutter expects:** `accountNumber: j['accountNumber'] as String` (non-null).
- **Backend sends:** `payouts.module.ts` `presentAccount()` sets `accountNumber` to the masked string,
  **or `null`** when the stored value can't be decrypted (wrong key / legacy data; it swallows the error).
- **Consequence:** `null as String` throws → payout-accounts list / payouts list fails to parse for that
  caregiver. Edge case (only undecryptable accounts), hence Medium.
- **Fix:** `accountNumber: j['accountNumber'] as String? ?? ''` (field `String?`).

---

## Checked and OK (no mismatch — for reference, not action)

- **`Me` (`GET /customer/me`)** — works for all roles; `id`/`role` non-null are always sent; `phone`,
  `fullName`, `status`, `caregiverProfile{id,verificationStatus}` all align.
- **Addresses** — lat/lng are Prisma `Decimal` → JSON strings; Flutter reads `String`. Match.
- **Patients** — `relationship`/`dateOfBirth`/`gender`/`medicalContext` nullability all align; backend
  `present()` decrypts `medicalContext`.
- **Caregiver search / nearby** — `ratingAverage` (Decimal→string) read as `String`; `ratePerVisit`
  (paisa Int) read as int; flattened `user{fullName}`, `serviceArea{cities}`, `photoUrl`, `badge`,
  `distanceMeters`/`etaMinutes`/`availableNow` all align.
- **Bookings (customer + caregiver, list + detail + accept/decline/reschedule)** — nested
  `patient`/`address`/`caregiver`/`visits`/`prescriptions` shapes, `recurrenceRule {weekdays,startDate,
  endDate}`, money Ints, and all status/type/specialty enums align.
- **Visits** — customer visit detail keeps `customer.phone`; `VisitLocationFix` lat/lng are computed
  **numbers** (not Decimal) and read as double; status/checkMethod enums align.
- **Payments (customer)** — `CustomerPaymentWithVisit` nested `visit.booking.{patient,customer}` +
  `payoutRequest{id,status}`; `InitiatePaymentResult` handles both cash (bare row) and gateway
  (`{payment, checkoutUrl}`) shapes; money Ints align.
- **Caregiver payment / earnings / payouts** — `CaregiverPaymentRow`, `Earnings` aggregate fields,
  `PayoutRequestRow`, `CaregiverPayoutRequest` align (aside from M1).
- **Disputes** — `DisputeRow` (plain-array `GET /disputes`) and the bare `raise` response align;
  Flutter ignores the extra `priority`/`compensationAmount`/nested relations (no crash).
- **Medical orders** — `Medicine.duration` **matches** the backend DTO key `duration` (the Prisma schema
  comment says `durationDays`, but the stored/returned key is `duration`; RN also uses `duration`). Not a bug.
- **Chat** — `MessageType.fromWire` defaults to `text` on unknown (safe); VOICE/IMAGE/FILE align.
- **All request bodies** (create booking, address, patient, register caregiver, payout account,
  initiate payment, check-in, reschedule, update profile) — required/optional keys match the DTOs.
