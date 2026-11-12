# QA — API endpoint audit (Flutter client vs. NestJS backend vs. RN reference)

**Date:** 2026-11-12
**Flutter client (under test):** `careflutter/lib`
**Backend (source of truth):** `careSath/backend/src` — routes are `@Controller('x')` + `@Get/@Post/@Patch/@Put/@Delete('y')` → full path `/api/v1/x/y`
**RN reference (known-working client):** `carenative/src/api`

**Base URL / prefix:** Flutter `Env.apiBaseUrl` ends in `/api/v1` (`lib/core/config/env.dart`, `lib/core/network/dio_client.dart`); backend `app.setGlobalPrefix('api/v1')` (`backend/src/main.ts:25`). They agree, so relative Flutter paths resolve correctly. No systemic prefix mismatch.

---

## MISMATCHES (prioritized)

**None remaining.**

The only known endpoint bug — Flutter calling `GET /caregiver/me` (no such route; only `GET /customer/me` exists and works for any role) — was already fixed in commit `5a4728f`. `lib/features/auth/data/auth_api.dart` now calls `/customer/me` for every role, which is correct and matches both the backend (`users.module.ts:209 @Get('me')` under `@Controller('customer')`) and the RN app (`carenative/src/api/caregiver/api.ts:51`).

Every other Flutter HTTP call was cross-checked against the backend route decorators and the RN path for the same operation. All of them exist on the backend with the same method, and all agree with the RN reference. No `404 Cannot GET`, `405`, or wrong-method defects were found beyond the one already fixed.

---

## Full endpoint cross-check

Flutter HTTP surface (every `_dio`/`dio` call in `lib`): `auth_api.dart`, `customer_api.dart`, `caregiver_api.dart`, `chat_api.dart`, `calling/data/ice_api.dart`, `core/push/push_service.dart`, `core/network/auth_interceptor.dart`. (`realtime_service.dart` uses Socket.IO, not HTTP — out of scope.)

### Auth & identity — `lib/features/auth/data/auth_api.dart`, `push_service.dart`, `auth_interceptor.dart`
| Operation | Flutter path + method | Backend route | RN path | Status |
|---|---|---|---|---|
| Request OTP | POST `/auth/otp/request` | `auth.controller.ts` `@Controller('auth')`+`@Post('otp/request')` | same | OK |
| Verify OTP | POST `/auth/otp/verify` | `@Post('otp/verify')` | same | OK |
| Signup | POST `/auth/signup` | `@Post('signup')` | same | OK |
| Signup verify | POST `/auth/signup/verify` | `@Post('signup/verify')` | same | OK |
| Refresh token | POST `/auth/refresh` | `@Post('refresh')` | same | OK |
| Logout | POST `/auth/logout` | `@Post('logout')` | same | OK |
| Get me (any role) | GET `/customer/me` | `users.module.ts` `@Controller('customer')`+`@Get('me')` | `/customer/me` | OK (was `/caregiver/me`, fixed in 5a4728f) |
| Update me | PATCH `/customer/me` | `@Patch('me')` | same | OK |
| Register push device | POST `/notifications/devices` | `notifications.module.ts` `@Controller('notifications')`+`@Post('devices')` | — | OK |
| Remove push device | POST `/notifications/devices/remove` | `@Post('devices/remove')` | — | OK |

