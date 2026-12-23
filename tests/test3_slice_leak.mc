program test3_slice_leak()

function leaks(s: char[]): array[] of char
begin
	return s
end

function bad(): array[] of char
begin
	var buf: array[4] of char

	return leaks(buf[0..3])
end

begin
end
