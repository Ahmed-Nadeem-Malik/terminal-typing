package terminal_typing

import "core:math"

Motion :: struct {
	ready: bool,
	cols, row, target: int,
	x, origin, age: f64,
	scroll, scroll_target: int,
	scroll_age: f64,
}

Glide :: 0.060
Scroll_Step :: 0.036

// Retarget from the displayed position, so rapid typing never queues animations.
move_caret :: proc(m: ^Motion, cols, row, target: int, dt: f64) {
	scroll := 2*max(0,row-1)
	if !m.ready || m.cols != cols || abs(row-m.row) > 1 || abs(scroll-m.scroll) > 2 {
		m^ = Motion{ready=true, cols=cols, row=row, target=target, x=f64(target),
			origin=f64(target), age=Glide, scroll=scroll, scroll_target=scroll}
		return
	}
	if scroll != m.scroll_target {
		m.scroll_target = scroll
		m.scroll_age = 0
	} else if m.scroll != scroll {
		m.scroll_age += dt
		for m.scroll_age >= Scroll_Step && m.scroll != scroll {
			m.scroll += 1 if scroll > m.scroll else -1
			m.scroll_age -= Scroll_Step
		}
	}
	if row != m.row || abs(f64(target)-m.x) > 3 {
		m.row, m.target, m.x, m.age = row, target, f64(target), Glide
	} else if target != m.target {
		m.origin, m.target, m.age = m.x, target, 0
	} else if m.age < Glide {
		m.age = min(Glide, m.age+dt)
		t := m.age/Glide
		m.x = m.origin + (f64(target)-m.origin)*t*(2-t)
	}
}

draw_caret :: proc(y: int, x: f64) {
	col := int(x)
	fraction := x-f64(col)
	if COLORS < 256 {
		if fraction > 0.25 && fraction < 0.75 {
			put(y,col,"⠈⠁",Gold|Bold)
		} else {
			put(y,int(math.round(x)),"▔",Gold)
		}
		return
	}
	// Blend across adjacent cells without covering either letter.
	shades := [7]i32{0,7<<8,8<<8,9<<8,10<<8,11<<8,Gold}
	right := int(math.round(fraction*6))
	if right < 6 { put(y,col,"▔",shades[6-right]) }
	if right > 0 { put(y,col+1,"▔",shades[right]) }
}