### Customer — `lib/features/customer/data/customer_api.dart`
| Operation | Flutter path + method | Backend route | Status |
|---|---|---|---|
| List emergency contacts | GET `/customer/emergency-contacts` | `users.module.ts @Get('emergency-contacts')` | OK |
| Add emergency contact | POST `/customer/emergency-contacts` | `@Post('emergency-contacts')` | OK |
| Remove emergency contact | DELETE `/customer/emergency-contacts/:id` | `@Delete('emergency-contacts/:id')` | OK |
| List patients | GET `/customer/patients` | `patients.module.ts @Controller('customer/patients')`+`@Get()` | OK |
| Get patient | GET `/customer/patients/:id` | `@Get(':id')` | OK |
| Create patient | POST `/customer/patients` | `@Post()` | OK |
| Update patient | PATCH `/customer/patients/:id` | `@Patch(':id')` | OK |
| Remove patient | DELETE `/customer/patients/:id` | `@Delete(':id')` | OK |
| List addresses | GET `/customer/addresses` | `addresses.module.ts @Controller('customer/addresses')`+`@Get()` | OK |
| Get address | GET `/customer/addresses/:id` | `@Get(':id')` | OK |
| Create address | POST `/customer/addresses` | `@Post()` | OK |
| Update address | PATCH `/customer/addresses/:id` | `@Patch(':id')` | OK |
| Remove address | DELETE `/customer/addresses/:id` | `@Delete(':id')` | OK |
| Search caregivers | GET `/caregivers` | `caregivers.module.ts @Controller('caregivers')`+`@Get()` | OK |
| Get caregiver | GET `/caregivers/:id` | `@Get(':id')` | OK |
| Nearby caregivers | GET `/caregivers/nearby` | `@Get('nearby')` | OK |
| Promo quote | GET `/promos/quote` | `promos.module.ts @Controller('promos')`+`@Get('quote')` | OK |
| Create booking | POST `/customer/bookings` | `bookings.module.ts @Controller('customer/bookings')`+`@Post()` | OK |
| List bookings | GET `/customer/bookings` | `@Get()` | OK |
| Get booking | GET `/customer/bookings/:id` | `@Get(':id')` | OK |
| Cancel booking | PATCH `/customer/bookings/:id/cancel` | `@Patch(':id/cancel')` | OK |
| Reschedule booking | PATCH `/customer/bookings/:id/reschedule` | `@Patch(':id/reschedule')` | OK (matches RN `customer/api.ts:127`) |
| Upload prescription | POST `/customer/bookings/:id/prescriptions` | `@Post(':id/prescriptions')` | OK |
| Prescription URL | GET `/customer/bookings/:id/prescriptions/:documentId` | `@Get(':id/prescriptions/:documentId')` | OK |
| Get visit | GET `/customer/visits/:id` | `visits.module.ts @Controller('customer/visits')`+`@Get(':id')` | OK |
| Get visit location | GET `/customer/visits/:id/location` | `@Get(':id/location')` | OK |
| Review visit | POST `/customer/visits/:id/review` | `feedback.module.ts @Controller('customer/visits')`+`@Post(':id/review')` | OK |
| Report visit safety | POST `/customer/visits/:id/safety-reports` | `feedback.module.ts @Post(':id/safety-reports')` | OK |
| SOS | POST `/sos` | `feedback.module.ts @Controller('sos')`+`@Post()` | OK |
| Visit medical orders | GET `/customer/visits/:id/medical-orders` | `medical-orders.module.ts @Controller('customer/visits/:visitId/medical-orders')`+`@Get()` | OK |
| Medical order PDF | GET `/customer/visits/:id/medical-orders/:orderId/pdf` | `@Get(':id/pdf')` | OK |
| Initiate payment | POST `/customer/payments` | `payments.module.ts @Controller('customer/payments')`+`@Post()` | OK |
| Confirm cash | POST `/customer/payments/:id/confirm-cash` | `@Post(':id/confirm-cash')` | OK |
| Confirm stripe | POST `/customer/payments/:id/confirm-stripe` | `@Post(':id/confirm-stripe')` | OK |
| Payment receipt | GET `/customer/payments/:id/receipt` | `@Get(':id/receipt')` | OK |
| List payments | GET `/customer/payments` | `@Get()` | OK |
| Get payment | GET `/customer/payments/:id` | `@Get(':id')` | OK |
| Cancel payment | PATCH `/customer/payments/:id/cancel` | `@Patch(':id/cancel')` | OK |
| List disputes | GET `/disputes` | `disputes.module.ts @Controller('disputes')`+`@Get()` | OK |
| Raise dispute | POST `/disputes` | `@Post()` | OK |
| List notifications | GET `/notifications` | `notifications.module.ts @Get()` | OK |
| Mark notifications read | POST `/notifications/read` | `@Post('read')` | OK |

