package main

import (
	"bytes"
	"encoding/json"
	"fmt"
	"math"
	"os"
	"path/filepath"
	"sort"
	"strconv"
	"strings"
	"time"
)

type limit struct {
	Left      float64
	Reset, At time.Time
	Manual    bool
}
type pair [2]limit

var windows = [2]time.Duration{5 * time.Hour, 7 * 24 * time.Hour}

func (l limit) valid(now time.Time) bool {
	return !l.At.IsZero() && (l.Reset.IsZero() || now.Before(l.Reset))
}
func percent(n float64) string {
	if n > 0 && n < 0.1 {
		return "<0.1%"
	}
	if n > 99.9 && n < 100 {
		return ">99.9%"
	}
	return strings.TrimSuffix(fmt.Sprintf("%.1f", n), ".0") + "%"
}
func instant(n int64) time.Time {
	if n >= 1000000000000 {
		return time.UnixMilli(n)
	}
	return time.Unix(n, 0)
}

type window struct {
	Used    *float64 `json:"used_percent"`
	Minutes int      `json:"window_minutes"`
	Reset   int64    `json:"resets_at"`
}
type event struct {
	Timestamp time.Time
	Type      string
	Payload   struct {
		Type string
		Rate struct {
			ID                 string `json:"limit_id"`
			Primary, Secondary *window
		} `json:"rate_limits"`
	}
}

func codex(data []byte, now time.Time) (best pair, stamp time.Time) {
	for len(data) > 0 {
		line, rest, _ := bytes.Cut(data, []byte{'\n'})
		data = rest
		if len(line) > 16384 || !bytes.Contains(line, []byte(`"token_count"`)) {
			continue
		}
		var e event
		if json.Unmarshal(line, &e) != nil || e.Type != "event_msg" || e.Payload.Type != "token_count" || e.Timestamp.Before(stamp) || e.Timestamp.After(now.Add(2*time.Minute)) {
			continue
		}
		r := e.Payload.Rate
		if r.ID != "" && r.ID != "codex" {
			continue
		}
		var p pair
		conflict := false
		for _, w := range []*window{r.Primary, r.Secondary} {
			if w == nil || w.Used == nil || *w.Used < 0 || *w.Used > 100 {
				continue
			}
			i := 0
			if w.Minutes == 10080 {
				i = 1
			} else if w.Minutes != 300 {
				continue
			}
			d := instant(w.Reset)
			if d.Before(e.Timestamp.Add(-2*time.Minute)) || d.After(e.Timestamp.Add(windows[i]+5*time.Minute)) {
				continue
			}
			if !p[i].At.IsZero() {
				conflict = true
			}
			p[i] = limit{100 - *w.Used, d, e.Timestamp, false}
		}
		if !conflict && p != (pair{}) {
			best, stamp = p, e.Timestamp
		}
	}
	return
}
func claude(data []byte, now time.Time) (p pair) {
	type sample struct {
		T int64
		U struct{ Fh, Sd *float64 }
	}
	var history struct{ Samples []sample }
	if json.Unmarshal(data, &history) != nil {
		return
	}
	var last sample
	for _, s := range history.Samples {
		if instant(s.T).After(instant(last.T)) || s.T == last.T {
			last = s
		}
	}
	at := instant(last.T)
	if now.Sub(at) >= time.Hour || at.After(now.Add(90*time.Second)) {
		return
	}
	for i, n := range []*float64{last.U.Fh, last.U.Sd} {
		if n != nil && *n >= 0 && *n <= 100 {
			p[i] = limit{Left: 100 - *n, At: at}
		}
	}
	return
}

// Never follow links or open non-regular files. Keep log bytes out of the cache.
func read(path string, tail bool) []byte {
	if !localPath(path) {
		return nil
	}
	info, err := os.Lstat(path)
	if err != nil || !info.Mode().IsRegular() {
		return nil
	}
	f, err := os.Open(path)
	if err != nil {
		return nil
	}
	defer f.Close()
	fi, err := f.Stat()
	if err != nil || !os.SameFile(info, fi) {
		return nil
	}
	n := fi.Size()
	if n <= 0 || (!tail && n > 512<<10) {
		return nil
	}
	size := min(n, 4<<20)
	b := make([]byte, size)
	if _, err = f.ReadAt(b, n-size); err != nil {
		return nil
	}
	if n > size {
		_, b, _ = bytes.Cut(b, []byte{'\n'})
	}
	return b
}

type entry struct {
	mod   time.Time
	size  int64
	p     pair
	stamp time.Time
}
type cache map[string]entry

func (c cache) scan(root string, now time.Time) (best pair) {
	if !localPath(root) {
		return
	}
	var paths []string
	next := cache{}
	filepath.WalkDir(root, func(path string, d os.DirEntry, err error) error {
		if err != nil {
			return nil
		}
		if d.IsDir() {
			if !localPath(path) {
				return filepath.SkipDir
			}
			return nil
		}
		if !strings.HasPrefix(d.Name(), "rollout-") || !strings.HasSuffix(d.Name(), ".jsonl") {
			return nil
		}
		fi, e := d.Info()
		if e != nil || !fi.Mode().IsRegular() || now.Sub(fi.ModTime()) > 8*24*time.Hour {
			return nil
		}
		next[path] = entry{mod: fi.ModTime(), size: fi.Size()}
		paths = append(paths, path)
		return nil
	})
	sort.Slice(paths, func(i, j int) bool { return next[paths[i]].mod.After(next[paths[j]].mod) })
	var stamp time.Time
	used := cache{}
	for _, path := range paths {
		item := next[path]
		if item.mod.Before(stamp.Add(-2 * time.Minute)) {
			break
		}
		if old, ok := c[path]; ok && old.size == item.size && old.mod.Equal(item.mod) {
			item = old
		} else {
			b := read(path, true)
			if len(b) == 0 {
				continue
			}
			item.p, item.stamp = codex(b, now)
		}
		used[path] = item
		if item.stamp.After(stamp) {
			stamp = item.stamp
			best = item.p
		}
	}
	clear(c)
	for k, v := range used {
		c[k] = v
	}
	return
}
func manual(value, reset string, i int, now time.Time) (limit, bool) {
	n, e := strconv.ParseFloat(strings.ReplaceAll(strings.TrimSuffix(strings.TrimSpace(value), "%"), ",", "."), 64)
	if e != nil || math.IsNaN(n) || n < 0 || n > 100 {
		return limit{}, false
	}
	var d time.Time
	if reset = strings.TrimSpace(reset); reset != "" {
		const layout = "2006-01-02 15:04"
		d, e = time.ParseInLocation(layout, reset, now.Location())
		if e != nil || d.Format(layout) != reset || !d.After(now) || d.Sub(now) > windows[i]+time.Minute {
			return limit{}, false
		}
	}
	return limit{n, d, now, true}, true
}
