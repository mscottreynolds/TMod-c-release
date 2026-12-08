program test_slice_index()

function at(buf: char[]): char
begin
	return buf[0]
end

function take(): array[] of const char
begin
	return "hello"[0..4]
end

begin
	var buf: array[4] of char
	var s: array[] of char
	var c: array[] of const char
	var i: integer
	var p: ^char

	buf[0] := 'Q'
	buf[1] := 'a'
	s := buf[0..3]
	assert s[0] == 'Q'
	assert (s)[0] == 'Q'
	i := 1
	s[i] := 'Z'
	assert buf[1] == 'Z'
	assert s[1] == 'Z'
	p := @s[0]
	assert p == s[]
	assert at(buf) == 'Q'
	c := take()
	assert c[0] == 'h'
	assert c[4] == 'o'
end
