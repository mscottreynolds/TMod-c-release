program test2_unread.local()

(**
 * Semantic warn_unread_locals names quiet, forgotten, LIMIT, and skipped.
 * used, held, flagged, j, i, and n are read.
 *)

import printf from "stdio.h"

procedure check()
begin
	var used: integer = 1
	var quiet: integer = 2
	var forgotten: integer
	var skipped: integer = 0
	var flagged: integer = 1
	var n: integer = 0
	var j: integer = 0
	let held: integer = used
	const LIMIT = 4

	quiet := 3
	(skipped) := 1
	assert flagged > 0, "flagged"
	for j := 1 to 2 do
		n := n
	end
	for i = 1 to 3 do
		n := n + 1
	end
	printf("%d %d %d\n", used, held, n)
end

begin
	check()
end

