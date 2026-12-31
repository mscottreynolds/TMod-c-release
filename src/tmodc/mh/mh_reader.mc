module tmodc.mh.mh_reader()

(**
 * mh_reader.mc - Parse modc-mh/1 export talbes for IMPORT ... FROM "*.mh".
 *)


import size_t, isalpha, isalnum, isdigit, malloc, exit, free, realloc, atoi, strtol,
	memcpy, strlen, memcmp, strrchr, strchr,
	FILE, fclose, fopen, fprintf, snprintf, fread, fseek, ftell,
	from System
import stderr, SEEK_END, SEEK_SET, 
	from "stdio.h"

import MH_KIND_PROCEDURE, MH_KIND_FUNCTION, MH_KIND_TYPE, MH_KIND_ENUM, 
	MH_KIND_VAR, MH_KIND_CONST, MhExportKind, MH_KIND_DEFINE,
	from tmodc.mh.mh_exportkind
import 
	SYM_KIND_PROC, SYM_KIND_FUNC, SYM_KIND_TYPE, SYM_KIND_VAR, SYM_KIND_CONST, 
	SYM_KIND_UNKNOWN, SymbolKind, SYM_KIND_IMPORT,
	from tmodc.node
import type_width_allowed 
	from tmodc.ttype


export type MhCompleteness = int
const MH_COMPLETENESS_COMPLETE:		MhCompleteness = 0
const MH_COMPLETENESS_INCOMPLETE:	MhCompleteness = 1
const MH_COMPLETENESS_OPAQUE:		MhCompleteness = 2


(**
 * Type-spec [const] [^] Name [width] [suffix]
 * | [const] [^] array suffix of type-spec
 * | [const] set of type-spec
 * name points into the .mh source. element is malloc'd when is_array or is_set.
 *)
export type MhTypeSpec = struct
	is_const: 		bool
	is_pointer: 	bool
	is_array:		bool
	is_slice: 		bool 			// [] . A written 0 is size 0 and false.
	is_incomplete: 	bool 			// [*]. No count.
	is_set: 		bool 			// set of Name. The element is that name.
	array_size:		size_t 			// 0 = slice or written 0. Meaningful when is_array.
	name:			^char
	name_len: 		size_t
	width: 			int
	element:		^MhTypeSpec
end


(**
 * One formal: [var|ref|const] type-spec
 *)
export type MhFormal = struct
	is_var:			bool
	is_ref: 		bool
	is_const: 		bool 		// formal mode CONST
	is_ellipsis: 	bool
	spec: 			MhTypeSpec
end


(** One field: name: type-spec, or an anonymous union ( ... ). *)
export type MhField = struct
	name: 			^char
	name_len:		size_t
	spec:			MhTypeSpec
	is_anon_union: 	bool
	fields: 		^MhField
	field_count:	size_t
end
export type pMhField = ^MhField

export type MhExport = struct
	kind: 			MhExportKind
	is_extern: 		bool
	completeness: 	MhCompleteness
	name:			^char
	name_len:		size_t

	// Type-bound method metadata (optional tail after completeness).
	is_method:			bool 		// true if instance|static Owner present
	is_instance:		bool 		// meaningful only if is_method
	is_infix: 			bool 		// export infix procedure|function
	method_owner:		^char 		// owner type name; nil if not a method
	method_owner_len:	size_t

	// Optional signature: ( formals ) [ : result ] (S2 writer / @format 1)
	has_signature:		bool
	formals: 			^MhFormal
	formal_count:		size_t
	has_result:			bool
	result: 			MhTypeSpec

	// Optional type layout: struct|union [extends Name] ( fields )
	is_struct:			bool
	is_union: 			bool
	extends_name: 		^char
	extends_name_len: 	size_t
	fields: 			^MhField
	field_count: 		size_t
	is_func_type:		bool 			// TYPE = FUNCTION ... ; with has_signature

	// Optional alias RHS: export type Name complete <type-spec>
	has_alias: 			bool
	alias_:				MhTypeSpec
	// export const Name complete <integer>.
	// A set const is "complete set of Name" in alias_, and has no integer.
	has_const_value: 	bool
	const_value: 		int
end


export type MhModule = struct
	module_name: 		^char
	module_name_len: 	size_t
	format_version:		int
	exports: 			^MhExport
	count:				size_t
	capacity:			size_t
	source:				^char 		(* owned file; names point here *)
	source_len:			size_t
end


export type pchar = ^char
export type pcchar = const ^char


function mh_ends_with(s: const ^char, length: size_t, suffix: const ^char): bool
begin
	var suffix_len: size_t = 0

	if s == nil or suffix == nil then
		return false
	end

	suffix_len := strlen(suffix)
	if length < suffix_len then
		return false
	end

	return memcmp(s + (length - suffix_len), suffix, suffix_len) == 0
end mh_ends_with


(**
 * Strip optional surrounding quotes from a string-literal token.
 *)
export function mh_strip_string_literal(const path: ^char, path_len: size_t, 		\
		inner: ^pcchar, inner_len: ^size_t): bool
begin
	if path == nil or inner == nil or inner_len == nil or path_len == 0 then
		return false
	end

	if path_len >= 2 and path[0] == '"' and path[path_len - 1] == '"' then
		inner^		:= path + 1
		inner_len^ 	:= path_len - 2
		return true
	end

	inner^		:= path
	inner_len^	:= path_len
	return true
end mh_strip_string_literal


function mh_import_source_is_quoted(path: const ^char, path_len: size_t): bool
begin
	return path <> nil and path_len >= 2 and path[0] == '"'
end mh_import_source_is_quoted


(**
 * Qualident (unquoted FROM) -> relative filesystem path with .mh suffix.
 e.g. fixtures.minimod -> fixtures/minimod.mh
 *)
function mh_qualident_to_mh_relpath(inner: pcchar, inner_len: size_t,		\
		out: ^char, out_cap: size_t): bool
begin
	var i: size_t = 0
	var j: size_t = 0

	if inner == nil or out == nil or out_cap == 0 or inner_len == 0 then
		return false
	end

	while i < inner_len do
		var c: char = inner[i]
		if c == '.' then
			c := '/'
		end
		if j + 4 >= out_cap then
			return false
		end
		out[j] := c
		j := j + 1
		i := i + 1
	end

	out[j] 		:= '.'
	out[j+1]	:= 'm'
	out[j+2]	:= 'h'
	out[j+3] 	:= '\0'
	return true
end mh_qualident_to_mh_relpath


export function mh_path_is_mh(const path: ^char, path_len: size_t): bool
begin
	var inner: pcchar = nil
	var inner_len: size_t = 0

	if not mh_strip_string_literal(path, path_len, @inner, @inner_len) then
		return false
	end

	if not mh_import_source_is_quoted(path, path_len) then
		return true
	end

	return mh_ends_with(inner, inner_len, ".mh")
end mh_path_is_mh


// export function mh_resolve_import_path(source_path: const ^char,
// 		package_path: const ^char, package_path_len: size_t,
// 		unit_name: const ^char, unit_name_len: size_t,
// 		from_path: const ^char, from_len: size_t,
// 		out: ^char, out_cap: size_t): bool forward

// function mh_include_from_mh(source_path: const ^char, resolved: const ^char,
// 		out: ^char, out_cap: size_t): bool forward

