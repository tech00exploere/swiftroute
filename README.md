# SwiftRoute — Hyperlocal Delivery & Live Fleet Dispatch Platform

SwiftRoute is a full-stack hyperlocal parcel delivery and live fleet dispatch platform built with **Flutter** (Riverpod + Drift SQLite + `flutter_map`) and **Go 1.27.4** (Gin + MongoDB Driver v2 + single-writer WebSocket Hub).

## Problem Statement & Core Roles
Hyperlocal delivery platforms require low-latency coordination between senders and riders without trusting client-submitted prices, locations, or roles. SwiftRoute separates the platform into two strict, server-authorized roles:
- **`CUSTOMER`**: Searches pickup/drop-off addresses, requests server-authoritative OSRM road-distance quotes, funds their wallet via Razorpay, dispatches parcels, and tracks assigned riders live on a map with pickup/drop-off OTP verification.
- **`COURIER`**: Toggles online presence and vehicle class, claims up to **5 concurrent batched parcels** from the live dispatch radar, streams hardware GPS telemetry, verifies pickup/drop-off OTPs verbally collected from sender/recipient, and earns 85% net payouts settled to their ledger.

## System Architecture

```mermaid
flowchart LR
  subgraph Mobile["Flutter Client (Android / iOS / Web)"]
    UI["Riverpod UI & GoRouter"]
    DRIFT["Drift SQLite (CachedOrders, SyncOutbox)"]
    MAP["flutter_map + Geolocator + Geoapify/Photon"]
    WS_C["WebSocketManager (Exponential Backoff)"]
  end

  subgraph Backend["Go 1.27.4 + Gin Server"]
    AUTH["Auth & RBAC (HS256 JWT + Google ID Token)"]
    API["REST API (/api/v1/*)"]
    HUB["Single-Writer WebSocket Hub (/ws)"]
    PRICE["OSRM Pricing & Quote Engine (Paise)"]
  end

  subgraph External["Data & External Services"]
    MONGO["MongoDB Atlas / 7.0 Replica Set"]
    RZP["Razorpay Orders & HMAC-SHA256"]
    OSRM["OSRM Driving Route API"]
    GEMINI["Google Gemini AI Support"]
  end

  UI <-->|HTTPS + Bearer JWT| API
  WS_C <-->|WSS + JWT| HUB
  UI <--> DRIFT
  UI <--> MAP
  API --> AUTH
  API --> PRICE
  PRICE --> OSRM
  API <--> MONGO
  HUB <--> MONGO
  API <--> RZP
  API <--> GEMINI
```

## Key Engineering Invariants
- **Server-Verified Google OAuth & RBAC**: `POST /api/v1/auth/google` validates Google ID tokens server-side (`google.golang.org/api/idtoken`), indexes users by sparse unique `google_sub` and `email`, enforces `COURIER_ALLOWLIST_EMAILS` for courier elevation, blocks password login on Google-only accounts, and enforces capability checks on `POST /api/v1/auth/login` and `POST /api/v1/auth/switch-role`.
- **Atomic 5-Parcel Batch Slot Reservation**: `ClaimOrder` atomically reserves one of 5 slots on the courier's `users` document (`active_order_count < 5` → `$inc: 1`) paired with atomic `FindOneAndUpdate` (`status: "SEARCHING" → "ASSIGNED"`), rolling back the slot if the claim fails and releasing it strictly on active → terminal (`DELIVERED` / `CANCELLED`) transitions.
- **Authoritative Payments, `402` Quote Retry & Expiry Refunds**: Fares are computed in integer paise on the backend. `CreateOrder` checks wallet balance *before* consuming the quote so `402 Payment Required` auto-topup retries succeed with the same `quote_id`. `POST /api/v1/payments/verify` enforces Razorpay `HMAC-SHA256` verification before consuming `payment_orders` and records `TOPUP` ledger entries. Unclaimed orders atomically flip `SEARCHING → EXPIRED` after 30s and trigger idempotent wallet refunds (`refund_expired_<orderID>`).
- **End-to-End Courier OTP Redaction**: Plaintext `pickup_otp` and `dropoff_otp` are stripped for `COURIER` clients across `ClaimOrder`, `GetOrderByID`, `GetOrders`, `new_order_offer` broadcasts, `Hub.BroadcastToRoom`, and `SupportHandler.Chat` (which derives identity strictly from JWT claims).
- **Offline-First Persistence**: Drift SQLite (`schemaVersion: 2`) persists `CachedOrders` and `SyncOutbox` with UUIDv4 `event_id` deduplication, and clears all local tables on logout or account/role switch so session data never leaks.

