package service

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"log/slog"
	"math"
	"net/http"
	"strings"
	"time"

	"github.com/google/uuid"
	"github.com/swiftroute/backend/internal/models"
	"go.mongodb.org/mongo-driver/v2/bson"
	"go.mongodb.org/mongo-driver/v2/mongo"
	"go.mongodb.org/mongo-driver/v2/mongo/options"
)

type PricingService struct {
	db         *mongo.Database
	httpClient *http.Client
}

func NewPricingService(db *mongo.Database) *PricingService {
	return &PricingService{
		db:         db,
		httpClient: &http.Client{Timeout: 3 * time.Second},
	}
}

type osrmResponse struct {
	Code   string `json:"code"`
	Routes []struct {
		Distance float64 `json:"distance"` // meters
		Duration float64 `json:"duration"` // seconds
	} `json:"routes"`
}

// CalculateRoadDistanceAndDuration queries OSRM public routing API with 3s timeout, falling back to Haversine approximation
func (s *PricingService) CalculateRoadDistanceAndDuration(lat1, lon1, lat2, lon2 float64) (float64, int) {
	url := fmt.Sprintf("http://router.project-osrm.org/route/v1/driving/%f,%f;%f,%f?overview=false", lon1, lat1, lon2, lat2)

	req, err := http.NewRequestWithContext(context.Background(), http.MethodGet, url, nil)
	if err == nil {
		resp, err := s.httpClient.Do(req)
		if err == nil && resp.StatusCode == http.StatusOK {
			defer resp.Body.Close()
			var osrm osrmResponse
			if err := json.NewDecoder(resp.Body).Decode(&osrm); err == nil && osrm.Code == "Ok" && len(osrm.Routes) > 0 {
				distanceMeters := osrm.Routes[0].Distance
				durationMins := int(math.Ceil(osrm.Routes[0].Duration / 60.0))
				return distanceMeters, durationMins
			}
		}
	}

	slog.Warn("OSRM routing provider unavailable or timed out; falling back to road circuity approximation")

	// Haversine fallback with road circuity factor
	const earthRadiusMeters = 6371000.0
	dLat := (lat2 - lat1) * (math.Pi / 180.0)
	dLon := (lon2 - lon1) * (math.Pi / 180.0)

	a := math.Sin(dLat/2)*math.Sin(dLat/2) +
		math.Cos(lat1*(math.Pi/180.0))*math.Cos(lat2*(math.Pi/180.0))*
			math.Sin(dLon/2)*math.Sin(dLon/2)
	c := 2 * math.Atan2(math.Sqrt(a), math.Sqrt(1-a))
	straightLineMeters := earthRadiusMeters * c

	roadDistanceMeters := straightLineMeters * 1.35
	estimatedDurationMins := int(math.Ceil(roadDistanceMeters / 333.0))

	return roadDistanceMeters, estimatedDurationMins
}

// CalculateFare computes pricing: Base Formula ((distance in km * 10) / 1.5) * Vehicle Multipliers:
// 2-Wheeler -> 3.0x multiplier
// Trucks & Tempo -> 1.0x multiplier
// Express Priority -> 3.0x multiplier
// Packers & Movers -> 4.0x multiplier
func (s *PricingService) CalculateFare(distanceMeters float64, weightGrams int, speed string, vehicleType string) (int64, int64, int64, int64, int64) {
	distKm := distanceMeters / 1000.0
	if distKm < 0.1 {
		distKm = 1.0 // minimum 1km
	}

	baseRate := (distKm * 10.0) / 1.5
	multiplier := 1.0
	vLower := strings.ToLower(vehicleType)

	if strings.Contains(vLower, "2-wheeler") || strings.Contains(vLower, "wheeler") {
		multiplier = 3.0
	} else if strings.Contains(vLower, "truck") || strings.Contains(vLower, "tempo") {
		multiplier = 1.0
	} else if strings.Contains(vLower, "express") || strings.Contains(vLower, "priority") || speed == "Priority" {
		multiplier = 3.0
	} else if strings.Contains(vLower, "packers") || strings.Contains(vLower, "movers") {
		multiplier = 4.0
	}

	fareINR := baseRate * multiplier
	total := int64(math.Round(fareINR * 100.0)) // Convert to paise
	if total < 1000 {                           // minimum 10 INR (1000 paise)
		total = 1000
	}

	baseFare := total
	distanceCharge := int64(0)
	weightSurcharge := int64(0)
	prioritySurcharge := int64(0)

	return baseFare, distanceCharge, weightSurcharge, prioritySurcharge, total
}

