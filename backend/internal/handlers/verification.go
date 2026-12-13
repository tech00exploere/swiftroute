package handlers

import (
	"fmt"
	"net/http"
	"os"
	"path/filepath"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/swiftroute/backend/internal/middleware"
	"github.com/swiftroute/backend/internal/repository"
	"github.com/swiftroute/backend/internal/service"
	"go.mongodb.org/mongo-driver/v2/bson"
)

type VerificationHandler struct {
	verificationService *service.VerificationService
	repo                *repository.Repository
}

func NewVerificationHandler(verificationService *service.VerificationService, repo *repository.Repository) *VerificationHandler {
	return &VerificationHandler{verificationService: verificationService, repo: repo}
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
	courierOID, _ := bson.ObjectIDFromHex(courierIDStr)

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
	courierOID, _ := bson.ObjectIDFromHex(courierIDStr)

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

	if file.Size > 10 * 1024 * 1024 { // 10MB limit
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
