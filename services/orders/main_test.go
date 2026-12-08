package main

import (
	"bytes"
	"context"
	"encoding/json"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync/atomic"
	"testing"

	"go.opentelemetry.io/otel"
	sdktrace "go.opentelemetry.io/otel/sdk/trace"
	"go.opentelemetry.io/otel/sdk/trace/tracetest"
	"go.opentelemetry.io/otel/trace"
)

func newTestApp(version string) *app {
	return newApp(slog.New(slog.DiscardHandler), "test-service", version, false)
}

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
		{name: "metrics is not on the main port", path: "/metrics", wantCode: http.StatusNotFound},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			a := newTestApp("v1.2.3")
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
	a := newTestApp("v1.2.3")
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
	a := newTestApp("dev")
	h := a.handler()
	for _, path := range []string{"/", "/healthz", "/missing"} {
		h.ServeHTTP(httptest.NewRecorder(), httptest.NewRequest(http.MethodGet, path, nil))
	}
	rec := httptest.NewRecorder()
	a.metricsHandler().ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/metrics", nil))
	if rec.Code != http.StatusOK {
		t.Fatalf("metrics status = %d, want %d", rec.Code, http.StatusOK)
	}
	body := rec.Body.String()

	tests := []struct {
		name string
		want string
	}{
		{name: "root counter", want: `http_requests_total{code="200",method="GET",route="/"} 1`},
		{name: "healthz counter", want: `http_requests_total{code="200",method="GET",route="/healthz"} 1`},
		{name: "unmatched counter", want: `http_requests_total{code="404",method="GET",route="unmatched"} 1`},
		{name: "duration histogram", want: `http_request_duration_seconds_count{code="200",method="GET",route="/"} 1`},
		{name: "go runtime", want: "go_goroutines"},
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

func decodeLogLine(t *testing.T, buf *bytes.Buffer) map[string]any {
	t.Helper()
	var line map[string]any
	if err := json.Unmarshal(buf.Bytes(), &line); err != nil {
		t.Fatalf("log line %q is not JSON: %v", buf.String(), err)
	}
	return line
}

func TestRequestLogTraceIDs(t *testing.T) {
	traceID := trace.TraceID{0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x08, 0x09, 0x0a, 0x0b, 0x0c, 0x0d, 0x0e, 0x0f, 0x10}
	spanID := trace.SpanID{0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x08}
	sc := trace.NewSpanContext(trace.SpanContextConfig{TraceID: traceID, SpanID: spanID, TraceFlags: trace.FlagsSampled})

	tests := []struct {
		name    string
		ctx     context.Context
		wantIDs bool
	}{
		{name: "no span", ctx: context.Background()},
		{name: "active span", ctx: trace.ContextWithSpanContext(context.Background(), sc), wantIDs: true},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			var buf bytes.Buffer
			a := newApp(slog.New(slog.NewJSONHandler(&buf, nil)), "test-service", "dev", false)
			req := httptest.NewRequestWithContext(tt.ctx, http.MethodGet, "/", nil)
			a.handler().ServeHTTP(httptest.NewRecorder(), req)

			line := decodeLogLine(t, &buf)
			if line["msg"] != "request" || line["route"] != "/" || line["code"] != float64(http.StatusOK) {
				t.Errorf("log line = %v, want msg request, route / and code 200", line)
			}
			_, hasTrace := line["trace_id"]
			_, hasSpan := line["span_id"]
			if !tt.wantIDs {
				if hasTrace || hasSpan {
					t.Errorf("log line = %v, want no trace_id or span_id", line)
				}
				return
			}
			if line["trace_id"] != traceID.String() || line["span_id"] != spanID.String() {
				t.Errorf("log line = %v, want trace_id %s and span_id %s", line, traceID, spanID)
			}
		})
	}
}

func TestRequestLogSkipsProbes(t *testing.T) {
	tests := []struct {
		path    string
		wantLog bool
	}{
		{path: "/healthz"},
		{path: "/readyz"},
		{path: "/", wantLog: true},
		{path: "/missing", wantLog: true},
	}
	for _, tt := range tests {
		t.Run(tt.path, func(t *testing.T) {
			var buf bytes.Buffer
			a := newApp(slog.New(slog.NewJSONHandler(&buf, nil)), "test-service", "dev", false)
			a.handler().ServeHTTP(httptest.NewRecorder(), httptest.NewRequest(http.MethodGet, tt.path, nil))

			if !tt.wantLog {
				if buf.Len() != 0 {
					t.Errorf("probe %s wrote a log line %q, want none", tt.path, buf.String())
				}
				return
			}
			if line := decodeLogLine(t, &buf); line["msg"] != "request" {
				t.Errorf("log line = %v, want msg request", line)
			}
		})
	}
}

