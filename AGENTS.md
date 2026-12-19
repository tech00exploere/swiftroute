# SwiftRoute Agent Guidelines

## Architecture & Layout
- **`backend/`**: Go `1.27.4` + Gin (`github.com/gin-gonic/gin v1.9.1`) + MongoDB Driver v2 (`go.mongodb.org/mongo-driver/v2 v2.0.0`, `2dsphere` + unique/TTL indexes) + WebSockets (`github.com/coder/websocket v1.8.12`) + HS256 JWT (`github.com/golang-jwt/jwt/v5 v5.2.1`) + Google ID Token (`google.golang.org/api v0.319.0`) + Gemini AI (`google.golang.org/genai v1.82.0`) + Razorpay REST/HMAC-SHA256 (`internal/handlers/payments.go`).
  - `cmd/server/main.go`: HTTP/WS server entrypoint (`/health`, `/api/v1/*`, `/ws`).
  - `internal/config/`: MongoDB connection & index initialization (`config.go`).
  - `internal/models/`: Domain structs (`models.go`, paise currency, GeoJSON).
  - `internal/repository/`: MongoDB queries, atomic `ClaimOrder`, ACID settlement (`repository.go`).
  - `internal/service/`: OSRM pricing (`pricing.go`) & bcrypt OTP verification (`verification.go`).
  - `internal/handlers/`: Auth/Google OAuth, orders, pricing, payments, verification, support.
  - `internal/middleware/`: Strict JWT (`auth.go`) & RBAC (`rbac.go`).
  - `internal/ws/`: Single-writer WebSocket Hub with courier OTP redaction (`hub.go`).
- **`mobile/`**: Flutter (Dart `>=3.12.0 <4.0.0`) + `flutter_riverpod ^2.5.1` + `go_router ^14.2.1` + `dio ^5.4.3+1` + Drift SQLite (`drift ^2.18.0`, `SyncOutbox`) + `flutter_map ^6.1.0` / `latlong2 ^0.9.0` + `geolocator ^13.0.1` + `web_socket_channel ^3.0.1` + `google_sign_in ^6.2.1`.
  - `lib/core/`: `database/`, `location/` (GPS + OSRM routing), `network/dio_client.dart`, `theme/`, `websocket/ws_manager.dart`.
  - `lib/features/`: `auth/`, `customer_flow/`, `courier_flow/`, `wallet/`, `support/`.
  - `lib/services/`: `geoapify_service.dart` (Geoapify/Photon/Nominatim geocoding), `payment_service.dart`.
  - `lib/widgets/live_delivery_map.dart`, `lib/router/app_router.dart`, `lib/screens/support_chat_sheet.dart`.
- **Root**: `docker-compose.yml` (`mongo:7.0` + `backend`), `.env.example`, `README.md`.

## Build, Analyze & Test Commands
### Backend (`backend/`)
- Build: `cd backend; go build ./...`
- Test: `cd backend; go test ./...`
- Run server: `cd backend; go run ./cmd/server`

### Mobile (`mobile/`)
- Dependencies: `cd mobile; flutter pub get`
- Codegen (Drift): `cd mobile; dart run build_runner build --delete-conflicting-outputs`
- Analyze: `cd mobile; flutter analyze`
- Test: `cd mobile; flutter test`
- Release APK: `cd mobile; flutter build apk --release --dart-define=API_URL=<https-api> --dart-define=WS_URL=<wss-url> --dart-define=GOOGLE_WEB_CLIENT_ID=<web-client-id>`

## Non-Negotiable Engineering Rules
- **No mock or fallback data**: Never introduce hardcoded mock data, fallback Bengaluru/test orders, placeholder secrets, or `"google_oauth"` sentinel password hashes.
- **Server is source of truth**: Authoritative pricing (`amount_paise`), Razorpay HMAC payment verification, user roles (`CUSTOMER` vs `COURIER`), OTP generation/redaction, and order state transitions live exclusively on the Go backend.
- **Zero trust on client input**: Never trust client-supplied `email`, `name`, `role`, or payment amounts; derive identity/role from verified JWTs and Google ID tokens.
- **Minimal, scoped changes**: Keep diffs minimal and scoped to the task; preserve working APIs and existing MongoDB/Drift schemas unless explicitly requested.
- **Dependency discipline**: Never add new dependencies to `go.mod` or `pubspec.yaml` without asking first.
- **Secret hygiene**: Never expose `.env` values or commit secrets, keys, or credentials.