(**
 * Format the C #include path for a Mod-c import source (.mh symtab world).
 * Quoted "*.mh" -> the written path with .h.
 * Unquoted qualident -> the .h of the directory-form .mh.
 * source_path nil keeps the dot-to-slash spelling.
 *)
export function mh_format_h_include(source_path: const ^char,
		package_path: const ^char, package_path_len: size_t,
		unit_name: const ^char, unit_name_len: size_t,
		from_path: const ^char, from_len: size_t,
		out: ^char, out_cap: size_t): bool
begin
	var inner: pcchar = nil
	var inner_len: size_t = 0
	var i: size_t = 0
	var j: size_t = 0

	if from_path == nil or out == nil or out_cap == 0 then
		return false
	end

	if not mh_strip_string_literal(from_path, from_len, @inner, @inner_len) then
		return false
	end

	if mh_import_source_is_quoted(from_path, from_len) then
		if not mh_ends_with(inner, inner_len, ".mh") or inner_len < 4 then
			return false
		end
		if inner_len - 1 >= out_cap then
			return false;
		end
		memcpy(out, inner, inner_len -3)
		out[inner_len - 3] := '.'
		out[inner_len - 2] := 'h'
		out[inner_len - 1] := '\0'
		return true
	end

	if source_path <> nil and source_path[0] <> '\0' then
		var resolved: array[4096] of char

		if not mh_resolve_import_path(source_path, package_path, package_path_len,
				unit_name, unit_name_len, from_path, from_len,
				@resolved[0], sizeof(resolved)) then
			return false
		end
		return mh_include_from_mh(source_path, @resolved[0], out, out_cap)
	end

	while i < inner_len do
		var c: char = inner[i]
		if c == '.' then
			c := '/'
		end
		if j + 3 >= out_cap then
			return false
		end
		out[j] := c
		inc(j)
		inc(i)
	end

	if j + 3 >= out_cap then
		return false
	end
	out[j] 		:= '.'
	out[j+1] 	:= 'h'
	out[j+2] 	:= '\0'
	return true
end mh_format_h_include


function mh_strdup_n(s: const ^char, length: size_t): ^char
begin
	var copy: ^char = malloc(length + 1)
	if copy == nil then
		return nil
	end
	memcpy(copy, s, length)
	copy[length] := '\0'
	return copy
end mh_strdup_n


procedure mh_fatal(path: const ^char, line_no: size_t, msg: const ^char)
begin
	if path <> nil then
		fprintf(stderr, "ERROR: %s:%zu: %s\n", path, line_no, msg)
	else
		fprintf(stderr, "ERROR: %s\n", msg)
	end
	exit(1)
end mh_fatal


function mh_dirname_copy(path: const ^char): ^char
begin
	var slash: ^char = nil
	var length: size_t = 0

	if path == nil or path[0] == '\0' then
		return mh_strdup_n(".", 1)
	end

	slash := strrchr(path, '/')
	if slash == nil then
		return mh_strdup_n(".", 1)
	end

	if slash == path then
		return mh_strdup_n("/", 1)
	end

	length := (slash - path) as size_t
	return mh_strdup_n(path, length)
end mh_dirname_copy


(**
 * Directory prefix of a C-string path.
 * "tests/Foo.c" -> 5. "Foo.mc" -> 0. "/Foo.mc" -> 1.
 *)
function mh_dirname_len(path: const ^char): size_t
begin
	var slash: ^char = nil

	if path == nil or path[0] == '\0' then
		return 0
	end
	slash := strrchr(path, '/')
	if slash == nil then
		return 0
	end
	if slash == path then
		return 1
	end
	return (slash - path) as size_t
end mh_dirname_len


(**
 * Package root as a prefix of source_path. Length 0 means the current directory.
 * The directory that contains the file is matched to the package path
 * (tmodc/lib for module tmodc.lib.String). The filename is not part of the match.
 * The root is the directory above that package path.
 * Any other file uses the directory that contains it.
 *)
function mh_package_root_len(source_path: const ^char, 
		package_path: const ^char, package_path_len: size_t,
		unit_name: const ^char, unit_name_len: size_t,
		root_len: ^size_t): bool
begin
	var form: array[2048] of char
	var form_len: size_t = 0
	var dir_len: size_t = 0
	var i: size_t = 0
	var cut: size_t = 0

	if root_len == nil then
		return false
	end
	root_len^ := 0
	if source_path == nil or source_path[0] == '\0' then
		return true
	end
	dir_len := mh_dirname_len(source_path)
	if package_path_len == 0 or package_path == nil or
			unit_name == nil or unit_name_len == 0 then
		root_len^ := dir_len
		return true
	end
	if package_path_len + 1 > sizeof(form) then
		root_len^ := dir_len
		return true
	end

	i := 0
	while i < package_path_len do
		var c: char = package_path[i]
		if c == '.' then
			c := '/'
		end
		form[i] := c
		inc(i)
	end
	form_len := package_path_len
	form[form_len] := '\0'

	if dir_len == form_len and memcmp(source_path, @form[0], form_len) == 0 then
		root_len^ := 0
		return true
	end
	if dir_len > form_len and
			source_path[dir_len - form_len - 1] == '/' and
			memcmp(source_path + (dir_len - form_len), @form[0], form_len) == 0 then
		cut := dir_len - form_len - 1
		if cut == 0 then
			root_len^ := 1
		else
			root_len^ := cut
		end
		return true
	end
	root_len^ := dir_len
	return true
end mh_package_root_len


(**
 * root + '/' + rel. root_len 0 copies rel. A root of "/" does not double the slash.
 *)
function mh_join_path(root: const ^char, root_len: size_t,
		rel: const ^char, rel_len: size_t,
		out: ^char, out_cap: size_t): bool
begin
	var n: size_t = 0

	if rel == nil or out == nil or out_cap == 0 then
		return false
	end
	if root_len == 0 then
		if rel_len + 1 > out_cap then
			return false
		end
		memcpy(out, rel, rel_len)
		out[rel_len] := '\0'
		return true
	end
	if root == nil then
		return false
	end
	if root_len == 1 and root[0] == '/' then
		n := 1 + rel_len
		if n + 1 > out_cap then
			return false
		end
		out[0] := '/'
		memcpy(out + 1, rel, rel_len)
		out[n] := '\0'
		return true
	end
	n := root_len + 1 + rel_len
	if n + 1 > out_cap then
		return false
	end
	memcpy(out, root, root_len)
	out[root_len] := '/'
	memcpy(out + root_len + 1, rel, rel_len)
	out[n] := '\0'
	return true
end mh_join_path


(**
 * #include spelling of a resolved .mh path, relative to the source file's directory.
 * The trailing .mh becomes .h. A nested importer walks up with "../".
 *)
function mh_include_from_mh(source_path: const ^char, resolved: const ^char,
		out: ^char, out_cap: size_t): bool
