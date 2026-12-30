package terminal_typing

import "core:fmt"
import "core:strings"
import "core:time"

prompt :: proc(r: ^Run, y, lines: int, m: ^Motion, dt: f64) {
	positions := make([][2]int, len(r.entries), context.temp_allocator)
	row, x := 0, 0
	for e, i in r.entries {
		length := max(len(e.word), e.n)
		if x+length+1 > width { row, x = row+1, 0 }
		positions[i] = {row,x}
		x += length+2
	}
	active := positions[r.index]
	move_caret(m,width,active[0],active[1]+r.entries[r.index].n,dt)
	for &e, i in r.entries {
		pos := positions[i]
		line := y + 2*pos[0]-m.scroll
		if line < y { continue }
		if line >= y+2*lines { break }
		for k in 0..<max(len(e.word), e.n) {
			ch := e.word[k:k+1] if k < len(e.word) else string(e.text[k:k+1])
			attr: i32 = Muted
			if k < e.n {
				attr = Ink if k < len(e.word) && e.word[k] == e.text[k] else Red|Underline
			} else if i < r.index {
				attr = Red|Underline
			} else if i == r.index && k == e.n {
				attr = Gold
			}
			put(line, pos[1]+k, ch, attr)
		}
	}
	draw_caret(y+2*m.row-m.scroll+1,m.x)
}

practice :: proc(r: ^Run, y: int, m: ^Motion, dt: f64) {
	timed := r.mode == .Time
	s := score(r)
	opts := sizes[r.mode]
	choices := [?]string{"time","words","│",fmt.tprint(opts[0]),fmt.tprint(opts[1]),fmt.tprint(opts[2]),fmt.tprint(opts[3])}
	x := (width-strings.rune_count(strings.join(choices[:], "   ", context.temp_allocator)))/2
	for item in choices {
		active := item == names[r.mode] || item == fmt.tprint(r.limit)
		put(y, x, item, Gold|Bold if active else Muted)
		x += strings.rune_count(item)+3
	}
	progress := r.elapsed if timed else f64(r.index)
	remaining := fmt.tprint(r.limit-int(progress)) if timed else fmt.tprintf("%d/%d", r.index, r.limit)
	metrics(y+2, {
		{"seconds" if timed else "words", remaining},
		{"wpm", fmt.tprint(s.wpm) if r.elapsed >= 1 else "–"},
		{"accuracy", fmt.tprintf("%.0f%%", s.accuracy)}, {"errors", fmt.tprint(s.errors)},
	})
	size := int(f64(width)*progress/f64(r.limit))
	put(y+5, 0, strings.repeat("━", width, context.temp_allocator), Track)
	put(y+5, 0, strings.repeat("━", size, context.temp_allocator), Gold)
	prompt(r, y+7, min(5,(height-y-10)/2),m,dt)
	if r.keys == 0 { center(height-4, "start typing to begin   ·   enter shuffle", Gold) }
	center(height-2, "← → size   ↑ ↓ mode   tab reset   F2 stats   esc quit", Muted)
}

results :: proc(r: ^Run, y: int, record: bool) {
	s := score(r)
	center(y, "★  personal best" if record else "test complete", Gold|Bold)
	metrics(y+2, {
		{"wpm",fmt.tprint(s.wpm)}, {"accuracy",fmt.tprintf("%.1f%%",s.accuracy)},
		{"raw",fmt.tprint(s.raw)}, {"errors",fmt.tprint(s.errors)}, {"time",fmt.tprintf("%.1fs",r.elapsed)},
	})
	values: [122]int
	n := copy(values[:],r.samples[:r.count])
	if n == 0 || values[n-1] != s.wpm {
		values[n] = s.wpm
		n += 1
	}
	low, high := graph(y+6,values[:n])
	center(y+7,fmt.tprintf("speed   %d – %d wpm",low,high),Muted)
	review := ""
	for &e,i in r.entries[:r.index+1] {
		if typed(&e) == e.word { continue }
		if r.mode == .Time && i == r.index && strings.has_prefix(e.word,typed(&e)) { continue }
		if len(review)+len(e.word)+11 > width { break }
		review = fmt.tprintf("%s  %s",review,e.word)
	}
	if review != "" { center(y+9,fmt.tprintf("review %s",review),Red) }
	else { center(y+9,"all words correct",Green) }
	center(height-2,"enter next   tab retry   F2 stats   esc quit",Muted)
}

