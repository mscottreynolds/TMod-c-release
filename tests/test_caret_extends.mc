program test_caret_extends()

import printf from "stdio.h"

type Parent = struct
	x: integer
end

type Child = struct extends Parent
	y: integer
end

type Grand = struct extends Child
	z: integer
end

function Parent::show(self: ^Parent): integer
begin
	return self.x
end Parent::show

function Parent::read(ref self: ^Parent): integer
begin
	return self.x
end Parent::read

begin
	var c: Child
	var pc: ^Child
	var g: Grand
	var pg: ^Grand
	var n: integer

	c.x := 4
	c.y := 9
	pc := @c
	n := pc.show()
	assert n == 4
	n := c.show()
	assert n == 4
	n := Parent::show(pc)
	assert n == 4
	n := Parent::show(c)
	assert n == 4
	n := pc.read()
	assert n == 4
	g.x := 6
	pg := @g
	n := pg.show()
	assert n == 6
	n := g.show()
	assert n == 6
	printf("caret extends ok\n")
end test_caret_extends
