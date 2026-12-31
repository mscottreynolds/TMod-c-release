module tmodc.lib.Input()

(*
 * Simple input routines for a TInput struct.
 *)


import FILE, stdout, EOF, fwrite, feof, ferror,
	from "stdio.h"


export type TInput = struct
	inStream: ^FILE
end


(**
 * Constructor for TInput.
 * @param fp: ^FILE = file input stream for this TInput.
 * @returns new TInput.
 *)
export function TInput::TInput(fp: ^FILE): TInput
begin
	var i: TInput

	i.inStream := fp
	return i
end TInput::TInput


(**
 * Read a char as integer from the input stream.
 * Return true if successful.
 *)
export function TInput::readCh(ref self: TInput, var ch: char): bool
begin
	return self.inStream <> nil and fread(@ch, 1, 1, self.inStream) > 0
end TInput::readCh


(**
 * Read in at most one countof(str) characters from TInput stream into slice dest.
 * Stops reading after EOF or error. 
 * @param dest: array[] of char = slice to store read characters.
 * @returns count of characters read. 0 if EOF or error.
 *)
export function TInput::readStr(ref self: TInput, str: array[] of char): integer
begin
	var nread: integer = 0
	if self.inStream <> nil then
		nread := fread(str[], 1, countof(str) , self.inStream) as integer
	end
	return nread
end TInput::readStr


(**
 * Return true if stream is EOF or input stream is nil.
 *)
export function TInput::EOF(ref self: TInput): bool
begin
	if self.inStream <> nil then
		return feof(self.inStream) <> 0
	end
	return true
end	 TInput::EOF


(**
 * Return true if stream is in error state or stream is nil.
 *)
export function TInput::error(ref self: TInput): bool
begin
	if self.inStream <> nil then
		return ferror(self.inStream) <> 0
	end
	return true
end


begin
	// let input: TInput = TInput(stdin)
	// var c: char
	// var str: array[32] of char

	// printf("Press enter to continue...\n")
	// if input.readCh(c) then
	// 	printf("Success! %c\n", c)
	// else
	// 	printf("hmm...\n")
	// end

	// printf("Now enter a word.\n")
	// let nread = input.readStr(str[0..<5])
	// printf("You typed %d chars: %.*s\n", nread, nread, @str[0])

end Input
