package handlers

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"

	"github.com/gin-gonic/gin"
	"github.com/swiftroute/backend/internal/models"
	"github.com/swiftroute/backend/internal/repository"
	"go.mongodb.org/mongo-driver/v2/bson"
)

func TestClaimOrderBatchCapAndOTPRedaction(t *testing.T) {
	gin.SetMode(gin.TestMode)
	db, cleanup := setupTestDB(t)
	if db == nil {
		return
	}
	defer cleanup()

	repo := repository.NewRepository(db)
	h := NewHandler(repo, nil, nil, nil)

	courierOID := bson.NewObjectID()
	r := gin.New()
	r.POST("/api/v1/orders/:id/claim", func(c *gin.Context) {
		c.Set("userID", courierOID.Hex())
		c.Set("role", "COURIER")
		h.ClaimOrder(c)
	})

	// Create 6 SEARCHING orders with plaintext OTPs
	orderIDs := make([]bson.ObjectID, 6)
	for i := 0; i < 6; i++ {
		oid := bson.NewObjectID()
		orderIDs[i] = oid
		err := repo.CreateOrder(context.Background(), &models.Order{
			ID:         oid,
			CustomerID: bson.NewObjectID(),
			PickupLocation: models.GeoJSONPoint{
				Type:        "Point",
				Coordinates: []float64{77.4538, 28.6692},
			},
			DropoffLocation: models.GeoJSONPoint{
				Type:        "Point",
				Coordinates: []float64{77.3910, 28.5355},
			},
			FarePaise:  15000,
			PickupOTP:  "123456",
			DropoffOTP: "654321",
		})
		if err != nil {
			t.Fatalf("Failed to create test order %d: %v", i, err)
		}
	}

	// First 5 claims must succeed (200 OK) AND redact pickup_otp / dropoff_otp
	for i := 0; i < 5; i++ {
		w := httptest.NewRecorder()
		req, _ := http.NewRequest("POST", "/api/v1/orders/"+orderIDs[i].Hex()+"/claim", nil)
		r.ServeHTTP(w, req)

		if w.Code != http.StatusOK {
			t.Fatalf("Expected 200 on claim %d, got %d: %s", i+1, w.Code, w.Body.String())
		}

		var resp struct {
			Status string                 `json:"status"`
			Order  map[string]interface{} `json:"order"`
		}
		if err := json.Unmarshal(w.Body.Bytes(), &resp); err != nil {
			t.Fatalf("Failed to decode claim response: %v", err)
		}
		if _, hasPickup := resp.Order["pickup_otp"]; hasPickup {
			t.Errorf("ClaimOrder response leaked pickup_otp to COURIER")
		}
		if _, hasDropoff := resp.Order["dropoff_otp"]; hasDropoff {
			t.Errorf("ClaimOrder response leaked dropoff_otp to COURIER")
		}
	}

	// 6th claim must be rejected (409 Conflict) due to 5-parcel cap
	w6 := httptest.NewRecorder()
	req6, _ := http.NewRequest("POST", "/api/v1/orders/"+orderIDs[5].Hex()+"/claim", nil)
	r.ServeHTTP(w6, req6)
	if w6.Code != http.StatusConflict {
		t.Errorf("Expected 409 on 6th concurrent claim, got %d: %s", w6.Code, w6.Body.String())
	}

	// Completing 1 active order releases a slot so the 6th order can now be claimed
	if err := repo.ProcessDeliveryEvent(context.Background(), orderIDs[0], courierOID, "evt_deliver_0", "DELIVERED", map[string]interface{}{}); err != nil {
		t.Fatalf("Failed to mark order 0 delivered: %v", err)
	}

	w6Retry := httptest.NewRecorder()
	req6Retry, _ := http.NewRequest("POST", "/api/v1/orders/"+orderIDs[5].Hex()+"/claim", nil)
	r.ServeHTTP(w6Retry, req6Retry)
	if w6Retry.Code != http.StatusOK {
		t.Errorf("Expected 200 after releasing a slot via DELIVERED, got %d: %s", w6Retry.Code, w6Retry.Body.String())
	}
}
