program test_slice_tail()

import printf from System

(**
 * a[i..] and a[..]. The omitted end is the last element.
 *)

var ncall: integer = 0

function nchars(s: const char[]): integer
begin
	return countof(s)
end

function icount(s: integer[]): integer
begin
	return countof(s)
end

function at(s: const char[]): char
begin
	return s[0]
end

function from1(s: const char[]): integer
begin
	return nchars(s[1..])
end

function from2(a: array[4] of integer): integer
begin
	return icount(a[2..])
end

function pick(): array[] of const char
begin
	inc(ncall)
	return "abcd"[..]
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
	var grid: array[2] of array[3] of integer
	var s: array[]of char
	var t: array[] of char
	var si: array[] of integer

	s := word[1..]
	assert countof(s) == 3
	assert s[0] == 'b'
	assert s[2] == 'd'
	s := word[..]
	assert countof(s) == 4
	assert s[0] == 'a'
	assert s[3] == 'd'

	si := nums[2..]
	assert countof(si) == 2
	assert si[0] == 30
	assert si[1] == 40
	si := nums[..]
	assert countof(si) == 4
	assert from2(nums) == 2

	grid[1][0] := 4
	grid[1][1] := 5
	grid[1][2] := 6
	si := grid[1][1..]
	assert countof(si) == 2
	assert si[0] == 5
	assert si[1] == 6

	s := word[..]
	t := s[1..]
	assert countof(t) == 3
	assert t[0] == 'b'
	t := s[..]
	assert countof(t) == 4
	assert t[0] == 'a'

	assert nchars("hello"[1..]) == 4
	assert at("hello"[1..]) == 'e'
	assert nchars("hello"[..]) == 5
	assert at("hello"[4..]) == 'o'
	assert nchars("hello"[5..]) == 0
	assert from1("hello"[..]) == 4
	assert from1(word[..]) == 3

	ncall := 0
	assert nchars(pick()[1..]) == 3
	assert ncall == 1

	put(word[1..])
	assert word[1] == 'Q'

	printf("Success!\n")
end
