program test_slice_field()

type Row = struct
	n: integer
	buf: array[] of char
end

function show(s: char[]): integer
begin
	return countof(s)
end

function pick(r: Row): array[] of char
begin
	return r.buf
end

procedure load(p: ^Row, buf: char[])
begin
	p^.buf := buf
end

begin
	var raw: array[4] of char
	var r: Row
	var s: array[] of char

	raw[0] := 'a'
	raw[1] := 'b'
	raw[2] := 'c'
	raw[3] := 0
	r.buf := raw[0..2]
	assert countof(r.buf) == 3
	assert r.buf[0] == 'a'
	assert (r.buf)[0] == 'a'
	r.buf[0] := 'Z'
	assert raw[0] == 'Z'
	assert r.buf[] == @raw[0]
	s := r.buf
	assert countof(s) == 3
	assert s[0] == 'Z'
	assert show(r.buf) == 3
	assert show((r.buf)) == 3
	assert show(pick(r)) == 3
	load(@r, raw)
	assert countof(r.buf) == 4
	assert r.buf[1] == 'b'
end
