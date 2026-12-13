package handlers

import (
	"net/http"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/golang-jwt/jwt/v5"
	"github.com/swiftroute/backend/internal/middleware"
)

type AuthHandler struct{}

func NewAuthHandler() *AuthHandler {
	return &AuthHandler{}
}

func (ah *AuthHandler) Login(c *gin.Context) {
	var req struct {
		UserID string `json:"user_id"`
		Role   string `json:"role"` // CUSTOMER, COURIER, ADMIN
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": err.Error()})
		return
	}

	if req.UserID == "" || req.Role == "" {
		c.JSON(http.StatusBadRequest, gin.H{"error": "user_id and role are required"})
		return
	}

	role := strings.ToUpper(req.Role)
	if role != "CUSTOMER" && role != "COURIER" && role != "ADMIN" {
		c.JSON(http.StatusBadRequest, gin.H{"error": "invalid role specified"})
		return
	}

	claims := jwt.MapClaims{
		"sub":  req.UserID,
		"role": role,
		"iss":  "swiftroute-auth",
		"aud":  "swiftroute-api",
		"exp":  time.Now().Add(24 * time.Hour).Unix(),
		"nbf":  time.Now().Unix(),
		"iat":  time.Now().Unix(),
		"jti":  time.Now().UnixNano(),
	}

	token := jwt.NewWithClaims(jwt.SigningMethodHS256, claims)
	tokenString, err := token.SignedString(middleware.GetJwtSecret())
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "failed to generate token"})
		return
	}

	c.JSON(http.StatusOK, gin.H{
		"access_token": tokenString,
		"token_type":   "Bearer",
		"expires_in":   86400,
	})
}
