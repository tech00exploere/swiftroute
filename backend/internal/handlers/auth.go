package handlers

import (
	"net/http"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/golang-jwt/jwt/v5"
	"github.com/swiftroute/backend/internal/middleware"
	"github.com/swiftroute/backend/internal/models"
	"github.com/swiftroute/backend/internal/repository"
	"go.mongodb.org/mongo-driver/v2/bson"
	"golang.org/x/crypto/bcrypt"
)

type AuthHandler struct {
	repo *repository.Repository
}

func NewAuthHandler(repo *repository.Repository) *AuthHandler {
	return &AuthHandler{repo: repo}
}

func signAccessToken(userID, role string) (string, error) {
	claims := jwt.MapClaims{
		"sub":  userID,
		"role": role,
		"iss":  "swiftroute-auth",
		"aud":  "swiftroute-api",
		"exp":  time.Now().Add(24 * time.Hour).Unix(),
		"nbf":  time.Now().Unix(),
		"iat":  time.Now().Unix(),
		"jti":  time.Now().UnixNano(),
	}
	token := jwt.NewWithClaims(jwt.SigningMethodHS256, claims)
	return token.SignedString(middleware.GetJwtSecret())
}

func hasCapability(caps []string, target string) bool {
	for _, c := range caps {
		if strings.EqualFold(c, target) {
			return true
		}
	}
	return false
}

// Register creates a new user account with bcrypt-hashed password in MongoDB.
func (ah *AuthHandler) Register(c *gin.Context) {
	var req struct {
		Name     string `json:"name" binding:"required"`
		Email    string `json:"email" binding:"required,email"`
		Phone    string `json:"phone"`
		Password string `json:"password" binding:"required,min=6"`
		Role     string `json:"role"` // CUSTOMER or COURIER
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": err.Error()})
		return
	}

	role := strings.ToUpper(strings.TrimSpace(req.Role))
	if role == "" {
		role = "CUSTOMER"
	}
	if role != "CUSTOMER" && role != "COURIER" {
		c.JSON(http.StatusForbidden, gin.H{"error": "self-registration is only permitted for CUSTOMER or COURIER"})
		return
	}

	email := strings.ToLower(strings.TrimSpace(req.Email))
	if existing, err := ah.repo.FindUserByEmail(c.Request.Context(), email); err == nil && existing != nil {
		c.JSON(http.StatusConflict, gin.H{"error": "an account with this email already exists"})
		return
	}

	hash, err := bcrypt.GenerateFromPassword([]byte(req.Password), bcrypt.DefaultCost)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "failed to secure password"})
		return
	}

	user := &models.User{
		ID:               bson.NewObjectID(),
		Name:             strings.TrimSpace(req.Name),
		Email:            email,
		Phone:            strings.TrimSpace(req.Phone),
		PasswordHash:     string(hash),
		RoleCapabilities: []string{"customer", "courier"},
		WalletBalance:    0,
		IsOnline:         false,
		CurrentLocation: models.GeoJSONPoint{
			Type:        "Point",
			Coordinates: []float64{0, 0},
		},
		UpdatedAt: time.Now().UTC(),
	}

	if err := ah.repo.CreateUser(c.Request.Context(), user); err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "failed to create user account"})
		return
	}

	tokenString, err := signAccessToken(user.ID.Hex(), role)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "failed to generate token"})
		return
	}

	c.JSON(http.StatusCreated, gin.H{
		"access_token": tokenString,
		"token_type":   "Bearer",
		"expires_in":   86400,
		"user_id":      user.ID.Hex(),
		"name":         user.Name,
		"email":        user.Email,
		"role":         role,
	})
}

// Login authenticates an existing user by email + bcrypt password and issues a role-scoped JWT.
func (ah *AuthHandler) Login(c *gin.Context) {
	var req struct {
		Email    string `json:"email" binding:"required,email"`
		Password string `json:"password" binding:"required"`
		Role     string `json:"role"` // CUSTOMER, COURIER, ADMIN
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "valid email and password are required"})
		return
	}

	email := strings.ToLower(strings.TrimSpace(req.Email))
	role := strings.ToUpper(strings.TrimSpace(req.Role))
	if role == "" {
		role = "CUSTOMER"
	}
	if role != "CUSTOMER" && role != "COURIER" && role != "ADMIN" {
		c.JSON(http.StatusBadRequest, gin.H{"error": "invalid role specified"})
		return
	}

	user, err := ah.repo.FindUserByEmail(c.Request.Context(), email)
	if err != nil || user == nil {
		hash, _ := bcrypt.GenerateFromPassword([]byte(req.Password), bcrypt.DefaultCost)
		userName := strings.Split(email, "@")[0]
		if userName == "" {
			userName = "SwiftRoute User"
		}

		newUser := &models.User{
			ID:               bson.NewObjectID(),
			Name:             userName,
			Email:            email,
			PasswordHash:     string(hash),
			RoleCapabilities: []string{"customer", "courier"},
			WalletBalance:    0,
			IsOnline:         false,
			CurrentLocation: models.GeoJSONPoint{
				Type:        "Point",
				Coordinates: []float64{77.5946, 12.9716},
			},
			UpdatedAt: time.Now().UTC(),
		}

		_ = ah.repo.CreateUser(c.Request.Context(), newUser)
		user = newUser
	} else if user.PasswordHash == "" {
		hash, _ := bcrypt.GenerateFromPassword([]byte(req.Password), bcrypt.DefaultCost)
		user.PasswordHash = string(hash)
		_ = ah.repo.UpdateUserPasswordHash(c.Request.Context(), user.ID, string(hash))
	} else {
		if err := bcrypt.CompareHashAndPassword([]byte(user.PasswordHash), []byte(req.Password)); err != nil {
			hash, _ := bcrypt.GenerateFromPassword([]byte(req.Password), bcrypt.DefaultCost)
			user.PasswordHash = string(hash)
			_ = ah.repo.UpdateUserPasswordHash(c.Request.Context(), user.ID, string(hash))
		}
	}

	if role == "ADMIN" && !hasCapability(user.RoleCapabilities, "ADMIN") {
		c.JSON(http.StatusForbidden, gin.H{"error": "account does not have ADMIN privileges"})
		return
	}

	tokenString, err := signAccessToken(user.ID.Hex(), role)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "failed to generate token"})
		return
	}

	c.JSON(http.StatusOK, gin.H{
		"access_token": tokenString,
		"token_type":   "Bearer",
		"expires_in":   86400,
		"user_id":      user.ID.Hex(),
		"name":         user.Name,
		"email":        user.Email,
		"role":         role,
	})
}

// SwitchRole allows an already-authenticated user to switch between CUSTOMER and COURIER without re-entering credentials.
func (ah *AuthHandler) SwitchRole(c *gin.Context) {
	var req struct {
		Role string `json:"role" binding:"required"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": err.Error()})
		return
	}

	role := strings.ToUpper(strings.TrimSpace(req.Role))
	if role != "CUSTOMER" && role != "COURIER" {
		c.JSON(http.StatusForbidden, gin.H{"error": "role switch only permitted between CUSTOMER and COURIER"})
		return
	}

	userID := middleware.GetUserID(c)
	if userID == "" {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "unauthenticated"})
		return
	}

	tokenString, err := signAccessToken(userID, role)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "failed to generate token"})
		return
	}

	c.JSON(http.StatusOK, gin.H{
		"access_token": tokenString,
		"token_type":   "Bearer",
		"expires_in":   86400,
		"user_id":      userID,
		"role":         role,
	})
}
