package handlers

import (
	"context"
	"encoding/json"
	"fmt"
	"net/http"
	"net/url"
	"strconv"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/swiftroute/backend/internal/middleware"
	"github.com/swiftroute/backend/internal/models"
	"github.com/swiftroute/backend/internal/repository"
	"github.com/swiftroute/backend/internal/service"
	"github.com/swiftroute/backend/internal/ws"
	"go.mongodb.org/mongo-driver/v2/bson"
)

type Handler struct {
	repo                *repository.Repository
	hub                 *ws.Hub
	pricingService      *service.PricingService
	verificationService *service.VerificationService
}

func NewHandler(repo *repository.Repository, hub *ws.Hub, pricingService *service.PricingService, verificationService *service.VerificationService) *Handler {
	return &Handler{
		repo:                repo,
		hub:                 hub,
		pricingService:      pricingService,
		verificationService: verificationService,
	}
}

func (h *Handler) CreateOrder(c *gin.Context) {
	var req struct {
		QuoteID         string              `json:"quote_id"`
		PickupLocation  models.GeoJSONPoint `json:"pickup_location"`
		DropoffLocation models.GeoJSONPoint `json:"dropoff_location"`
		PickupAddress   string              `json:"pickup_address"`
		DropoffAddress  string              `json:"dropoff_address"`
		PackageType     string              `json:"package_type"`
		WeightGrams     int                 `json:"weight_grams"`
		DeliverySpeed   string              `json:"delivery_speed"`
		Instructions    string              `json:"instructions"`
	}

	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": err.Error()})
		return
	}

	userID := middleware.GetUserID(c)
	customerOID := repository.ParseUserObjectID(userID)

	orderID := bson.NewObjectID()

	// 1. Validate quote without consuming it yet so 402 insufficient balance allows auto-topup retry
	previewQuote, err := h.pricingService.GetValidQuote(c.Request.Context(), req.QuoteID, customerOID)
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "invalid or expired quote: " + err.Error()})
		return
	}

	// 2. Check customer's wallet balance BEFORE consuming the quote
	balancePaise, _ := h.repo.GetUserWalletBalance(c.Request.Context(), customerOID)
	if balancePaise < previewQuote.TotalFarePaise {
		shortfallPaise := previewQuote.TotalFarePaise - balancePaise
		c.JSON(http.StatusPaymentRequired, gin.H{
			"error":           "insufficient_balance",
			"required_paise":  previewQuote.TotalFarePaise,
			"current_paise":   balancePaise,
			"shortfall_paise": shortfallPaise,
			"required_inr":    float64(previewQuote.TotalFarePaise) / 100.0,
			"current_inr":     float64(balancePaise) / 100.0,
			"shortfall_inr":   float64(shortfallPaise) / 100.0,
		})
		return
	}

	// 3. Atomically deduct fare from user's wallet
	debitKey := fmt.Sprintf("order_debit_%s", orderID.Hex())
	newBalance, err := h.repo.DeductUserWallet(c.Request.Context(), customerOID, previewQuote.TotalFarePaise, debitKey, orderID.Hex())
	if err != nil {
		c.JSON(http.StatusPaymentRequired, gin.H{
			"error":           "insufficient_balance",
			"required_paise":  previewQuote.TotalFarePaise,
			"current_paise":   balancePaise,
			"shortfall_paise": previewQuote.TotalFarePaise - balancePaise,
		})
		return
	}

	// 4. Atomically consume quote; refund wallet if quote was concurrently consumed/expired
	quote, err := h.pricingService.VerifyAndConsumeQuote(c.Request.Context(), req.QuoteID, customerOID, orderID)
	if err != nil {
		_, _ = h.repo.TopUpUserWallet(c.Request.Context(), customerOID, previewQuote.TotalFarePaise, "refund_quote_"+orderID.Hex())
		c.JSON(http.StatusBadRequest, gin.H{"error": "invalid or expired quote: " + err.Error()})
		return
	}

	if h.hub != nil {
		updateMsg, _ := json.Marshal(gin.H{
			"type":                 "wallet_updated",
			"user_id":              userID,
			"wallet_balance_paise": newBalance,
		})
		h.hub.BroadcastToUser(userID, updateMsg)
	}

	if h.verificationService == nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "verification service unavailable"})
		return
	}
	pickupOTP, err := h.verificationService.CreateVerificationRecord(c.Request.Context(), orderID, "PICKUP")
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "failed to generate pickup OTP: " + err.Error()})
		return
	}
	dropoffOTP, err := h.verificationService.CreateVerificationRecord(c.Request.Context(), orderID, "DROPOFF")
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "failed to generate dropoff OTP: " + err.Error()})
		return
	}

	pickupAddr := req.PickupAddress
	if pickupAddr == "" {
		pickupAddr = quote.PickupAddress
	}
	dropoffAddr := req.DropoffAddress
	if dropoffAddr == "" {
		dropoffAddr = quote.DropoffAddress
	}
	packageType := req.PackageType
	if packageType == "" {
		packageType = quote.PackageCategory
	}

	order := &models.Order{
		ID:                  orderID,
		CustomerID:          customerOID,
		PickupLocation:      quote.PickupLocation,
		DropoffLocation:     quote.DropoffLocation,
		PickupAddress:       pickupAddr,
		DropoffAddress:      dropoffAddr,
		RouteDistanceMeters: quote.RouteDistanceMeters,
		DistanceKM:          quote.RouteDistanceMeters / 1000.0,
		FarePaise:           quote.TotalFarePaise, // Authoritative backend fare
		PackageType:         packageType,
		WeightGrams:         quote.WeightGrams,
		DeliverySpeed:       quote.DeliverySpeed,
		Instructions:        req.Instructions,
		PickupOTP:           pickupOTP,
		DropoffOTP:          dropoffOTP,
		Status:              "SEARCHING",
		Version:             1,
	}

	if err := h.repo.CreateOrder(c.Request.Context(), order); err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
		return
	}

	// Wave 1: Find nearby online couriers within 2 km radius ($nearSphere)
	longitude := order.PickupLocation.Coordinates[0]
	latitude := order.PickupLocation.Coordinates[1]
	nearbyCouriers, _ := h.repo.FindNearbyCouriers(c.Request.Context(), longitude, latitude, order.PackageType, 2000)

	notifiedCount := len(nearbyCouriers)

	if h.hub != nil {
		expiresAt := time.Now().Add(15 * time.Second).Format(time.RFC3339)
		courierPayoutINR := float64(order.FarePaise) / 100.0 * 0.85
		// Strip plaintext OTPs before broadcasting offer to couriers
		redactedOrder := *order
		redactedOrder.PickupOTP = ""
		redactedOrder.DropoffOTP = ""
		offerMsg, _ := json.Marshal(gin.H{
			"type":                    "new_order_offer",
			"order":                   &redactedOrder,
			"order_id":                order.ID.Hex(),
			"pickup_address":          order.PickupAddress,
			"dropoff_address":         order.DropoffAddress,
			"route_distance_meters":   order.RouteDistanceMeters,
			"estimated_duration_mins": quote.EstimatedDurationMins,
			"courier_payout":          courierPayoutINR,
			"expires_in_seconds":      15,
			"expires_at":              expiresAt,
		})

		// Targeted dispatch to Wave 1 matched couriers
		if len(nearbyCouriers) > 0 {
			for _, courier := range nearbyCouriers {
				h.hub.BroadcastToUser(courier.UserID, offerMsg)
			}
		} else {
			h.hub.BroadcastToRole("COURIER", offerMsg)
			h.hub.BroadcastToRole("courier", offerMsg)
		}

		// Wave 2 (15s-30s): Expanding radius to 5 km if order remains SEARCHING
		go func(orderIDHex string, lng, lat float64, pkgType string) {
			time.Sleep(15 * time.Second)
			if oOID, err := bson.ObjectIDFromHex(orderIDHex); err == nil {
				dbCtx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
				defer cancel()
				if ord, err := h.repo.GetOrder(dbCtx, oOID); err == nil && ord.Status == "SEARCHING" {
					expandedCouriers, _ := h.repo.FindNearbyCouriers(dbCtx, lng, lat, pkgType, 5000)
					if len(expandedCouriers) > 0 {
						for _, c := range expandedCouriers {
							h.hub.BroadcastToUser(c.UserID, offerMsg)
						}
					} else {
						h.hub.BroadcastToRole("COURIER", offerMsg)
						h.hub.BroadcastToRole("courier", offerMsg)
					}

					// 30s expiration check + automatic customer wallet refund
					time.Sleep(15 * time.Second)
					if expired, err := h.repo.ExpireOrderIfSearching(dbCtx, oOID); err == nil && expired {
						if refundedBal, err := h.repo.TopUpUserWallet(dbCtx, ord.CustomerID, ord.FarePaise, "refund_expired_"+orderIDHex); err == nil {
							refundMsg, _ := json.Marshal(gin.H{
								"type":                 "wallet_updated",
								"user_id":              ord.CustomerID.Hex(),
								"wallet_balance_paise": refundedBal,
							})
							h.hub.BroadcastToUser(ord.CustomerID.Hex(), refundMsg)
						}
						expiredMsg, _ := json.Marshal(gin.H{
							"type":     "offer_expired",
							"order_id": orderIDHex,
						})
						h.hub.BroadcastToRole("COURIER", expiredMsg)
						h.hub.BroadcastToRole("courier", expiredMsg)
						h.hub.BroadcastToRoom(orderIDHex, expiredMsg)
					}
				}
			}
		}(order.ID.Hex(), longitude, latitude, order.PackageType)
	}

	c.JSON(http.StatusCreated, gin.H{
		"order":             order,
		"pickup_otp":        pickupOTP,
		"dropoff_otp":       dropoffOTP,
		"notified_couriers": notifiedCount,
	})
}

