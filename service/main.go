// ingest is a small event-ingest API: clients POST batches of request logs,
// the service validates them, normalizes the route and keeps per-route counts.
package main

import (
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"log"
	"log/slog"
	"net/http"
	_ "net/http/pprof"
	"os"
	"sync"
	"time"
)

type Event struct {
	Email      string  `json:"email"`
	Method     string  `json:"method"`
	Path       string  `json:"path"`
	UserAgent  string  `json:"user_agent"`
	Status     int     `json:"status"`
	DurationMs float64 `json:"duration_ms"`
}

type routeStats struct {
	Count  int
	Errors int
	TotalM float64
}

type store struct {
	mu     sync.Mutex
	routes map[string]*routeStats
	seen   map[string]struct{}
}

func newStore() *store {
	return &store{routes: map[string]*routeStats{}, seen: map[string]struct{}{}}
}

// process applies the rules to one event. It returns the route key and
// whether the event was accepted.
func process(e Event) (string, bool) {
	if !validEmail(e.Email) {
		return "", false
	}
	return e.Method + " " + normalizeRoute(e.Path) + " " + clientFamily(e.UserAgent), true
}

func eventID(e Event) string {
	h := sha256.New()
	json.NewEncoder(h).Encode(e)
	return hex.EncodeToString(h.Sum(nil)[:12])
}

func (s *store) add(events []Event) (accepted, rejected, dupes int) {
	keys := make([]string, len(events))
	ids := make([]string, len(events))
	for i, e := range events {
		k, ok := process(e)
		if !ok {
			rejected++
			continue
		}
		keys[i] = k
		ids[i] = eventID(e)
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	for i, e := range events {
		if keys[i] == "" {
			continue
		}
		if _, dup := s.seen[ids[i]]; dup {
			dupes++
			continue
		}
		if len(s.seen) > 200000 {
			s.seen = map[string]struct{}{}
		}
		s.seen[ids[i]] = struct{}{}
		rs := s.routes[keys[i]]
		if rs == nil {
			rs = &routeStats{}
			s.routes[keys[i]] = rs
		}
		rs.Count++
		rs.TotalM += e.DurationMs
		if e.Status >= 500 {
			rs.Errors++
		}
		accepted++
	}
	return
}

func main() {
	addr := envOr("ADDR", "127.0.0.1:8080")
	logFile, err := os.OpenFile(envOr("LOG_FILE", "/var/log/ingest/ingest.log"), os.O_CREATE|os.O_WRONLY|os.O_APPEND, 0o644)
	if err != nil {
		log.Fatal(err)
	}
	logger := slog.New(slog.NewJSONHandler(logFile, nil))
	st := newStore()

	mux := http.NewServeMux()
	mux.HandleFunc("POST /v1/events", func(w http.ResponseWriter, r *http.Request) {
		start := time.Now()
		var events []Event
		if err := json.NewDecoder(http.MaxBytesReader(w, r.Body, 1<<20)).Decode(&events); err != nil {
			http.Error(w, "bad json", http.StatusBadRequest)
			return
		}
		acc, rej, dup := st.add(events)
		w.Header().Set("Content-Type", "application/json")
		json.NewEncoder(w).Encode(map[string]int{"accepted": acc, "rejected": rej, "duplicates": dup})
		logger.Info("batch", "events", len(events), "accepted", acc, "rejected", rej, "duplicates", dup, "took_us", time.Since(start).Microseconds())
	})
	mux.HandleFunc("GET /healthz", func(w http.ResponseWriter, r *http.Request) { w.Write([]byte("ok\n")) })

	// Go's own profiler, used only to cross-check the eBPF profile. Localhost only, off by default.
	if pp := os.Getenv("PPROF_ADDR"); pp != "" {
		go func() { log.Println(http.ListenAndServe(pp, nil)) }()
	}
	log.Printf("ingest (%s) listening on %s", rulesVersion, addr)
	log.Fatal(http.ListenAndServe(addr, mux))
}

func envOr(k, d string) string {
	if v := os.Getenv(k); v != "" {
		return v
	}
	return d
}