func (s *PricingService) GenerateQuote(ctx context.Context, customerID bson.ObjectID, pickup, dropoff models.GeoJSONPoint, pickupAddr, dropoffAddr, category string, vehicleType string, weightGrams int, speed string) (*models.Quote, error) {
	if weightGrams <= 0 || weightGrams > 20000 {
		return nil, errors.New("invalid weight: must be between 1g and 20kg (20000g)")
	}
	if category == "" {
		category = "Small Parcel"
	}
	if speed != "Standard" && speed != "Priority" {
		speed = "Standard"
	}

	lat1, lon1 := pickup.Coordinates[1], pickup.Coordinates[0]
	lat2, lon2 := dropoff.Coordinates[1], dropoff.Coordinates[0]

	distanceMeters, durationMins := s.CalculateRoadDistanceAndDuration(lat1, lon1, lat2, lon2)
	base, dist, weightSur, prioritySur, total := s.CalculateFare(distanceMeters, weightGrams, speed, vehicleType)

	quoteID := "quote_" + uuid.New().String()
	now := time.Now()

	quote := &models.Quote{
		ID:                     quoteID,
		CustomerID:             customerID,
		PickupLocation:         pickup,
		DropoffLocation:        dropoff,
		PickupAddress:          pickupAddr,
		DropoffAddress:         dropoffAddr,
		PackageCategory:        category,
		WeightGrams:            weightGrams,
		DeliverySpeed:          speed,
		RouteDistanceMeters:    distanceMeters,
		EstimatedDurationMins:  durationMins,
		BaseFarePaise:          base,
		DistanceChargePaise:    dist,
		WeightSurchargePaise:   weightSur,
		PrioritySurchargePaise: prioritySur,
		TotalFarePaise:         total,
		PricingVersion:         "v4.0_multipliers",
		CreatedAt:              now,
		ExpiresAt:              now.Add(10 * time.Minute),
		Consumed:               false,
	}

	collection := s.db.Collection("quotes")
	_, err := collection.InsertOne(ctx, quote)
	if err != nil {
		return nil, err
	}

	return quote, nil
}

// GetValidQuote reads an unconsumed, non-expired quote belonging to customerID without consuming it.
func (s *PricingService) GetValidQuote(ctx context.Context, quoteID string, customerID bson.ObjectID) (*models.Quote, error) {
	var quote models.Quote
	err := s.db.Collection("quotes").FindOne(ctx, bson.M{
		"_id":         quoteID,
		"consumed":    false,
		"customer_id": customerID,
		"expires_at":  bson.M{"$gt": time.Now()},
	}).Decode(&quote)
	if err != nil {
		if errors.Is(err, mongo.ErrNoDocuments) {
			return nil, errors.New("quote not found, already consumed, expired, or belongs to another customer")
		}
		return nil, err
	}
	return &quote, nil
}

// VerifyAndConsumeQuote atomically consumes a quote using FindOneAndUpdate to prevent concurrent double-booking
func (s *PricingService) VerifyAndConsumeQuote(ctx context.Context, quoteID string, customerID bson.ObjectID, orderID bson.ObjectID) (*models.Quote, error) {
	collection := s.db.Collection("quotes")

	filter := bson.M{
		"_id":         quoteID,
		"consumed":    false,
		"customer_id": customerID,
		"expires_at":  bson.M{"$gt": time.Now()},
	}

	update := bson.M{
		"$set": bson.M{
			"consumed":            true,
			"associated_order_id": orderID,
		},
	}

	opts := options.FindOneAndUpdate().SetReturnDocument(options.After)
	var updatedQuote models.Quote
	err := collection.FindOneAndUpdate(ctx, filter, update, opts).Decode(&updatedQuote)
	if err != nil {
		if errors.Is(err, mongo.ErrNoDocuments) {
			return nil, errors.New("quote not found, already consumed, expired, or belongs to another customer")
		}
		return nil, err
	}

	return &updatedQuote, nil
}
