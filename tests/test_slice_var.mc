program test_slice_var()

begin
	var s: array[] of char
	var w: array of integer
	var table: array of integer = { 1, 2, 3 }

	assert sizeof(s) >= sizeof(^char)
	assert sizeof(w) >= sizeof(^integer)
	assert sizeof(table) == 3 * sizeof(integer)
end