begin
	var from_: const ^char = nil
	var from_len: size_t = 0
	var res_len: size_t = 0
	var ai: size_t = 0
	var bi: size_t = 0
	var ae: size_t = 0
	var be: size_t = 0
	var a_done: bool = false
	var ups: size_t = 0
	var rest: size_t = 0
	var j: size_t = 0
	var u: size_t = 0
	var k: size_t = 0
	var tail_len: size_t = 0

	if resolved == nil or out == nil or out_cap == 0 then
		return false
	end
	res_len := strlen(resolved)
	if source_path <> nil then
		from_ := source_path
		from_len := mh_dirname_len(source_path)
	end

	while ai < from_len and bi < res_len do
		ae := ai
		be := bi
		while ae < from_len and from_[ae] <> '/' do
			ae := ae + 1
		end
		while be < res_len and resolved[be] <> '/' do
			be := be + 1
		end
		if (ae - ai) <> (be - bi) then
			break
		end
		if ae > ai and memcmp(from_ + ai, resolved + bi, ae - ai) <> 0 then
			break
		end
		if ae == from_len then
			a_done := true
			bi := be
			break
		end
		if be == res_len then
			ai := ae
			bi := be
			if ai < from_len and from_[ai] == '/' then
				ai := ai + 1
			end
			break
		end
		ai := ae + 1
		bi := be + 1
	end

	if a_done then
		ups := 0
		if bi < res_len and resolved[bi] == '/' then
			rest := bi + 1
		else
			rest := bi
		end
	else
		ups := 0
		if ai < from_len then
			ups := 1
			k := ai
			while k < from_len do
				if from_[k] == '/' then
					ups := ups + 1
				end
				k := k + 1
			end
		end
		rest := bi
	end

	j := 0
	u := 0
	while u < ups do
		if j + 3 >= out_cap then
			return false
		end
		out[j] := '.'
		out[j + 1] := '.'
		out[j + 2] := '/'
		j := j + 3
		u := u + 1
	end
	if rest > res_len then
		return false
	end
	tail_len := res_len - rest
	if tail_len >= 3 and resolved[res_len - 3] == '.' and
			resolved[res_len - 2] == 'm' and
			(resolved[res_len - 1] == 'h' or resolved[res_len - 1] == 't') then
		if j + tail_len > out_cap then
			return false
		end
		if tail_len > 3 then
			memcpy(out + j, resolved + rest, tail_len - 3)
			j := j + (tail_len - 3)
		end
		out[j] := '.'
		out[j + 1] := 'h'
		out[j + 2] := '\0'
		return true
	end
	if j + tail_len + 1 > out_cap then
		return false
	end
	if tail_len > 0 then
		memcpy(out + j, resolved + rest, tail_len)
		j := j + tail_len
	end
	out[j] := '\0'
	return true
end mh_include_from_mh


const MH_INC_MAX: integer = 16
var mh_inc_dir: array[16] of pcchar
var mh_inc_count: size_t = 0

(**
 * Directories tried after the usual .mh path misses.
 * The pointers stay owned by the command line.
 *)
export procedure mh_set_include_dirs(dirs: ^pcchar, count: size_t)
begin
	var i: size_t = 0
	var n: size_t = 0

	if count > MH_INC_MAX as size_t then
		n := MH_INC_MAX as size_t
	else
		n := count
	end
	mh_inc_count := n
	if dirs == nil then
		mh_inc_count := 0
		return
	end
	for i := 1 to n do
		mh_inc_dir[i - 1] := dirs[i - 1]
	end
end mh_set_include_dirs


function mh_file_readable(path: const ^char): bool
begin
	var fp: ^FILE = nil

	if path == nil or path[0] == '\0' then
		return false
	end
	fp := fopen(path, "r")
	if fp == nil then
		return false
	end
	fclose(fp)
	return true
end mh_file_readable


(*
 * out is the usual path. Keep it when it can be opened.
 * Otherwise try each -I directory joined with rel.
 *)
procedure mh_search_include_dirs(out: ^char, out_cap: size_t, rel: const ^char)
begin
	var i: size_t = 0
	var saved: array[4096] of pchar
	var n: size_t = 0

	if out == nil or rel == nil then
		return
	end
	if mh_file_readable(out) then
		return
	end
	n := strlen(out)
	if n + 1 > sizeof(saved) then
		return
	end
	memcpy(@saved[0], out, n + 1)
	for i := 1 to mh_inc_count do
	if mh_inc_dir[i - 1] == nil then
		continue
	end
	if not mh_join_path(mh_inc_dir[i - 1], strlen(mh_inc_dir[i - 1]),
			rel, strlen(rel), out, out_cap) then
 		continue
 	end
 	mh_use_mt_if_mh_missing(out)
 	if mh_file_readable(out) then
 		return
 	end
 end
 memcpy(out, @saved[0], n + 1)
end mh_search_include_dirs



(*
 * out already holds the .mh path. Keep it when that file exists.
 * Otherwise use the same path with .mt, and say so.
 *)
procedure mh_use_mt_if_mh_missing(out: ^char)
begin
	var n: size_t = 0
	var fp: ^FILE = nil
	var mt_path: array[4096] of char

	n := strlen(out)
	if n < 3 or n + 1 > sizeof(mt_path) then
		return
	end

	if out[n - 3] <> '.' or out[n - 2] <> 'm' or out[n - 1] <> 'h' then
		return
	end
	fp := fopen(out, "r")
	if fp <> nil then
		fclose(fp)
		return
	end
	memcpy(@mt_path[0], out, n)
	mt_path[n - 1] := 't'
	mt_path[n] := '\0'
	fp := fopen(@mt_path[0], "r")
	if fp == nil then 
		return
	end
	fclose(fp)
	memcpy(out, @mt_path[0], n + 1)
	fprintf(stderr, "NOTE: import opened template %s\n", out)
end mh_use_mt_if_mh_missing


(**
 * Resolve IMPORT ... FROM to a .mh path.
 * Quoted: the written file, joined to the compiling .mc directory.
 * Unquoted: <package root>/dots turned into slashes>.mh.
 *)
export function mh_resolve_import_path(source_path: const ^char,
		package_path: const ^char, package_path_len: size_t,
		unit_name: const ^char, unit_name_len: size_t,
		from_path: const ^char, from_len: size_t,
		out: ^char, out_cap: size_t): bool
begin
	var inner: pcchar = nil
	var inner_len: size_t = 0
	var rel: array[4096] of char
	var rel_len: size_t = 0
	var dir: ^char = nil

	if out == nil or out_cap == 0 then
		return false
	end

	if not mh_strip_string_literal(from_path, from_len, @inner, @inner_len) then
		return false
	end

	// if inner_len + 1 > out_cap then
	// 	return false
	if mh_import_source_is_quoted(from_path, from_len) then
		rel_len := inner_len
		if rel_len + 1 > sizeof(rel) then
			return false
		end
		memcpy(@rel[0], inner, rel_len)
		rel[rel_len] := '\0'
	elsif not mh_qualident_to_mh_relpath(inner, inner_len, @rel[0], sizeof(rel)) then
		return false
	else
		var root_len: size_t = 0

		if not mh_package_root_len(source_path, package_path, package_path_len,
				unit_name, unit_name_len, @root_len) then
			return false
		end
		if not mh_join_path(source_path, root_len, @rel[0], strlen(@rel[0]), out, out_cap) then
			return false
		end
		mh_use_mt_if_mh_missing(out)
		mh_search_include_dirs(out, out_cap, @rel[0])
		return true
	end

	if rel_len > 0 and rel[0] == '/' then
		if rel_len + 1 > out_cap then
			return false
		end
		memcpy(out, @rel[0], rel_len)
		out[rel_len] := '\0'
		return true
	end

	dir := mh_dirname_copy(source_path)
	if dir == nil then
		return false
	end
	defer free(dir)

	if dir[strlen(dir) - 1] <> '/' then
		snprintf(out, out_cap, "%s/%s", dir, @rel[0])
	else
		snprintf(out, out_cap, "%s%s", dir, @rel[0])
	end
	mh_search_include_dirs(out, out_cap, @rel[0])

	return true
