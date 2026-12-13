package repository

import (
	"context"
	"errors"
	"time"

	"github.com/swiftroute/backend/internal/models"
	"go.mongodb.org/mongo-driver/v2/bson"
	"go.mongodb.org/mongo-driver/v2/mongo"
	"go.mongodb.org/mongo-driver/v2/mongo/options"
)

type Repository struct {
	db     *mongo.Database
	client *mongo.Client
}

func NewRepository(db *mongo.Database) *Repository {
	return &Repository{
		db:     db,
		client: db.Client(),
	}
}

// FindNearbyOnlineCouriers uses $nearSphere to locate available online couriers within maxDistanceMeters (e.g., 5000m)
func (r *Repository) FindNearbyOnlineCouriers(ctx context.Context, longitude, latitude float64, maxDistanceMeters float64) ([]models.User, error) {
	collection := r.db.Collection("users")

	filter := bson.M{
		"role_capabilities": "courier",
		"is_online":         true,
		"current_location": bson.M{
			"$nearSphere": bson.M{
				"$geometry": bson.M{
					"type":        "Point",
					"coordinates": []float64{longitude, latitude},
				},
				"$maxDistance": maxDistanceMeters,
			},
		},
	}

	cursor, err := collection.Find(ctx, filter)
	if err != nil {
		return nil, err
	}
	defer cursor.Close(ctx)

	var couriers []models.User
	if err := cursor.All(ctx, &couriers); err != nil {
		return nil, err
	}
	return couriers, nil
}

// ClaimOrder atomically claims an order using FindOneAndUpdate with status filter and version increment (Optimistic Concurrency Control)
func (r *Repository) ClaimOrder(ctx context.Context, orderID bson.ObjectID, courierID bson.ObjectID) (*models.Order, error) {
	collection := r.db.Collection("orders")

	filter := bson.M{
		"_id":    orderID,
		"status": "SEARCHING",
	}

	update := bson.M{
		"$set": bson.M{
			"status":     "ASSIGNED",
			"courier_id": courierID,
		},
		"$inc": bson.M{
			"version": 1,
		},
		"$push": bson.M{
			"timeline_events": models.TimelineEvent{
				Status:    "ASSIGNED",
				Timestamp: time.Now(),
				Note:      "Order claimed by courier " + courierID.Hex(),
			},
		},
	}

	opts := options.FindOneAndUpdate().SetReturnDocument(options.After)
	var updatedOrder models.Order
	err := collection.FindOneAndUpdate(ctx, filter, update, opts).Decode(&updatedOrder)
	if err != nil {
		if errors.Is(err, mongo.ErrNoDocuments) {
			return nil, errors.New("order no longer available or already claimed")
		}
		return nil, err
	}

	return &updatedOrder, nil
}

// SettleOrderTransaction performs ACID multi-document transaction for wallet debit/credit and immutable ledger creation
func (r *Repository) SettleOrderTransaction(ctx context.Context, orderID bson.ObjectID, customerID, courierID bson.ObjectID, totalFare int64, idempotencyKey string) error {
	session, err := r.client.StartSession()
	if err != nil {
		return err
	}
	defer session.EndSession(ctx)

	platformFee := (totalFare * 15) / 100 // 15% platform fee
	courierEarnings := totalFare - platformFee // 85% courier earnings

	_, err = session.WithTransaction(ctx, func(ctx context.Context) (interface{}, error) {
		usersCol := r.db.Collection("users")
		ledgerCol := r.db.Collection("ledger_transactions")
		idempotencyCol := r.db.Collection("idempotency_keys")

		// 1. Check idempotency
		var existing models.IdempotencyKeyRecord
		err := idempotencyCol.FindOne(ctx, bson.M{"_id": idempotencyKey}).Decode(&existing)
		if err == nil {
			return nil, nil // Already processed
		}

		// 2. Debit Customer Wallet (or escrow)
		resCust, err := usersCol.UpdateOne(ctx,
			bson.M{"_id": customerID, "wallet_balance_paise": bson.M{"$gte": totalFare}},
			bson.M{"$inc": bson.M{"wallet_balance_paise": -totalFare}},
		)
		if err != nil || resCust.MatchedCount == 0 {
			return nil, errors.New("insufficient customer funds or user not found")
		}

		// 3. Credit Courier Wallet
		resCourier, err := usersCol.UpdateOne(ctx,
			bson.M{"_id": courierID},
			bson.M{"$inc": bson.M{"wallet_balance_paise": courierEarnings}},
		)
		if err != nil || resCourier.MatchedCount == 0 {
			return nil, errors.New("courier user not found")
		}

		// 4. Write Immutable Ledger Entries
		now := time.Now()
		ledgerEntries := []interface{}{
			models.LedgerTransaction{
				ID:             bson.NewObjectID(),
				OrderID:        orderID,
				FromAccount:    customerID.Hex(),
				ToAccount:      courierID.Hex(),
				AmountPaise:    courierEarnings,
				Type:           "ORDER_SETTLEMENT",
				IdempotencyKey: idempotencyKey + "_courier",
				CreatedAt:      now,
			},
			models.LedgerTransaction{
				ID:             bson.NewObjectID(),
				OrderID:        orderID,
				FromAccount:    customerID.Hex(),
				ToAccount:      "PLATFORM_ESCROW",
				AmountPaise:    platformFee,
				Type:           "PLATFORM_FEE",
				IdempotencyKey: idempotencyKey + "_fee",
				CreatedAt:      now,
			},
		}
		_, err = ledgerCol.InsertMany(ctx, ledgerEntries)
		if err != nil {
			return nil, err
		}

		// 5. Save Idempotency Key record
		_, err = idempotencyCol.InsertOne(ctx, models.IdempotencyKeyRecord{
			ID:               idempotencyKey,
			ResponseSnapshot: "SETTLED",
			CreatedAt:        now,
		})
		if err != nil {
			return nil, err
		}

		return nil, nil
	})

	return err
}

