program test_slice_range()

function take(): array[] of const char
begin
	return "hello"[0..4]
end

function span(): array[] of char
begin
	var buf: array[4] of char
	return buf[1..2]
end

begin
	var buf: array[4] of char
	var s: array[] of char
	var c: array[] of const char

	s := buf[0..3]
	assert countof(s) == 4
	assert s[] <> nil
	s := buf[2..1]
	assert countof(s) == 0
	s := span()
	assert countof(s) == 2
	c := take()
	assert countof(c) == 5
	assert c[] <> nil
end
