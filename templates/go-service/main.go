// Command go-service is an HTTP service with health checks, Prometheus
// metrics, optional OpenTelemetry tracing, JSON logs and graceful shutdown.
package main

import (
	"context"
	"encoding/json"
	"errors"
	"log/slog"
	"net/http"
	"os"
	"os/signal"
	"strconv"
	"strings"
	"sync/atomic"
	"syscall"
	"time"

	"github.com/prometheus/client_golang/prometheus"
	"github.com/prometheus/client_golang/prometheus/collectors"
	"github.com/prometheus/client_golang/prometheus/promhttp"
	"go.opentelemetry.io/contrib/instrumentation/net/http/otelhttp"
	"go.opentelemetry.io/otel"
	"go.opentelemetry.io/otel/attribute"
	"go.opentelemetry.io/otel/exporters/otlp/otlptrace/otlptracehttp"
	"go.opentelemetry.io/otel/propagation"
	"go.opentelemetry.io/otel/sdk/resource"
	sdktrace "go.opentelemetry.io/otel/sdk/trace"
	"go.opentelemetry.io/otel/trace"
)

// version is set at build time with -ldflags "-X main.version=<version>".
var version = "dev"

const (
	defaultPort        = "8080"
	defaultMetricsPort = "9090"
	defaultServiceName = "go-service"
	shutdownTimeout    = 10 * time.Second
)

type app struct {
	name     string
	version  string
	logger   *slog.Logger
	tracing  bool
	ready    atomic.Bool
	registry *prometheus.Registry
	requests *prometheus.CounterVec
	duration *prometheus.HistogramVec
}

// newApp creates the handlers and metrics. When tracing is true, the main
// handler is wrapped with otelhttp and uses the global tracer provider.
func newApp(logger *slog.Logger, name, version string, tracing bool) *app {
	a := &app{
		name:     name,
		version:  version,
		logger:   logger,
		tracing:  tracing,
		registry: prometheus.NewRegistry(),
		requests: prometheus.NewCounterVec(prometheus.CounterOpts{
			Name: "http_requests_total",
			Help: "HTTP requests by method, route and status code.",
		}, []string{"method", "route", "code"}),
		duration: prometheus.NewHistogramVec(prometheus.HistogramOpts{
			Name:    "http_request_duration_seconds",
			Help:    "HTTP request duration in seconds by method, route and status code.",
			Buckets: prometheus.DefBuckets,
		}, []string{"method", "route", "code"}),
	}
	a.registry.MustRegister(
		a.requests,
		a.duration,
		collectors.NewGoCollector(),
		collectors.NewProcessCollector(collectors.ProcessCollectorOpts{}),
	)
	a.ready.Store(true)
	return a
}

// beginShutdown makes /readyz return 503, so the pod leaves the Service endpoints.
func (a *app) beginShutdown() {
	a.ready.Store(false)
}

// handler serves the application endpoints on the main port.
func (a *app) handler() http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("GET /{$}", a.handleRoot)
	mux.HandleFunc("GET /healthz", handleHealthz)
	mux.HandleFunc("GET /readyz", a.handleReadyz)
	h := a.instrument(mux)
	if a.tracing {
		h = otelhttp.NewHandler(h, a.name)
	}
	return h
}

// metricsHandler serves /metrics on the metrics port.
func (a *app) metricsHandler() http.Handler {
	mux := http.NewServeMux()
	mux.Handle("GET /metrics", promhttp.HandlerFor(a.registry, promhttp.HandlerOpts{}))
	return mux
}

func (a *app) handleRoot(w http.ResponseWriter, _ *http.Request) {
	w.Header().Set("Content-Type", "application/json")
	_ = json.NewEncoder(w).Encode(map[string]string{
		"service": a.name,
		"version": a.version,
	})
}

func handleHealthz(w http.ResponseWriter, _ *http.Request) {
	writeText(w, http.StatusOK, "ok")
}

func (a *app) handleReadyz(w http.ResponseWriter, _ *http.Request) {
	if !a.ready.Load() {
		writeText(w, http.StatusServiceUnavailable, "shutting down")
		return
	}
	writeText(w, http.StatusOK, "ready")
}

func writeText(w http.ResponseWriter, code int, body string) {
	w.Header().Set("Content-Type", "text/plain; charset=utf-8")
	w.WriteHeader(code)
	_, _ = w.Write([]byte(body + "\n"))
}

// statusRecorder keeps the status code written by the handler.
type statusRecorder struct {
	http.ResponseWriter
	code int
}

func (r *statusRecorder) WriteHeader(code int) {
	r.code = code
	r.ResponseWriter.WriteHeader(code)
}

func (r *statusRecorder) Unwrap() http.ResponseWriter {
	return r.ResponseWriter
}

