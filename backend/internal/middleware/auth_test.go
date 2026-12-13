package middleware

import (
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/golang-jwt/jwt/v5"
)

func TestAuthMiddlewareSecurityScenarios(t *testing.T) {
	gin.SetMode(gin.TestMode)

	r := gin.New()
	r.Use(AuthMiddleware())
	r.GET("/secure", func(c *gin.Context) {
		c.JSON(200, gin.H{"status": "success"})
	})

	// Helper to sign test tokens
	signToken := func(claims jwt.MapClaims, secret []byte) string {
		token := jwt.NewWithClaims(jwt.SigningMethodHS256, claims)
		s, _ := token.SignedString(secret)
		return s
	}

	validClaims := jwt.MapClaims{
		"sub":  "650123456789012345678901",
		"role": "CUSTOMER",
		"iss":  "swiftroute-auth",
		"aud":  "swiftroute-api",
		"exp":  time.Now().Add(365 * 24 * time.Hour).Unix(),
		"nbf":  time.Now().Add(-time.Hour).Unix(),
	}

	t.Logf("PREGENERATED_VALID_TOKEN: %s", signToken(validClaims, GetJwtSecret()))

	t.Run("Missing Token", func(t *testing.T) {
		req := httptest.NewRequest(http.MethodGet, "/secure", nil)
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)
		if w.Code != http.StatusUnauthorized {
			t.Errorf("Expected 401, got %d", w.Code)
		}
	})

	t.Run("Valid Token", func(t *testing.T) {
		tok := signToken(validClaims, GetJwtSecret())
		req := httptest.NewRequest(http.MethodGet, "/secure", nil)
		req.Header.Set("Authorization", "Bearer "+tok)
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)
		if w.Code != http.StatusOK {
			t.Errorf("Expected 200, got %d: %s", w.Code, w.Body.String())
		}
	})

	t.Run("Expired Token", func(t *testing.T) {
		claims := jwt.MapClaims{
			"sub":  "user_999",
			"role": "CUSTOMER",
			"iss":  "swiftroute-auth",
			"aud":  "swiftroute-api",
			"exp":  time.Now().Add(-time.Hour).Unix(),
		}
		tok := signToken(claims, GetJwtSecret())
		req := httptest.NewRequest(http.MethodGet, "/secure", nil)
		req.Header.Set("Authorization", "Bearer "+tok)
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)
		if w.Code != http.StatusUnauthorized {
			t.Errorf("Expected 401 for expired token, got %d", w.Code)
		}
	})

	t.Run("Invalid Signature", func(t *testing.T) {
		tok := signToken(validClaims, []byte("wrong_signature_secret"))
		req := httptest.NewRequest(http.MethodGet, "/secure", nil)
		req.Header.Set("Authorization", "Bearer "+tok)
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)
		if w.Code != http.StatusUnauthorized {
			t.Errorf("Expected 401 for invalid signature, got %d", w.Code)
		}
	})

	t.Run("Incorrect Issuer", func(t *testing.T) {
		claims := jwt.MapClaims{
			"sub":  "user_999",
			"role": "CUSTOMER",
			"iss":  "wrong-issuer",
			"aud":  "swiftroute-api",
			"exp":  time.Now().Add(time.Hour).Unix(),
		}
		tok := signToken(claims, GetJwtSecret())
		req := httptest.NewRequest(http.MethodGet, "/secure", nil)
		req.Header.Set("Authorization", "Bearer "+tok)
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)
		if w.Code != http.StatusUnauthorized {
			t.Errorf("Expected 401 for incorrect issuer, got %d", w.Code)
		}
	})

	t.Run("Incorrect Audience", func(t *testing.T) {
		claims := jwt.MapClaims{
			"sub":  "user_999",
			"role": "CUSTOMER",
			"iss":  "swiftroute-auth",
			"aud":  "wrong-audience",
			"exp":  time.Now().Add(time.Hour).Unix(),
		}
		tok := signToken(claims, GetJwtSecret())
		req := httptest.NewRequest(http.MethodGet, "/secure", nil)
		req.Header.Set("Authorization", "Bearer "+tok)
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)
		if w.Code != http.StatusUnauthorized {
			t.Errorf("Expected 401 for incorrect audience, got %d", w.Code)
		}
	})

	t.Run("Unknown Role Rejected", func(t *testing.T) {
		claims := jwt.MapClaims{
			"sub":  "user_999",
			"role": "UNKNOWN_HACKER_ROLE",
			"iss":  "swiftroute-auth",
			"aud":  "swiftroute-api",
			"exp":  time.Now().Add(time.Hour).Unix(),
		}
		tok := signToken(claims, GetJwtSecret())
		req := httptest.NewRequest(http.MethodGet, "/secure", nil)
		req.Header.Set("Authorization", "Bearer "+tok)
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)
		if w.Code != http.StatusUnauthorized {
			t.Errorf("Expected 401 for unknown role, got %d", w.Code)
		}
	})
}