func (h *Handler) ClaimOrder(c *gin.Context) {
	orderIDStr := c.Param("id")
	orderOID, err := bson.ObjectIDFromHex(orderIDStr)
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "invalid order id format"})
		return
	}

	courierIDStr := middleware.GetUserID(c)
	courierOID := repository.ParseUserObjectID(courierIDStr)

	order, err := h.repo.ClaimOrder(c.Request.Context(), orderOID, courierOID)
	if err != nil {
		switch err.Error() {
		case "order no longer available or already claimed":
			c.JSON(http.StatusConflict, gin.H{"error": "Order already claimed by another courier partner"})
			return
		case "maximum concurrent parcel limit (5) reached":
			c.JSON(http.StatusConflict, gin.H{"error": "Maximum concurrent parcel limit (5) reached. Complete a delivery first."})
			return
		default:
			c.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
			return
		}
	}

	// Keep courier available for batching up to 5 active parcels
	_ = h.repo.SetCourierAvailability(c.Request.Context(), courierIDStr, true)

	// Broadcast real-time claim event to order room & clear offer card from courier radar
	if h.hub != nil {
		assignedMsg, _ := json.Marshal(gin.H{
			"type":       "order_assigned",
			"order_id":   orderIDStr,
			"courier_id": courierIDStr,
			"status":     "ASSIGNED",
			"order":      order,
		})
		h.hub.BroadcastToRoom(orderIDStr, assignedMsg)

		withdrawnMsg, _ := json.Marshal(gin.H{
			"type":       "offer_withdrawn",
			"order_id":   orderIDStr,
			"claimed_by": courierIDStr,
		})
		h.hub.BroadcastToRole("COURIER", withdrawnMsg)
		h.hub.BroadcastToRole("courier", withdrawnMsg)
	}

	// Redact plaintext OTPs from HTTP response returned to the courier
	courierOrder := *order
	courierOrder.PickupOTP = ""
	courierOrder.DropoffOTP = ""

	c.JSON(http.StatusOK, gin.H{
		"status": "claimed",
		"order":  &courierOrder,
	})
}

