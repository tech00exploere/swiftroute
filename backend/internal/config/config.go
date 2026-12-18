package config

import (
	"context"
	"log/slog"
	"os"
	"time"

	"go.mongodb.org/mongo-driver/v2/bson"
	"go.mongodb.org/mongo-driver/v2/mongo"
	"go.mongodb.org/mongo-driver/v2/mongo/options"
)

type Config struct {
	Port       string
	MongoDBURI string
	DBName     string
}

func LoadConfig() *Config {
	port := os.Getenv("PORT")
	if port == "" {
		port = "8080"
	}
	uri := os.Getenv("MONGODB_URI")
	if uri == "" {
		uri = "mongodb://localhost:27017/swiftroute"
	}
	dbName := os.Getenv("DB_NAME")
	if dbName == "" {
		dbName = "swiftroute"
	}
	return &Config{
		Port:       port,
		MongoDBURI: uri,
		DBName:     dbName,
	}
}

func ConnectMongoDB(cfg *Config) (*mongo.Database, error) {
	ctx, cancel := context.WithTimeout(context.Background(), 15*time.Second)
	defer cancel()

	clientOpts := options.Client().ApplyURI(cfg.MongoDBURI)
	client, err := mongo.Connect(clientOpts)
	if err != nil {
		return nil, err
	}

	if err := client.Ping(ctx, nil); err != nil {
		return nil, err
	}

	db := client.Database(cfg.DBName)
	slog.Info("Connected to MongoDB successfully", "db", cfg.DBName)

	// Initialize Indexes
	if err := initIndexes(ctx, db); err != nil {
		slog.Error("Failed to initialize MongoDB indexes", "error", err)
		return nil, err
	}

	return db, nil
}

func initIndexes(ctx context.Context, db *mongo.Database) error {
	// 1. Users 2dsphere index on current_location & unique sparse google_sub + email indexes
	_, err := db.Collection("users").Indexes().CreateMany(ctx, []mongo.IndexModel{
		{Keys: bson.D{{Key: "current_location", Value: "2dsphere"}}},
		{
			Keys:    bson.D{{Key: "google_sub", Value: 1}},
			Options: options.Index().SetUnique(true).SetSparse(true),
		},
		{
			Keys:    bson.D{{Key: "email", Value: 1}},
			Options: options.Index().SetUnique(true).SetSparse(true),
		},
	})
	if err != nil {
		return err
	}

	// 2. Orders geospatial indexes
	_, err = db.Collection("orders").Indexes().CreateMany(ctx, []mongo.IndexModel{
		{Keys: bson.D{{Key: "pickup_location", Value: "2dsphere"}}},
		{Keys: bson.D{{Key: "dropoff_location", Value: "2dsphere"}}},
		{Keys: bson.D{{Key: "status", Value: 1}}},
	})
	if err != nil {
		return err
	}

	// 3. Ledger transactions unique idempotency key index
	_, err = db.Collection("ledger_transactions").Indexes().CreateOne(ctx, mongo.IndexModel{
		Keys:    bson.D{{Key: "idempotency_key", Value: 1}},
		Options: options.Index().SetUnique(true),
	})
	if err != nil {
		return err
	}

	// 4. Idempotency keys TTL index (24 hours)
	_, err = db.Collection("idempotency_keys").Indexes().CreateOne(ctx, mongo.IndexModel{
		Keys:    bson.D{{Key: "created_at", Value: 1}},
		Options: options.Index().SetExpireAfterSeconds(86400),
	})
	if err != nil {
		return err
	}

	// 5. Delivery events unique event_id index for deduplication
	_, err = db.Collection("delivery_events").Indexes().CreateOne(ctx, mongo.IndexModel{
		Keys:    bson.D{{Key: "event_id", Value: 1}},
		Options: options.Index().SetUnique(true),
	})
	if err != nil {
		return err
	}

	// 6. User locations 2dsphere index on location + compound status
	_, err = db.Collection("user_locations").Indexes().CreateOne(ctx, mongo.IndexModel{
		Keys: bson.D{
			{Key: "location", Value: "2dsphere"},
			{Key: "is_online", Value: 1},
			{Key: "is_available", Value: 1},
		},
	})
	if err != nil {
		return err
	}

	// 7. Quotes TTL index (auto-expire after expires_at)
	_, err = db.Collection("quotes").Indexes().CreateOne(ctx, mongo.IndexModel{
		Keys:    bson.D{{Key: "expires_at", Value: 1}},
		Options: options.Index().SetExpireAfterSeconds(0),
	})
	if err != nil {
		return err
	}

	slog.Info("MongoDB indexes initialized successfully (2dsphere, unique, TTL)")
	return nil
}