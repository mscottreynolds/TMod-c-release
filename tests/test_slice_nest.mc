program test_slice_nest()

function take_rows(a: array[] of array[4] of char): array[] of array[4] of char
begin
	return a
end

function take_line(a: array[] of char): array[] of char
begin
	return a
end

function take_jagged(a: array[] of array[] of char): array[] of array[] of char
begin
	return a
end

function show_line(a: array[] of char): integer
begin
	return countof(a)
end

begin
	var raw: array[2] of array[4] of char
	var rows: array[] of array[4] of char
	var buf: array[4] of char
	var line: array[] of char
	var slot: array[1] of array[] of char
	var jagged: array[] of array[] of char

	raw[0][0] := 'Q'
	raw[0][1] := 'a'
	raw[1][0] := 'Z'
	rows := raw[0..1]
	assert countof(rows) == 2
	assert countof(rows[0]) == 4
	assert rows[0][0] == 'Q'
	assert rows[1][0] == 'Z'
	rows[1][0] := 'Y'
	assert raw[1][0] == 'Y'
	rows := take_rows(raw)
	assert rows[0][1] == 'a'

	buf[0] := 'Q'
	buf[1] := 'b'
	buf[2] := 'c'
	buf[3] := 0
	line := buf[0..3]
	slot[0] := line
	jagged := take_jagged(slot)
	assert countof(jagged) == 1
	assert countof(jagged[0]) == 4
	assert jagged[0][0] == 'Q'
	assert show_line(jagged[0]) == 4
	jagged[0][0] := 'Z'
	assert line[0] == 'Z'
end
