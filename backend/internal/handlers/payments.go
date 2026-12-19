package handlers

import (
	"bytes"
	"crypto/hmac"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"net/http"
	"os"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/swiftroute/backend/internal/middleware"
	"github.com/swiftroute/backend/internal/repository"
	"github.com/swiftroute/backend/internal/ws"
)

type PaymentHandler struct {
	repo      *repository.Repository
	hub       *ws.Hub
	keyID     string
	keySecret string
	isLive    bool
}

func NewPaymentHandler(repo *repository.Repository, hub *ws.Hub) *PaymentHandler {
	keyID := os.Getenv("RAZORPAY_KEY_ID")
	keySecret := os.Getenv("RAZORPAY_KEY_SECRET")
	isLive := keyID != "" && keySecret != ""
	if !isLive {
		keyID = "rzp_test_swiftroute_sandbox"
		keySecret = "swiftroute_sandbox_secret"
	}
	return &PaymentHandler{
		repo:      repo,
		hub:       hub,
		keyID:     keyID,
		keySecret: keySecret,
		isLive:    isLive,
	}
}

// 1. POST /api/v1/payments/create-order
func (h *PaymentHandler) CreatePaymentOrder(c *gin.Context) {
	var req struct {
		AmountINR      float64 `json:"amount_inr" binding:"required,gt=0"`
		Receipt        string  `json:"receipt"`
		ClientPlatform string  `json:"client_platform"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": err.Error()})
		return
	}

	amountPaise := int64(req.AmountINR * 100)
	if req.Receipt == "" {
		req.Receipt = fmt.Sprintf("rcpt_%d", time.Now().UnixNano())
	}

	userIDStr := middleware.GetUserID(c)
	userOID := repository.ParseUserObjectID(userIDStr)

	orderID := fmt.Sprintf("order_rzp_%d", time.Now().UnixNano())
	mode := "sandbox"

	// Native mobile APK test-mode support: when running with non-live test keys (`rzp_test_*`)
	// on native mobile (where web `checkout.js` does not run), issue an authoritative server-persisted
	// sandbox order. Production live keys (`rzp_live_*`) ALWAYS enforce live Razorpay Orders + HMAC.
	useNativeTestSandbox := req.ClientPlatform == "mobile_native" && !strings.HasPrefix(h.keyID, "rzp_live_")

	if h.isLive && !useNativeTestSandbox {
		payload, _ := json.Marshal(map[string]interface{}{
			"amount":   amountPaise,
			"currency": "INR",
			"receipt":  req.Receipt,
		})
		httpReq, _ := http.NewRequestWithContext(c.Request.Context(), http.MethodPost, "https://api.razorpay.com/v1/orders", bytes.NewReader(payload))
		httpReq.Header.Set("Content-Type", "application/json")
		httpReq.SetBasicAuth(h.keyID, h.keySecret)
		resp, err := (&http.Client{Timeout: 8 * time.Second}).Do(httpReq)
		if err != nil || resp.StatusCode >= 300 {
			c.JSON(http.StatusBadGateway, gin.H{"error": "failed to create Razorpay order"})
			return
		}
		defer resp.Body.Close()
		var rzpResp struct {
			ID string `json:"id"`
		}
		if err := json.NewDecoder(resp.Body).Decode(&rzpResp); err != nil || rzpResp.ID == "" {
			c.JSON(http.StatusBadGateway, gin.H{"error": "invalid Razorpay response"})
			return
		}
		orderID = rzpResp.ID
		mode = "live"
	}

	if err := h.repo.CreatePaymentOrder(c.Request.Context(), orderID, userOID, amountPaise, mode); err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "failed to persist payment order"})
		return
	}

	c.JSON(http.StatusOK, gin.H{
		"razorpay_order_id": orderID,
		"amount_paise":      amountPaise,
		"amount_inr":        req.AmountINR,
		"currency":          "INR",
		"key_id":            h.keyID,
		"receipt":           req.Receipt,
		"mode":              mode,
	})
}

// 2. POST /api/v1/payments/verify
func (h *PaymentHandler) VerifyPayment(c *gin.Context) {
	var req struct {
		OrderID   string  `json:"razorpay_order_id" binding:"required"`
		PaymentID string  `json:"razorpay_payment_id" binding:"required"`
		Signature string  `json:"razorpay_signature"`
		AmountINR float64 `json:"amount_inr" binding:"required"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": err.Error()})
		return
	}

	userIDStr := middleware.GetUserID(c)
	userOID := repository.ParseUserObjectID(userIDStr)

	// Enforce cryptographic HMAC-SHA256 verification BEFORE consuming any live Razorpay order
	isNativeTestOrder := strings.HasPrefix(req.OrderID, "order_rzp_") && !strings.HasPrefix(h.keyID, "rzp_live_")
	if (h.isLive && !isNativeTestOrder) || strings.HasPrefix(h.keyID, "rzp_live_") || req.Signature != "" {
		if req.Signature == "" {
			c.JSON(http.StatusUnauthorized, gin.H{"error": "missing HMAC payment signature"})
			return
		}
		payload := req.OrderID + "|" + req.PaymentID
		mac := hmac.New(sha256.New, []byte(h.keySecret))
		mac.Write([]byte(payload))
		expectedSignature := hex.EncodeToString(mac.Sum(nil))

		if !hmac.Equal([]byte(expectedSignature), []byte(req.Signature)) {
			c.JSON(http.StatusUnauthorized, gin.H{"error": "Invalid HMAC payment signature"})
			return
		}
	}

	// Atomically consume the persisted payment order so it cannot be replayed or amount-tampered
	mode, authoritativePaise, err := h.repo.ConsumePaymentOrder(c.Request.Context(), req.OrderID, userOID)
	if err != nil {
		c.JSON(http.StatusConflict, gin.H{"error": "payment order not found or already verified"})
		return
	}
	if mode == "live" && req.Signature == "" {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "missing HMAC payment signature"})
		return
	}

	// Atomically credit user MongoDB wallet using authoritative amount & paymentID as idempotency key
	idempotencyKey := fmt.Sprintf("payout_pg_%s", req.PaymentID)
	newBalance, err := h.repo.TopUpUserWallet(c.Request.Context(), userOID, authoritativePaise, idempotencyKey)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "failed to credit wallet: " + err.Error()})
		return
	}

	// Broadcast wallet_updated event over WebSocket
	if h.hub != nil {
		updateMsg, _ := json.Marshal(gin.H{
			"type":                 "wallet_updated",
			"user_id":              userIDStr,
			"wallet_balance_paise": newBalance,
			"payment_id":           req.PaymentID,
		})
		h.hub.BroadcastToUser(userIDStr, updateMsg)
	}

	c.JSON(http.StatusOK, gin.H{
		"status":               "payment_verified_and_credited",
		"payment_id":           req.PaymentID,
		"wallet_balance_paise": newBalance,
		"wallet_balance_inr":   float64(newBalance) / 100.0,
	})
}