func TestProbeRequestsStillCounted(t *testing.T) {
	a := newApp(slog.New(slog.DiscardHandler), "test-service", "dev", false)
	a.handler().ServeHTTP(httptest.NewRecorder(), httptest.NewRequest(http.MethodGet, "/readyz", nil))
	rec := httptest.NewRecorder()
	a.metricsHandler().ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/metrics", nil))
	want := `http_requests_total{code="200",method="GET",route="/readyz"} 1`
	if !strings.Contains(rec.Body.String(), want) {
		t.Errorf("metrics do not contain %q", want)
	}
}

func TestSetupTracingWithoutEndpoint(t *testing.T) {
	t.Setenv("OTEL_EXPORTER_OTLP_ENDPOINT", "")
	t.Setenv("OTEL_EXPORTER_OTLP_TRACES_ENDPOINT", "")

	tp, err := setupTracing(context.Background(), "test-service", "dev")
	if err != nil {
		t.Fatalf("setupTracing() error = %v, want nil", err)
	}
	if tp != nil {
		t.Fatal("setupTracing() returned a tracer provider, want nil when no endpoint is set")
	}
	_, span := otel.Tracer("test").Start(context.Background(), "check")
	defer span.End()
	if span.IsRecording() || span.SpanContext().IsValid() {
		t.Error("global tracer records spans, want a no-op tracer when no endpoint is set")
	}
}

func TestSetupTracingExportsSpans(t *testing.T) {
	var exports atomic.Int32
	collector := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		_, _ = io.Copy(io.Discard, r.Body)
		if r.Method == http.MethodPost && r.URL.Path == "/v1/traces" {
			exports.Add(1)
		}
		w.WriteHeader(http.StatusOK)
	}))
	defer collector.Close()
	t.Setenv("OTEL_EXPORTER_OTLP_ENDPOINT", collector.URL)

	prevProvider, prevPropagator := otel.GetTracerProvider(), otel.GetTextMapPropagator()
	t.Cleanup(func() {
		otel.SetTracerProvider(prevProvider)
		otel.SetTextMapPropagator(prevPropagator)
	})

	tp, err := setupTracing(context.Background(), "test-service", "dev")
	if err != nil {
		t.Fatalf("setupTracing() error = %v", err)
	}
	if tp == nil {
		t.Fatal("setupTracing() returned nil, want a tracer provider when the endpoint is set")
	}

	var buf bytes.Buffer
	a := newApp(slog.New(slog.NewJSONHandler(&buf, nil)), "test-service", "dev", true)
	rec := httptest.NewRecorder()
	a.handler().ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/", nil))
	if rec.Code != http.StatusOK {
		t.Fatalf("status = %d, want %d", rec.Code, http.StatusOK)
	}
	if line := decodeLogLine(t, &buf); line["trace_id"] == nil || line["span_id"] == nil {
		t.Errorf("log line = %v, want trace_id and span_id", line)
	}

	if err := tp.Shutdown(context.Background()); err != nil {
		t.Fatalf("Shutdown() error = %v", err)
	}
	if exports.Load() == 0 {
		t.Error("collector received no trace export, want at least one")
	}
}

func TestSpanName(t *testing.T) {
	recorder := tracetest.NewSpanRecorder()
	tp := sdktrace.NewTracerProvider(sdktrace.WithSpanProcessor(recorder))
	prev := otel.GetTracerProvider()
	otel.SetTracerProvider(tp)
	t.Cleanup(func() { otel.SetTracerProvider(prev) })

	a := newApp(slog.New(slog.DiscardHandler), "test-service", "dev", true)
	a.handler().ServeHTTP(httptest.NewRecorder(), httptest.NewRequest(http.MethodGet, "/healthz", nil))

	spans := recorder.Ended()
	if len(spans) != 1 {
		t.Fatalf("got %d spans, want 1", len(spans))
	}
	if got := spans[0].Name(); got != "GET /healthz" {
		t.Errorf("span name = %q, want %q", got, "GET /healthz")
	}
}
