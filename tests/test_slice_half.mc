program test_slice_half()

import printf from System

(**
 * Half-open slice. The length is end - start, clamped at 0.
 *)

function nchars(s: const char[]): integer
begin
	return countof(s)
end

function at(s: const char[]): char
begin
	return s[0]
end

function take(): array[] of const char
begin
	return "hello"[0..<4]
end

procedure put(var s: char[])
begin
	if countof(s) > 0 then
		s[0] := 'Q'
	end
end

begin
	var word: array[4] of char = { 'a', 'b', 'c', 'd' }
	var nums: array[4] of integer = { 10, 20, 30, 40 }
	var s: array[] of char
	var t: array[] of char
	var si: array[] of integer
	var sj: array[] of integer
	var lo: integer = 1
	var hi: integer = 4
	var c: array[] of const char

	assert nchars("hello"[0..<4]) == 4
	assert nchars("hello"[0..<5]) == 5
	assert at("hello"[1..<2]) == 'e'
	assert nchars("hello"[0..<0]) == 0
	assert nchars("hello"[2..<2]) == 0
	assert nchars("ab"[1..<0]) == 0
	assert nchars("hello"[lo..<hi]) == 3
	assert nchars("hello"[0..4]) == 5

	s := word[0..<4]
	assert countof(s) == 4
	assert s[0] == 'a'
	assert s[3] == 'd'
	t := s[1..<3]
	assert countof(t) == 2
	assert t[0] == 'b'
	assert t[1] == 'c'
	s := word[2..<2]
	assert countof(s) == 0

	si := nums[0..<countof(nums)]
	assert countof(si) == 4
	assert si[0] == 10
	assert si[3] == 40
	sj := si[1..<3]
	assert countof(sj) == 2
	assert sj[0] == 20
	sj := nums[0..<-1]
	assert countof(sj) == 0

	put(word[1..<2])
	assert word[1] == 'Q'

	c := take()
	assert countof(c) == 4
	assert c[0] == 'h'
	assert c[3] == 'l'

	printf("Success!\n")
end

