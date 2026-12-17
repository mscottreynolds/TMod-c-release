program test3_set_import()

import NodeKind, NodeKindSet, NODE_FOR from "fixtures/setkind.mh"

type Color = enum
	Red
end

const BAD: NodeKindSet = { Red }

begin
end
