program test3_caret_arg()

type Point = struct
	x: integer
end

function Point::add(self: ^Point, n: integer): integer
begin
	return self.x + n
end Point::add

begin
	var q: Point
	q.x := 1
	Point::add(q, 1)
end test3_caret_arg