history_view :: proc(h: ^History, offset: int) {
	if h.n == 0 {
		center(height/2,"finish a test to see your stats",Muted)
	} else {
		metrics(4, {
			{"tests",fmt.tprint(h.total)}, {"best",fmt.tprint(h.best)},
			{"avg wpm",fmt.tprintf("%.1f",h.avg_speed)}, {"avg acc",fmt.tprintf("%.1f%%",h.avg_acc)},
		})
		graph(7,h.speeds[:h.n],true)
		center(8,fmt.tprintf("last %d tests  ·  oldest to newest",h.n),Muted)
		center(10,"date             wpm    raw     acc   errors",Gold)
		for i in 0..<min(height-14,h.n-offset) {
			center(11+i,strings.trim_right(string(h.lines[offset+i][:]),"\x00"))
		}
	}
	center(height-2,"↑ ↓ scroll   F2 / esc back",Muted)
}

main :: proc() {
	db := open_history()
	if db == nil {
		fmt.eprintln("terminal-typing could not open its scores database.")
		return
	}
	defer sqlite3_close(db)
	win := init_terminal()
	defer endwin()
	r: Run
	defer delete(r.entries)
	size := 1
	reset(&r,.Time,size)
	h: History
	stats, record := false,false
	offset := 0
	ok := load_history(db,&r,&h)
	last := time.tick_now()
	motion: Motion
	key := -1
	for {
		free_all(context.temp_allocator)
		cols := int(getmaxx(win))
		height = int(getmaxy(win))
		width = min(88,cols-4)
		left = (cols-width)/2
		small := cols < 58 || height < 20
		dt := time.duration_seconds(time.tick_lap_time(&last))
		finished := r.done
		if !stats && !small { advance(&r,dt) }
		if key == 3 { break }
		if stats {
			switch key {
			case F2,27: stats = false
			case Up: offset -= 1
			case Down: offset += 1
			}
		} else if !r.done || finished {
			if key == 27 { break }
			switch key {
			case F2: stats,offset = true,0
			case 9: reset(&r,r.mode,size,true)
			case Up,Down:
				size = 1
				reset(&r,.Words if r.mode == .Time else .Time,size)
				ok = load_history(db,&r,&h)
			case Left,Right:
				size = (size+(1 if key == Right else 3))%4
				reset(&r,r.mode,size)
				ok = load_history(db,&r,&h)
			case 10,13,343:
				if r.done || r.keys == 0 { reset(&r,r.mode,size) }
			case:
				if !small { input(&r,key) }
			}
		}
		if !finished && r.done {
			record = score(&r).wpm > h.best
			ok = save(db,&r) && load_history(db,&r,&h)
		}
		erase()
		timeout(-1)
		if small || stats || r.done || r.keys == 0 { motion = {} }
		if small {
			center(0,"resize to 58 × 20",Gold)
		} else {
			put(1,0,"▂▅█  terminal-typing",Gold|Bold)
			best := fmt.tprint(h.best) if h.total > 0 else "–"
			info := fmt.tprintf("%d%s   ·   best %s wpm",r.limit,"s" if r.mode == .Time else " words",best)
			put(1,width-strings.rune_count(info),info,Muted)
			y := max(3,(height-16)/2)
			if stats {
				offset = clamp(offset,0,max(0,h.n-height+14))
				history_view(&h,offset)
			} else if r.done {
				results(&r,y,record)
			} else {
				practice(&r,y,&motion,dt)
				if motion.age < Glide || motion.scroll != motion.scroll_target {
					timeout(12)
				} else if r.keys > 0 {
					timeout(80)
				}
			}
			if !ok { center(height-1,"Could not read or save scores",Red) }
		}
		refresh()
		key = int(getch())
	}
}
