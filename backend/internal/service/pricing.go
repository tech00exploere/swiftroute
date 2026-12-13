package service

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"log/slog"
	"math"
	"net/http"
	"time"

	"github.com/google/uuid"
	"github.com/swiftroute/backend/internal/models"
	"go.mongodb.org/mongo-driver/v2/bson"
	"go.mongodb.org/mongo-driver/v2/mongo"
	"go.mongodb.org/mongo-driver/v2/mongo/options"
)

type PricingService struct {
	db *mongo.Database
	httpClient *http.Client
}

func NewPricingService(db *mongo.Database) *PricingService {
	return &PricingService{
		db: db,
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

// CalculateFare computes breakdown strictly in integer paise
func (s *PricingService) CalculateFare(distanceMeters float64, weightGrams int, speed string) (int64, int64, int64, int64, int64) {
	baseFare := int64(4000) // ₹40.00
	distanceCharge := int64(math.Round((distanceMeters / 1000.0) * 1200)) // ₹12.00 per km

	weightKg := float64(weightGrams) / 1000.0
	weightSurcharge := int64(math.Round(weightKg * 1000)) // ₹10.00 per kg

	prioritySurcharge := int64(0)
	if speed == "Priority" {
		prioritySurcharge = int64(5000) // ₹50.00
	}

	total := baseFare + distanceCharge + weightSurcharge + prioritySurcharge
	return baseFare, distanceCharge, weightSurcharge, prioritySurcharge, total
}

func (s *PricingService) GenerateQuote(ctx context.Context, customerID bson.ObjectID, pickup, dropoff models.GeoJSONPoint, category string, weightGrams int, speed string) (*models.Quote, error) {
	if weightGrams <= 0 || weightGrams > 20000 {
		return nil, errors.New("invalid weight: must be between 1g and 20kg (20000g)")
	}
	if category != "Documents" && category != "Small Parcel" && category != "Medium Box" && category != "Fragile Goods" {
		return nil, errors.New("unsupported package category")
	}
	if speed != "Standard" && speed != "Priority" {
		return nil, errors.New("unsupported delivery speed")
	}

	lat1, lon1 := pickup.Coordinates[1], pickup.Coordinates[0]
	lat2, lon2 := dropoff.Coordinates[1], dropoff.Coordinates[0]

	distanceMeters, durationMins := s.CalculateRoadDistanceAndDuration(lat1, lon1, lat2, lon2)
	base, dist, weightSur, prioritySur, total := s.CalculateFare(distanceMeters, weightGrams, speed)

	quoteID := "quote_" + uuid.New().String()
	now := time.Now()

	quote := &models.Quote{
		ID:                     quoteID,
		CustomerID:             customerID,
		PickupLocation:         pickup,
		DropoffLocation:        dropoff,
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
		PricingVersion:         "v2.1_alpha",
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
