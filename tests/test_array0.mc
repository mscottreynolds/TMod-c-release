program test_array0()

export type Z = array[0] of char
export type S = char[]

const N = 0

function show_open(s: array of char): integer
begin
	return countof(s)
end

begin
	var buf: array[4] of char

	assert countof(array[0] of char) == 0
	assert countof(array[N] of char) == 0
	assert countof(char[0]) == 0
	assert show_open(buf) == 4
end
