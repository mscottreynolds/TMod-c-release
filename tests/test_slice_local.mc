program test_slice_local()

(**
 * A returned slice may point at a file-scope array, a formal, or a string.
 * A local array may be copied into a local slice.
 *)

var file_word: array[4] of char = { 'a', 'b', 'c', 'd' }

function show(s: char[]): integer
begin
	return countof(s)
end

function from_file(): array[] of char
begin
	return file_word
end

function from_file_range(): array[] of char
begin
	return file_word[1..2]
end

function from_formal(buf: array[4] of char): array[] of char
begin
	return buf
end

function from_formal_range(buf: char[]): array[] of char
begin
	return buf[0..1]
end

function take(): array[] of const char
begin
	return "hello"[0..4]
end

function id(s: char[]): array[] of char
begin
	return s
end

function keep(): array[] of char
begin
	var s: array[] of char

	s := file_word
	return s
end

function reseat(): array[] of char
begin
	var buf: array[4] of char
	var s: array[] of char

	s := buf
	s := file_word
	return s
end

function from_decl(): array[] of char
begin
	var s: array[] of char = file_word

	return s
end

begin
	var buf: array[4] of char = { 'a', 'b', 'c', 'd' }
	var s: array[] of char

	s := buf[0..3]
	assert countof(s) == 4
	assert s[0] == 'a'
	assert show(from_file()) == 4
	assert from_file_range()[0] == 'b'
	assert show(from_formal(file_word)) == 4
	assert show(from_formal_range(file_word)) == 2
	// assert show(take()) == 5
	assert show(keep()) == 4
	assert show(id(file_word)) == 4
	assert show(reseat()) == 4
	assert reseat()[0] == 'a'
	assert show(from_decl()) == 4
end
