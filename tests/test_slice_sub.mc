program test_slice_sub()

(**
 * s[i..j] on a slice value. A call used as that base runs once.
 *)

type Row = struct
	buf: array[] of char
end

var storage: array[4] of char = { 'a', 'b', 'c', 'd' }
var nums: array[4] of integer = { 9, 8, 7, 6 }
var held: Row
var line: array[] of char
var slot: array[1] of array[] of char
var jagged: array[] of array[] of char
var calls: integer = 0


function show(s: char[]): integer
begin
	return countof(s)
end

function show_i(s: integer[]): integer
begin
	return s[0]
end

function pick(): array[] of char
begin
	inc(calls)
	return storage
end

function prow(): ^Row
begin
	inc(calls)
	return @held
end

function rows(): array[] of array[] of char
begin
	inc(calls)
	return jagged
end

function idx(): integer
begin
	inc(calls)
	return 0
end

function mid(buf: char[]): array[] of char
begin
	return buf[1..2]
end

function cut(): array[] of char
begin
	return held.buf[1..2]
end

function take_jagged(a: array[] of array[] of char): array[] of array[] of char
begin
	return a
end

begin
	var word: array[4] of char = { 'a', 'b', 'c', 'd' }
	var raw: array[2] of array[4] of char
	var s: array[] of char
	var t: array[] of char
	var si: array[] of integer
	var sj: array[] of integer
	var c: array[] of const char
	var d: array[] of const char
	var rows4: array[] of array[4] of char
	var sub: array[] of array[4] of char
	const frozen: array[] of char = word

	s := word[0..3]
	t := s[1..2]
	assert countof(t) == 2
	assert t[0] == 'b'
	t[0] := 'Z'
	assert word[1] == 'Z'
	t := (s)[0..0]
	assert countof(t) == 1
	assert t[0] == 'a'
	t := s[2..1]
	assert countof(t) == 0
	t := frozen[0..1]
	assert countof(t) == 2
	assert t[0] == 'a'

	si := nums
	sj := si[1..2]
	assert countof(sj) == 2
	assert show_i(sj) == 8
	sj := si[0..-1]
	assert countof(sj) == 0

	c := "hello"[0..4]
	d := c[1..3]
	assert countof(d) == 3
	assert d[0] == 'e'

	held.buf := storage[0..3]
	t := held.buf[1..2]
	assert countof(t) == 2
	assert t[0] == 'b'
	assert show(mid(storage)) == 2
	assert mid(storage)[0] == 'b'
	assert show(cut()) == 2
	assert cut()[0] == 'b'

	raw[0][0] := 'Q'
	rows4 := raw[0..1]
	sub := rows4[0..0]
	assert countof(sub) == 1
	assert sub[0][0] == 'Q'

	line := storage
	slot[0] := line
	jagged := take_jagged(slot)

	calls := 0
	assert show(pick()[1..2]) == 2
	assert calls == 1

	calls := 0
	assert show(prow()^.buf) == 4
	assert calls == 1

	calls := 0
	assert show(rows()[0]) == 4
	assert calls == 1

	calls := 0
	assert show(jagged[idx()]) == 4
	assert calls == 1
end
