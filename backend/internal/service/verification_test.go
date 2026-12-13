package service

import (
	"context"
	"testing"
	"time"

	"go.mongodb.org/mongo-driver/v2/bson"
	"go.mongodb.org/mongo-driver/v2/mongo"
	"go.mongodb.org/mongo-driver/v2/mongo/options"
)

func TestVerificationServiceOTPFlow(t *testing.T) {
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()

	client, err := mongo.Connect(options.Client().ApplyURI("mongodb://localhost:27017/swiftroute_verification_test?directConnection=true"))
	if err != nil {
		t.Skip("Skipping test: MongoDB not available locally")
		return
	}

	if err := client.Ping(ctx, nil); err != nil {
		t.Skip("Skipping test: MongoDB ping failed")
		return
	}

	db := client.Database("swiftroute_verification_test")
	defer db.Drop(ctx)

	svc := NewVerificationService(db)
	deliveryID := bson.NewObjectID()

	// 1. Create Pickup OTP
	otp, err := svc.CreateVerificationRecord(ctx, deliveryID, "PICKUP")
	if err != nil {
		t.Fatalf("Failed to create verification record: %v", err)
	}

	if len(otp) != 6 {
		t.Errorf("Expected 6-digit OTP, got %s", otp)
	}

	// 2. Test incorrect OTP attempt
	err = svc.VerifyOTP(ctx, deliveryID, "PICKUP", "000000")
	if err == nil {
		t.Errorf("Expected error for incorrect OTP, got nil")
	}

	// 3. Test correct OTP verification
	err = svc.VerifyOTP(ctx, deliveryID, "PICKUP", otp)
	if err != nil {
		t.Errorf("Expected successful verification with correct OTP, got %v", err)
	}

	// 4. Test OTP reuse (should fail because it's single-use)
	err = svc.VerifyOTP(ctx, deliveryID, "PICKUP", otp)
	if err == nil {
		t.Errorf("Expected error when reusing consumed OTP, got nil")
	}
}
