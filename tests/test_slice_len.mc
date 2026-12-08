program test_slice_len()

function show(s: char[]): integer
begin
	var p: ^char

	p := s[]
	return countof(s)
end

(*
test procedure test_show()
begin
end
*)	

begin
	var s: array[] of char
	var buf: array[4] of char
	var p: ^char

	assert countof(s) == 0
	p := s[]
	assert p == nil
	assert show(buf) == 4
end
