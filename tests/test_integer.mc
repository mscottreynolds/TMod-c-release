program type_integer()

import printf from System

type Point = struct
	x: integer
	y: integer
end

procedure integer::print(self: integer)
begin
	printf("%d", self)
end

infix function integer::nand(self: integer, n: integer): integer
begin
	return ~(self & n)
end

infix function Point::add(self: Point, n: Point): Point
begin
	var p: Point = self
	p.x := p.x + n.x
	p.y := p.y + n.y
	return p
end

procedure Point::print(self: Point)
begin
	printf("{%d, %d}", self.x, self.y)
end

begin
	var i: integer = 42

	printf("i = ")
	i.print()
	printf("\n")

	printf("5 nand 3 = %d\n", 5 nand 3)
	// 5 nand 3

	let p: Point = { 1, 2 }
	let q: Point = { 3, 4 }

	printf("p = ")
	p.print()
	printf("\nq = ")
	q.print()
	printf("\n")
	printf("p + q = ")

	let r: Point = p add q
	// r := p add q
	r.print()
	printf("\n")

end
