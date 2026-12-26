// Native Win32 front end. No web view, configuration service, or updater.
package main

import (
	"fmt"
	"os"
	"path/filepath"
	"runtime"
	"strconv"
	"syscall"
	"time"
	"unsafe"
)

type rect struct{ L, T, R, B int32 }
type point struct{ X, Y int32 }
type message struct {
	Window  uintptr
	ID      uint32
	W, L    uintptr
	Time    uint32
	Pt      point
	Private uint32
}
type class struct {
	Size, Style                   uint32
	Proc                          uintptr
	ClassExtra, WindowExtra       int32
	Instance, Icon, Cursor, Brush uintptr
	Menu, Name                    *uint16
	Small                         uintptr
}
type paint struct {
	DC              uintptr
	Erase           int32
	Area            rect
	Restore, Update int32
	Reserved        [32]byte
}

var (
	user                                                  = syscall.NewLazyDLL("user32.dll")
	gdi                                                   = syscall.NewLazyDLL("gdi32.dll")
	kernel                                                = syscall.NewLazyDLL("kernel32.dll")
	win, instance, dc, field, date, font                  uintptr
	area                                                  rect
	scale                                                 = 96
	open, pinned, zh, relative, used, busy, invalid, more bool
	editing                                               = -1
	rows                                                  [rowCount]pair
	override                                              [rowCount]pair
	typed                                                 [rowCount][2]string
	results                                               = make(chan [2]pair, 1)
	records                                               = cache{}
	next                                                  time.Time
	names                                                 = [8]string{"Codex", "Claude", "Gemini", "Claude / GPT", "Gemini", "Claude / GPT", "Gemini", "Claude / GPT"}
)

const (
	mint  = 0x62e6c1
	white = 0xf3f5fa
	dim   = 0xabb2c1
	blue  = 0x9ebfff
	amber = 0xffbf66
	ink   = 0x101218
)

func str(s string) *uint16 { p, _ := syscall.UTF16PtrFromString(s); return p }

// The window thread owns this cache. Resolve each GDI / USER procedure once.
var procedures = map[string]*syscall.LazyProc{}

func procedure(d *syscall.LazyDLL, name string) *syscall.LazyProc {
	key := d.Name + ":" + name
	if p := procedures[key]; p != nil {
		return p
	}
	p := d.NewProc(name)
	procedures[key] = p
	return p
}

//go:uintptrescapes
func u(name string, a ...uintptr) uintptr { n, _, _ := procedure(user, name).Call(a...); return n }

//go:uintptrescapes
func g(name string, a ...uintptr) uintptr { n, _, _ := procedure(gdi, name).Call(a...); return n }
func px(n int) uintptr                    { return uintptr(n * scale / 96) }
func rgb(n int) uintptr                   { return uintptr(n>>16 | n&0xff00 | (n&255)<<16) }
func tr(en, cn string) string {
	if zh {
		return cn
	}
	return en
}
func value(i, j int) limit {
	return displayed(i, rows[i][j], override[i][j], time.Now())
}
func layout() {
	u("SystemParametersInfoW", 48, 0, uintptr(unsafe.Pointer(&area)), 0)
	w, h := 406, 42
	if more {
		w = 656
	}
	if open {
		w, h = 550, 548
	}
	x := (int(area.L) + int(area.R) - int(px(w))) / 2
	u("SetWindowPos", win, ^uintptr(0), uintptr(x), uintptr(area.T), px(w), px(h), 0x10)
	region := g("CreateRoundRectRgn", 0, 0, px(w)+1, px(h)+1, px(24), px(24))
	if u("SetWindowRgn", win, region, 1) == 0 {
		g("DeleteObject", region)
	}
	redraw()
}
func redraw() { u("InvalidateRect", win, 0, 0) }
func fill(x, y, w, h, color int) {
	r := rect{int32(px(x)), int32(px(y)), int32(px(x + w)), int32(px(y + h))}
	b := g("CreateSolidBrush", rgb(color))
	u("FillRect", dc, uintptr(unsafe.Pointer(&r)), b)
	g("DeleteObject", b)
}
func makeFont(size, weight int) uintptr {
	face := str("Segoe UI")
	if zh {
		face = str("Microsoft YaHei UI")
	}
	f := g("CreateFontW", 0-px(size), 0, 0, 0, uintptr(weight), 0, 0, 0, 1, 0, 0, 5, 0, uintptr(unsafe.Pointer(face)))
	runtime.KeepAlive(face)
	return f
}

