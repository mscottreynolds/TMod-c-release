program test2_array0()

(**
 * array[0] passes count 0. -a only. A local array[0] is not in a test_* program.
 *)

procedure take(s: char[])
begin
end

procedure take_i(s: integer[])
begin
end

begin
	var z: array[0] of char
	var n: array[0] of integer
	var s: char[]
	var si: integer[]

	take(z)
	take_i(n)
	s := z
	si := n
end test2_array0
