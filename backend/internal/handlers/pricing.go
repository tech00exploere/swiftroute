package handlers

import (
	"net/http"

	"github.com/gin-gonic/gin"
	"github.com/swiftroute/backend/internal/middleware"
	"github.com/swiftroute/backend/internal/models"
	"github.com/swiftroute/backend/internal/repository"
	"github.com/swiftroute/backend/internal/service"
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
		PickupAddress   string              `json:"pickup_address"`
		DropoffAddress  string              `json:"dropoff_address"`
		PackageCategory string              `json:"package_category"`
		PackageType     string              `json:"package_type"`
		VehicleType     string              `json:"vehicle_type"`
		WeightGrams     int                 `json:"weight_grams"`
		DeliverySpeed   string              `json:"delivery_speed"`
	}

	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": err.Error()})
		return
	}

	userID := middleware.GetUserID(c)
	customerOID := repository.ParseUserObjectID(userID)

	vehicleStr := req.PackageType
	if vehicleStr == "" {
		vehicleStr = req.VehicleType
	}
	if vehicleStr == "" {
		vehicleStr = req.PackageCategory
	}

	quote, err := ph.pricingService.GenerateQuote(
		c.Request.Context(),
		customerOID,
		req.PickupLocation,
		req.DropoffLocation,
		req.PickupAddress,
		req.DropoffAddress,
		req.PackageCategory,
		vehicleStr,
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
