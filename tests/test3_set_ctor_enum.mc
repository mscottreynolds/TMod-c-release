program test3_set_ctor_enum()

type NodeKind = enum
	NODE_FOR
end

type Color = enum
	Red
end

type NodeKindSet = set of NodeKind

const BAD: NodeKindSet = { Red }

begin
end
