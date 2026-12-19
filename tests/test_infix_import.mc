program test_infix_import()

import Point, Point::add, Point::mix, from "fixtures/infixpt.mh"

begin
	var p: Point
	var q: Point

	p.x := 1
	q.x := 3
	assert (p add q) == 4
	assert p.add(q) == 4
	assert p.mix(q) == 1
end test_infix_import
