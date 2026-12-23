program test3_slice_sub()

(**
 * A slice of const elements does not match array[] of char.
 *)

function bad(): array[] of char
begin
	var c: array[] of const char

	return c[0..1]
end

begin
end
