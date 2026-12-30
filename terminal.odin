package terminal_typing

import "core:strings"

foreign import curses "system:ncursesw"
foreign curses {
	initscr :: proc() -> rawptr ---
	endwin :: proc() -> i32 ---
	raw :: proc() -> i32 ---
	noecho :: proc() -> i32 ---
	keypad :: proc(win: rawptr, on: bool) -> i32 ---
	curs_set :: proc(visibility: i32) -> i32 ---
	set_escdelay :: proc(ms: i32) -> i32 ---
	timeout :: proc(ms: i32) ---
	start_color :: proc() -> i32 ---
	use_default_colors :: proc() -> i32 ---
	init_pair :: proc(id, fg, bg: i16) -> i32 ---
	getmaxx :: proc(win: rawptr) -> i32 ---
	getmaxy :: proc(win: rawptr) -> i32 ---
	getch :: proc() -> i32 ---
	erase :: proc() -> i32 ---
	refresh :: proc() -> i32 ---
	attrset :: proc(attr: i32) -> i32 ---
	mvaddnstr :: proc(y, x: i32, s: rawptr, n: i32) -> i32 ---
	COLORS: i32
}
foreign import libc "system:c"
foreign libc {
	setlocale :: proc(category: i32, locale: cstring) -> cstring ---
}

Down :: 258
Up :: 259
Left :: 260
Right :: 261
F2 :: 266
Underline :: 1<<17
Bold :: 1<<21
Ink :: 1<<8
Muted :: 2<<8
Gold :: 3<<8
Red :: 4<<8
Green :: 5<<8
Track :: 6<<8

width, height, left: int

init_terminal :: proc() -> rawptr {
	setlocale(0, "")
	win := initscr()
	raw()
	noecho()
	keypad(win, true)
	curs_set(0)
	set_escdelay(35)
	start_color()
	use_default_colors()
	palette := [6]i16{253,245,220,203,78,239}
	if COLORS < 256 { palette = {7,6,3,1,2,4} }
	for color, i in palette { init_pair(i16(i+1), color, -1) }
	if COLORS >= 256 {
		fade := [5]i16{237, 58, 100, 136, 178}
		for color, i in fade {
			init_pair(i16(7+i), color, -1)
		}
	}
	return win
}

put :: proc(y, x: int, text: string, attr: i32 = Ink) {
	if len(text) == 0 || x < 0 || x >= width || y < 0 || y >= height { return }
	attrset(attr)
	mvaddnstr(i32(y), i32(left+x), raw_data(text), i32(len(text)))
}

center :: proc(y: int, text: string, attr: i32 = Ink) {
	put(y, max(0, (width-strings.rune_count(text))/2), text, attr)
}

Metric :: struct { label, value: string }
metrics :: proc(y: int, items: []Metric) {
	step := width/len(items)
	for item, i in items {
		x := i*step + step/2
		put(y, x-len(item.label)/2, item.label, Muted)
		put(y+1, x-strings.rune_count(item.value)/2, item.value, Bold | (Gold if i == 0 else Ink))
	}
}

graph :: proc(y: int, values: []int, backwards := false) -> (low, high: int) {
	bars := [?]string{"▁","▂","▃","▄","▅","▆","▇","█"}
	low, high = values[0], values[0]
	for v in values { low, high = min(low,v), max(high,v) }
	n := min(len(values), width)
	for i in 0..<n {
		idx := i*(len(values)-1)/max(1,n-1)
		if backwards { idx = len(values)-1-idx }
		level := (values[idx]-low)*7/(high-low) if high > low else 3
		put(y, (width-n)/2+i, bars[level], Green)
	}
	return
}