### Caregiver — `lib/features/caregiver/data/caregiver_api.dart`
| Operation | Flutter path + method | Backend route | Status |
|---|---|---|---|
| Register | POST `/caregiver/register` | `caregivers.module.ts @Controller('caregiver')`+`@Post('register')` | OK |
| Get profile | GET `/caregiver/profile` | `@Get('profile')` | OK |
| Update profile | PATCH `/caregiver/profile` | `@Patch('profile')` | OK |
| Upload document | POST `/caregiver/documents` | `@Post('documents')` | OK |
| Document URL | GET `/caregiver/documents/:id/url` | `@Get('documents/:id/url')` | OK |
| Upload photo | POST `/caregiver/photo` | `@Post('photo')` | OK |
| Photo URL | GET `/caregiver/photo/url` | `@Get('photo/url')` | OK |
| Service areas | GET `/caregiver/service-areas` | `@Get('service-areas')` | OK |
| Set service areas | PUT `/caregiver/service-areas` | `@Put('service-areas')` | OK |
| Get availability | GET `/caregiver/availability` | `availability.module.ts @Controller('caregiver/availability')`+`@Get()` | OK |
| Put availability | PUT `/caregiver/availability` | `@Put()` | OK |
| Add availability block | POST `/caregiver/availability/blocks` | `@Post('blocks')` | OK |
| Delete availability block | DELETE `/caregiver/availability/blocks/:id` | `@Delete('blocks/:id')` | OK |
| Set available-now | PUT `/caregiver/available-now` | `caregivers.module.ts @Put('available-now')` | OK |
| Update location | PATCH `/caregiver/location` | `@Patch('location')` | OK |
| List bookings | GET `/caregiver/bookings` | `bookings.module.ts @Controller('caregiver/bookings')`+`@Get()` | OK |
| Accept booking | POST `/caregiver/bookings/:id/accept` | `@Post(':id/accept')` | OK |
| Decline booking | POST `/caregiver/bookings/:id/decline` | `@Post(':id/decline')` | OK |
| Prescription URL | GET `/caregiver/bookings/:id/prescriptions/:documentId` | `@Get(':id/prescriptions/:documentId')` | OK |
| List visits | GET `/caregiver/visits` | `visits.module.ts @Controller('caregiver/visits')`+`@Get()` | OK |
| Get visit | GET `/caregiver/visits/:id` | `@Get(':id')` | OK |
| En-route | POST `/caregiver/visits/:id/en-route` | `@Post(':id/en-route')` | OK |
| Post visit location | POST `/caregiver/visits/:id/location` | `@Post(':id/location')` | OK |
| Check-in OTP | POST `/caregiver/visits/:id/check-in-otp` | `@Post(':id/check-in-otp')` | OK |
| Check-in | POST `/caregiver/visits/:id/check-in` | `@Post(':id/check-in')` | OK |
| Check-out | POST `/caregiver/visits/:id/check-out` | `@Post(':id/check-out')` | OK |
| Add visit note | POST `/caregiver/visits/:id/note` | `@Post(':id/note')` | OK |
| List medical orders | GET `/caregiver/visits/:visitId/medical-orders` | `medical-orders.module.ts @Controller('caregiver/visits/:visitId/medical-orders')`+`@Get()` | OK |
| Create medical order | POST `/caregiver/visits/:visitId/medical-orders` | `@Post()` | OK |
| Medical order PDF | GET `/caregiver/visits/:visitId/medical-orders/:id/pdf` | `@Get(':id/pdf')` | OK |
| Confirm cash | POST `/caregiver/payments/:id/confirm-cash` | `payments.module.ts @Controller('caregiver/payments')`+`@Post(':id/confirm-cash')` | OK |
| Payment receipt | GET `/caregiver/payments/:id/receipt` | `@Get(':id/receipt')` | OK |
| Earnings | GET `/caregiver/earnings` | `payouts.module.ts @Controller('caregiver')`+`@Get('earnings')` | OK |
| Payouts | GET `/caregiver/payouts` | `@Get('payouts')` | OK |
| Payout receipt | GET `/caregiver/payouts/:id/receipt` | `@Get('payouts/:id/receipt')` | OK |
| Confirm payout received | POST `/caregiver/payouts/:id/confirm-received` | `@Post('payouts/:id/confirm-received')` | OK |
| Report payout not received | POST `/caregiver/payouts/:id/report-not-received` | `@Post('payouts/:id/report-not-received')` | OK |
| Request payout | POST `/caregiver/payouts` | `@Post('payouts')` | OK |
| Payout accounts | GET `/caregiver/payout-accounts` | `payouts.module.ts @Controller('caregiver/payout-accounts')`+`@Get()` | OK |
| Create payout account | POST `/caregiver/payout-accounts` | `@Post()` | OK |
| Update payout account | PATCH `/caregiver/payout-accounts/:id` | `@Patch(':id')` | OK |
| Delete payout account | DELETE `/caregiver/payout-accounts/:id` | `@Delete(':id')` | OK |
| Safety reports (list) | GET `/caregiver/safety-reports` | `feedback.module.ts @Controller('caregiver/safety-reports')`+`@Get()` | OK |
| Safety reports (create) | POST `/caregiver/safety-reports` | `@Post()` | OK |
| SOS | POST `/sos` | `feedback.module.ts @Controller('sos')`+`@Post()` | OK |
| Disputes (list) | GET `/disputes` | `disputes.module.ts @Get()` | OK |
| Disputes (raise) | POST `/disputes` | `@Post()` | OK |
| Notifications (list) | GET `/notifications` | `notifications.module.ts @Get()` | OK |
| Notifications (read) | POST `/notifications/read` | `@Post('read')` | OK |