// instrument records a request counter and a duration histogram and writes
// one log line per request, except for the health probes. The route label is
// the matched pattern, or "unmatched", so unknown paths do not add new label
// values. When a span is active, it gets the route as its name and the log
// line gets the trace and span IDs.
func (a *app) instrument(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		start := time.Now()
		rec := &statusRecorder{ResponseWriter: w, code: http.StatusOK}
		next.ServeHTTP(rec, r)
		elapsed := time.Since(start)
		rt := route(r.Pattern)
		code := strconv.Itoa(rec.code)
		labels := prometheus.Labels{"method": r.Method, "route": rt, "code": code}
		a.requests.With(labels).Inc()
		a.duration.With(labels).Observe(elapsed.Seconds())

		span := trace.SpanFromContext(r.Context())
		sc := span.SpanContext()
		if sc.IsValid() && r.Pattern != "" {
			span.SetName(r.Method + " " + rt)
			span.SetAttributes(attribute.String("http.route", rt))
		}

		if isProbe(rt) {
			return
		}
		attrs := []any{
			"method", r.Method,
			"route", rt,
			"code", rec.code,
			"duration_ms", float64(elapsed.Microseconds()) / 1000,
		}
		if sc.IsValid() {
			attrs = append(attrs, "trace_id", sc.TraceID().String(), "span_id", sc.SpanID().String())
		}
		a.logger.InfoContext(r.Context(), "request", attrs...)
	})
}

// isProbe reports whether the route is a liveness or readiness probe. Probe
// requests are not logged, because the kubelet calls them every few seconds.
func isProbe(route string) bool {
	return route == "/healthz" || route == "/readyz"
}

// route turns a ServeMux pattern such as "GET /{$}" into a label value such as "/".
func route(pattern string) string {
	if pattern == "" {
		return "unmatched"
	}
	if _, path, ok := strings.Cut(pattern, " "); ok {
		pattern = path
	}
	return strings.TrimSuffix(pattern, "{$}")
}

// setupTracing creates a tracer provider that exports spans over OTLP HTTP
// and sets it as the global provider. It returns nil when
// OTEL_EXPORTER_OTLP_ENDPOINT is not set: tracing is then off and nothing is
// exported.
func setupTracing(ctx context.Context, name, version string) (*sdktrace.TracerProvider, error) {
	if os.Getenv("OTEL_EXPORTER_OTLP_ENDPOINT") == "" {
		return nil, nil
	}
	// The exporter reads the endpoint and other OTEL_EXPORTER_OTLP_* settings from the environment.
	exporter, err := otlptracehttp.New(ctx)
	if err != nil {
		return nil, err
	}
	// Attributes from the environment come first, so service.name and
	// service.version set here take precedence.
	res, err := resource.New(ctx,
		resource.WithFromEnv(),
		resource.WithTelemetrySDK(),
		resource.WithAttributes(
			attribute.String("service.name", name),
			attribute.String("service.version", version),
		),
	)
	if err != nil {
		return nil, err
	}
	tp := sdktrace.NewTracerProvider(
		sdktrace.WithBatcher(exporter),
		sdktrace.WithResource(res),
	)
	otel.SetTracerProvider(tp)
	otel.SetTextMapPropagator(propagation.NewCompositeTextMapPropagator(
		propagation.TraceContext{},
		propagation.Baggage{},
	))
	return tp, nil
}

func getenv(key, fallback string) string {
	if value := os.Getenv(key); value != "" {
		return value
	}
	return fallback
}

func main() {
	name := getenv("SERVICE_NAME", defaultServiceName)
	logger := slog.New(slog.NewJSONHandler(os.Stdout, nil)).With("service", name, "version", version)
	if err := run(logger, name, getenv("PORT", defaultPort), getenv("METRICS_PORT", defaultMetricsPort)); err != nil {
		logger.Error("server stopped", "error", err)
		os.Exit(1)
	}
}

func newServer(addr string, h http.Handler) *http.Server {
	return &http.Server{
		Addr:              addr,
		Handler:           h,
		ReadHeaderTimeout: 5 * time.Second,
		ReadTimeout:       10 * time.Second,
		WriteTimeout:      10 * time.Second,
		IdleTimeout:       60 * time.Second,
	}
}

func run(logger *slog.Logger, name, port, metricsPort string) error {
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()

	tp, err := setupTracing(ctx, name, version)
	if err != nil {
		return err
	}
	if tp != nil {
		logger.Info("tracing on", "endpoint", os.Getenv("OTEL_EXPORTER_OTLP_ENDPOINT"))
	} else {
		logger.Info("tracing off: OTEL_EXPORTER_OTLP_ENDPOINT is not set")
	}

	a := newApp(logger, name, version, tp != nil)
	servers := []*http.Server{
		newServer(":"+port, a.handler()),
		newServer(":"+metricsPort, a.metricsHandler()),
	}

	errs := make(chan error, len(servers))
	for _, srv := range servers {
		go func() {
			logger.Info("listening", "addr", srv.Addr)
			if err := srv.ListenAndServe(); !errors.Is(err, http.ErrServerClosed) {
				errs <- err
			}
		}()
	}

	var runErr error
	select {
	case runErr = <-errs:
	case <-ctx.Done():
	}

	logger.Info("shutting down", "timeout", shutdownTimeout.String())
	a.beginShutdown()
	shutdownCtx, cancel := context.WithTimeout(context.Background(), shutdownTimeout)
	defer cancel()
	// The main server stops first, so the last requests are still counted in
	// metrics and their spans are flushed.
	for _, srv := range servers {
		if err := srv.Shutdown(shutdownCtx); err != nil {
			runErr = errors.Join(runErr, err)
		}
	}
	if tp != nil {
		if err := tp.Shutdown(shutdownCtx); err != nil {
			runErr = errors.Join(runErr, err)
		}
	}
	if runErr != nil {
		return runErr
	}
	logger.Info("stopped")
	return nil
}
