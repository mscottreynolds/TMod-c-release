module tmodc.lib.Out(): TOut

(*
 * Test of a simple wrapper around stdio.
 *)

import FILE, stdout,
	from "stdio.h"


export type TOutput = struct
	outStream: ^FILE
end


export function TIO::TIO(stdin: ^FILE, stdout: ^FILE, stderr: ^FILE): TIO
begin
	var io: TIO
	io.stdin := stdin
	io.stdout := stdout
	io.stderr := stderr

	return io
end TIO::TIO


export procedure TIO::print(ref self: TIO, fmt: const ^char, ...)
begin
    var ap: va_list

	va_start(ap, fmt)
	vfprintf(self.stdout, fmt, ap)
	va_end(ap)
end TIO::printf


export procedure TIO::fprint(ref self: TIO, out: ^FILE, fmt: const ^char, ...)
begin
	require @self <> nil

    var ap: va_list

	va_start(ap, fmt)
	vfprintf(out, fmt, ap)
	va_end(ap)
end TIO::fprintf


export procedure TIO::error(ref self: TIO, fmt: const ^char, ...)
begin
    var ap: va_list

	va_start(ap, fmt)
	vfprintf(self.stderr, fmt, ap)
	va_end(ap)
end TIO::errorf


export function TIO::write_str(ref self: TIO, str: string): integer
begin
	return fprintf(self.stdout, "%s", str)
end

export function TIO::write_char(ref self: TIO, ch: char): integer
begin
	return fprintf(self.stdout, "%c", ch)
end

export function TIO::write_integer(ref self: TIO, i: integer): integer
begin
	return fprintf(self.stdout, "%d", i)
end

export function TIO::write_carddinal(ref self: TIO, u: cardinal): integer
begin
	return fprintf(self.stdout, "%u", u)
end

export function TIO::write_real(ref self: TIO, r: real): integer
begin
	return fprintf(self.stdout, "%g", r)
end

export function TIO::write_bool(ref self: TIO, b: bool): integer
begin
	return fprintf(self.stdout, "%s", (b ? "true" : "false"))
end


export function TIO::write_string(var dest: char[], str: char[]): integer
begin
	return snprintf(dest, countof(dest), "%.*s", countof(str), str)
end
	

export function TCardinal::write(ref self: TCardinal, out: ^FILE): integer
begin
    return fprintf(out, "%s", @self.str[0])
end


begin
	return TOutput(stdout)
end IO