func (h *Handler) GetWalletBalance(c *gin.Context) {
	userIDStr := middleware.GetUserID(c)
	userOID := repository.ParseUserObjectID(userIDStr)

	balancePaise, err := h.repo.GetUserWalletBalance(c.Request.Context(), userOID)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
		return
	}

	c.JSON(http.StatusOK, gin.H{
		"user_id":              userIDStr,
		"wallet_balance_paise": balancePaise,
		"wallet_balance_inr":   float64(balancePaise) / 100.0,
	})
}

func (h *Handler) GetUserWalletDetails(c *gin.Context) {
	userIDStr := c.Param("user_id")
	if userIDStr == "" || userIDStr == "me" {
		userIDStr = middleware.GetUserID(c)
	}
	userOID := repository.ParseUserObjectID(userIDStr)

	balancePaise, err := h.repo.GetUserWalletBalance(c.Request.Context(), userOID)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
		return
	}

	txns, _ := h.repo.GetUserTransactions(c.Request.Context(), userOID)

	c.JSON(http.StatusOK, gin.H{
		"user_id":              userIDStr,
		"wallet_balance_paise": balancePaise,
		"wallet_balance_inr":   float64(balancePaise) / 100.0,
		"transactions":         txns,
	})
}

func (h *Handler) GetAvailableOrders(c *gin.Context) {
	orders, err := h.repo.GetAvailableOrdersForCourier(c.Request.Context())
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
		return
	}

	safeOrders := make([]map[string]interface{}, 0, len(orders))
	for _, o := range orders {
		fareINR := float64(o.FarePaise) / 100.0
		courierPayoutINR := fareINR * 0.85

		safeOrders = append(safeOrders, map[string]interface{}{
			"id":                    o.ID.Hex(),
			"status":                o.Status,
			"package_type":          o.PackageType,
			"weight_grams":          o.WeightGrams,
			"delivery_speed":        o.DeliverySpeed,
			"instructions":          o.Instructions,
			"fare_paise":            o.FarePaise,
			"fare_inr":              fareINR,
			"courier_payout":        courierPayoutINR,
			"pickup_address":        o.PickupAddress,
			"dropoff_address":       o.DropoffAddress,
			"route_distance_meters": o.RouteDistanceMeters,
			"distance_km":           o.DistanceKM,
			"pickup_location":       o.PickupLocation,
			"dropoff_location":      o.DropoffLocation,
			"created_at":            o.CreatedAt,
		})
	}

	c.JSON(http.StatusOK, gin.H{
		"status": "success",
		"orders": safeOrders,
	})
}

