program test3_slice_call()

function pick(): array[] of integer
begin
	var s: array[] of integer
	return s
end

function show(s: char[]): integer
begin
	return countof(s)
end

begin
	var n: integer

	n := show(pick())
end
