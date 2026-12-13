# BullBear — Smart Stock Research, Portfolio Tracking & Paper Trading

BullBear is a full-stack stock market research, portfolio tracking, and paper trading application built with **Flutter** (mobile client) and **Go (Gin)** (backend API), backed by PostgreSQL and Redis.

## Architecture

- **`apps/mobile`** — Flutter mobile app (Android & iOS)
  - Real-time stock overview, market indices, and stock search
  - Stock detail view with interactive charts and historical data
  - Paper trading execution (buy/sell orders, portfolio holdings tracking, asset allocation)
  - Watchlists management and custom price alerts
  - Trading journal to record notes and insights
- **`backend/`** — Go (Gin) REST API (`:4000/api`)
  - JWT Authentication and user management
  - Market overview, stock search, and historical price data services
  - Paper trading engine & portfolio accounting
  - Watchlists, alerts, and trading journal services

## Quickstart

### 1. Configure Environment Variables

Copy `.env.example` to `.env`:

```powershell
Copy-Item .env.example .env
```

### 2. Start PostgreSQL & Redis

```powershell
docker compose up -d
```

### 3. Run the Go Backend API

```powershell
cd backend
go mod tidy
go run cmd/server/main.go
```

The Go API runs at `http://localhost:4000/api` (health check: `GET /api/health`).

### 4. Run the Flutter Mobile App

```powershell
cd apps/mobile
flutter pub get
flutter run
```