end mh_resolve_import_path


procedure mh_module_grow(m: ^MhModule)
begin
	var new_cap: size_t = 0
	var new_exports: ^MhExport = nil

	if m^.count < m^.capacity then
		return
	end

	new_cap := m^.capacity == 0 ? 8u : m^.capacity * 2u
	new_exports := realloc(m^.exports, new_cap * sizeof(MhExport)) as ^MhExport
	if new_exports == nil then
		mh_fatal(nil, 0, "mh_reader_load: out of memory")
	end

	m^.exports 	:= new_exports
	m^.capacity	:= new_cap
end mh_module_grow


procedure mh_module_add(m: ^MhModule, exp: MhExport)
begin
	mh_module_grow(m)
	m^.exports[m^.count] := exp
	m^.count := m^.count + 1
end mh_module_add


export function mh_export_to_symkind(kind: MhExportKind): SymbolKind
begin
	switch kind of 
		case MH_KIND_PROCEDURE:	return SYM_KIND_PROC
		case MH_KIND_FUNCTION: 	return SYM_KIND_FUNC
		case MH_KIND_TYPE:		return SYM_KIND_TYPE
		case MH_KIND_ENUM:		return SYM_KIND_TYPE
		case MH_KIND_VAR:		return SYM_KIND_VAR
		case MH_KIND_CONST:		return SYM_KIND_CONST
		case MH_KIND_DEFINE:	return SYM_KIND_IMPORT
		else:					return SYM_KIND_UNKNOWN
	end
end mh_export_to_symkind


export function mh_module_find(m: const ^MhModule, name: const ^char, 				\
	name_len: size_t): const ^MhExport
begin
	var i: size_t = 0

	if m == nil or name == nil or name_len == 0 then
		return nil
	end

	for i := 1 to m^.count do
		var exp: ^MhExport = @m^.exports[i-1]
		if exp^.name_len == name_len and memcmp(exp^.name, name, name_len) == 0 then
			return exp
		end
	end

	return nil
end mh_module_find


(* Free the spec tree in spec.element *)
recursive procedure mh_type_spec_free_tree(spec: ^MhTypeSpec)
begin
	if spec == nil or spec^.element == nil then
		return
	end
	mh_type_spec_free_tree(spec^.element)
	free(spec^.element)
	spec^.element := nil
end mh_type_spec_free_tree


export procedure mh_module_free(m: ^MhModule)
begin
	var i: size_t = 0
	var j: size_t = 0

	if m == nil then
		return
	end

	m^.module_name := nil
	m^.module_name_len := 0

	for i := 1 to m^.count do
		// Signature formals + result type name
		if m^.exports[i - 1].formals <> nil then
			for j := 1 to m^.exports[i - 1].formal_count do
				mh_type_spec_free_tree(@m^.exports[i - 1].formals[j - 1].spec)
			end
			free(m^.exports[i - 1].formals)
			m^.exports[i - 1].formals := nil
			m^.exports[i - 1].formal_count := 0
		end
		if m^.exports[i - 1].fields <> nil then
			for j := 1 to m^.exports[i - 1].field_count do
				mh_type_spec_free_tree(@m^.exports[i - 1].fields[j - 1].spec)
			end
			free(m^.exports[i - 1].fields)
			m^.exports[i - 1].fields := nil
			m^.exports[i - 1].field_count := 0
		end
		// name and method_owner are mh_strdup_n copies. Other names point
		// into sourc,e which is freed below.
		if m^.exports[i - 1].name <> nil then
			free(m^.exports[i - 1].name)
			m^.exports[i - 1].name := nil
		end
		if m^.exports[i - 1].method_owner <> nil then
			free(m^.exports[i - 1].method_owner)
			m^.exports[i - 1].method_owner := nil
		end
		mh_type_spec_free_tree(@m^.exports[i - 1].result)
		mh_type_spec_free_tree(@m^.exports[i - 1].alias_)
	end

	if m^.exports <> nil then
		free(m^.exports)
		m^.exports := nil
	end
	if m^.source <> nil then
		free(m^.source)
		m^.source := nil
	end
	m^.source_len 		:= 0
	m^.count 			:= 0
	m^.capacity 		:= 0
	m^.format_version	:= 0
end mh_module_free


(** --- line parser helpers (kept local) --- **)

procedure mh_skip_ws(p: ^pchar, end_: pchar)
begin
	while p^ < end_ and (p^^ == ' ' or p^^ == '\t' or p^^ == '\r') do
		p^ := p^ + 1
	end
end mh_skip_ws


function mh_match_word(p: ^pchar, end_: ^char, word: const ^char): bool
begin
	var wlen: size_t = strlen(word)
	mh_skip_ws(p, end_)
	if (end_ - p^) as size_t < wlen then
		return false
	end
	if memcmp(p^, word, wlen) <> 0 then
		return false
	end
	if (end_ - p^) as size_t > wlen then
		var next: char = (p^ + wlen)^
		if isalnum(next as int) or next == '_' then
			return false
		end
	end
	p^ := p^ + wlen
	return true
end mh_match_word


function mh_read_ident(p: ^pchar, end_: ^char, name: ^pchar, name_len: ^size_t): bool
begin
	var start: ^char = nil
	
	mh_skip_ws(p, end_)
	
	if p^ >= end_ then
		return false
	end
	if not isalpha(p^^ as int) and p^^ <> '_' then
		return false
	end
	start := p^
	p^ := p^ + 1
	while p^ < end_ and (isalnum(p^^ as int) or p^^ == '_') do
		p^ := p^ + 1
	end
	name^		:= start
	name_len^	:= (p^ - start) as size_t
	if name_len^ > 255 then
		mh_fatal(nil, 0, "mh_read_ident: identifier longer than 255 characters")
	end
	return name_len^ > 0
end mh_read_ident


function mh_match_char(p: ^pchar, end_: ^char, ch: char): bool
begin
	mh_skip_ws(p, end_)
	if p^ >= end_ or p^^ <> ch then
		return false
	end
	p^ := p^ + 1
	return true
end mh_match_char


(* Peek whether next non-ws char is ch (does not advance). *)
function mh_peek_char(peek: pchar, end_: pchar, ch: char): bool
begin
	var p: pchar = peek

	while p < end_ and (p^ == ' ' or p^ == '\t' or p^ == '\r') do
		p := p + 1
	end
	return p < end_ and p^ == ch
end mh_peek_char


(*
 * Decimal width token. Caller has already seen a digit.
 * No 0x, no '_', no leading zeros (Language Report 10.1).
 *)
function mh_parse_width_number(path: const ^char, line_no: size_t,
		p: ^pchar, end_: pchar): int
