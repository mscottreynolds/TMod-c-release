program test_slice_copy()

type Buf = array[] of char

export function pick(): Buf
begin
	var s: Buf
	return s
end

function pick_n(): array[] of integer
begin
	var s: array[] of integer
	var t: array[] of integer

	t := s
	return t
end

begin
	var a: Buf
	var b: array[] of char
	var n: array[] of integer
	var m: array[] of integer

	a := b
	b := a
	b := pick()
	a := pick()
	n := pick_n()
	m := n
	assert countof(a) == 0
	assert countof(b) == 0
	assert countof(n) == 0
	assert countof(m) == 0
	assert a[] == nil
	assert n[] == nil
end
