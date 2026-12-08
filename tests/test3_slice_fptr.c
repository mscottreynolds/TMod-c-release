program test3_slice_fptr()

type Row = struct
	buf: array[] of char
end

begin
	var r: Row
	var p: ^char

	r.buf[] := p
end
