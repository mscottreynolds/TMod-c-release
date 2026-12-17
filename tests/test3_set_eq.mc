program test3_set_eq()

type NodeKind = enum
	NODE_FOR
end

type NodeKindSet = set of NodeKind

const LOOP: NodeKindSet = { NODE_FOR }

begin
	assert LOOP == 1
end
