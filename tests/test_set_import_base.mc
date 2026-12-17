program test_set_import_base()

import NodeKind, NODE_FOR, NODE_WHILE, NODE_EXIT, LOOP_KINDS from "fixtures/setkind.mh"

type Local = set of NodeKind

const ALL: Local = { NODE_FOR, NODE_WHILE }

begin
	var s: Local = { NODE_EXIT }

	assert sizeof(s) == 8
	assert ALL == LOOP_KINDS
	assert NODE_EXIT IN s
	assert not (NODE_FOR IN s)
end
