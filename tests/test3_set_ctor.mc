program test3_set_ctor()

type NodeKind = enum
	NODE_FOR
end

type NodeKindSet = set of NodeKind

const BAD: NodeKindSet = { 1 }

begin
end
