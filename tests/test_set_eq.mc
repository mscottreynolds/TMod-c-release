program test_set_eq()

type NodeKind = enum
	NODE_FOR,
	NODE_WHILE
end

type Hue = NodeKind
type NodeKindSet = set of NodeKind

const LOOP_KINDS: NodeKindSet = { NODE_FOR, NODE_WHILE }
const EMPTY: NodeKindSet = {}

function pick(): NodeKindSet
begin
	return LOOP_KINDS
end pick

procedure take(s: NodeKindSet)
begin
	assert s == LOOP_KINDS
end take

begin
	var s: NodeKindSet = LOOP_KINDS
	var t: set of NodeKind
	var h: set of Hue

	assert LOOP_KINDS == { NODE_FOR, NODE_WHILE }
	assert { NODE_FOR, NODE_WHILE } == LOOP_KINDS
	assert LOOP_KINDS != {}
	assert EMPTY == {}
	assert LOOP_KINDS != { NODE_FOR }
	s := { NODE_WHILE }
	assert s == { NODE_WHILE }
	s := LOOP_KINDS
	t := s
	h := t
	assert t == s
	assert h == LOOP_KINDS
	take(LOOP_KINDS)
	take({ NODE_FOR, NODE_WHILE })
	assert pick() == LOOP_KINDS
end test_set_eq
