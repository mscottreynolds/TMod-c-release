program test3_infix_import()

import Point, Point::mix from "fixtures/infixpt.mh"

begin
	var p: Point
	var q: Point

	p.x := 1
	q.x := 3
	assert (p mix q) == 1
end test3_infix_import