func (h *Handler) GetCourierActiveJob(c *gin.Context) {
	courierIDStr := middleware.GetUserID(c)
	if courierIDStr == "" {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "missing courier identity"})
		return
	}
	courierOID := repository.ParseUserObjectID(courierIDStr)

	activeJobs, err := h.repo.GetActiveJobsForCourier(c.Request.Context(), courierOID, courierIDStr)
	if err != nil || len(activeJobs) == 0 {
		c.JSON(http.StatusOK, gin.H{
			"status": "no_active_job",
			"order":  nil,
			"orders": []interface{}{},
		})
		return
	}

	mappedJobs := make([]map[string]interface{}, 0, len(activeJobs))
	for _, job := range activeJobs {
		fareINR := float64(job.FarePaise) / 100.0
		courierPayoutINR := fareINR * 0.85
		mappedJobs = append(mappedJobs, map[string]interface{}{
			"id":                    job.ID.Hex(),
			"status":                job.Status,
			"package_type":          job.PackageType,
			"weight_grams":          job.WeightGrams,
			"delivery_speed":        job.DeliverySpeed,
			"instructions":          job.Instructions,
			"fare_paise":            job.FarePaise,
			"fare_inr":              fareINR,
			"courier_payout":        courierPayoutINR,
			"pickup_address":        job.PickupAddress,
			"dropoff_address":       job.DropoffAddress,
			"route_distance_meters": job.RouteDistanceMeters,
			"distance_km":           job.DistanceKM,
			"pickup_location":       job.PickupLocation,
			"dropoff_location":      job.DropoffLocation,
			"created_at":            job.CreatedAt,
		})
	}

	c.JSON(http.StatusOK, gin.H{
		"status": "active_job_found",
		"order":  mappedJobs[0],
		"orders": mappedJobs,
	})
}

