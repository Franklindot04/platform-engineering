package main

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
)

func TestHandlers(t *testing.T) {
	tests := []struct {
		name        string
		path        string
		shutdown    bool
		wantCode    int
		wantType    string
		wantContain string
	}{
		{name: "root", path: "/", wantCode: http.StatusOK, wantType: "application/json", wantContain: `"service":"test-service"`},
		{name: "unknown path", path: "/missing", wantCode: http.StatusNotFound},
		{name: "healthz", path: "/healthz", wantCode: http.StatusOK, wantContain: "ok"},
		{name: "healthz after shutdown starts", path: "/healthz", shutdown: true, wantCode: http.StatusOK},
		{name: "readyz", path: "/readyz", wantCode: http.StatusOK, wantContain: "ready"},
		{name: "readyz after shutdown starts", path: "/readyz", shutdown: true, wantCode: http.StatusServiceUnavailable},
		{name: "metrics", path: "/metrics", wantCode: http.StatusOK, wantContain: "go_goroutines"},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			a := newApp("test-service", "v1.2.3")
			if tt.shutdown {
				a.beginShutdown()
			}
			rec := httptest.NewRecorder()
			a.handler().ServeHTTP(rec, httptest.NewRequest(http.MethodGet, tt.path, nil))

			if rec.Code != tt.wantCode {
				t.Errorf("status = %d, want %d", rec.Code, tt.wantCode)
			}
			if tt.wantType != "" && rec.Header().Get("Content-Type") != tt.wantType {
				t.Errorf("Content-Type = %q, want %q", rec.Header().Get("Content-Type"), tt.wantType)
			}
			if !strings.Contains(rec.Body.String(), tt.wantContain) {
				t.Errorf("body %q does not contain %q", rec.Body.String(), tt.wantContain)
			}
		})
	}
}

func TestRootBody(t *testing.T) {
	a := newApp("test-service", "v1.2.3")
	rec := httptest.NewRecorder()
	a.handler().ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/", nil))

	var body map[string]string
	if err := json.Unmarshal(rec.Body.Bytes(), &body); err != nil {
		t.Fatalf("body is not JSON: %v", err)
	}
	if body["service"] != "test-service" || body["version"] != "v1.2.3" {
		t.Errorf("body = %v, want service test-service and version v1.2.3", body)
	}
}

func TestMetricsRecordRequests(t *testing.T) {
	a := newApp("test-service", "dev")
	h := a.handler()
	for _, path := range []string{"/", "/healthz", "/missing"} {
		h.ServeHTTP(httptest.NewRecorder(), httptest.NewRequest(http.MethodGet, path, nil))
	}
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/metrics", nil))
	body := rec.Body.String()

	tests := []struct {
		name string
		want string
	}{
		{name: "root counter", want: `http_requests_total{code="200",method="GET",route="/"} 1`},
		{name: "healthz counter", want: `http_requests_total{code="200",method="GET",route="/healthz"} 1`},
		{name: "unmatched counter", want: `http_requests_total{code="404",method="GET",route="unmatched"} 1`},
		{name: "duration histogram", want: `http_request_duration_seconds_count{code="200",method="GET",route="/"} 1`},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			if !strings.Contains(body, tt.want) {
				t.Errorf("metrics do not contain %q", tt.want)
			}
		})
	}
}

func TestRoute(t *testing.T) {
	tests := []struct {
		pattern string
		want    string
	}{
		{pattern: "GET /{$}", want: "/"},
		{pattern: "GET /healthz", want: "/healthz"},
		{pattern: "/plain", want: "/plain"},
		{pattern: "", want: "unmatched"},
	}
	for _, tt := range tests {
		if got := route(tt.pattern); got != tt.want {
			t.Errorf("route(%q) = %q, want %q", tt.pattern, got, tt.want)
		}
	}
}
