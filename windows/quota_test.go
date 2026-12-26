package main

import (
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

func TestQuota(t *testing.T) {
	now := time.Now().UTC().Truncate(time.Second)
	event := func(offset int, used string) string {
		return fmt.Sprintf(`{"type":"event_msg","timestamp":"%s","payload":{"type":"token_count","rate_limits":{"limit_id":"codex","primary":{"used_percent":%s,"window_minutes":10080,"resets_at":%d},"secondary":{"used_percent":0,"window_minutes":300,"resets_at":%d}}}}`, now.Add(time.Duration(offset)*time.Second).Format(time.RFC3339), used, now.Unix()+600, now.UnixMilli()+20000)
	}
	good := event(0, "37.5")
	p, _ := codex([]byte(good+"\n"+event(-30, "98")+"\n{"), now)
	if p[1].Left != 62.5 || p[0].Left != 100 || p[0].valid(now.Add(time.Minute)) || !p[1].valid(now) {
		t.Fatal(p)
	}
	for _, s := range []string{event(300, "37"), strings.Replace(good, "codex", "other", 1), strings.Replace(good, "token_count", "agent_message", 1)} {
		if q, _ := codex([]byte(s), now); q != (pair{}) {
			t.Fatal(q)
		}
	}
	for _, v := range []string{"-3", "101", "true", "null"} {
		if q, _ := codex([]byte(event(0, v)), now); !q[1].At.IsZero() {
			t.Fatal(q)
		}
	}
	dir, err := filepath.EvalSymlinks(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	path := filepath.Join(dir, "2020", "01", "01", "rollout-test.jsonl")
	if e := os.MkdirAll(filepath.Dir(path), 0700); e != nil {
		t.Fatal(e)
	}
	c := cache{}
	for _, s := range []string{"18", "82.5"} {
		if e := os.WriteFile(path, []byte(event(0, s)+"\n"+strings.Repeat("x", 600000)), 0600); e != nil {
			t.Fatal(e)
		}
		q := c.scan(dir, now)
		if percent(100-q[1].Left) != s+"%" {
			t.Fatal(q)
		}
	}
}
func TestClaude(t *testing.T) {
	now := time.Now()
	one := fmt.Sprintf(`{"t":%d,"u":{"fh":10,"sd":99}}`, now.UnixMilli())
	p := claude([]byte(`{"samples":[`+one+`]}`), now)
	if p[0].Left != 90 || p[1].Left != 1 || !p[0].Reset.IsZero() {
		t.Fatal(p)
	}
	if claude([]byte(fmt.Sprintf(`{"samples":[%s,{"t":%d,"u":{}}]}`, one, now.UnixMilli()+1)), now) != (pair{}) {
		t.Fatal("empty latest sample")
	}
}
func TestManual(t *testing.T) {
	now := time.Now()
	for _, s := range []string{"NaN", "-1", "101", "Inf", ""} {
		if _, ok := manual(s, "", 1, now); ok {
			t.Fatal(s)
		}
	}
	d := now.Add(24 * time.Hour).Format("2006-01-02 15:04")
	if _, ok := manual("10", d, 0, now); ok {
		t.Fatal("wrong window")
	}
	if l, ok := manual("12,3%", d, 1, now); !ok || l.Left != 12.3 || !l.Manual {
		t.Fatal(l)
	}
}

func TestFlexibleBalances(t *testing.T) {
	now := time.Date(2026, 1, 1, 12, 0, 0, 0, time.UTC)
	for s, want := range map[string]float64{"12/20": 60, " 3 ／ 4 ": 75, "0/9": 0, "20/20": 100, "98,2％": 98.2, "0.5/2.5": 20} {
		v, ok := manual(s, "2026-03-02 13:30", -1, now)
		if !ok || v.Left != want || !v.valid(now) || v.valid(v.Reset) {
			t.Fatalf("%q %v", s, v)
		}
	}
	for _, s := range []string{"1/0", "2/1", "1/2/3", "3%/4", "NaN", "-2/100", "1e2", "100.1", "0/0", "-0", "/", "1//2", "1/2%", "0x1"} {
		if _, ok := manual(s, "", -1, now); ok {
			t.Fatalf("invalid %q", s)
		}
	}
	if _, ok := manual("20/80", "2025-12-30 12:00", -1, now); ok {
		t.Fatal("past reset")
	}
	seen := map[int]bool{}
	for _, more := range []bool{true, false} {
		for i := 0; i < 8; i++ {
			row := indexForRow(more, i)
			if row < 0 || row >= rowCount || seen[row] {
				t.Fatalf("bad row %d", row)
			}
			seen[row] = true
		}
	}
	if len(seen) != 16 || moreNames[0] != "Grok" || moreNames[7] != "Qwen" {
		t.Fatal("provider mapping")
	}
}
func TestResetDoesNotRestoreStaleSample(t *testing.T) {
	now := time.Now()
	m := limit{At: now.Add(-2 * time.Hour), Manual: true, Reset: now.Add(-5 * time.Minute), Left: 10}
	old := limit{At: now.Add(-15 * time.Minute), Left: 20}
	fresh := limit{At: now.Add(-time.Minute), Left: 90}
	if displayed(1, old, m, now).valid(now) || displayed(1, fresh, m, now) != fresh || displayed(extrasStart, fresh, m, now) != m {
		t.Fatal("expired override handling")
	}
}

func TestSampleExpiryAndTies(t *testing.T) {
	now := time.Now().UTC().Truncate(time.Second)
	raw := fmt.Sprintf(`{"samples":["bad",{"t":%d,"u":{"fh":15}},{"t":%d,"u":{"sd":81,"fh":false}}]}`, now.UnixMilli(), now.Unix())
	got := claude([]byte(raw), now)
	if got[0].valid(now) || got[1].Left != 19 || !got[1].valid(now.Add(time.Hour-time.Second)) || got[1].valid(now.Add(time.Hour)) {
		t.Fatal(got)
	}
	blank := fmt.Sprintf(`{"samples":[{"t":%d,"u":{"fh":37}},{"t":%d,"u":{}}]}`, now.UnixMilli(), now.Unix())
	if claude([]byte(blank), now) != (pair{}) {
		t.Fatal("stale reading after empty sample")
	}
	if v, ok := manual("１２／２０", "", -1, now); !ok || v.Left != 60 || !v.valid(now.Add(2*time.Hour)) {
		t.Fatal(v)
	}
	for s, n := range map[string]float64{"９９．５％": 99.5, "０，５％": 0.5} {
		if got, ok := percentage(s); !ok || got != n {
			t.Fatal(s, got)
		}
	}
}
