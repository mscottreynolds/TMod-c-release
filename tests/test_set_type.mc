program test_set_type()

type NodeKind = enum
	NODE_FOR,
	NODE_WHILE
end

type NodeKindSet = set of NodeKind

begin
	var s: NodeKindSet
	var t: set of NodeKind
	var c: const set of NodeKind

	assert sizeof(s) == 8
	assert sizeof(t) == 8
	assert sizeof(c) == 8
end
