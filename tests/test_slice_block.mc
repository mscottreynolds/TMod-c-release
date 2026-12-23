program test_slice_block()

import printf from System

(**
 * A slice copied inside one block may be used there.
 * A procedure that stores its formal may be called with a file-scope array.
 *)

var file_word: array[4] of char = { 'a', 'b', 'c', 'd' }
var held: array[] of char


function show(s: char[]): integer
begin
	return countof(s)
end

procedure keep(s: char[])
begin
	held := s
end

procedure same()
begin
	var buf: array[4] of char = { 'a', 'b', 'c', 'd' }
	var s: array[] of char

	s := buf
	assert show(s) == 4
	assert s[0] == 'a'
end

procedure inside()
begin
	begin
		var buf: array[4] of char = { 'a', 'b', 'c', 'd' }
		var s: array[] of char

		s := buf[0..3]
		assert show(s) == 4
		assert s[0] == 'a'
	end
end
begin
	keep(file_word)
	assert show(held) == 4
	assert held[0] == 'a'
	same()
	inside()
	printf("Success.\n")
end
