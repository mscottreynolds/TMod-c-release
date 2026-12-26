program test2_unread_param()

(**
 * Without --unused-parameter this file is silent.
 * With the flag, quiet and written are never read.
 * used, flagged, and fp are read.
 *)

import printf from "stdio.h"

type THandler = procedure (n: integer)

procedure check(used: integer, quiet: integer, flagged: integer)
begin
	assert flagged > 0, "flagged"
	printf("%d\n", used)
end

procedure write_only(written: integer)
begin
	written := 1
end

procedure take(fp: THandler)
begin
	fp(1)
end

begin
end