begin
	var n: int = 0
	var digits: int = 0

	if p^ < end_ and p^^ == '0' then
		p^ := p^ + 1
		if p^ < end_ and isdigit(p^^ as int) then
			mh_fatal(path, line_no, "mh_parse_width_number: width must be a decimal integer")
		end
		return 0
	end

	while p^ < end_ and isdigit(p^^ as int) do
		if digits >= 2 then
			mh_fatal(path, line_no, "mh_parse_width_number: unsupported width for this type")
		end
		n := n * 10 + (p^^ - '0')
		digits := digits + 1
		p^ := p^ + 1
	end
	if digits == 0 then
		mh_fatal(path, line_no, "mh_parse_width_number: expected width")
	end
	return n
end mh_parse_width_number


procedure mh_type_spec_clear(spec: ^MhTypeSpec)
begin
	spec^.is_const := false
	spec^.is_pointer := false
	spec^.is_array := false
	spec^.is_slice := false
	spec^.is_incomplete := false
	spec^.is_set := false
	spec^.array_size := 0
	spec^.name := nil
	spec^.name_len := 0
	spec^.width := 0
	spec^.element := nil
end mh_type_spec_clear


function mh_type_spec_alloc(path: const ^char, line_no: size_t): ^MhTypeSpec
begin
	var s: ^MhTypeSpec = malloc(sizeof(MhTypeSpec)) as ^MhTypeSpec

	if s == nil then
		mh_fatal(path, line_no, "mh_type_spec_alloc: out of memory")
	end
	mh_type_spec_clear(s)
	return s
end mh_type_spec_alloc


(* Suffix form: the leaf already parsed becomes the element. *)
procedure mh_type_spec_apply_suffix(path: const ^char, line_no: size_t,
		spec: ^MhTypeSpec, bound_: size_t, is_slice: bool, is_incomplete: bool)
begin
	var el: ^MhTypeSpec = mh_type_spec_alloc(path, line_no)

	el^.is_const := spec^.is_const
	el^.is_pointer := spec^.is_pointer
	el^.name := spec^.name
	el^.name_len := spec^.name_len
	el^.width := spec^.width

	spec^.is_array := true
	spec^.is_slice := is_slice
	spec^.is_incomplete := is_incomplete
	spec^.array_size := bound_
	spec^.is_pointer := false
	spec^.is_set := false
	spec^.is_const := el^.is_const
	spec^.name := nil
	spec^.name_len := 0
	spec^.width := 0
	spec^.element := el
end mh_type_spec_apply_suffix


(*
 * [] -> slice. [*] -> incomplete. [0] -> zero length. [N] -> N.
 * Absent '[' returns false. 
 *)
function mh_parse_array_suffix(path: const ^char, line_no: size_t,
		p: ^pchar, end_: pchar, out_size: ^size_t, out_slice: ^bool,
		out_incomplete: ^bool): bool
begin
	var n: size_t = 0
	var digits: int = 0

	out_size^ := 0
	out_slice^ := false
	out_incomplete^ := false
	if not mh_match_char(p, end_, '[') then
		return false
	end
	mh_skip_ws(p, end_)
	if mh_match_char(p, end_, ']') then
		out_slice^ := true
		return true
	end
	if mh_match_char(p, end_, '*') then
		if not mh_match_char(p, end_, ']') then
			mh_fatal(path, line_no, "mh_parse_array_suffix: expected ']' after '*'")
		end
		out_incomplete^ := true
		return true
	end
	if p^ < end_ and p^^ == '0' then
		p^ := p^ + 1
		if not mh_match_char(p, end_, ']') then
			mh_fatal(path, line_no, "mh_parse_array_suffix: expected array bound")
		end
		return true
	end
	if p^ >= end_ or not isdigit(p^^ as int) then
		mh_fatal(path, line_no, "mh_parse_array_suffix: expected array bound")
	end
	while p^ < end_ and isdigit(p^^ as int) do
		if digits >= 8 then
			mh_fatal(path, line_no, "mh_parse_array_suffix: array bound is too long")
		end
		n := n * 10 + ((p^^ - '0') as size_t)
		digits := digits + 1
		p^ := p^ + 1
	end
	if not mh_match_char(p, end_, ']') then
		mh_fatal(path, line_no, "mh_parse_array_suffix: expected ']'")
	end
	out_size^ := n
	return true
end mh_parse_array_suffix


(*
 * type-spec = [const] [^] array suffix of type-spec
 * 			 | [const] set of type-spec
 * 			 | [const] [^] indent [width] [suffix]
 * Multi-word C types stay one span. '[' ends that span.
 *)
recursive function mh_parse_type_spec(path: const ^char, line_no: size_t,
		p: ^pchar, end_: pchar, out: ^MhTypeSpec): bool
begin
	var name: ^char = nil
	var name_len: size_t = 0
	var start: ^char = nil
	var more: ^char = nil
	var more_len: size_t = 0
	var save: ^char = nil
	var bound_: size_t = 0
	var is_slice: bool = false
	var is_incomplete: bool = false

	mh_type_spec_clear(out)

	if mh_match_word(p, end_, "const") then
		out^.is_const := true
	end
	if mh_match_char(p, end_, '^') then
		out^.is_pointer := true
	end

	if mh_match_word(p, end_, "set") then
		if out^.is_pointer then
			mh_fatal(path, line_no, "mh_parse_type_spec: a set type is not a pointer")
		end
		if not mh_match_word(p, end_, "of") then
			mh_fatal(path, line_no, "mh_parse_type_spec: expected 'of' after set")
		end
		out^.is_set := true
		out^.element := mh_type_spec_alloc(path, line_no)
		return mh_parse_type_spec(path, line_no, p, end_, out^.element)
	end

	if mh_match_word(p, end_, "array") then
		out^.is_array := true
		if not mh_parse_array_suffix(path, line_no, p, end_, @bound_, @is_slice, @is_incomplete) then
			mh_fatal(path, line_no, "mh_parse_type_spec: expected '[' after array")
		end
		out^.array_size := bound_
		out^.is_slice := is_slice
		out^.is_incomplete := is_incomplete
		if not mh_match_word(p, end_, "of") then
			mh_fatal(path, line_no, "mh_parse_type_spec: expected 'of' after array")
		end
		out^.element := mh_type_spec_alloc(path, line_no)
		return mh_parse_type_spec(path, line_no, p, end_, out^.element)
	end

	if not mh_read_ident(p, end_, @name, @name_len) then
		mh_fatal(path, line_no, "mh_parse_type_spec: expected type name")
	end
	start := name

	save := p^
	mh_skip_ws(p, end_)
	if p^ < end_ and isdigit(p^^ as int) then
		var w: int = 0

		w := mh_parse_width_number(path, line_no, p, end_)
		if not type_width_allowed(name, name_len, w) then
			mh_fatal(path, line_no, "mh_parse_type_spec: unsupported width for this type")
		end
		out^.width := w
	else
		p^ := save
		while true do
			save := p^
			mh_skip_ws(p, end_)
			if p^ >= end_ then
				p^ := save
				break
			end
			if p^^ == ',' or p^^ == ')' or p^^ == ':' or p^^ == '[' then
				p^ := save
				break
			end
			if not isalpha(p^^ as int) and p^^ <> '_' then
				p^ := save
				break
			end
			if not mh_read_ident(p, end_, @more, @more_len) then
				p^ := save
				break
			end
			name_len := (more + more_len - start) as size_t
		end
	end

	out^.name := start
	out^.name_len := name_len
	if mh_parse_array_suffix(path, line_no, p, end_, @bound_, @is_slice, @is_incomplete) then
		mh_type_spec_apply_suffix(path, line_no, out, bound_, is_slice, is_incomplete)
	end
	return true
