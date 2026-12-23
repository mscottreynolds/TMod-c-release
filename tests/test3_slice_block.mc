program test3_slice_block()

procedure bad()
begin
	var s: array[] of char
	begin
		var buf: array[4] of char

		s := buf[0..3]
	end
end

begin
end
