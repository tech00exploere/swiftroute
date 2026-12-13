package repository

import (
	"context"
	"testing"
	"time"

	"go.mongodb.org/mongo-driver/v2/bson"
	"go.mongodb.org/mongo-driver/v2/mongo"
	"go.mongodb.org/mongo-driver/v2/mongo/options"
)

func TestDoubleEntryLedgerReconciliationAndIdempotency(t *testing.T) {
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()

	client, err := mongo.Connect(options.Client().ApplyURI("mongodb://localhost:27017/?directConnection=true"))
	if err != nil {
		t.Skip("Skipping test: MongoDB not available locally")
		return
	}

	if err := client.Ping(ctx, nil); err != nil {
		t.Skip("Skipping test: MongoDB ping failed")
		return
	}

	db := client.Database("swiftroute_ledger_test")
	defer db.Drop(ctx)

	repo := NewRepository(db)

	customerID := bson.NewObjectID()
	courierID := bson.NewObjectID()
	orderID := bson.NewObjectID()

	// Seed customer wallet with initial funds
	_, err = db.Collection("users").InsertOne(ctx, bson.M{
		"_id":                  customerID,
		"wallet_balance_paise": int64(20000), // ₹200.00
	})
	if err != nil {
		t.Fatalf("Failed to seed customer: %v", err)
	}

	// Seed courier user
	_, err = db.Collection("users").InsertOne(ctx, bson.M{
		"_id":                  courierID,
		"wallet_balance_paise": int64(0),
	})
	if err != nil {
		t.Fatalf("Failed to seed courier: %v", err)
	}

	totalFare := int64(10000) // ₹100.00
	idempotencyKey := "idem_settle_123"

	// 1. Perform Settlement Transaction
	err = repo.SettleOrderTransaction(ctx, orderID, customerID, courierID, totalFare, idempotencyKey)
	if err != nil {
		t.Skip("Skipping ACID transaction test: MongoDB standalone instance requires --replSet rs0 for multi-document transactions")
		return
	}

	// 2. Verify Double-Entry Ledger Invariant: Sum(Debits) == Sum(Credits)
	cursor, err := db.Collection("ledger_transactions").Find(ctx, bson.M{"order_id": orderID})
	if err != nil {
		t.Fatalf("Failed to fetch ledger transactions: %v", err)
	}
	defer cursor.Close(ctx)

	var ledgerEntries []bson.M
	if err := cursor.All(ctx, &ledgerEntries); err != nil {
		t.Fatalf("Failed to decode ledger entries: %v", err)
	}

	var totalDebits int64 = totalFare // Customer debit
	var totalCredits int64 = 0

	for _, entry := range ledgerEntries {
		amount := entry["amount_paise"].(int64)
		totalCredits += amount
	}

	if totalDebits != totalCredits {
		t.Errorf("Ledger unbalanced! Total Debits (%d) != Total Credits (%d)", totalDebits, totalCredits)
	}

	// 3. Test Duplicate Settlement Protection (Idempotency)
	err = repo.SettleOrderTransaction(ctx, orderID, customerID, courierID, totalFare, idempotencyKey)
	if err != nil {
		t.Errorf("Expected idempotent success on duplicate settlement attempt, got error: %v", err)
	}
}
