program test3_infix()

type Point = struct
	x: integer
end

function Point::add(self: Point, other: Point): integer
begin
	return self.x + other.x
end

begin
	var p: Point
	var q: Point

	p.x := 1
	q.x := 2
	assert (p add q) == 3
end test3_infix
