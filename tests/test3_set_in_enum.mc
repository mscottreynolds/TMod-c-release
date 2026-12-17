program test3_set_in_enum()

type NodeKind = enum
	NODE_FOR
end

type Color = enum
	Red
end

type NodeKindSet = set of NodeKind

begin
	var s: NodeKindSet = { NODE_FOR }

	assert Red IN s
end
