program test3_slice_keep()

var held: array[] of char

procedure keep(s: char[]) 
begin
	held := s
end

procedure bad()
begin
	var buf: array[4] of char

	keep(buf)
end

begin
end