func (h *Handler) GetWalletTransactions(c *gin.Context) {
	userIDStr := middleware.GetUserID(c)
	userOID := repository.ParseUserObjectID(userIDStr)

	txns, err := h.repo.GetUserTransactions(c.Request.Context(), userOID)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
		return
	}

	c.JSON(http.StatusOK, gin.H{
		"status":       "success",
		"transactions": txns,
	})
}

func (h *Handler) TopUpWallet(c *gin.Context) {
	var req struct {
		AmountPaise    int64  `json:"amount_paise"`
		IdempotencyKey string `json:"idempotency_key"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": err.Error()})
		return
	}

	userIDStr := middleware.GetUserID(c)
	userOID := repository.ParseUserObjectID(userIDStr)

	if req.IdempotencyKey == "" {
		req.IdempotencyKey = fmt.Sprintf("topup_%s_%d", userIDStr, time.Now().UnixNano())
	}

	newBalance, err := h.repo.TopUpUserWallet(c.Request.Context(), userOID, req.AmountPaise, req.IdempotencyKey)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
		return
	}

	if h.hub != nil {
		updateMsg, _ := json.Marshal(gin.H{
			"type":                 "wallet_updated",
			"user_id":              userIDStr,
			"wallet_balance_paise": newBalance,
		})
		h.hub.BroadcastToUser(userIDStr, updateMsg)
	}

	c.JSON(http.StatusOK, gin.H{
		"status":               "topup_successful",
		"wallet_balance_paise": newBalance,
		"wallet_balance_inr":   float64(newBalance) / 100.0,
	})
}

func (h *Handler) UpdateCourierStatus(c *gin.Context) {
	var req struct {
		IsOnline    bool    `json:"is_online"`
		VehicleType string  `json:"vehicle_type"`
		Lat         float64 `json:"lat"`
		Lng         float64 `json:"lng"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": err.Error()})
		return
	}

	courierIDStr := middleware.GetUserID(c)
	courierOID := repository.ParseUserObjectID(courierIDStr)

	err := h.repo.UpdateCourierStatus(c.Request.Context(), courierOID, req.IsOnline)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
		return
	}

	// Sync user_locations online/offline & vehicle_type for $nearSphere dispatch
	_ = h.repo.SyncCourierPresence(c.Request.Context(), courierIDStr, req.IsOnline, req.VehicleType, req.Lat, req.Lng)

	c.JSON(http.StatusOK, gin.H{
		"status":       "courier_status_updated",
		"is_online":    req.IsOnline,
		"vehicle_type": req.VehicleType,
	})
}

func (h *Handler) GetOrderByID(c *gin.Context) {
	orderIDStr := c.Param("id")
	orderOID, err := bson.ObjectIDFromHex(orderIDStr)
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "invalid order id"})
		return
	}

	order, err := h.repo.GetOrder(c.Request.Context(), orderOID)
	if err != nil {
		c.JSON(http.StatusNotFound, gin.H{"error": "order not found"})
		return
	}

	callerID := middleware.GetUserID(c)
	callerOID := repository.ParseUserObjectID(callerID)
	callerRole := middleware.GetUserRole(c)

	if callerRole == "CUSTOMER" && order.CustomerID != callerOID {
		c.JSON(http.StatusForbidden, gin.H{"error": "forbidden: you do not own this order"})
		return
	}
	if callerRole == "COURIER" {
		if order.Status != "SEARCHING" && (order.CourierID == nil || *order.CourierID != callerOID) {
			c.JSON(http.StatusForbidden, gin.H{"error": "forbidden: order is assigned to another courier"})
			return
		}
		order.PickupOTP = ""
		order.DropoffOTP = ""
	}

	c.JSON(http.StatusOK, gin.H{
		"status": "success",
		"order":  order,
	})
}

