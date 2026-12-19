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
	repo              *repository.Repository
	verifier          GoogleTokenVerifier
	googleWebClientID string
	courierAllowlist  map[string]bool
}

func NewAuthHandler(repo *repository.Repository, verifier GoogleTokenVerifier, googleWebClientID string, courierAllowlist []string) *AuthHandler {
	allowMap := make(map[string]bool)
	for _, email := range courierAllowlist {
		e := strings.ToLower(strings.TrimSpace(email))
		if e != "" {
			allowMap[e] = true
		}
	}
	if verifier == nil {
		verifier = &RealGoogleTokenVerifier{}
	}
	return &AuthHandler{
		repo:              repo,
		verifier:          verifier,
		googleWebClientID: googleWebClientID,
		courierAllowlist:  allowMap,
	}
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
	if role == "COURIER" && len(ah.courierAllowlist) > 0 && !ah.courierAllowlist[email] {
		c.JSON(http.StatusForbidden, gin.H{"error": "this email is not authorized to register as COURIER"})
		return
	}
	if existing, err := ah.repo.FindUserByEmail(c.Request.Context(), email); err == nil && existing != nil {
		c.JSON(http.StatusConflict, gin.H{"error": "an account with this email already exists"})
		return
	}

	hash, err := bcrypt.GenerateFromPassword([]byte(req.Password), bcrypt.DefaultCost)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "failed to secure password"})
		return
	}

	capabilities := []string{"customer"}
	if role == "COURIER" {
		capabilities = []string{"courier", "customer"}
	}

	user := &models.User{
		ID:               bson.NewObjectID(),
		AuthProvider:     "password",
		Name:             strings.TrimSpace(req.Name),
		Email:            email,
		Phone:            strings.TrimSpace(req.Phone),
		PasswordHash:     string(hash),
		RoleCapabilities: capabilities,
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

	canSwitchCourier := role == "COURIER" || hasCapability(user.RoleCapabilities, "COURIER") || ah.courierAllowlist[email]

	c.JSON(http.StatusCreated, gin.H{
		"access_token":          tokenString,
		"token_type":            "Bearer",
		"expires_in":            86400,
		"user_id":               user.ID.Hex(),
		"name":                  user.Name,
		"email":                 user.Email,
		"role":                  role,
		"role_capabilities":     user.RoleCapabilities,
		"can_switch_to_courier": canSwitchCourier,
	})
}

// Login authenticates an existing user by email + bcrypt password. Rejects users with auth_provider == "google" or empty password_hash.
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
		c.JSON(http.StatusUnauthorized, gin.H{"error": "invalid email or password"})
		return
	}

	if user.AuthProvider == "google" || user.PasswordHash == "" {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "this account uses Google Sign-In. Please sign in with Google."})
		return
	}

	if err := bcrypt.CompareHashAndPassword([]byte(user.PasswordHash), []byte(req.Password)); err != nil {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "invalid email or password"})
		return
	}

	canSwitchCourier := hasCapability(user.RoleCapabilities, "COURIER") || ah.courierAllowlist[email]

	// Enforce server-side role authorization on Login.
	// Every valid user account may access baseline CUSTOMER mode; COURIER and ADMIN require explicit authorization.
	switch role {
	case "ADMIN":
		if !hasCapability(user.RoleCapabilities, "ADMIN") {
			c.JSON(http.StatusForbidden, gin.H{"error": "account does not have ADMIN privileges"})
			return
		}
	case "COURIER":
		if !canSwitchCourier {
			c.JSON(http.StatusForbidden, gin.H{"error": "This account is registered as a Customer, not a Courier Partner. Select Customer to sign in."})
			return
		}
	case "CUSTOMER":
		// Baseline customer access is permitted for all verified CUSTOMER, COURIER, and ADMIN accounts.
	}

	tokenString, err := signAccessToken(user.ID.Hex(), role)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "failed to generate token"})
		return
	}

	c.JSON(http.StatusOK, gin.H{
		"access_token":          tokenString,
		"token_type":            "Bearer",
		"expires_in":            86400,
		"user_id":               user.ID.Hex(),
		"name":                  user.Name,
		"email":                 user.Email,
		"role":                  role,
		"role_capabilities":     user.RoleCapabilities,
		"can_switch_to_courier": canSwitchCourier,
	})
}

