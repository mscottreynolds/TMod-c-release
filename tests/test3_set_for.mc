program test3_set_for()

type NodeKind = enum
	NODE_FOR
end

type NodeKindSet = set of NodeKind

begin
	var s: NodeKindSet

	for k in s do
	end
end
