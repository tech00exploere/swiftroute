package ws

import (
	"context"
	"encoding/json"
	"log/slog"
	"net/http"
	"strings"
	"sync"
	"time"

	"github.com/coder/websocket"
	"github.com/swiftroute/backend/internal/models"
	"github.com/swiftroute/backend/internal/repository"
)

type Client struct {
	hub       *Hub
	Conn      *websocket.Conn
	UserID    string
	Role      string
	send      chan []byte
	roomsMu   sync.RWMutex
	rooms     map[string]bool
	closeOnce sync.Once
}

type Hub struct {
	mu           sync.RWMutex
	clients      map[*Client]bool
	rooms        map[string]map[*Client]bool // roomID -> client set
	users        map[string]map[*Client]bool // userID -> client set
	roles        map[string]map[*Client]bool // role -> client set
	repo         *repository.Repository
	locMu        sync.Mutex
	lastLocation map[string]time.Time // userID -> last DB write timestamp
}

func NewHub(repo *repository.Repository) *Hub {
	return &Hub{
		clients:      make(map[*Client]bool),
		rooms:        make(map[string]map[*Client]bool),
		users:        make(map[string]map[*Client]bool),
		roles:        make(map[string]map[*Client]bool),
		repo:         repo,
		lastLocation: make(map[string]time.Time),
	}
}

func (h *Hub) Register(client *Client) {
	h.mu.Lock()
	defer h.mu.Unlock()

	h.clients[client] = true

	// User index
	if client.UserID != "" {
		if h.users[client.UserID] == nil {
			h.users[client.UserID] = make(map[*Client]bool)
		}
		h.users[client.UserID][client] = true
	}

	// Role index
	if client.Role != "" {
		if h.roles[client.Role] == nil {
			h.roles[client.Role] = make(map[*Client]bool)
		}
		h.roles[client.Role][client] = true
	}

	slog.Info("WebSocket client registered", "userId", client.UserID, "role", client.Role)
}

func (h *Hub) Unregister(client *Client) {
	client.closeOnce.Do(func() {
		close(client.send)
	})

	h.mu.Lock()
	defer h.mu.Unlock()

	if _, ok := h.clients[client]; !ok {
		return
	}
	delete(h.clients, client)

	// Clean user map
	if userSet, ok := h.users[client.UserID]; ok {
		delete(userSet, client)
		if len(userSet) == 0 {
			delete(h.users, client.UserID)
		}
	}

	// Clean role map
	if roleSet, ok := h.roles[client.Role]; ok {
		delete(roleSet, client)
		if len(roleSet) == 0 {
			delete(h.roles, client.Role)
		}
	}

	// Clean room maps
	client.roomsMu.RLock()
	for roomID := range client.rooms {
		if roomSet, ok := h.rooms[roomID]; ok {
			delete(roomSet, client)
			if len(roomSet) == 0 {
				delete(h.rooms, roomID) // Room GC
			}
		}
	}
	client.roomsMu.RUnlock()

	slog.Info("WebSocket client unregistered and room memory cleaned", "userId", client.UserID)
}

func (h *Hub) JoinRoom(client *Client, roomID string) {
	if roomID == "" {
		return
	}
	h.mu.Lock()
	defer h.mu.Unlock()

	if h.rooms[roomID] == nil {
		h.rooms[roomID] = make(map[*Client]bool)
	}
	h.rooms[roomID][client] = true

	client.roomsMu.Lock()
	client.rooms[roomID] = true
	client.roomsMu.Unlock()

	slog.Info("Client joined room", "userId", client.UserID, "roomID", roomID)
}

func (h *Hub) LeaveRoom(client *Client, roomID string) {
	if roomID == "" {
		return
	}
	h.mu.Lock()
	defer h.mu.Unlock()

	if roomSet, ok := h.rooms[roomID]; ok {
		delete(roomSet, client)
		if len(roomSet) == 0 {
			delete(h.rooms, roomID) // Room GC
		}
	}

	client.roomsMu.Lock()
	delete(client.rooms, roomID)
	client.roomsMu.Unlock()

	slog.Info("Client left room", "userId", client.UserID, "roomID", roomID)
}

