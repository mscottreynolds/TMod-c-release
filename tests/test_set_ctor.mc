program test_set_ctor()

type NodeKind = enum
	NODE_FOR,
	NODE_WHILE,
	NODE_EXIT = 4
end

type Hue = NodeKind

type NodeKindSet = set of NodeKind

const LOOP_KINDS: NodeKindSet = { NODE_FOR, NODE_WHILE }
const EMPTY: NodeKindSet = {}
const REPEAT_: NodeKindSet = { NODE_FOR, NODE_FOR }
const PAREN: NodeKindSet = ({ (NODE_WHILE)})
const BARE: set of NodeKind = { NODE_EXIT }
const ALIAS: set of Hue = { NODE_FOR }
var locked: const set of NodeKind = { NODE_FOR, NODE_EXIT }

function pick(): NodeKindSet
begin
	return { NODE_FOR, NODE_WHILE }
end pick

procedure check_local()
begin
	const k: NodeKindSet = { NODE_FOR, NODE_EXIT }
	var s: NodeKindSet = { (NODE_WHILE) }

	assert CAST(cardinal 64, k) == CAST(cardinal 64, 17)
	assert CAST(cardinal 64, s) == CAST(cardinal 64, 2)
	s := {}
	assert CAST(cardinal 64, s) == CAST(cardinal 64, 0)
	s := { NODE_FOR }
	assert CAST(cardinal 64, s) == CAST(cardinal 64, 1)
	s := ({ NODE_FOR, NODE_WHILE })
	assert CAST(cardinal 64, s) == CAST(cardinal 64, 3)
end check_local

begin
	var t: NodeKindSet = { NODE_EXIT }

	check_local()
	assert CAST(cardinal 64, LOOP_KINDS) == CAST(cardinal 64, 3)
	assert CAST(cardinal 64, EMPTY) == CAST(cardinal 64, 0)
	assert CAST(cardinal 64, REPEAT_) == CAST(cardinal 64, 1)
	assert CAST(cardinal 64, PAREN) == CAST(cardinal 64, 2)
	assert CAST(cardinal 64, BARE) == CAST(cardinal 64, 16)
	assert CAST(cardinal 64, ALIAS) == CAST(cardinal 64, 1)
	assert CAST(cardinal 64, locked) == CAST(cardinal 64, 17)
	assert CAST(cardinal 64, pick()) == CAST(cardinal 64, 3)
	assert CAST(cardinal 64, t) == CAST(cardinal 64, 16)
	t := {}
	assert CAST(cardinal 64, t) == CAST(cardinal 64, 0)
end teset_set_ctor
