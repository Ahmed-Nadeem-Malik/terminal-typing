package terminal_typing

import "core:fmt"
import "core:os"
import "core:strings"

foreign import sqlite "system:sqlite3"
foreign sqlite {
	sqlite3_open :: proc(path: cstring, db: ^rawptr) -> i32 ---
	sqlite3_close :: proc(db: rawptr) -> i32 ---
	sqlite3_busy_timeout :: proc(db: rawptr, ms: i32) -> i32 ---
	sqlite3_exec :: proc(db: rawptr, sql: cstring, callback, arg, err: rawptr) -> i32 ---
	sqlite3_prepare_v2 :: proc(db: rawptr, sql: cstring, n: i32, stmt: ^rawptr, tail: rawptr) -> i32 ---
	sqlite3_step :: proc(stmt: rawptr) -> i32 ---
	sqlite3_finalize :: proc(stmt: rawptr) -> i32 ---
	sqlite3_column_int :: proc(stmt: rawptr, col: i32) -> i32 ---
	sqlite3_column_double :: proc(stmt: rawptr, col: i32) -> f64 ---
	sqlite3_column_text :: proc(stmt: rawptr, col: i32) -> cstring ---
}

History :: struct {
	total, best, n: int,
	avg_speed, avg_acc: f64,
	speeds: [100]int,
	lines: [100][64]byte,
}

open_history :: proc() -> rawptr {
	dir, err := os.user_data_dir(context.temp_allocator)
	if err != nil { return nil }
	folder := fmt.tprintf("%s/terminal-typing", dir)
	if mkdir_err := os.make_directory_all(folder); mkdir_err != nil && mkdir_err != .Exist { return nil }
	db: rawptr
	path := strings.clone_to_cstring(fmt.tprintf("%s/runs.db", folder), context.temp_allocator)
	if sqlite3_open(path, &db) != 0 {
		sqlite3_close(db)
		return nil
	}
	sqlite3_busy_timeout(db, 1000)
	if sqlite3_exec(db, `CREATE TABLE IF NOT EXISTS runs
		(stamp INTEGER, mode TEXT, size INTEGER, wpm INTEGER, raw INTEGER,
		accuracy REAL, errors INTEGER, seconds REAL)`, nil, nil, nil) != 0 {
		sqlite3_close(db)
		return nil
	}
	return db
}

save :: proc(db: rawptr, r: ^Run) -> bool {
	s := score(r)
	sql := fmt.tprintf("INSERT INTO runs VALUES(unixepoch(),'%s',%d,%d,%d,%.8f,%d,%.8f)",
		names[r.mode], r.limit, s.wpm, s.raw, s.accuracy, s.errors, r.elapsed)
	return sqlite3_exec(db, strings.clone_to_cstring(sql, context.temp_allocator), nil, nil, nil) == 0
}

load_history :: proc(db: rawptr, r: ^Run, h: ^History) -> bool {
	h^ = {}
	filter := fmt.tprintf(" WHERE mode='%s' AND size=%d ORDER BY rowid DESC LIMIT 100", names[r.mode], r.limit)
	sql := strings.concatenate({`SELECT strftime('%m-%d %H:%M',stamp,'unixepoch','localtime'),
		wpm,raw,accuracy,errors,count(*) OVER (),max(wpm) OVER () FROM runs`, filter}, context.temp_allocator)
	stmt: rawptr
	if sqlite3_prepare_v2(db, strings.clone_to_cstring(sql, context.temp_allocator), -1, &stmt, nil) != 0 {
		return false
	}
	defer sqlite3_finalize(stmt)
	for {
		status := sqlite3_step(stmt)
		if status == 101 { break }
		if status != 100 { return false }
		h.total = int(sqlite3_column_int(stmt, 5))
		h.best = int(sqlite3_column_int(stmt, 6))
		speed := int(sqlite3_column_int(stmt, 1))
		acc := sqlite3_column_double(stmt, 3)
		h.avg_speed += f64(speed)
		h.avg_acc += acc
		h.speeds[h.n] = speed
		fmt.bprintf(h.lines[h.n][:], "%s  %6s %6s %6s%% %7s", string(sqlite3_column_text(stmt, 0)),
			fmt.tprint(speed), fmt.tprint(sqlite3_column_int(stmt, 2)),
			fmt.tprintf("%.1f", acc), fmt.tprint(sqlite3_column_int(stmt, 4)))
		h.n += 1
	}
	if h.n > 0 {
		h.avg_speed /= f64(h.n)
		h.avg_acc /= f64(h.n)
	}
	return true
}
