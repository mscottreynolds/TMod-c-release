program test_slice_call()

type Buf = array[] of char

function show(s: char[]): integer
begin
	return countof(s)
end

function wrap(buf: char[]): array[] of char
begin
	return buf
end

function pick(): array[] of char
begin
	var s: array[] of char
	return s
end

function pass(buf: char[]): integer
begin
	var s: array[] of char

	s := buf
	return show(s)
end

begin
	var s: array[] of char
	var buf: array[4] of char
	var t: array[] of char
	var b: Buf

	assert show(s) == 0
	assert show((s)) == 0
	assert show(buf) == 4
	t := wrap(buf)
	assert countof(t) == 4
	assert t[] <> nil
	assert show(t) == 4
	b := t
	assert show(b) == 4
	assert pass(buf) == 4
	assert show(pick()) == 0
	assert show((pick())) == 0
end
