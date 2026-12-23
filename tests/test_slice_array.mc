program test_slice_array()

(**
 * Fixed arrays passed to integer[] and char[], and an integer range
 * stored as a slice. The empty span is nums[0..-1].
 * A whole array[N] of T copies as { name, N }.
 *)


var file_nums: array[4] of integer = { 9, 8, 7, 6 }
var took: integer
const letters: array[4] of char = { 'w', 'x', 'y', 'z' }


function count_i(s: integer[]): integer
begin
	return countof(s)
end

function first_i(s: integer[]): integer
begin
	return s[0]
end

function count_c(s: char[]): integer
begin
	return countof(s)
end

function first_c(s: char[]): integer
begin
	return s[0]
end

function from_file(): integer[]
begin
	return file_nums
end

function from_formal(nums: array[4] of integer): integer[]
begin
	return nums
end

procedure take(text: char[])
begin
	took := countof(text)
end

begin
	var one: array[1] of integer = { 7 }
	var nums: array[4] of integer = { 9, 8, 7, 6 }
	var letter: array[1] of char = { 'A' }
	var word: array[4] of char = { 'a', 'b', 'c', 'd' }
	var s: integer[]
	var copied: integer[] = nums
	var text: char[]
	var text2: char[] = word
	var c: array[] of const char

	assert count_i(one) == 1
	assert first_i(one) == 7
	assert count_i(nums) == 4
	assert first_i(nums) == 9
	assert count_c(letter) == 1
	assert first_c(letter) == 'A'
	assert count_c(word) == 4
	assert first_c(word) == 'a'

	s := nums[0..countof(nums) - 1]
	assert countof(s) == 4
	assert s[0] == 9
	s := nums[0..-1]
	assert countof(s) == 0
	assert count_i(nums[0..-1]) == 0
	assert count_c(word[1..0]) == 0

	s := nums
	assert countof(s) == 4
	assert s[0] == 9
	s := (nums)
	assert countof(s) == 4
	assert s[0] == 9
	s := one
	assert countof(s) == 1
	assert s[0] == 7
	assert countof(copied) == 4
	assert copied[0] == 9

	text := word
	assert countof(text) == 4
	assert text[0] == 'a'
	assert countof(text2) == 4
	assert text2[0] == 'a'
	take(word)
	assert took == 4
	take(letter)
	assert took == 1

	s := from_file()
	assert countof(s) == 4
	assert s[0] == 9
	s := from_formal(nums)
	assert countof(s) == 4
	assert s[0] == 9
	c := letters
	assert countof(c) == 4
	assert c[0] == 'w'
end test_slice_array
