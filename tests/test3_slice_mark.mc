program test3_slice_mark()

function bad(): array[] of char
begin
	var buf: array[4] of char
	var s: array[] of char

	s := buf[0..3]
	return s
end

begin
end
