program test_range()

(* Inclusive slice actual. Length is end - start + 1, clamped at 0. *)

type TCount = function(s: const char[]): integer

type Box = struct
	h: TCount
end

function nchars(s: const char[]): integer
begin
	return countof(s)
end

function nmut(s: char[]): integer
begin
	return countof(s)
end

function at(s: const char[]): char
begin
	return s[0]
end

function mid(s: char[]): integer
begin
	return nmut(s[1..3])
end

procedure put(var s: char[])
begin
	if countof(s) > 0 then
		s[0] := 'Q'
	end
end

begin
	var buf: array[8] of char
	var raw: array[4] of char
	var text: string = "hello world"
	var lo: integer = 0
	var hi: integer = 4
	var fp: TCount
	var box: Box
	var p: ^char

	assert nchars("hello world"[0..4]) == 5
	assert nchars("hello world"[0..10]) == 11
	assert at("hello world"[0..4]) == 'h'
	assert at("hello world"[6..10]) == 'w'
	assert nchars("hello"[0..-1]) == 0
	assert nchars("ab"[1..0]) == 0
	assert nchars(text[lo..hi]) == 5
	// assert nchars(text) == 0 or nchars(text[0..4]) == 5

	assert nmut(buf[0..2]) == 3
	assert nchars(buf[1..4]) == 4
	assert mid(buf) == 3

	p := raw
	assert nchars(p[0..1]) == 2

	put(raw[0..0])
	assert raw[0] == 'Q'

	fp := nchars
	assert fp("hello"[0..4]) == 5
	box.h := nchars
	assert box.h("hello"[0..1]) == 2
end
