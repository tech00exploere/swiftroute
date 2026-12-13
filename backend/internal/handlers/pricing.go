package handlers

import (
	"net/http"

	"github.com/gin-gonic/gin"
	"github.com/swiftroute/backend/internal/middleware"
	"github.com/swiftroute/backend/internal/models"
	"github.com/swiftroute/backend/internal/service"
	"go.mongodb.org/mongo-driver/v2/bson"
)

type PricingHandler struct {
	pricingService *service.PricingService
}

func NewPricingHandler(pricingService *service.PricingService) *PricingHandler {
	return &PricingHandler{pricingService: pricingService}
}

func (ph *PricingHandler) EstimatePricing(c *gin.Context) {
	var req struct {
		PickupLocation  models.GeoJSONPoint `json:"pickup_location"`
		DropoffLocation models.GeoJSONPoint `json:"dropoff_location"`
		PackageCategory string              `json:"package_category"`
		WeightGrams     int                 `json:"weight_grams"`
		DeliverySpeed   string              `json:"delivery_speed"`
	}

	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": err.Error()})
		return
	}

	userID := middleware.GetUserID(c)
	customerOID, err := bson.ObjectIDFromHex(userID)
	if err != nil {
		customerOID = bson.NewObjectID()
	}

	quote, err := ph.pricingService.GenerateQuote(
		c.Request.Context(),
		customerOID,
		req.PickupLocation,
		req.DropoffLocation,
		req.PackageCategory,
		req.WeightGrams,
		req.DeliverySpeed,
	)

	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": err.Error()})
		return
	}

	c.JSON(http.StatusOK, gin.H{
		"quote": quote,
	})
}
