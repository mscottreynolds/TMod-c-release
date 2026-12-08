program test3_array_count()

extern var raw: array[*] of char

begin
	var n: integer
	n := countof(raw)
end