// GoogleLogin accepts ONLY { "id_token": "..." } and verifies it against Google OAuth servers.
func (ah *AuthHandler) GoogleLogin(c *gin.Context) {
	var req struct {
		IDToken string `json:"id_token" binding:"required"`
	}
	if err := c.ShouldBindJSON(&req); err != nil || strings.TrimSpace(req.IDToken) == "" {
		c.JSON(http.StatusBadRequest, gin.H{"error": "id_token is required"})
		return
	}

	if ah.googleWebClientID == "" {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "server misconfiguration: GOOGLE_WEB_CLIENT_ID is missing"})
		return
	}

	// 1. Verify Google ID token via verifier interface
	payload, err := ah.verifier.Validate(c.Request.Context(), req.IDToken, ah.googleWebClientID)
	if err != nil || payload == nil {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "invalid or unverified Google ID token"})
		return
	}

	// 2. Validate Issuer & email_verified
	iss := payload.Issuer
	if iss != "accounts.google.com" && iss != "https://accounts.google.com" {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "untrusted token issuer"})
		return
	}

	emailVerified, ok := payload.Claims["email_verified"].(bool)
	if !ok || !emailVerified {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "google account email is not verified"})
		return
	}

	googleSub := payload.Subject
	emailRaw, _ := payload.Claims["email"].(string)
	nameRaw, _ := payload.Claims["name"].(string)
	email := strings.ToLower(strings.TrimSpace(emailRaw))
	name := strings.TrimSpace(nameRaw)
	if name == "" {
		name = strings.Split(email, "@")[0]
	}

	if googleSub == "" || email == "" {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "missing subject or email in token claims"})
		return
	}

	// 3. User Lookup Order & Role Assignment
	var user *models.User
	var assignedRole string

	resolveGoogleRole := func(u *models.User) string {
		if ah.courierAllowlist[email] || hasCapability(u.RoleCapabilities, "COURIER") {
			return "COURIER"
		}
		if len(u.RoleCapabilities) > 0 {
			return strings.ToUpper(u.RoleCapabilities[0])
		}
		return "CUSTOMER"
	}

	// Lookup 1: Find by google_sub first
	existingUser, errSub := ah.repo.FindUserByGoogleSub(c.Request.Context(), googleSub)
	if errSub == nil && existingUser != nil {
		user = existingUser
		assignedRole = resolveGoogleRole(user)
	} else {
		// Lookup 2: Check by email if linking is safe
		existingEmailUser, errEmail := ah.repo.FindUserByEmail(c.Request.Context(), email)
		if errEmail == nil && existingEmailUser != nil {
			if err := ah.repo.LinkGoogleSubToUser(c.Request.Context(), existingEmailUser.ID, googleSub, existingEmailUser.PasswordHash != ""); err != nil {
				c.JSON(http.StatusInternalServerError, gin.H{"error": "failed to link Google account"})
				return
			}
			user = existingEmailUser
			user.GoogleSub = googleSub
			if existingEmailUser.PasswordHash != "" {
				user.AuthProvider = "both"
			} else {
				user.AuthProvider = "google"
			}
			assignedRole = resolveGoogleRole(user)
		} else {
			// Lookup 3: Brand new user - assign role strictly server-side via allowlist
			if ah.courierAllowlist[email] {
				assignedRole = "COURIER"
			} else {
				assignedRole = "CUSTOMER"
			}

			capabilities := []string{"customer"}
			if assignedRole == "COURIER" {
				capabilities = []string{"courier", "customer"}
			}
			newUser := &models.User{
				ID:               bson.NewObjectID(),
				GoogleSub:        googleSub,
				AuthProvider:     "google",
				Name:             name,
				Email:            email,
				PasswordHash:     "", // Omitted for Google OAuth
				RoleCapabilities: capabilities,
				WalletBalance:    0,
				IsOnline:         false,
				CurrentLocation: models.GeoJSONPoint{
					Type:        "Point",
					Coordinates: []float64{0, 0},
				},
				UpdatedAt: time.Now().UTC(),
			}

			if err := ah.repo.CreateUser(c.Request.Context(), newUser); err != nil {
				c.JSON(http.StatusInternalServerError, gin.H{"error": "failed to create Google user account"})
				return
			}
			user = newUser
		}
	}

	tokenString, err := signAccessToken(user.ID.Hex(), assignedRole)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "failed to generate access token"})
		return
	}

	canSwitchCourier := assignedRole == "COURIER" || hasCapability(user.RoleCapabilities, "COURIER") || ah.courierAllowlist[email]

	c.JSON(http.StatusOK, gin.H{
		"access_token":          tokenString,
		"token_type":            "Bearer",
		"expires_in":            86400,
		"user_id":               user.ID.Hex(),
		"name":                  user.Name,
		"email":                 user.Email,
		"role":                  assignedRole,
		"role_capabilities":     user.RoleCapabilities,
		"can_switch_to_courier": canSwitchCourier,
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

	userOID, err := bson.ObjectIDFromHex(userID)
	if err != nil {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "invalid user identity"})
		return
	}

	user, err := ah.repo.FindUserByID(c.Request.Context(), userOID)
	if err != nil || user == nil {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "user account not found"})
		return
	}

	canSwitchCourier := hasCapability(user.RoleCapabilities, "COURIER") || ah.courierAllowlist[strings.ToLower(user.Email)]

	// Enforce server-side authorization for target role (all verified accounts may return to baseline CUSTOMER mode)
	if role == "COURIER" && !canSwitchCourier {
		c.JSON(http.StatusForbidden, gin.H{"error": "account is not authorized for Courier Partner mode"})
		return
	}

	tokenString, err := signAccessToken(userID, role)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "failed to generate token"})
		return
	}

	c.JSON(http.StatusOK, gin.H{
		"access_token":          tokenString,
		"token_type":            "Bearer",
		"expires_in":            86400,
		"user_id":               userID,
		"role":                  role,
		"role_capabilities":     user.RoleCapabilities,
		"can_switch_to_courier": canSwitchCourier,
	})
}