func (r *Repository) CreateOrder(ctx context.Context, order *models.Order) error {
	if order.ID.IsZero() {
		order.ID = bson.NewObjectID()
	}
	order.Status = "SEARCHING"
	order.Version = 1
	order.CreatedAt = time.Now()
	order.TimelineEvents = []models.TimelineEvent{
		{
			Status:    "SEARCHING",
			Timestamp: order.CreatedAt,
			Note:      "Order created, searching for couriers",
		},
	}
	_, err := r.db.Collection("orders").InsertOne(ctx, order)
	return err
}

func (r *Repository) UpdateCourierLocation(ctx context.Context, courierID bson.ObjectID, lng, lat float64) error {
	_, err := r.db.Collection("users").UpdateOne(ctx,
		bson.M{"_id": courierID},
		bson.M{
			"$set": bson.M{
				"current_location": models.GeoJSONPoint{
					Type:        "Point",
					Coordinates: []float64{lng, lat},
				},
				"updated_at": time.Now(),
			},
		},
	)
	return err
}

func (r *Repository) ProcessDeliveryEvent(ctx context.Context, deliveryID bson.ObjectID, courierID bson.ObjectID, eventID string, eventType string, payload map[string]interface{}) error {
	eventsCol := r.db.Collection("delivery_events")
	ordersCol := r.db.Collection("orders")

	// 1. Idempotency Check (Deduplication)
	var existing models.DeliveryEvent
	err := eventsCol.FindOne(ctx, bson.M{"_id": eventID}).Decode(&existing)
	if err == nil {
		return nil // Already processed idempotently
	}

	// 2. Verify order exists and is assigned to this courier
	var order models.Order
	err = ordersCol.FindOne(ctx, bson.M{"_id": deliveryID, "courier_id": courierID}).Decode(&order)
	if err != nil {
		if errors.Is(err, mongo.ErrNoDocuments) {
			return errors.New("delivery order not found or not assigned to this courier")
		}
		return err
	}

	// 3. Validate state transitions
	newStatus := eventType
	if newStatus != "PICKED_UP" && newStatus != "IN_TRANSIT" && newStatus != "DELIVERED" {
		return errors.New("invalid event type / delivery milestone")
	}

	now := time.Now()

	// 4. Update order status and push timeline event atomically
	_, err = ordersCol.UpdateOne(ctx,
		bson.M{"_id": deliveryID, "courier_id": courierID},
		bson.M{
			"$set": bson.M{"status": newStatus},
			"$inc": bson.M{"version": 1},
			"$push": bson.M{
				"timeline_events": models.TimelineEvent{
					Status:    newStatus,
					Timestamp: now,
					Note:      "Milestone recorded via offline sync outbox: " + newStatus,
				},
			},
		},
	)
	if err != nil {
		return err
	}

	// 5. Insert delivery event for deduplication tracking
	_, err = eventsCol.InsertOne(ctx, models.DeliveryEvent{
		EventID:    eventID,
		DeliveryID: deliveryID,
		CourierID:  courierID,
		EventType:  eventType,
		Payload:    payload,
		CreatedAt:  now,
	})

	return err
}

func (r *Repository) GetOrdersForUser(ctx context.Context, userOID bson.ObjectID, role string) ([]models.Order, error) {
	filter := bson.M{}
	if role == "CUSTOMER" {
		filter["customer_id"] = userOID
	} else if role == "COURIER" {
		filter["courier_id"] = userOID
	}

	opts := options.Find().SetSort(bson.M{"created_at": -1}).SetLimit(50)
	cursor, err := r.db.Collection("orders").Find(ctx, filter, opts)
	if err != nil {
		return nil, err
	}
	defer cursor.Close(ctx)

	var orders []models.Order
	if err := cursor.All(ctx, &orders); err != nil {
		return nil, err
	}
	if orders == nil {
		orders = []models.Order{}
	}
	return orders, nil
}
