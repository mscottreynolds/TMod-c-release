program test3_set_mix()

type NodeKind = enum
	NODE_FOR
end

type Color = enum
	Red
end

type NodeKindSet = set of NodeKind
type ColorSet = set of Color

begin
	var s: NodeKindSet
	var c: ColorSet

	s := c
end
