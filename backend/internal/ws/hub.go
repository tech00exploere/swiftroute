package ws

import (
	"context"
	"encoding/json"
	"log/slog"
	"net/http"
	"sync"

	"github.com/coder/websocket"
	"github.com/swiftroute/backend/internal/repository"
	"go.mongodb.org/mongo-driver/v2/bson"
)

type Client struct {
	Conn   *websocket.Conn
	UserID string
	Role   string
	RoomID string // e.g. order_id or courier radar
}

type Hub struct {
	mu      sync.Mutex
	clients map[*Client]bool
	repo    *repository.Repository
}

func NewHub(repo *repository.Repository) *Hub {
	return &Hub{
		clients: make(map[*Client]bool),
		repo:    repo,
	}
}

func (h *Hub) Register(client *Client) {
	h.mu.Lock()
	defer h.mu.Unlock()
	h.clients[client] = true
	slog.Info("WebSocket client connected", "userId", client.UserID, "role", client.Role, "room", client.RoomID)
}

func (h *Hub) Unregister(client *Client) {
	h.mu.Lock()
	defer h.mu.Unlock()
	if _, ok := h.clients[client]; ok {
		delete(h.clients, client)
		client.Conn.Close(websocket.StatusNormalClosure, "")
		slog.Info("WebSocket client disconnected", "userId", client.UserID)
	}
}

func (h *Hub) BroadcastToRoom(roomID string, message []byte) {
	h.mu.Lock()
	defer h.mu.Unlock()
	for client := range h.clients {
		if client.RoomID == roomID {
			ctx := context.Background()
			err := client.Conn.Write(ctx, websocket.MessageText, message)
			if err != nil {
				slog.Error("Failed to write websocket message", "error", err)
				client.Conn.Close(websocket.StatusInternalError, "write failed")
				delete(h.clients, client)
			}
		}
	}
}

func (h *Hub) HandleWebSocket(w http.ResponseWriter, r *http.Request, repo *repository.Repository) {
	userIDStr := r.URL.Query().Get("user_id")
	role := r.URL.Query().Get("role")
	roomID := r.URL.Query().Get("room_id")

	conn, err := websocket.Accept(w, r, &websocket.AcceptOptions{
		InsecureSkipVerify: true,
	})
	if err != nil {
		slog.Error("Failed to accept websocket connection", "error", err)
		return
	}

	client := &Client{
		Conn:   conn,
		UserID: userIDStr,
		Role:   role,
		RoomID: roomID,
	}

	h.Register(client)
	defer h.Unregister(client)

	ctx := r.Context()
	for {
		_, msg, err := conn.Read(ctx)
		if err != nil {
			break
		}

		var payload map[string]interface{}
        if err := json.Unmarshal(msg, &payload); err != nil {
			continue
		}

		// Handle live GPS telemetry from courier
		if client.Role == "courier" && payload["type"] == "gps_update" {
			lat := payload["lat"].(float64)
			lng := payload["lng"].(float64)

			if oid, err := bson.ObjectIDFromHex(client.UserID); err == nil {
				_ = repo.UpdateCourierLocation(ctx, oid, lng, lat)
			}

			// Relay to room (customer tracking this order)
			if client.RoomID != "" {
				h.BroadcastToRoom(client.RoomID, msg)
			}
		}
	}
}
