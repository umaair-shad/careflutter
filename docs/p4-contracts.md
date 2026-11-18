# CareSaath P4 — Backend API / Socket Contracts (Chat, Calling, Visit ETA, Notifications)

Source of truth: NestJS backend at `careSath/backend/src` and the reference web client at `careSath/frontend`.
All REST paths below are prefixed with the global prefix **`/api/v1`** (set in `main.ts`, except `/health` and `/`).
Auth on REST = `Authorization: Bearer <accessToken>` (JWT). All chat/visit/call endpoints are role-guarded.

> Verified against: `realtime.gateway.ts`, `realtime.service.ts`, `redis-io.adapter.ts`, `call-signaling.service.ts`, `call-ringing.service.ts`, `ice-servers.module.ts`, `chat.module.ts` (single-file module: DTOs + `ChatService` + 3 controllers), `visits.module.ts`, `notifications.module.ts`, `admin/call-logs.module.ts`, generated Prisma models `ChatMessage.ts` / `MessageReaction.ts` / `CallLog.ts`, `enums.ts`, `main.ts`, and web `shared/api/realtime.ts` + `shared/chat/call-context.tsx`.

---

## 1. SOCKET CONNECTION

### Server config
- Library: **Socket.IO** (`@nestjs/platform-socket.io`), gateway `RealtimeGateway`.
- Gateway decorator: `@WebSocketGateway({ cors: { origin: true, credentials: true } })`.
- **Namespace: default `/`** (no namespace is set). **Path: default `/socket.io`** (not overridden).
- Connect to the **API origin**, NOT the `/api/v1` REST base. Web derives it as `API_BASE_URL.replace(/\/api\/v1\/?$/, "")`. So if REST base is `https://host/api/v1`, the socket URL is `https://host`.
- **Redis adapter**: `RedisIoAdapter` (`@socket.io/redis-adapter` over `ioredis`) is installed in `main.ts` so events emitted from any API instance reach sockets on any instance. This is transparent to the client — no client config needed.
- **API access gate**: `RedisIoAdapter.createIOServer` sets `allowRequest: socketAccessCheck(process.env.API_ACCESS_KEY)`. When `API_ACCESS_KEY` is set, the handshake must carry the key. Browsers can't set WS headers, so the web client passes it as **query param `apiKey`**: `query: { apiKey: API_ACCESS_KEY }`. If your env has no API access key this is a no-op.

### Handshake authentication (exact)
`RealtimeGateway.extractToken(client)` resolves the JWT **access token** in this priority order:
1. **`handshake.auth.token`** — string, optional `Bearer ` prefix stripped. ← **use this from Dart.**
2. `handshake.headers.authorization` — `Bearer <token>`.
3. Cookie `cs_access` (httpOnly) — this is what the **web** client uses via `withCredentials: true`.
4. `handshake.query.token`.

The token must be a JWT whose payload has `type === 'access'` and `sub === userId`, verified with `JWT_ACCESS_SECRET`. The server then checks the DB user is `status === ACTIVE`, joins rooms `user:<id>` and `role:<ROLE>`, and emits:
- **`ready`** → `{ userId, role, expiresAt }` on success.
- **`auth.error`** → `{ message }` then disconnect, on bad/expired/inactive token.
- **`auth.expired`** → `{ message }` then disconnect, fired by a server timer when the access token's `exp` passes (client should refresh the token and reconnect).

### Dart `socket_io_client` connect options
```dart
import 'package:socket_io_client/socket_io_client.dart' as IO;

final socket = IO.io(
  originUrl, // e.g. https://host  (NOT https://host/api/v1)
  IO.OptionBuilder()
      .setTransports(['websocket'])        // web uses ['websocket'] (call ctx adds 'polling' fallback)
      .disableAutoConnect()
      .setAuth({'token': accessToken})      // -> handshake.auth.token (preferred key)
      // only if API_ACCESS_KEY is configured on the server:
      .setQuery({'apiKey': apiAccessKey})
      .enableReconnection()
      .build(),
);
socket.connect();
socket.on('ready', (d) { /* { userId, role, expiresAt } */ });
socket.on('auth.error', (d) => socket.dispose());
socket.on('auth.expired', (d) { /* refresh token, reconnect with new auth.token */ });
```
On reconnect after expiry, rebuild the socket (or update `auth`) with the fresh access token.

