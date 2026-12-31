program test_tmodc()

import size_t from "stddef.h"
import fprintf, stdout, from "stdio.h"
import strlen from "string.h"
import INTEGER_MAX, INTEGER_MIN, CARDINAL_MAX from tmodc.tmodc

(**
 * Basic string type.
 *)
type TString = struct
    value: const ^char
    length: size_t
end


function cstring(s: TString): const ^char
begin
    return s.value
end


function length(s: TString): size_t
begin
    return s.length
end

function TSTRING(s: const ^char): TString
begin
    var r: TString

    r.value := s
    r.length := strlen(s)
    return r
end

type ulong = unsigned long

begin
    var str: TString = TSTRING("Hello world")

    fprintf(stdout, "%s:%zu\n", str.value, str.length)
    fprintf(stdout, "%s:%zu\n", cstring(str), length(str))
    fprintf(stdout, "INTEGER_MAX: %d\n", INTEGER_MAX)
    fprintf(stdout, "INTEGER_MIN: %d\n", INTEGER_MIN)
    fprintf(stdout, "CARDINAL_MAX: %u\n", CARDINAL_MAX)
    fprintf(stdout, "sizeof(integer): %d\n", sizeof(integer))
    fprintf(stdout, "sizeof(cardinal): %d\n", sizeof(cardinal))
    fprintf(stdout, "sizeof(size_t): %d\n", sizeof(size_t))
    fprintf(stdout, "sizeof(long): %d\n", sizeof(long))
    fprintf(stdout, "sizeof(unsigned long): %d\n", sizeof(ulong))
end
