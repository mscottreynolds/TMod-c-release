program test3_slice_fconst()

type Hold = struct
	s: const array[] of char
end

begin
	var h: Hold
	var t: array[] of char

	h.s := t
end