## Flutter Architecture & Adaptive UX
- **Feature-First Structure (`mobile/lib/`)**: Separated cleanly into `core/` (theme tokens, `themeModeProvider`, conditional path URL strategy, Dio client, WebSocket manager, Drift SQLite, location/OSRM services), `features/` (`auth`, `customer_flow`, `courier_flow`, `wallet`, `support`), `router/`, `services/`, and `widgets/`.
- **Adaptive Breakpoints**: Renders a bottom `NavigationBar` on phones (`< 600px`), switches automatically to a Material 3 `NavigationRail` on tablets/desktops (`>= 600px`, extended at `>= 1024px`), constrains feeds/forms to `maxWidth: 720`, and reflows the Home fleet selector between a `2×2` grid and a 4-column desktop row with zero overflow errors.
- **Routing, Motion & Theming**: Uses `usePathUrlStrategy()` for clean web routes (`/customer`, `/wallet`, `/tracking/:orderId`), `go_router` `StatefulShellRoute.indexedStack` to preserve tab scroll/form state, Material 3 Light/Dark `ColorScheme.fromSeed` theming, sweeping shimmer skeleton loaders, `Hero` transitions between Deliveries and Live Tracking, and animated CTA state transitions.
- **Portfolio Media**: Capture side-by-side mobile (`390px`) and desktop (`1280px`) GIFs directly from the running app when showcasing this repository.

## Local Setup

### 1. Start MongoDB & Go Backend
```powershell
Copy-Item .env.example backend\.env
# Fill in MONGODB_URI, JWT_SECRET, and optional Razorpay / Gemini / Google OAuth keys in backend/.env

cd backend
go run ./cmd/server
```
Or run with Docker Compose (starts MongoDB 7.0 + Go backend on `:8080`, healthcheck at `GET /health`):
```powershell
docker compose up --build -d
```

### 2. Run Flutter Client
```powershell
cd mobile
flutter pub get

# Web (Chrome)
flutter run -d chrome --web-port=3000 `
  --dart-define=API_URL=http://localhost:8080/api/v1 `
  --dart-define=WS_URL=ws://localhost:8080/ws `
  --dart-define=GOOGLE_WEB_CLIENT_ID=<your-web-client-id>

# Release Android APK
flutter build apk --release `
  --dart-define=API_URL=https://<your-api-host>/api/v1 `
  --dart-define=WS_URL=wss://<your-api-host>/ws `
  --dart-define=GOOGLE_WEB_CLIENT_ID=<your-web-client-id>
```

## Environment Variables (`backend/.env`)

| Variable | Required | Purpose |
|---|---|---|
| `PORT` | No | HTTP/WebSocket listen port (default `8080`) |
| `GIN_MODE` | No | Set to `release` in production |
| `MONGODB_URI` | Yes | MongoDB Atlas or local replica set connection URI |
| `DB_NAME` | No | MongoDB database name (default `swiftroute`) |
| `JWT_SECRET` | Yes | Secret key used to sign/verify HS256 JWTs |
| `GOOGLE_WEB_CLIENT_ID` | For Google OAuth | OAuth 2.0 Web Client ID audience for ID token verification |
| `COURIER_ALLOWLIST_EMAILS` | No | Comma-separated emails authorized for `COURIER` role |
| `RAZORPAY_KEY_ID` | For live payments | Razorpay API Key ID (omit for sandbox mode) |
| `RAZORPAY_KEY_SECRET` | For live payments | Razorpay API Key Secret for order creation & HMAC verification |
| `GEMINI_API_KEY` | For AI support | Google Gemini API key for live context-grounded support chat |

## Testing & Verification

### Backend (`backend/`)
> Note: `internal/middleware` tests run without external services. Integration suites (`internal/handlers`, `internal/repository`, `internal/service`) connect to a local MongoDB instance on `localhost:27017` and skip cleanly if unavailable.
```powershell
cd backend
go vet ./...
go test -v ./...
```

### Mobile (`mobile/`)
```powershell
cd mobile
flutter analyze --no-pub
flutter test --no-pub
```
