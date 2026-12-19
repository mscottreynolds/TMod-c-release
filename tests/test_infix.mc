program test_infix()

type Point = struct
	x: integer
end

infix function Point::add(self: Point, other: Point): integer
begin
	return self.x + other.x
end

function Point::get(self: Point): integer
begin
	return self.x
end

begin
	var p: Point
	var q: Point

	p.x := 1
	q.x := 3
	assert (p add q) == 4
	assert p.add(q) == 4
	assert p.get() == 1
end test_infix