var fonts = map[[2]int]uintptr{}

func label(x, y, w, size, color int, s string) {
	weight := 400
	if size >= 14 {
		weight = 600
	}
	key := [2]int{size, weight}
	f := fonts[key]
	if f == 0 {
		f = makeFont(size, weight)
		fonts[key] = f
	}
	old := g("SelectObject", dc, f)
	g("SetTextColor", dc, rgb(color))
	g("SetBkMode", dc, 1)
	r := rect{int32(px(x)), int32(px(y)), int32(px(x + w)), int32(px(y + 22))}
	p := str(s)
	u("DrawTextW", dc, uintptr(unsafe.Pointer(p)), ^uintptr(0), uintptr(unsafe.Pointer(&r)), 0x24|0x800|0x8000)
	runtime.KeepAlive(p)
	g("SelectObject", dc, old)
}
func summary(first, end int, now time.Time) string {
	var low limit
	for i := first; i < end; i++ {
		for j := 0; j < 2; j++ {
			v := value(i, j)
			if v.valid(now) && (low.At.IsZero() || v.Left < low.Left) {
				low = v
			}
		}
	}
	if low.At.IsZero() {
		return "—"
	}
	prefix := ""
	if low.Manual {
		prefix = "*"
	}
	if now.Sub(low.At) > 15*time.Minute {
		prefix += "~"
	}
	n := low.Left
	if used {
		n = 100 - n
	}
	return prefix + percent(n)
}
func draw(now time.Time) {
	fill(0, 0, 656, 548, ink)
	if !open {
		label(14, 10, 34, 13, mint, tr("QI", "岛"))
		if more {
			for k, tag := range moreTags {
				x := 44 + k*76
				label(x, 10, 22, 11, blue, tag)
				label(x+21, 10, 55, 12, white, summary(extrasStart+k, extrasStart+k+1, now))
			}
			return
		}
		for k, tag := range []string{"CX", "CL", "A", "1", "2"} {
			x := 47 + k*71
			label(x, 10, 21, 11, blue, tag)
			label(x+19, 10, 52, 12, white, summary([]int{0, 1, 2, 4, 6}[k], []int{1, 2, 4, 6, 8}[k], now))
		}
		return
	}
	label(14, 11, 110, 15, white, tr("QuotaIsland", "额度岛 · 离线"))
	page := tr("More AI  ›", "更多 AI  ›")
	if more {
		page = tr("‹  Main", "‹  主面板")
	}
	fill(128, 8, 85, 29, 0x1c302d)
	label(139, 11, 72, 13, mint, page)
	label(226, 11, 70, 13, blue, tr("中文", "English"))
	label(301, 11, 80, 13, blue, tr("Refresh", "重读"))
	label(392, 11, 68, 13, blue, tr("Pin", "固定"))
	if pinned {
		fill(391, 35, 28, 2, mint)
	}
	label(458, 11, 42, 14, white, "−")
	label(507, 11, 30, 17, white, "×")
	fill(0, 46, 550, 38, 0x1c202a)
	label(18, 54, 166, 13, mint, tr("Remaining ⇄", "剩余 ⇄"))
	if used {
		fill(10, 47, 155, 36, 0x1c202a)
		label(18, 54, 150, 13, mint, tr("Used ⇄", "已用 ⇄"))
	}
	leftHeader, rightHeader := tr("5 hours", "5 小时"), tr("Weekly", "每周")
	if more {
		leftHeader, rightHeader = tr("Quota A", "额度 A"), tr("Quota B", "额度 B")
	}
	label(192, 54, 99, 14, white, leftHeader)
	label(365, 54, 82, 14, white, rightHeader)
	caption := tr("Reset ⇄", "重置 ⇄")
	if relative {
		caption = tr("Time left ⇄", "倒计时 ⇄")
	}
	label(455, 54, 92, 12, dim, caption)
	for pos, name := range names {
		i := indexForRow(more, pos)
		if more {
			name = moreNames[pos]
			if pos == 7 {
				name = tr("Qwen", "通义千问")
			}
		}
		y := 86 + 47*pos
		if i%2 == 0 && i >= 2 {
			fill(0, y, 550, 1, 0x343b47)
		}
		label(18, y+1, 172, 14, white, name)
		desc := tr("No sample", "暂无记录")
		if more {
			desc = tr("Manual · session only", "手填 · 退出后清除")
			var latest time.Time
			for _, v := range override[i] {
				if v.At.After(latest) {
					latest = v.At
				}
			}
			if !latest.IsZero() {
				desc = tr("Manual · ", "手填 · ") + latest.Local().Format("01/02 15:04")
			}
		} else if i >= 2 {
			desc = []string{tr("Antigravity · Main", "反重力 · 主程序"), tr("Antigravity · Clone 1", "反重力 · 分身 1"), tr("Antigravity · Clone 2", "反重力 · 分身 2")}[(i-2)/2]
		} else {
			for _, l := range rows[i] {
				if !l.At.IsZero() {
					desc = tr("Local · ", "本机 · ") + l.At.Local().Format("01/02 15:04")
					break
				}
			}
		}
		label(18, y+20, 170, 11, dim, desc)
		for j := 0; j < 2; j++ {
			x := 192 + j*173
			l := value(i, j)
			if !l.valid(now) {
				msg := "—"
				if i > 0 {
					msg = tr("+ Enter", "+ 手填")
				}
				if !l.At.IsZero() {
					msg = tr("Expired", "已过期")
				}
				label(x, y+10, 150, 13, dim, msg)
				continue
			}
			color := mint
			if l.Left <= 20 {
				color = amber
			}
			if now.Sub(l.At) > 15*time.Minute {
				color = dim
			}
			n := l.Left
			if used {
				n = 100 - n
			}
			txt := percent(n)
			if l.Manual {
				txt = "*" + txt
			}
			if now.Sub(l.At) > 15*time.Minute {
				txt = "~" + txt
			}
			label(x, y+4, 69, 13, color, txt)
			reset := tr("Unknown", "重置未知")
			if !l.Reset.IsZero() {
				reset = l.Reset.Local().Format("01/02 15:04")
				if relative {
					sec := int(l.Reset.Sub(now).Seconds())
					reset = fmt.Sprintf("%dh %02dm", sec/3600, sec/60%60)
					if sec < 3600 {
						reset = fmt.Sprintf("%02dm %02ds", sec/60, sec%60)
					}
				}
			}
			label(x+69, y+4, 90, 12, dim, reset)
			fill(x, y+30, 150, 4, 0x303742)
			fill(x, y+30, int(1.5*n+0.5), 4, color)
		}
	}
	fill(0, 464, 550, 84, 0x1c202a)
	if editing < 0 {
		tip := tr("Click Claude or Antigravity to edit.   * Manual    ~ Older than 15 min", "点击 Claude 或反重力的额度格填写。  * 手填    ~ 超过 15 分钟")
		if more {
			tip = tr("A and B are independent. Click a cell to enter 60% or 12/20 remaining.", "A、B 互相独立。点击额度格，填剩余百分比（60%）或剩余量/总量（12/20）。")
		}
		label(18, 475, 515, 13, dim, tip)
		status := tr("Next local check  ", "下次本机检查  ") + next.Format("15:04:05")
		if busy {
			status = tr("Checking local files…", "正在检查本机文件…")
		}
		label(18, 506, 340, 13, mint, status)
		label(385, 506, 155, 12, dim, tr("Offline  ·  Alt+F4 exits", "离线  ·  Alt+F4 退出"))
	} else {
		msg := tr("Left % or 12/20    Optional local reset  YYYY-MM-DD HH:MM", "剩余 % 或 12/20    可选本地重置时间 YYYY-MM-DD HH:MM")
		if invalid {
			msg = tr("Check 0–100% and a future reset within this window.", "请检查 0–100% 和本周期内的未来重置时间")
		}
		if more && invalid {
			msg = tr("Use 0–100% or left/total and an optional future date.", "请填 0–100% 或剩余量/总量，可选未来重置时间。")
		}
		label(16, 468, 518, 12, amber, msg)
		label(324, 503, 68, 14, mint, tr("Save", "保存"))
		label(396, 503, 70, 13, amber, tr("Clear", "清除"))
		label(470, 503, 70, 13, white, tr("Cancel", "取消"))
		fill(192+editing%2*173, 86+editing/2*47+40, 150, 2, blue)
	}
}
func refresh() {
	if busy {
		return
	}
	busy = true
	next = time.Now().Add(2 * time.Minute)
	go func() {
		var data [2]pair
		if home := os.Getenv("USERPROFILE"); home != "" {
			data[0] = records.scan(filepath.Join(home, ".codex", "sessions"), time.Now())
		}
		if root := os.Getenv("APPDATA"); root != "" {
			data[1] = claude(read(filepath.Join(root, "Claude", "plan-usage-history.json"), false), time.Now())
		}
		results <- data
	}()
}
func editor(id int) {
	editing = id
	invalid = false
	if id < 0 {
		u("ShowWindow", field, 0)
		u("ShowWindow", date, 0)
		u("SetFocus", win)
		redraw()
		return
	}
	l := override[id/2][id%2]
	a, b := "", ""
	if l.valid(time.Now()) {
		a = typed[id/2][id%2]
		if a == "" {
			a = strconv.FormatFloat(l.Left, 'f', -1, 64)
		}
		if !l.Reset.IsZero() {
			b = l.Reset.Format("2006-01-02 15:04")
		}
	}
	for h, s := range map[uintptr]string{field: a, date: b} {
		p := str(s)
		u("SetWindowTextW", h, uintptr(unsafe.Pointer(p)))
		runtime.KeepAlive(p)
		u("ShowWindow", h, 5)
	}
	u("SetFocus", field)
	redraw()
}
func text(h uintptr) string {
	var b [80]uint16
	if u("GetWindowTextLengthW", h) >= uintptr(len(b)) {
		return "!"
	} // reject, never parse a truncated value
	u("GetWindowTextW", h, uintptr(unsafe.Pointer(&b[0])), 80)
	return syscall.UTF16ToString(b[:])
}
func click(x, y int) {
	if !open {
		open = true
		pinned = true
		layout()
		return
	}
	if y < 46 && x >= 495 {
		u("DestroyWindow", win)
		return
	}
	if editing >= 0 {
		if y >= 493 && x >= 312 {
			i, j := editing/2, editing%2
			if x < 389 {
				windowIndex := j
				if i >= extrasStart {
					windowIndex = -1
				}
				v, ok := manual(text(field), text(date), windowIndex, time.Now())
				if !ok {
					invalid = true
					redraw()
					return
				}
				override[i][j] = v
				typed[i][j] = text(field)
			} else if x < 463 {
				override[i][j] = limit{}
				typed[i][j] = ""
			}
			editor(-1)
		}
		return
	}
	switch {
	case y < 46:
		switch {
		case x >= 448:
			open = false
			pinned = false
			layout()
		case x >= 380:
			pinned = !pinned
		case x >= 293:
			refresh()
		case x >= 128 && x < 218:
			more = !more
		case x >= 218:
			zh = !zh
			for k, v := range fonts {
				g("DeleteObject", v)
				delete(fonts, k)
			}
		default:
			pinned = !pinned
		}
	case y < 84:
		if x < 184 {
			used = !used
		} else {
			relative = !relative
		}
	case y >= 86 && y < 462 && x >= 185 && x < 535:
		row := indexForRow(more, (y-86)/47)
		if row != 0 {
			editor(2*row + min((x-185)/173, 1))
		}
	}
	redraw()
}

