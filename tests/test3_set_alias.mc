program test3_set_alias()

type NodeKind = enum
	NODE_FOR
end

type NodeKindSet = set of NodeKind

type Row = array[4] of NodeKindSet

begin
end
