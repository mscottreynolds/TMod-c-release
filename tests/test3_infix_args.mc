program test3_infix_args()

type Point = struct
	x: integer
end

infix function Point:: add(self: Point, a: Point, b: Point): Point
begin
	return self
end

begin
end test3_infix_args