end mh_parse_type_spec


(*
 * formal [ var | ref | const ] type-spec | "..."
 * A leading const followed by '^' or 'set' is type-level and is reparsed.
 * Any other leading const is CONST mode.
 *)
function mh_parse_formal(path: const ^char, line_no: size_t,
		p: ^pchar, end_: pchar, out: ^MhFormal): bool
begin
	var save: ^char = nil

	out^.is_var := false
	out^.is_ref := false
	out^.is_const := false
	out^.is_ellipsis := false
	mh_type_spec_clear(@out^.spec)
	if mh_peek_char(p^, end_, '.') then 		// Is there not three '.' in a row? '...'
		if not mh_match_char(p, end_, '.') or
				not mh_match_char(p, end_, '.') or
				not mh_match_char(p, end_, '.') then
			mh_fatal(path, line_no, "mh_parse_formal: expected '...'")
		end
		out^.is_ellipsis := true
		return true
	end

	save := p^
	if mh_match_word(p, end_, "var") then
		out^.is_var := true
	elsif mh_match_word(p, end_, "ref") then
		out^.is_ref := true
	elsif mh_match_word(p, end_, "const") then
		if mh_peek_char(p^, end_, '^') then
			p^ := save
		else
			out^.is_const := true
		end
	end

	return mh_parse_type_spec(path, line_no, p, end_, @out^.spec)
end mh_parse_formal


procedure mh_parse_signature(path: const ^char, line_no: size_t,
		p: ^pchar, end_: pchar, exp: ^MhExport)
begin
	var cap: size_t = 0
	var formals: ^MhFormal = nil
	var count: size_t = 0
	var f: MhFormal

	exp^.has_signature := false
	exp^.formals := nil
	exp^.formal_count := 0
	exp^.has_result := false
	mh_type_spec_clear(@exp^.result)

	if not mh_match_char(p, end_, '(') then
		return
	end
	exp^.has_signature := true

	// Empty () or formals
	mh_skip_ws(p, end_)
	if not mh_peek_char(p^, end_, ')') then
		while true do
			// grow
			if count >= cap then
				var new_cap: size_t = cap == 0 ? 4u : cap * 2u
				var neu: ^MhFormal = realloc(formals, new_cap * sizeof(MhFormal)) as ^MhFormal
				if neu == nil then
					mh_fatal(path, line_no, "mh_parse_signature: out of memory")
				end
				formals := neu
				cap := new_cap
			end
			if not mh_parse_formal(path, line_no, p, end_, @f) then
				mh_fatal(path, line_no, "mh_parse_signature: expected formal")
			end
			formals[count] := f
			count := count + 1
			if f.is_ellipsis then
				if mh_match_char(p, end_, ',') then
					mh_fatal(path, line_no, "mh_parse_signature: '...' must be the last formal")
				end
				break
			end
			if mh_match_char(p, end_, ',') then
				continue
			end
			break
		end
	end

	if not mh_match_char(p, end_, ')') then
		mh_fatal(path, line_no, "mh_parse_signature: expected ')'")
	end

	exp^.formals := formals
	exp^.formal_count := count

	// Optional : result-type
	if mh_match_char(p, end_, ':') then
		if not mh_parse_type_spec(path, line_no, p, end_, @exp^.result) then
			mh_fatal(path, line_no, "mh_parse_signature: expected result type")
		end
		exp^.has_result := true
	end
end mh_parse_signature


procedure mh_parse_method_type_tail(path: const ^char, line_no: size_t,
		p: ^pchar, end_: pchar, exp: ^MhExport)
begin
	exp^.is_func_type := false

	if mh_match_word(p, end_, "function") then
		exp^.is_func_type := true
	elsif mh_match_word(p, end_, "procedure") then
		exp^.is_func_type := false
	else
		return
	end

	mh_parse_signature(path, line_no, p, end_, exp)
	if not exp^.has_signature then
		mh_fatal(path, line_no, "mh_parse_method_type_tail: expected '(' after procedure/function")
	end
end mh_parse_method_type_tail


(*
 * Optional alias RHS after complete/opaque. No struct/union/method-type.
 *)
procedure mh_parse_alias_rhs(path: const ^char, line_no: size_t,
		p: ^pchar, end_: pchar, exp: ^MhExport)
begin
	var save: pchar = nil

	if exp == nil then
		return
	end
	exp^.has_alias := false
	mh_type_spec_clear(@exp^.alias_)

	save := p^
	mh_skip_ws(p, end_)
	if p^ >= end_ then
		p^ := save
		return
	end

	// struct/union/function/procedure already handled; leftover is type-spec.
	if not mh_parse_type_spec(path, line_no, p, end_, @exp^.alias_) then
		p^ := save
		return
	end
	exp^.has_alias := true
end mh_parse_alias_rhs


(*
 * Field items inside '(' ... ')'. Does not consume the closing ')'.
 * "union (" is an anonymous union. "union:" is a field named union.
 *)
recursive procedure mh_parse_field_items(path: const ^char, line_no: size_t,
		p: ^pchar, end_: pchar, fields_out: ^pMhField, count_out: ^size_t)
begin
	var cap: size_t = 0
	var fields: ^MhField = nil
	var count: size_t = 0
	var fname: ^char = nil
	var flen: size_t = 0
	var save: ^char = nil

	if fields_out == nil or count_out == nil then
		return
	end
	mh_skip_ws(p, end_)
	if mh_peek_char(p^, end_, ')') then
		fields_out^ := nil
		count_out^ := 0
		return
	end

	while true do
		if count >= cap then
			var new_cap: size_t = cap == 0 ? 4u : cap * 2u
			var neu: ^MhField = realloc(fields, new_cap * sizeof(MhField)) as ^MhField
			if neu == nil then
				mh_fatal(path, line_no, "mh_parse_field_items: out of memory")
			end
			fields := neu
			cap := new_cap
		end
		save := p^
		if mh_match_word(p, end_, "union") and mh_peek_char(p^, end_, '(') then
			var inner: ^MhField = nil
			var inner_count: size_t = 0

			if not mh_match_char(p, end_, '(') then
				mh_fatal(path, line_no, "mh_parse_field_items: expected '(' after union")
			end
			mh_parse_field_items(path, line_no, p, end_, @inner, @inner_count)
			if not mh_match_char(p, end_, ')') then
				mh_fatal(path, line_no, "mh_parse_field_items: expected ')' after anonymous union")
			end
			fields[count].name := nil
			fields[count].name_len := 0
			fields[count].is_anon_union := true
			fields[count].fields := inner
			fields[count].field_count := inner_count
			fields[count].spec.is_const := false
			fields[count].spec.is_pointer := false
			fields[count].spec.is_array := false
			fields[count].spec.is_slice := false
			fields[count].spec.is_set := false
			fields[count].spec.array_size := 0
			fields[count].spec.name := nil
			fields[count].spec.name_len := 0
			fields[count].spec.width := 0
			fields[count].spec.element := nil
		else
			p^ := save
			if not mh_read_ident(p, end_, @fname, @flen) then
				mh_fatal(path, line_no, "mh_parse_field_items: expected field name")
			end
			if not mh_match_char(p, end_, ':') then
				mh_fatal(path, line_no, "mh_parse_field_items: expected ':' after field_name")
			end
			if not mh_parse_type_spec(path, line_no, p, end_, @fields[count].spec) then
				mh_fatal(path, line_no, "mh_parse_field_items: expected field_type")
			end
			fields[count].name := fname
			fields[count].name_len := flen
			fields[count].is_anon_union := false
			fields[count].fields := nil
			fields[count].field_count := 0
		end
		inc(count)
		if mh_match_char(p, end_, ',') then
			continue
		end
		break
	end

	fields_out^ := fields
	count_out^ := count
