#+feature dynamic-literals
package terminal_typing

import "core:testing"

@(test)
caret_retargets_mid_glide :: proc(t: ^testing.T) {
	m: Motion
	move_caret(&m,80,0,0,0)
	move_caret(&m,80,0,1,1)
	move_caret(&m,80,0,1,0.02)
	testing.expect(t,m.x > 0 && m.x < 1)
	x := m.x
	move_caret(&m,80,0,2,0.01)
	testing.expect(t,m.x == x)
	move_caret(&m,80,0,2,Glide)
	testing.expect(t,m.x == 2)
	move_caret(&m,80,0,1,0.01)
	move_caret(&m,80,0,1,Glide)
	testing.expect(t,m.x == 1)
}

@(test)
wrap_and_resize :: proc(t: ^testing.T) {
	m: Motion
	move_caret(&m,80,1,73,0)
	move_caret(&m,80,2,0,1)
	testing.expect(t,m.x == 0 && m.scroll == 0)
	move_caret(&m,80,2,0,Scroll_Step)
	testing.expect(t,m.scroll == 1)
	move_caret(&m,80,2,0,Scroll_Step)
	testing.expect(t,m.scroll == 2)
	move_caret(&m,60,3,9,0)
	testing.expect(t,m.scroll == 4 && m.x == 9)
}

type_text :: proc(r: ^Run, text: string) {
	for ch in text {
		advance(r,1)
		input(r,int(ch))
	}
}

@(test)
timer_and_partial_word :: proc(t: ^testing.T) {
	r := Run{mode=.Time, limit=15, entries={{word="start"},{word="again"}}}
	defer delete(r.entries)
	input(&r,' ')
	advance(&r,5)
	testing.expect(t,r.elapsed == 0)
	type_text(&r,"start aga")
	advance(&r,10)
	input(&r,'i')
	testing.expect(t,r.done && r.elapsed == 15)
	testing.expect(t,typed(&r.entries[1]) == "aga")
	testing.expect(t,score(&r) == Score{7,7,0,100})
}

@(test)
corrections :: proc(t: ^testing.T) {
	r := Run{mode=.Words, limit=2, entries={{word="cat"},{word="dog"}}}
	defer delete(r.entries)
	type_text(&r,"car \b\bt dog")
	testing.expect(t,r.done && r.elapsed == 10)
	testing.expect(t,typed(&r.entries[0]) == "cat")
	testing.expect(t,score(&r).errors == 1)
}

@(test)
miss_excluded_from_speed :: proc(t: ^testing.T) {
	r := Run{mode=.Words, limit=2, entries={{word="fast"},{word="typing"}}}
	defer delete(r.entries)
	type_text(&r,"fost typing")
	s := score(&r)
	testing.expect(t,r.done && s.wpm == 7 && s.raw == 13)
}

@(test)
extend_timed_run :: proc(t: ^testing.T) {
	r := Run{mode=.Time, limit=60, entries={{word="go"}}}
	defer delete(r.entries)
	type_text(&r,"go ")
	testing.expect(t,!r.done && len(r.entries) > 1)
}

@(test)
retry_same_prompt :: proc(t: ^testing.T) {
	r: Run
	defer delete(r.entries)
	reset(&r,.Words,0)
	word := r.entries[0].word
	type_text(&r,"oops ")
	reset(&r,.Words,0,true)
	testing.expect(t,r.entries[0].word == word && r.entries[0].n == 0)
	testing.expect(t,r.index == 0 && r.keys == 0 && r.elapsed == 0)
}
