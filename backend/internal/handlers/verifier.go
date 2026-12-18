package handlers

import (
	"context"

	"google.golang.org/api/idtoken"
)

// GoogleTokenVerifier abstracts Google ID Token verification for zero-trust security and deterministic testing.
type GoogleTokenVerifier interface {
	Validate(ctx context.Context, idToken string, audience string) (*idtoken.Payload, error)
}

// RealGoogleTokenVerifier calls google.golang.org/api/idtoken for production backend token verification.
type RealGoogleTokenVerifier struct{}

func (v *RealGoogleTokenVerifier) Validate(ctx context.Context, token string, audience string) (*idtoken.Payload, error) {
	return idtoken.Validate(ctx, token, audience)
}
