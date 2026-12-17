program test3_set_rel()

type NodeKind = enum
	NODE_FOR
end

type NodeKindSet = set of NodeKind

begin
	var s: NodeKindSet = { NODE_FOR }

	assert s < s
end
