program test_slice_const()

import printf from "stdio.h"

function freeze(buf: array[4] of char): array[] of char
begin
	return buf[0..3]		// C actually drops 'const' on a return type of `const array[] of char`.
							// and will warn about it.
end

begin
	var buf: array[4] of char
	var s: array[] of char
	var c: array[] of const char

	buf[0] := 'Q'
	s := buf[0..3]
	s[0] := 'Z'
	assert buf[0] == 'Z'
	s := freeze(buf)
	s[1] := 'A'
	assert countof(s) == 4
	assert s[0] == 'Z'
	assert s[2] == '\0'
	printf("%.*s\n", countof(s), s[])
	c := "hi"[0..1]
	assert c[0] == 'h'
	assert countof(c) == 2
	printf("%.*s\n", countof(c), c[])
end
