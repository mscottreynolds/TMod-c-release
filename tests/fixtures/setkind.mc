module setkind()

export type NodeKind = enum
	NODE_FOR,
	NODE_WHILE,
	NODE_EXIT = 4
end

export type NodeKindSet = set of NodeKind

export const LOOP_KINDS: NodeKindSet = { NODE_FOR, NODE_WHILE }

export type SetBox = struct
	kinds: set of NodeKind
end

export procedure take(s: set of NodeKind)
begin
end

begin
end setkind
