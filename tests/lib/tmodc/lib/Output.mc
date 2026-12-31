module tmodc.lib.Output()

(**
 * Simple output routines for TOutput.
 *)

import printf from System

import FILE, stdout, EOF, fwrite, feof, ferror, 
	from "stdio.h"

import strlen from "string.h"

(**
 * Basic output type
 *)
export type TOutput = struct
	outStream: ^FILE
end


(**
 * Constructor for TOutput. 
 * fp: ^FILE = output stream to use.
 * Returns new TOutput
 *)
export function TOutput::TOutput(fp: ^FILE): TOutput
begin
	var o: TOutput

	o.outStream := fp
	return o
end TOutput::TOutput


(**
 * Write a char to output stream.
 * Return true if successful.
 *)
export function TOutput::writeCh(ref self: TOutput, ch: char): bool
begin
	return self.outStream <> nil and fwrite(@ch, 1, 1, self.outStream) > 0
end TOutput::writeCh


(**
 * Write countof(str) characters pointed to by slice str.
 * Returns the number of character written.
 *)
export function TOutput::writeStr(ref self: TOutput, str: array[] of const char): integer
begin
	var nwrite: integer = 0
	if self.outStream <> nil then
		nwrite := fwrite(str[], 1, countof(str), self.outStream) as integer
	end
	return nwrite
end TOutput::writeStr
	

(**
 * Return true if stream is EOF or stream is nil
 *)
export function TOutput::EOF(ref self: TOutput): bool
begin
	if self.outStream <> nil then
		return feof(self.outStream) <> 0
	end
	return true
end	 TOutput::EOF


(**
 * Return true if stream is in error state or stream is nil.
 *)
export function TOutput::error(ref self: TOutput): bool
begin
	if self.outStream <> nil then
		return ferror(self.outStream) <> 0
	end
	return true
end TOutput::error


(**
 * Just write \n to output stream.
 *)
export procedure TOutput::writeLn(ref self: TOutput)
begin
	(self.writeCh('\n'))
end


begin
	// var sl: array[] of const char

	// let out = TOutput(stdout)
	// let s: string = "Hello\n"

	// (out.writeStr(s[0..4]))
	// out.writeLn()
	// printf("strlen(s)=%d\n", strlen(s))

	// sl := s[0..<strlen(s)]
	// let l: integer = countof(sl)
	// printf("countof(s)=%d\n", l)
	// (out.writeStr(sl))
	// // out.writeLn()
end Output
