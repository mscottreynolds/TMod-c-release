program test3_infix_ptr()

type Point = struct
	x: integer
end

infix function Point::add(self: ^Point, n: Point): integer
begin
	return 0
end

begin
end test3_infix_ptr
