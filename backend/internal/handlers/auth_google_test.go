package handlers

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/swiftroute/backend/internal/repository"
	"go.mongodb.org/mongo-driver/v2/mongo"
	"go.mongodb.org/mongo-driver/v2/mongo/options"
	"google.golang.org/api/idtoken"
)

type MockGoogleTokenVerifier struct {
	MockPayload *idtoken.Payload
	MockErr     error
}

func (m *MockGoogleTokenVerifier) Validate(ctx context.Context, token string, audience string) (*idtoken.Payload, error) {
	if m.MockErr != nil {
		return nil, m.MockErr
	}
	return m.MockPayload, nil
}

func setupTestDB(t *testing.T) (*mongo.Database, func()) {
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()

	client, err := mongo.Connect(options.Client().ApplyURI("mongodb://localhost:27017/swiftroute_auth_test?directConnection=true"))
	if err != nil {
		t.Skip("Skipping test: MongoDB not available locally")
		return nil, nil
	}

	if err := client.Ping(ctx, nil); err != nil {
		t.Skip("Skipping test: MongoDB ping failed")
		return nil, nil
	}

	db := client.Database("swiftroute_auth_test")
	cleanup := func() {
		_ = db.Drop(context.Background())
	}
	return db, cleanup
}

func TestGoogleAuthFlowAndSecurityGuards(t *testing.T) {
	gin.SetMode(gin.TestMode)
	db, cleanup := setupTestDB(t)
	if db == nil {
		return
	}
	defer cleanup()

	repo := repository.NewRepository(db)
	targetAudience := "test-google-client-id"
	allowlist := []string{"allowlisted.courier@swiftroute.app"}

	// 1. Rejection test: Empty or invalid payload
	mockVerifierErr := &MockGoogleTokenVerifier{MockErr: errors.New("invalid token")}
	ahErr := NewAuthHandler(repo, mockVerifierErr, targetAudience, allowlist)

	rErr := gin.New()
	rErr.POST("/api/v1/auth/google", ahErr.GoogleLogin)

	wErr := httptest.NewRecorder()
	reqBodyErr, _ := json.Marshal(map[string]string{"id_token": "bad-token"})
	reqErr, _ := http.NewRequest("POST", "/api/v1/auth/google", bytes.NewReader(reqBodyErr))
	reqErr.Header.Set("Content-Type", "application/json")
	rErr.ServeHTTP(wErr, reqErr)

	if wErr.Code != http.StatusUnauthorized {
		t.Errorf("Expected 401 for invalid Google token, got %d", wErr.Code)
	}

	// 2. Rejection test: email_verified == false
	mockVerifierUnverified := &MockGoogleTokenVerifier{
		MockPayload: &idtoken.Payload{
			Issuer:   "https://accounts.google.com",
			Audience: targetAudience,
			Subject:  "sub_unverified_123",
			Claims: map[string]interface{}{
				"email":          "unverified@gmail.com",
				"email_verified": false,
				"name":           "Unverified User",
			},
		},
	}
	ahUnverified := NewAuthHandler(repo, mockVerifierUnverified, targetAudience, allowlist)
	rUnverified := gin.New()
	rUnverified.POST("/api/v1/auth/google", ahUnverified.GoogleLogin)

	wUnverified := httptest.NewRecorder()
	reqBodyUnverified, _ := json.Marshal(map[string]string{"id_token": "token-unverified"})
	reqUnverified, _ := http.NewRequest("POST", "/api/v1/auth/google", bytes.NewReader(reqBodyUnverified))
	reqUnverified.Header.Set("Content-Type", "application/json")
	rUnverified.ServeHTTP(wUnverified, reqUnverified)

	if wUnverified.Code != http.StatusUnauthorized {
		t.Errorf("Expected 401 for email_verified=false, got %d", wUnverified.Code)
	}

	// 3. Auto-Provisioning Customer: "mycourier@gmail.com" gets CUSTOMER role
	mockVerifierCustomer := &MockGoogleTokenVerifier{
		MockPayload: &idtoken.Payload{
			Issuer:   "https://accounts.google.com",
			Audience: targetAudience,
			Subject:  "sub_cust_999",
			Claims: map[string]interface{}{
				"email":          "mycourier@gmail.com",
				"email_verified": true,
				"name":           "Customer One",
			},
		},
	}
	ahCustomer := NewAuthHandler(repo, mockVerifierCustomer, targetAudience, allowlist)
	rCust := gin.New()
	rCust.POST("/api/v1/auth/google", ahCustomer.GoogleLogin)
	rCust.POST("/api/v1/auth/login", ahCustomer.Login)

	wCust := httptest.NewRecorder()
	reqBodyCust, _ := json.Marshal(map[string]string{"id_token": "valid-customer-token"})
	reqCust, _ := http.NewRequest("POST", "/api/v1/auth/google", bytes.NewReader(reqBodyCust))
	reqCust.Header.Set("Content-Type", "application/json")
	rCust.ServeHTTP(wCust, reqCust)

	if wCust.Code != http.StatusOK {
		t.Fatalf("Expected 200 for valid Google customer login, got %d", wCust.Code)
	}

	var respCust map[string]interface{}
	_ = json.Unmarshal(wCust.Body.Bytes(), &respCust)
	if respCust["role"] != "CUSTOMER" {
		t.Errorf("Expected role CUSTOMER for non-allowlisted email, got %v", respCust["role"])
	}

	// 4. Password Login Guard: Standard login must reject Google accounts
	wPasswordLogin := httptest.NewRecorder()
	reqBodyPassword, _ := json.Marshal(map[string]string{
		"email":    "mycourier@gmail.com",
		"password": "Password123!",
		"role":     "CUSTOMER",
	})
	reqPassword, _ := http.NewRequest("POST", "/api/v1/auth/login", bytes.NewReader(reqBodyPassword))
	reqPassword.Header.Set("Content-Type", "application/json")
	rCust.ServeHTTP(wPasswordLogin, reqPassword)

	if wPasswordLogin.Code != http.StatusUnauthorized {
		t.Errorf("Expected 401 rejecting password login for Google account, got %d", wPasswordLogin.Code)
	}

	// 5. Allowlist Courier: "allowlisted.courier@swiftroute.app" gets COURIER role
	mockVerifierAllowlist := &MockGoogleTokenVerifier{
		MockPayload: &idtoken.Payload{
			Issuer:   "accounts.google.com",
			Audience: targetAudience,
			Subject:  "sub_courier_777",
			Claims: map[string]interface{}{
				"email":          "allowlisted.courier@swiftroute.app",
				"email_verified": true,
				"name":           "Allowlisted Courier",
			},
		},
	}
	ahCourier := NewAuthHandler(repo, mockVerifierAllowlist, targetAudience, allowlist)
	rCourier := gin.New()
	rCourier.POST("/api/v1/auth/google", ahCourier.GoogleLogin)

	wCourier := httptest.NewRecorder()
	reqBodyCourier, _ := json.Marshal(map[string]string{"id_token": "valid-courier-token"})
	reqCourier, _ := http.NewRequest("POST", "/api/v1/auth/google", bytes.NewReader(reqBodyCourier))
	reqCourier.Header.Set("Content-Type", "application/json")
	rCourier.ServeHTTP(wCourier, reqCourier)

	if wCourier.Code != http.StatusOK {
		t.Fatalf("Expected 200 for allowlisted courier Google login, got %d", wCourier.Code)
	}

	var respCourier map[string]interface{}
	_ = json.Unmarshal(wCourier.Body.Bytes(), &respCourier)
	if respCourier["role"] != "COURIER" {
		t.Errorf("Expected role COURIER for allowlisted email, got %v", respCourier["role"])
	}

	// 6. Preservation of existing CUSTOMER role on subsequent login
	wPreserve := httptest.NewRecorder()
	rCust.ServeHTTP(wPreserve, reqCust)
	if wPreserve.Code != http.StatusOK {
		t.Fatalf("Expected 200 on subsequent Google login, got %d", wPreserve.Code)
	}
	var respPreserve map[string]interface{}
	_ = json.Unmarshal(wPreserve.Body.Bytes(), &respPreserve)
	if respPreserve["role"] != "CUSTOMER" {
		t.Errorf("Expected preserved role CUSTOMER, got %v", respPreserve["role"])
	}

	// 7. SwitchRole RBAC: non-allowlisted CUSTOMER cannot escalate to COURIER (403)
	custUserID, _ := respPreserve["user_id"].(string)
	rSwitch := gin.New()
	rSwitch.POST("/api/v1/auth/switch-role", func(c *gin.Context) {
		c.Set("userID", custUserID)
		c.Set("role", "CUSTOMER")
		ahCustomer.SwitchRole(c)
	})
	wSwitchDenied := httptest.NewRecorder()
	reqBodySwitch, _ := json.Marshal(map[string]string{"role": "COURIER"})
	reqSwitchDenied, _ := http.NewRequest("POST", "/api/v1/auth/switch-role", bytes.NewReader(reqBodySwitch))
	reqSwitchDenied.Header.Set("Content-Type", "application/json")
	rSwitch.ServeHTTP(wSwitchDenied, reqSwitchDenied)
	if wSwitchDenied.Code != http.StatusForbidden {
		t.Errorf("Expected 403 when non-allowlisted CUSTOMER switches to COURIER, got %d", wSwitchDenied.Code)
	}

	// 8. Regression: Password-registered CUSTOMER rejected (403) when requesting COURIER on /auth/login or /auth/switch-role
	rReg := gin.New()
	rReg.POST("/api/v1/auth/register", ahCustomer.Register)
	rReg.POST("/api/v1/auth/login", ahCustomer.Login)

	regPayload, _ := json.Marshal(map[string]string{
		"name":     "Pwd Customer",
		"email":    "pwd.customer@example.com",
		"password": "StrongPassword123!",
		"role":     "CUSTOMER",
	})
	wReg := httptest.NewRecorder()
	reqReg, _ := http.NewRequest("POST", "/api/v1/auth/register", bytes.NewReader(regPayload))
	reqReg.Header.Set("Content-Type", "application/json")
	rReg.ServeHTTP(wReg, reqReg)
	if wReg.Code != http.StatusCreated {
		t.Fatalf("Expected 201 on password CUSTOMER register, got %d: %s", wReg.Code, wReg.Body.String())
	}
	var respReg map[string]interface{}
	_ = json.Unmarshal(wReg.Body.Bytes(), &respReg)
	pwdUserID, _ := respReg["user_id"].(string)

	// Try logging in with role=COURIER -> must be 403
	loginEscPayload, _ := json.Marshal(map[string]string{
		"email":    "pwd.customer@example.com",
		"password": "StrongPassword123!",
		"role":     "COURIER",
	})
	wLoginEsc := httptest.NewRecorder()
	reqLoginEsc, _ := http.NewRequest("POST", "/api/v1/auth/login", bytes.NewReader(loginEscPayload))
	reqLoginEsc.Header.Set("Content-Type", "application/json")
	rReg.ServeHTTP(wLoginEsc, reqLoginEsc)
	if wLoginEsc.Code != http.StatusForbidden {
		t.Errorf("Expected 403 when password CUSTOMER logs in as COURIER, got %d", wLoginEsc.Code)
	}

	// Try switching role to COURIER -> must be 403
	rSwitchPwd := gin.New()
	rSwitchPwd.POST("/api/v1/auth/switch-role", func(c *gin.Context) {
		c.Set("userID", pwdUserID)
		c.Set("role", "CUSTOMER")
		ahCustomer.SwitchRole(c)
	})
	wSwitchPwd := httptest.NewRecorder()
	reqSwitchPwd, _ := http.NewRequest("POST", "/api/v1/auth/switch-role", bytes.NewReader(reqBodySwitch))
	reqSwitchPwd.Header.Set("Content-Type", "application/json")
	rSwitchPwd.ServeHTTP(wSwitchPwd, reqSwitchPwd)
	if wSwitchPwd.Code != http.StatusForbidden {
		t.Errorf("Expected 403 when password CUSTOMER calls /auth/switch-role to COURIER, got %d", wSwitchPwd.Code)
	}

	// 9. Regression: LinkGoogleSubToUser rejects empty or whitespace google_sub
	pwdOID := repository.ParseUserObjectID(pwdUserID)
	if err := repo.LinkGoogleSubToUser(context.Background(), pwdOID, "", true); err == nil {
		t.Errorf("Expected error when linking empty google_sub, got nil")
	}
	if err := repo.LinkGoogleSubToUser(context.Background(), pwdOID, "   \t  ", true); err == nil {
		t.Errorf("Expected error when linking whitespace google_sub, got nil")
	}
}
