program test3_slice_dinit()

function bad(): array[] of char
begin
	var buf: array[4] of char
	var s: array[] of char = buf

	return s
end

begin
end
