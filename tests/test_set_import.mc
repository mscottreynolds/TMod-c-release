program test_set_import()

import NodeKind, NODE_FOR, NODE_WHILE, NODE_EXIT, NodeKindSet, LOOP_KINDS, SetBox from "fixtures/setkind.mh"

const MINE: NodeKindSet = { NODE_FOR, NODE_WHILE }

begin
	var k: NodeKind = NODE_FOR
	var s: NodeKindSet = LOOP_KINDS
	var b: SetBox

	assert sizeof(s) == 8
	assert MINE == LOOP_KINDS
	assert NODE_FOR IN LOOP_KINDS
	assert not (NODE_EXIT IN LOOP_KINDS)
	assert k IN LOOP_KINDS
	assert k IN s
	assert s == LOOP_KINDS
	assert s != {}
	s := {}
	assert s == {}
	assert not (k IN s)
	s := s + LOOP_KINDS
	assert s == LOOP_KINDS
	s := LOOP_KINDS * LOOP_KINDS
	assert s == LOOP_KINDS
	s := LOOP_KINDS - LOOP_KINDS
	assert s == {}
	b.kinds := LOOP_KINDS
	assert b.kinds == LOOP_KINDS
	assert k IN b.kinds
	s := { NODE_FOR }
	assert s == { NODE_FOR }
	assert NODE_FOR IN s
end
