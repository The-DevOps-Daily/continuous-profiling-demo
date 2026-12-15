package main

import (
	"encoding/json"
	"os"
	"testing"
)

// The fix must not change behavior. The same test file runs against both
// builds; testdata/expected.json was written from the "before" build.
//   go test -tags before ./...   and   go test ./...
func TestRulesMatchExpected(t *testing.T) {
	var events []Event
	mustRead(t, "testdata/events.json", &events)
	var want []string
	mustRead(t, "testdata/expected.json", &want)
	if len(events) != len(want) {
		t.Fatalf("events %d, expected %d", len(events), len(want))
	}
	for i, e := range events {
		k, ok := process(e)
		if !ok {
			k = "REJECTED"
		}
		if k != want[i] {
			t.Errorf("event %d (%s): got %q, want %q", i, e.Path, k, want[i])
		}
	}
}

func TestWriteExpected(t *testing.T) {
	if os.Getenv("WRITE_EXPECTED") == "" {
		t.Skip("set WRITE_EXPECTED=1 with -tags before to regenerate")
	}
	var events []Event
	mustRead(t, "testdata/events.json", &events)
	out := make([]string, len(events))
	for i, e := range events {
		k, ok := process(e)
		if !ok {
			k = "REJECTED"
		}
		out[i] = k
	}
	b, _ := json.MarshalIndent(out, "", " ")
	os.WriteFile("testdata/expected.json", b, 0o644)
}

func mustRead(t *testing.T, path string, v any) {
	t.Helper()
	b, err := os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	if err := json.Unmarshal(b, v); err != nil {
		t.Fatal(err)
	}
}
