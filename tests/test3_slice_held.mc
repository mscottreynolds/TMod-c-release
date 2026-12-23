program test3_slice_held()

var held: array[] of char

procedure bad()
begin
	var buf: array[4] of char

	held := buf
end

begin
end