### Chat — `lib/features/chat/data/chat_api.dart`
| Operation | Flutter path + method | Backend route | Status |
|---|---|---|---|
| List conversations | GET `/chat/conversations` | `chat.module.ts @Controller('chat/conversations')`+`@Get()` | OK |
| Conversation messages | GET `/chat/conversations/:counterpartUserId/messages` | `@Get(':counterpartUserId/messages')` | OK |
| Mark conversation read | PATCH `/chat/conversations/:counterpartUserId/read` | `@Patch(':counterpartUserId/read')` | OK |
| Booking messages | GET `/bookings/:bookingId/messages` | `@Controller('bookings/:bookingId/messages')`+`@Get()` | OK |
| Send message | POST `/bookings/:bookingId/messages` | `@Post()` | OK |
| Mark booking read | PATCH `/bookings/:bookingId/messages/read` | `@Patch('read')` | OK |
| React to message | POST `/bookings/:bookingId/messages/:messageId/reactions` | `@Post(':messageId/reactions')` | OK |
| Delete message | DELETE `/bookings/:bookingId/messages/:messageId` | `@Delete(':messageId')` | OK |
| Media upload init | POST `/bookings/:bookingId/media/uploads` | `@Controller('bookings/:bookingId/media/uploads')`+`@Post()` | OK |
| Media upload chunk | PUT `/bookings/:bookingId/media/uploads/:uploadId/chunks/:index` | `@Put(':uploadId/chunks/:index')` | OK |
| Media upload complete | POST `/bookings/:bookingId/media/uploads/:uploadId/complete` | `@Post(':uploadId/complete')` | OK |

### Calling — `lib/features/calling/data/ice_api.dart`
| Operation | Flutter path + method | Backend route | Status |
|---|---|---|---|
| ICE servers | GET `/realtime/ice-servers` | `ice-servers.module.ts @Controller('realtime')`+`@Get('ice-servers')` | OK |

---

## Scope notes
- `lib/core/realtime/realtime_service.dart` connects via Socket.IO (gateway origin = API base minus `/api/v1`), not REST — not part of this HTTP-route audit.
- Backend routes that exist but the Flutter app does not call (e.g. `@Delete('location')`, `@Delete('documents/:id')`, `@Delete('service-areas/:id')`, `@Post('service-areas')`, admin/* controllers, Stripe webhooks) are not defects — they are simply unused by this client.
