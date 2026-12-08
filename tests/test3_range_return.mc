program test3_range_return()

function bad(buf: array[4] of char): integer
begin
	return buf[0..1]
end

begin
end
