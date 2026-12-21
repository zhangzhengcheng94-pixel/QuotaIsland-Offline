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
