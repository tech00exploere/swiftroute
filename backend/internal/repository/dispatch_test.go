package repository

import (
	"context"
	"os"
	"sync"
	"testing"
	"time"

	"github.com/swiftroute/backend/internal/models"
	"go.mongodb.org/mongo-driver/v2/bson"
	"go.mongodb.org/mongo-driver/v2/mongo"
	"go.mongodb.org/mongo-driver/v2/mongo/options"
)

func TestConcurrentOrderClaim(t *testing.T) {
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()

	mongoURI := os.Getenv("MONGODB_URI")
	if mongoURI == "" {
		mongoURI = "mongodb+srv://personal1997rjs_db_user:HuvSC1OXPVOcazOL@cluster0.6nuvcvx.mongodb.net/swiftroute_test?retryWrites=true&w=majority"
	}

	client, err := mongo.Connect(options.Client().ApplyURI(mongoURI))
	if err != nil {
		t.Skip("Skipping test: MongoDB connection failed")
		return
	}

	if err := client.Ping(ctx, nil); err != nil {
		t.Skip("Skipping test: MongoDB not reachable")
		return
	}

	db := client.Database("swiftroute_test_dispatch")
	defer db.Drop(ctx)

	repo := NewRepository(db)

	// Create a test order in SEARCHING state
	orderID := bson.NewObjectID()
	order := &models.Order{
		ID: orderID,
		PickupLocation: models.GeoJSONPoint{
			Type:        "Point",
			Coordinates: []float64{77.5946, 12.9716},
		},
		DropoffLocation: models.GeoJSONPoint{
			Type:        "Point",
			Coordinates: []float64{77.6245, 12.9352},
		},
		FarePaise: 15000,
		Status:    "SEARCHING",
		Version:   1,
	}
	if err := repo.CreateOrder(ctx, order); err != nil {
		t.Fatalf("Failed to create order: %v", err)
	}

	// Fire 10 concurrent goroutines trying to claim the exact same order
	var wg sync.WaitGroup
	var successCount int
	var conflictCount int
	var mu sync.Mutex

	for i := 0; i < 10; i++ {
		wg.Add(1)
		go func(idx int) {
			defer wg.Done()
			courierOID := bson.NewObjectID()
			_, err := repo.ClaimOrder(context.Background(), orderID, courierOID)

			mu.Lock()
			defer mu.Unlock()
			if err == nil {
				successCount++
			} else {
				conflictCount++
			}
		}(i)
	}

	wg.Wait()

	if successCount != 1 {
		t.Errorf("Expected exactly 1 successful claim, got %d", successCount)
	}
	if conflictCount != 9 {
		t.Errorf("Expected exactly 9 conflicts, got %d", conflictCount)
	}
}
