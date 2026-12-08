program test3_range_const()

function take(s: char[]): integer
begin
	return countof(s)
end

begin
	take("hi"[0..1])
end