end mh_parse_field_items


(*
 * Optional type tail: struct|union [extends ident] ( ident : type-spec { , ...} )
 * Absent => alias / opaque (caller skips). Pointers into the line / source buffer.
 *)
procedure mh_parse_field_list(path: const ^char, line_no: size_t,
		p: ^pchar, end_: pchar, exp: ^MhExport)
begin
	var fields: ^MhField = nil
	var count: size_t = 0
	var ext: ^char = nil
	var ext_len: size_t = 0

	exp^.is_struct := false
	exp^.is_union := false
	exp^.extends_name := nil
	exp^.extends_name_len := 0
	exp^.fields := nil
	exp^.field_count := 0

	if mh_match_word(p, end_, "struct") then
		exp^.is_struct := true
	elsif mh_match_word(p, end_, "union") then
		exp^.is_union := true
	else
		return
	end

	if mh_match_word(p, end_, "extends") then
		if not mh_read_ident(p, end_, @ext, @ext_len) then
			mh_fatal(path, line_no, "mh_parse_field_list: expected parent type after extends")
		end
		exp^.extends_name := ext
		exp^.extends_name_len := ext_len
	end

	if not mh_match_char(p, end_, '(') then
		mh_fatal(path, line_no, "mh_parse_field_list: expected '(' after struct/union")
	end

	mh_parse_field_items(path, line_no, p, end_, @fields, @count)

	if not mh_match_char(p, end_, ')') then
		mh_fatal(path, line_no, "mh_parse_field_list: expected ')'")
	end

	exp^.fields := fields
	exp^.field_count := count
end mh_parse_field_list


(*
 * Optional integer after "export const Name complete". 
 * A folded const. An enumerator owner is parsed by mh_parse_const_tail.
 *)
procedure mh_parse_optional_const_value(path: const ^char, line_no: size_t,
		p: ^pchar, end_: pchar, exp: ^MhExport)
begin
	var endptr: ^char = nil
	var v: long = 0

	mh_skip_ws(p, end_)
	if p^ >= end_ then
		return
	end
	if p^^ <> '-' and not isdigit(p^^ as int) then
		return
	end
	v := strtol(p^, @endptr, 10)
	if endptr == p^ then
		mh_fatal(path, line_no, "mh_parse_optional_const_value: expected integer")
	end
	p^ := endptr
	exp^.has_const_value := true
	exp^.const_value := v as int
end mh_parse_optional_const_value


(*
 * Const tail: <integer> | set of Name | Onwer <integer> | nothing.
 * Owner <integer> is an enumerator. value_known is false on a template.
 * so those lines still end at complete.
 *)
procedure mh_parse_const_tail(path: const ^char, line_no: size_t,
		p: ^pchar, end_: pchar, exp: ^MhExport)
begin
	var save: ^char = nil
	var owner: ^char = nil
	var owner_len: size_t = 0

	mh_skip_ws(p, end_)
	if p^ >= end_ then
		return
	end
	if p^^ == '.' or isdigit(p^^ as int) then
		mh_parse_optional_const_value(path, line_no, p, end_, exp)
		return
	end
	save := p^
	if mh_match_word(p, end_, "set") then
		p^ := save
		mh_parse_alias_rhs(path, line_no, p, end_, exp)
		return
	end
	if not mh_read_ident(p, end_, @owner, @owner_len) then
		mh_fatal(path, line_no, "mh_parse_const_tail: expected enumerator owner")
	end
	exp^.alias_.name := owner
	exp^.alias_.name_len := owner_len
	exp^.has_alias := true
	mh_parse_optional_const_value(path, line_no, p, end_, exp)
	if not exp^.has_const_value then
		mh_fatal(path, line_no, "mh_parse_const_tail: expected integer after enumerator owner")
	end
end mh_parse_const_tail


procedure mh_parse_export_line(path: const ^char, line_no: size_t, line: ^char, m: ^MhModule)
begin
	var p: ^char = line
	var end_: ^char = line + strlen(line)
	var name: ^char = nil
	var name_len: size_t = 0
	var is_extern: bool = false
	var kind: MhExportKind = 0
	var completeness: MhCompleteness = 0
	var exp: MhExport
	var owner: ^char = nil
	var owner_len: size_t = 0
	var is_infix: bool = false
	var is_method: bool = false
	var is_instance: bool = false

	if not mh_match_word(@p, end_, "export") then
		mh_fatal(path, line_no, "expected export")
	end

	if mh_match_word(@p, end_, "extern") then
		is_extern := true
	end

	if mh_match_word(@p, end_, "infix") then
		is_infix := true
	end
	if mh_match_word(@p, end_, "procedure") then
		kind := MH_KIND_PROCEDURE
	elsif mh_match_word(@p, end_, "function") then
		kind := MH_KIND_FUNCTION
	elsif mh_match_word(@p, end_, "type") then
		kind := MH_KIND_TYPE
	elsif mh_match_word(@p, end_, "enum") then
		kind := MH_KIND_ENUM
	elsif mh_match_word(@p, end_, "var") then
		kind := MH_KIND_VAR
	elsif mh_match_word(@p, end_, "const") then
		kind := MH_KIND_CONST
	elsif mh_match_word(@p, end_, "define") then
		kind := MH_KIND_DEFINE
	else
		mh_fatal(path, line_no, "mh_parse_export_line: expected export kind")
	end
	if is_infix and kind <> MH_KIND_PROCEDURE and kind <> MH_KIND_FUNCTION then
		mh_fatal(path, line_no,
			"mh_parse_export_line: infix requires procedure or function")
	end

	if not mh_read_ident(@p, end_, @name, @name_len) then
		mh_fatal(path, line_no, "mh_parse_export_line: expected export name")
	end

	if mh_match_word(@p, end_, "complete") then
		completeness := MH_COMPLETENESS_COMPLETE
	elsif mh_match_word(@p, end_, "incomplete") then
		completeness := MH_COMPLETENESS_INCOMPLETE
	elsif mh_match_word(@p, end_, "opaque") then
		completeness := MH_COMPLETENESS_OPAQUE
	else
		mh_fatal(path, line_no, "mh_parse_export_line: expected complete, incomplete, or opaque")
	end

	// Optional: instance Owner | static Owner (type-bound methods, A1 writer).
	if mh_match_word(@p, end_, "instance") then
		is_method := true
		is_instance := true
		if not mh_read_ident(@p, end_, @owner, @owner_len) then
			mh_fatal(path, line_no,
				"mh_parse_export_line: expected owner type after instance")
		end
	elsif mh_match_word(@p, end_, "static") then
		is_method := true
		is_instance := false
		if not mh_read_ident(@p, end_, @owner, @owner_len) then
			mh_fatal(path, line_no,
				"mh_parse_export_line: expected owner type after static")
		end
	end

	exp.kind 				:= kind
	exp.is_extern 			:= is_extern
	exp.completeness 		:= completeness
	exp.name 				:= mh_strdup_n(name, name_len)
	exp.name_len			:= name_len
	exp.is_method 			:= is_method
	exp.is_instance 		:= is_instance
	exp.is_infix 			:= is_infix
	exp.method_owner 		:= nil
	exp.method_owner_len 	:= 0

	if exp.name == nil then
		mh_fatal(path, line_no, "mh_parse_export_line: out of memory")
	end

	if is_method then
		exp.method_owner := mh_strdup_n(owner, owner_len)
		exp.method_owner_len := owner_len
		if exp.method_owner == nil then
			mh_fatal(path, line_no, "mh_parse_export_line: out of memory (owner)")
		end
	end

	// Default signature fields (overwritten if '(' present)
	exp.has_signature := false
	exp.formals := nil
	exp.formal_count := 0
	exp.has_result := false
	mh_type_spec_clear(@exp.result)
	exp.is_struct := false
	exp.is_union := false
	exp.extends_name := nil
	exp.extends_name_len := 0
	exp.fields := nil
	exp.field_count := 0
	exp.is_func_type := false
	exp.has_alias := false
	exp.has_const_value := false
	exp.const_value := 0
	mh_type_spec_clear(@exp.alias_)

	if kind == MH_KIND_PROCEDURE or kind == MH_KIND_FUNCTION then
		mh_parse_signature(path, line_no, @p, end_, @exp)
	end
	if kind == MH_KIND_TYPE then
		mh_parse_field_list(path, line_no, @p, end_, @exp)
		if not exp.is_struct and not exp.is_union then
			mh_parse_method_type_tail(path, line_no, @p, end_, @exp)
		end
		if not exp.is_struct and not exp.is_union and not exp.is_func_type then
			mh_parse_alias_rhs(path, line_no, @p, end_, @exp)
		end
	end
	if kind == MH_KIND_CONST then
		mh_parse_const_tail(path, line_no, @p, end_, @exp)
	end

	mh_module_add(m, exp)
