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
		wantContent    []string
	}{
		{path: "/", wantStatusCode: http.StatusOK, wantContent: []string{
			"Farman Arefin Tamim",
			`href="/status">Check project status`,
			"data-theme-toggle",
			"Cox's Bazar",
			"The Sundarbans",
			"Sajek Valley",
		}},
		{path: "/status", wantStatusCode: http.StatusOK, wantContent: []string{"Victory Day", `aria-label="Flag of Bangladesh"`}},
		{path: "/static/theme.css", wantStatusCode: http.StatusOK, wantContent: []string{`:root[data-theme="dark"]`}},
		{path: "/static/theme.js", wantStatusCode: http.StatusOK, wantContent: []string{"localStorage"}},
		{path: "/static/", wantStatusCode: http.StatusNotFound},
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
			for _, content := range tt.wantContent {
				if !strings.Contains(response.Body.String(), content) {
					t.Errorf("response does not contain %q", content)
				}
			}
		})
	}
}
