program test3_set_in()

type NodeKind == enum
	NODE_FOR
end

type NodeKindSet = set of NodeKind

begin
	var s: NodeKindSet = { NODE_FOR }

	assert 1 in s
end