### Server→client events you will receive (room-scoped to this user)
| Event | Payload | Meaning |
|---|---|---|
| `entity.updated` | `{ type, id, action, status?, data?, at }` | A record changed (see chat below for `type: "chat_message"`; also `visit`, `booking`, `payment`, etc.) |
| `notification.created` | the notification row `{ id, event, title, body, readAt, ... }` | New in-app notification |
| `notification.read` | `{ ids: string[]|null, before: string|null }` | Notifications marked read on another device |
| `visit.location` | `{ visitId, lat, lng, at, etaMinutes, estimate? }` | Live caregiver GPS fix while EN_ROUTE (customer only) |

---

## 2. CHAT

Chat is **booking-scoped**: one thread per booking between the customer and the assigned caregiver. Chat opens only when the booking is `CONFIRMED` and stays readable/writable after `COMPLETED`. 403 for not-yet-confirmed / declined / cancelled. Admins can read any thread.

### 2a. REST endpoints

Base path group A — `@Controller('bookings/:bookingId/messages')` (roles: CUSTOMER, CAREGIVER, ADMIN):

| Method | Path | Params / Body | Response |
|---|---|---|---|
| GET | `/api/v1/bookings/:bookingId/messages` | query `page` (default 1), `limit` (default 50, max 100) | `Paginated<Message>` newest-first |
| POST | `/api/v1/bookings/:bookingId/messages` | body `{ body: string(1..2000), replyToId?: uuid }` | the created `Message` |
| PATCH | `/api/v1/bookings/:bookingId/messages/read` | — | `{ updated: number }` (marks all from other party) |
| PATCH | `/api/v1/bookings/:bookingId/messages/:messageId/read` | path `messageId` | `{ updated: number }` (per-message) |
| DELETE | `/api/v1/bookings/:bookingId/messages/:messageId` | path `messageId` | the message as a **tombstone**; sender-only, within `chat.deleteGraceMinutes` (default 60). Idempotent. |
| POST | `/api/v1/bookings/:bookingId/messages/:messageId/reactions` | body `{ emoji: string(1..8) }` | `{ ok: true, action: "added"|"removed" }` (toggle) |

Base path group B — `@Controller('chat/conversations')` (roles: CUSTOMER, CAREGIVER). Conversations are grouped **per counterpart person** across all of the pair's bookings:

| Method | Path | Params | Response |
|---|---|---|---|
| GET | `/api/v1/chat/conversations` | — | `Conversation[]` (see shape below), most recent first |
| GET | `/api/v1/chat/conversations/:counterpartUserId/messages` | query `page`,`limit` | `Paginated<Message>` across every booking with that person; each message carries its `bookingId` |
| PATCH | `/api/v1/chat/conversations/:counterpartUserId/read` | — | `{ updated: number }` |

`Conversation` shape:
```json
{
  "counterpartUserId": "uuid",
  "counterpartName": "string",
  "caregiverId": "uuid",
  "bookingIds": ["uuid"],
  "activeBookingId": "uuid | null",   // where NEW messages go; null => read-only relationship
  "lastMessage": { /* Message or null */ },
  "unreadCount": 0,
  "lastActivityAt": "ISO-8601"
}
```
> To send a new message in a conversation, POST to `/bookings/{activeBookingId}/messages`.

### 2b. Message response shape (what `present()` returns)
```json
{
  "id": "uuid",
  "bookingId": "uuid",
  "senderId": "uuid",
  "type": "TEXT | IMAGE | FILE | VOICE",
  "body": "string | null",          // null on tombstone / media-only
  "mimeType": "string | null",       // media only
  "sizeBytes": 12345,                // media only, or null
  "replyToId": "uuid | null",
  "editedAt": "ISO | null",
  "deletedAt": "ISO | null",         // set => tombstone (body/url/mimeType/sizeBytes null)
  "readAt": "ISO | null",
  "createdAt": "ISO",
  "url": "https://… | null",         // viewable media URL derived from mediaKey (raw key never exposed)
  "reactions": [
    { "id": "uuid", "userId": "uuid", "emoji": "👍", "createdAt": "ISO" }
  ],
  "replyTo": {                        // null if not a reply
    "id": "uuid", "senderId": "uuid", "type": "TEXT|IMAGE|FILE|VOICE",
    "body": "string | null", "deletedAt": "ISO | null"
  }
}
```
Note: `mediaKey` is **never** sent to clients; it is converted into a signed/viewable `url`. A deleted message is a tombstone: `deletedAt` set, `body`/`url`/`mimeType`/`sizeBytes` all null.

