program test3_set_call()

type NodeKind = enum
	NODE_FOR
end

type Color = enum
	Red
end

type NodeKindSet = set of NodeKind
type ColorSet = set of Color

procedure take(s: NodeKindSet)
begin
end take

begin
	var c: ColorSet

	take(c)
end
