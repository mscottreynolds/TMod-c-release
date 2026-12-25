program test3_slice_tail()

function nchars(s: const char[]): integer
begin
	return countof(s)
end

begin
	var text: string = "hello"

	nchars(text[0..])
end

