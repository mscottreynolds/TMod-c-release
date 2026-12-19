module infixpt()

export type Point = struct
	x: integer
end

export infix function Point::add(self: Point, other: Point): integer
begin
	return self.x + other.x
end

export function Point::mix(self: Point, other: Point): integer
begin
	return self.x
end

begin
end infixpt
