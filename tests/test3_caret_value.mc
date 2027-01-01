program test3_caret_value()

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
	q.add(1)
end test3_caret_value
