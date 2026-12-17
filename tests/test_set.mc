program test_set()

type NodeKind = enum
	NODE_FOR,
	NODE_WHILE,
	NODE_EXIT = 4
end

type NodeKindSet = set of NodeKind

const LOOP_: NodeKindSet = { NODE_FOR, NODE_WHILE }

begin
	var s: NodeKindSet = {}
	var k: NodeKind = NODE_FOR
	var n: integer = 1 + 2

	assert NODE_FOR IN LOOP_
	assert k IN LOOP_
	assert not (NODE_EXIT IN LOOP_)
	k := NODE_WHILE
	assert k IN LOOP_
	k := NODE_EXIT
	assert not (k IN LOOP_)

	s := s + { NODE_FOR }
	assert s == { NODE_FOR }
	s := s + { NODE_WHILE }
	assert s == LOOP_
	s := LOOP_ - { NODE_FOR }
	assert s == { NODE_WHILE }
	s := LOOP_ * { NODE_FOR, NODE_WHILE }
	assert s == LOOP_
	s := (LOOP_ - LOOP_)
	assert s == {}
	s := {} + { NODE_FOR, NODE_WHILE }
	assert s == LOOP_
	assert n == 3
end test_set
