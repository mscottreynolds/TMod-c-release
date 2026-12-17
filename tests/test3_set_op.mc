program test3_set_op()

type NodeKind = enum
	NODE_FOR
end

type NodeKindSet = set of NodeKind

begin
	var s: NodeKindSet = { NODE_FOR }

	s := s | s
end
