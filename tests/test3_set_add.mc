program test3_set_add()

type NodeKind = enum
	NODE_FOR
end

type NodeKindSet = set of NodeKind

begin
	var s: NodeKindSet

	s += s
end
