program test_caret_owner()

import printf from "stdio.h"

type Point = struct
	x: integer
end

type Holder = struct
	p: ^Point
end

function Point::add(self: ^Point, n: integer): integer
begin
	return self.x + n
end Point::add

function Point::read(const self: ^Point): integer
begin
	return self.x
end Point::read

procedure Point::bump(var self: ^Point)
begin
	self.x := self.x + 1
end Point::bump

infix function Point::mix(self: ^Point, n: integer): integer
begin
	return self.x + n
end Point::mix

begin
	var p: Point
	var pp: ^Point
	var h: Holder
	var hp: ^Holder
	var n: integer

	p.x := 3
	pp := @p
	n := pp.add(4)
	assert n == 7
	n := Point::add(pp, 5)
	assert n == 8
	n := Point::add(@p, 6)
	assert n == 9
	h.p := pp
	n := h.p.add(7)
	assert n == 10
	hp := @h
	n := hp.p.add(1)
	assert n == 4
	pp.bump()
	assert p.x == 4
	n := pp mix 8
	assert n == 12
	n := pp.read()
	assert n == 4
	printf("caret owner ok\n")
end test_caret_owner