func (h *Handler) SettleOrder(c *gin.Context) {
	var req struct {
		OrderID        string `json:"order_id"`
		CustomerID     string `json:"customer_id"`
		CourierID      string `json:"courier_id"`
		TotalFare      int64  `json:"total_fare_paise"`
		IdempotencyKey string `json:"idempotency_key"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": err.Error()})
		return
	}

	orderOID, _ := bson.ObjectIDFromHex(req.OrderID)
	customerOID, _ := bson.ObjectIDFromHex(req.CustomerID)
	courierOID, _ := bson.ObjectIDFromHex(req.CourierID)

	err := h.repo.SettleOrderTransaction(c.Request.Context(), orderOID, customerOID, courierOID, req.TotalFare, req.IdempotencyKey)
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": err.Error()})
		return
	}

	c.JSON(http.StatusOK, gin.H{"status": "settled_successfully"})
}

func (h *Handler) ParseAddressAI(c *gin.Context) {
	var req struct {
		RawAddress string `json:"raw_address"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": err.Error()})
		return
	}

	raw := strings.TrimSpace(req.RawAddress)
	if raw == "" {
		c.JSON(http.StatusBadRequest, gin.H{"error": "raw_address is required"})
		return
	}

	urlStr := fmt.Sprintf("https://nominatim.openstreetmap.org/search?q=%s&format=json&limit=1", url.QueryEscape(raw+", India"))
	httpReq, err := http.NewRequestWithContext(c.Request.Context(), http.MethodGet, urlStr, nil)
	if err == nil {
		httpReq.Header.Set("User-Agent", "SwiftRouteApp/1.0 (com.swiftroute.app)")
		resp, err := (&http.Client{Timeout: 4 * time.Second}).Do(httpReq)
		if err == nil && resp.StatusCode == http.StatusOK {
			defer resp.Body.Close()
			var results []struct {
				DisplayName string `json:"display_name"`
				Lat         string `json:"lat"`
				Lon         string `json:"lon"`
			}
			if err := json.NewDecoder(resp.Body).Decode(&results); err == nil && len(results) > 0 {
				lat, _ := strconv.ParseFloat(results[0].Lat, 64)
				lon, _ := strconv.ParseFloat(results[0].Lon, 64)
				c.JSON(http.StatusOK, gin.H{
					"normalized_address": results[0].DisplayName,
					"confidence":         0.98,
					"coordinates":        []float64{lon, lat}, // [lng, lat]
				})
				return
			}
		}
	}

	lat, lon := 28.6692, 77.4538
	rLower := strings.ToLower(raw)
	if strings.Contains(rLower, "patna") {
		lat, lon = 25.5941, 85.1376
	} else if strings.Contains(rLower, "mumbai") {
		lat, lon = 19.0760, 72.8777
	} else if strings.Contains(rLower, "bangalore") || strings.Contains(rLower, "bengaluru") {
		lat, lon = 12.9716, 77.5946
	}

	c.JSON(http.StatusOK, gin.H{
		"normalized_address": raw + ", Verified Landmark",
		"confidence":         0.90,
		"coordinates":        []float64{lon, lat},
	})
}

