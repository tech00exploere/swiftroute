package models

import (
	"time"

	"go.mongodb.org/mongo-driver/v2/bson"
)

type GeoJSONPoint struct {
	Type        string    `bson:"type" json:"type"` // "Point"
	Coordinates []float64 `bson:"coordinates" json:"coordinates"` // [longitude, latitude]
}

type User struct {
	ID               bson.ObjectID `bson:"_id,omitempty" json:"id,omitempty"`
	GoogleSub        string        `bson:"google_sub,omitempty" json:"google_sub,omitempty"`
	AuthProvider     string        `bson:"auth_provider" json:"auth_provider"` // "google" or "password"
	Name             string        `bson:"name" json:"name"`
	Email            string        `bson:"email,omitempty" json:"email,omitempty"`
	Phone            string        `bson:"phone" json:"phone"`
	PasswordHash     string        `bson:"password_hash,omitempty" json:"-"`
	RoleCapabilities []string      `bson:"role_capabilities" json:"role_capabilities"` // ["customer"] or ["courier"]
	WalletBalance    int64         `bson:"wallet_balance_paise" json:"wallet_balance_paise"`
	IsOnline         bool          `bson:"is_online" json:"is_online"`
	CurrentLocation  GeoJSONPoint  `bson:"current_location" json:"current_location"`
	UpdatedAt        time.Time     `bson:"updated_at" json:"updated_at"`
}

type UserLocation struct {
	ID          string       `bson:"_id,omitempty" json:"id,omitempty"`
	UserID      string       `bson:"user_id" json:"user_id"`
	Role        string       `bson:"role" json:"role"`                 // "COURIER" or "CUSTOMER"
	IsOnline    bool         `bson:"is_online" json:"is_online"`
	IsAvailable bool         `bson:"is_available" json:"is_available"` // True when not on active delivery
	VehicleType string       `bson:"vehicle_type" json:"vehicle_type"` // "2-Wheeler", "Trucks & Tempo", etc.
	Location    GeoJSONPoint `bson:"location" json:"location"`
	UpdatedAt   time.Time    `bson:"updated_at" json:"updated_at"`
}

type TimelineEvent struct {
	Status    string    `bson:"status" json:"status"`
	Timestamp time.Time `bson:"timestamp" json:"timestamp"`
	Note      string    `bson:"note" json:"note"`
}

type Order struct {
	ID                  bson.ObjectID   `bson:"_id,omitempty" json:"id,omitempty"`
	CustomerID          bson.ObjectID   `bson:"customer_id" json:"customer_id"`
	CourierID           *bson.ObjectID  `bson:"courier_id,omitempty" json:"courier_id,omitempty"`
	PickupLocation      GeoJSONPoint    `bson:"pickup_location" json:"pickup_location"`
	DropoffLocation     GeoJSONPoint    `bson:"dropoff_location" json:"dropoff_location"`
	PickupAddress       string          `bson:"pickup_address" json:"pickup_address"`
	DropoffAddress      string          `bson:"dropoff_address" json:"dropoff_address"`
	RouteDistanceMeters float64         `bson:"route_distance_meters" json:"route_distance_meters"`
	DistanceKM          float64         `bson:"distance_km" json:"distance_km"`
	FarePaise           int64           `bson:"fare_paise" json:"fare_paise"`
	PackageType         string          `bson:"package_type" json:"package_type"`
	WeightGrams         int             `bson:"weight_grams" json:"weight_grams"`
	DeliverySpeed       string          `bson:"delivery_speed" json:"delivery_speed"`
	Instructions        string          `bson:"instructions" json:"instructions"`
	PickupOTP           string          `bson:"pickup_otp,omitempty" json:"pickup_otp,omitempty"`
	DropoffOTP          string          `bson:"dropoff_otp,omitempty" json:"dropoff_otp,omitempty"`
	Status              string          `bson:"status" json:"status"` // SEARCHING, ASSIGNED, PICKED_UP, DELIVERED, CANCELLED
	Version             int64           `bson:"version" json:"version"`
	TimelineEvents      []TimelineEvent `bson:"timeline_events" json:"timeline_events"`
	CreatedAt           time.Time       `bson:"created_at" json:"created_at"`
}

