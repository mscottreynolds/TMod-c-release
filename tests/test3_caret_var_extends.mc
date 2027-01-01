program test3_caret_var_extends()

type Parent = struct
	x: integer
end

type Child = struct extends Parent
	y: integer
end

procedure Parent::bump(var self: ^Parent)
begin
	self.x := self.x + 1
end Parent::bump

begin
	var c: Child
	var pc: ^Child
	pc := @c
	pc.bump()
end test3_caret_var_extends