end mh_parse_export_line


procedure mh_parse_line(path: const ^char, line_no: size_t, line: ^char, m: ^MhModule)
begin
	var hash: ^char = strchr(line, '#')
	var i: size_t = 0

	if hash <> nil then
		hash^ := '\0'
	end

	i := 0
	while line[i] <> '\0' and (line[i] == ' ' or line[i] == '\t' or line[i] == '\r') do
		i := i + 1
	end
	if line[i] == '\0' then
		return
	end

	if memcmp(line + i, "@module", 7) == 0 then
		var p: ^char = line + i
		var end_: ^char = line + strlen(line)
		var name: ^char = nil
		var name_len: size_t = 0
		if not mh_match_word(@p, end_, "@module") then
			mh_fatal(path, line_no, "mh_parse_line: expected @module")
		end
		if not mh_read_ident(@p, end_, @name, @name_len) then
			mh_fatal(path, line_no, "mh_parse_line: expected module name after @module")
		end
		if m^.module_name <> nil then
			mh_fatal(path, line_no, "mh_parse_line: duplicate @module line")
		end
		m^.module_name := name
		m^.module_name_len := name_len
		return
	end

	if memcmp(line + i, "@format", 7) == 0 then
		var p: ^char = line + i
		var end_: ^char = line + strlen(line)
		if not mh_match_word(@p, end_, "@format") then
			mh_fatal(path, line_no, "mh_parse_line: expected @format")
		end
		while p^ <> '\0' and (p^ == ' ' or p^ == '\t') do
			p := p + 1
		end

		if p^ == '\0' or not isdigit(p^ as int) then
			mh_fatal(path, line_no, "mh_parse_line: expected format version number")
		end
		if atoi(p) <> 1 then
			mh_fatal(path, line_no, "mh_parse_line: unsupported modc-mh format version")
		end
		m^.format_version := 1
		return
	end

	if memcmp(line + i, "export", 6) == 0 then
		mh_parse_export_line(path, line_no, line + i, m)
		return
	end

	mh_fatal(path, line_no, "mh_parse_line: unrecognized .mh line")
end mh_parse_line


export function mh_reader_load(resolved_path: const ^char, out: ^MhModule): bool
begin
	var fp: ^FILE = nil
	var fsize: size_t = 0
	var nread: size_t = 0
	var i: size_t = 0
	var line_start: ^char = nil
	var line_no: size_t = 0
	var file_pos: long = 0
	var file_end: long = 0

	if resolved_path == nil or out == nil then
		return false
	end

	out^.module_name 		:= nil
	out^.module_name_len 	:= 0
	out^.format_version 	:= 0
	out^.exports 			:= nil
	out^.count 				:= 0
	out^.capacity 			:= 0
	out^.source 			:= nil
	out^.source_len 		:= 0

	fp := fopen(resolved_path, "r")
	if fp == nil then
		fprintf(stderr, "ERROR: mh_reader_load: cannot open .mh file: %s\n", resolved_path)
		return false
	end

	file_pos := ftell(fp)
	if file_pos < 0 or fseek(fp, 0, SEEK_END) <> 0 then
		fclose(fp)
		fprintf(stderr, "ERROR: mh_reader_load: cannot size .mh file: %s\n", resolved_path)
		return false
	end
	file_end := ftell(fp)
	fseek(fp, file_pos, SEEK_SET)
	if file_end < 0 then
		fclose(fp)
		fprintf(stderr, "ERROR: mh_reader_load: cannot size .mh file: %s\n", resolved_path)
		return false
	end
	fsize := file_end as size_t

	out^.source := malloc(fsize + 1) as ^char
	if out^.source == nil then
		fclose(fp)
		fprintf(stderr, "ERROR: mh_reader_load: out of memory reading %s\n", resolved_path)
		return false
	end
	nread := fread(out^.source, 1, fsize, fp)
	fclose(fp)
	out^.source[nread] := '\0'
	out^.source_len := nread

	line_start := out^.source
	i := 0
	while i <= nread do
		if out^.source[i] == '\n' or out^.source[i] == '\0' then
			var at_end: bool = (out^.source[i] == '\0')
			if i > 0 and out^.source[i - 1] == '\r' then
				out^.source[i - 1] := '\0'
			end
			out^.source[i] := '\0'
			line_no := line_no + 1
			mh_parse_line(resolved_path, line_no, line_start, out)
			if at_end then
				break
			end
			line_start := out^.source + i + 1
		end
		inc(i)
	end

	if out^.module_name == nil then
		fprintf(stderr, "ERROR: mh_reader_load: %s: missing @module line\n", resolved_path)
		mh_module_free(out)
		return false
	end

	if out^.format_version <> 1 then
		fprintf(stderr, "ERROR: mh_reader_load: %s: missing @format 1 line\n", resolved_path)
		mh_module_free(out)
	end

	return true
end mh_reader_load


begin
end mh_reader


(* msr/gk/msr *)