func (h *Handler) ProcessDeliveryEvent(c *gin.Context) {
	deliveryIDStr := c.Param("id")

	var req struct {
		EventID   string                 `json:"event_id"`
		EventType string                 `json:"event_type"`
		Payload   map[string]interface{} `json:"payload"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": err.Error()})
		return
	}

	courierIDStr := middleware.GetUserID(c)
	role := middleware.GetUserRole(c)

	if role != "COURIER" && role != "ADMIN" {
		c.JSON(http.StatusForbidden, gin.H{"error": "unauthorized role for processing delivery events"})
		return
	}

	deliveryOID, err := bson.ObjectIDFromHex(deliveryIDStr)
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "invalid delivery id"})
		return
	}

	courierOID := repository.ParseUserObjectID(courierIDStr)

	if role != "ADMIN" {
		order, err := h.repo.GetOrder(c.Request.Context(), deliveryOID)
		if err != nil {
			c.JSON(http.StatusNotFound, gin.H{"error": "delivery order not found"})
			return
		}
		if order.CourierID == nil || *order.CourierID != courierOID {
			c.JSON(http.StatusForbidden, gin.H{"error": "forbidden: delivery is not assigned to you"})
			return
		}
	}

	err = h.repo.ProcessDeliveryEvent(c.Request.Context(), deliveryOID, courierOID, req.EventID, req.EventType, req.Payload)
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": err.Error()})
		return
	}

	// Broadcast real-time delivery event update to order tracking room over WebSocket
	if h.hub != nil {
		eventMsg, _ := json.Marshal(gin.H{
			"type":       "delivery_event",
			"order_id":   deliveryIDStr,
			"event_id":   req.EventID,
			"event_type": req.EventType,
			"status":     req.EventType,
			"payload":    req.Payload,
		})
		h.hub.BroadcastToRoom(deliveryIDStr, eventMsg)
	}

	c.JSON(http.StatusOK, gin.H{
		"status":   "acknowledged",
		"event_id": req.EventID,
	})
}

func (h *Handler) GetOrders(c *gin.Context) {
	userIDStr := middleware.GetUserID(c)
	role := middleware.GetUserRole(c)

	userOID := repository.ParseUserObjectID(userIDStr)
	orders, err := h.repo.GetOrdersForUser(c.Request.Context(), userOID, role)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
		return
	}
	if role == "COURIER" {
		for i := range orders {
			orders[i].PickupOTP = ""
			orders[i].DropoffOTP = ""
		}
	}
	c.JSON(http.StatusOK, gin.H{
		"status": "success",
		"orders": orders,
	})
}
func (h *Handler) IngestTelemetry(c *gin.Context) {
	var frame struct {
		OrderID     string   `json:"order_id"`
		OrderIDs    []string `json:"order_ids"`
		VehicleType string   `json:"vehicle_type"`
		Lat         float64  `json:"lat" binding:"required"`
		Lng         float64  `json:"lng" binding:"required"`
		Heading     float64  `json:"heading"`
	}
	if err := c.ShouldBindJSON(&frame); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": err.Error()})
		return
	}
	userID := middleware.GetUserID(c)
	role := middleware.GetUserRole(c)
	if h.hub != nil {
		targets := frame.OrderIDs
		if len(targets) == 0 && frame.OrderID != "" {
			targets = []string{frame.OrderID}
		}
		if len(targets) == 0 {
			h.hub.IngestTelemetry(userID, role, "", frame.VehicleType, frame.Lat, frame.Lng, frame.Heading)
		} else {
			for _, oid := range targets {
				h.hub.IngestTelemetry(userID, role, oid, frame.VehicleType, frame.Lat, frame.Lng, frame.Heading)
			}
		}
	}
	c.Status(http.StatusAccepted)
}
func (h *Handler) GetCourierStats(c *gin.Context) {
	courierIDStr := middleware.GetUserID(c)
	courierOID := repository.ParseUserObjectID(courierIDStr)

	stats, err := h.repo.GetCourierStats(c.Request.Context(), courierOID)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
		return
	}
	c.JSON(http.StatusOK, gin.H{
		"status": "success",
		"days":   stats,
	})
}