module mt_skil()

export const LIM = 4
export const OTHER = Foreign.LIM

export type Point = struct
	x: integer
end

export procedure Point::show(self: Point)
begin
end

export function Point::id(self: ^Point): integer
begin
	return 0
end

begin
end
