package service

import (
	"context"
	"sync"
	"testing"
	"time"

	"github.com/swiftroute/backend/internal/models"
	"go.mongodb.org/mongo-driver/v2/bson"
	"go.mongodb.org/mongo-driver/v2/mongo"
	"go.mongodb.org/mongo-driver/v2/mongo/options"
)

func TestPricingCalculationAndQuoteFlow(t *testing.T) {
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()

	client, err := mongo.Connect(options.Client().ApplyURI("mongodb://localhost:27017/swiftroute_pricing_test?directConnection=true"))
	if err != nil {
		t.Skip("Skipping test: MongoDB not available locally")
		return
	}

	if err := client.Ping(ctx, nil); err != nil {
		t.Skip("Skipping test: MongoDB ping failed")
		return
	}

	db := client.Database("swiftroute_pricing_test")
	defer db.Drop(ctx)

	svc := NewPricingService(db)

	custID1 := bson.NewObjectID()
	custID2 := bson.NewObjectID()

	pickup := models.GeoJSONPoint{Type: "Point", Coordinates: []float64{77.5946, 12.9716}}
	dropoff := models.GeoJSONPoint{Type: "Point", Coordinates: []float64{77.6245, 12.9352}}

	// 1. Generate Quote
	quote, err := svc.GenerateQuote(ctx, custID1, pickup, dropoff, "Central Hub, M.G. Road", "Indiranagar 100ft Rd", "Small Parcel", "2-Wheeler", 2000, "Standard")
	if err != nil {
		t.Fatalf("Failed to generate quote: %v", err)
	}

	if quote.TotalFarePaise <= 0 {
		t.Errorf("Expected positive fare in paise, got %d", quote.TotalFarePaise)
	}

	// 2. Concurrent Quote Consumption Test (Multiple goroutines consuming same quote)
	var wg sync.WaitGroup
	var successCount int
	var failCount int
	var mu sync.Mutex

	for i := 0; i < 10; i++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			orderID := bson.NewObjectID()
			_, err := svc.VerifyAndConsumeQuote(context.Background(), quote.ID, custID1, orderID)

			mu.Lock()
			defer mu.Unlock()
			if err == nil {
				successCount++
			} else {
				failCount++
			}
		}()
	}

	wg.Wait()

	if successCount != 1 {
		t.Errorf("Expected exactly 1 successful quote consumption, got %d", successCount)
	}
	if failCount != 9 {
		t.Errorf("Expected exactly 9 failures for concurrent quote consumption, got %d", failCount)
	}

	// 3. Attempt cross-customer quote consumption
	quote2, err := svc.GenerateQuote(ctx, custID1, pickup, dropoff, "Central Hub, M.G. Road", "Indiranagar 100ft Rd", "Documents", "Express Priority", 1000, "Priority")
	if err != nil {
		t.Fatalf("Failed to generate quote 2: %v", err)
	}

	_, err = svc.VerifyAndConsumeQuote(ctx, quote2.ID, custID2, bson.NewObjectID())
	if err == nil {
		t.Errorf("Expected error when another customer attempts to consume quote, got nil")
	}
}
