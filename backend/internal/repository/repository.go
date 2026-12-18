package repository

import (
	"context"
	"crypto/sha256"
	"errors"
	"strings"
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

func (r *Repository) FindUserByEmail(ctx context.Context, email string) (*models.User, error) {
	var user models.User
	err := r.db.Collection("users").FindOne(ctx, bson.M{"email": strings.ToLower(strings.TrimSpace(email))}).Decode(&user)
	if err != nil {
		return nil, err
	}
	return &user, nil
}

func (r *Repository) FindUserByGoogleSub(ctx context.Context, googleSub string) (*models.User, error) {
	sub := strings.TrimSpace(googleSub)
	if sub == "" {
		return nil, errors.New("empty google_sub")
	}
	var user models.User
	err := r.db.Collection("users").FindOne(ctx, bson.M{"google_sub": sub}).Decode(&user)
	if err != nil {
		return nil, err
	}
	return &user, nil
}

func (r *Repository) LinkGoogleSubToUser(ctx context.Context, userOID bson.ObjectID, googleSub string, hasPassword bool) error {
	sub := strings.TrimSpace(googleSub)
	if sub == "" {
		return errors.New("empty google_sub")
	}
	provider := "google"
	if hasPassword {
		provider = "both"
	}
	_, err := r.db.Collection("users").UpdateOne(ctx,
		bson.M{"_id": userOID},
		bson.M{"$set": bson.M{"google_sub": sub, "auth_provider": provider, "updated_at": time.Now()}},
	)
	return err
}

func (r *Repository) UpdateUserPasswordHash(ctx context.Context, userOID bson.ObjectID, hash string) error {
	_, err := r.db.Collection("users").UpdateOne(ctx,
		bson.M{"_id": userOID},
		bson.M{"$set": bson.M{"password_hash": hash, "updated_at": time.Now()}},
	)
	return err
}

func (r *Repository) FindUserByID(ctx context.Context, userOID bson.ObjectID) (*models.User, error) {
	var user models.User
	err := r.db.Collection("users").FindOne(ctx, bson.M{"_id": userOID}).Decode(&user)
	if err != nil {
		return nil, err
	}
	return &user, nil
}

func (r *Repository) CreateUser(ctx context.Context, user *models.User) error {
	_, err := r.db.Collection("users").InsertOne(ctx, user)
	return err
}

// ParseUserObjectID parses a 24-char hex string or deterministically derives a 12-byte ObjectID from any userID string.
func ParseUserObjectID(userID string) bson.ObjectID {
	if oid, err := bson.ObjectIDFromHex(userID); err == nil {
		return oid
	}
	sum := sha256.Sum256([]byte(userID))
	var oid bson.ObjectID
	copy(oid[:], sum[:12])
	return oid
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

// ReleaseCourierSlot atomically decrements active_order_count (clamped at 0) when a courier finishes or releases a job.
func (r *Repository) ReleaseCourierSlot(ctx context.Context, courierID bson.ObjectID) error {
	_, err := r.db.Collection("users").UpdateOne(
		ctx,
		bson.M{"_id": courierID, "active_order_count": bson.M{"$gt": 0}},
		bson.M{"$inc": bson.M{"active_order_count": -1}},
	)
	return err
}

// ClaimOrder atomically reserves one of the courier's 5 active delivery slots on the users doc
// and claims the SEARCHING order via FindOneAndUpdate, rolling back the slot if the claim fails.
func (r *Repository) ClaimOrder(ctx context.Context, orderID bson.ObjectID, courierID bson.ObjectID) (*models.Order, error) {
	usersCol := r.db.Collection("users")
	ordersCol := r.db.Collection("orders")

	// 1. Ensure courier user doc exists so the atomic slot reservation has a target document
	_, _ = usersCol.UpdateOne(
		ctx,
		bson.M{"_id": courierID},
		bson.M{"$setOnInsert": bson.M{"active_order_count": 0, "updated_at": time.Now()}},
		options.UpdateOne().SetUpsert(true),
	)

	// 2. Atomically reserve 1 slot (fails if active_order_count >= 5)
	slotRes, err := usersCol.UpdateOne(
		ctx,
		bson.M{
			"_id": courierID,
			"$or": []bson.M{
				{"active_order_count": bson.M{"$lt": 5}},
				{"active_order_count": bson.M{"$exists": false}},
			},
		},
		bson.M{"$inc": bson.M{"active_order_count": 1}},
	)
	if err != nil {
		return nil, err
	}
	if slotRes.ModifiedCount == 0 {
		return nil, errors.New("maximum concurrent parcel limit (5) reached")
	}

	// 3. Atomically claim the SEARCHING order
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
	err = ordersCol.FindOneAndUpdate(ctx, filter, update, opts).Decode(&updatedOrder)
	if err != nil {
		// Roll back reserved courier slot on claim failure
		_ = r.ReleaseCourierSlot(ctx, courierID)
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
	if newStatus != "PICKED_UP" && newStatus != "IN_TRANSIT" && newStatus != "DELIVERED" && newStatus != "CANCELLED" {
		return errors.New("invalid event type / delivery milestone")
	}

	now := time.Now()
	isTerminal := newStatus == "DELIVERED" || newStatus == "CANCELLED"

	// 4. Update order status and push timeline event atomically
	updateFilter := bson.M{"_id": deliveryID, "courier_id": courierID}
	if isTerminal {
		updateFilter["status"] = bson.M{"$in": []string{"ASSIGNED", "PICKED_UP", "IN_TRANSIT"}}
	}
	res, err := ordersCol.UpdateOne(ctx,
		updateFilter,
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

	// Release courier's active slot strictly on an active -> terminal transition
	if isTerminal && res.ModifiedCount == 1 {
		_ = r.ReleaseCourierSlot(ctx, courierID)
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

func (r *Repository) GetOrder(ctx context.Context, orderID bson.ObjectID) (*models.Order, error) {
	var order models.Order
	err := r.db.Collection("orders").FindOne(ctx, bson.M{"_id": orderID}).Decode(&order)
	if err != nil {
		return nil, err
	}
	return &order, nil
}

func (r *Repository) GetUserWalletBalance(ctx context.Context, userOID bson.ObjectID) (int64, error) {
	var user models.User
	err := r.db.Collection("users").FindOne(ctx, bson.M{"_id": userOID}).Decode(&user)
	if err != nil {
		if errors.Is(err, mongo.ErrNoDocuments) {
			return 0, nil // Initial 0 balance for new accounts
		}
		return 0, err
	}
	return user.WalletBalance, nil
}

func (r *Repository) GetUserTransactions(ctx context.Context, userOID bson.ObjectID) ([]models.LedgerTransaction, error) {
	filter := bson.M{
		"$or": []bson.M{
			{"from_account": userOID.Hex()},
			{"to_account": userOID.Hex()},
		},
	}
	opts := options.Find().SetSort(bson.M{"created_at": -1}).SetLimit(50)
	cursor, err := r.db.Collection("ledger_transactions").Find(ctx, filter, opts)
	if err != nil {
		return nil, err
	}
	defer cursor.Close(ctx)

	var txns []models.LedgerTransaction
	if err := cursor.All(ctx, &txns); err != nil {
		return nil, err
	}
	if txns == nil {
		txns = []models.LedgerTransaction{}
	}
	return txns, nil
}

func (r *Repository) TopUpUserWallet(ctx context.Context, userOID bson.ObjectID, amountPaise int64, idempotencyKey string) (int64, error) {
	session, err := r.client.StartSession()
	if err != nil {
		_, err := r.db.Collection("users").UpdateOne(ctx,
			bson.M{"_id": userOID},
			bson.M{"$inc": bson.M{"wallet_balance_paise": amountPaise}},
			options.UpdateOne().SetUpsert(true),
		)
		if err != nil {
			return 0, err
		}
		return r.GetUserWalletBalance(ctx, userOID)
	}
	defer session.EndSession(ctx)

	var newBalance int64
	_, err = session.WithTransaction(ctx, func(ctx context.Context) (interface{}, error) {
		idempotencyCol := r.db.Collection("idempotency_keys")
		var existing models.IdempotencyKeyRecord
		if err := idempotencyCol.FindOne(ctx, bson.M{"_id": idempotencyKey}).Decode(&existing); err == nil {
			return nil, nil
		}

		usersCol := r.db.Collection("users")
		_, err := usersCol.UpdateOne(ctx,
			bson.M{"_id": userOID},
			bson.M{"$inc": bson.M{"wallet_balance_paise": amountPaise}},
			options.UpdateOne().SetUpsert(true),
		)
		if err != nil {
			return nil, err
		}

		_, _ = r.db.Collection("ledger_transactions").InsertOne(ctx, models.LedgerTransaction{
			ID:             bson.NewObjectID(),
			FromAccount:    "razorpay_gateway",
			ToAccount:      userOID.Hex(),
			AmountPaise:    amountPaise,
			Type:           "TOPUP",
			IdempotencyKey: idempotencyKey,
			CreatedAt:      time.Now(),
		})

		idempotencyCol.InsertOne(ctx, models.IdempotencyKeyRecord{
			ID:               idempotencyKey,
			ResponseSnapshot: "TOPPED_UP",
			CreatedAt:        time.Now(),
		})

		var updatedUser models.User
		_ = usersCol.FindOne(ctx, bson.M{"_id": userOID}).Decode(&updatedUser)
		newBalance = updatedUser.WalletBalance
		return nil, nil
	})

	if err != nil {
		return 0, err
	}
	return newBalance, nil
}

func (r *Repository) DeductUserWallet(ctx context.Context, userOID bson.ObjectID, amountPaise int64, idempotencyKey string, orderIDStr string) (int64, error) {
	session, err := r.client.StartSession()
	if err != nil {
		res, err := r.db.Collection("users").UpdateOne(ctx,
			bson.M{"_id": userOID, "wallet_balance_paise": bson.M{"$gte": amountPaise}},
			bson.M{"$inc": bson.M{"wallet_balance_paise": -amountPaise}},
		)
		if err != nil || res.ModifiedCount == 0 {
			return 0, errors.New("insufficient wallet balance")
		}
		return r.GetUserWalletBalance(ctx, userOID)
	}
	defer session.EndSession(ctx)

	var newBalance int64
	_, err = session.WithTransaction(ctx, func(ctx context.Context) (interface{}, error) {
		idempotencyCol := r.db.Collection("idempotency_keys")
		var existing models.IdempotencyKeyRecord
		if err := idempotencyCol.FindOne(ctx, bson.M{"_id": idempotencyKey}).Decode(&existing); err == nil {
			return nil, nil
		}

		usersCol := r.db.Collection("users")
		res, err := usersCol.UpdateOne(ctx,
			bson.M{"_id": userOID, "wallet_balance_paise": bson.M{"$gte": amountPaise}},
			bson.M{"$inc": bson.M{"wallet_balance_paise": -amountPaise}},
		)
		if err != nil || res.ModifiedCount == 0 {
			return nil, errors.New("insufficient wallet balance")
		}

		orderOID, _ := bson.ObjectIDFromHex(orderIDStr)
		r.db.Collection("ledger_transactions").InsertOne(ctx, models.LedgerTransaction{
			ID:             bson.NewObjectID(),
			OrderID:        orderOID,
			FromAccount:    userOID.Hex(),
			ToAccount:      "escrow",
			AmountPaise:    amountPaise,
			Type:           "ORDER_DEBIT",
			IdempotencyKey: idempotencyKey,
			CreatedAt:      time.Now(),
		})

		idempotencyCol.InsertOne(ctx, models.IdempotencyKeyRecord{
			ID:               idempotencyKey,
			ResponseSnapshot: "DEDUCTED",
			CreatedAt:        time.Now(),
		})

		var updatedUser models.User
		_ = usersCol.FindOne(ctx, bson.M{"_id": userOID}).Decode(&updatedUser)
		newBalance = updatedUser.WalletBalance
		return nil, nil
	})

	if err != nil {
		return 0, err
	}
	return newBalance, nil
}

func (r *Repository) UpdateCourierStatus(ctx context.Context, courierOID bson.ObjectID, isOnline bool) error {
	_, err := r.db.Collection("users").UpdateOne(ctx,
		bson.M{"_id": courierOID},
		bson.M{"$set": bson.M{
			"is_online":         isOnline,
			"role_capabilities": []string{"courier"},
			"updated_at":        time.Now(),
		}},
		options.UpdateOne().SetUpsert(true),
	)
	return err
}

// SetCourierAvailability updates is_available in user_locations when a courier claims or completes an order.
func (r *Repository) SetCourierAvailability(ctx context.Context, courierIDStr string, available bool) error {
	_, err := r.db.Collection("user_locations").UpdateOne(
		ctx,
		bson.M{"user_id": courierIDStr},
		bson.M{"$set": bson.M{"is_available": available, "updated_at": time.Now()}},
	)
	return err
}

// SyncCourierPresence updates user_locations online state, vehicle type, and optional coordinates.
func (r *Repository) SyncCourierPresence(ctx context.Context, courierIDStr string, isOnline bool, vehicleType string, lat, lng float64) error {
	setFields := bson.M{
		"user_id":    courierIDStr,
		"role":       "COURIER",
		"is_online":  isOnline,
		"updated_at": time.Now(),
	}
	if isOnline {
		setFields["is_available"] = true
	}
	if vehicleType != "" {
		setFields["vehicle_type"] = vehicleType
	}
	if lat != 0 && lng != 0 && lng >= -180 && lng <= 180 && lat >= -90 && lat <= 90 {
		setFields["location"] = models.GeoJSONPoint{
			Type:        "Point",
			Coordinates: []float64{lng, lat},
		}
	}
	_, err := r.db.Collection("user_locations").UpdateOne(
		ctx,
		bson.M{"user_id": courierIDStr},
		bson.M{"$set": setFields},
		options.UpdateOne().SetUpsert(true),
	)
	return err
}

// ExpireOrderIfSearching atomically transitions a SEARCHING order to EXPIRED.
func (r *Repository) ExpireOrderIfSearching(ctx context.Context, orderID bson.ObjectID) (bool, error) {
	res, err := r.db.Collection("orders").UpdateOne(
		ctx,
		bson.M{"_id": orderID, "status": "SEARCHING"},
		bson.M{
			"$set": bson.M{"status": "EXPIRED"},
			"$push": bson.M{
				"timeline_events": models.TimelineEvent{
					Status:    "EXPIRED",
					Timestamp: time.Now(),
					Note:      "Offer expired with no courier claim",
				},
			},
		},
	)
	if err != nil {
		return false, err
	}
	return res.ModifiedCount == 1, nil
}

// SettleCourierPayout credits the courier's wallet (85% of fare) idempotently when an order is delivered.
func (r *Repository) SettleCourierPayout(ctx context.Context, orderID bson.ObjectID, courierOID bson.ObjectID, farePaise int64) (int64, error) {
	courierEarnings := farePaise - (farePaise*15)/100
	if courierEarnings <= 0 {
		return 0, nil
	}
	idempotencyKey := "payout_" + orderID.Hex()

	// Check idempotency first
	var existing models.LedgerTransaction
	if err := r.db.Collection("ledger_transactions").FindOne(ctx, bson.M{"idempotency_key": idempotencyKey}).Decode(&existing); err == nil {
		return r.GetUserWalletBalance(ctx, courierOID)
	}

	_, err := r.db.Collection("users").UpdateOne(
		ctx,
		bson.M{"_id": courierOID},
		bson.M{"$inc": bson.M{"wallet_balance_paise": courierEarnings}},
		options.UpdateOne().SetUpsert(true),
	)
	if err != nil {
		return 0, err
	}

	_, _ = r.db.Collection("ledger_transactions").InsertOne(ctx, models.LedgerTransaction{
		ID:             bson.NewObjectID(),
		OrderID:        orderID,
		FromAccount:    "escrow",
		ToAccount:      courierOID.Hex(),
		AmountPaise:    courierEarnings,
		Type:           "CREDIT",
		IdempotencyKey: idempotencyKey,
		CreatedAt:      time.Now(),
	})

	return r.GetUserWalletBalance(ctx, courierOID)
}

// GetCourierStats aggregates real completed deliveries and earnings for the last 3 days from MongoDB.
func (r *Repository) GetCourierStats(ctx context.Context, courierOID bson.ObjectID) ([]map[string]interface{}, error) {
	now := time.Now()
	todayStart := time.Date(now.Year(), now.Month(), now.Day(), 0, 0, 0, 0, now.Location())
	days := []struct {
		label string
		start time.Time
		end   time.Time
	}{
		{"Today", todayStart, todayStart.Add(24 * time.Hour)},
		{"Yesterday", todayStart.Add(-24 * time.Hour), todayStart},
		{todayStart.Add(-48 * time.Hour).Format("02 Jan"), todayStart.Add(-48 * time.Hour), todayStart.Add(-24 * time.Hour)},
	}

	results := make([]map[string]interface{}, 0, len(days))
	for _, d := range days {
		filter := bson.M{
			"courier_id": courierOID,
			"status":     "DELIVERED",
			"created_at": bson.M{"$gte": d.start, "$lt": d.end},
		}
		cursor, err := r.db.Collection("orders").Find(ctx, filter)
		var orders []models.Order
		if err == nil {
			_ = cursor.All(ctx, &orders)
			cursor.Close(ctx)
		}

		var earningsPaise int64
		for _, o := range orders {
			earningsPaise += o.FarePaise - (o.FarePaise*15)/100
		}
		completed := len(orders)
		intensity := 0.0
		if completed > 0 {
			intensity = float64(completed) / 10.0
			if intensity > 1.0 {
				intensity = 1.0
			}
		}

		results = append(results, map[string]interface{}{
			"date":           d.label,
			"full_date":      d.start.Format("Jan 02, 2006"),
			"earnings_paise": earningsPaise,
			"completed":      completed,
			"intensity":      intensity,
		})
	}
	return results, nil
}

func (r *Repository) GetAvailableOrdersForCourier(ctx context.Context) ([]models.Order, error) {
	filter := bson.M{"status": "SEARCHING"}
	opts := options.Find().SetSort(bson.M{"created_at": -1}).SetLimit(20)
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

func (r *Repository) GetActiveJobForCourier(ctx context.Context, courierOID bson.ObjectID, courierIDStr string) (*models.Order, error) {
	jobs, err := r.GetActiveJobsForCourier(ctx, courierOID, courierIDStr)
	if err != nil || len(jobs) == 0 {
		return nil, errors.New("no active job")
	}
	return &jobs[0], nil
}

// GetActiveJobsForCourier returns all active orders (ASSIGNED, PICKED_UP, IN_TRANSIT) claimed by this courier.
func (r *Repository) GetActiveJobsForCourier(ctx context.Context, courierOID bson.ObjectID, courierIDStr string) ([]models.Order, error) {
	filter := bson.M{
		"$or": []bson.M{
			{"courier_id": courierOID},
			{"courier_id_str": courierIDStr},
		},
		"status": bson.M{"$in": []string{"ASSIGNED", "PICKED_UP", "IN_TRANSIT"}},
	}
	opts := options.Find().SetSort(bson.M{"created_at": 1})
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

func (r *Repository) UpsertUserLocation(ctx context.Context, loc models.UserLocation) error {
	if len(loc.Location.Coordinates) < 2 {
		return errors.New("invalid coordinates: expected [lng, lat]")
	}
	lng, lat := loc.Location.Coordinates[0], loc.Location.Coordinates[1]
	if lng < -180 || lng > 180 || lat < -90 || lat > 90 {
		return errors.New("out of bounds coordinates: longitude must be [-180, 180] and latitude [-90, 90]")
	}

	filter := bson.M{"user_id": loc.UserID}
	update := bson.M{
		"$set": bson.M{
			"user_id":      loc.UserID,
			"role":         loc.Role,
			"is_online":    loc.IsOnline,
			"is_available": loc.IsAvailable,
			"vehicle_type": loc.VehicleType,
			"location":     loc.Location,
			"updated_at":   time.Now(),
		},
	}
	opts := options.UpdateOne().SetUpsert(true)
	_, err := r.db.Collection("user_locations").UpdateOne(ctx, filter, update, opts)
	return err
}

func (r *Repository) FindNearbyCouriers(ctx context.Context, lng, lat float64, vehicleType string, radiusMeters int) ([]models.UserLocation, error) {
	cutoff := time.Now().Add(-2 * time.Minute)

	filter := bson.M{
		"role":         "COURIER",
		"is_online":    true,
		"is_available": true,
		"updated_at":   bson.M{"$gte": cutoff},
		"location": bson.M{
			"$nearSphere": bson.M{
				"$geometry": bson.M{
					"type":        "Point",
					"coordinates": []float64{lng, lat},
				},
				"$maxDistance": radiusMeters,
			},
		},
	}

	if vehicleType != "" {
		filter["vehicle_type"] = vehicleType
	}

	opts := options.Find().SetLimit(10)
	cursor, err := r.db.Collection("user_locations").Find(ctx, filter, opts)
	if err != nil {
		return nil, err
	}
	defer cursor.Close(ctx)

	var couriers []models.UserLocation
	if err := cursor.All(ctx, &couriers); err != nil {
		return nil, err
	}
	return couriers, nil
}

// CreatePaymentOrder persists a pending payment order in MongoDB for one-time verification.
func (r *Repository) CreatePaymentOrder(ctx context.Context, orderID string, userOID bson.ObjectID, amountPaise int64, mode string) error {
	_, err := r.db.Collection("payment_orders").InsertOne(ctx, bson.M{
		"_id":          orderID,
		"user_id":      userOID,
		"amount_paise": amountPaise,
		"mode":         mode,
		"status":       "CREATED",
		"created_at":   time.Now().UTC(),
	})
	return err
}

// ConsumePaymentOrder atomically transitions a CREATED payment order to PAID and returns its mode and amount.
func (r *Repository) ConsumePaymentOrder(ctx context.Context, orderID string, userOID bson.ObjectID) (string, int64, error) {
	var doc bson.M
	err := r.db.Collection("payment_orders").FindOneAndUpdate(
		ctx,
		bson.M{"_id": orderID, "user_id": userOID, "status": "CREATED"},
		bson.M{"$set": bson.M{"status": "PAID", "paid_at": time.Now().UTC()}},
	).Decode(&doc)
	if err != nil {
		return "", 0, err
	}
	mode, _ := doc["mode"].(string)
	var amt int64
	switch v := doc["amount_paise"].(type) {
	case int64:
		amt = v
	case int32:
		amt = int64(v)
	case float64:
		amt = int64(v)
	}
	return mode, amt, nil
}