func (h *Hub) BroadcastToRoom(roomID string, message []byte) {
	h.mu.RLock()
	defer h.mu.RUnlock()

	roomSet, ok := h.rooms[roomID]
	if !ok {
		return
	}

	// Prepare redacted copy once if payload contains OTP fields
	var redactedMsg []byte
	var parsed map[string]interface{}
	if err := json.Unmarshal(message, &parsed); err == nil {
		hasOTP := false
		if _, ok := parsed["pickup_otp"]; ok {
			delete(parsed, "pickup_otp")
			hasOTP = true
		}
		if _, ok := parsed["dropoff_otp"]; ok {
			delete(parsed, "dropoff_otp")
			hasOTP = true
		}
		if ord, ok := parsed["order"].(map[string]interface{}); ok {
			if _, ok := ord["pickup_otp"]; ok {
				delete(ord, "pickup_otp")
				hasOTP = true
			}
			if _, ok := ord["dropoff_otp"]; ok {
				delete(ord, "dropoff_otp")
				hasOTP = true
			}
		}
		if hasOTP {
			redactedMsg, _ = json.Marshal(parsed)
		}
	}

	for client := range roomSet {
		out := message
		if redactedMsg != nil && strings.EqualFold(client.Role, "COURIER") {
			out = redactedMsg
		}
		select {
		case client.send <- out:
		default:
			slog.Warn("Client channel full, skipping room message", "userId", client.UserID, "roomID", roomID)
		}
	}
}

func (h *Hub) BroadcastToUser(userID string, message []byte) {
	h.mu.RLock()
	defer h.mu.RUnlock()

	userSet, ok := h.users[userID]
	if !ok {
		return
	}

	for client := range userSet {
		select {
		case client.send <- message:
		default:
			slog.Warn("Client channel full, skipping user message", "userId", client.UserID)
		}
	}
}

func (h *Hub) BroadcastToRole(role string, message []byte) {
	h.mu.RLock()
	defer h.mu.RUnlock()

	roleSet, ok := h.roles[role]
	if !ok {
		return
	}

	for client := range roleSet {
		select {
		case client.send <- message:
		default:
			slog.Warn("Client channel full, skipping role message", "role", role)
		}
	}
}

func (c *Client) writePump(ctx context.Context) {
	ticker := time.NewTicker(30 * time.Second)
	defer func() {
		ticker.Stop()
		c.hub.Unregister(c)
	}()

	for {
		select {
		case msg, ok := <-c.send:
			if !ok {
				_ = c.Conn.Close(websocket.StatusNormalClosure, "channel closed")
				return
			}
			writeCtx, cancel := context.WithTimeout(ctx, 5*time.Second)
			err := c.Conn.Write(writeCtx, websocket.MessageText, msg)
			cancel()
			if err != nil {
				slog.Error("WebSocket write error", "userId", c.UserID, "error", err)
				return
			}
		case <-ticker.C:
			writeCtx, cancel := context.WithTimeout(ctx, 5*time.Second)
			err := c.Conn.Ping(writeCtx)
			cancel()
			if err != nil {
				return
			}
		case <-ctx.Done():
			return
		}
	}
}

// IngestTelemetry relays a GPS frame to the active order room and throttles MongoDB location writes to once per 5s.
func (h *Hub) IngestTelemetry(userID, role, orderID, vehicleType string, lat, lng, heading float64) {
	if vehicleType == "" {
		vehicleType = "2-Wheeler"
	}
	if orderID != "" {
		frame, _ := json.Marshal(map[string]interface{}{
			"type":      "gps_update",
			"order_id":  orderID,
			"lat":       lat,
			"lng":       lng,
			"heading":   heading,
			"timestamp": time.Now().UTC().UnixMilli(),
		})
		h.BroadcastToRoom(orderID, frame)
	}

	h.locMu.Lock()
	lastSaved, exists := h.lastLocation[userID]
	now := time.Now()
	shouldSave := !exists || now.Sub(lastSaved) >= 5*time.Second
	if shouldSave {
		h.lastLocation[userID] = now
	}
	h.locMu.Unlock()

	if shouldSave && h.repo != nil {
		userLoc := models.UserLocation{
			UserID:      userID,
			Role:        strings.ToUpper(role),
			IsOnline:    true,
			IsAvailable: orderID == "",
			VehicleType: vehicleType,
			Location: models.GeoJSONPoint{
				Type:        "Point",
				Coordinates: []float64{lng, lat},
			},
			UpdatedAt: now,
		}
		go func() {
			dbCtx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
			defer cancel()
			_ = h.repo.UpsertUserLocation(dbCtx, userLoc)
		}()
	}
}

