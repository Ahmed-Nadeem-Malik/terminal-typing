package terminal_typing

import "core:math"
import "core:math/rand"
import "core:strings"

Mode :: enum { Time, Words }
sizes := [Mode][4]int{.Time = {15, 30, 60, 120}, .Words = {10, 25, 50, 100}}
names := [Mode]string{.Time = "time", .Words = "words"}

Entry :: struct {
	word: string,
	text: [32]byte,
	n: int,
}

typed :: proc(e: ^Entry) -> string {
	return string(e.text[:e.n])
}

Run :: struct {
	mode: Mode,
	limit, index, hits, keys: int,
	entries: [dynamic]Entry,
	elapsed: f64,
	done: bool,
	samples: [121]int,
	count: int,
}

Score :: struct {
	wpm, raw, errors: int,
	accuracy: f64,
}

more_words :: proc(r: ^Run) {
	pool := strings.fields(#load("words.txt", string), context.temp_allocator)
	rand.shuffle(pool)
	for word in pool[:r.limit if r.mode == .Words else 100] {
		append(&r.entries, Entry{word = word})
	}
}

reset :: proc(r: ^Run, mode: Mode, size: int, retry := false) {
	r^ = Run{mode = mode, limit = sizes[mode][size], entries = r.entries}
	if retry {
		for &e in r.entries { e.n = 0 }
	} else {
		clear(&r.entries)
		more_words(r)
	}
}

score :: proc(r: ^Run) -> Score {
	s := Score{accuracy = 100, errors = r.keys-r.hits}
	if r.keys > 0 { s.accuracy = 100 * f64(r.hits) / f64(r.keys) }
	if r.elapsed <= 0 { return s }
	correct := 0
	for &e in r.entries[:r.index] {
		if typed(&e) == e.word { correct += e.n+1 }
	}
	last := &r.entries[r.index]
	if strings.has_prefix(last.word, typed(last)) { correct += last.n }
	s.wpm = int(math.round(12*f64(correct)/r.elapsed))
	s.raw = int(math.round(12*f64(r.keys)/r.elapsed))
	return s
}

advance :: proc(r: ^Run, dt: f64) {
	if r.done || r.keys == 0 { return }
	previous := int(r.elapsed)
	r.elapsed += dt
	if r.mode == .Time && r.elapsed >= f64(r.limit) {
		r.elapsed = f64(r.limit)
		r.done = true
	}
	if int(r.elapsed) > previous {
		if r.count == len(r.samples) {
			// Keep the most recent two minutes for longer word tests.
			copy(r.samples[:], r.samples[1:])
			r.count -= 1
		}
		r.samples[r.count] = score(r).wpm
		r.count += 1
	}
}

input :: proc(r: ^Run, key: int) {
	if r.done { return }
	e := &r.entries[r.index]
	switch key {
	case 8, 127, 263, 23:
		if e.n == 0 && r.index > 0 {
			r.index -= 1
		} else if key == 23 {
			e.n = 0
		} else {
			e.n = max(0, e.n-1)
		}
	case ' ':
		if e.n == 0 { return }
		r.keys += 1
		if e.n == len(e.word) { r.hits += 1 }
		if r.index+1 == len(r.entries) {
			if r.mode == .Words {
				r.done = true
				return
			}
			more_words(r)
		}
		r.index += 1
	case:
		if key < '!' || key > '~' || e.n >= min(len(e.text), len(e.word)+8) { return }
		r.keys += 1
		if e.n < len(e.word) && e.word[e.n] == byte(key) { r.hits += 1 }
		e.text[e.n] = byte(key)
		e.n += 1
		r.done = r.mode == .Words && r.index+1 == r.limit && typed(e) == e.word
	}
}
