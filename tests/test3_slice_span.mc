program test3_slice_span()

function span(): array[] of char
begin
	var buf: array[4] of char

	return buf[1..2]
end

begin
end