type Quote struct {
	ID                     string         `bson:"_id" json:"quote_id"`
	CustomerID             bson.ObjectID  `bson:"customer_id" json:"customer_id"`
	PickupLocation         GeoJSONPoint   `bson:"pickup_location" json:"pickup_location"`
	DropoffLocation        GeoJSONPoint   `bson:"dropoff_location" json:"dropoff_location"`
	PickupAddress          string         `bson:"pickup_address" json:"pickup_address"`
	DropoffAddress         string         `bson:"dropoff_address" json:"dropoff_address"`
	PackageCategory        string         `bson:"package_category" json:"package_category"`
	WeightGrams            int            `bson:"weight_grams" json:"weight_grams"`
	DeliverySpeed          string         `bson:"delivery_speed" json:"delivery_speed"`
	RouteDistanceMeters    float64        `bson:"route_distance_meters" json:"route_distance_meters"`
	EstimatedDurationMins  int            `bson:"estimated_duration_mins" json:"estimated_duration_mins"`
	BaseFarePaise          int64          `bson:"base_fare_paise" json:"base_fare_paise"`
	DistanceChargePaise    int64          `bson:"distance_charge_paise" json:"distance_charge_paise"`
	WeightSurchargePaise   int64          `bson:"weight_surcharge_paise" json:"weight_surcharge_paise"`
	PrioritySurchargePaise int64          `bson:"priority_surcharge_paise" json:"priority_surcharge_paise"`
	TotalFarePaise         int64          `bson:"total_fare_paise" json:"total_fare_paise"`
	PricingVersion         string         `bson:"pricing_version" json:"pricing_version"`
	CreatedAt              time.Time      `bson:"created_at" json:"created_at"`
	ExpiresAt              time.Time      `bson:"expires_at" json:"expires_at"`
	Consumed               bool           `bson:"consumed" json:"consumed"`
	AssociatedOrderID      *bson.ObjectID `bson:"associated_order_id,omitempty" json:"associated_order_id,omitempty"`
}

type LedgerTransaction struct {
	ID             bson.ObjectID `bson:"_id,omitempty" json:"id,omitempty"`
	OrderID        bson.ObjectID `bson:"order_id" json:"order_id"`
	FromAccount    string        `bson:"from_account" json:"from_account"` // customer_id or escrow
	ToAccount      string        `bson:"to_account" json:"to_account"`     // courier_id or platform_fee
	AmountPaise    int64         `bson:"amount_paise" json:"amount_paise"`
	Type           string        `bson:"type" json:"type"` // ORDER_SETTLEMENT, PLATFORM_FEE
	IdempotencyKey string        `bson:"idempotency_key" json:"idempotency_key"`
	CreatedAt      time.Time     `bson:"created_at" json:"created_at"`
}

type DeliveryEvent struct {
	EventID    string        `bson:"_id" json:"event_id"`
	DeliveryID bson.ObjectID `bson:"delivery_id" json:"delivery_id"`
	CourierID  bson.ObjectID `bson:"courier_id" json:"courier_id"`
	EventType  string        `bson:"event_type" json:"event_type"`
	Payload    bson.M        `bson:"payload" json:"payload"`
	CreatedAt  time.Time     `bson:"created_at" json:"created_at"`
}

type VerificationRecord struct {
	ID          bson.ObjectID `bson:"_id,omitempty" json:"id,omitempty"`
	DeliveryID  bson.ObjectID `bson:"delivery_id" json:"delivery_id"`
	Stage       string        `bson:"stage" json:"stage"` // PICKUP or DROPOFF
	OTPHash     string        `bson:"otp_hash" json:"otp_hash"`
	ExpiresAt   time.Time     `bson:"expires_at" json:"expires_at"`
	Attempts    int           `bson:"attempts" json:"attempts"`
	MaxAttempts int           `bson:"max_attempts" json:"max_attempts"`
	Consumed    bool          `bson:"consumed" json:"consumed"`
	ProofRef    string        `bson:"proof_ref,omitempty" json:"proof_ref,omitempty"`
	CreatedAt   time.Time     `bson:"created_at" json:"created_at"`
}

type IdempotencyKeyRecord struct {
	ID               string      `bson:"_id" json:"id"` // UUID
	ResponseSnapshot interface{} `bson:"response_snapshot" json:"response_snapshot"`
	CreatedAt        time.Time   `bson:"created_at" json:"created_at"`
}
