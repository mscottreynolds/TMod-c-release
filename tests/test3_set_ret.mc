program test3_set_ret()

type NodeKind = enum
	NODE_FOR
end

type Color = enum
	Red
end

type NodeKindSet = set of NodeKind
type ColorSet = set of Color

function bad(): NodeKindSet
begin
	var c: ColorSet
	return c
end bad

begin
end