var outside time.Time

func proc(h, msg, w, l uintptr) uintptr {
	switch msg {
	case 2:
		u("PostQuitMessage", 0)
		return 0
	case 20:
		return 1
	case 15:
		var ps paint
		target := u("BeginPaint", h, uintptr(unsafe.Pointer(&ps)))
		var r rect
		u("GetClientRect", h, uintptr(unsafe.Pointer(&r)))
		dc = g("CreateCompatibleDC", target)
		bitmap := g("CreateCompatibleBitmap", target, uintptr(r.R), uintptr(r.B))
		old := g("SelectObject", dc, bitmap)
		draw(time.Now())
		g("BitBlt", target, 0, 0, uintptr(r.R), uintptr(r.B), dc, 0, 0, 0xcc0020)
		g("SelectObject", dc, old)
		g("DeleteObject", bitmap)
		g("DeleteDC", dc)
		u("EndPaint", h, uintptr(unsafe.Pointer(&ps)))
		return 0
	case 0x201:
		click(int(l&65535)*96/scale, int(l>>16&65535)*96/scale)
		return 0
	case 0x200:
		if !open {
			open = true
			outside = time.Time{}
			layout()
		}
		return 0
	case 0x7e, 0x1a:
		if win != 0 {
			layout()
		}
		return 0
	case 0x113:
		select {
		case data := <-results:
			rows[0], rows[1] = data[0], data[1]
			busy = false
			redraw()
		default:
		}
		if time.Now().After(next) {
			refresh()
		}
		if open {
			var p point
			var r rect
			u("GetCursorPos", uintptr(unsafe.Pointer(&p)))
			u("GetWindowRect", win, uintptr(unsafe.Pointer(&r)))
			if pinned || editing >= 0 || p.X >= r.L && p.X < r.R && p.Y >= r.T && p.Y < r.B {
				outside = time.Time{}
			} else if outside.IsZero() {
				outside = time.Now()
			} else if time.Since(outside) > 500*time.Millisecond {
				open = false
				layout()
			}
		}
		if w == 2 {
			redraw()
		}
		return 0
	}
	return u("DefWindowProcW", h, msg, w, l)
}
func main() {
	runtime.LockOSThread()
	u("SetProcessDPIAware")
	desktop := u("GetDC", 0)
	scale = int(g("GetDeviceCaps", desktop, 88))
	u("ReleaseDC", 0, desktop)
	if scale < 96 {
		scale = 96
	}
	var bounds rect
	u("SystemParametersInfoW", 48, 0, uintptr(unsafe.Pointer(&bounds)), 0)
	if bounds.B-bounds.T >= 548 {
		scale = min(scale, int(bounds.B-bounds.T)*96/548)
	}
	locale, _, _ := kernel.NewProc("GetUserDefaultUILanguage").Call()
	zh = locale&1023 == 4
	instance, _, _ = kernel.NewProc("GetModuleHandleW").Call(0)
	name := str("QuotaIslandOfflineWindow")
	title := str("QuotaIsland Offline")
	if existing := u("FindWindowW", uintptr(unsafe.Pointer(name)), 0); existing != 0 {
		u("SetForegroundWindow", existing)
		return
	}
	c := class{Proc: syscall.NewCallback(proc), Instance: instance, Name: name, Cursor: u("LoadCursorW", 0, 32512)}
	c.Size = uint32(unsafe.Sizeof(c))
	if u("RegisterClassExW", uintptr(unsafe.Pointer(&c))) == 0 {
		return
	}
	win = u("CreateWindowExW", 0x88, uintptr(unsafe.Pointer(name)), uintptr(unsafe.Pointer(title)), 0x82000000, 0, 0, 1, 1, 0, 0, instance, 0)
	runtime.KeepAlive(c)
	runtime.KeepAlive(title)
	if win == 0 {
		return
	}
	font = makeFont(14, 400)
	input := func(x, w, id uintptr) uintptr {
		edit := str("EDIT")
		h := u("CreateWindowExW", 0x200, uintptr(unsafe.Pointer(edit)), 0, 0x40010080, x, px(500), w, px(28), win, id, instance, 0)
		runtime.KeepAlive(edit)
		u("SendMessageW", h, 0x30, font, 1)
		u("SendMessageW", h, 0xc5, 40, 0)
		return h
	}
	field = input(px(17), px(80), 10)
	date = input(px(111), px(191), 11)
	layout()
	u("ShowWindow", win, 4)
	refresh()
	u("SetTimer", win, 1, 250, 0)
	u("SetTimer", win, 2, 1000, 0)
	var m message
	for int32(u("GetMessageW", uintptr(unsafe.Pointer(&m)), 0, 0, 0)) > 0 {
		if editing >= 0 && m.ID == 0x100 {
			if m.W == 27 {
				editor(-1)
				continue
			}
			if m.W == 13 {
				click(330, 505)
				continue
			}
			if m.W == 9 {
				if m.Window == field {
					u("SetFocus", date)
				} else {
					u("SetFocus", field)
				}
				continue
			}
		}
		u("TranslateMessage", uintptr(unsafe.Pointer(&m)))
		u("DispatchMessageW", uintptr(unsafe.Pointer(&m)))
	}
}