### 2c. Media / attachments (resumable chunked upload)
Controller `@Controller('bookings/:bookingId/media/uploads')` (roles: CUSTOMER, CAREGIVER, ADMIN). Sessions live in Redis with TTL `CHAT_UPLOAD_TTL_SECONDS` (default 2h).

Type mapping (`messageTypeForMime`): `image/*` → **IMAGE**, `audio/*` → **VOICE**, everything else (PDF, `video/*`) → **FILE**. Accepted types/size are validated by `storage.validateChatMediaUpload(mimeType, totalBytes)` up front at init (images, PDFs, voice notes, short videos).

Flow:
1. **POST** `/api/v1/bookings/:bookingId/media/uploads`
   body `{ filename: string(1..200), mimeType: string, totalBytes: int>=1 }`
   → `{ uploadId: string, totalBytes: number }`
2. **PUT** `/api/v1/bookings/:bookingId/media/uploads/:uploadId/chunks/:index`
   `multipart/form-data`, field **`chunk`** (binary; per-chunk limit **2 MiB**). Idempotent by index (re-PUT overwrites → pause/resume/retry).
   → `{ receivedBytes, totalBytes }`
3. **GET** `/api/v1/bookings/:bookingId/media/uploads/:uploadId`
   → `{ receivedBytes, totalBytes, receivedIndexes: number[] }` (what's left to send after reconnect)
4. **POST** `/api/v1/bookings/:bookingId/media/uploads/:uploadId/complete`
   body `{ body?: string(<=2000) caption, replyToId?: uuid }`
   Requires a **contiguous 0..N** chunk run whose combined size equals `totalBytes`. Assembles, stores, creates the chat message. → the created `Message` (with `url`, `mimeType`, `sizeBytes`).
5. **DELETE** `/api/v1/bookings/:bookingId/media/uploads/:uploadId` → `{ ok: true }` (abandon).

A completed media message references media via: `type` (IMAGE/FILE/VOICE), `url` (viewable), `mimeType`, `sizeBytes`. Internally stored as `mediaKey` (not exposed).

### 2d. Realtime chat events
**Important:** New messages are pushed via **`entity.updated`**, NOT a dedicated `chat:message` event. The socket event only signals "something changed"; the client refetches via REST (that is exactly what the web does — on `entity.updated` with `type:"chat_message"` it invalidates the `["chat"]` queries).

| Direction | Event | Payload | When |
|---|---|---|---|
| S→C | `entity.updated` | `{ type:"chat_message", id:<messageId>, action:"created", data:{ bookingId, senderId, body?, type, replyToId }, at }` | New message (text or media). Sent to the **recipient** only. |
| S→C | `entity.updated` | `{ type:"chat_message", id:<messageId>, action:"deleted", data:{ bookingId, senderId, deletedAt }, at }` | Message deleted. Sent to **both** parties. |
| S→C | `entity.updated` | `{ type:"chat_message", id:<counterpartUserId>, action:"read", data:{ readerUserId }, at }` | Conversation marked read — tells the sender their messages were read (live read receipts). |
| S→C | `message.reaction` | `{ bookingId, messageId, userId, emoji, action:"added"|"removed" }` | Reaction toggled (sent to the other party). |
| C→S | `chat:typing` | `{ bookingId, isTyping: boolean }` | Client tells server it is typing. |
| S→C | `chat:typing` | `{ bookingId, userId, isTyping }` | Relayed to the booking's other participant only. Ephemeral, never persisted. |

- **New message (C→S):** there is **no socket emit to send a message** — send via `POST /bookings/:bookingId/messages` (or the upload `complete`). The server then emits `entity.updated` to the recipient.
- **Typing:** `chat:typing` is the only `@SubscribeMessage` for chat.
- **Read receipt (delivery):** read state is carried by the `markRead`/`markConversationRead` REST calls; the `action:"read"` and per-message `readAt` are how "delivered/read" ticks are driven. There is **no separate delivery-ack event** — a message is "delivered" once `entity.updated created` reaches the recipient; "read" once `readAt` is set.

### 2e. Models
**ChatMessage** (Prisma scalars):
```
id          String    (uuid, PK)
bookingId   String
senderId    String
type        ChatMessageType  // TEXT | IMAGE | FILE | VOICE  (default TEXT)
body        String?
mediaKey    String?   // internal storage key (NEVER returned; mapped to url)
mimeType    String?
sizeBytes   Int?
replyToId   String?   // self-relation to another ChatMessage on the same booking
editedAt    DateTime?
deletedAt   DateTime? // tombstone marker
readAt      DateTime?
createdAt   DateTime
// relations: booking, sender, replyTo, replies[], reactions[]
```
**MessageReaction** (unique on `(messageId, userId, emoji)` → tap-to-toggle):
```
id         String   (uuid, PK)
messageId  String
userId     String
emoji      String
createdAt  DateTime
```

---

## 3. CALLING (voice, WebRTC signaling over socket)

The backend **never touches media**: audio is peer-to-peer WebRTC between the two apps. The gateway only relays SDP/ICE and authorizes against a **shared active visit** (`CallSignalingService`), logging each attempt to `CallLog`. `CallRingingService` makes it ring for `RING_SECONDS = 60` whether or not the callee is online (parks the invite in Redis, pushes the callee's devices, arms a missed-call timer).

### 3a. Signaling events (exact names + payloads)

Client→server (`@SubscribeMessage`):
| Event | Payload | Notes |
|---|---|---|
| `call:invite` | `{ visitId: string, calleeId?: string, callerName?: string, sdp: <RTCSessionDescriptionInit offer> }` | Starts the call. `calleeId` optional — if omitted, server derives the callee from the visit's other participant (`resolveCallee`). Creates `CallLog` (status INITIATED), rings the callee. |
| `call:sync` | *(none)* | A just-connected device asks for any call still ringing for this user → server replies `call:incoming` if one is pending. Web emits this on every `connect`. |
| `call:answer` | `{ callId: string, sdp: <RTCSessionDescriptionInit answer> }` | Callee answers. Marks CallLog CONNECTED, stops ringing. |
| `call:ice-candidate` | `{ callId: string, candidate: <RTCIceCandidateInit> }` | Trickle ICE relay to the other participant. |
| `call:end` | `{ callId: string }` | Hang up. If caller ends a still-INITIATED call → logged as MISSED, else ENDED (with `durationSec`). |
| `call:reject` | `{ callId: string }` | Callee declines → CallLog REJECTED. |

Server→client (emitted to the relevant user's room):
| Event | Payload | Meaning |
|---|---|---|
| `call:incoming` | `{ callId, visitId, callerId, callerName, sdp }` | Inbound call (offer). Also delivered on `call:sync`. |
| `call:outgoing` | `{ callId, calleeOnline: boolean, ringSeconds: number }` | Ack to the caller after `call:invite`; `ringSeconds` = 30. |
| `call:answered` | `{ callId, sdp }` | The callee's answer SDP, to the caller. |
| `call:ice-candidate` | `{ callId, candidate }` | Relayed remote ICE candidate. |
| `call:ended` | `{ callId }` | Other side hung up. |
| `call:rejected` | `{ callId }` | Callee declined. |
| `call:missed` | `{ callId }` | Ring window elapsed with no answer → MISSED; sent to **both** caller and callee. Callee also gets a `call.missed` push notification. |
| `call:error` | `{ message }` | Signaling/authorization error (e.g. no shared active visit). |

There is **no explicit `busy`/`timeout` event**: "busy" is handled client-side (if a second `call:incoming` arrives while a call is active, the web auto-emits `call:reject`); "timeout" = `call:missed`.

### 3b. Caller / callee identity
- `callerId` = the socket's authenticated user id (`client.data.userId`).
- `calleeId` = provided, or resolved from the visit's opposite party.
- Routing uses `CallLog.callerId`/`calleeId`; any signaling message is forwarded to "the other participant" = whichever of caller/callee is not the sender.

### 3c. Audio-only — is there a video flag?
**The signaling protocol carries NO video flag.** `call:invite` / `call:answer` carry only `sdp` and `candidate`. Whether a call has video is inferred **from the SDP itself** — the web callee computes `const video = p.sdp?.sdp?.includes("m=video")`. For CareSaath voice calls the caller requests `getUserMedia({ audio: true, video: false })`, so the offer SDP has no `m=video` line → treated as audio-only. (The web `ActiveCall`/`startCall` carry a `video` boolean locally, but it never crosses the wire except implicitly via SDP.) **For the Flutter client: always call with audio only (no video track); no protocol field to set.**

### 3d. ICE servers
- **GET** `/api/v1/realtime/ice-servers` (Bearer auth) → `{ iceServers: [{ urls: string[], username?, credential? }] }`.
- Always returns STUN (`STUN_URLS`, default `stun:stun.l.google.com:19302`). TURN included only if `TURN_URLS` + `TURN_SHARED_SECRET` configured (coturn REST time-limited credential, TTL `TURN_CREDENTIAL_TTL_SECONDS` default 3600). Pass the array straight into the RTCPeerConnection config.

### 3e. CallLog model + history endpoint
**CallLog** (Prisma scalars):
```
id          String   (uuid, PK)
visitId     String
callerId    String
calleeId    String
status      CallStatus   // INITIATED | CONNECTED | ENDED | MISSED | REJECTED
startedAt   DateTime
endedAt     DateTime?
durationSec Int?         // set on ENDED
// relations: visit, caller, callee
```
Call-history REST: **only an admin audit endpoint exists** — `@Controller('admin/call-logs')`, `GET /api/v1/admin/call-logs?visitId=&page=&limit=` (ADMIN only), returns `Paginated<CallLog + caller/callee {id,fullName,phone,role}>`, newest first. **There is NO customer/caregiver-facing call-history endpoint** — for an in-app call log/history screen you would need a new endpoint, or rely on the `call:*` events + notifications. (NOT FOUND in backend: a per-user call history REST route.)

---

## 4. VISIT ETA / ARRIVAL

ETA is for the caregiver's **EN_ROUTE** leg, shown to the customer. It is **derived**, not a stored scalar field. Relevant persisted field: `Visit.enRouteAt` (set when the caregiver taps en-route). Live GPS fixes are **never persisted** — only cached briefly in Redis (`visit:location:<id>`, TTL `VISIT_LOCATION_TTL_SECONDS` default 60s). There is no `etaMinutes`/`estimatedArrival` column; `etaMinutes` exists only in the computed response payload.

### How ETA is computed (`VisitsService.getLocation` / `updateLocation`)
Speed constant: `VISIT_LOCATION_AVERAGE_SPEED_KMH` (default **25 km/h**). `etaMinutes = round( (distanceMeters/1000) / speedKmh * 60 )`, straight-line (haversine `distanceMeters`) from the point to the visit address.

The customer's tracker resolves ETA in this fallback order:
1. **Live per-visit GPS fix** (cached in Redis): the caregiver app POSTs its position every ~10–15s while EN_ROUTE; the server computes `etaMinutes` from that fix to the address. `{ visitId, lat, lng, at, etaMinutes }` (no `estimate` flag).
2. **Ambient GPS fallback** — if no per-visit fix yet, use `CaregiverProfile.currentLat/currentLng/locationUpdatedAt` if fresh (≤ `VISIT_LOCATION_FALLBACK_MAX_AGE_MINUTES`, default 15 min). ETA from that point to the address. Returns `estimate: true`.
3. **Default travel estimate** — still EN_ROUTE, no GPS at all: returns a flat `VISIT_DEFAULT_ETA_MINUTES` (default **25**) counting down from `enRouteAt`, `estimate: true`.
4. Returns **null** when the caregiver is not EN_ROUTE.

### How the customer gets ETA
- **Push (socket):** `visit.location` event, sent only to the visit's customer whenever the caregiver posts a fix (`RealtimeService.emit(... 'visit.location', payload)`). Payload = `VisitLocationFix` (below). The web stores it under query key `["visit-location", visitId]`.
- **Pull (REST):** `GET /api/v1/customer/visits/:id/location` (CUSTOMER/ADMIN) → `VisitLocationFix | null` (the last cached fix or a fallback estimate — used on reconnect to seed the map immediately).
- Caregiver pushes fixes via `POST /api/v1/caregiver/visits/:id/location` body `{ lat, lng }` (rejected unless visit is EN_ROUTE) → `{ ok: true }`, and triggers the `visit.location` emit.
- Caregiver starts the leg: `POST /api/v1/caregiver/visits/:id/en-route` (sets `enRouteAt`).

`VisitLocationFix` shape:
```json
{ "visitId": "uuid", "lat": 31.5, "lng": 74.3, "at": "ISO", "etaMinutes": 12, "estimate": true }
```
(`estimate` present/true only for the ambient or default fallbacks; absent for a real streamed fix.)

Visit status enum (relevant): `REQUESTED → CONFIRMED → EN_ROUTE → CHECKED_IN → IN_PROGRESS → CHECKED_OUT → COMPLETED` (+ `DECLINED`, `CANCELLED`). Visit status changes also arrive as `entity.updated { type:"visit", action:<status lowercased>, status, data:{ bookingId } }`.

---

## 5. NOTIFICATIONS — device registration

Controller `@Controller('notifications')` (Bearer auth). Platform enum `DevicePlatform = ANDROID | IOS`. Token = FCM registration token.

| Method | Path | Body | Response |
|---|---|---|---|
| POST | `/api/v1/notifications/devices` | `{ token: string(<=4096), platform: "ANDROID" | "IOS" }` | `{ id, platform, enabled }` (`enabled`=false if server has no Firebase creds) |
| POST | `/api/v1/notifications/devices/remove` | `{ token: string(<=4096) }` | `{ removed: number }` |

**Confirmed:** `POST /notifications/devices` body is exactly `{ token, platform }` with `platform: 'ANDROID'` valid (enum `DevicePlatform.ANDROID`). `/notifications/devices/remove` takes `{ token }`. Both are idempotent per token; register is HTTP 200, remove is HTTP 200. Call register whenever the FCM token changes; call remove on logout.

(Related, not required: `GET /notifications`, `GET /notifications/unread-count`, `POST /notifications/read {ids?, before?}`, `GET/PATCH /notifications/preferences`, plus web-push `push/subscribe|unsubscribe|public-key` which are browser-only and not needed for Flutter.)

---

## Dart packages needed (Flutter client)

- **`socket_io_client`** — connect to the Socket.IO gateway for all realtime: chat `entity.updated`/`chat:typing`/`message.reaction`, all `call:*` signaling, `visit.location`, and notification events.
- **`flutter_webrtc`** — the WebRTC peer connection (RTCPeerConnection, getUserMedia audio, SDP offer/answer, ICE) for voice calls; its config is fed by `GET /realtime/ice-servers`.
- **`firebase_messaging`** (+ `firebase_core`) — obtain the FCM token to register at `POST /notifications/devices`, and receive incoming-call / missed-call / notification pushes when the socket is closed.
- **`dio`** (or `http`) — REST calls (chat send/list, uploads, visit location, device registration) with the `Authorization: Bearer` header; `dio` preferred for interceptors (token refresh) and multipart chunk uploads.
- **`http_parser`** / `dio` MultipartFile — multipart `chunk` field for the resumable media upload PUT.
- **`flutter_background_service`** or **`flutter_callkit_incoming`** (optional but recommended) — present native incoming-call UI on an FCM "incoming call" data push (`event: call.incoming`, `data.call: true`, tag `call-<id>`), ringing up to 30s.
- **`permission_handler`** — microphone permission for calls.
- **`audioplayers`** (optional) — ringback/ringtone playback to mirror the web UX.
