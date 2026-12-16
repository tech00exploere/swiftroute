package handlers

import (
	"encoding/json"
	"fmt"
	"net/http"
	"os"
	"path/filepath"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/swiftroute/backend/internal/middleware"
	"github.com/swiftroute/backend/internal/repository"
	"github.com/swiftroute/backend/internal/service"
	"github.com/swiftroute/backend/internal/ws"
	"go.mongodb.org/mongo-driver/v2/bson"
)

type VerificationHandler struct {
	verificationService *service.VerificationService
	repo                *repository.Repository
	hub                 *ws.Hub
}

func NewVerificationHandler(verificationService *service.VerificationService, repo *repository.Repository, hub *ws.Hub) *VerificationHandler {
	return &VerificationHandler{
		verificationService: verificationService,
		repo:                repo,
		hub:                 hub,
	}
}

func (vh *VerificationHandler) VerifyPickup(c *gin.Context) {
	deliveryIDStr := c.Param("id")
	var req struct {
		OTP string `json:"otp"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": err.Error()})
		return
	}

	courierIDStr := middleware.GetUserID(c)
	deliveryOID, err := bson.ObjectIDFromHex(deliveryIDStr)
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "invalid delivery id"})
		return
	}
	courierOID := repository.ParseUserObjectID(courierIDStr)

	if middleware.GetUserRole(c) != "ADMIN" {
		order, err := vh.repo.GetOrder(c.Request.Context(), deliveryOID)
		if err != nil {
			c.JSON(http.StatusNotFound, gin.H{"error": "delivery order not found"})
			return
		}
		if order.CourierID == nil || *order.CourierID != courierOID {
			c.JSON(http.StatusForbidden, gin.H{"error": "forbidden: delivery is not assigned to you"})
			return
		}
	}

	// 1. Verify OTP
	err = vh.verificationService.VerifyOTP(c.Request.Context(), deliveryOID, "PICKUP", req.OTP)
	if err != nil {
		c.JSON(http.StatusUnauthorized, gin.H{"error": err.Error()})
		return
	}

	// 2. Transition delivery to PICKED_UP
	err = vh.repo.ProcessDeliveryEvent(c.Request.Context(), deliveryOID, courierOID, "pickup_verified_"+fmt.Sprint(time.Now().Unix()), "PICKED_UP", map[string]interface{}{"verified": true})
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "failed to update delivery state: " + err.Error()})
		return
	}

	// Broadcast pickup_verified over WebSocket
	if vh.hub != nil {
		verifiedMsg, _ := json.Marshal(gin.H{
			"type":     "pickup_verified",
			"order_id": deliveryIDStr,
			"status":   "PICKED_UP",
		})
		vh.hub.BroadcastToRoom(deliveryIDStr, verifiedMsg)
	}

	c.JSON(http.StatusOK, gin.H{"status": "pickup_verified_successfully"})
}

func (vh *VerificationHandler) VerifyDropoff(c *gin.Context) {
	deliveryIDStr := c.Param("id")
	var req struct {
		OTP string `json:"otp"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": err.Error()})
		return
	}

	courierIDStr := middleware.GetUserID(c)
	deliveryOID, err := bson.ObjectIDFromHex(deliveryIDStr)
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "invalid delivery id"})
		return
	}
	courierOID := repository.ParseUserObjectID(courierIDStr)

	if middleware.GetUserRole(c) != "ADMIN" {
		order, err := vh.repo.GetOrder(c.Request.Context(), deliveryOID)
		if err != nil {
			c.JSON(http.StatusNotFound, gin.H{"error": "delivery order not found"})
			return
		}
		if order.CourierID == nil || *order.CourierID != courierOID {
			c.JSON(http.StatusForbidden, gin.H{"error": "forbidden: delivery is not assigned to you"})
			return
		}
	}

	// 1. Verify Recipient OTP
	err = vh.verificationService.VerifyOTP(c.Request.Context(), deliveryOID, "DROPOFF", req.OTP)
	if err != nil {
		c.JSON(http.StatusUnauthorized, gin.H{"error": err.Error()})
		return
	}

	// 2. Transition delivery to DELIVERED
	err = vh.repo.ProcessDeliveryEvent(c.Request.Context(), deliveryOID, courierOID, "dropoff_verified_"+fmt.Sprint(time.Now().Unix()), "DELIVERED", map[string]interface{}{"verified": true})
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "failed to finalize delivery state: " + err.Error()})
		return
	}

	// 3. Settle courier 85% payout idempotently, restore availability, & broadcast wallet_updated
	_ = vh.repo.SetCourierAvailability(c.Request.Context(), courierIDStr, true)
	if order, err := vh.repo.GetOrder(c.Request.Context(), deliveryOID); err == nil && order != nil {
		if newBal, err := vh.repo.SettleCourierPayout(c.Request.Context(), deliveryOID, courierOID, order.FarePaise); err == nil && vh.hub != nil {
			walletMsg, _ := json.Marshal(gin.H{
				"type":                 "wallet_updated",
				"user_id":              courierIDStr,
				"order_id":             deliveryIDStr,
				"wallet_balance_paise": newBal,
			})
			vh.hub.BroadcastToUser(courierIDStr, walletMsg)
		}
	}

	// Broadcast delivery_completed over WebSocket
	if vh.hub != nil {
		completedMsg, _ := json.Marshal(gin.H{
			"type":     "delivery_completed",
			"order_id": deliveryIDStr,
			"status":   "DELIVERED",
		})
		vh.hub.BroadcastToRoom(deliveryIDStr, completedMsg)
	}

	c.JSON(http.StatusOK, gin.H{"status": "delivery_completed_successfully"})
}

func (vh *VerificationHandler) UploadProof(c *gin.Context) {
	deliveryIDStr := c.Param("id")
	deliveryOID, err := bson.ObjectIDFromHex(deliveryIDStr)
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "invalid delivery id"})
		return
	}

	file, err := c.FormFile("proof_image")
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "proof_image file is required"})
		return
	}

	if file.Size > 10*1024*1024 { // 10MB limit
		c.JSON(http.StatusBadRequest, gin.H{"error": "file size exceeds 10MB limit"})
		return
	}

	uploadDir := "./storage/proofs"
	_ = os.MkdirAll(uploadDir, 0755)

	filename := fmt.Sprintf("%s_%s%s", deliveryIDStr, fmt.Sprint(time.Now().Unix()), filepath.Ext(file.Filename))
	dst := filepath.Join(uploadDir, filename)

	if err := c.SaveUploadedFile(file, dst); err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "failed to save proof image"})
		return
	}

	_ = vh.verificationService.AttachProof(c.Request.Context(), deliveryOID, dst)

	c.JSON(http.StatusOK, gin.H{
		"status":    "proof_uploaded_successfully",
		"proof_ref": dst,
	})
}
