package main

import (
	"log/slog"
	"os"

	"github.com/gin-gonic/gin"
	"github.com/swiftroute/backend/internal/config"
	"github.com/swiftroute/backend/internal/handlers"
	"github.com/swiftroute/backend/internal/middleware"
	"github.com/swiftroute/backend/internal/repository"
	"github.com/swiftroute/backend/internal/service"
	"github.com/swiftroute/backend/internal/ws"
)

func main() {
	logger := slog.New(slog.NewJSONHandler(os.Stdout, nil))
	slog.SetDefault(logger)

	cfg := config.LoadConfig()

	db, err := config.ConnectMongoDB(cfg)
	if err != nil {
		slog.Error("Failed to connect to MongoDB", "error", err)
		os.Exit(1)
	}

	repo := repository.NewRepository(db)
	pricingService := service.NewPricingService(db)
	verificationService := service.NewVerificationService(db)
	hub := ws.NewHub(repo)
	h := handlers.NewHandler(repo, hub, pricingService, verificationService)
	pricingHandler := handlers.NewPricingHandler(pricingService)
	verificationHandler := handlers.NewVerificationHandler(verificationService, repo)
	authHandler := handlers.NewAuthHandler()

	r := gin.Default()
	r.Use(middleware.CORSMiddleware())

	// Public Routes
	api := r.Group("/api/v1")
	{
		api.POST("/auth/login", authHandler.Login)
		api.POST("/ai/parse-address", h.ParseAddressAI)
	}

	// Protected Routes (JWT + RBAC)
	protected := r.Group("/api/v1")
	protected.Use(middleware.AuthMiddleware())
	{
		protected.POST("/pricing/estimate", middleware.RequireRole("CUSTOMER", "ADMIN"), pricingHandler.EstimatePricing)
		protected.POST("/orders", middleware.RequireRole("CUSTOMER", "ADMIN"), h.CreateOrder)
		protected.GET("/orders", middleware.RequireRole("CUSTOMER", "COURIER", "ADMIN"), h.GetOrders)
		protected.POST("/orders/:id/claim", middleware.RequireRole("COURIER", "ADMIN"), h.ClaimOrder)
		protected.POST("/deliveries/:id/events", middleware.RequireRole("COURIER", "ADMIN"), h.ProcessDeliveryEvent)
		protected.POST("/deliveries/:id/pickup/verify", middleware.RequireRole("COURIER", "ADMIN"), verificationHandler.VerifyPickup)
		protected.POST("/deliveries/:id/dropoff/verify", middleware.RequireRole("COURIER", "ADMIN"), verificationHandler.VerifyDropoff)
		protected.POST("/deliveries/:id/proof", middleware.RequireRole("COURIER", "ADMIN"), verificationHandler.UploadProof)
		protected.POST("/wallet/settle", middleware.RequireRole("ADMIN"), h.SettleOrder)
	}

	// Secured WebSocket Route (Token in query param or header verified before upgrade)
	r.GET("/ws", middleware.AuthMiddleware(), func(c *gin.Context) {
		hub.HandleWebSocket(c.Writer, c.Request, repo)
	})

	slog.Info("Starting SwiftRoute secure backend server with OTP & Proof of Delivery", "port", cfg.Port)
	if err := r.Run(":" + cfg.Port); err != nil {
		slog.Error("Server terminated", "error", err)
	}
}
