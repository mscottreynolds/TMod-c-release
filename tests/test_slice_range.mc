program test_slice_range()

import printf from "stdio.h"

function take(): array[] of const char
begin
	return "hello"[0..5]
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
	var d: cardinal 64

	s := buf[0..3]
	assert countof(s) == 4
	assert s[] <> nil
	s := buf[2..1]
	assert countof(s) == 0

	s := span()
	assert countof(s) == 2
	printf("s.ptr=%zu, s.length=%d\n", s.ptr, s.length)
	printf("s[]=%s\n", s[])
	s[0] := '1'
	printf("s=%s\n", s)

	c := take()
	assert countof(c) == 6
	assert c[] <> nil
	/*
	printf("c=%s\n", c)
	printf("c[]=%zu, c=%zu, @c=%zu\n", c[], c, @c)
	printf("sizeof(c) = %d, sizeof(c.ptr)=%d\n", sizeof(c), sizeof(c.ptr))
	printf("c.length=%d, @c.length=%d\n", c.length, (@c.length)^)
	printf("1=%zu, 2=%zu, 3=%zu\n", @c, @c.ptr, @c.length)
	printf("a=%zu, b=%zu, c=%zu, d=%zu, e=%zu, f=%zu, g=%zu\n", c.ptr, c.ptr+8, c[], c[]+8, @c, @c.ptr, @c.length)
	d := cast(cardinal 64, @c.ptr) + 8
	printf("a=%s, b=%s, 1=%d, 2=%d, 3=%d\n", c.ptr, (@c.ptr)^, c.length, (@c.length)^, (d as ^cardinal 64)^) 
	*/
end
