package main

import (
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
)

func TestPageRoutes(t *testing.T) {
	handler := newHandler()
	tests := []struct {
		path           string
		wantStatusCode int
		wantContent    string
	}{
		{path: "/", wantStatusCode: http.StatusOK, wantContent: `href="/status">Check project status`},
		{path: "/status", wantStatusCode: http.StatusOK, wantContent: "Your project is"},
		{path: "/unknown", wantStatusCode: http.StatusNotFound},
	}

	for _, tt := range tests {
		t.Run(tt.path, func(t *testing.T) {
			response := httptest.NewRecorder()
			request := httptest.NewRequest(http.MethodGet, tt.path, nil)
			handler.ServeHTTP(response, request)

			if response.Code != tt.wantStatusCode {
				t.Fatalf("status code = %d, want %d", response.Code, tt.wantStatusCode)
			}
			if tt.wantContent != "" && !strings.Contains(response.Body.String(), tt.wantContent) {
				t.Fatalf("response does not contain %q", tt.wantContent)
			}
		})
	}
}