func (h *Hub) handleCourierGPSUpdate(ctx context.Context, client *Client, payload map[string]interface{}, rawMsg []byte) {
	lat, _ := payload["lat"].(float64)
	lng, _ := payload["lng"].(float64)
	orderID, _ := payload["order_id"].(string)
	vehicleType, _ := payload["vehicle_type"].(string)
	if vehicleType == "" {
		vehicleType = "2-Wheeler"
	}

	// 1. Broadcast zero-latency telemetry to active order room
	if orderID != "" {
		h.BroadcastToRoom(orderID, rawMsg)
	}

	// 2. Throttle MongoDB write to at most once per 5 seconds per user
	h.locMu.Lock()
	lastSaved, exists := h.lastLocation[client.UserID]
	now := time.Now()
	shouldSave := !exists || now.Sub(lastSaved) >= 5*time.Second
	if shouldSave {
		h.lastLocation[client.UserID] = now
	}
	h.locMu.Unlock()

	if shouldSave && h.repo != nil {
		userLoc := models.UserLocation{
			UserID:      client.UserID,
			Role:        strings.ToUpper(client.Role),
			IsOnline:    true,
			IsAvailable: orderID == "",
			VehicleType: vehicleType,
			Location: models.GeoJSONPoint{
				Type:        "Point",
				Coordinates: []float64{lng, lat}, // Longitude first [lng, lat]
			},
			UpdatedAt: now,
		}
		go func() {
			dbCtx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
			defer cancel()
			_ = h.repo.UpsertUserLocation(dbCtx, userLoc)
		}()
	}
}

func (h *Hub) HandleWebSocket(w http.ResponseWriter, r *http.Request, repo *repository.Repository, verifiedUserID, verifiedRole string) {
	userIDStr := verifiedUserID
	role := verifiedRole
	initialRoom := r.URL.Query().Get("room_id")

	conn, err := websocket.Accept(w, r, &websocket.AcceptOptions{
		InsecureSkipVerify: true,
	})
	if err != nil {
		slog.Error("Failed to accept websocket connection", "error", err)
		return
	}

	client := &Client{
		hub:    h,
		Conn:   conn,
		UserID: userIDStr,
		Role:   role,
		send:   make(chan []byte, 256),
		rooms:  make(map[string]bool),
	}

	h.Register(client)

	if initialRoom != "" {
		h.JoinRoom(client, initialRoom)
	}

	ctx, cancel := context.WithCancel(r.Context())
	defer cancel()

	// Dedicated single-writer pump goroutine
	go client.writePump(ctx)

	// Read pump loop
	defer h.Unregister(client)

	for {
		_, msg, err := conn.Read(ctx)
		if err != nil {
			break
		}

		var payload map[string]interface{}
		if err := json.Unmarshal(msg, &payload); err != nil {
			continue
		}

		msgType, _ := payload["type"].(string)

		switch msgType {
		case "join_room":
			if roomID, ok := payload["room_id"].(string); ok && roomID != "" {
				h.JoinRoom(client, roomID)
			}
		case "leave_room":
			if roomID, ok := payload["room_id"].(string); ok && roomID != "" {
				h.LeaveRoom(client, roomID)
			}
		case "gps_update":
			if client.Role == "COURIER" || client.Role == "courier" {
				h.handleCourierGPSUpdate(ctx, client, payload, msg)
			}
		case "ping":
			select {
			case client.send <- []byte(`{"type":"pong"}`):
			default:
			}
		}
	}
}
