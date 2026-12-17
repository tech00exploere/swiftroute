package main

import (
	"context"
	"log/slog"
	"net/http"
	"os"
	"os/signal"
	"strings"
	"syscall"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/joho/godotenv"
	"github.com/swiftroute/backend/internal/config"
	"github.com/swiftroute/backend/internal/handlers"
	"github.com/swiftroute/backend/internal/middleware"
	"github.com/swiftroute/backend/internal/repository"
	"github.com/swiftroute/backend/internal/service"
	"github.com/swiftroute/backend/internal/ws"
)

func main() {
	_ = godotenv.Load()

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
	googleWebClientID := os.Getenv("GOOGLE_WEB_CLIENT_ID")
	if googleWebClientID == "" {
		slog.Warn("[Security Warning] GOOGLE_WEB_CLIENT_ID environment variable is not set; set it in .env for Google OAuth")
	}

	allowlistRaw := os.Getenv("COURIER_ALLOWLIST_EMAILS")
	var courierAllowlist []string
	if allowlistRaw != "" {
		for _, e := range strings.Split(allowlistRaw, ",") {
			if strings.TrimSpace(e) != "" {
				courierAllowlist = append(courierAllowlist, strings.TrimSpace(e))
			}
		}
	}

	h := handlers.NewHandler(repo, hub, pricingService, verificationService)
	pricingHandler := handlers.NewPricingHandler(pricingService)
	verificationHandler := handlers.NewVerificationHandler(verificationService, repo, hub)
	paymentHandler := handlers.NewPaymentHandler(repo, hub)
	supportHandler := handlers.NewSupportHandler(repo, db)
	authHandler := handlers.NewAuthHandler(repo, &handlers.RealGoogleTokenVerifier{}, googleWebClientID, courierAllowlist)

	r := gin.Default()
	r.Use(middleware.CORSMiddleware())

	// Root Welcome Endpoint & Health Check
	r.GET("/", func(c *gin.Context) {
		c.JSON(http.StatusOK, gin.H{
			"status":    "online",
			"platform":  "SwiftRoute Logistics Engine",
			"version":   "v1.0.0",
			"health":    "/health",
			"websocket": "/ws",
		})
	})
	r.GET("/health", func(c *gin.Context) {
		c.JSON(http.StatusOK, gin.H{"status": "ok", "service": "swiftroute-backend"})
	})

	// Public Routes
	api := r.Group("/api/v1")
	{
		api.POST("/auth/register", authHandler.Register)
		api.POST("/auth/login", authHandler.Login)
		api.POST("/auth/google", authHandler.GoogleLogin)
		api.POST("/ai/parse-address", h.ParseAddressAI)
	}

	// Protected Routes (JWT + RBAC)
	protected := r.Group("/api/v1")
	protected.Use(middleware.AuthMiddleware())
	{
		protected.POST("/auth/switch-role", middleware.RequireRole("CUSTOMER", "COURIER", "ADMIN"), authHandler.SwitchRole)
		protected.POST("/pricing/estimate", middleware.RequireRole("CUSTOMER", "ADMIN"), pricingHandler.EstimatePricing)
		protected.POST("/orders", middleware.RequireRole("CUSTOMER", "ADMIN"), h.CreateOrder)
		protected.GET("/orders", middleware.RequireRole("CUSTOMER", "COURIER", "ADMIN"), h.GetOrders)
		protected.GET("/orders/available", middleware.RequireRole("CUSTOMER", "COURIER", "ADMIN"), h.GetAvailableOrders)
		protected.GET("/orders/:id", middleware.RequireRole("CUSTOMER", "COURIER", "ADMIN"), h.GetOrderByID)
		protected.POST("/orders/:id/claim", middleware.RequireRole("COURIER", "ADMIN"), h.ClaimOrder)
		protected.POST("/deliveries/:id/events", middleware.RequireRole("COURIER", "ADMIN"), h.ProcessDeliveryEvent)
		protected.POST("/deliveries/:id/pickup/verify", middleware.RequireRole("COURIER", "ADMIN"), verificationHandler.VerifyPickup)
		protected.POST("/deliveries/:id/dropoff/verify", middleware.RequireRole("COURIER", "ADMIN"), verificationHandler.VerifyDropoff)
		protected.POST("/deliveries/:id/proof", middleware.RequireRole("COURIER", "ADMIN"), verificationHandler.UploadProof)
		protected.GET("/wallet/balance", middleware.RequireRole("CUSTOMER", "COURIER", "ADMIN"), h.GetWalletBalance)
		protected.GET("/wallet/transactions", middleware.RequireRole("CUSTOMER", "COURIER", "ADMIN"), h.GetWalletTransactions)
		protected.GET("/wallet/:user_id", middleware.RequireRole("CUSTOMER", "COURIER", "ADMIN"), h.GetUserWalletDetails)
		protected.POST("/wallet/topup", middleware.RequireRole("CUSTOMER", "ADMIN"), h.TopUpWallet)
		protected.POST("/wallet/settle", middleware.RequireRole("ADMIN"), h.SettleOrder)
		protected.POST("/courier/status", middleware.RequireRole("COURIER", "ADMIN"), h.UpdateCourierStatus)
		protected.POST("/courier/telemetry", middleware.RequireRole("COURIER", "ADMIN"), h.IngestTelemetry)
		protected.GET("/courier/stats", middleware.RequireRole("COURIER", "ADMIN"), h.GetCourierStats)
		protected.GET("/courier/active-job", middleware.RequireRole("COURIER", "ADMIN"), h.GetCourierActiveJob)

		// Razorpay / Payment Gateway 3-Step Verification
		protected.POST("/payments/create-order", middleware.RequireRole("CUSTOMER", "ADMIN"), paymentHandler.CreatePaymentOrder)
		protected.POST("/payments/verify", middleware.RequireRole("CUSTOMER", "ADMIN"), paymentHandler.VerifyPayment)

		// Real-Time AI Customer Care Support Endpoint
		protected.POST("/support/chat", middleware.RequireRole("CUSTOMER", "COURIER", "ADMIN"), supportHandler.Chat)
	}

	// Secured WebSocket Route (JWT verified by AuthMiddleware)
	r.GET("/ws", middleware.AuthMiddleware(), func(c *gin.Context) {
		hub.HandleWebSocket(c.Writer, c.Request, repo, middleware.GetUserID(c), middleware.GetUserRole(c))
	})

	srv := &http.Server{
		Addr:              ":" + cfg.Port,
		Handler:           r,
		ReadHeaderTimeout: 10 * time.Second,
	}

	go func() {
		slog.Info("Starting SwiftRoute secure backend server", "port", cfg.Port)
		if err := srv.ListenAndServe(); err != nil && err != http.ErrServerClosed {
			slog.Error("Failed to start HTTP server", "error", err)
			os.Exit(1)
		}
	}()

	quit := make(chan os.Signal, 1)
	signal.Notify(quit, syscall.SIGINT, syscall.SIGTERM)
	<-quit

	slog.Info("Shutting down server gracefully...")
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	if err := srv.Shutdown(ctx); err != nil {
		slog.Error("Server forced to shutdown", "error", err)
	}
}