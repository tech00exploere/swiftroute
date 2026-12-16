FROM golang:1.27-alpine AS builder

WORKDIR /app
RUN apk add --no-cache git ca-certificates

COPY go.mod go.sum ./
RUN go mod download

COPY . .
RUN CGO_ENABLED=0 GOOS=linux go build -ldflags="-s -w" -o /server ./cmd/server/main.go

FROM alpine:3.21
RUN apk add --no-cache ca-certificates tzdata && adduser -D -H swiftroute
WORKDIR /app
COPY --from=builder /server .
RUN mkdir -p /app/storage/proofs && chown -R swiftroute:swiftroute /app

USER swiftroute
EXPOSE 8080
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
  CMD wget -qO- http://localhost:8080/health || exit 1
CMD ["./server"]
