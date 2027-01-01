module tmodc.semantic.semantic()

(**
 * semantic.mc - Semantic analysis pass (phase 1: declaration collection).
 *
 * Walks the AST, builds scoped symbol tables, detects duplicate names.
 * Expression type-checking and const-expressions enforcement come later.
 *)


import Arena, arena_alloc, arena_append_ptr, pvoid, ppvoid 
	from tmodc.arena
import 
	pTSymbolTable, TSymbolTable, symtab_lookup, symtab_lookup_current, 
	symtab_define, symtab_refine_symbol, symtab_create, symtab_define_let 
	from tmodc.semantic.symtab
import MhModule, MhExport, MhFormal, MhField, MhTypeSpec, mh_path_is_mh,
	mh_strip_string_literal, mh_resolve_import_path, mh_reader_load, mh_module_find, 
	mh_module_free, mh_export_to_symkind, 
	from tmodc.mh.mh_reader
import MH_KIND_ENUM, MH_KIND_DEFINE,
	from tmodc.mh.mh_exportkind
import TOK_NUMBER, TOK_ADD, TOK_SUB, TOK_MUL, TOK_DIV, TOK_COLON_EQ,
	TOK_MOD, TOK_KEYWORD_MOD, TOK_REAL, TOK_CHAR, TOK_STRING,
	TOK_AT, TOK_CARET, TOK_BITWISE_AND, TOK_BITWISE_OR, TOK_BITWISE_NOT,
	TOK_BITWISE_LSHIFT, TOK_BITWISE_RSHIFT, TOK_POWER,
	TOK_KEYWORD_AND, TOK_KEYWORD_OR, TOK_KEYWORD_XOR, TOK_KEYWORD_NOT,
	TOK_KEYWORD_DIV, TOK_EQ_EQ, TOK_NOT_EQ, TOK_LESS, TOK_LESS_EQ,
	TOK_GREATER, TOK_GREATER_EQ, TOK_KEYWORD_IN, TokenKind, TOK_KEYWORD_MODULE, 
	TOK_KEYWORD_HEADER, TToken,
	from tmodc.lexer.Lexer
import
	pNode, NODE_IMPORT_ITEM, NODE_IMPORT, NODE_PARAM, NODE_IDENT, NODE_CALL,
	NODE_BINARY, NODE_UNARY, NODE_PAREN, NODE_CAST, NODE_TERNARY, NODE_ARRAY_INDEX,
	NODE_FIELD_ACCESS, NODE_SIZEOF, NODE_LITERAL, NODE_ARRAY_LITERAL, NODE_INC,
	NODE_DEC, NODE_VAR_DECL, NODE_CONST_DECL, NODE_LET_DECL, NODE_EXPR_STMT,
	NODE_ASSIGN, NODE_IF, NODE_FOR, NODE_WHILE, NODE_REPEAT_UNTIL, NODE_LOOP,
	NODE_RETURN, NODE_ASSERT, NODE_DEFER, NODE_DEBUG, NODE_SWITCH, NODE_BREAK,
	NODE_CONTINUE, NODE_DOC_COMMENT, NODE_PREPROCESSOR, NODE_BLOCK, NODE_PROC_DECL,
	NODE_FUNC_DECL, NODE_PARAM_LIST, NODE_PROGRAM, NODE_TYPE_DECL, NODE_VAR_ITEM,
	NODE_CONST_ITEM, NODE_LET_ITEM, NODE_STRUCT_DECL, NODE_FIELD_DECL,
	NODE_METHOD_TYPE, NODE_ARRAY_TYPE, NODE_ELSIF, NODE_ELSE, TSwitchCase,
	NODE_ENUM_TYPE, NODE_ENUM_ITEM, node_create, node_print, NodeKind, NODE_DEFINE,
	NODE_COUNTOF, 
	TSymbol, symbol_create, pTSymbol,
	SYM_KIND_LET, SYM_KIND_IMPORT, SYM_KIND_PARAM, SYM_KIND_PROC, SYM_KIND_FUNC,
	SYM_KIND_VAR, SYM_KIND_CONST, SYM_KIND_TYPE, SYM_KIND_UNKNOWN, SymbolKind,
	from tmodc.node
import 
	pTType, type_create_named, type_create_array, type_is_builtin_name, 
	type_is_portable_rebindable, type_copy_shell, type_create_opaque, 
	type_create_incomplete, type_create_set, type_equals, TType,
	from tmodc.ttype

import size_t, memcmp, memcpy, strlen, strtol, exit, fprintf, snprintf,
	from System
import write_to 
	from tmodc.lib.Strings
import strncasecmp from "strings.h"
import stderr from "stdio.h"

const SEMANTIC_MH_PATH_MAX: cardinal = 4096u


export type TStarImport = struct
	qual: 		const ^char
	qual_len: 	size_t
	alias:		const ^char
	alias_len:	size_t
	unit_name: 	const ^char
	unit_len: 	size_t
	scope: 		pTSymbolTable
end

type TNameParts = struct
	text: 		array[16] of const ^char
	len: 		array[16] of size_t
	count: 		size_t
end


(** Analysis context *)
export type TSemanticContext = struct
	arena:			^Arena
	scope: 			pTSymbolTable	// current lexical scope
	source_path:	const ^char		// compiling .mc path (for .mh resolve)
	for_var_name:	const ^char		// nil when not analyzing a FOR body
	for_var_len:	size_t
	// NODE_FUNC_DECL / NODE_PROC_DECL / NODE_PROGRAM while analyzing its body (return type).
	enclosing_func: pNode
	package_path: 		const ^char
	package_path_len: 	size_t
	unit_name: 			const ^char
	unit_name_len: 		size_t
	stars: 				array[32] of TStarImport
	star_count: 		size_t
	range_nodes: 		^pNode 		// every a[i..j] seen while resolving
	range_count: 		size_t
	range_cap: 			size_t
	range_seq: 			int 		// next range_id; 0 means not accepted
	local_syms: 		^pTSymbol 	// locals defined in the body being analyzed
	local_count: 		size_t
	local_cap: 			size_t
	count_local_read:	bool 		// false when resolving a bare := target
	warn_unused_param:	bool 		// --unused-parameter
end

export type pTSemanticContext = ^TSemanticContext

(* Interim: struct return until VAR output parameters work in codegen *)
type TProcSymName = struct
	name:	const ^char
	length:	size_t
end

type TMethodChainHit = struct
	sym: 		pTSymbol
	owner: 		const ^char
	owner_len: 	size_t
	depth: 		size_t
	is_static: 	bool
end


(* One switch label already accepted. Character literals keep their token text. *)
type SwitchSeen = struct
	value: 		integer
	is_char:	bool
	text:		const ^char
	text_len:	size_t
end


(* One slot per procedure body, plus the module entry. *)
type TRecFrame = struct
	node: 		size_t
	next_edge: 	size_t
end

const MAX_REC_GRAPH = 256

type TRecGraph = struct
	decl: 			array[MAX_REC_GRAPH] of pNode
	count: 			size_t
	ctx: 			pTSemanticContext 		// set only while checking slice calls
	entry: 			pNode
	filling: 		bool
	edge_to: 		^size_t
	edge_at:		^pNode
	edge_start: 	array[MAX_REC_GRAPH] of size_t
	edge_count:		array[MAX_REC_GRAPH] of size_t
	edge_n:			size_t
	color:			array[MAX_REC_GRAPH] of integer
	frame:			array[MAX_REC_GRAPH] of TRecFrame
	frame_n: 		size_t
end


type pcchar = const ^char

(* forward declare semantic_resolve_expr *)
// recursive function semantic_type_of_designator(ctx: pTSemanticContext, n: pNode): pTType forward
// recursive function semantic_type_of_expr(ctx: pTSemanticContext, n: pNode): pTType forward
// function semantic_eval_const_expr(ctx: pTSemanticContext, n: pNode): integer forward
// function semantic_try_eval_const_expr(ctx: pTSemanticContext, n: pNode, out_val: ^integer, msg: ^pcchar): bool forward
// procedure semantic_resolve_expr(ctx: pTSemanticContext, n: pNode) forward
// procedure semantic_analyze_block_body(ctx: pTSemanticContext, block: pNode) forward
// function semantic_mangle_method(arena: ^Arena, owner: const ^char, owner_len: size_t,
// 	method: const ^char, method_len: size_t): ^char forward
// function semantic_proc_sym_name(ctx: pTSemanticContext, decl: pNode): TProcSymName forward
// function semantic_method_is_instance(ctx: pTSemanticContext, decl: pNode): bool forward
// procedure semantic_verify_method_self(ctx: pTSemanticContext, decl: pNode) forward
// function semantic_method_type_node(ctx: pTSemanticContext, ty: pTType): pNode forward
// function semantic_field_type_on(ctx: pTSemanticContext, recv_ty: pTType,
// 		fname: const ^char, flen: size_t): pTType forward
// function semantic_sym_is_method_value(ctx: pTSemanticContext, sym: pTSymbol): bool forward
// recursive function semantic_find_struct_member(st: pNode, name: const ^char, name_len: size_t): pNode forward
// function semantic_type_is_pointer(ty: pTType): bool forward


(**
* Fatal semantic error with source location from the node's token.
*)
export procedure semantic_error_at(n: pNode, msg: const ^char)
begin
	if n <> nil then
		node_print(n, 0)
		fprintf(stderr, "ERROR: line %d col %d: %s\n", n^.token.line, n^.token.column, msg)
	else
		fprintf(stderr, "ERROR: %s\n", msg)
	end
	exit(1)
end


(**
 * Merge use-site qualifiers (^ / CONST) onto an already-resolved base type.
 *)
function type_apply_use_qualifiers(ctx: pTSemanticContext, use_ty: pTType, resolved_base: pTType): pTType
begin
	var result: pTType = nil

	if resolved_base == nil then
		return nil
	end

	result := type_copy_shell(ctx^.arena, resolved_base)

	if use_ty <> nil and use_ty^.is_const then
		result^.is_const := true
	end

	if use_ty <> nil and use_ty^.is_pointer then
		result^.is_pointer := true
	end

	return result
end type_apply_use_qualifiers


(*
 * IMPORT AS: a .mh formal is spelled with the C name (Pair).
 * The unit bound that export under the alias (Point, c_name Pair),
 * Walkas the scope chain. First matching c_name wins.
 *)
function semantic_lookup_import_c_name(ctx: pTSemanticContext,
		name: const ^char, name_len: size_t): pTSymbol
begin
	var table: pTSymbolTable = nil
	var i: size_t = 0
	var sym: pTSymbol = nil

	if ctx == nil or name == nil or name_len == 0 then
		return nil
	end
	table := ctx^.scope
	while table <> nil do
		for i := 1 to table^.count do
			sym := table^.symbols[i - 1]
			if sym <> nil and sym^.c_name <> nil and sym^.c_name_len > 0 and
					semantic_names_equal(sym^.c_name, sym^.c_name_len,
						name, name_len) then
				return sym
			end
			if sym <> nil and sym^.mh_name <> nil and sym^.mh_name_len > 0 and
					semantic_names_equal(sym^.mh_name, sym^.mh_name_len,
						name, name_len) then
				return sym
			end
		end
		table := table^.parent
	end
	return nil
end semantic_lookup_import_c_name


(*
 * SET OF E. E is an enum declared in this unit.
 * Each enumerator value is distinct and in 0 .. 63.
 * Reads the body. Does not register the enumerators.
 *)
recursive procedure semantic_check_set_base(ctx: pTSemanticContext, elem: pTType, at: pNode)
begin
	var sym: pTSymbol = nil
	var decl: pNode = nil
	var en: pNode = nil
	var item: pNode = nil
	var i: size_t = 0
	var k: integer = 0
	var val: integer = 0
	var next_val: integer = 0
	var seen: array[64] of bool

	if elem == nil or elem^.is_set or elem^.is_array or elem^.is_pointer or
			elem^.name == nil or elem^.name_len == 0 then
		semantic_error_at(at, "semantic_check_set_base: set base must be an enum in this unit")
	end
	sym := symtab_lookup(ctx^.scope, elem^.name, elem^.name_len)
	if sym == nil or sym^.kind <> SYM_KIND_TYPE or sym^.decl == nil or
			sym^.decl^.kind <> NODE_TYPE_DECL then
		semantic_error_at(at, "semantic_check_set_base: set base must be an enum in this unit.")
	end
	decl := sym^.decl
	if decl^.type_decl.enum_type == nil or decl^.type_decl.enum_type^.kind <> NODE_ENUM_TYPE then
		semantic_error_at(at, "semantic_check_set_base: set base must be an enum in this unit.")
	end
	en := decl^.type_decl.enum_type
	if en^.enum_type.count == 0 then
		semantic_error_at(at, "semantic_check_set_base: set base has no enumerators")
	end

	for k := 0 to 63 do
		seen[k] := false
	end
	next_val := 0
	for i := 1 to en^.enum_type.count do
		item := en^.enum_type.elements[i - 1]
		if item == nil or item^.kind <> NODE_ENUM_ITEM then
			semantic_error_at(at, "semantic_check_set_base: set base must be an enum in this unit.")
		end
		if item^.enum_item.value_known then
			val := item^.enum_item.int_value
		elsif item^.enum_item.value <> nil then
			val := semantic_eval_const_expr(ctx, item^.enum_item.value)
		else
			val := next_val
		end
		if val < 0 or val > 63 then
			semantic_error_at(item, "semantic_check_set_base: set enumerator is outside 0 .. 63")
		end
		if seen[val] then
			semantic_error_at(item, "semantic_check_set_base: set enumerators are not distinct")
		end
		seen[val] := true
		next_val := val + 1
	end
end semantic_check_set_base


(*
 * The set view of a written type. One resolved_type step.
 * Nil when the type is not a set.
 *)
function semantic_set_view(ty: pTType): pTType
begin
	var seen: pTType = ty

	if seen == nil then
		return nil
	end
	if seen^.resolved_type <> nil and seen^.resolved_type^.is_set then
		seen := seen^.resolved_type
	elsif not seen^.is_set then
		return nil
	end
	if seen^.is_pointer or seen^.is_array then
		return nil
	end
	return seen
end semantic_set_view


(*
 * NODE_ENUM_TYPE for a resolved SET OF. Nil when the type has no enum body.
 * An imported enum uses the same check. Toke body holds every valued member.
 *)
function semantic_set_enum_body(ctx: pTSemanticContext, set_ty: pTType): pNode
begin
	var elem: pTType = nil
	var sym: pTSymbol = nil
	var decl: pNode = nil

	if ctx == nil or set_ty == nil or not set_ty^.is_set then
		return nil
	end
	elem := set_ty^.element_type
	if elem == nil or elem^.name == nil or elem^.name_len == 0 then
		return nil
	end
	sym := symtab_lookup(ctx^.scope, elem^.name, elem^.name_len)
	if sym == nil or sym^.kind <> SYM_KIND_TYPE or sym^.decl == nil then
		return nil
	end
	decl := sym^.decl
	if decl^.kind <> NODE_TYPE_DECL or decl^.type_decl.enum_type == nil then
		return nil
	end
	if decl^.type_decl.enum_type^.kind <> NODE_ENUM_TYPE then
		return nil
	end
	return decl^.type_decl.enum_type
end semantic_set_enum_body


(*
 * True when item is one of the enum body's member nodes.
 *)
function semantic_enum_owns(en: pNode, item: pNode): bool
begin
	var i: size_t = 0

	if en == nil or item == nil or en^.kind <> NODE_ENUM_TYPE then
		return false
	end
	for i := 1 to en^.enum_type.count do
		if en^.enum_type.elements[i - 1] == item then
			return true
		end
	end
	return false
end semantic_enum_owns


(*
 * Mark a brace as a SET OF constructor when expected is a set.
 * strict false skips an identifier that is not in scope yet.
 * A literal, another constant, or another enum's member is an error.
 * Repeats are legal. Empty is mask 0.
 *)
procedure semantic_note_set_ctor(ctx: pTSemanticContext, expr: pNode, expected: pTType, strict: bool)
begin
	var set_ty: pTType = nil
	var brace: pNode = nil
	var en: pNode = nil
	var elem: pNode = nil
	var id: pNode = nil
	var i: size_t = 0

	brace := semantic_unwrap_paren(expr)
	set_ty := semantic_set_view(expected)
	if set_ty == nil or brace == nil or brace^.kind <> NODE_ARRAY_LITERAL then
		return
	end
	brace^.array_literal.is_set_ctor := true
	if brace^.array_literal.count == 0 then
		return
	end
	en := semantic_set_enum_body(ctx, set_ty)
	if en == nil then
		semantic_error_at(brace, "semantic_note_set_ctor: set constructor needs the enum body")
	end
	if brace^.array_literal.elements == nil then
		semantic_error_at(brace, "semantic_note_set_ctor: internal error: missing elements")
	end
	for i := 1 to brace^.array_literal.count do
		elem := brace^.array_literal.elements[i - 1]
		id := semantic_unwrap_paren(elem)
		if (not strict) and id <> nil and id^.kind == NODE_IDENT and id^.resolved_sym == nil then
			continue
		end
		if id == nil or id^.kind <> NODE_IDENT or id^.resolved_sym == nil or
				id^.resolved_sym^.decl == nil or
				id^.resolved_sym^.decl^.kind <> NODE_ENUM_ITEM then
			semantic_error_at(elem,
				"semantic_note_set_ctor: set constructor element must be an enumerator of this set")
		end
		if not semantic_enum_owns(en, id^.resolved_sym^.decl) then
			semantic_error_at(elem,
				"semantic_note_set_ctor: set constructor elem is not a member of this set")
		end
	end
end semantic_note_set_ctor


(*
 * True when n, through parentheses, is a marked SET OF constructor.
 *)
function semantic_expr_is_set_ctor(n: pNode): bool
begin
	var brace: pNode = semantic_unwrap_paren(n)

	if brace == nil or brace^.kind <> NODE_ARRAY_LITERAL then
		return false
	end
	return brace^.array_literal.is_set_ctor
end semantic_expr_is_set_ctor


(*
 * A set value, a marked constructor, or + * - of those.
 *)
 recursive function semantic_expr_is_set_value(ctx: pTSemanticContext, n: pNode): bool
 begin
 	var bare: pNode = semantic_unwrap_paren(n)

 	if bare == nil then
 		return false
 	end
 	if semantic_expr_is_set_ctor(bare) then
 		return true
 	end
 	if semantic_set_view(semantic_type_of_expr(ctx, bare)) <> nil then
 		return true
 	end
 	if bare^.kind == NODE_BINARY and (bare^.binary.op == TOK_ADD or
 			bare^.binary.op == TOK_SUB or bare^.binary.op == TOK_MUL) then
 		return semantic_expr_is_set_value(ctx, bare^.binary.left) and
 			semantic_expr_is_set_value(ctx, bare^.binary.right)
 	end
 	return false
 end semantic_expr_is_set_value


(*
 * Same SET OF element. The const flag on the set value does not count.
 * A pointer is not a set.
 *)
function semantic_sets_same(a: pTType, b: pTType): bool
begin
	var av: pTType = semantic_set_view(a)
	var bv: pTType = semantic_set_view(b)
	var ae: pTType = nil
	var be: pTType = nil

	if av == nil or bv == nil then
		return false
	end
	ae := av^.element_type
	be := bv^.element_type
	if ae <> nil and ae^.resolved_type <> nil then
		ae := ae^.resolved_type
	end
	if be <> nil and be^.resolved_type <> nil then
		be := be^.resolved_type
	end
	return type_equals(ae, be)
end semantic_sets_same


(*
 * expected is a set. A brace is that set's constructor.
 * Any other value must be the same set. strict follows the caller.
 *)
recursive procedure semantic_require_same_set(ctx: pTSemanticContext, expected: pTType, expr: pNode, at: pNode)
begin
	var exp: pTType = semantic_set_view(expected)
	var strict: bool = false
	var bare:pNode = semantic_unwrap_paren(expr)

	if exp == nil or expr == nil then
		return
	end
	if bare <> nil and bare^.kind == NODE_BINARY and (bare^.binary.op == TOK_ADD or
			bare^.binary.op == TOK_SUB or bare^.binary.op == TOK_MUL) then
		semantic_require_same_set(ctx, exp, bare^.binary.left, at)
		semantic_require_same_set(ctx, exp, bare^.binary.right, at)
		return
	end
	if expr^.kind == NODE_BINARY and (expr^.binary.op == TOK_ADD or
			expr^.binary.op == TOK_SUB or expr^.binary.op == TOK_MUL) then
		semantic_require_same_set(ctx, exp, expr^.binary.left, at)
		semantic_require_same_set(ctx, exp, expr^.binary.right, at)
		return
	end
	if ctx <> nil and ctx^.enclosing_func <> nil then
		strict := true
	end
	semantic_note_set_ctor(ctx, expr, exp, strict)
	if semantic_expr_is_set_ctor(expr) then
		return
	end
	if semantic_sets_same(exp, semantic_type_of_expr(ctx, expr)) then
		return
	end
	semantic_error_at(at, "semantic_require_same_set: set types differ")
end semantic_require_same_set


(*
 * == and != o a set yield bool only when both sides are that same set.
 * A brace takes the other operand's set type. Integer == is unchanged.
 *)
procedure semantic_check_set_compare(ctx: pTSemanticContext, n: pNode)
begin
	var lt: pTType = nil
	var rt: pTType = nil
	var left_set: bool = false
	var right_set: bool = false

	if n == nil or n^.kind <> NODE_BINARY then
		return
	end
	if n^.binary.op <> TOK_EQ_EQ and n^.binary.op <> TOK_NOT_EQ then
		return
	end
	lt := semantic_type_of_expr(ctx, n^.binary.left)
	rt := semantic_type_of_expr(ctx, n^.binary.right)
	if semantic_set_view(lt) <> nil then
		semantic_require_same_set(ctx, lt, n^.binary.right, n)
	end
	if semantic_set_view(rt) <> nil then
		semantic_require_same_set(ctx, rt, n^.binary.left, n)
	end
	left_set := semantic_expr_is_set_value(ctx, n^.binary.left)
	right_set := semantic_expr_is_set_value(ctx, n^.binary.right)
	if not left_set and not right_set then
		return
	end
	if not left_set or not right_set then
		semantic_error_at(n, "semantic_check_set_compare: set types differ")
	end
	if semantic_set_view(lt) <> nil and semantic_set_view(rt) <> nil and
			not semantic_sets_same(lt, rt) then
		semantic_error_at(n, "semantic_check_set_compare: set types differ")
	end
end semantic_check_set_compare


(*
 * x IN s. x is an enumerator of the set's enum, or a value of that enum.
 * An enumerator stays typed integer, so the decl is the test.
 *)
procedure semantic_check_set_member(ctx: pTSemanticContext, expr: pNode, set_ty: pTType, at: pNode)
begin
	var bare: pNode = nil
	var en: pNode = nil
	var elem: pTType = nil
	var view: pTType = semantic_set_view(set_ty)

	if view == nil then
		semantic_error_at(at, "semantic_check_set_member: IN requires a set")
	end
	en := semantic_set_enum_body(ctx, view)
	bare := semantic_unwrap_paren(expr)
	if bare <> nil and bare^.kind == NODE_IDENT and bare^.resolved_sym <> nil and
			bare^.resolved_sym^.decl <> nil and
			bare^.resolved_sym^.decl^.kind == NODE_ENUM_ITEM then
		if en <> nil and semantic_enum_owns(en, bare^.resolved_sym^.decl) then
			return
		end
		semantic_error_at(at, "semantic_check_set_member: element is not a member of this set")
	end
	elem := view^.element_type
	if elem <> nil and elem^.resolved_type <> nil then
		elem := elem^.resolved_type
	end
	if semantic_types_same(semantic_type_of_expr(ctx, expr), elem) then
		return
	end
	semantic_error_at(at, "semantic_check_set_member: element is not a member of this set")
end semantic_check_set_member


(*
 * + is union, * is intersection, - is difference. A brace takes the other
 * operand's set type. |, &, and the relational operators are not set operators.
 * Integer + * - stay arithmetic.
 *)
procedure semantic_check_set_op(ctx: pTSemanticContext, n: pNode)
begin
	var op: TokenKind
	var lt: pTType = nil
	var rt: pTType = nil
	var left_set: bool = false
	var right_set: bool = false

	if n == nil or n^.kind <> NODE_BINARY then
		return
	end
	op := n^.binary.op
	lt := semantic_type_of_expr(ctx, n^.binary.left)
	rt := semantic_type_of_expr(ctx, n^.binary.right)

	if op == TOK_KEYWORD_IN then
		if semantic_set_view(rt) == nil then
			semantic_error_at(n, "semantic_check_set_op: IN requires a set")
		end
		semantic_check_set_member(ctx, n^.binary.left, rt, n)
		return
	end

	if op == TOK_LESS or op == TOK_LESS_EQ or op == TOK_GREATER or
			op == TOK_GREATER_EQ or op == TOK_BITWISE_OR or op == TOK_BITWISE_AND then
		if semantic_set_view(lt) <> nil or semantic_set_view(rt) <> nil or
				semantic_expr_is_set_ctor(n^.binary.left) or
				semantic_expr_is_set_ctor(n.binary.right) then
			semantic_error_at(n, "semantic_check_set_op: this operator is not allowed on a set")
		end
		return
	end

	if op <> TOK_ADD and op <> TOK_SUB and op <> TOK_MUL then
		return
	end
	if semantic_set_view(lt) <> nil then
		semantic_require_same_set(ctx, lt, n^.binary.right, n)
	end
	if semantic_set_view(rt) <> nil then
		semantic_require_same_set(ctx, rt, n^.binary.left, n)
	end
	left_set := semantic_expr_is_set_value(ctx, n^.binary.left)
	right_set := semantic_expr_is_set_value(ctx, n^.binary.right)
	if not left_set and not right_set then
		return
	end
	if not left_set or not right_set then
		semantic_error_at(n, "semantic_check_set_op: set types differ")
	end
	if semantic_set_view(lt) <> nil and semantic_set_view(rt) <> nil and
			not semantic_sets_same(lt, rt) then
		semantic_error_at(n, "semantic_check_set_op: set types differ")
	end
end semantic_check_set_op


(*
 * Resolve type TType tree to its concrete form; return a new TType copy.
 * at = AST node for error location (may be nil).
 *)
recursive function semantic_resolve_type_inner(ctx: pTSemanticContext, ty: pTType, depth: size_t, at: pNode): pTType
begin
	var elem: pTType = nil
	var result: pTType = nil
	var sym: pTSymbol = nil
	var base: pTType = nil
	var resolved_base: pTType = nil

	if ty == nil then
		return nil
	end

	if depth > 64 then
		semantic_error_at(at, "semantic_resolve_type_inner: circular type alias")
	end

	if ty^.is_set and ty^.element_type <> nil then
		elem := semantic_resolve_type_inner(ctx, ty^.element_type, depth + 1, at)
		semantic_check_set_base(ctx, elem, at)
		result := type_copy_shell(ctx^.arena, ty)
		result^.element_type := elem
		return result
	end

	// ARRAY[N] of T or T[] (N may still be size_expr until folded)
	if ty^.is_array and ty^.element_type <> nil then
		elem := semantic_resolve_type_inner(ctx, ty^.element_type, depth, at)
		if elem <> nil and elem^.is_set then
			semantic_error_at(at, "semantic_resolve_type_inner: array of a set is not implemented")
		end

		if ty^.size_expr <> nil then
			var sz: integer = 0
			sz := semantic_eval_const_expr(ctx, ty^.size_expr as pNode)
			if sz < 0 then
				semantic_error_at(at, "semantic_resolve_type_inner: array size must be non-negative")
			end
			ty^.array_size 	:= sz as size_t
			ty^.size_expr 	:= nil
		end

		result := type_copy_shell(ctx^.arena, ty)
		result^.element_type := elem
		return result
	end

	// // User TYPE name (not a grammar builtin)
	// if ty^.name <> nil and ty^.name_len > 0 and not type_is_builtin_name(ty^.name, ty^.name_len) then
	// 	sym := symtab_lookup(ctx^.scope, ty^.name, ty^.name_len)
	// 	if sym == nil then
	// 		// Opaque C type (FILE, size_t, ...) -- not insymtab until EXTERN/IMPORT TYPE
	// 		return type_copy_shell(ctx^.arena, ty)
	// 		// semantic_error_at(at, "semantic_resolve_type_inner: unknown type")
	// 	elsif sym^.kind <> SYM_KIND_TYPE then
	if ty^.name <> nil and ty^.name_len > 0 and not type_is_builtin_name(ty^.name, ty^.name_len) then
		sym := nil
		if semantic_text_has(ty^.name, ty^.name_len, '.') then
			sym := semantic_star_export_named(ctx, ty^.name, ty^.name_len)
			if sym == nil or sym^.kind <> SYM_KIND_TYPE then
				semantic_error_at(at, "semantic_resolve_type_inner: unknown type")
			end
		else
			sym := symtab_lookup(ctx^.scope, ty^.name, ty^.name_len)
		end
		if sym == nil then
			sym := semantic_lookup_import_c_name(ctx, ty^.name, ty^.name_len)
		end
		if sym == nil then
			// Multi-word C spellings (long long, unsigned int) -- prelude extras.
			// Single-word names must be IMPORT / EXTERN TYPE/ a TYPE decl.
			var i: size_t = 0
			var is_compound: bool = false
			while i < ty^.name_len do
				if ty^.name[i] == ' ' then
					is_compound := true
					break
				end
				i := i + 1
			end
			if not is_compound then
				semantic_error_at(at, "semantic_resolve_type_inner: unknown type")
			end
			return type_copy_shell(ctx^.arena, ty)
		elsif sym^.kind <> SYM_KIND_TYPE then
			if sym^.kind == SYM_KIND_IMPORT then
				return type_copy_shell(ctx^.arena, ty)
			end
			semantic_error_at(at, "semantic_resolve_type_inner: identifier is not a type")
		end

		// STRUCT / method TYPE: leaf record name -- never chase symbol_type
		if sym^.decl <> nil and sym^.decl^.kind == NODE_TYPE_DECL then
			if sym^.decl^.type_decl.is_forward or
					sym^.decl^.type_decl.struct_body <> nil or
					sym^.decl^.type_decl.method_type <> nil or
					sym^.decl^.type_decl.enum_type <> nil then
				resolved_base := type_create_named(ctx^.arena, sym^.name, sym^.name_len)
				return type_apply_use_qualifiers(ctx, ty, resolved_base)
			end
		end

		// Opaque type from .mh import: name only, no layout - do not chase symbol_type
		if sym^.decl <> nil and sym^.decl^.kind == NODE_IMPORT_ITEM then
			if sym^.symbol_type <> nil then
				resolved_base := type_copy_shell(ctx^.arena, sym^.symbol_type)
				return type_apply_use_qualifiers(ctx, ty, resolved_base)
			end
			resolved_base := type_create_named(ctx^.arena, sym^.name, sym^.name_len)
			return type_apply_use_qualifiers(ctx, ty, resolved_base)
		end

		base := sym^.symbol_type
		if base == nil then
			if sym^.decl <> nil and sym^.decl^.kind == NODE_TYPE_DECL and		\
					sym^.decl^.type_decl.is_extern then
				resolved_base := type_create_named(ctx^.arena, sym^.name, sym^.name_len)
				return type_apply_use_qualifiers(ctx, ty, resolved_base)
			end
			// if sym^.decl <> nil and sym^.decl^.kind == NODE_IMPORT_ITEM then
			// 	resolved_base := type_create_named(ctx^.arena, sym^.name, sym^.name_len)
			// 	return type_apply_use_qualifiers(ctx, ty, resolved_base)
			// end
			semantic_error_at(at, "semantic_resolve_type_inner: TYPE has no defined_type")
		end

		resolved_base := semantic_resolve_type_inner(ctx, base, depth + 1, at)
		return type_apply_use_qualifiers(ctx, ty, resolved_base)
	end

	// // Builtin (integer, char, ...) or opaque C name (FILE, long long, ...)
	// return type_copy_shell(ctx^.arena, ty)
	// Builtin (integer, char, ...) or multi-word C spelling (long long, ...)
	return type_copy_shell(ctx^.arena, ty)
end semantic_resolve_type_inner


(*
 * IMPORT AS: the use site keeps its TMod-c name. c_name is the C spelling.
 *)
recursive procedure semantic_stamp_c_name(ctx: pTSemanticContext, ty: pTType)
begin
	var sym: pTSymbol = nil

	if ctx == nil or ty == nil then
		return
	end
	if ty^.is_array and ty^.element_type <> nil then
		semantic_stamp_c_name(ctx, ty^.element_type)
		return
	end
	if ty^.name == nil or ty^.name_len == 0 then
		return
	end
	if type_is_builtin_name(ty^.name, ty^.name_len) then
		return
	end
	if semantic_text_has(ty^.name, ty^.name_len, '.') then
		sym := semantic_star_export_named(ctx, ty^.name, ty^.name_len)
		if sym <> nil and sym^.c_name <> nil and sym^.c_name_len > 0 then
			ty^.c_name := sym^.c_name
			ty^.c_name_len := sym^.c_name_len
		end
		return
	end
	sym := symtab_lookup(ctx^.scope, ty^.name, ty^.name_len)
	if sym == nil or sym^.c_name == nil or sym^.c_name_len == 0 then
		return
	end
	ty^.c_name := sym^.c_name
	ty^.c_name_len := sym^.c_name_len
end semantic_stamp_c_name


(**
 * Resolve ty in place; sets ty^.resolved_type (idempotent).
 *)
recursive procedure semantic_resolve_type(ctx: pTSemanticContext, ty: pTType, at: pNode)
begin
	if ty == nil then
		return
	end

	if ty^.resolved_type <> nil then
		return
	end

	ty^.resolved_type := semantic_resolve_type_inner(ctx, ty, 0, at)
	semantic_stamp_c_name(ctx, ty)
end semantic_resolve_type


(**
 * Name equality (reuse enum style)
 *)
function semantic_names_equal(a: const ^char, a_len: size_t, b: const ^char, b_len: size_t): bool
begin
	if a == nil or b == nil or a_len <> b_len then
		return false
	end
	return memcmp(a, b, a_len) == 0
end semantic_names_equal


(**
 * Struct body for a type name
 *)
function semantic_struct_body_named(ctx: pTSemanticContext, name: const ^char, name_len: size_t): pNode
begin
	var sym: pTSymbol = nil

	if ctx == nil or name == nil or name_len == 0 then
		return nil
	end
	sym := symtab_lookup(ctx^.scope, name, name_len)
	if (sym == nil or sym^.kind <> SYM_KIND_TYPE) and ctx^.star_count > 0 then
		var i: size_t = 0
		for i := 1 to ctx^.star_count do
			sym := symtab_lookup_current(ctx^.stars[i - 1].scope, name, name_len)
			if sym <> nil and sym^.kind == SYM_KIND_TYPE then
				break
			end
			sym := nil
		end
	end
	if sym == nil or sym^.kind <> SYM_KIND_TYPE or sym^.decl == nil then
		return nil
	end
	if sym^.decl^.kind <> NODE_TYPE_DECL then
		return nil
	end
	return sym^.decl^.type_decl.struct_body
end semantic_struct_body_named


(**
 * Strip pointer layers (for ^Child formals later; harmless now)
 *)
// Saving for later use.

// function semantic_type_strip_pointers(ty: pTType): pTType
// begin
// 	while ty <> nil and ty^.is_pointer do
// 		// named pointer: ^T => look up T by name; element_type if present
// 		if ty^.element_type <> nil then
// 			ty := ty^.element_type
// 		elsif ty^.name <> nil and ty^.name_len > 0 then
// 			// leave as named; caller resolves via name
// 			return ty
// 		else
// 			return ty
// 		end
// 	end
// 	return ty
// end semantic_type_strip_pointers


(**
 * Struct body of type 
 *)
function semantic_struct_body_of_type(ctx: pTSemanticContext, body_type: pTType): pNode
begin
	var ty: pTType = body_type

	if ty == nil then
		return nil
	end

	// chase aliases
	if ty^.resolved_type <> nil then
		ty := ty^.resolved_type
	end
	if ty^.name == nil or ty^.name_len == 0 then
		return nil
	end
	return semantic_struct_body_named(ctx, ty^.name, ty^.name_len)
end semantic_struct_body_of_type


(**
 * By-value EXTENDS upcast distance.
 * Returns N >= 1 if *actual* may be used where *expected is required by
 * walking N synthetic ".base" members (option A layout).
 * Returns 0 if same type, not both named structs, pointer/array, or not an ancestor.
 *)
function semantic_extends_upcast_depth(ctx: pTSemanticContext, actual_type: pTType, expected_type: pTType): size_t
begin
	var st: pNode = nil
	var depth: size_t = 0
	var parent_ty: pTType = nil
	var actual: pTType = actual_type
	var expected: pTType = expected_type

	if ctx == nil or actual == nil or expected == nil then
		return 0
	end
	if actual^.resolved_type <> nil then
		actual := actual^.resolved_type
	end
	if expected^.resolved_type <> nil then
		expected := expected^.resolved_type
	end

	// v1: by-value only (pointer / REF upcast later)
	// both pointers: walk pointee names (still on TType.name). mixed: no
	if actual^.is_pointer <> expected^.is_pointer then
		return 0
	end
	if actual^.is_array or expected^.is_array then
		return 0
	end
	if actual^.name == nil or actual^.name_len == 0 then
		return 0
	end
	if expected^.name == nil or expected^.name_len == 0 then
		return 0
	end
	if semantic_names_equal(actual^.name, actual^.name_len, 
				expected^.name, expected^.name_len) then
		return 0
	end
	st := semantic_struct_body_of_type(ctx, actual)
	if st == nil then
		return 0
	end
	depth := 0
	while st <> nil and st^.struct_decl.extends_type <> nil do
		parent_ty := st^.struct_decl.extends_type
		depth := depth + 1
		if parent_ty^.name <> nil and semantic_names_equal(parent_ty^.name, parent_ty^.name_len,
				expected^.name, expected^.name_len) then
			return depth
		end
		st := semantic_struct_body_of_type(ctx, parent_ty)
	end
	return 0
end semantic_extends_upcast_depth


(**
 * If expr's type exrends expected, record upcast_depth on *expr* for codegen.
 * Does not error on mismatch (assignability still soft elsewhere).
 *)
procedure semantic_maybe_upcast(ctx: pTSemanticContext, expr: pNode, expected: pTType)
begin
	var actual: pTType = nil
	var d: size_t = 0

	if ctx == nil or expr == nil or expected == nil then
		return
	end
	actual := semantic_type_of_expr(ctx, expr)
	if actual == nil then
		return
	end
	d := semantic_extends_upcast_depth(ctx, actual, expected)
	if d > 0 then
		expr^.upcast_depth := d
		expr^.upcast_ptr := semantic_type_is_pointer(actual)
	end
end semantic_maybe_upcast


(**
 * Pointer at the use type or its resolved_type. Do not chase first
 * (^Child would become Child).
 *)
function semantic_type_is_pointer(ty: pTType): bool
begin
	if ty == nil then
		return false
	end
	if ty^.is_pointer then
		return true
	end
	if ty^.resolved_type <> nil and ty^.resolved_type^.is_pointer then
		return true
	end
	return false
end semantic_type_is_pointer


(**
 * Pointer-to-array (Oberon p[i] peel). Not array-of-pointer (^char[] argv).
 *)
function semantic_type_is_pointer_to_array(ty: pTType): bool
begin
	var t: pTType = ty

	if t == nil then
		return false
	end
	if not t^.is_pointer then
		if t^.resolved_type == nil or not t^.resolved_type^.is_pointer then
			return false
		end
		t := t^.resolved_type
	end
	if t^.is_array then
		return true
	end
	if t^.resolved_type <> nil and t^.resolved_type^.is_array then
		return true
	end
	return false
end semantic_type_is_pointer_to_array


(**
 * Array view of a formal or actual. One resolved_type step.
 * A written integer[] is already is_array. An alias keeps the array
 * on resolved_type. ^array[] of T is is_pointer on that view.
 ^char[] is an array of pointers and is not.
 *)
function semantic_array_param_view(ty: pTType): pTType
begin
	if ty == nil then
		return nil
	end
	if ty^.is_array and ty^.element_type <> nil then
		return ty
	end
	if ty^.resolved_type <> nil and ty^.resolved_type^.is_array and
			ty^.resolved_type^.element_type <> nil and
			not ty^.resolved_type^.is_pointer then
		return ty^.resolved_type
	end
	return nil
end semantic_array_param_view


(**
 * Open-array slice: is_slice, and not a pointer-to-array.
 * array[0] is array_size 0 and is_slice false.
 *)
function semantic_type_is_open_slice(ty: pTType): bool
begin
	var view: pTType = nil

	view := semantic_array_param_view(ty)
	if view == nil or view^.is_pointer or not view^.is_slice then
		return false
	end
	return true
end semantic_type_is_open_slice


(*
 * Folded element count of a complete array, or -1.
 *)
function semantic_fixed_array_count(ty: pTType): int
begin
	var view: pTType = nil

	view := semantic_array_param_view(ty)
	if view == nil or view^.is_pointer or 
			view^.is_slice or view^.is_incomplete then
		return -1
	end
	return view^.array_size as int
end semantic_fixed_array_count


(**
 * Bare parameter name. Parens only. Not s[i], s.field, or s^.
 *)
function semantic_bare_param(d: pNode): pNode
begin
	var dn: pNode = d

	while dn <> nil and dn^.kind == NODE_PAREN do
		dn := dn^.paren.expr
	end
	if dn == nil or dn^.kind <> NODE_IDENT then
		return nil
	end
	if dn^.resolved_sym <> nil and dn^.resolved_sym^.kind == SYM_KIND_PARAM and
			dn^.resolved_sym^.decl <> nil and
			dn^.resolved_sym^.decl^.kind == NODE_PARAM then
		return dn^.resolved_sym^.decl
	end
	return nil
end semantic_bare_param


function semantic_bare_slice_param(d: pNode): pNode
begin
	var p: pNode = nil

	p := semantic_bare_param(d)
	if p == nil or p^.param.param_type == nil then
		return nil
	end
	if not semantic_type_is_open_slice(p^.param.param_type) then
		return nil
	end
	return p
end semantic_bare_slice_param


(*
 * Brace-initialized array of T stays a C array. It has no .ptr or .length.
 *)
function semantic_decl_is_brace_array(decl: pNode): bool
begin
	if decl == nil then
		return false
	end
	if decl^.kind <> NODE_VAR_ITEM and decl^.kind <> NODE_CONST_ITEM and
			decl^.kind <> NODE_LET_ITEM then
		return false
	end
	if decl^.var_item.initializer == nil then
		return false
	end
	return decl^.var_item.initializer^.kind == NODE_ARRAY_LITERAL
end semantic_decl_is_brace_array


(*
 * Bare slice variable, through parentheses. Not a formal. Not a brace list.
 *)
function semantic_slice_value_ident(d: pNode): pNode
begin
	var sym: pTSymbol = nil

	while d <> nil and d^.kind == NODE_PAREN do
		d := d^.paren.expr
	end
	if d == nil or d^.kind <> NODE_IDENT or d^.resolved_sym == nil then
		return nil
	end
	sym :=  d^.resolved_sym
	if sym^.kind <> SYM_KIND_VAR and sym^.kind <> SYM_KIND_LET and
			sym^.kind <> SYM_KIND_CONST then
		return nil
	end
	if not semantic_type_is_open_slice(sym^.symbol_type) then
		return nil
	end
	if semantic_decl_is_brace_array(sym^.decl) then
		return nil
	end
	return d
end semantic_slice_value_ident


(*
 * Field whose C object is the slice struct, through parentheses.
 * Not a flexible member. Not a slice of an array.
 *)
function semantic_slice_value_field(d: pNode): pNode
begin
	while d <> nil and d^.kind == NODE_PAREN do
		d := d^.paren.expr
	end
	if d == nil or d^.kind <> NODE_FIELD_ACCESS then
		return nil
	end
	if not d^.field_access.is_slice_value then
		return nil
	end
	return d
end semantic_slice_value_field


(*
 * Slice variable or slice field. Not a formal. Not a brace list.
 *)
function semantic_slice_value_object(d: pNode): pNode
begin
	var found: pNode = nil

	found := semantic_slice_value_ident(d)
	if found <> nil then
		return found
	end
	return semantic_slice_value_field(d)
end semantic_slice_value_object


(*
 * One array level under a slice. A fixed array[n] of a non-array,
 * or a slice of a non-array. Deeper nesting is not this.
 *)
function semantic_slice_elem_one(elem: pTType): bool
begin
	if elem == nil then
		return false
	end
	if not elem^.is_array then
		return true
	end
	if elem^.is_incomplete or elem^.is_pointer then
		return false
	end
	if elem^.element_type == nil or elem^.element_type^.is_array then
		return false
	end
	return true
end semantic_slice_elem_one


(*
 * Expression whose C object is the slice struct.
 * A variable, a field, or an index that yields a slice.
 * Not a formal.
 *)
function semantic_expr_is_slice_struct(e: pNode): bool
begin
	while e <> nil and e^.kind == NODE_PAREN do
		e := e^.paren.expr
	end
	if e == nil or semantic_bare_slice_param(e) <> nil then
		return false
	end
	if semantic_slice_value_object(e) <> nil then
		return true
	end
	if e^.kind == NODE_ARRAY_INDEX and e^.array_index.slice_result then
		return true
	end
	return false
end semantic_expr_is_slice_struct


(*
 * Call, through parentheses, whose result is the slice struct.
 * A formal is not this. The C parameter is already the pointer.
 *)
function semantic_call_base_is_slice(ctx: pTSemanticContext, e: pNode): bool
begin
	while e <> nil and e^.kind == NODE_PAREN do
		e := e^.paren.expr
	end
	if e == nil or e^.kind <> NODE_CALL then
		return false
	end
	return semantic_slice_value_type(semantic_type_of_expr(ctx, e)) <> nil
end semantic_call_base_is_slice


(*
 * Slice value that lowers to the named struct.
 * Nil for a formal's pointer-to-array, a fixed array, and a slice
 * nested more than one level.
 *)
function semantic_slice_value_type(ty: pTType): pTType
begin
	var view: pTType = nil

	view := semantic_array_param_view(ty)
	if view == nil or view^.is_pointer or not view^.is_slice then
		return nil
	end
	if not semantic_slice_elem_one(view^.element_type) then
		return nil
	end
	return view
end semantic_slice_value_type


(*
 * Expression that is already the two-word struct.
 * A bare slice varialbe, a slice field, a call whose result is that struct,
 * or a slice formal.
 *)
function semantic_slice_value_expr(ctx: pTSemanticContext, e: pNode): bool
begin
	var ty: pTType = nil

	while e <> nil and e^.kind == NODE_PAREN do
		e := e^.paren.expr
	end
	if e == nil then
		return false
	end
	if semantic_expr_is_slice_struct(e) then
		return true
	end
	if semantic_bare_slice_param(e) <> nil then
		return true
	end
	if e^.kind <> NODE_CALL then
		return false
	end
	ty := semantic_type_of_expr(ctx, e)
	return semantic_slice_value_type(ty) <> nil
end semantic_slice_value_expr


(*
 * a[i..]] copied into a slice value. Sets range_id so the range is kept.
 * A const base matches a const element. A mutable base matches a plain element.
 * A slice value is a base. The address is that value's pointer
 *)
function semantic_accept_range_value(ctx: pTSemanticContext, dest: pTType, expr: pNode): bool
begin
	var rng: pNode = expr
	var elem: pTType = nil
	var base_const: bool = false

	while rng <> nil and rng^.kind == NODE_PAREN do
		rng := rng^.paren.expr
	end
	if rng == nil or rng^.kind <> NODE_ARRAY_INDEX or
			(rng^.array_index.range_end == nil and
				not rng^.array_index.range_to_end) then
		return false
	end
	if dest == nil or dest^.element_type == nil then
		return false
	end
	elem := semantic_range_element(ctx, rng^.array_index.array_)
	if elem == nil then
		semantic_error_at(rng,
			"semantic_accept_range_value: index range base cannot be indexed")
	end
	if not semantic_range_elem_match(ctx, elem, dest^.element_type) then
		semantic_error_at(rng,
			"semantic_accept_range_value: index range element does not match this slice")
	end
	base_const := semantic_range_base_const(rng^.array_index.array_, elem)
	if base_const and not dest^.element_type^.is_const then
		semantic_error_at(rng,
			"semantic_accept_range_value: const index range requires a const slice")
	end
	if not base_const and dest^.element_type^.is_const then
		semantic_error_at(rng,
			"semantic_accept_range_value: mutable index range cannot match a const slice")
	end
	ctx^.range_seq := ctx^.range_seq + 1
	rng^.array_index.range_id := ctx^.range_seq
	rng^.array_index.range_elem := elem
	return true
end semantic_accept_range_value


(*
 * The two words match. Slice-level const is not part of the value.
 * Element const must match.
 *)
function semantic_slice_copy_match(ctx: pTSemanticContext, a: pTType, b: pTType): bool
begin
	if a == nil or b == nil or a^.element_type == nil or b^.element_type == nil then
		return false
	end
	if not semantic_range_elem_match(ctx, a^.element_type, b^.element_type) then
		return false
	end
	return a^.element_type^.is_const == b^.element_type^.is_const
end semantic_slice_copy_match


(*
 * const array[] of T freezes the pointer and the count. 
 * array[] of const T freezes the elements.
 * s[] is not a separate assignment target.
 *)
procedure semantic_forbid_slice_const_write(ctx: pTSemanticContext, lhs: pNode)
begin
	var d: pNode = lhs
	var ty: pTType = nil
	var view: pTType = nil

	while d <> nil and d^.kind == NODE_PAREN do
		d := d^.paren.expr
	end
	if d == nil then
		return
	end
	if semantic_expr_is_slice_struct(d) then
		view := semantic_slice_value_type(semantic_type_of_expr(ctx, d))
		if view <> nil and view^.is_const then
			semantic_error_at(lhs,
				"semantic_forbid_slice_const_write: const slice cannot be assigned")
		end
		return
	end
	if d^.kind <> NODE_ARRAY_INDEX or d^.array_index.range_end <> nil or
			d^.array_index.range_to_end then
		return
	end
	if d^.array_index.index == nil then
	if semantic_expr_is_slice_struct(d^.array_index.array_) then
			semantic_error_at(lhs,
				"semantic_forbid_slice_const_write: slice pointer is not assignable")
		end
		return
	end
	ty := semantic_type_of_designator(ctx, d^.array_index.array_)
	view := semantic_array_param_view(ty)
	if view <> nil and view^.is_slice and view^.element_type <> nil and
			view^.element_type^.is_const then
		semantic_error_at(lhs, 
			"semantic_forbid_slice_const_write: const slice element cannot be assigned")
	end
end semantic_forbid_slice_const_write


(*
 * array[n] of T, including N = 0. A name, through parentheses.
 * var, let, const, or a formal. NOt a field, an index, ^T, string, or array[*]
 *)
function semantic_fixed_array_name(e: pNode): pNode
begin
	var sym: pTSymbol = nil

	while e <> nil and e^.kind == NODE_PAREN do
		e := e^.paren.expr
	end
	if e == nil or e^.kind <> NODE_IDENT or e^.resolved_sym == nil then
		return nil
	end
	sym := e^.resolved_sym
	if sym^.kind <> SYM_KIND_VAR and sym^.kind <> SYM_KIND_LET and
			sym^.kind <> SYM_KIND_CONST and sym^.kind <> SYM_KIND_PARAM then
		return nil
	end
	if semantic_fixed_array_count(sym^.symbol_type) < 0 then
		return nil
	end
	return e
end semantic_fixed_array_name


(*
 * Copy that name into a slice. A const array matches array[] of const T.
 *)
function semantic_accept_fixed_array(ctx: pTSemanticContext, dest: pTType,
		expr: pNode): bool
begin
	var id: pNode = nil
	var view: pTType = nil
	var elem: pTType = nil
	var base_const: bool = false

	id := semantic_fixed_array_name(expr)
	if id == nil or dest == nil or dest^.element_type == nil then
		return false
	end
	view := semantic_array_param_view(id^.resolved_sym^.symbol_type)
	if view == nil or view^.element_type == nil then
		return false
	end
	elem := view^.element_type
	if view^.is_const and not elem^.is_const then
		elem := type_copy_shell(ctx^.arena, elem)
		elem^.is_const := true
	end
	if not semantic_range_elem_match(ctx, elem, dest^.element_type) then
		semantic_error_at(expr,
			"semantic_accept_fixed_array: array element does not match this slice")
	end
	base_const := semantic_range_base_const(id, elem)
	if base_const and not dest^.element_type^.is_const then
		semantic_error_at(expr,
			"semantic_accept_fixed_array: const array requires a const slice")
	end
	if not base_const and dest^.element_type^.is_const then
		semantic_error_at(expr,
			"semantic_accept_fixed_array: mutable array cannot match a const slice")
	end
	return true
end semantic_accept_fixed_array


(*
 * := and return copy the struct. A formal packs into that struct.
 * A whole array[N] of T builds { name, N }
 * A copy that outlives its storage is rejected. A returned local is rejected.
 * A formal stored outside its procedure is rejected at the call.
 *)


(* 
 * True when this symbol is not in the unit scope.
 * A formal is local. A file-scope name is not.
 *)
function semantic_symbol_is_local(ctx: pTSemanticContext, sym: pTSymbol): bool
begin
	var table: pTSymbolTable = nil
	var found: pTSymbol = nil

	if ctx == nil or sym == nil or sym^.name == nil or sym^.name_len == 0 then
		return false
	end
	table := ctx^.scope
	while table <> nil and table^.parent <> nil do
		table := table^.parent
	end
	found := symtab_lookup_current(table, sym^.name, sym^.name_len)
	if found == sym then
		return false
	end
	return true
end seantic_symbol_is_local


(*
 * The slice storage is an automatic array of this function.
 * A marked slice carries that fact. A formal does not, until it is reseated.
 * A call does when any argument, including the receiver, does.
 *)
recursive function semantic_slice_points_local(ctx: pTSemanticContext, e: pNode): bool
begin
	var sym: pTSymbol = nil
	var i: size_t = 0

	while e <> nil and e^.kind == NODE_PAREN do
		e := e^.paren.expr
	end
	if e == nil then
		return false
	end
	if e^.kind == NODE_IDENT then
		sym := e^.resolved_sym
		if sym == nil then
			return false
		end
		if sym^.slice_local then
			return true
		end
		if sym^.kind == SYM_KIND_PARAM then
			return false
		end
		if sym^.kind <> SYM_KIND_VAR and sym^.kind <> SYM_KIND_LET and
				sym^.kind <> SYM_KIND_CONST then
			return false
		end
		if semantic_fixed_array_count(sym^.symbol_type) < 0 then
			return false
		end
		if semantic_fixed_array_count(sym^.symbol_type) < 0 then
			return false
		end
		return semantic_symbol_is_local(ctx, sym)
	end
	if e^.kind == NODE_ARRAY_INDEX and (e^.array_index.range_end <> nil or
			e^.array_index.range_to_end) then
		return semantic_slice_points_local(ctx, e^.array_index.array_)
	end
	if e^.kind == NODE_CALL then
		if semantic_slice_points_local(ctx, e^.call.receiver_expr) then
			return true
		end
		if e^.call.argc > 0 and e^.call.args <> nil then
			for i := 1 to e^.call.argc do
				if semantic_slice_points_local(ctx, e^.call.args[i - 1]) then
					return true
				end
			end
		end
		return false
	end
	return false
end semantic_slice_points_local


(*
 * Scope that defines this symbol, walking outward from the current block.
 *)
function semantic_symbol_scope(ctx: pTSemanticContext, sym: pTSymbol): pTSymbolTable
begin
	var table: pTSymbolTable = nil
	var found: pTSymbol = nil

	if ctx == nil or sym == nil or sym^.name == nil or sym^.name_len == 0 then
		return nil
	end
	table := ctx^.scope
	while table <> nil do
		found := symtab_lookup_current(table, sym^.name, sym^.name_len)
		if found == sym then
			return table
		end
		table := table^.parent
	end
	return nil
end semantic_symbol_scope


(*
 * True when outer is a strict ancestor of inner.
 *)
function semantic_scope_encloses(outer: pTSymbolTable, inner: pTSymbolTable): bool
begin
	var table: pTSymbolTable = nil

	if outer == nil or inner == nil then
		return false
	end
	table := inner^.parent
	while table <> nil do
		if table == outer then
			return true
		end
		table := table^.parent
	end
	return false
end semantic_scope_encloses


(*
 * The shorter-lived of two scopes. Nil is the absent one.
 *)
function semantic_narrower_scope(a: pTSymbolTable, b: pTSymbolTable): pTSymbolTable
begin
	if a == nil then
		return b
	end
	if b == nil then
		return a
	end
	if semantic_scope_encloses(a, b) then
		return b
	end
	return a
end semantic_narrower_scope


(*
 * Defining scope of the automatic array this slice names.
 * Nil when the value does not point at one.
 *)
recursive function semantic_slice_source_scope(ctx: pTSemanticContext, e: pNode): pTSymbolTable
begin
	var sym: pTSymbol = nil
	var found: pTSymbolTable = nil
	var inner: pTSymbolTable = nil
	var i: size_t = 0

	while e <> nil and e^.kind == NODE_PAREN do
		e := e^.paren.expr
	end
	if e == nil then
		return nil
	end
	if e^.kind == NODE_IDENT then
		sym := e^.resolved_sym
		if sym == nil then
			return nil
		end
		if sym^.slice_local then
			return semantic_symbol_scope(ctx, sym)
		end
		if sym^.kind == SYM_KIND_PARAM then
			return nil
		end
		if sym^.kind <> SYM_KIND_VAR and sym^.kind <> SYM_KIND_LET and
				sym^.kind <> SYM_KIND_CONST then
			return nil
		end
		if semantic_fixed_array_count(sym^.symbol_type) < 0 then
			return nil
		end
		if not semantic_symbol_is_local(ctx, sym) then
			return nil
		end
		return semantic_symbol_scope(ctx, sym)
	end
	if e^.kind == NODE_ARRAY_INDEX and (e^.array_index.range_end <> nil or
			e^.array_index.range_to_end) then
		return semantic_slice_source_scope(ctx, e^.array_index.array_)
	end
	if e^.kind == NODE_CALL then
		found := semantic_slice_source_scope(ctx, e^.call.receiver_expr)
		if e^.call.argc > 0 and e^.call.args <> nil then
			for i := 1 to e^.call.argc do
				inner := semantic_slice_source_scope(ctx, e^.call.args[i - 1])
				found := semantic_narrower_scope(found, inner)
			end
		end
		return found
	end
	return nil
end semantic_slice_source_scope


(*
 * True when the value was copied from a formal of this body.
 * A fixed array formal and a slice formal both count.
 *)
recursive function semantic_slice_points_formal(ctx: pTSemanticContext, e: pNode): bool
begin
	var sym: pTSymbol = nil

	while e <> nil and e^.kind == NODE_PAREN do
		e := e^.paren.expr
	end
	if e == nil then
		return false
	end
	if e^.kind == NODE_IDENT then
		sym := e^.resolved_sym
		if sym == nil then
			return false
		end
		if sym^.slice_from_formal then
			return true
		end
		if sym^.kind <> SYM_KIND_PARAM then
			return false
		end
		if semantic_fixed_array_count(sym^.symbol_type) >= 0 then
			return true
		end
		if semantic_slice_value_type(sym^.symbol_type) <> nil then
			return true
		end
		if semantic_type_is_open_slice(sym^.symbol_type) then
			return true
		end
		return false
	end
	if e^.kind == NODE_ARRAY_INDEX and (e^.array_index.range_end <> nil or
			e^.array_index.range_to_end) then
		return semantic_slice_points_formal(ctx, e^.array_index.array_)
	end
	return false
end semantic_slice_points_formal


(*
 * Function body scope: the child of the unit scope.
 *)
function semantic_proc_body_scope(ctx: pTSemanticContext): pTSymbolTable
begin
	var table: pTSymbolTable = nil

	if ctx == nil then
		return nil
	end
	table := ctx^.scope
	while table <> nil and table^.parent <> nil and table^.parent^.parent <> nil do
		table := table^.parent
	end
	return table
end semantic_proc_body_scope


(*
 * The procedure symbol for the body being analzyed.
 *)
function semantic_enclosing_proc_sym(ctx: pTSemanticContext): pTSymbol
begin
	var decl: pNode = nil
	var table: pTSymbolTable = nil
	var sym: pTSymbol = nil
	var i: size_t = 0

	if ctx == nil then
		return nil
	end
	decl := ctx^.enclosing_func
	if decl == nil then
		return nil
	end
	if decl^.kind <> NODE_PROC_DECL and decl^.kind <> NODE_FUNC_DECL then
		return nil
	end
	table := ctx^.scope
	while table <> nil and table^.parent <> nil do
		table := table^.parent
	end
	if table == nil then
		return nil
	end
	for i := 1 to table^.count do
		sym := table^.symbols[i - 1]
		if sym <> nil and sym^.decl == decl then
			return sym
		end
	end
	return nil
end semantic_enclosing_proc_sym


procedure semantic_mark_slice_escape(ctx: pTSemanticContext)
begin
	var sym: pTSymbol = nil

	sym := semantic_enclosing_proc_sym(ctx)
	if sym <> nil then
		sym^.slice_escapes := true
	end
end semantic_mark_slice_escape


(*
 * Slice variable or formal on the left of :=. A field is nil.
 *)
function semantic_slice_dest_sym(e: pNode): pTSymbol
begin
	var sym: pTSymbol = nil

	while e <> nil and e^.kind == NODE_PAREN do
		e := e^.paren.expr
	end
	if e == nil or e^.kind <> NODE_IDENT or e^.resolved_sym == nil then
		return nil
	end
	sym := e^.resolved_sym
	if sym^.kind <> SYM_KIND_VAR and sym^.kind <> SYM_KIND_LET and
			sym^.kind <> SYM_KIND_CONST and sym^.kind <> SYM_KIND_PARAM then
		return nil
	end
	return sym
end semantic_slice_dest_sym


procedure semantic_note_slice_lifetime(ctx: pTSemanticContext, expr: pNode,
		outlives: bool, dest_sym: pTSymbol)
begin
	var local: bool = false
	var formal: bool = false
	var src_scope: pTSymbolTable = nil
	var dest_scope: pTSymbolTable = nil
	var body: pTSymbolTable = nil

	local := semantic_slice_points_local(ctx, expr)
	formal := semantic_slice_points_formal(ctx, expr)
	if outlives and local then
		semantic_error_at(expr,
			"semantic_note_slice_lifetime: slice of a local outlives that local")
	end
	if dest_sym <> nil and local then
		dest_scope := semantic_symbol_scope(ctx, dest_sym)
		src_scope := semantic_slice_source_scope(ctx, expr)
		if semantic_scope_encloses(dest_scope, src_scope) then
			semantic_error_at(expr, 
				"semantic_note_slice_lifetime: slice of a local outlives that local")
		end
	end
	if dest_sym <> nil and formal then
		dest_scope := semantic_symbol_scope(ctx, dest_sym)
		body := semantic_proc_body_scope(ctx)
		if semantic_scope_encloses(dest_scope, body) then
			semantic_mark_slice_escape(ctx)
			formal := false
		end
	end
	if dest_sym <> nil then
		dest_sym^.slice_local := local
		dest_sym^.slice_from_formal := formal
	end
end semantic_note_slice_lifetime


procedure semantic_require_slice_copy(ctx: pTSemanticContext, dest: pTType, 
		expr: pNode, outlives: bool, dest_sym: pTSymbol)
begin
	var expect: pTType = nil
	var actual: pTType = nil

	expect := semantic_slice_value_type(dest)
	if expect == nil then
		return
	end
	if semantic_accept_range_value(ctx, expect, expr) then
		semantic_note_slice_lifetime(ctx, expr, outlives, dest_sym)
		return
	end
	if semantic_accept_fixed_array(ctx, expect, expr) then
		semantic_note_slice_lifetime(ctx, expr, outlives, dest_sym)
		return
	end
	if not semantic_slice_value_expr(ctx, expr) then
		semantic_error_at(expr,
			"semantic_resolve_stmt: slice value copy is not a slice value")
	end
	actual := semantic_slice_value_type(semantic_type_of_expr(ctx, expr))
	if actual == nil or not semantic_slice_copy_match(ctx, expect, actual) then
		semantic_error_at(expr,
			"semantic_resolve_stmt: slice value types differ")
	end
	semantic_note_slice_lifetime(ctx, expr, outlives, dest_sym)
end semantic_require_slice_copy


function semantic_slice_ptr_base(d: pNode): bool
begin
	if semantic_bare_slice_param(d) <> nil then
		return true
	end
	return semantic_expr_is_slice_struct(d)
end semantic_slice_ptr_base


(*
 * ^T for a slice's stored pointer. A pointer element keeps that type
 * on resolved_type so the outer flag is one more pointer.
 *)
function semantic_pointer_to_element(ctx: pTSemanticContext, elem: pTType): pTType
begin
	var p: pTType = nil

	if ctx == nil or elem == nil then
		return nil
	end
	p := type_copy_shell(ctx^.arena, elem)
	p^.is_array := false
	p^.is_slice := false
	p^.array_size := 0
	p^.is_pointer := true
	if elem^.is_pointer then
		p^.name := nil
		p^.name_len := 0
		p^.resolved_type := elem
	end
	return p
end semantic_pointer_to_element


(*
 * Resolve a formal before the slice test.
 * ^DynBuf and any name this unit does not import stay unresolved.
 * Resolving them reports an unknown type, and they are not slices.
 *)
recursive procedure semantic_resolve_formal_for_slice(ctx: pTSemanticContext, formal: pNode)
begin
	var ty: pTType = nil
	var sym: pTSymbol = nil

	if ctx == nil or formal == nil or formal^.kind <> NODE_PARAM then
		return
	end
	ty := formal^.param.param_type
	if ty == nil or ty^.resolved_type <> nil or ty^.is_array or ty^.is_pointer then
		return
	end
	if ty^.name == nil or ty^.name_len == 0 or
			type_is_builtin_name(ty^.name, ty^.name_len) then
		return
	end
	sym := symtab_lookup(ctx^.scope, ty^.name, ty^.name_len)
	if sym == nil then
		sym := semantic_lookup_import_c_name(ctx, ty^.name, ty^.name_len)
	end
	if sym == nil or sym^.kind <> SYM_KIND_TYPE then
		return
	end
	semantic_resolve_type(ctx, ty, formal)
end semantic_resolve_formal_for_slice


(*
 * Element type of base[start]. string and a string literal are const char.
 * Nil when the base cannot be indexed.
 *)
function semantic_range_element(ctx: pTSemanticContext, base: pNode): pTType
begin
	var ty: pTType = nil
	var elem: pTType = nil

	ty := semantic_type_of_expr(ctx, base)
	if ty == nil then
		return nil
	end
	if not ty^.is_array and not ty^.is_pointer and ty^.resolved_type <> nil then
		ty := ty^.resolved_type
	end
	if semantic_type_name_is(ty, "string", 6) then
		elem := type_create_named(ctx^.arena, "char", 4)
		elem^.is_const := true
		return elem
	end
	if ty^.is_pointer and ty^.is_array and ty^.element_type <> nil then
		elem := ty^.element_type
		if ty^.is_const and not elem^.is_const then
			elem := type_copy_shell(ctx^.arena, elem)
			elem^.is_const := true
		end
		return elem
	end
	if ty^.is_pointer then
		elem := type_copy_shell(ctx^.arena, ty)
		elem^.is_pointer := false
		return elem
	end
	if ty^.is_array and ty^.element_type <> nil then
		elem := ty^.element_type
		if ty^.is_const and not ty^.is_slice and not elem^.is_const then
			elem := type_copy_shell(ctx^.arena, elem)
			elem^.is_const := true
		end
		return elem
	end
	return nil
end semanitc_range_element


(*
 * True when the indexed object is const. A CONST formal and a CONST
 * variable count. LET does not. A slice value does not: const on that 
 * value freezes the pointer and the count, not the elements.
 *)
function semantic_range_base_const(base: pNode, elem: pTType): bool
begin
	var d: pNode = base
	var sym: pTSymbol = nil

	if elem <> nil and elem^.is_const then
		return true
	end
	if base <> nil and base^.kind == NODE_LITERAL and base^.token.kind == TOK_STRING then
		return true
	end
	if semantic_expr_is_slice_struct(base) then
		return false
	end
	while d <> nil do
		if d^.kind == NODE_PAREN then
			d := d^.paren.expr
		elsif d^.kind == NODE_FIELD_ACCESS then
			d := d^.field_access.record_
		elsif d^.kind == NODE_ARRAY_INDEX then
			d := d^.array_index.array_
		elsif d^.kind == NODE_UNARY and d^.unary.op == TOK_CARET then
			d := d^.unary.operand
		else
			break
		end
	end
	if d == nil or d^.kind <> NODE_IDENT or d^.resolved_sym == nil then
		return false
	end
	sym := d^.resolved_sym
	if sym^.kind == SYM_KIND_CONST then
		return true
	end
	if sym^.kind == SYM_KIND_PARAM and sym^.decl <> nil and
			sym^.decl^.kind == NODE_PARAM and sym^.decl^.param.is_const then
		return true
	end
	return false
end semantic_range_base_const


function semantic_slice_formal_const(formal: pNode): bool
begin
	var view: pTType = nil

	if formal == nil or formal^.kind <> NODE_PARAM then
		return false
	end
	if formal^.param.is_const then
		return true
	end
	view := semantic_array_param_view(formal^.param.param_type)
	if view == nil then
		return false
	end
	if view^.is_const then
		return true
	end
	if view^.element_type <> nil and view^.element_type^.is_const then
		return true
	end
	return false
end semantic_slice_formal_const


(*
 * Same element, ignoring const. Const is a separate check.
 *)
function semantic_range_elem_match(ctx: pTSemanticContext, a: pTType, b: pTType): bool
begin
	var a1: pTType = nil
	var b1: pTType = nil

	if a == nil or b == nil then
		return false
	end
	if a^.resolved_type <> nil then
		a := a^.resolved_type
	end
	if b^.resolved_type <> nil then
		b := b^.resolved_type
	end
	a1 := type_copy_shell(ctx^.arena, a)
	b1 := type_copy_shell(ctx^.arena, b)
	a1^.is_const := false
	b1^.is_const := false
	return type_equals(a1, b1)
end semantic_range_elem_match


procedure semantic_range_bound(ctx: pTSemanticContext, e: pNode)
begin
	var ty: pTType = nil

	if e == nil then
		semantic_error_at(e, "semantic_range_bound: index range is missing a bound")
	end
	ty := semantic_type_of_expr(ctx, e)
	if ty == nil then
		return
	end
	if not semantic_type_is_integerish(ty) then
		semantic_error_at(e, "semantic_range_bound: index range bound must be an integer")
	end
end semantic_range_bound


procedure semantic_note_range(ctx: pTSemanticContext, n: pNode)
begin
	arena_append_ptr(ctx^.arena,
		(@ctx^.range_nodes) as ppvoid,
		@ctx^.range_count,
		@ctx^.range_cap,
		n)
end semantic_note_range


(*
 * A field or an index stored once before .ptr and .length.
 * A bare name has no call, so it stays s.ptr and s.length.
 *)
procedure semantic_note_slice_temp(ctx: pTSemanticContext, n: pNode, elem: pTType)
begin
	while n <> nil and n^.kind == NODE_PAREN do
		n := n^.paren.expr
	end
	if n == nil or elem == nil or n^.kind == NODE_IDENT then
		return
	end
	inc(ctx^.range_seq)
	if n^.kind == NODE_FIELD_ACCESS then
		n^.field_access.slice_temp := ctx^.range_seq
		n^.field_access.slice_elem := elem
		return
	end
	if n^.kind == NODE_ARRAY_INDEX then
		n^.array_index.slice_temp := ctx^.range_seq
		n^.array_index.slice_elem := elem
		return
	end
end semantic_note_slice_temp


(*
 * a[i..] and a[..] need a stored length. A string literal has one.
 * A string variable, ^T, and array[*] do not.
 *)
function semantic_open_range_base(ctx: pTSemanticContext, base: pNode): bool
begin
	var ty: pTType = nil

	while base <> nil and base^.kind == NODE_PAREN do
		base := base^.paren.expr
	end
	if base == nil then
		return false
	end
	if base^.kind == NODE_LITERAL and base^.token.kind == TOK_STRING then
		return true
	end
	if semantic_bare_slice_param(base) <> nil then
		return true
	end
	if semantic_expr_is_slice_struct(base) then
		return true
	end
	if semantic_call_base_is_slice(ctx, base) then
		return true
	end
	ty := semantic_type_of_expr(ctx, base)
	if semantic_type_name_is(ty, "string", 6) then
		return false
	end
	if semantic_fixed_array_count(ty) >= 0 then
		return true
	end
	return false
end semantic_open_range_base


(*
 * Store a call, a field, or an index once before .ptr and .length.
 * A bare name stays s.ptr and s.legth. Do not call semantic_note_slice_temp
 * on a call: that burns a range_seq id and does not record it.
 *)
procedure semantic_note_open_base(ctx: pTSemanticContext, base: pNode)
begin
	while base <> nil and base^.kind == NODE_PAREN do
		base := base^.paren.expr
	end
	if base == nil then
		return
	end
	if base^.kind == NODE_CALL and semantic_call_base_is_slice(ctx, base) then
		inc(ctx^.range_seq)
		base^.call.slice_temp := ctx^.range_seq
		return
	end
	if semantic_expr_is_slice_struct(base) then
		semantic_note_slice_temp(ctx, base, semantic_range_element(ctx, base))
	end
end semantic_note_open_base


(*
 * a[i..j] passed to an open-array formal. Stamp -3. The length is not a 
 * folded int: 0 must still be passed, and a variable length is an expression.
 *)
procedure semantic_bind_range_actual(ctx: pTSemanticContext, formal: pNode,
		rng: pNode, slot: ^int)
begin
	var elem: pTType = nil
	var view: pTType = nil
	var base_const: bool = false

	elem := semantic_range_element(ctx, rng^.array_index.array_)
	if elem == nil then
		semantic_error_at(rng, "semantic_bind_range_actual: index range base cannot be indexed")
	end
	view := semantic_array_param_view(formal^.param.param_type)
	if view == nil or view^.element_type == nil or
			not semantic_range_elem_match(ctx, elem, view^.element_type) then
		semantic_error_at(rng, "semantic_bind_range_actual: index range element does not match the slice")
	end
	base_const := semantic_range_base_const(rng^.array_index.array_, elem)
	if base_const and (formal^.param.is_var or formal^.param.is_ref) then
		semantic_error_at(rng, "semantic_bind_range_actual: const index range cannot match a VAR or REF slice")
	end
	if base_const and not semantic_slice_formal_const(formal) then
		semantic_error_at(rng, "semantic_bind_range_actual: const index range requires a const slice")
	end
	ctx^.range_seq := ctx^.range_seq + 1
	rng^.array_index.range_id := ctx^.range_seq
	rng^.array_index.range_elem := elem
	slot^ := -3
end semantic_bind_range_actual


procedure semantic_reject_bare_ranges(ctx: pTSemanticContext)
begin
	var i: size_t = 0
	var r: pNode = nil

	for i := 1 to ctx^.range_count do
		r := ctx^.range_nodes[i - 1]
		if r <> nil and r^.kind == NODE_ARRAY_INDEX and r^.array_index.range_id == 0 then
			semantic_error_at(r, "semantic_resolve_expr: index range is only legal as a slice actual")
		end
	end
end semantic_reject_bare_ranges


(*
 * Formal is an open-array slice. A non-slice leaves the slot at 0.
 * Positive stamp: folded bound. -2: the actual is a slice formal.
 * -3: bracket range. -4: a slice variable or a slice field. The length is .length.
 * -5: folded count 0. Stamp 0 means no length argument.
 *)
procedure semantic_bind_slice_actual(ctx: pTSemanticContext, formal: pNode,
		actual: pNode, slot: ^int)
begin
	var aty: pTType = nil
	var n: int = 0
	var sp: pNode = nil
	var counted: pNode = actual
	var view: pTType = nil
	var fv: pTType = nil

	if slot == nil or formal == nil or formal^.kind <> NODE_PARAM or
			formal^.param.param_type == nil then
		return
	end
	if not semantic_type_is_open_slice(formal^.param.param_type) then
		return
	end
	while counted <> nil and counted^.kind == NODE_PAREN do
		counted := counted^.paren.expr
	end
	// REF/VAR actuals are written @array. The count belongs to the array.
	if (formal^.param.is_var or formal^.param.is_ref) and
			counted <> nil and counted^.kind == NODE_UNARY and
			counted^.unary.op == TOK_AT then
		counted := counted^.unary.operand
	end
	if counted <> nil and counted^.kind == NODE_ARRAY_INDEX and
			(counted^.array_index.range_end <> nil or
				counted^.array_index.range_to_end) then
		semantic_bind_range_actual(ctx, formal, counted, slot)
		return
	end
	aty := semantic_type_of_expr(ctx, counted)
	n := semantic_fixed_array_count(aty)
	if n > 0 then
		slot^ := n
		return
	end
	if n == 0 then
		slot^ := -5
		return
	end
	sp := semantic_bare_slice_param(counted)
	if sp <> nil then
		slot^ := -2
		return
	end
	if semantic_expr_is_slice_struct(counted) and
			semantic_slice_value_type(aty) <> nil then
		view := semantic_slice_value_type(aty)
		fv := semantic_array_param_view(formal^.param.param_type)
		if view == nil or fv == nil or view^.element_type == nil or
				fv^.element_type == nil or
				not semantic_range_elem_match(ctx, view^.element_type,
					fv^.element_type) then
			semantic_error_at(actual,
				"semantic_bind_slice_actual: slice value element does not match the formal")
		end
		if view^.element_type^.is_const and not semantic_slice_formal_const(formal) then
			semantic_error_at(actual,
				"semantic_bind_slice_actual: const slice value requires a const slice")
		end
		semantic_note_slice_temp(ctx, counted, view^.element_type)
		slot^ := -4
		return
	end
	if counted <> nil and counted^.kind == NODE_CALL and
			semantic_slice_value_type(aty) <> nil then
		view := semantic_slice_value_type(aty)
		fv := semantic_array_param_view(formal^.param.param_type)
		if view == nil or fv == nil or view^.element_type == nil or
				fv^.element_type == nil or
				not semantic_range_elem_match(ctx, view^.element_type,
						fv^.element_type) then
			semantic_error_at(actual,
				"semantic_bind_slice_actual: slice value element does not match the formal")
		end
		if view^.element_type^.is_const and not semantic_slice_formal_const(formal) then
			semantic_error_at(actual,
				"semantic_bind_slice_actual: const slice value requires a const slice")
		end
		ctx^.range_seq := ctx^.range_seq + 1
		counted^.call.slice_temp := ctx^.range_seq
		slot^ := -4
		return
	end
	semantic_error_at(actual,
		"semantic_resolve_call: open_array actual has no element count")
end semantic_bind_slice_actual


(**
 * Designator type
 *)
recursive function semantic_type_of_designator(ctx: pTSemanticContext, n: pNode): pTType
begin
	var sym: pTSymbol = nil
	var st: pNode = nil
	var f: pNode = nil
	var ety: pTType = nil

	if n == nil then
		return nil
	end

	switch n^.kind of
		case NODE_PAREN:
			return semantic_type_of_designator(ctx, n^.paren.expr)

		case NODE_IDENT:
			sym := n^.resolved_sym
			if sym == nil then
				return nil
			end
			return sym^.symbol_type

		case NODE_FIELD_ACCESS:
			// Prefer type of the selected field after resolve has run.
			// We set field result type only via lookup below when resolving;
			// recompute: type of record => find field.
			if n^.resolved_sym <> nil then
				return n^.resolved_sym^.symbol_type
			end
			ety := semantic_type_of_designator(ctx, n^.field_access.record_)
			if ety == nil then
				ety := semantic_type_of_expr(ctx, n^.field_access.record_)
			end
			st := semantic_struct_body_of_type(ctx, ety)
			if st == nil then
				return nil
			end
			// synthetic base?
			if semantic_names_equal(n^.field_access.field_name, n^.field_access.field_len, "base", 4) then
				if st^.struct_decl.extends_type <> nil then
					return st^.struct_decl.extends_type
				end
			end
			// walk chain for field type (same order as find)
			while st <> nil do
				f := semantic_find_struct_member(st, n^.field_access.field_name,
					n^.field_access.field_len)
				if f <> nil then
					return f^.field_decl.field_type
				end
				if st^.struct_decl.extends_type == nil then
					return nil
				end
				st := semantic_struct_body_of_type(ctx, st^.struct_decl.extends_type)
			end
			return nil

		case NODE_ARRAY_INDEX:
			if n^.array_index.index == nil and n^.array_index.range_end == nil and
					not n^.array_index.range_to_end then
				var view: pTType = nil

				ety := semantic_type_of_designator(ctx, n^.array_index.array_)
				if ety == nil then
					ety := semantic_type_of_expr(ctx, n^.array_index.array_)
				end
				view := semantic_array_param_view(ety)
				if view == nil or not view^.is_slice or view^.element_type == nil or
						not semantic_slice_ptr_base(n^.array_index.array_) then
					return nil
				end
				return semantic_pointer_to_element(ctx, view^.element_type)
			end
			ety := semantic_type_of_designator(ctx, n^.array_index.array_)
			if ety == nil then
				ety := semantic_type_of_expr(ctx, n^.array_index.array_)
			end
			if ety == nil then
				return nil
			end

			// Written ^T: T[i] is T. Keep the name (^sds => sds). Do not
			// chase resolved_type first (sds = ^char would become char).
			if ety^.is_pointer then
				ety := type_copy_shell(ctx^.arena, ety)
				ety^.is_pointer := false
				return ety
			end
			if ety^.resolved_type <> nil then
				ety := ety^.resolved_type
			end
			if ety^.is_array and ety^.element_type <> nil then
				return ety^.element_type
			end
			// Named pointer alias with no extra ^ (sds = ^char): index
			// the buffer. Pointer-to-array is is_array after resolve.
			if ety^.is_pointer then
				ety := type_copy_shell(ctx^.arena, ety)
				ety^.is_pointer := false
				return ety
			end
			return nil

		case NODE_UNARY:
			// p^ : type_of_expr already strips one pointer
			if n^.unary.op == TOK_CARET then
				return semantic_type_of_expr(ctx, n)
			end
			return nil

		case NODE_CAST:
			return semantic_type_of_expr(ctx, n)

		else:
			return nil
	end
end semantic_type_of_designator


(**
 * True if ty is a named type with the given spelling.
 *)
function semantic_type_name_is(ty: pTType, name: const ^char, name_len: size_t): bool
begin
	if ty == nil or name == nil or ty^.name == nil then
		return false
	end
	if ty^.is_pointer or ty^.is_array then
		return false
	end
	if ty^.name_len <> name_len then
		return false
	end
	return memcmp(ty^.name, name, name_len) == 0
end semantic_type_name_is


(**
 * Everyday integer-ish names for thin binary/unary typing (not full promotion).
 *)
function semantic_type_is_integerish(param_type: pTType): bool
begin
	var ty: pTType = param_type

	if ty == nil then
		return false
	end
	if ty^.resolved_type <> nil then
		ty := ty^.resolved_type
	end
	return semantic_type_name_is(ty, "integer", 7) or
		semantic_type_name_is(ty, "int", 3) or
		semantic_type_name_is(ty, "cardinal", 8)
end semantic_type_is_integerish


function semantic_type_is_realish(param_type: pTType): bool
begin
	var ty: pTType = param_type

	if ty == nil then
		return false
	end
	if ty^.resolved_type <> nil then
		ty := ty^.resolved_type
	end
	return semantic_type_name_is(ty, "real", 4) or
		semantic_type_name_is(ty, "float", 5) or
		semantic_type_name_is(ty, "double", 6)
end semantic_type_is_realish


(**
 * One static type for 21a-ternary.
 * Follow one alias step, the type_equals (name, width, pointer, array, const).
 *)
function semantic_types_same(a: pTType, b: pTType): bool
begin
	var a1: pTType = a
	var b1: pTType = b

	if a <> nil and a^.resolved_type <> nil then
		a1 := a^.resolved_type
	end
	if b <> nil and b^.resolved_type <> nil then
		b1 := b^.resolved_type
	end
	return type_equals(a1, b1)
end semantic_types_same


(**
 * Thin expression typing (item 21a). Not full type-checking.
 * Returns a type descriptor or nil when unknown.
 * Prerequisite: semantic_resolve_expr has been run on n when idents/calls matter.
 *)
recursive function semantic_type_of_expr(ctx: pTSemanticContext, n: pNode): pTType
begin
	var sym: pTSymbol = nil
	// var ety: pTType = nil

	if n == nil then
		return nil
	end

	switch n^.kind of
		case NODE_PAREN:
			return semantic_type_of_expr(ctx, n^.paren.expr)

		case NODE_IDENT, NODE_FIELD_ACCESS, NODE_ARRAY_INDEX:
			return semantic_type_of_designator(ctx, n)

		case NODE_LITERAL:
			if n^.token.kind == TOK_NUMBER then
				return type_create_named(ctx^.arena, "integer", 7)
			elsif n^.token.kind == TOK_REAL then
				return type_create_named(ctx^.arena, "real", 4)
			elsif n^.token.kind == TOK_CHAR then
				return type_create_named(ctx^.arena, "char", 4)
			elsif n^.token.kind == TOK_STRING then
				return type_create_named(ctx^.arena, "string", 6)
			else
				return nil
			end

		case NODE_CAST:
			return n^.cast_expr.target_type

		case NODE_SIZEOF, NODE_COUNTOF:
			return type_create_named(ctx^.arena, "integer", 7)

		case NODE_CALL:
			// Call-through field / designator: reutrn type from method type.
			if n^.call.callee_expr <> nil then
				var cty: pTType = nil
				var mtn: pNode = nil

				cty := semantic_type_of_expr(ctx, n^.call.callee_expr)
				mtn := semantic_method_type_node(ctx, cty)
				if mtn <> nil and mtn^.method_type.return_type <> nil then
					return mtn^.method_type.return_type
				end
				return nil 			// PROCEDURE type: no result
			end
			// FUNC symbols store return type in symbol_type (see register_decl)
			sym := n^.resolved_sym
			if sym == nil then
				return nil
			end
			if sym^.kind == SYM_KIND_FUNC then
				return sym^.symbol_type
			end
			// Local / param / let of method type: fp(...) return type
			if semantic_sym_is_method_value(ctx, sym) then
				begin
					var mtn2: pNode = nil

					mtn2 := semantic_method_type_node(ctx, sym^.symbol_type)
					if mtn2 <> nil and mtn2^.method_type.return_type <> nil then
						return mtn2^.method_type.return_type
					end
					return nil
				end
			end
			// Module entry / imported function: use symbol_type if present.
			if sym^.kind == SYM_KIND_IMPORT and sym^.symbol_type <> nil then
				return sym^.symbol_type
			end
			if sym^.decl <> nil and sym^.decl^.kind == NODE_FUNC_DECL then
				return sym^.decl^.proc_decl.return_type
			end
			return nil

		case NODE_UNARY:
			// Unary minus keeps operanted type when known (e.g. -1 => integer).
			// if n^.unary.op == TOK_SUB then
			// Unary minus / not: keep operand type when known.
			if n^.unary.op == TOK_SUB or n^.unary.op == TOK_KEYWORD_NOT or
					n^.unary.op == TOK_BITWISE_NOT then
				return semantic_type_of_expr(ctx, n^.unary.operand)
			elsif n^.unary.op == TOK_AT then
				// Address-of: ^T from T
				begin
					var base: pTType = nil
					var ptr: pTType = nil
					base := semantic_type_of_expr(ctx, n^.unary.operand)
					if base == nil then
						return nil
					end
					ptr := type_copy_shell(ctx^.arena, base)
					ptr^.is_pointer := true
					return ptr
				end
			elsif n^.unary.op == TOK_CARET then
				// Deref: strip one pointer layer
				begin
					var ptr: pTType = nil
					var base: pTType = nil
					ptr := semantic_type_of_expr(ctx, n^.unary.operand)
					if ptr == nil then
						return nil
					end
					if ptr^.resolved_type <> nil then
						ptr := ptr^.resolved_type
					end
					if not ptr^.is_pointer then
						return nil
					end
					base := type_copy_shell(ctx^.arena, ptr)
					base^.is_pointer := false
					return base
				end
			end
			return nil

		case NODE_BINARY:
			begin
				var lt: pTType = nil
				var rt: pTType = nil
				var op: TokenKind

				lt := semantic_type_of_expr(ctx, n^.binary.left)
				rt := semantic_type_of_expr(ctx, n^.binary.right)
				op := n^.binary.op

				if op == TOK_KEYWORD_IN and semantic_set_view(rt) <> nil then
					return type_create_named(ctx^.arena, "bool", 4)
				end
				if op == TOK_ADD or op == TOK_SUB or op == TOK_MUL then
					if semantic_set_view(lt) <> nil then
						return semantic_set_view(lt)
					end
					if semantic_set_view(rt) <> nil then
						return semantic_set_view(rt)
					end
				end

				// Comparisons => bool
				if (op == TOK_EQ_EQ or op == TOK_NOT_EQ) and
						(semantic_set_view(lt) <> nil or semantic_set_view(rt) <> nil or
							semantic_expr_is_set_ctor(n^.binary.left) or
							semantic_expr_is_set_ctor(n.binary.right)) then
					return type_create_named(ctx^.arena, "bool", 4)
				end
				if op == TOK_EQ_EQ or op == TOK_NOT_EQ or op == TOK_LESS or
						op == TOK_LESS_EQ or op == TOK_GREATER or op == TOK_GREATER_EQ then
					if lt <> nil and rt <> nil then
						return type_create_named(ctx^.arena, "bool", 4)
					end
					return nil
				end

				// Arithmetic / bitwise / logical on integers => integer
				if semantic_type_is_integerish(lt) and semantic_type_is_integerish(rt) then
					if op == TOK_ADD or op == TOK_SUB or op == TOK_MUL or op == TOK_DIV or
							op == TOK_MOD or op == TOK_KEYWORD_MOD or op == TOK_KEYWORD_DIV or
							op == TOK_POWER or op == TOK_BITWISE_AND or op == TOK_BITWISE_OR or
							op == TOK_KEYWORD_XOR or op == TOK_KEYWORD_AND or op == TOK_KEYWORD_OR or
							op == TOK_BITWISE_LSHIFT or op == TOK_BITWISE_RSHIFT then
						return type_create_named(ctx^.arena, "integer", 7)
					end
				end

				// Real arithmetic
				if semantic_type_is_realish(lt) and semantic_type_is_realish(rt) then
					if op == TOK_ADD or op == TOK_SUB or op == TOK_MUL or op == TOK_DIV then
						return type_create_named(ctx^.arena, "real", 4)
					end
				end

				return nil
			end

		case NODE_TERNARY:
			begin
				var then_ty: pTType = nil
				var else_ty: pTType = nil

				then_ty := semantic_type_of_expr(ctx, n^.ternary.then_expr)
				else_ty := semantic_type_of_expr(ctx, n^.ternary.else_expr)
				if then_ty == nil or else_ty == nil then
					return nil
				end
				if not semantic_types_same(then_ty, else_ty) then
					return nil
				end
				return then_ty
			end

		// Non-empty brace list, one static type: array[n] of that type.
		// Empty, untyped, or mixed stays untyped. A written ":" does not
		// come through here.
		case NODE_ARRAY_LITERAL:
			begin
				var first: pTType = nil
				var elem: pTType = nil
				var one: pNode = nil
				var i: size_t = 0

				if n^.array_literal.count == 0 or n^.array_literal.elements == nil then
					return nil
				end
				one := n^.array_literal.elements[0]
				first := semantic_type_of_expr(ctx, one)
				if first == nil then
					return nil
				end
				for i := 2 to n^.array_literal.count do
					one := n^.array_literal.elements[i - 1]
					elem := semantic_type_of_expr(ctx, one)
					if elem == nil or not semantic_types_same(first, elem) then
						return nil
					end
				end
				return type_create_array(ctx^.arena, first, n^.array_literal.count)
			end

		else:
			return nil
	end
end semantic_type_of_expr


(**
 * Field with this name on st. Searchs an anonymous union. Does not walk EXTENDS.
 *)
recursive function semantic_find_struct_member(st: pNode,
		name: const ^char, name_len: size_t): pNode
begin
	var i: size_t = 0
	var f: pNode = nil
	var inner: pNode = nil

	if st == nil or st^.kind <> NODE_STRUCT_DECL or name == nil then
		return nil
	end
	for i := 1 to st^.struct_decl.field_count do
		f := st^.struct_decl.fields[i - 1]
		if f == nil then
			continue
		end
		if f^.field_decl.nested <> nil then
			inner := semantic_find_struct_member(f^.field_decl.nested, name, name_len)
			if inner <> nil then
				return inner
			end
		elsif semantic_names_equal(f^.field_decl.name, f^.field_decl.name_len,
				name, name_len) then
			return f
		end
	end
	return nil
end semantic_find_struct_member


recursive function semantic_count_member(st: pNode,
		name: const ^char, name_len: size_t): size_t
begin
	var n: size_t = 0
	var i: size_t = 0
	var f: pNode = nil

	if st == nil or name == nil then
		return 0
	end
	for i := 1 to st^.struct_decl.field_count do
		f := st^.struct_decl.fields[i - 1]
		if f == nil then
			continue
		end
		if f^.field_decl.nested <> nil then
			n := n + semantic_count_member(f^.field_decl.nested, name, name_len)
		elsif semantic_names_equal(f^.field_decl.name, f^.field_decl.name_len,
				name, name_len) then
			inc(n)
		end
	end
	return n
end semantic_count_member


recursive procedure semantic_check_promoted_dups(st: pNode, at: pNode)
begin
	var i: size_t = 0
	var j: size_t = 0
	var f: pNode = nil
	var c: pNode = nil

	if st == nil then
		return
	end
	for i := 1 to st^.struct_decl.field_count do
		f := st^.struct_decl.fields[i - 1]
		if f == nil then
			continue
		end
		if f^.field_decl.nested <> nil then
			semantic_check_promoted_dups(f^.field_decl.nested, at)
			for j := 1 to f^.field_decl.nested^.struct_decl.field_count do
				c := f^.field_decl.nested^.struct_decl.fields[j - 1]
				if c <> nil and c^.field_decl.name <> nil and
						semantic_count_member(st, c^.field_decl.name,
							c^.field_decl.name_len) > 1 then
					semantic_error_at(at,
						"semantic_check_promoted_dups: duplicate field name in STRUCT")
				end
			end
		elsif f^.field_decl.name <> nil and
				semantic_count_member(st, f^.field_decl.name,
					f^.field_decl.name_len) > 1 then
			semantic_error_at(at,
				"semantic_check_promoted_dups: duplicate field name in STRUCT")
		end
	end
end semantic_check_promoted_dups




(**
 * Find field => set base_depth
 * Returns true if found; out_depth = # of .base prefixes before field_name
 *)
function semantic_find_field_depth(ctx: pTSemanticContext, sem_type: pNode,
	name: const ^char, name_len: size_t, out_depth: ^size_t): bool
begin
	var depth: size_t = 0
	var f: pNode = nil
	var parent: pNode = nil
	var st: pNode = sem_type

	if st == nil or name == nil or name_len == 0 or out_depth == nil then
		return false
	end

	while st <> nil do
		// synthetic base only at this level
		if depth == 0 and st^.struct_decl.extends_type <> nil and
				semantic_names_equal(name, name_len, "base", 4) then
			out_depth^ := 0
			return true
		end

		f := semantic_find_struct_member(st, name, name_len)
		if f <> nil then
			out_depth^ := depth
			return true
		end

		if st^.struct_decl.extends_type == nil then
			return false
		end
		parent := semantic_struct_body_of_type(ctx, st^.struct_decl.extends_type)
		if parent == nil then
			return false
		end
		st := parent
		depth := depth + 1
	end 
	return false
end semantic_find_field_depth


(**
 * Check extends clashes
 *)
procedure semantic_check_extends_clashes(ctx: pTSemanticContext, st: pNode, at: pNode)
begin
	var i: size_t = 0
	var j: size_t = 0
	var f: pNode = nil
	var g: pNode = nil
	var anc: pNode = nil
	var depth: size_t = 0

	if st == nil then
		return
	end

	semantic_check_promoted_dups(st, at)

	// duplicate names within this struct (always; plain STRUCT may use field name "base")
	for i := 1 to st^.struct_decl.field_count do
		f := st^.struct_decl.fields[i-1]
		if f == nil then
			continue
		end
		for j := i + 1 to st^.struct_decl.field_count do
			g := st^.struct_decl.fields[j-1]
			if g <> nil and semantic_names_equal(f^.field_decl.name, f^.field_decl.name_len,
						g^.field_decl.name, g^.field_decl.name_len) then
				semantic_error_at(at, "semantic_check_extends_clashes: duplicate field name in STRUCT")
			end
		end
	end

	if st^.struct_decl.extends_type == nil then
		return
	end

	// base must be a non-union STRUCT
	anc := semantic_struct_body_of_type(ctx, st^.struct_decl.extends_type)
	if anc == nil then
		semantic_error_at(at, "semantic_check_extends_clashes: EXTENDS base must be a STRUCT type")
	end
	if anc^.struct_decl.is_union then
		semantic_error_at(at, "semantic_check_extends_clashes: EXTENDS base cannot be a UNION")
	end

	// EXTENDS only: reserve synthetic "base"; no clash with ancestor fields (Oberon)
	for i := 1 to st^.struct_decl.field_count do
		f := st^.struct_decl.fields[i-1]
		if f == nil then
			continue
		end
		if f^.field_decl.nested <> nil then
			for j := 1 to f^.field_decl.nested^.struct_decl.field_count do
				g := f^.field_decl.nested^.struct_decl.fields[j - 1]
				if g == nil or g^.field_decl.name == nil then
					continue
				end
				if semantic_names_equal(g^.field_decl.name, g^.field_decl.name_len, "base", 4) then
					semantic_error_at(at, "semantic_check_extends_clashes: field name 'base' is reserved for EXTENDS")
				end
				if semantic_find_field_depth(ctx, anc, g^.field_decl.name, g^.field_decl.name_len, @depth) then
					semantic_error_at(at, "semantic_check_extends_clashes: field name clashes with EXTENDS base")
				end
			end
		else
			if semantic_names_equal(f^.field_decl.name, f^.field_decl.name_len, "base", 4) then
				semantic_error_at(at, "semantic_check_extends_clashes: field name 'base' is reserved for EXTENDS")
			end
			if semantic_find_field_depth(ctx, anc, f^.field_decl.name, f^.field_decl.name_len, @depth) then
				semantic_error_at(at, "semantic_check_extends_clashes: field name clashes with EXTENDS base")
			end
		end
	end
end semantic_check_extends_clashes


(*
 * array[] of array[] of array[] , and array] of array[N] of array[M],
 * are more than one level.
 *)
procedure semantic_reject_deep_slice(ty: pTType, at: pNode)
begin
	var view: pTType = nil

	view := semantic_array_param_view(ty)
	if view == nil or view^.is_pointer or not view^.is_slice then
		return
	end
	if view^.element_type <> nil and view^.element_type^.is_array and
			not semantic_slice_elem_one(view^.element_type) then
		semantic_error_at(at,
			"semantic_reject_deep_slice: nested slice is only one level")
	end
end seantic_reject_deep_slice


(**
 * Resolve field types inside a STRUCT ... END type body. 
 *)
recursive procedure semantic_resolve_struct_type(ctx: pTSemanticContext, st: pNode, at: pNode)
begin
	var i: size_t = 0
	var f: pNode = nil

	if st == nil or st^.kind <> NODE_STRUCT_DECL then
		return
	end

	if st^.struct_decl.extends_type <> nil then
		if st^.struct_decl.is_union then
			semantic_error_at(at, "semantic_resolve_struct_type: UNION cannot have EXTENDS")
		else
			semantic_resolve_type(ctx, st^.struct_decl.extends_type, at)
		end
	end

	for i := 1 to st^.struct_decl.field_count do
		f := st^.struct_decl.fields[i-1]
		if f <> nil and f^.field_decl.nested <> nil then
			semantic_resolve_struct_type(ctx, f^.field_decl.nested, at)
		elsif f <> nil and f^.field_decl.field_type <> nil then
			semantic_resolve_type(ctx, f^.field_decl.field_type, at)
			semantic_reject_deep_slice(f^.field_decl.field_type, f)
		end
	end
	semantic_check_extends_clashes(ctx, st, at)

end semantic_resolve_struct_type


(**
 * Parse integer literal token (deciman / 0x hex); strip '_' separators.
 *)
function semantic_parse_integer_literal(n: pNode): integer
begin
	var buf: array[128] of char
	var i: size_t = 0
	var j: size_t = 0
	var endptr: ^char = nil
	var v: long = 0

	if n == nil or n^.kind <> NODE_LITERAL or n^.token.kind <> TOK_NUMBER then
		semantic_error_at(n, "semantic_parse_integer_literal: expected integer literal")
	end

	if n^.token.length >= sizeof(buf) then
		semantic_error_at(n, "semantic_parse_integer_literal: integer literal too long")
	end

	while i < n^.token.length do
		if n^.token.start[i] <> '_' then
			buf[j] := n^.token.start[i]
			inc(j)
		end
		inc(i)
	end
	buf[j] := '\0'

	v := strtol(@buf[0], @endptr, 0)
	if endptr == @buf[0] then
		semantic_error_at(n, "semantic_parse_integer_literal: invalid integer literal")
	end

	return v as integer
end semantic_parse_integer_literal


(*
 * Source byte as 0..255. A signed char is widened before the range test.
 *)
function semantic_char_byte(c: char): integer
begin
	var v: integer = c as integer

	if v < 0 then
		v := v + 256
	end
	return v
end semantic_char_byte


(*
 * Hex digit, or -1.
 *)
function semantic_hex_digit(c: char): integer
begin
	if c >= '0' and c <= '9' then
		return (c - '0') as integer
	elsif c >= 'a' and c <= 'f' then
		return ((c - 'a') as integer) + 10
	elsif c >= 'A' and c <= 'F' then
		return ((c - 'A') as integer) + 10
	else
		return -1
	end
end semantic_hex_digit


(*
 * Host int for one character. 128...255 becomes negative, so '\xff' is -1.
 *)
function semantic_sign_char(v: integer): integer
begin
	var b: integer = v mod 256

	if b < 0 then
		b := b + 256
	end
	if b >= 128 then
		b := b - 256
	end
	return b
end semantic_sign_char


(*
 * C simple escape. Any other character is itself: '\q' is q.
 *)
function semantic_simple_escape(c: char): integer
begin
	if c == 'a' then
		return 7
	elsif c == 'b' then
		return 8
	elsif c == 't' then
		return 9
	elsif c == 'n' then
		return 10
	elsif c == 'v' then
		return 11
	elsif c == 'f' then
		return 12
	elsif c == 'r' then
		return 13
	elsif c == '\\' then
		return 92
	elsif c == '"' then
		return 34
	elsif c == '?' then
		return 63
	else
		return semantic_char_byte(c)
	end
end semantic_simple_escape


(*
 * Character literal as a host int. Hex is \x and two digits.
 * Octal is 1..3 digits, masked to 8 bits, then sign-extended.
 *)
function semantic_parse_char_literal(n: pNode): integer
begin
	var s: const ^char = nil
	var len: size_t = 0
	var last: size_t = 0
	var i: size_t = 0
	var nd: size_t = 0
	var v: integer = 0
	var hi: integer = 0
	var lo: integer = 0

	if n == nil or n^.kind <> NODE_LITERAL or n^.token.kind <> TOK_CHAR or
			n^.token.start == nil or n^.token.length < 3 then
		semantic_error_at(n, "semantic_parse_char_literal: invalid character literal")
	end
	s := n^.token.start
	len := n^.token.length
	last := len - 1
	if s[0] <> '\'' or s[last] <> '\'' then
		semantic_error_at(n, "semantic_parse_char_literal: invalid character literal")
	end

	if s[1] <> '\\' then
		if len <> 3 then
			semantic_error_at(n, "semantic_parse_char_literal: invalid character literal")
		end
		v := semantic_char_byte(s[1])
	elsif len < 4 then
		semantic_error_at(n, "semantic_parse_char_literal: invalid character literal")
	elsif s[2] == 'x' or s[2] == 'X' then
		if len <> 6 then
			semantic_error_at(n, "semantic_parse_char_literal: invalid character literal")
		end
		hi := semantic_hex_digit(s[3])
		lo := semantic_hex_digit(s[4])
		if hi < 0 or lo < 0 then
			semantic_error_at(n, "semantic_parse_char_literal: invalid chaacter literal")
		end
		v := (hi * 16) + lo
	elsif s[2] >= '0' and s[2] <= '7' then
		i := 2
		while i + 1 < len do
			if nd == 3 or s[i] < '0' or s[i] > '7' then
				semantic_error_at(n, "semantic_parse_char_literal: invalid character literal")
			end
			v := (v * 8) + ((s[i] - '0') as integer)
			inc(i)
		end
	else
		if len <> 4 then
			semantic_error_at(n, "semantic_parse_char_literal: invalid character literal")
		end
		v := semantic_simple_escape(s[2])
	end
	return semantic_sign_char(v)
end semantic_parse_char_literal


(**
 * Evaluate a compile-time integer expression.
 * Implementation lives in semantic_try_eval_const_expr
 *)
recursive function semantic_eval_const_expr(ctx: pTSemanticContext, n: pNode): integer
begin
	var val: integer = 0
	var msg: pcchar = nil

	if not semantic_try_eval_const_expr(ctx, n, @val, @msg) then
		if msg == nil then
			msg := "semantic_eval_const_expr: not an integer constant expression"
		end
		semantic_error_at(n, msg)
	end
	return val
end semantic_eval_const_expr


(*
 * Follow a named alias until the array bound is visible.
 * export type Alias complete Quad keeps the name Quad. Quad is looked
 * up in the current scope, then in each star scope. A missing name
 * stays unresolved. A pointer or a builtin stops.
 *)
function semantic_countof_array_type(ctx: pTSemanticContext, typ: pTType): pTType
begin
	var depth: size_t = 0
	var sym: pTSymbol = nil
	var i: size_t = 0
	var ty: pTType = typ

	if ctx == nil then
		return ty
	end
	while ty <> nil and depth < 64 do
		if ty^.resolved_type <> nil then
			ty := ty^.resolved_type
		elsif ty^.is_pointer or ty^.is_array then
			return ty
		elsif ty^.name == nil or ty^.name_len == 0 or
				type_is_builtin_name(ty^.name, ty^.name_len) then
			return ty
		else
			sym := nil
			if semantic_text_has(ty^.name, ty^.name_len, '.') then
				sym := semantic_star_export_named(ctx, ty^.name, ty^.name_len)
			else
				sym := symtab_lookup(ctx^.scope, ty^.name, ty^.name_len)
			end
			if (sym == nil or sym^.kind <> SYM_KIND_TYPE) and ctx^.star_count > 0 then
				for i := 1 to ctx^.star_count do
					sym := symtab_lookup_current(ctx^.stars[i - 1].scope,
						ty^.name, ty^.name_len)
					if sym <> nil and sym^.kind == SYM_KIND_TYPE then
						break
					end
					sym := nil
				end
			end
			if sym == nil or sym^.kind <> SYM_KIND_TYPE or
					sym^.symbol_type == nil or sym^.symbol_type == ty then
				return ty
			end
			ty := sym^.symbol_type
		end
		depth := depth + 1
	end
	return ty
end semantic_countof_array_type


(**
 * Element count of a COUNTOF operand. Outermost complete fixed array.
 * A slice has no folded bound. A written 0 folds to 0.
 * Sets sizeof_expr.folded and sizeof_expr.count on success.
 * An imported alias is followed to the array it names.
 *)
recursive function semantic_countof_value(ctx: pTSemanticContext, n: pNode, out_val: ^integer, msg: ^pcchar): bool
begin
	var ty: pTType = nil
	var d: pNode = nil

	if n == nil or n^.kind <> NODE_COUNTOF or out_val == nil then
		if msg <> nil then
			msg^ := "semantic_countof_value: missing expression"
		end
		return false
	end

	if n^.sizeof_expr.folded then
		out_val^ := n^.sizeof_expr.count
		return true
	end

	if n^.sizeof_expr.is_type then
		ty := n^.sizeof_expr.target.sizeof_type
		if ty == nil then
			if msg <> nil then
				msg^ := "semantic_countof_value: type operand missing"
			end
			return false
		end
		semantic_resolve_type(ctx, ty, n)
	else
		d := n^.sizeof_expr.target.designator
		if d == nil then
			if msg <> nil then
				msg^ := "semantic_countof_value: designator missing"
			end
			return false
		end
		semantic_resolve_expr(ctx, d)
		if semantic_bare_slice_param(d) <> nil then
			if msg <> nil then
				msg^ := "semantic_countof_value: slice length is not a constant"
			end
			return false
		end
		if semantic_expr_is_slice_struct(d) then
			if msg <> nil then
				msg^ := "semantic_countof_value: slice length is not a constant"
			end
			return false
		end
		ty := semantic_type_of_designator(ctx, d)
		if ty == nil then
			ty := semantic_type_of_expr(ctx, d)
		end
	end

	ty := semantic_countof_array_type(ctx, ty)
	if ty == nil or ty^.is_pointer or not ty^.is_array or ty^.is_slice or ty^.is_incomplete then
		if msg <> nil then
			msg^ := "semantic_countof_value: operand must be a complete array"
		end
		return false
	end

	out_val^ := ty^.array_size as integer
	n^.sizeof_expr.folded := true
	n^.sizeof_expr.count := out_val^
	return true
end semantic_countof_value


(**
 * Try integer const-fold. true + out_val^ on success.
 * A character literal folds to the host int. A string, a real, or any
 * other non-integer returns false and is not an error.
 *)
recursive function semantic_try_eval_const_expr(ctx: pTSemanticContext, n: pNode, out_val: ^integer, msg: ^pcchar): bool
begin
	var sym: pTSymbol = nil
	var left: integer = 0
	var right: integer = 0

	if n == nil or out_val == nil then
		if msg <> nil then
			msg^ := "semantic_eval_const_expr: missing expression"
		end
		return false
	end

	switch n^.kind of
		case NODE_LITERAL:
			if n^.token.kind == TOK_NUMBER then
				out_val^ := semantic_parse_integer_literal(n)
				return true
			end
			if n^.token.kind == TOK_CHAR then
				out_val^ := semantic_parse_char_literal(n)
				return true
			end
			if msg <> nil then
				msg ^ := "semantic_eval_const_expr: not an integer constant expression"
			end
			return false

		case NODE_IDENT:
			sym := symtab_lookup(ctx^.scope, n^.token.start, n^.token.length)
			if sym == nil or sym^.kind <> SYM_KIND_CONST or not sym^.has_const_value then
				if msg <> nil then
					if sym <> nil and sym^.decl <> nil and sym^.decl^.kind == NODE_DEFINE then
						msg^ := "semantic_eval_const_expr: DEFINE is not a constant expression"
					elsif sym <> nil and sym^.kind == SYM_KIND_VAR then
						msg^ := "semantic_eval_const_expr: VAR is not a constant expression"
					elsif sym <> nil and sym^.kind == SYM_KIND_LET then
						msg^ := "semantic_eval_const_expr: LET is not a constant expression"
					else
						msg^ := "semantic_eval_const_expr: expected constant value"
					end
				end
				return false
			end
			out_val^ := sym^.const_value
			return true

		case NODE_PAREN:
			return semantic_try_eval_const_expr(ctx, n^.paren.expr, out_val, msg)

		case NODE_UNARY:
			if n^.unary.op <> TOK_SUB then
				if msg <> nil then
					msg^ := "semantic_eval_const_expr: unsupported unary operator"
				end
				return false
			end
			if not semantic_try_eval_const_expr(ctx, n^.unary.operand, out_val, msg) then
				return false
			end
			out_val^ := -(out_val^)
			return true

		case NODE_BINARY:
			if not semantic_try_eval_const_expr(ctx, n^.binary.left, @left, msg) then
				return false
			end
			if not semantic_try_eval_const_expr(ctx, n^.binary.right, @right, msg) then
				return false
			end
			if n^.binary.op == TOK_ADD then
				out_val^ := left + right
			elsif n^.binary.op == TOK_SUB then
				out_val^ := left - right
			elsif n^.binary.op == TOK_MUL then
				out_val^ := left * right
			elsif n^.binary.op == TOK_DIV then
				if right == 0 then
					if msg <> nil then
						msg^ := "semantic_eval_const_expr: division by zero"
					end
					return false
				end
				out_val^ := left / right
			elsif n^.binary.op == TOK_MOD or n^.binary.op == TOK_KEYWORD_MOD then
				if right == 0 then
					if msg <> nil then
						msg^ := "semantic_eval_const_expr: division by zero"
					end
					return false
				end
				out_val^ := left mod right
			else
				if msg <> nil then
					msg^ := "semantic_eval_const_expr: unsupported binary operator"
				end
				return false
			end
			return true

		case NODE_COUNTOF:
			return semantic_countof_value(ctx, n, out_val, msg)

		else:
			if msg <> nil then
				msg^ := "semantic_eval_const_expr: not a constant expression"
			end
			return false
	end
	return false
end semantic_try_eval_const_expr


(**
 * Register enum members as CONST symbols; set TYPE symbol_type.
 * Called from semantic_resolve_type_decls (Pass  1 1/2).
 *)
procedure semantic_register_enum_type(ctx: pTSemanticContext, en: pNode, type_decl: pNode)
begin
	var i: size_t = 0
	var j: size_t = 0
	var item: pNode = nil
	var other: pNode = nil
	var val: integer = 0
	var next_val: integer = 0
	var sym: pTSymbol = nil
	var int_ty: pTType = nil
	var type_sym: pTSymbol = nil

	if en == nil or en^.kind <> NODE_ENUM_TYPE then
		return
	end
	if type_decl == nil or type_decl^.kind <> NODE_TYPE_DECL then
		return
	end

	int_ty := type_create_named(ctx^.arena, "integer", 7)
	next_val := 0

	for i := 1 to en^.enum_type.count do
		item := en^.enum_type.elements[i - 1]
		if item == nil or item^.kind <> NODE_ENUM_ITEM then
			semantic_error_at(en, "semantic_register_enum_type: invalid enum number")
		end
		if item^.enum_item.name == nil or item^.enum_item.name_len == 0 then
			semantic_error_at(item, "semantic_register_enum_type: enum member has no name")
		end

		for j := 1 to i - 1 do
			other := en^.enum_type.elements[j - 1]
			if other <> nil and other^.enum_item.name_len == item^.enum_item.name_len and
					memcmp(other^.enum_item.name, item^.enum_item.name, item^.enum_item.name_len) == 0 then
				semantic_error_at(item, "semantic_register_enum_type: duplicate enum member")
			end
		end

		if item^.enum_item.value <> nil then
			val := semantic_eval_const_expr(ctx, item^.enum_item.value)
		else
			val := next_val
		end

		item^.enum_item.value_known := true
		item^.enum_item.int_value 	:= val
		next_val := val + 1

		if symtab_lookup_current(ctx^.scope, item^.enum_item.name, item^.enum_item.name_len) <> nil then
			semantic_error_at(item, "semantic_register_enum_type: enum member conflics with existing symbol")
		end

		sym := symbol_create(ctx^.arena, SYM_KIND_CONST, item^.enum_item.name, item^.enum_item.name_len, item)
		sym^.symbol_type 	:= int_ty
		sym^.has_const_value 	:= true
		sym^.const_value 	:= val
		sym^.is_exported 	:= type_decl^.type_decl.is_exported
		symtab_define(ctx^.arena, ctx^.scope, sym)
	end

	type_sym := symtab_lookup(ctx^.scope, type_decl^.type_decl.name, type_decl^.type_decl.name_len)
	if type_sym <> nil then
		type_sym^.symbol_type := type_create_named(ctx^.arena, type_decl^.type_decl.name, type_decl^.type_decl.name_len)
	end
end semantic_register_enum_type


(** 
 * Resolve param / return types inside PROCEDURE/FUNCTION method types.
 *)
procedure semantic_resolve_method_type(ctx: pTSemanticContext, mt: pNode, at: pNode)
begin
	var params: ^pNode = nil
	var count: size_t = 0
	var i: size_t = 0
	var p: pNode = nil

	if mt == nil or mt^.kind <> NODE_METHOD_TYPE then
		return
	end

	if mt^.method_type.return_type <> nil then
		semantic_resolve_type(ctx, mt^.method_type.return_type, at)
		semantic_reject_incomplete(mt^.method_type.return_type, at)
	end

	if mt^.method_type.params <> nil and mt^.method_type.params^.kind == NODE_PARAM_LIST then
		params 	:= mt^.method_type.params^.param_list.params
		count 	:= mt^.method_type.params^.param_list.count
		for i := 1 to count do
			p := params[i-1]
			if p <> nil and p^.param.param_type <> nil then
				semantic_resolve_type(ctx, p^.param.param_type, p)
			end
		end
	end
end semantic_resolve_method_type


(**
 * Pass 1 1/2: resolve all top-level TYPE bodies; refresh sym^.symbol_type.
 *)
procedure semantic_resolve_type_decls(ctx: pTSemanticContext, root: pNode)
begin
	var i: size_t = 0
	var decl: pNode = nil
	var sym: pTSymbol = nil

	if root == nil or root^.kind <> NODE_PROGRAM then
		return
	end

	for i := 1 to root^.program_decl.count do
		decl := root^.program_decl.decls[i-1]
		if decl == nil or decl^.kind <> NODE_TYPE_DECL then
			continue
		end

		if decl^.type_decl.is_forward then
			continue
		end

		if decl^.type_decl.defined_type <> nil then
			semantic_resolve_type(ctx, decl^.type_decl.defined_type, decl)

		elsif decl^.type_decl.struct_body <> nil then
			semantic_resolve_struct_type(ctx, decl^.type_decl.struct_body, decl)

		elsif decl^.type_decl.enum_type <> nil then
			semantic_register_enum_type(ctx, decl^.type_decl.enum_type, decl)

		elsif decl^.type_decl.method_type <> nil then
			semantic_resolve_method_type(ctx, decl^.type_decl.method_type, decl)
		end

		sym := symtab_lookup(ctx^.scope, decl^.type_decl.name, decl^.type_decl.name_len)
		if sym <> nil and decl^.type_decl.defined_type <> nil and 			\
				decl^.type_decl.defined_type^.resolved_type <> nil then
			sym^.symbol_type := decl^.type_decl.defined_type^.resolved_type
		end
	end
end semantic_resolve_type_decls


(**
 * FOR control matches
 *)
function semantic_for_control_matches(ctx: pTSemanticContext, name: const ^char, name_len: size_t): bool
begin
	if ctx == nil or ctx^.for_var_name == nil or ctx^.for_var_len == 0 then
		return false
	elsif name == nil or name_len == 0 then
		return false
	else
		return name_len == ctx^.for_var_len and memcmp(name, ctx^.for_var_name, name_len) == 0
	end
end semantic_for_control_matches


(**
 * If designator is rooted at a forma, return that NODE_PARAM; else nil.
 * Walks IDENT, FIELD_ACCESS, ARRAY_INDEX, and postfix ^ (unary CARET).
 *)
recursive function semantic_designator_param_root(d: pNode): pNode
begin
	if d == nil then
		return nil
	end
	if d^.kind == NODE_IDENT then
		if d^.resolved_sym <> nil and d^.resolved_sym^.kind == SYM_KIND_PARAM and
				d^.resolved_sym^.decl <> nil and d^.resolved_sym^.decl^.kind == NODE_PARAM then
			return d^.resolved_sym^.decl
		end
		return nil
	end
	if d^.kind == NODE_FIELD_ACCESS then
		return semantic_designator_param_root(d^.field_access.record_)
	end
	if d^.kind == NODE_ARRAY_INDEX then
		return semantic_designator_param_root(d^.array_index.array_)
	end
	if d^.kind == NODE_UNARY and d^.unary.op == TOK_CARET then
		return semantic_designator_param_root(d^.unary.operand)
	end
	if d^.kind == NODE_PAREN then
		return semantic_designator_param_root(d^.paren.expr)
	end
	return nil
end semantic_designator_param_root


(**
 * Forbid writes that violate parameter modes.
 * - CONST formal: no rebind and no mutation through the parameter.
 * - REF formal: no rebind of the name. Through-writes stay legal.
 * - Bare formal: the name is a local copy and may be assigned.
 *)
procedure semantic_forbid_param_mode_write(lhs: pNode)
begin
	var param: pNode = nil

	if lhs == nil then
		return
	end

	// Resolve LHS first so resolved_sym is set on idents.
	// Caller should resolve_expr(left) before or we resolve here.
	param := semantic_designator_param_root(lhs)
	if param == nil then
		return
	end

	if param^.param.is_const then
		semantic_error_at(lhs, 
			"semantic_forbid_param_mode_write: cannot write through CONST parameter")
	end

	// REF is the caller's object. A bare formal is a local copy, so n := is
	// legal. CONST was rejected above. A field or index write is not this test.
	if lhs^.kind == NODE_IDENT and param^.param.is_ref then
		semantic_error_at(lhs,
			"semantic_forbid_param_mode_write: cannot assign to non-VAR parameter; use VAR")
	end
end semantic_forbid_param_mode_write


(**
 * Forbid FOR control write
 *)
procedure semantic_forbid_for_control_write(ctx: pTSemanticContext, d: pNode)
begin
	if d == nil then
		return
	elsif d^.kind == NODE_IDENT then
		if semantic_for_control_matches(ctx, d^.token.start, d^.token.length) then
			semantic_error_at(d, "semantic_forbid_for_control_write: FOR control variable is read-only in loop body")
		end
	end
	// phase 1: plan ident only - not array[i] / field
end


(**
 * If designator is rooted at a LET, return that symbol; else nil.
 * Same walk as semantic_designator_param_root.
 *)
recursive function semantic_designator_let_root(d: pNode): pTSymbol
begin
	if d == nil then
		return nil
	end
	if d^.kind == NODE_IDENT then
		if d^.resolved_sym <> nil and 
				(d^.resolved_sym^.kind == SYM_KIND_LET or
					d^.resolved_sym^.kind == SYM_KIND_CONST) then
			return d^.resolved_sym
		end
		return nil
	end
	if d^.kind == NODE_FIELD_ACCESS then
		return semantic_designator_let_root(d^.field_access.record_)
	end
	if d^.kind == NODE_ARRAY_INDEX then
		return semantic_designator_let_root(d^.array_index.array_)
	end
	if d^.kind == NODE_UNARY and d^.unary.op == TOK_CARET then
		return semantic_designator_let_root(d^.unary.operand)
	end
	if d^.kind == NODE_PAREN then
		return semantic_designator_let_root(d^.paren.expr)
	end
	return nil
end semantic_designator_let_root


(**
 * Forbid writes that violate LET immutability.
 * 	- Bare name: no rebind (n :=, INC(n), DEC(n)).
 * 	- Through-selector on a non-pointer LET: no mutation of the bound value.
 * 	- Through-selector on a pointer LET: allowed (object may be VAR).
 *)
procedure semantic_forbid_let_write(lhs: pNode)
begin
	var sym: pTSymbol = nil

	if lhs == nil then
		return
	end

	sym := semantic_designator_let_root(lhs)
	if sym == nil then
		return
	end

	if lhs^.kind == NODE_IDENT then
		semantic_error_at(lhs, 
			"semantic_forbid_let_write: cannot assign to LET binding")

	// vvv --- TODO: do we really want this? --- vvv //
	// elsif not semantic_type_is_pointer(sym^.symbol_type) then
	// 	semantic_error_at(lhs,
	// 		"semantic_forbid_let_write: cannot mutate a LET binding")
	end
end semantic_forbid_let_write


(**
 * @ of a LET or declaration CONST would yield a mutable C pointer to
 * storage that TMod-c must not alias. Read-only `const ^T = @n` can wait.
 *)
procedure semantic_forbid_at_immutable(operand: pNode)
begin
	var sym: pTSymbol = nil

	if operand == nil then
		return
	end

	sym := semantic_designator_let_root(operand)
	if sym == nil then
		return
	end

	semantic_error_at(operand,
		"semantic_forbid_at_immutable: cannot take address of LET or CONST")
end semantic_forbid_at_immutable


(*
 * Remember a VAR, LET, or CONST defined while a body is open.
 * File-scope names stay off this list.
 *)
procedure semantic_track_local(ctx: pTSemanticContext, sym: pTSymbol)
begin
	if ctx == nil or sym == nil or ctx^.enclosing_func == nil then
		return
	end
	if sym^.kind <> SYM_KIND_VAR and sym^.kind <> SYM_KIND_LET and
			sym^.kind <> SYM_KIND_CONST then
		return
	end
	arena_append_ptr(ctx^.arena,
		(@ctx^.local_syms) as ppvoid,
		@ctx^.local_count,
		@ctx^.local_cap,
		sym)
end semantic_track_local


(*
 * A read of a local or a parameter. A bare := target does not count.
 *)
procedure semantic_note_local_read(ctx: pTSemanticContext, sym: pTSymbol)
begin
	if ctx == nil or sym == nil or not ctx^.count_local_read then
		return
	end
	// if sym^.kind == SYM_KIND_VAR or sym^.kind == SYM_KIND_LET or
	// 		sym^.kind == SYM_KIND_CONST then
	if sym^.kind == SYM_KIND_VAR or sym^.kind == SYM_KIND_LET or
			sym^.kind == SYM_KIND_CONST or sym^.kind == SYM_KIND_PARAM then
		sym^.was_read := true
	end
end semantic_note_local_read


(*
 * Warn for each local in this body that was never read.
 * The list is cleared for the next body.
 *)
procedure semantic_warn_unread_locals(ctx: pTSemanticContext)
begin
	var i: size_t = 0
	var sym: pTSymbol = nil
	var at: pNode = nil

	if ctx == nil then
		return
	end
	for i := 1 to ctx^.local_count do
		sym := ctx^.local_syms[i - 1]
		if sym == nil or sym^.was_read then
			continue
		end
		at := sym^.decl
		if ctx^.arena <> nil then
			inc(ctx^.arena^.warnings)
		end
		if at <> nil then
			fprintf(stderr,
				"WARNING: line %d col %d: semantic_warn_unread_locals: %.*s is never read\n",
				at^.token.line, at^.token.column,
				sym^.name_len as int, sym^.name)
		else
			fprintf(stderr,
				"WARNING: semantic_warn_unread_locals: %.*s is never read\n",
				sym^.name_len as int, sym^.name)
		end
	end
	ctx.local_count := 0
end semantic_warn_unread_locals


(*
 * Warn for each formal in this body that was never read.
 * The flag is off unless --unused-parameter was passed.
 * A prototype has no body, so it is not checked.
 *)
procedure semantic_warn_unread_params(ctx: pTSemanticContext, params: ^pNode, count: size_t)
begin
	var i: size_t = 0
	var param: pNode = nil
	var sym: pTSymbol = nil

	if ctx == nil or not ctx^.warn_unused_param or params == nil then
		return
	end
	for i := 1 to count do
		param := params[i - 1]
		if param == nil or param^.kind <> NODE_PARAM then
			continue
		end
		if param^.param.name == nil or param^.param.name_len == 0 then
			continue
		end
		sym := symtab_lookup_current(ctx^.scope, param^.param.name, param^.param.name_len)
		if sym == nil or sym^.kind <> SYM_KIND_PARAM or sym^.was_read then
			continue
		end
		if sym^.decl <> param then
			continue
		end
		if ctx^.arena <> nil then
			inc(ctx^.arena^.warnings)
		end
		fprintf(stderr, 
			"WARNING: line %d col %d: semantic_warn_unread_params: %.*s is never read\n",
			param^.token.line, param^.token.column,
			sym^.name_len as int, sym^.name)
	end
end semantic_warn_unread_params


(** 
* Define one symbol in the current scope.
*)
procedure semantic_define(ctx: pTSemanticContext, kind: SymbolKind,
							name: const ^char, name_len: size_t,
							symbol_type: ^TType, decl: pNode, is_exported: bool)
begin
	var sym: pTSymbol = nil

	if ctx == nil or ctx^.scope == nil then
		semantic_error_at(decl, "semantic_define: internal error: no active scope")
	end

	if type_is_builtin_name(name, name_len) then
		if ctx^.arena <> nil then
			inc(ctx^.arena^.warnings)
		end
		fprintf(stderr, "WARNING: semantic_define: cannot shadow builtin types\n")
	end

	sym := symbol_create(ctx^.arena, kind, name, name_len, decl)
	sym^.symbol_type 	:= symbol_type
	sym^.is_exported 	:= is_exported

	if kind == SYM_KIND_LET then
		symtab_define_let(ctx^.arena, ctx^.scope, sym)
	else
		symtab_define(ctx^.arena, ctx^.scope, sym)
	end
	semantic_track_local(ctx, sym)
end


(**
 * Define a symbol, or refine an existing IMPORT in the current scope.
 *)
procedure semantic_define_or_refine(ctx: pTSemanticContext, kind: SymbolKind,
									name: const ^char, name_len: size_t,
									symbol_type: ^TType, decl: pNode, is_exported: bool)
begin
	var existing: pTSymbol = nil
	var sym: pTSymbol = nil

	if ctx == nil or ctx^.scope == nil then
		semantic_error_at(decl, "semantic_define_or_refine: internal error: no active scope")
	end

	if type_is_builtin_name(name, name_len) then
		semantic_error_at(decl, "semantic_define_or_refine: cannot shadow builtin types")
	end

	existing := symtab_lookup_current(ctx^.scope, name, name_len)
	sym := symbol_create(ctx^.arena, kind, name, name_len, decl)
	sym^.symbol_type := symbol_type
	sym^.is_exported := is_exported

	if existing == nil then
		symtab_define(ctx^.arena, ctx^.scope, sym)
		semantic_track_local(ctx, sym)
	elsif existing^.kind == SYM_KIND_IMPORT then
		symtab_refine_symbol(ctx^.arena, ctx^.scope, existing, sym)
	else
		semantic_error_at(decl, "semantic_define_or_refine: duplicate symbol")
	end
end semantic_define_or_refine


(*
 * Import of integer|cardinal|real|string is the one unit bind
 * (Language Report 5.5). Prelude TYPE has decl == nil.
 *)
procedure semantic_bind_portable_import(ctx: pTSemanticContext, loc: pNode,
		name: const ^char, name_len: size_t)
begin
	var existing: pTSymbol =nil
	var sym: pTSymbol = nil

	if ctx == nil or ctx^.scope == nil then
		semantic_error_at(loc, "semantic_bind_portable_import: internal error: no active scope")
	end

	existing := symtab_lookup_current(ctx^.scope, name, name_len)
	sym := symbol_create(ctx^.arena, SYM_KIND_TYPE, name, name_len, loc)
	sym^.symbol_type := nil
	sym^.is_exported := false

	if existing == nil then
		symtab_define(ctx^.arena, ctx^.scope, sym)
	elsif existing^.kind == SYM_KIND_TYPE and existing^.decl == nil then
		symtab_refine_symbol(ctx^.arena, ctx^.scope, existing, sym)
	elsif existing^.kind == SYM_KIND_TYPE and existing^.decl <> nil then
		semantic_error_at(loc,
			"semantic_bind_portable_import: portable type already bound in this unit")
	else
		semantic_error_at(loc,
			"semantic_bind_portable_import: cannot bind portable type over existing symbol")
	end
end semantic_bind_portable_import


(*
 * Define a symbol, complete a prior FORWARD, or refine IMPORT.
 *)
procedure semantic_define_or_complete_forward(ctx: pTSemanticContext, kind: SymbolKind,
										name: const ^char, name_len: size_t,
										symbol_type: ^TType, decl: pNode, is_exported: bool)
begin
	var existing: pTSymbol = nil
	var sym: pTSymbol = nil

	if ctx == nil or ctx^.scope == nil then
		semantic_error_at(decl, "semantic_define_or_complete_forward: internal error: no active scope")
	end

	// Fixed builtins (bool/byte/char and C-ish prelude names) cannot be redefined.
	// Portable four may be bound once as TYPE (prelude entry has decl == nil).
	if type_is_builtin_name(name, name_len) then
		if not (kind == SYM_KIND_TYPE and type_is_portable_rebindable(name, name_len)) then
			semantic_error_at(decl,
				"semantic_define_or_complete_forward: cannot rebind or shadow this builtin type")
		end
	end

	existing := symtab_lookup_current(ctx^.scope, name, name_len)
	sym := symbol_create(ctx^.arena, kind, name, name_len, decl)
	sym^.symbol_type := symbol_type
	sym^.is_exported := is_exported

	if existing == nil then
		symtab_define(ctx^.arena, ctx^.scope, sym)
	elsif existing^.kind == SYM_KIND_IMPORT then
		symtab_refine_symbol(ctx^.arena, ctx^.scope, existing, sym)
	elsif (existing^.kind == SYM_KIND_PROC or existing^.kind == SYM_KIND_FUNC) and
			existing^.decl <> nil and existing^.decl^.proc_decl.is_forward and
			decl^.proc_decl.is_forward == false then
		symtab_refine_symbol(ctx^.arena, ctx^.scope, existing, sym)
	elsif existing^.kind == SYM_KIND_TYPE and
			existing^.decl <> nil and existing^.decl^.kind == NODE_TYPE_DECL and
			existing^.decl^.type_decl.is_forward and
			decl <> nil and decl^.kind == NODE_TYPE_DECL and
			decl^.type_decl.is_forward == false then
		symtab_refine_symbol(ctx^.arena, ctx^.scope, existing, sym)
	elsif kind == SYM_KIND_TYPE and type_is_portable_rebindable(name, name_len) and
			existing^.kind == SYM_KIND_TYPE then
		// First unit binding or integer|cardinal|real|string (prelude: decl == nil).
		if existing^.decl == nil and decl <> nil and decl^.kind == NODE_TYPE_DECL and
				decl^.type_decl.is_forward == false then
			symtab_refine_symbol(ctx^.arena, ctx^.scope, existing, sym)
		elsif existing^.decl <> nil then
			semantic_error_at(decl,
				"semantic_define_or_complete_forward: portable type already bound in this unit")
		else
			semantic_error_at(decl, 
				"semantic_define_or_complete_forward: invalid portable type binding")
		end
	else
		semantic_error_at(decl, "semantic_define_or_complete_forward: duplicate symbol")
	end
end semantic_define_or_complete_forward


function semantic_text_has(s: const ^char, n: size_t, ch: char): bool
begin
	var i: size_t = 0

	if s == nil then
		return false
	end
	while i < n do
		if s[i] == ch then
			return true
		end
		inc(i)
	end
	return false
end semantic_text_has


(*
 * Package C spelling. is_entry keeps the qualident only (tmodc__arena).
 * Any other export appends __ and the .mh name (tmodc__arena__Point__print).
 * 512 is he mangled-name cap.
 *)
function semantic_spell_c_name(ctx: pTSemanticContext, at: pNode,
		qual: const ^char, qual_len: size_t,
		export_name: const ^char, export_len: size_t, is_entry: bool): ^char
begin
	var buf: array[512] of char
	var n: size_t = 0
	var i: size_t = 0

	if qual == nil or qual_len == 0 then
		return nil
	end
	while i < qual_len do
		if qual[i] == '.' then
			if n + 2 >= 512 then
				semantic_error_at(at, "semantic_spell_c_name: C name exceeds 512")
			end
			buf[n] := '_'
			buf[n+1] := '_'
			n := n + 2
		else
			if n + 1 >= 512 then
				semantic_error_at(at, "semantic_spell_c_name: C name exceeds 512")
			end
			buf[n] := qual[i]
			inc(n)
		end
		inc(i)
	end
	if not is_entry then
		if export_name == nil or n + 2 + export_len >= 512 then
			semantic_error_at(at, "semantic_spell_c_name: C name exceeds 512")
		end
		buf[n] := '_'
		buf[n + 1] := '_'
		n := n + 2
		memcpy(@buf[n], export_name, export_len)
		n := n + export_len
	end
	buf[n] := 0
	return semantic_arena_strndup(ctx^.arena, @buf[0], n)
end semantic_spell_c_name


function semantic_qual_has_dot(s: const ^char, n: size_t): bool
begin
	return semantic_text_has(s, n, '.')
end semantic_qual_has_dot


procedure semantic_apply_import_c_name(ctx: pTSemanticContext, at: pNode,
		sym: pTSymbol, qual: const ^char, qual_len: size_t,
		exp: const ^MhExport, unit_name: const ^char, unit_len: size_t)
begin
	var is_entry: bool = false
	var kind: SymbolKind = SYM_KIND_UNKNOWN

	if sym == nil or exp == nil or not semantic_qual_has_dot(qual, qual_len) then
		return
	end
	// "fixtures/i32alias.mh" is a file paht. tmodc.arena is a qualident.
	if qual[0] == '"' then
		return
	end
	// DEFINE keeps the macro text. The paired .h carries #define
	if exp^.kind == MH_KIND_DEFINE then
		return
	end
	kind := mh_export_to_symkind(exp^.kind)
	is_entry := (kind == SYM_KIND_PROC or kind == SYM_KIND_FUNC) and
		unit_name <> nil and
		semantic_names_equal(exp^.name, exp^.name_len, unit_name, unit_len)
	sym^.c_name := semantic_spell_c_name(ctx, at, qual, qual_len, 
		exp^.name, exp^.name_len, is_entry)
	sym^.c_name_len := strlen(sym^.c_name)
end semantic_apply_import_c_name


function semantic_symbol_is_extern(root: pNode, sym: pTSymbol): bool
begin
	var i: size_t = 0
	var j: size_t = 0
	var d: pNode = nil

	if sym == nil or sym^.decl == nil then
		return false
	end
	if sym^.decl^.kind == NODE_PROC_DECL or sym^.decl^.kind == NODE_FUNC_DECL then
		return sym^.decl^.proc_decl.is_extern
	end
	if sym^.decl^.kind == NODE_TYPE_DECL then
		return sym^.decl^.type_decl.is_extern
	end
	if root == nil then
		return false
	end
	for i := 1 to root^.program_decl.count do
		d := root^.program_decl.decls[i - 1]
		if d == nil or d^.kind <> NODE_VAR_DECL or not d^.var_decl.is_extern then
			continue
		end
		for j := 1 to d^.var_decl.count do
			if d^.var_decl.items[j - 1] == sym^.decl then
				return true
			end
		end
	end
	return false
end semantic_symbol_is_extern


(*
 * Defining unit. NO package path: leave C names alone.
 * The module entry is the qualident. Every other export is qualident__name.
 *)
procedure semantic_stamp_unit_exports(ctx: pTSemanticContext, root: pNode)
begin
	var i: size_t = 0
	var sym: pTSymbol = nil
	var qual: array[512] of char
	var qual_len: size_t = 0
	var is_entry: bool = false

	if ctx == nil or ctx^.scope == nil or ctx^.package_path_len == 0 then
		return
	end
	if ctx^.package_path_len + 1 + ctx^.unit_name_len >= 512 then
		semantic_error_at(root, "semantic_stamp_unit_exports: module qualident exceeds 512")
	end
	memcpy(@qual[0], ctx^.package_path, ctx^.package_path_len)
	qual_len := ctx^.package_path_len
	qual[qual_len] := '.'
	qual_len += 1
	memcpy(@qual[qual_len], ctx^.unit_name, ctx^.unit_name_len)
	qual_len += ctx^.unit_name_len
	qual[qual_len] := 0

	for i := 1 to ctx^.scope^.count do
		sym := ctx^.scope^.symbols[i - 1]
		if sym == nil or not sym^.is_exported then
			continue
		end
		if sym^.kind <> SYM_KIND_TYPE and sym^.kind <> SYM_KIND_CONST and
				sym^.kind <> SYM_KIND_VAR and sym^.kind <> SYM_KIND_PROC and
				sym^.kind <> SYM_KIND_FUNC then
			continue
		end
		if semantic_symbol_is_extern(root, sym) then
			continue
		end
		is_entry := (sym^.kind == SYM_KIND_PROC or sym^.kind == SYM_KIND_FUNC) and
			semantic_names_equal(sym^.name, sym^.name_len,
				ctx^.unit_name, ctx^.unit_name_len)
		sym^.c_name := semantic_spell_c_name(ctx, sym^.decl, @qual[0], qual_len,
			sym^.name, sym^.name_len, is_entry)
		sym^.c_name_len := strlen(sym^.c_name)
		if sym^.decl <> nil then
			sym^.decl^.resolved_sym := sym
			if sym^.decl^.kind == NODE_TYPE_DECL and
					sym^.decl^.type_decl.struct_body <> nil then
				sym^.decl^.type_decl.struct_body^.resolved_sym := sym
			end
		end
	end
end semantic_stamp_unit_exports


recursive function semantic_collect_chain(n: pNode, parts: ^TNameParts): bool
begin
	if n == nil or parts == nil then
		return false
	end
	if n^.kind == NODE_IDENT then
		if parts^.count >= 16 then
			return false
		end
		parts^.text[parts^.count] := n^.ident.value
		parts^.len[parts^.count] := n^.ident.length
		parts^.count := parts^.count + 1
		return true
	end
	if n^.kind == NODE_FIELD_ACCESS then
		if not semantic_collect_chain(n^.field_access.record_, parts) then
			return false
		end
		if parts^.count >= 16 then
			return false
		end
		parts^.text[parts^.count] := n^.field_access.field_name
		parts^.len[parts^.count] := n^.field_access.field_len
		parts^.count := parts^.count + 1
		return true
	end
	return false
end semantic_collect_chain


(*
 * How many leading components of parts equal this module qualident.
 * The qualident must be consumed whole.
 *)
function semantic_star_match_count(star: TStarImport, parts: TNameParts): size_t
begin
	var i: size_t = 0
	var part_i: size_t = 0
	var start: size_t = 0
	var comp: size_t = 0

	if star.alias_len > 0 then
		if parts.count == 0 or parts.len[0] <> star.alias_len or
				memcmp(parts.text[0], star.alias, star.alias_len) <> 0 then
			return 0
		end
		return 1
	end

	while i < star.qual_len and part_i < parts.count do
		start := i
		while i < star.qual_len and star.qual[i] <> '.' do
			inc(i)
		end
		comp := i - start
		if comp <> parts.len[part_i] or
				memcmp(star.qual + start, parts.text[part_i], comp) <> 0 then
			return 0
		end
		inc(part_i)
		if i < star.qual_len and star.qual[i] == '.' then
			inc(i)
		end
	end
	if i <> star.qual_len then
		return 0
	end
	return part_i
end semantic_star_match_count


function semantic_best_star(ctx: pTSemanticContext, parts: TNameParts): int
begin
	var i: size_t = 0
	var best: int = -1
	var best_n: size_t = 0
	var n: size_t = 0

	if ctx == nil then
		return -1
	end
	for i := 1 to ctx^.star_count do
		n := semantic_star_match_count(ctx^.stars[i - 1], parts)
		if n > best_n then
			best_n := n
			best := (i - 1) as int
		end
	end
	return best
end semantic_best_star


function semantic_star_find(ctx: pTSemanticContext, index: int,
		name: const ^char, name_len: size_t): pTSymbol
begin
	if ctx == nil or index < 0 or name == nil or name_len == 0 then
		return nil
	end
	return symtab_lookup_current(ctx^.stars[index as size_t].scope, name, name_len)
end semantic_star_find


function semantic_star_export_named(ctx: pTSemanticContext,
		dotted: const ^char, dotted_len: size_t): pTSymbol
begin
	var parts: TNameParts
	var i: size_t = 0
	var start: size_t = 0
	var best: int = -1
	var matched: size_t = 0

	parts.count := 0
	while i < dotted_len do
		if parts.count >= 16 then
			return nil
		end
		start := i
		while i < dotted_len and dotted[i] <> '.' do
			inc(i)
		end
		parts.text[parts.count] := dotted + start
		parts.len[parts.count] := i - start
		parts.count := parts.count + 1
		if i < dotted_len and dotted[i] == '.' then
			inc(i)
		end
	end
	best := semantic_best_star(ctx, parts)
	if best < 0 then
		return nil
	end
	matched := semantic_star_match_count(ctx^.stars[best as size_t], parts)
	if matched + 1 <> parts.count then
		return nil
	end
	return semantic_star_find(ctx, best,
		parts.text[parts.count - 1], parts.len[parts.count - 1])
end semantic_star_export_named


procedure semantic_bind_star_symbol(n: pNode, sym: pTSymbol)
begin
	if n == nil or sym == nil then
		return
	end
	n^.resolved_sym := sym
end semantic_bind_star_symbol


(*
 * True when this field chain is a star module for one export of it.
 * A longer chain (module.var.field) returns false so the export node binds
 * and the leftover selectors stay fields.
 *)
function semantic_bind_star_designator(ctx: pTSemanticContext, n: pNode): bool
begin
	var parts: TNameParts
	var best: int = -1
	var matched: size_t = 0
	var sym: pTSymbol = nil

	parts.count := 0
	if not semantic_collect_chain(n, @parts) or parts.count == 0 then
		return false
	end
	best := semantic_best_star(ctx, parts)
	if best < 0 then
		return false
	end
	matched := semantic_star_match_count(ctx^.stars[best as size_t], parts)
	if matched == 0 then
		return false
	end
	if matched == parts.count then
		sym := semantic_star_find(ctx, best,
			ctx^.stars[best as size_t].unit_name,
			ctx^.stars[best as size_t].unit_len)
		if sym == nil then
			semantic_error_at(n, "semantic_bind_star_designator: module has no entry")
		end
		semantic_bind_star_symbol(n, sym)
		return true
	end
	if matched + 1 == parts.count then
		sym := semantic_star_find(ctx, best,
			parts.text[parts.count - 1], parts.len[parts.count - 1])
		if sym == nil then
			semantic_error_at(n, "semantic_bind_star_designator:name not exported")
		end
		semantic_bind_star_symbol(n, sym)
		return true
	end
	return false
end semantic_bind_star_designator


function semantic_try_star_call(ctx: pTSemanticContext, n: pNode): bool
begin
	var parts: TNameParts
	var best: int = -1
	var matched: size_t = 0
	var sym: pTSymbol = nil

	parts.count := 0
	if n == nil or n^.call.receiver_expr == nil then
		return false
	end
	if not semantic_collect_chain(n^.call.receiver_expr, @parts) then
		return false
	end
	if parts.count >= 16 then
		return false
	end
	parts.text[parts.count] := n^.call.name
	parts.len[parts.count] := n^.call.name_len
	parts.count := parts.count + 1
	best := semantic_best_star(ctx, parts)
	if best < 0 then
		return false
	end
	matched := semantic_star_match_count(ctx^.stars[best as size_t], parts)
	if matched == parts.count then
		sym := semantic_star_find(ctx, best,
			ctx^.stars[best as size_t].unit_name,
			ctx^.stars[best as size_t].unit_len)
		if sym == nil then
			semantic_error_at(n, "semantic_try_star_call: module has no entry")
		end
	elsif matched + 1 == parts.count then
		sym := semantic_star_find(ctx, best, n^.call.name, n^.call.name_len)
		if sym == nil then
			semantic_error_at(n, "semanitc_try_star_call: name not exported")
		end
	else
		return false
	end
	n^.resolved_sym := sym
	n^.call.receiver_expr := nil
	n^.call.callee_expr := nil
	n^.call.method_owner := nil
	n^.call.method_owner_len := 0
	return true
end semantic_try_star_call


function semantic_try_star_method(ctx: pTSemanticContext, n: pNode): bool
begin
	var parts: TNameParts
	var best: int = -1
	var matched: size_t = 0
	var owner: const ^char = nil
	var owner_len: size_t = 0
	var mangled: ^char = nil
	var sym: pTSymbol = nil
	var i: size_t = 0
	var start: size_t = 0

	if n == nil or n^.call.method_owner == nil or
			not semantic_text_has(n^.call.method_owner, n^.call.method_owner_len, '.') then
		return false
	end
	parts.count := 0
	owner := n^.call.method_owner
	owner_len := n^.call.method_owner_len
	i := 0
	while i < owner_len do
		if parts.count >= 16 then
			semantic_error_at(n, "semantic_try_star_method: qualident is too long")
		end
		start := i
		while i < owner_len and owner[i] <> '.' do
			inc(i)
		end
		parts.text[parts.count] := owner + start
		parts.len[parts.count] := i - start
		parts.count := parts.count + 1
		if i < owner_len and owner[i] == '.' then
			inc(i)
		end
	end
	best := semantic_best_star(ctx, parts)
	if best < 0 then
		semantic_error_at(n, "semantic_try_star_method: unknown module")
	end
	matched := semantic_star_match_count(ctx^.stars[best as size_t], parts)
	if matched + 1 <> parts.count then
		semantic_error_at(n, "semantic_try_star_method: expected Type after the module")
	end
	mangled := semantic_mangle_method(ctx^.arena,
		parts.text[parts.count - 1], parts.len[parts.count - 1],
		n^.call.name, n^.call.name_len)
	sym := semantic_star_find(ctx, best, mangled,
		parts.len[parts.count - 1] + 2 + n^.call.name_len)
	if sym == nil then
		semantic_error_at(n, "semantic_try_star_method: method not exported")
	end
	n^.resolved_sym := sym

	// Peel compares the type's source name, not the package qualident.
	n^.call.method_owner := parts.text[parts.count - 1]
	n^.call.method_owner_len := parts.len[parts.count - 1]
	return true
end semantic_try_star_method


(**
 * Register one IMPORT item in the current scope (foreign / minimal symbol).
 *)
procedure semantic_register_import_item(ctx: pTSemanticContext, item: pNode)
begin
	var name: const ^char = nil
	var name_len: size_t = 0
	var c_name: const ^char = nil
	var c_len: size_t = 0
	var sym: pTSymbol = nil

	if item == nil or item^.kind <> NODE_IMPORT_ITEM then
		semantic_error_at(item, "semantic_register_import_item: expected import item")
	end

	// C spelling. A .h header is not read; the written name is the claim.
	if item^.import_item.method_owner <> nil and item^.import_item.method_owner_len > 0 then
		c_name := semantic_mangle_method(ctx^.arena,
			item^.import_item.method_owner, item^.import_item.method_owner_len,
			item^.import_item.qualident, item^.import_item.qualident_len)
		c_len := item^.import_item.method_owner_len + 2 + item^.import_item.qualident_len
	else
		c_name := item^.import_item.qualident
		c_len := item^.import_item.qualident_len
	end

	if item^.import_item.import_alias <> nil and item^.import_item.import_alias_len > 0 then
		name 		:= item^.import_item.import_alias
		name_len 	:= item^.import_item.import_alias_len
	else
		name 		:= c_name
		name_len 	:= c_len
	end

	if name == nil or name_len == 0 then
		semantic_error_at(item, "semantic_register_import_item: import item has no name")
	end

	semantic_define(ctx, SYM_KIND_IMPORT, name, name_len, nil, item, false)
	sym := symtab_lookup_current(ctx^.scope, name, name_len)
	if sym <> nil and c_name <> nil and c_len > 0 and
			not semantic_names_equal(name, name_len, c_name, c_len) then
		sym^.c_name := c_name
		sym^.c_name_len := c_len
	end
end semantic_register_import_item


(*
 * Arena copy of n bytes + NUL (for .mh strings that die at mh_module_free).
 *)
function semantic_arena_strndup(arena: ^Arena, s: const ^char, n: size_t): ^char
begin
	var p: ^char = nil

	if arena == nil or s == nil or n == 0 then
		return nil
	end
	p := arena_alloc(arena, n + 1) as ^char
	memcpy(p, s, n)
	p[n] := '\0'
	return p
end semantic_arena_strndup


(*
 * Build TType from .mh type-spec fields (name may be multi-word, e.g. "long long").
 *)
recursive function semantic_mh_make_type(ctx: pTSemanticContext,
		spec: const ^MhTypeSpec): pTType
begin
	var ty: pTType = nil
	var el: pTType = nil
	var nm: ^char = nil

	if ctx == nil or spec == nil then
		return nil
	end
	if spec^.is_array then
		if spec^.element == nil then
			return nil
		end
		el := semantic_mh_make_type(ctx, spec^.element)
		if el == nil then
			return nil
		end
		if spec^.is_incomplete then
			ty := type_create_incomplete(ctx^.arena, el)
		else
			ty := type_create_array(ctx^.arena, el, spec^.array_size)
			ty^.is_slice := spec^.is_slice
		end
		ty^.is_const := spec^.is_const
		ty^.is_pointer := spec^.is_pointer
		return ty
	end
	// The unit that exported the set already checked the enum. Do not walk it again.
	if spec^.is_set then
		if spec^.is_pointer then
			semantic_error_at(nil, "semantic_mh_make_type: a set type is not a pointer")
		end
		if spec^.element == nil then
			return nil
		end
		el := semantic_mh_make_type(ctx, spec^.element)
		if el == nil then
			return nil
		end
		ty := type_create_set(ctx^.arena, el)
		ty^.is_const := spec^.is_const
		return ty
	end
	if spec^.name == nil or spec^.name_len == 0 then
		return nil
	end
	if spec^.name_len == 6 and memcmp(spec^.name, "opaque", 6) == 0 then
		if not spec^.is_pointer then
			semantic_error_at(nil, "semantic_mh_make_type: bare opaque is not a type-spec")
		end
		ty := type_create_opaque(ctx^.arena)
		ty^.is_const := spec^.is_const
		ty^.is_pointer := true
		return ty
	end
	nm := semantic_arena_strndup(ctx^.arena, spec^.name, spec^.name_len)
	ty := type_create_named(ctx^.arena, nm, spec^.name_len)
	ty^.is_const := spec^.is_const
	ty^.is_pointer := spec^.is_pointer
	ty^.width := spec^.width
	return ty
end semantic_mh_make_type


(*
 * Synthetic NODE_PROC_DECL / NODE_FUNC_DECL from MhExport signature.
 * loc: import item (token for diagnostics). name/name_len: symtab bind name
 * (often mangled).
 *)
function semantic_mh_make_proc_decl(ctx: pTSemanticContext, exp: const ^MhExport,
		loc: pNode, name: const ^char, name_len: size_t,
		kind: SymbolKind): pNode
begin
	var decl: pNode = nil
	var pl: pNode = nil
	var param: pNode = nil
	var ty: pTType = nil
	var i: size_t = 0
	var f: const ^MhFormal = nil
	var pname: ^char = nil
	var pbuf: array[32] of char
	var nkind: NodeKind = NODE_PROC_DECL
	var tok: TToken

	if ctx == nil or exp == nil or not exp^.has_signature then
		return nil
	end
	if kind <> SYM_KIND_PROC and kind <> SYM_KIND_FUNC then
		return nil
	end

	if loc <> nil then
		tok := loc^.token
	else
		// arena-zeroed node_create path: zero token
		tok.kind := 0
		tok.start := nil
		tok.length := 0
		tok.line := 0
		tok.column := 0
		tok.error_msg := nil
	end

	if kind == SYM_KIND_FUNC then
		nkind := NODE_FUNC_DECL
	end

	decl := node_create(ctx^.arena, nkind, tok)
	decl^.proc_decl.name := name
	decl^.proc_decl.name_len := name_len
	decl^.proc_decl.method_owner := nil
	decl^.proc_decl.method_owner_len := 0
	decl^.proc_decl.params := nil
	decl^.proc_decl.return_type := nil
	decl^.proc_decl.body := nil
	decl^.proc_decl.is_exported := false
	decl^.proc_decl.is_recursive := false
	decl^.proc_decl.is_infix := exp^.is_infix
	decl^.proc_decl.is_extern := exp^.is_extern
	decl^.proc_decl.is_forward := false
	decl^.proc_decl.is_function := (kind == SYM_KIND_FUNC)
	decl^.proc_decl.receiver := nil

	if exp^.is_method and exp^.method_owner <> nil and exp^.method_owner_len > 0 then
		decl^.proc_decl.method_owner := semantic_arena_strndup(ctx^.arena,
			exp^.method_owner, exp^.method_owner_len)
		decl^.proc_decl.method_owner_len := exp^.method_owner_len
	end

	// Parameter list (may be empty "()")
	pl := node_create(ctx^.arena, NODE_PARAM_LIST, tok)
	pl^.param_list.params := nil
	pl^.param_list.count := 0
	pl^.param_list.capacity := 0
	pl^.param_list.has_ellipsis := false

	for i := 1 to exp^.formal_count do
		f := @exp^.formals[i - 1]
		if f <> nil and f^.is_ellipsis then
			if i == 1 then
				semantic_error_at(loc, "semantic_mh_make_proc_decl: '...' requires at least one named formal")
			end
			if i <> exp^.formal_count then
				semantic_error_at(loc, "semantic_mh_make_proc_decl: '...' must be the last formal")
			end
			pl^.param_list.has_ellipsis := true
			continue
		end
		if f == nil then
			semantic_error_at(loc, "semantic_mh_make_proc_decl: formal missing")
		end

		ty := semantic_mh_make_type(ctx, @f^.spec)
		if ty == nil then
			semantic_error_at(loc, "semantic_mh_make_proc_decl: cannot build formal type")
		end

		// Dummy name "_0", "_1", ... (codegen formals do not need real names)
		snprintf(@pbuf[0], 32, "_%zu", i - 1)
		pname := semantic_arena_strndup(ctx^.arena, @pbuf[0], strlen(@pbuf[0]))

		param := node_create(ctx^.arena, NODE_PARAM, tok)
		param^.param.name := pname
		param^.param.name_len := strlen(pname)
		param^.param.param_type := ty
		param^.param.is_var := f^.is_var
		param^.param.is_ref := f^.is_ref
		param^.param.is_const := f^.is_const

		arena_append_ptr(ctx^.arena,
			(@pl^.param_list.params) as ppvoid,
			@pl^.param_list.count,
			@pl^.param_list.capacity,
			param)
	end

	decl^.proc_decl.params := pl

	if exp^.has_result then
		decl^.proc_decl.return_type := semantic_mh_make_type(ctx, @exp^.result)
	end

	return decl
end semantic_mh_make_proc_decl


recursive procedure semantic_mh_fill_fields(ctx: pTSemanticContext, st: pNode,
		fields: const ^MhField, count: size_t, tok: TToken, loc: pNode)
begin
	var i: size_t = 0
	var f: const ^MhField = nil
	var field: pNode = nil
	var nested: pNode = nil

	for i := 1 to count do
		f := @fields[i - 1]
		field := node_create(ctx^.arena, NODE_FIELD_DECL, tok)
		field^.field_decl.initializer := nil
		if f^.is_anon_union then
			nested := node_create(ctx^.arena, NODE_STRUCT_DECL, tok)
			nested^.struct_decl.name := nil
			nested^.struct_decl.name_len := 0
			nested^.struct_decl.extends_type := nil
			nested^.struct_decl.fields := nil
			nested^.struct_decl.field_count := 0
			nested^.struct_decl.field_capacity := 0
			nested^.struct_decl.is_exported := false
			nested^.struct_decl.is_packed := false
			nested^.struct_decl.is_union := true
			semantic_mh_fill_fields(ctx, nested, f^.fields, f^.field_count, tok, loc)
			field^.field_decl.name := nil
			field^.field_decl.name_len := 0
			field^.field_decl.field_type := nil
			field^.field_decl.nested := nested
		else
			if f^.name == nil or f^.name_len == 0 then
				semantic_error_at(loc, "semantic_mh_fill_fields: field missing name")
			end
			field^.field_decl.name := semantic_arena_strndup(ctx^.arena, f^.name, f^.name_len)
			field^.field_decl.name_len := f^.name_len
			field^.field_decl.field_type := semantic_mh_make_type(ctx, @f^.spec)
			field^.field_decl.nested := nil
		end
		arena_append_ptr(ctx.arena, 
			(@st^.struct_decl.fields) as ppvoid,
			@st^.struct_decl.field_count,
			@st^.struct_decl.field_capacity,
			field)
	end
end semantic_mh_fill_fields


(*
 * Synthetic NODE_TYPE_DECL + STRUCT/UNION body from .mh field list.
 * loc: import item (token). bind_name already arena-owned.
 *)
function semantic_mh_make_type_decl(ctx: pTSemanticContext, exp: const ^MhExport,
		loc: pNode, bind_name: const ^char, bind_len: size_t): pNode
begin
	var decl: pNode = nil
	var st: pNode = nil
	var tok: TToken

	if ctx == nil or exp == nil then
		return nil
	end
	if not exp^.is_struct and not exp^.is_union then
		return nil
	end

	if loc <> nil then
		tok := loc^.token
	else
		tok.kind := 0
		tok.start := nil
		tok.length := 0
		tok.line := 0
		tok.column := 0
		tok.error_msg := nil
	end

	st := node_create(ctx^.arena, NODE_STRUCT_DECL, tok)
	st^.struct_decl.name := bind_name
	st^.struct_decl.name_len := bind_len
	st^.struct_decl.extends_type := nil
	st^.struct_decl.fields := nil
	st^.struct_decl.field_count := 0
	st^.struct_decl.field_capacity := 0
	st^.struct_decl.is_exported := false
	st^.struct_decl.is_packed := false
	st^.struct_decl.is_union := exp^.is_union

	if exp^.extends_name <> nil and exp^.extends_name_len > 0 then
		st^.struct_decl.extends_type := type_create_named(ctx^.arena,
			semantic_arena_strndup(ctx^.arena, exp^.extends_name, exp^.extends_name_len),
			exp^.extends_name_len)
	end

	semantic_mh_fill_fields(ctx, st, exp^.fields, exp^.field_count, tok, loc)

	decl := node_create(ctx^.arena, NODE_TYPE_DECL, tok)
	decl^.type_decl.name := bind_name
	decl^.type_decl.name_len := bind_len
	decl^.type_decl.defined_type := nil
	decl^.type_decl.struct_body := st
	decl^.type_decl.method_type := nil
	decl^.type_decl.enum_type := nil
	decl^.type_decl.initializer := nil
	decl^.type_decl.is_exported := false
	decl^.type_decl.is_extern := exp^.is_extern
	decl^.type_decl.is_forward := false

	return decl
end semantic_mh_make_type_decl


function semantic_mh_make_method_type_decl(ctx: pTSemanticContext, exp: const ^MhExport,
		loc: pNode, bind_name: const ^char, bind_len: size_t): pNode
begin
	var decl: pNode = nil
	var mt: pNode = nil
	var pl: pNode = nil
	var param: pNode = nil
	var ty: pTType = nil
	var i: size_t = 0
	var f: const ^MhFormal = nil
	var pname: ^char = nil
	var pbuf: array[32] of char
	var tok: TToken

	if ctx == nil or exp == nil or not exp^.has_signature then
		return nil
	end
	if exp^.is_struct or exp^.is_union then
		return nil
	end

	if loc <> nil then
		tok := loc^.token
	else
		tok.kind := 0
		tok.start := nil
		tok.length := 0
		tok.line := 0
		tok.column := 0
		tok.error_msg := nil
	end

	pl := node_create(ctx^.arena, NODE_PARAM_LIST, tok)
	pl^.param_list.params := nil
	pl^.param_list.count := 0
	pl^.param_list.capacity := 0

	for i := 1 to exp^.formal_count do
		f := @exp^.formals[i - 1]
		if f == nil then
			semantic_error_at(loc, "semantic_mh_make_method_type_decl: formal missing")
		end
		ty := semantic_mh_make_type(ctx, @f^.spec)
		if ty == nil then
			semantic_error_at(loc, "semantic_mh_make_method_type_decl: cannot build formal type")
		end
		snprintf(@pbuf[0], 32, "_%zu", i - 1)
		pname := semantic_arena_strndup(ctx^.arena, @pbuf[0], strlen(@pbuf[0]))
		param := node_create(ctx^.arena, NODE_PARAM, tok)
		param^.param.name := pname
		param^.param.name_len := strlen(pname)
		param^.param.param_type := ty
		param^.param.is_var := f^.is_var
		param^.param.is_ref := f^.is_ref
		param^.param.is_const := f^.is_const
		arena_append_ptr(ctx^.arena,
			(@pl^.param_list.params) as ppvoid,
			@pl^.param_list.count,
			@pl^.param_list.capacity,
			param)
	end

	mt := node_create(ctx^.arena, NODE_METHOD_TYPE, tok)
	mt^.method_type.params := pl
	mt^.method_type.is_function := exp^.is_func_type
	mt^.method_type.return_type := nil
	if exp^.has_result then
		mt^.method_type.return_type := semantic_mh_make_type(ctx, @exp^.result)
	end

	decl := node_create(ctx^.arena, NODE_TYPE_DECL, tok)
	decl^.type_decl.name := bind_name
	decl^.type_decl.name_len := bind_len
	decl^.type_decl.defined_type := nil
	decl^.type_decl.struct_body := nil
	decl^.type_decl.method_type := mt
	decl^.type_decl.enum_type := nil
	decl^.type_decl.initializer := nil
	decl^.type_decl.is_exported := false
	decl^.type_decl.is_extern := exp^.is_extern
	decl^.type_decl.is_forward := false

	return decl
end semantic_mh_make_method_type_decl


(*
 * Iported enum. The body is filled from the .mh member lines.
 * Members are attached after every import name from the file is bound.
 *)
procedure semantic_mh_make_enum_decl(ctx: pTSemanticContext, loc: pNode,
		sym: pTSymbol, name: const ^char, name_len: size_t)
begin
	var tok: TToken
	var en: pNode = nil
	var decl: pNode = nil

	if ctx == nil or sym == nil or name  == nil or name_len == 0 then
		return
	end
	if loc <> nil then
		tok := loc^.token
	else
		tok.kind := 0
		tok.start := nil
		tok.length := 0
		tok.line := 0
		tok.column := 0
		tok.error_msg := nil
	end

	en := node_create(ctx^.arena, NODE_ENUM_TYPE, tok)
	en^.enum_type.name := name
	en^.enum_type.name_len := name_len

	decl := node_create(ctx^.arena, NODE_TYPE_DECL, tok)
	decl^.type_decl.name := name
	decl^.type_decl.name_len := name_len
	decl^.type_decl.defined_type := nil
	decl^.type_decl.struct_body := nil
	decl^.type_decl.method_type := nil
	decl^.type_decl.enum_type := en
	decl^.type_decl.initializer := nil
	decl^.type_decl.is_exported := false
	decl^.type_decl.is_extern := false
	decl^.type_decl.is_forward := false
	sym^.decl := decl
end semantic_mh_make_enum_decl


(*
 * True when the enum body aliready has this member name.
 *)
function semantic_enum_body_named(en: pNode, name: const ^char, name_len: size_t): bool
begin
	var i: size_t = 0
	var item: pNode = nil

	if en == nil or en^.kind <> NODE_ENUM_TYPE or name == nil or name_len == 0 then
		return false
	end
	for i := 1 to en^.enum_type.count do
		item := en^.enum_type.elements[i - 1]
		if item <> nil and item^.kind == NODE_ENUM_ITEM and
				item^.enum_item.name <> nil and
				item^.enum_item.name_len == name_len and
				memcmp(item^.enum_item.name, name, name_len) == 0 then
			return true
		end
	end
	return false
end semantic_enum_body_named


(*
 * Hang every valued enumerator on the imported enum.
 * A name the unit imported also becomes that const's declaration.
 * A name it did not import stays on the body, so the 0 .. 63 check
 * still sees it. A second import leaves the item already built.
 *)
procedure semantic_mh_attach_enum_members(ctx: pTSemanticContext, m: MhModule)
begin
	var i: size_t = 0
	var exp: const ^MhExport = nil
	var csym: pTSymbol = nil
	var osym: pTSymbol = nil
	var item: pNode = nil
	var tok: TToken
	var en: pNode = nil
	var int_ty: pTType = nil

	if ctx == nil then
		return
	end
	for i := 1 to m.count do
		exp := @m.exports[i - 1]
		if exp == nil or not exp^.has_const_value or not exp^.has_alias then
			continue
		end
		if exp^.alias_.is_set or exp^.alias_.name == nil or exp^.alias_.name_len == 0 then
			continue
		end
		osym := symtab_lookup(ctx^.scope, exp^.alias_.name, exp^.alias_.name_len)
		if osym == nil then
			osym := semantic_lookup_import_c_name(ctx, exp^.alias_.name, exp^.alias_.name_len)
		end
		if osym == nil or osym^.kind <> SYM_KIND_TYPE or osym^.decl == nil or
				osym^.decl^.kind <> NODE_TYPE_DECL or
				osym^.decl^.type_decl.enum_type == nil then
			continue
		end
		en := osym^.decl^.type_decl.enum_type
		if semantic_enum_body_named(en, exp^.name, exp^.name_len) then
			continue
		end
		csym := symtab_lookup(ctx^.scope, exp^.name, exp^.name_len)
		if csym == nil then
			csym := semantic_lookup_import_c_name(ctx, exp^.name, exp^.name_len)
		end
		if csym <> nil and csym^.kind <> SYM_KIND_CONST then
			continue
		end
		if csym <> nil and csym^.decl <> nil and csym^.decl^.kind == NODE_ENUM_ITEM then
			continue
		end

		if csym <> nil and csym^.decl <> nil then
			tok := csym^.decl^.token
		else
			tok := osym^.decl^.token
		end
		item := node_create(ctx^.arena, NODE_ENUM_ITEM, tok)
		item^.enum_item.value := nil
		item^.enum_item.value_known := true
		item^.enum_item.int_value := exp^.const_value
		if csym <> nil then
			item^.enum_item.name := csym^.name
			item^.enum_item.name_len := csym^.name_len
			csym^.decl := item
			int_ty := type_create_named(ctx^.arena, "integer", 7)
			csym^.symbol_type := int_ty
		else
			item^.enum_item.name := semantic_arena_strndup(ctx^.arena, exp^.name, exp^.name_len)
			item^.enum_item.name_len := exp^.name_len
		end
		arena_append_ptr(ctx^.arena,
			(@en^.enum_type.elements) as ppvoid,
			@en^.enum_type.count,
			@en^.enum_type.capacity,
			item)
	end
end semantic_mh_attach_enum_members


(**
 * bind one .mh export into the current scope (listed import or 7a unit entry).
 *)
procedure semantic_bind_mh_export(ctx: pTSemanticContext, loc: pNode,
		exp: const ^MhExport, bind_name: const ^char, bind_len: size_t)
begin
	var kind: SymbolKind = SYM_KIND_IMPORT
	var sym: pTSymbol = nil
	var synth: pNode = nil
	var owned: ^char = nil

	if ctx == nil or exp == nil or bind_name == nil or bind_len == 0 then
		return
	end

	kind := mh_export_to_symkind(exp^.kind)
	if kind == SYM_KIND_UNKNOWN then
		semantic_error_at(loc, "semantic_bind_mh_export: unknown export kind in .mh")
	end

	// AS is not the portable bind. import integer from a pack still is.
	owned := semantic_arena_strndup(ctx^.arena, bind_name, bind_len)
	// if kind == SYM_KIND_TYPE and type_is_portable_rebindable(owned, bind_len) then
	if kind == SYM_KIND_TYPE and
			semantic_names_equal(bind_name, bind_len, exp^.name, exp^.name_len) and
			type_is_portable_rebindable(exp^.name, exp^.name_len) then
		semantic_bind_portable_import(ctx, loc, owned, bind_len)
	else
		semantic_define(ctx, kind, owned, bind_len, nil, loc, false)
	end

	sym := symtab_lookup_current(ctx^.scope, owned, bind_len)
	if sym == nil then
		semantic_error_at(loc, "semantic_bind_mh_export: internal: symbol not defined")
	end

	// exp^.name is freed with the .mh module. Copy it first.
	if exp^.name <> nil and exp^.name_len > 0 and
			not semantic_names_equal(bind_name, bind_len, exp^.name, exp^.name_len) then
		// sym^.c_name := semantic_arena_strndup(ctx^.arena, exp^.name, exp^.name_len)
		// sym^.c_name_len := exp^.name_len
		sym^.mh_name := semantic_arena_strndup(ctx^.arena, exp^.name, exp^.name_len)
		sym^.mh_name_len := exp^.name_len
		sym^.c_name := sym^.mh_name
		sym^.c_name_len := exp^.name_len
	end

	if kind == SYM_KIND_CONST and exp^.has_const_value then
		sym^.has_const_value := true
		sym^.const_value := exp^.const_value as integer
	end

	if exp^.has_signature and (kind == SYM_KIND_PROC or kind == SYM_KIND_FUNC) then
		synth := semantic_mh_make_proc_decl(ctx, exp, loc, owned, bind_len, kind)
		if synth <> nil then
			sym^.decl := synth
		end
	end
	if kind == SYM_KIND_TYPE and (exp^.is_struct or exp^.is_union) then
		synth := semantic_mh_make_type_decl(ctx, exp, loc, owned, bind_len)
		if synth <> nil then
			sym^.decl := synth
		end
	end
	if kind == SYM_KIND_TYPE and exp^.has_signature and
			not exp^.is_struct and not exp^.is_union then
		synth := semantic_mh_make_method_type_decl(ctx, exp, loc, owned, bind_len)
		if synth <> nil then
			sym^.decl := synth
		end
	end
	if kind == SYM_KIND_TYPE and exp^.has_alias then
		var alias_ty: pTType = nil
		alias_ty := semantic_mh_make_type(ctx, @exp^.alias_)
		if alias_ty <> nil then
			sym^.symbol_type := alias_ty
		end
	end
	if kind == SYM_KIND_CONST and exp^.has_alias and not exp^.has_const_value then
		var cty: pTType = nil
		cty := semantic_mh_make_type(ctx, @exp^.alias_)
		if cty == nil then
			semantic_error_at(loc, "semantic_bind_mh_export: cannot build const type")
		end
		sym^.symbol_type := cty
	end
	if exp^.kind == MH_KIND_ENUM then
		semantic_mh_make_enum_decl(ctx, loc, sym, owned, bind_len)
	end

	if exp^.is_method and exp^.is_instance then
		sym^.is_method_instance := true
	end
end semantic_bind_mh_export


(**
 * Register all names from an IMPORT ... FROM statement.
 * .mh paths: parse export table and register real symbol kinds.
 * .h paths: minimal SYM_KIND_IMPORT placeholders (unchanged).
 *)
procedure semantic_register_import(ctx: pTSemanticContext, root: pNode, decl: pNode)
begin
	var i: size_t = 0
	var resolved: ARRAY[4096] of char		// SEMANTIC_MH_PATH_MAX
	var m: MhModule
	var mname_len: size_t = 0
	var unit_exp: const ^MhExport = nil
	var bind_sym: pTSymbol = nil

	if decl == nil or decl^.kind <> NODE_IMPORT then
		return
	end

	if decl^.import_stmt.from_path == nil or decl^.import_stmt.path_len == 0 then
		semantic_error_at(decl, "semantic_register_import: IMPORT requires FROM import-source")
	end

	if mh_path_is_mh(decl^.import_stmt.from_path, decl^.import_stmt.path_len) then
		if ctx^.source_path == nil then
			semantic_error_at(decl, "semantic_register_import: internal error: missing source_path for .mh")
		end
		if not mh_resolve_import_path(ctx^.source_path,
				root^.program_decl.package_path, root^.program_decl.package_path_len,
				root^.program_decl.name, root^.program_decl.name_len,
				decl^.import_stmt.from_path, decl^.import_stmt.path_len,
				@resolved[0], SEMANTIC_MH_PATH_MAX) then
			semantic_error_at(decl, "semantic_register_import: cannot resolve .mh path")
		end
		if not mh_reader_load(@resolved[0], @m) then
			semantic_error_at(decl, "semantic_register_import: failed to read .mh file")
		end

		if decl^.import_stmt.is_star then
			var saved: pTSymbolTable = ctx^.scope
			var s: size_t = 0
			var exp: const ^MhExport = nil

			if ctx^.star_count >= 32 then
				semantic_error_at(decl, "semantic_register_import: too many import *")
			end
			if decl^.import_stmt.star_alias_len > 0 and
					symtab_lookup(ctx^.scope, decl^.import_stmt.star_alias,
						decl^.import_stmt.star_alias_len) <> nil then
				semantic_error_at(decl, "semantic_register_import: duplicate name")
			end
			for s := 1 to ctx^.star_count do
				if semantic_names_equal(ctx^.stars[s - 1].qual, ctx^.stars[s - 1].qual_len,
						decl^.import_stmt.from_path, decl^.import_stmt.path_len) then
					semantic_error_at(decl, "semantic_register_import: duplicate import *")
				end
			end

			// Parent is the unit scope so field types still see integer
			// lookup_current keeps the exports out of the bare scope.
			ctx^.scope := symtab_create(ctx^.arena, saved)
			for s := 1 to m.count do
				exp := @m.exports[s - 1]
				if exp^.name == nil or exp^.name_len == 0 then
					continue
				end
				semantic_bind_mh_export(ctx, decl, exp, exp^.name, exp^.name_len)
				bind_sym := symtab_lookup_current(ctx^.scope, exp^.name, exp^.name_len)
				semantic_apply_import_c_name(ctx, decl, bind_sym,
					decl^.import_stmt.from_path, decl^.import_stmt.path_len,
					exp, m.module_name, m.module_name_len)
				if bind_sym <> nil and bind_sym^.decl <> nil and
						bind_sym^.decl^.kind == NODE_TYPE_DECL and
						bind_sym^.decl^.type_decl.struct_body <> nil then
					semantic_resolve_struct_type(ctx,
						bind_sym^.decl^.type_decl.struct_body, decl)
				end
			end
			semantic_mh_attach_enum_members(ctx, m)

			// Formals such as Point are names of this module. Resolve them
			// while this scope is current. The program scope does not bind them.
			for s := 1 to ctx^.scope^.count do
				var prm: pNode = nil
				var pi: size_t = 0
				var plist: pNode = nil

				bind_sym := ctx^.scope^.symbols[s - 1]
				if bind_sym == nil or bind_sym^.decl == nil then
					continue
				end
				if bind_sym^.decl^.kind <> NODE_PROC_DECL and
						bind_sym^.decl^.kind <> NODE_FUNC_DECL then
					continue
				end
				if bind_sym^.decl^.proc_decl.return_type <> nil then
					semantic_resolve_type(ctx,
						bind_sym^.decl^.proc_decl.return_type, decl)
				end
				plist := bind_sym^.decl^.proc_decl.params
				if plist == nil or plist^.kind <> NODE_PARAM_LIST then
					continue
				end
				for pi := 1 to plist^.param_list.count do
					prm := plist^.param_list.params[pi - 1]
					if prm <> nil and prm^.param.param_type <> nil then
						semantic_resolve_type(ctx, prm^.param.param_type, prm)
					end
				end
			end
			ctx^.stars[ctx^.star_count].qual := semantic_arena_strndup(ctx^.arena,
				decl^.import_stmt.from_path, decl^.import_stmt.path_len)
			ctx^.stars[ctx^.star_count].qual_len := decl^.import_stmt.path_len
			ctx^.stars[ctx^.star_count].alias := decl^.import_stmt.star_alias
			ctx^.stars[ctx^.star_count].alias_len := decl^.import_stmt.star_alias_len
			ctx^.stars[ctx^.star_count].unit_name := semantic_arena_strndup(ctx^.arena,
				m.module_name, m.module_name_len)
			ctx^.stars[ctx^.star_count].unit_len := m.module_name_len
			ctx^.stars[ctx^.star_count].scope := ctx^.scope
			ctx^.star_count := ctx^.star_count + 1
			ctx^.scope := saved
			if decl^.import_stmt.star_alias_len > 0 then
				var entry: pTSymbol = nil
				var asym: pTSymbol = nil

				entry := symtab_lookup_current(
					ctx^.stars[ctx^.star_count - 1].scope,
					ctx^.stars[ctx^.star_count - 1].unit_name,
					ctx^.stars[ctx^.star_count - 1].unit_len)
				if entry == nil then
					semantic_error_at(decl, "semantic_register_import: module has not entry")
				end
				asym := symbol_create(ctx^.arena, entry^.kind,
					decl^.import_stmt.star_alias, decl^.import_stmt.star_alias_len,
					entry^.decl)
				if entry^.c_name <> nil and entry^.c_name_len > 0 then
					asym^.c_name := entry^.c_name
					asym^.c_name_len := entry^.c_name_len
				else
					asym^.c_name := entry^.name
					asym^.c_name_len := entry^.name_len
				end
				symtab_define(ctx^.arena, ctx^.scope, asym)
			end
		else
			for i := 1 to decl^.import_stmt.count do
				var item: pNode = decl^.import_stmt.items[i - 1]
				var lookup_name: const ^char = nil
				var lookup_len: size_t = 0
				var bind_name: const ^char = nil
				var bind_len: size_t = 0
				var mangled: ^char = nil
				var exp: const ^MhExport = nil

				if item == nil or item^.kind <> NODE_IMPORT_ITEM then
					semantic_error_at(decl, "semantic_register_import: expected import item")
				end

				// Lookup key in .mh: Type::name => Type__name; else written name (may already be mangled).
				if item^.import_item.method_owner <> nil and
						item^.import_item.method_owner_len > 0 then
					mangled := semantic_mangle_method(ctx^.arena,
						item^.import_item.method_owner,
						item^.import_item.method_owner_len,
						item^.import_item.qualident,
						item^.import_item.qualident_len)
					lookup_name := mangled
					lookup_len := item^.import_item.method_owner_len + 2 +
						item^.import_item.qualident_len
				else
					lookup_name := item^.import_item.qualident
					lookup_len := item^.import_item.qualident_len
				end

				if lookup_name == nil or lookup_len == 0 then
					semantic_error_at(item, "semantic_register_import: import item has no name")
				end

				exp := mh_module_find(@m, lookup_name, lookup_len)
				if exp == nil then
					var buf: array[256] of char
					snprintf(@buf[0], sizeof(buf),
						"semantic_register_import: name not exported in .mh: %.*s",
						lookup_len as int, lookup_name)
					semantic_error_at(item, @buf[0])
				end

				// Symtab name: AS alias if present, else mangled / lookup name.
				if item^.import_item.import_alias <> nil and
						item^.import_item.import_alias_len > 0 then
					bind_name := item^.import_item.import_alias
					bind_len := item^.import_item.import_alias_len
				else
					bind_name := lookup_name
					bind_len := lookup_len
				end

				semantic_bind_mh_export(ctx, item, exp, bind_name, bind_len)
				bind_sym := symtab_lookup_current(ctx^.scope, bind_name, bind_len)
				semantic_apply_import_c_name(ctx, item, bind_sym,
					decl^.import_stmt.from_path, decl^.import_stmt.path_len,
					exp, m.module_name, m.module_name_len)
			end

			// 7a: any named import from this .mh also binds the unit-entry export.
			if decl^.import_stmt.count > 0 and m.module_name <> nil then
				mname_len := m.module_name_len
				unit_exp := mh_module_find(@m, m.module_name, mname_len)
				if unit_exp <> nil then
					if symtab_lookup_current(ctx^.scope, m.module_name, mname_len) == nil then
						semantic_bind_mh_export(ctx, decl, unit_exp, m.module_name, mname_len)
						bind_sym := symtab_lookup_current(ctx^.scope, m.module_name, mname_len)
						semantic_apply_import_c_name(ctx, decl, bind_sym,
							decl^.import_stmt.from_path, decl^.import_stmt.path_len,
							unit_exp, m.module_name, m.module_name_len)
					end
				end
			end
		end
		semantic_mh_attach_enum_members(ctx, m)

		mh_module_free(@m)
	else
		if decl^.import_stmt.is_star then
			semantic_error_at(decl, "semanitc_register_import: import * is an .mh import")
		end
		for i := 1 to decl^.import_stmt.count do
			semantic_register_import_item(ctx, decl^.import_stmt.items[i - 1])
		end
	end
end semantic_register_import


procedure semantic_reject_incomplete(ty: pTType, at: pNode)
begin
	var view: pTType = nil

	view := semantic_array_param_view(ty)
	if view <> nil and view^.is_incomplete then
		semantic_error_at(at,
			"semantic_reject_incomplete: incomplete array is a field or an extern")
	end
	semantic_reject_deep_slice(ty, at)
end semantic_reject_incomplete


(**
 * Register a parameter list (NODE_PARAM_LIST or program_decl.params array).
 *)
procedure semantic_register_param_list(ctx: pTSemanticContext, params: ^pNode, count: size_t)
begin
	var i: size_t = 0
	var j: size_t = 0

	for i := 1 to count do
		let param: pNode = params[i-1]
		if param == nil or param^.kind <> NODE_PARAM then
			semantic_error_at(param, "semantic_register_param_list: internal error: expected parameter")
		end

		if param^.param.name == nil or param^.param.name_len == 0 then
			semantic_error_at(param, "semantic_register_param_list: parameter has no name")
		end

		if param^.param.param_type <> nil then
			semantic_resolve_type(ctx, param^.param.param_type, param)
			semantic_reject_incomplete(param^.param.param_type, param)
		end

		semantic_define(ctx, SYM_KIND_PARAM, param^.param.name, param^.param.name_len,
			param^.param.param_type, param, false)
	end

	for i := 1 to count do
		let param: pNode = params[i-1]
		var expect: array[264] of char
		var elen: size_t = 0

		if param == nil or param^.param.param_type == nil or 
				param^.param.name == nil or param^.param.name_len == 0 then
			continue
		end
		if not semantic_type_is_open_slice(param^.param.param_type) then
			continue
		end
		if param^.param.name_len + 7 > 255 then
			continue
		end
		elen := param^.param.name_len + 7
		memcpy(@expect[0], param^.param.name, param^.param.name_len)
		memcpy(@expect[param^.param.name_len], "_length", 7)
		for j := 1 to count do
			let other: pNode = params[j-1]

			if other == nil or other^.param.name == nil then
				continue
			end
			if other^.param.name_len == elen and
					memcmp(other^.param.name, @expect[0], elen) == 0 then
				semantic_error_at(param, 
					"semantic_register_param_list: slice length name collides with a parameter")
			end
		end
	end
end


(**
 * Register one builtin type in the semantic prelude (global scop).
 *)
procedure semantic_register_prelude_builtin(ctx: pTSemanticContext, name: const ^char, name_len: size_t)
begin
	var sym: pTSymbol = nil
 	var ty: ^TType = nil

 	if ctx == nil or ctx^.scope == nil then
 		semantic_error_at(nil, "semantic_register_prelude_builtin: internal error: no active scope")
 	end

 	ty := type_create_named(ctx^.arena, name, name_len)
 	sym := symbol_create(ctx^.arena, SYM_KIND_TYPE, name, name_len, nil)
 	sym^.symbol_type := ty
 	symtab_define(ctx^.arena, ctx^.scope, sym)
 end


(**
 * Install builtin types into the program/module global scope.
 * See docs/grammar.md - bool, byte, char, integer, cardinal, real, string.
 *)
procedure semantic_register_prelude(ctx: pTSemanticContext)
begin
	semantic_register_prelude_builtin(ctx, "int", 3)
	semantic_register_prelude_builtin(ctx, "bool", 4)
	semantic_register_prelude_builtin(ctx, "byte", 4)
	semantic_register_prelude_builtin(ctx, "char", 4)
	semantic_register_prelude_builtin(ctx, "real", 4)
	semantic_register_prelude_builtin(ctx, "long", 4)
	semantic_register_prelude_builtin(ctx, "float", 5)
	semantic_register_prelude_builtin(ctx, "short", 5)
	semantic_register_prelude_builtin(ctx, "double", 6)
	semantic_register_prelude_builtin(ctx, "string", 6)
	semantic_register_prelude_builtin(ctx, "signed", 6)
	semantic_register_prelude_builtin(ctx, "integer", 7)
	semantic_register_prelude_builtin(ctx, "cardinal", 8)
	semantic_register_prelude_builtin(ctx, "unsigned", 8)
end


(**
 * True for literal spellings the parser still emits as NODE_IDENT.
 * Case-insensitive (Mod-c keyword rules). Remove when lexer owns NIL/TRUE/FALSE.
 *)
function semantic_is_literal_ident(name: const ^char, name_len: size_t): bool
begin
	if name == nil or name_len == 0 then
		return false
	elsif name_len == 3 then
		return strncasecmp(name, "nil", 3) == 0 or 		\
			memcmp(name, "NaN", 3) == 0
	elsif name_len == 4 then
		return strncasecmp(name, "true", 4) == 0
	elsif name_len == 5 then
		return strncasecmp(name, "false", 5) == 0
	else
		return false
	end
end


(**
 * Resolve one identifier use.
 *)
procedure semantic_resolve_ident(ctx: pTSemanticContext, n: pNode)
begin
	var sym: pTSymbol = nil
	var name: const ^char = nil
	var name_len: size_t = 0

	if n == nil or n^.kind <> NODE_IDENT then
		return
	end

	name 		:= n^.token.start
	name_len 	:= n^.token.length

	if name == nil or name_len == 0 then
		semantic_error_at(n, "semantic_resolve_ident: internal error: identifier has no token text")
	end

	if semantic_is_literal_ident(name, name_len) then
		return
	end

	sym := symtab_lookup(ctx^.scope, name, name_len)
	if sym == nil then
		semantic_error_at(n, "semantic_resolve_ident: undefined identifier")
	end
	n^.resolved_sym := sym
	semantic_note_local_read(ctx, sym)
end semantic_resolve_ident


(*
 * Bind a brace-list ame when it is already in scope.
 * Enum members are registered after declaration initializers, so a missing
 * name stays as written fo C.
 *)
procedure semantic_bind_ident_if_known(ctx: pTSemanticContext, n: pNode)
begin
	var sym: pTSymbol = nil
	var name: const ^char = nil
	var name_len: size_t = 0

	if n == nil or n^.kind <> NODE_IDENT then
		return
	end
	name := n^.token.start
	name_len := n^.token.length
	if name == nil or name_len == 0 then
		return
	end
	if semantic_is_literal_ident(name, name_len) then
		return
	end
	sym := symtab_lookup(ctx^.scope, name, name_len)
	if sym <> nil then
		n^.resolved_sym := sym
		semantic_note_local_read(ctx, sym)
	end
end semantic_bind_ident_if_known


(**
 * Build linker name Type__method in arena storage.
 *)
function semantic_mangle_method(arena: ^Arena, owner: const ^char, owner_len: size_t, 	\
	method: const ^char, method_len: size_t): ^char
begin
	var total: size_t = owner_len + 2 + method_len
	var buf: ^char = arena_alloc(arena, total + 1) as ^char

	memcpy(buf, owner, owner_len)
	buf[owner_len] 		:= '_'
	buf[owner_len + 1]	:= '_'
	memcpy(buf + owner_len + 2, method, method_len)
	buf[total] 	:= '\0'
	return buf
end semantic_mangle_method


(**
 * Symtab registration name: Type__method for qualified decls, plan name otherwise.
 *)
function semantic_proc_sym_name(ctx: pTSemanticContext, decl: pNode): TProcSymName
begin
	var result: TProcSymName

	if decl^.proc_decl.method_owner <> nil and decl^.proc_decl.method_owner_len > 0 then
		result.name := semantic_mangle_method(ctx^.arena,						\
			decl^.proc_decl.method_owner, decl^.proc_decl.method_owner_len,		\
			decl^.proc_decl.name, decl^.proc_decl.name_len)
		result.length := decl^.proc_decl.method_owner_len + 2 + decl^.proc_decl.name_len
	else
		result.name 	:= decl^.proc_decl.name
		result.length	:= decl^.proc_decl.name_len
	end

	return result
end semantic_proc_sym_name


(**
 * True if decl is a Type:: method whose first formal type is the owner type
 * (instance method). Formal name is free (Oberon-style; need not be "self").
 * False => static / factory: no formals, or first formal type <> owner, or
 * not a type-qualified method.
 * Owner is the written name: `s: sds` is instance even if `sds = ^char`.
 * One written ^Owner is instance, including const ^Owner. An array stays static.
 * Do not chase resolved_type.
 *)
 function semantic_method_is_instance(ctx: pTSemanticContext, decl: pNode): bool
 begin
	var params_list: pNode = nil
	var self_param: pNode = nil
	var pt: pTType = nil
	var owner: const ^char = nil
	var owner_len: size_t = 0

	if decl == nil then
		return false
	end

	if decl^.kind <> NODE_PROC_DECL and decl^.kind <> NODE_FUNC_DECL then
		return false
	end

	owner		:= decl^.proc_decl.method_owner
	owner_len 	:= decl^.proc_decl.method_owner_len
	if owner == nil or owner_len == 0 then
		return false
	end

	params_list := decl^.proc_decl.params
	if params_list == nil or params_list^.kind <> NODE_PARAM_LIST or
			params_list^.param_list.count == 0 then
		return false 		// static: no parameters
	end

	self_param := params_list^.param_list.params[0]
	if self_param == nil or self_param^.kind <> NODE_PARAM then
		return false
	end

	pt := self_param^.param.param_type
	if pt == nil then
		return false
	end

	semantic_resolve_type(ctx, pt, self_param)
	// if pt^.resolved_type <> nil then
	// 	pt := pt^.resolved_type
	// end

	// Written name vs owner. Do not follow resolved_type (alias-to-pointer
	// would become ^char and fail the name test). An array stays static.
	if pt^.is_array then
		return false
	end
	if pt^.name == nil or pt^.name_len == 0 then
		return false
	end
	return semantic_names_equal(pt^.name, pt^.name_len, owner, owner_len)
end semantic_method_is_instance


(**
 * True when the first formal is one written ^Owner, including const ^Owner.
 * A by-value owner and an array formal are false. Do not chase resolved_type.
 *)
function semantic_method_formal_is_caret(ctx: pTSemanticContext, decl: pNode): bool
begin
	var params_list: pNode = nil
	var self_param: pNode = nil
	var pt: pTType = nil
	var owner: const ^char = nil
	var owner_len: size_t = 0

	if decl == nil then
		return false
	end
	if decl^.kind <> NODE_PROC_DECL and decl^.kind <> NODE_FUNC_DECL then
		return false
	end
	owner := decl^.proc_decl.method_owner
	owner_len := decl^.proc_decl.method_owner_len
	if owner == nil or owner_len == 0 then
		return false
	end
	params_list := decl^.proc_decl.params
	if params_list == nil or params_list^.kind <> NODE_PARAM_LIST or
			params_list^.param_list.count == 0 then
		return false
	end
	self_param := params_list^.param_list.params[0]
	if self_param == nil or self_param^.kind <> NODE_PARAM then
		return false
	end
	pt := self_param^.param.param_type
	if pt == nil then
		return false
	end
	semantic_resolve_type(ctx, pt, self_param)
	if pt^.is_array or not pt^.is_pointer then
		return false
	end
	if pt^.name == nil or pt^.name_len == 0 then
		return false
	end
	return semantic_names_equal(pt^.name, pt^.name_len, owner, owner_len)
end semantic_method_formal_is_caret


(*
 * True when the receiver formal is VAR. VAR rebinds the caller's pointer,
 * so an ancestor base is not a legal actual.
 *)
function semantic_method_receiver_is_var(decl: pNode): bool
begin
	var params_list: pNode = nil
	var self_param: pNode = nil

	if decl == nil then
		return false
	end
	if decl^.kind <> NODE_PROC_DECL and decl^.kind <> NODE_FUNC_DECL then
		return false
	end
	params_list := decl^.proc_decl.params
	if params_list == nil or params_list^.kind <> NODE_PARAM_LIST or
			params_list^.param_list.count == 0 or
			params_list^.param_list.params == nil then
		return false
	end
	self_param := params_list^.param_list.params[0]
	if self_param == nil or self_param^.kind <> NODE_PARAM then
		return false
	end
	return self_param^.param.is_var
end semantic_method_receiver_is_var


(*
 * Type:: methods: instance vs static is determined by first formal type
 * (see semantic_method_is_instance). Both forms are legal at declaration;
 * resolve first formal type early so bad type names still fail here.
 *)
procedure semantic_verify_method_self(ctx: pTSemanticContext, decl: pNode)
begin
	// Side effect: resolve first formal when present (instance or static).
	// No error if first formal type <> owner -- that is a static method.
	(semantic_method_is_instance(ctx, decl))

	// yea, nothing useful happens right now. TODO: cleanup/refactor/remove
	
end semantic_verify_method_self


(*
 * If ty names TYPE ... = PROCEDURE/FUNCTION ... return NODE_METHOD_TYPE (else nil).
 *)
function semantic_method_type_node(ctx: pTSemanticContext, ty: pTType): pNode
begin
	var t: pTType = ty
	var sym: pTSymbol = nil

	if ctx == nil or t == nil then
		return nil
	end
	if t^.resolved_type <> nil then
		t := t^.resolved_type
	end
	if t^.name == nil or t^.name_len == 0 then
		return nil
	end
	sym := symtab_lookup(ctx^.scope, t^.name, t^.name_len)
	if sym == nil or sym^.kind <> SYM_KIND_TYPE or sym^.decl == nil then
		return nil
	end
	if sym^.decl^.kind <> NODE_TYPE_DECL then
		return nil
	end
	return sym^.decl^.type_decl.method_type
end semantic_method_type_node


(**
 * semantic_field_type_on
 *)
function semantic_field_type_on(ctx: pTSemanticContext, recv_ty: pTType,
		fname: const ^char, flen: size_t): pTType
begin
	var st: pNode = nil
	var f: pNode = nil

	if ctx == nil or recv_ty == nil or fname == nil then
		return nil
	end
	st := semantic_struct_body_of_type(ctx, recv_ty)
	while st <> nil do
		f := semantic_find_struct_member(st, fname, flen)
		if f <> nil then
			return f^.field_decl.field_type
		end
		if st^.struct_decl.extends_type == nil then
			return nil
		end
		st := semantic_struct_body_of_type(ctx, st^.struct_decl.extends_type)
	end
	return nil
end semantic_field_type_on


(**
 * semantic_sym_is_method_value
 *)
function semantic_sym_is_method_value(ctx: pTSemanticContext, sym: pTSymbol): bool
begin
	if sym == nil then
		return false
	end
	if sym^.kind <> SYM_KIND_VAR and sym^.kind <> SYM_KIND_PARAM and
			sym^.kind <> SYM_KIND_LET and sym^.kind <> SYM_KIND_CONST then
		return false
	end
	return semantic_method_type_node(ctx, sym^.symbol_type) <> nil
end semantic_sym_is_method_value


(**
 * Distance along EXTENDS from ty's named struct to name.
 * 0 = same name. Ignores is_pointer (named ^Child still walks Child).
 *)
function semantic_chain_depth_to_name(ctx: pTSemanticContext, ty: pTType,
	name: const ^char, name_len: size_t, out_depth: ^size_t): bool
begin
	var t: pTType = ty
	var st: pNode = nil
	var depth: size_t = 0
	var parent_ty: pTType = nil

	if out_depth <> nil then
		out_depth^ := 0
	end
	if ctx == nil or t == nil or name == nil or name_len == 0 then
		return false
	end
	if t^.resolved_type <> nil then
		t := t^.resolved_type
	end
	if t^.name <> nil and semantic_names_equal(t^.name, t^.name_len, name, name_len) then
		return true
	end
	st := semantic_struct_body_of_type(ctx, t)
	while st <> nil and st^.struct_decl.extends_type <> nil do
		parent_ty := st^.struct_decl.extends_type
		depth := depth + 1
		if parent_ty^.name <> nil and semantic_names_equal(parent_ty^.name,
				parent_ty^.name_len, name, name_len) then
			if out_depth <> nil then
				out_depth^ := depth
			end
			return true
		end
		st := semantic_struct_body_of_type(ctx, parent_ty)
	end
	return false
end semantic_chain_depth_to_name


(**
 * Instance Type__name on recv_ty, then each EXTENDS parent.
 * is_static: a Type_name exists at that level but is not instance (stop).
 * Owner is recv_ty's written name. Do not chase alias-to-pointer.
 *)
function semantic_find_instance_on_chain(ctx: pTSemanticContext, recv_ty: pTType,
	method: const ^char, method_len: size_t): TMethodChainHit
begin
	var result: TMethodChainHit
	var ty: pTType = recv_ty
	var st: pNode = nil
	var mangled: ^char = nil
	var owner: const ^char = nil
	var owner_len: size_t = 0
	var depth: size_t = 0
	var lookup_owner: const ^char = nil
	var lookup_len: size_t = 0
	var sym: pTSymbol = nil

	result.sym := nil
	result.owner := nil
	result.owner_len := 0
	result.depth := 0
	result.is_static := false

	if ctx == nil or ty == nil or method == nil or method_len == 0 then
		return result
	end

	// Keep `type sds = ^char`: lookup sds__free, not char__free.
	// EXTENDS still walks via semantic_struct_body_of_type below.

	while ty <> nil do
		owner := ty^.name
		owner_len := ty^.name_len
		if owner == nil or owner_len == 0 then
			return result
		end
		// IMPORT AS: the symbol key is Type__method under the C type name.
		// result.owner stays the TMod-c name so auto-deref still matches.
		lookup_owner := owner
		lookup_len := owner_len
		if semantic_text_has(owner, owner_len, '.') then
			sym := semantic_star_export_named(ctx, owner, owner_len)
			if sym <> nil and sym^.kind == SYM_KIND_TYPE and
					sym^.name <> nil and sym^.name_len > 0 then
				lookup_owner := sym^.name
				lookup_len := sym^.name_len
			end
		end
		sym := symtab_lookup(ctx^.scope, lookup_owner, lookup_len)
		if sym <> nil and sym^.mh_name <> nil and sym^.mh_name_len > 0 then
			lookup_owner := sym^.mh_name
			lookup_len := sym^.mh_name_len
		end
		mangled := semantic_mangle_method(ctx^.arena, lookup_owner, lookup_len,
			method, method_len)
		sym := symtab_lookup(ctx^.scope, mangled, lookup_len + 2 + method_len)
		if sym <> nil then
			result.sym := sym
			result.owner := owner
			result.owner_len := owner_len
			result.depth := depth
			if sym^.is_method_instance or 
					(sym^.decl <> nil and semantic_method_is_instance(ctx, sym^.decl)) then
				return result
			end
			result.is_static := true
			return result
		end
		st := semantic_struct_body_of_type(ctx, ty)
		if st == nil or st^.struct_decl.extends_type == nil then
			return result
		end
		ty := st^.struct_decl.extends_type
		depth := depth + 1
	end
	return result
end semantic_find_instance_on_chain


(**
 * True when sym is a declared TYPE: struct, union, alias, or named opaque.
 * Prelude names (integer, decl == nil) stay non-callable.
 * The keyword opaque is not a symbol, so opaque::opaque is not this case.
 *)
function semantic_sym_is_named_type(sym: pTSymbol): bool
begin
	if sym == nil or sym^.kind <> SYM_KIND_TYPE or sym^.decl == nil then
		return false
	end
	return true
end semantic_sym_is_named_type


(**
 * True when codegen_args_needs_address will emit '&'.
 * is_pointer is the written formal type. A named alias such as
 * type Object = ^TObject stays a non-pointer here, so VAR/REF Object
 * still requires a variable. A written ref p: ^T does not.
 *)
function semantic_formal_needs_address(formal: pNode): bool
begin
	var ty: pTType = nil

	if formal == nil or formal^.kind <> NODE_PARAM then
		return false
	end
	if not formal^.param.is_var and not formal^.param.is_ref then
		return false
	end
	ty := formal^.param.param_type
	if ty == nil then
		return false
	end
	if semantic_array_param_view(ty) <> nil then
		return false
	end
	if ty^.is_pointer then
		return formal^.param.is_var
	end
	return true
end semantic_formal_needs_address


(**
 * Designator: name, then field, index, or postfix ^. Parens are ignored.
 * A cast, call, or other expression is not a designator.
 *)
function semantic_actual_is_designator(n: pNode): bool
begin
	var d: pNode = n

	while d <> nil do
		if d^.kind == NODE_PAREN then
			d := d^.paren.expr
		elsif d^.kind == NODE_FIELD_ACCESS then
			d := d^.field_access.record_
		elsif d^.kind == NODE_ARRAY_INDEX then
			d := d^.array_index.array_
		elsif d^.kind == NODE_UNARY and d^.unary.op == TOK_CARET then
			d := d^.unary.operand
		elsif d^.kind == NODE_IDENT then
			return true
		else
			return false
		end
	end
	return false
end semantic_actual_is_designator


(** 
 * VAR/REF that lower to an address need a designator.
 * A pointer upcast of that designator is still a value, so & would
 * land on the upcast and emit '&&'.
 *)
procedure semantic_check_byref_actual(formal: pNode, actual: pNode)
begin
	var d: pNode = actual

	if actual == nil or not semantic_formal_needs_address(formal) then
		return
	end
	while d <> nil and d^.kind == NODE_PAREN do
		d := d^.paren.expr
	end
	if d <> nil and d^.kind == NODE_UNARY and d^.unary.op == TOK_AT then
		if not semantic_actual_is_designator(d^.unary.operand) then
			semantic_error_at(actual,
				"semantic_check_byref_actual: VAR or REF address-of requires a designator")
		end
		return
	end
	if not semantic_actual_is_designator(actual) then
		semantic_error_at(actual,
			"semantic_check_byref_actual: VAR or REF parameter requires a designator")
	end
	if actual^.upcast_ptr then
		semantic_error_at(actual,
			"semantic_check_byref_actual: pointer upcast is not a variable of this VAR or REF type")
	end
end semantic_check_byref_actual


(**
 * Resolve a call target (procedure/function) and its arguments.
 * Type::name uses method_owner from the parser.
 * obj.method (item 21): instance Type__method; receiver prepended in codegen.
 * obj.field: method-typed field call-through (Oberon: no auto-self); callee_expr
 * Ambiguity if both instance method and method-typed field share the name
 * Free name: PROC/FUNC/IMPORT, or VAR/PARAM/LET/CONST of method type.
 * A method-typed call stamps slice lengths from that type's formals.
 * Type name Ident(): Ident::Ident when that function is in scope.
 * Unresolved free names and Type::name are errors (0.26).
 *)
recursive procedure semantic_resolve_call(ctx: pTSemanticContext, n: pNode)
begin
	var sym: pTSymbol = nil
	var ctor: pTSymbol = nil
	var lookup_name: const ^char = nil
	var lookup_len: size_t = 0
	var mangled: ^char = nil
	var i: size_t = 0
	var recv_ty: pTType = nil
	var owner: const ^char = nil
	var owner_len: size_t = 0
	var pl: pNode = nil
	var formals: ^pNode = nil
	var fcount: size_t = 0
	var fi: size_t = 0
	var formal: pNode = nil
	var formal_index: size_t = 0
	var has_receiver: bool = false
	var field_ty: pTType = nil
	var mt: pNode = nil
	var is_instance: bool = false
	var field_callable: bool = false
	var hit: TMethodChainHit
	var c_owner: const ^char = nil
	var c_owner_len : size_t = 0
	var owner_sym: pTSymbol = nil

	if n == nil or n^.kind <> NODE_CALL then
		return
	end
	n^.call.base_depth := 0
	if n^.call.receiver_expr <> nil and semantic_try_star_call(ctx, n) then
		sym := n^.resolved_sym
	elsif n^.call.method_owner <> nil and semantic_try_star_method(ctx, n) then
		sym := n^.resolved_sym
	elsif n^.call.receiver_expr <> nil then
		// -- Dot-call: obj.name(...) may be instance method or field call-through ---
		has_receiver := true
		semantic_resolve_expr(ctx, n^.call.receiver_expr)

		recv_ty := semantic_type_of_expr(ctx, n^.call.receiver_expr)
		if recv_ty == nil then
			semantic_error_at(n, "semantic_resolve_call: cannot determine type of method receiver")
		end

		// Use-site ^ only (`p: ^sds`). `x: sds` is the owner, even if
		// sds aliases a pointer -- do not chase resolved_type.
		n^.call.auto_deref := recv_ty^.is_pointer
		if recv_ty^.name == nil or recv_ty^.name_len == 0 then
			semantic_error_at(n, "semantic_resolve_call: method receiver has no named type")
		end

		owner 		:= recv_ty^.name
		owner_len 	:= recv_ty^.name_len

		hit := semantic_find_instance_on_chain(ctx, recv_ty,
			n^.call.name, n^.call.name_len)
		if hit.is_static then
			semantic_error_at(n,
				"semantic_resolve_call: static method cannot be called with instance syntax: use Type::name(...)")
		end
		sym := hit.sym
		is_instance := (sym <> nil)
		owner := hit.owner
		owner_len := hit.owner_len

		// Candidate method-typed field on the receiver type
		field_ty := semantic_field_type_on(ctx, recv_ty, n^.call.name, n^.call.name_len)
		mt := semantic_method_type_node(ctx, field_ty)
		field_callable := (mt <> nil)

		if is_instance and field_callable then
			semantic_error_at(n, 
				"semantic_resolve_call: ambiguous obj.name(...): instance method and callable field; use Type::name(obj, ...)")
		end

		if is_instance then
			n^.call.method_owner 		:= owner
			n^.call.method_owner_len 	:= owner_len
			n^.call.callee_expr 		:= nil
			n^.resolved_sym 			:= sym
			n^.call.base_depth 			:= hit.depth
			if sym^.decl <> nil and semantic_method_formal_is_caret(ctx, sym^.decl) then
				if hit.depth == 0 then
					if not recv_ty^.is_pointer then
						semantic_error_at(n,
							"semantic_resolve_call: ^Type method requires a ^Type receiver")
					end
					n^.call.auto_deref := false
				elsif semantic_method_receiver_is_var(sym^.decl) then
					semantic_error_at(n,
						"semantic_resolve_call: ^Type VAR method does not walk EXTENDS")
				end
				// depth > 0, bare or ref: keep auto_deref from the receiver.
				// Codegen takes the address of .base.
			end
		elsif field_callable then
			// Oberon: call through field value; no auto-self / no receiver prepend
			if n^.call.callee_expr == nil then
				semantic_error_at(n, "semantic_resolve_call: internal error: missing field callee_expr")
			end
			semantic_resolve_expr(ctx, n^.call.callee_expr)
			n^.call.receiver_expr 		:= nil
			n^.call.method_owner 		:= nil
			n^.call.method_owner_len 	:= 0
			n^.call.auto_deref 			:= false
			n^.resolved_sym 			:= nil
			sym 						:= nil
			has_receiver 				:= false
		// elsif sym <> nil then
		// 	// 
		// 	// Found Type__name but not instance (static / factory)
		// 	semantic_error_at(n,
		// 		"semantic_resolve_call: static method cannot be called with instance syntax: use Type::name(...)")
		else
			semantic_error_at(n,
				"semantic_resolve_call: undefined type-bound method or non-callable field")
		end
	else
		// --- Free call / Type::name (method_owner already set by parser) ---
		if n^.call.method_owner <> nil and n^.call.method_owner_len > 0 then
			c_owner := n^.call.method_owner
			c_owner_len := n^.call.method_owner_len
			owner_sym := symtab_lookup(ctx^.scope, c_owner, c_owner_len)
			if owner_sym <> nil and owner_sym^.mh_name <> nil and
					owner_sym^.mh_name_len > 0 then
				c_owner := owner_sym^.mh_name
				c_owner_len := owner_sym^.mh_name_len
			end
			mangled := semantic_mangle_method(ctx^.arena,
				c_owner, c_owner_len,
				n^.call.name, n^.call.name_len)
			lookup_name 	:= mangled
			lookup_len 		:= c_owner_len + 2 + n^.call.name_len
		else
			lookup_name 	:= n^.call.name
			lookup_len 		:= n^.call.name_len
		end

		// sym := symtab_lookup(ctx^.scope, lookup_name, lookup_len)
		// if sym <> nil then
		// 	if sym^.kind <> SYM_KIND_PROC and sym^.kind <> SYM_KIND_FUNC and
		// 			sym^.kind <> SYM_KIND_IMPORT and
		// 			not semantic_sym_is_method_value(ctx, sym) then
		// 		semantic_error_at(n, "semantic_resolve_call: identifier is not callable")
		// 	end
		// end
		// n^.resolved_sym := sym
		// // unresolved free names still allowed (C foreign soft-miss)
		sym := symtab_lookup(ctx^.scope, lookup_name, lookup_len)
		if sym <> nil then
			if sym^.kind <> SYM_KIND_PROC and sym^.kind <> SYM_KIND_FUNC and
					sym^.kind <> SYM_KIND_IMPORT and
					not semantic_sym_is_method_value(ctx, sym) then
				// semantic_error_at(n, "semantic_resolve_call: identifier is not callable")
				if semantic_sym_is_named_type(sym) and
						(n^.call.method_owner == nil or n^.call.method_owner_len == 0) then
					mangled := semantic_mangle_method(ctx^.arena,
						n^.call.name, n^.call.name_len,
						n^.call.name, n^.call.name_len)
					ctor := symtab_lookup(ctx^.scope, mangled,
						n^.call.name_len + 2 + n^.call.name_len)
					if ctor <> nil and (ctor^.kind == SYM_KIND_PROC or
							ctor^.kind == SYM_KIND_FUNC or
							ctor^.kind == SYM_KIND_IMPORT or
							semantic_sym_is_method_value(ctx, ctor)) then
						n^.call.method_owner := n^.call.name
						n^.call.method_owner_len := n^.call.name_len
						sym := ctor
					else
						semantic_error_at(n,
							"semantic_resolve_call: type has no Type::Type")
					end
				else
					semantic_error_at(n, "semantic_resolve_call: identifier is not callable")
				end
			end
		else
			if n^.call.method_owner <> nil and n^.call.method_owner_len > 0 then
				semantic_error_at(n, "semantic_resolve_call: undefined type-bound method")
			else
				semantic_error_at(n, "semantic_resolve_call: undefined procedure or function")
			end
		end
		n^.resolved_sym := sym
		// fp(99) looks the name up here. It never reaches resolve_ident.
		semantic_note_local_read(ctx, sym)

	end

	// if sym == nil or (sym^.kind <> SYM_KIND_PROC and sym^.kind <> SYM_KIND_FUNC) then
	// 	semantic_error_at(n, "undefined procedure or function")
	// end

	for i := 1 to n^.call.argc do
		semantic_resolve_expr(ctx, n^.call.args[i-1])
	end

	// Type::m(p) only. Do not touch pp.getX() (receiver_expr already set the flag).
	if n^.call.receiver_expr == nil and n^.call.method_owner <> nil and
			n^.call.argc > 0 and n^.resolved_sym <> nil and
			(n^.resolved_sym^.is_method_instance or
				(n^.resolved_sym^.decl <> nil and
					semantic_method_is_instance(ctx, n^.resolved_sym^.decl))) then
		n^.call.auto_deref := false
		if n^.resolved_sym^.decl <> nil and
				semantic_method_formal_is_caret(ctx, n^.resolved_sym^.decl) then
			var arg_ty: pTType = nil
			var chain_d: size_t = 0

			arg_ty := semantic_type_of_expr(ctx, n^.call.args[0])
			if arg_ty <> nil and arg_ty^.is_pointer and arg_ty^.name <> nil and
					semantic_names_equal(arg_ty^.name, arg_ty^.name_len,
						n^.call.method_owner, n^.call.method_owner_len) then
				n^.call.auto_deref := false
				n^.call.base_depth := 0
			elsif semantic_chain_depth_to_name(ctx, arg_ty, n^.call.method_owner,
					n^.call.method_owner_len, @chain_d) and chain_d > 0 then
				if semantic_method_receiver_is_var(n^.resolved_sym^.decl) then
					semantic_error_at(n,
						"semantic_resolve_call: ^Type VAR method does not walk EXTENDS")
				end
				// ^Child is upcast on the argument: &((*pc).base).
				// A Child value has no pointer upcast, so .base stays here.
				if arg_ty^.is_pointer then
					n^.call.auto_deref := false
					n^.call.base_depth := 0
				else
					n^.call.auto_deref := false
					n^.call.base_depth := chain_d
				end
			else
				semantic_error_at(n, 
					"semantic_resolve_call: ^Type method requires a ^Type argument")
			end
		else
			var arg_ty: pTType = nil
			var arg0: pNode = n^.call.args[0]
			var chain_d: size_t = 0

			if arg0^.kind == NODE_UNARY and arg0^.unary.op == TOK_AT then
				; // already &x for a REF formal; do not wrap (*&)
			else
				arg_ty := semantic_type_of_expr(ctx, n^.call.args[0])
				// Use-site is_pointer only. semantic_type_is_pointer chases
				// aliases and would peel `x: sds`. Named ^Owner peels; EXTENDS
				// still uses chain_depth
				if arg_ty <> nil and arg_ty^.is_pointer then
					if arg_ty^.name <> nil and semantic_names_equal(arg_ty^.name,
								arg_ty^.name_len, n^.call.method_owner,
								n^.call.method_owner_len) then
						n^.call.auto_deref := true
						n^.call.base_depth := 0
					elsif semantic_chain_depth_to_name(ctx, arg_ty, n^.call.method_owner,
							n^.call.method_owner_len, @chain_d) then
						n^.call.auto_deref := true
						n^.call.base_depth := chain_d
					end
				end
			end
		end
	end

	// Prefer resolved_sym after reclassification (field path clears local sym above).
	sym := n^.resolved_sym

	// Direct self-call: same PROC/FUNC node as enclosing_func. Field
	// call-through has resolved_sym = nil. NODE_PROGRAM unit body is skipped.
	if ctx^.enclosing_func <> nil and
			(ctx^.enclosing_func^.kind == NODE_PROC_DECL or
			 ctx^.enclosing_func^.kind == NODE_FUNC_DECL) and
			sym <> nil and sym^.decl == ctx^.enclosing_func and
			not ctx^.enclosing_func^.proc_decl.is_recursive then
		semantic_error_at(n,
			"semantic_resolve_call: direct recursion requires RECURSIVE")
	end

	// p name q requires INFIX on the completing declaration.
	// p.name(q) does not set is_infix.
	if n^.call.is_infix then
		if sym == nil or sym^.decl == nil or
				(sym^.decl^.kind <> NODE_PROC_DECL and
					sym^.decl^.kind <> NODE_FUNC_DECL) or
				not sym^.decl^.proc_decl.is_infix then
			semantic_error_at(n,
				"semantic_resolve_call: infix call requires INFIX")
		end
	end

	// Named procedure: its declaration. Method-typed variables or callable
	// field: that method type's formals. The field path left the node in mt.
	pl := nil
	if sym <> nil and sym^.decl <> nil and
			(sym^.decl^.kind == NODE_PROC_DECL or
				sym^.decl^.kind == NODE_FUNC_DECL) then
		pl := sym^.decl^.proc_decl.params
	elsif semantic_sym_is_method_value(ctx, sym) then
		mt := semantic_method_type_node(ctx, sym^.symbol_type)
		if mt <> nil then
			pl := mt^.method_type.params
		end
	elsif sym == nil and mt <> nil then
		pl := mt^.method_type.params
	end

	// Slice length, by-ref check, and EXTENDS upcast. Source arg i is
	// formal i. An instance call skips formal 0 (the receiver).
	if pl <> nil then
		formals := nil
		fcount := 0
		if pl^.kind == NODE_PARAM_LIST then
			formals := pl^.param_list.params
			fcount := pl^.param_list.count
		end

		// Formal 0 is the receiver when using obj.method(...).
		if has_receiver and fcount > 0 and formals <> nil then
			formal_index := 1
		else
			formal_index := 0
		end

		for fi := 1 to n^.call.argc do
			if formal_index >= fcount then
				break
			end
			formal := formals[formal_index]
			if formal <> nil and formal^.kind == NODE_PARAM and
					formal^.param.param_type <> nil then
				semantic_maybe_upcast(ctx, n^.call.args[fi - 1],
					formal^.param.param_type)
				semantic_require_same_set(ctx, formal^.param.param_type,
					n^.call.args[fi - 1], n^.call.args[fi - 1])
				semantic_check_byref_actual(formal, n^.call.args[fi - 1])
			end
			formal_index := formal_index + 1
		end

		if has_receiver and fcount > 0 and formals <> nil and
				formals[0] <> nil and formals[0]^.kind == NODE_PARAM and
				formals[0]^.param.param_type <> nil then
			semantic_check_byref_actual(formals[0], n^.call.receiver_expr)
			semantic_resolve_formal_for_slice(ctx, formals[0])
			semantic_bind_slice_actual(ctx, formals[0], n^.call.receiver_expr,
				@n^.call.receiver_slice)
		end
		if n^.call.argc > 0 and formals <> nil then
			n^.call.slice_arg := arena_alloc(ctx^.arena,
				n^.call.argc * sizeof(int)) as ^int
		end
		if has_receiver and fcount > 0 then
			formal_index := 1
		else
			formal_index := 0
		end
		for fi := 1 to n^.call.argc do
			var slot: ^int = nil

			if formal_index >= fcount or n^.call.slice_arg == nil then
				break
			end
			formal := formals[formal_index]
			if formal <> nil and formal^.kind == NODE_PARAM and
					formal^.param.param_type <> nil then
				semantic_resolve_formal_for_slice(ctx, formal)
				slot := n^.call.slice_arg + (fi - 1)
				semantic_bind_slice_actual(ctx, formal, n^.call.args[fi - 1], slot)
			end
			formal_index := formal_index + 1
		end
	end
end semantic_resolve_call


(**
 * Resolve SIZEOF operand: validate type names; designators must not be types.
 *)
recursive procedure semantic_resolve_sizeof(ctx: pTSemanticContext, n: pNode)
begin
	var sym: pTSymbol = nil
	var ty: pTType = nil
	var name: const ^char = nil
	var name_len: size_t = 0
	var d: pNode = nil

	if n == nil or n^.kind <> NODE_SIZEOF then
		return
	end

	if n^.sizeof_expr.is_type then
		ty := n^.sizeof_expr.target.sizeof_type
		// if ty == nil or ty^.name == nil or ty^.name_len == 0 then
		if ty == nil then
			semantic_error_at(n, "semantic_resolve_sizeof: SIZEOF type operand has no name")
		end
		if ty^.is_opaque then
			if not ty^.is_pointer then
				semantic_error_at(n, "semantic_resolve_sizeof: bare opaque is not a type")
			end
		elsif ty^.name == nil or ty^.name_len == 0 then
			semantic_error_at(n, "semantic_resolve_sizeof: SIZEOF type operand has no name")
		else
			name := ty^.name
			name_len := ty^.name_len
			if not type_is_builtin_name(name, name_len) then
				sym := symtab_lookup(ctx^.scope, name, name_len)
				if sym == nil or sym^.kind <> SYM_KIND_TYPE then
					semantic_error_at(n, "semantic_resolve_sizeof: unknown type in SIZEOF")
				end
			end
		end

		semantic_resolve_type(ctx, ty, n)
	else
		d := n^.sizeof_expr.target.designator
		if d == nil then
			semantic_error_at(n, "semantic_resolve_sizeof: SIZEOF designator missing")
		end
		if d^.kind == NODE_IDENT then
			name := d^.token.start
			name_len := d^.token.length
			if name <> nil and name_len > 0 then
				if type_is_builtin_name(name, name_len) then
					semantic_error_at(n, "semantic_resolve_sizeof: SIZEOF: type name is not a designator")
				end
				sym := symtab_lookup(ctx^.scope, name, name_len)
				if sym <> nil and sym^.kind == SYM_KIND_TYPE then
					// semantic_error_at(n, "semantic_resolve_sizeof: SIZEOF: type name is not a designator")
					// Imports are not on the parser's sizeof type list.
					ty := type_create_named(ctx^.arena, name, name_len)
					n^.sizeof_expr.is_type := true
					n^.sizeof_expr.target.sizeof_type := ty
					semantic_resolve_type(ctx, ty,n)
					return
				end
			end
		end
		semantic_resolve_expr(ctx, d)
		if d^.resolved_sym <> nil and d^.resolved_sym^.kind == SYM_KIND_TYPE then
			ty := type_create_named(ctx^.arena,
				d^.resolved_sym^.name, d^.resolved_sym^.name_len)
			ty^.c_name := d^.resolved_sym^.c_name
			ty^.c_name_len := d^.resolved_sym^.c_name_len
			ty^.resolved_type := type_create_named(ctx^.arena,
				d^.resolved_sym^.name, d^.resolved_sym^.name_len)
			ty^.resolved_type^.c_name := ty^.c_name
			ty^.resolved_type^.c_name_len := ty^.c_name_len
			n^.sizeof_expr.is_type := true
			n^.sizeof_expr.target.sizeof_type := ty
			return
		end
	end
end semantic_resolve_sizeof


(**
 * COUNTOF (type | designaor): complete fixed array, outermost bound.
 *)
recursive procedure semantic_resolve_countof(ctx: pTSemanticContext, n: pNode)
begin
	var val: integer = 0
	var msg: pcchar = nil
	var d: pNode = nil

	if n <> nil and n^.kind == NODE_COUNTOF and not n^.sizeof_expr.is_type then
		d := n^.sizeof_expr.target.designator
		if d <> nil then
			semantic_resolve_expr(ctx, d)
		end
		if semantic_bare_slice_param(d) <> nil then
			return
		end
		if semantic_expr_is_slice_struct(d) then
			return
		end
	end

	if not semantic_countof_value(ctx, n, @val, @msg) then
		if msg == nil then
			msg := "semantic_resolve_countof: operand must be a complete array"
		end
		semantic_error_at(n, msg)
	end
end semantic_resolve_countof


(**
 * Walk an expression tree and resole identifier/call uses.
 *)
recursive procedure semantic_resolve_expr(ctx: pTSemanticContext, n: pNode)
begin
	// var i: size_t = 0

	if n == nil then
		return
	end

	switch n^.kind of
		case NODE_IDENT:
			semantic_resolve_ident(ctx, n)

		case NODE_CALL:
			semantic_resolve_call(ctx, n)

		case NODE_BINARY:
			semantic_resolve_expr(ctx, n^.binary.left)
			semantic_resolve_expr(ctx, n^.binary.right)
			semantic_check_set_compare(ctx, n)
			semantic_check_set_op(ctx, n)

		case NODE_UNARY:
			semantic_resolve_expr(ctx, n^.unary.operand)
			if n^.unary.op == TOK_AT then
				semantic_forbid_at_immutable(n^.unary.operand)
			end

		case NODE_PAREN:
			semantic_resolve_expr(ctx, n^.paren.expr)

		case NODE_CAST:
			if n^.cast_expr.target_type <> nil then
				semantic_resolve_type(ctx, n^.cast_expr.target_type, n)
			end
			semantic_resolve_expr(ctx, n^.cast_expr.expr)
			if n^.cast_expr.target_type <> nil then
				var inner_ty: pTType = nil
				var d: size_t = 0

				inner_ty := semantic_type_of_expr(ctx, n^.cast_expr.expr)
				d := semantic_extends_upcast_depth(ctx, inner_ty,
					n^.cast_expr.target_type)
				if d > 0 then
					n^.upcast_depth := d
					n^.upcast_ptr := semantic_type_is_pointer(inner_ty)
				end
			end

		case NODE_TERNARY:
			semantic_resolve_expr(ctx, n^.ternary.cond)
			semantic_resolve_expr(ctx, n^.ternary.then_expr)
			semantic_resolve_expr(ctx, n^.ternary.else_expr)
			begin
				var then_ty: pTType = nil
				var else_ty: pTType = nil

				then_ty := semantic_type_of_expr(ctx, n^.ternary.then_expr)
				else_ty := semantic_type_of_expr(ctx, n^.ternary.else_expr)
				if then_ty <> nil and else_ty <> nil and
						not semantic_types_same(then_ty, else_ty) then
					semantic_error_at(n,
						"semantic_resolve_expr: ternary arms must have the same type")
				end
			end

		case NODE_ARRAY_INDEX:
			semantic_resolve_expr(ctx, n^.array_index.array_)
			if semantic_expr_is_slice_struct(n^.array_index.array_) or
					semantic_call_base_is_slice(ctx, n^.array_index.array_) then
				var ity: pTType = nil

				n^.array_index.base_slice := true
				if n^.array_index.index <> nil and n^.array_index.range_end == nil and
						not n^.array_index.range_to_end then
					ity := semantic_type_of_designator(ctx, n)
					if semantic_slice_value_type(ity) <> nil then
						n^.array_index.slice_result := true
					end
				end
			end
			if n^.array_index.index == nil and n^.array_index.range_end == nil and
					not n^.array_index.range_to_end then
				if not semantic_slice_ptr_base(n^.array_index.array_) then
					semantic_error_at(n,
						"semantic_resolve_expr: empty brackets require a slice")
				end
			else
				if n^.array_index.index <> nil then
					semantic_resolve_expr(ctx, n^.array_index.index)
				end
				if n^.array_index.range_end <> nil then
					semantic_resolve_expr(ctx, n^.array_index.range_end)
				end
				n^.array_index.auto_deref := false
				begin
					var arr_ty: pTType = nil

					arr_ty := semantic_type_of_designator(ctx, n^.array_index.array_)
					if semantic_type_is_pointer_to_array(arr_ty) then
						n^.array_index.auto_deref := true
					end
				end
				// if n^.array_index.range_end <> nil then
				// 	semantic_range_bound(ctx, n^.array_index.index)
				if n^.array_index.range_end <> nil or n^.array_index.range_to_end then
					if n^.array_index.index <> nil then
						semantic_range_bound(ctx, n^.array_index.index)
					end
					if n^.array_index.range_end <> nil then
						semantic_range_bound(ctx, n^.array_index.range_end)
					end
					if n^.array_index.range_to_end then
						if not semantic_open_range_base(ctx, n^.array_index.array_) then
							semantic_error_at(n,
								"semantic_resolve_expr: omitted range end requires a length")
						end
						semantic_note_open_base(ctx, n^.array_index.array_)
					end
					semantic_note_range(ctx, n)
				end
			end

		case NODE_FIELD_ACCESS:
			if semantic_bind_star_designator(ctx, n) then
				break
			end
			semantic_resolve_expr(ctx, n^.field_access.record_)
			begin
				var rec_ty: pTType = nil
				var st: pNode = nil
				var depth: size_t = 0

				n^.field_access.base_depth := 0
				n^.field_access.auto_deref := false
				rec_ty := semantic_type_of_designator(ctx, n^.field_access.record_)
				if semantic_type_is_pointer(rec_ty) then
					n^.field_access.auto_deref := true
				end
				st := semantic_struct_body_of_type(ctx, rec_ty)
				if st <> nil then
					if semantic_find_field_depth(ctx, st, n^.field_access.field_name,
								n^.field_access.field_len, @depth) then
						n^.field_access.base_depth := depth
					else
						semantic_error_at(n, "semantic_resolve_expr, unknown field for STRUCT type")
					end
				end
				// No struct body. A pointer alias dropped by an index still
				// has its name. The shell's resolved_type is nil.
				if rec_ty <> nil and rec_ty^.name <> nil and rec_ty^.name_len > 0 and
						not semantic_type_is_pointer(rec_ty) then
					var asym: pTSymbol = nil

					asym := symtab_lookup(ctx^.scope, rec_ty^.name, rec_ty^.name_len)
					if asym <> nil and asym^.kind == SYM_KIND_TYPE and
							semantic_type_is_pointer(asym^.symbol_type) then
						if ctx^.arena <> nil then
							inc(ctx^.arena^.warnings)
						end
						fprintf(stderr, 
							"WARNING: line %d col %d: semantic_resolve_expr: %.*s is a pointer; the peel was omitted\n", 
							n^.token.line, n^.token.column,
							rec_ty^.name_len as int, rec_ty^.name)
					end
				end
				begin
					var fty: pTType = nil

					fty := semantic_type_of_designator(ctx, n)
					if semantic_slice_value_type(fty) <> nil then
						n^.field_access.is_slice_value := true
					end
				end
			end

		case NODE_SIZEOF:
			semantic_resolve_sizeof(ctx, n)

		case NODE_COUNTOF:
			semantic_resolve_countof(ctx, n)

		case NODE_LITERAL:
			// no identifiers

		case NODE_ARRAY_LITERAL:
			// A name in a brace list must be bound, or C still spells it.
			// Enum members are registered after file-scope initializers.
			// Parentheses around a name use the same soft bind.
			var i: size_t = 0

			for i := 1 to n^.array_literal.count do
				var elem: pNode = n^.array_literal.elements[i - 1]
				var id: pNode = semantic_unwrap_paren(elem)

				if id <> nil and id^.kind == NODE_IDENT then
					semantic_bind_ident_if_known(ctx, id)
				else
					semantic_resolve_expr(ctx, elem)
				end
			end

		case NODE_INC, NODE_DEC:
			semantic_resolve_expr(ctx, n^.binary.left)
			semantic_forbid_for_control_write(ctx, n^.binary.left)
			semantic_forbid_param_mode_write(n^.binary.left)
			semantic_forbid_let_write(n^.binary.left)
			semantic_forbid_slice_const_write(ctx, n^.binary.left)
			if n^.binary.right <> nil then
				semantic_resolve_expr(ctx, n^.binary.right)
			end

		else:
			// other expression kinds: phase 2 later
	end
end semantic_resolve_expr


(*
 * Fixed array, including a written bound of 0. Not a slice or [*].
 *)
function semantic_fixed_array(ty: pTType): pTType
begin
	var view: pTType = nil

	view := semantic_array_param_view(ty)
	if view == nil or view^.is_slice or view^.is_incomplete or view^.is_pointer then
		return nil
	end
	return view
end semantic_fixed_array


function semantic_elem_is_char(ty: pTType): bool
begin
	var el: pTType = ty

	if el == nil then
		return false
	end
	if el^.resolved_type <> nil then
		el := el^.resolved_type
	end
	return semantic_type_name_is(el, "char", 4)
end semantic_elem_is_char


function semantic_unwrap_paren(n: pNode): pNode
begin
	var dn: pNode = n

	while dn <> nil and dn^.kind == NODE_PAREN do
		dn := dn^.paren.expr
	end
	return dn
end semantic_unwrap_paren


function semantic_is_hex(c: char): bool
begin
	return (c >= '0' and c <= '9') or (c >= 'a' and c <= 'f') or
		(c >= 'A' and c <= 'F')
end semantic_is_hex


(*
 * Characters in a string literal. Quotes and the implicit null are not counted.
 * One escape is one character.
 *)
function semantic_string_chars(n: pNode): size_t
begin
	var s: const ^char = nil
	var len: size_t = 0
	var i: size_t = 0
	var nchars: size_t = 0

	if n == nil or n^.kind <> NODE_LITERAL or n^.token.kind <> TOK_STRING or
			n^.token.start == nil or n^.token.length < 2 then
		return 0
	end
	s := n^.token.start
	len := n^.token.length
	i := 1
	while i + 1 < len do
		if s[i] <> '\\' then
			inc(nchars)
			inc(i)
		else
			inc(nchars)
			inc(i)
			if i + 1 >= len then
				break
			end
			if s[i] == 'x' or s[i] == 'X' then
				inc(i)
				if i + 1 < len and semantic_is_hex(s[i]) then
					inc(i)
				end
				if i + 1 < len and semantic_is_hex(s[i]) then
					inc(i)
				end
			elsif s[i] >= '0' and s[i] <= '7' then
				inc(i)
				if i + 1 < len and s[i] >= '0' and s[i] <= '7'  then
					inc(i)
					if i + 1 < len and s[i] >= '0' and s[i] <= '7' then
						inc(i)
					end
				end
			else
				inc(i)
			end
		end
	end
	return nchars
end semantic_string_chars


(*
 * A longer brace list is an error. A string in a fixed char array must 
 * leave room for its trailing null. A shorter list is left fo codegen.
 *)
recursive procedure semantic_check_array_initializer(n: pNode, ty: pTType)
begin
	var arr: pTType = nil
	var i: size_t = 0
	var nchars: size_t = 0
	var buf: array[192] of char

	n := semantic_unwrap_paren(n)
	arr := semantic_fixed_array(ty)
	if arr == nil or n == nil then
		return
	end
	if n^.kind == NODE_LITERAL and n^.token.kind == TOK_STRING and
			semantic_elem_is_char(arr^.element_type) then
		nchars := semantic_string_chars(n)
		if nchars >= arr^.array_size then
			snprintf(@buf[0], sizeof(buf),
				"semantic_check_array_initializer: string initializer has %zu characters plus the trailing null; the array has %zu",
				nchars, arr^.array_size)
			semantic_error_at(n, buf)
		end
		return
	end
	if n^.kind <> NODE_ARRAY_LITERAL then
		return
	end
	if n^.array_literal.count > arr^.array_size then
		snprintf(@buf[0], sizeof(buf),
			"semantic_check_array_initializer: brace initializer has %zu items; the array has %zu",
			n^.array_literal.count, arr^.array_size)
		semantic_error_at(n, buf)
	end
	if arr^.element_type == nil or not arr^.element_type^.is_array then
		return
	end
	for i := 1 to n^.array_literal.count do
		semantic_check_array_initializer(n^.array_literal.elements[i - 1],
			arr^.element_type)
	end
end semantic_check_array_initializer


(*
 * Register VAR / CONST / LET items from a declaration node.
 *)
procedure semantic_register_var_decl(ctx: pTSemanticContext, decl: pNode, kind: SymbolKind)
begin
	var i: size_t = 0
	var count: size_t = 0
	var items: ^pNode = nil
	var is_exported: bool = false

	if decl == nil then
		return
	end

	if kind == SYM_KIND_VAR and decl^.kind == NODE_VAR_DECL then
		count  		:= decl^.var_decl.count
		items 		:= decl^.var_decl.items
		is_exported := decl^.var_decl.is_exported
	elsif kind == SYM_KIND_CONST and decl^.kind == NODE_CONST_DECL then
		count 		:= decl^.const_decl.count
		items 		:= decl^.const_decl.items
		is_exported := decl^.const_decl.is_exported
	elsif kind == SYM_KIND_LET and decl^.kind == NODE_LET_DECL then
		count 		:= decl^.let_decl.count
		items 		:= decl^.let_decl.items
		is_exported := decl^.let_decl.is_exported
	else
		semantic_error_at(decl, "semantic_register_var_decl: internal error: unexpected var/const/let decl")
	end

	for i := 1 to count do
		let item: pNode = items[i-1]
		var set_ctor: bool = false
		var init_local: bool = false

		if item == nil or item^.var_item.name == nil or item^.var_item.name_len == 0 then
			semantic_error_at(decl, "semantic_register_var_decl: declaration item has no name")
		end
		if item^.var_item.initializer <> nil then
			semantic_resolve_expr(ctx, item^.var_item.initializer)
		end

		if item^.var_item.item_type == nil and item^.var_item.initializer <> nil then
			// Item 21a: infer type from initializer when ":" was omitted.
			item^.var_item.item_type := semantic_type_of_expr(ctx, item^.var_item.initializer)
			if item^.var_item.item_type == nil then
				semantic_error_at(item, "semantic_register_var_decl: cannot infer type from initializer")
			end
		end

		if item^.var_item.item_type <> nil then
			semantic_resolve_type(ctx, item^.var_item.item_type, item)
			if not (decl^.kind == NODE_VAR_DECL and decl^.var_decl.is_extern) then
				semantic_reject_incomplete(item^.var_item.item_type, item)
			end
		end

		// EXTENDS: var p: Parent = child => upcast on initializer
		if item^.var_item.initializer <> nil and item^.var_item.item_type <> nil then
			semantic_check_array_initializer(item^.var_item.initializer,
				item^.var_item.item_type)
		end
		if item^.var_item.initializer <> nil and item^.var_item.item_type <> nil then
			var brace: pNode = nil

			semantic_maybe_upcast(ctx, item^.var_item.initializer, item^.var_item.item_type)

			// File-scope strict is false: enum members are not in scope yet.
			// semantic_rebind_decl_initializers checks those constructors.
			semantic_note_set_ctor(ctx, item^.var_item.initializer,
				item^.var_item.item_type, ctx^.enclosing_func <> nil)
			brace := semantic_unwrap_paren(item^.var_item.initializer)
			if brace <> nil and brace^.kind == NODE_ARRAY_LITERAL and
					brace^.array_literal.is_set_ctor then
				set_ctor := true
			elsif semantic_set_view(item^.var_item.item_type) <> nil and
					not semantic_sets_same(item^.var_item.item_type,
						semantic_type_of_expr(ctx, item^.var_item.initializer)) then
				semantic_error_at(item, "semantic_require_same_set: set types differ")
			end
		end
		if item^.var_item.initializer <> nil then
			var slice_view: pTType = nil

			slice_view := semantic_slice_value_type(item^.var_item.item_type)
			if slice_view <> nil and
					semantic_fixed_array_name(item^.var_item.initializer) <> nil then
				(semantic_accept_fixed_array(ctx, slice_view,
					item^.var_item.initializer))
				init_local := semantic_slice_points_local(ctx,
					item^.var_item.initializer)
			end
		end

		if decl^.kind == NODE_VAR_DECL and decl^.var_decl.is_extern then
			semantic_define_or_refine(ctx, kind, item^.var_item.name, item^.var_item.name_len,
				item^.var_item.item_type, item, is_exported)
		else
			semantic_define(ctx, kind, item^.var_item.name, item^.var_item.name_len,
				item^.var_item.item_type, item, is_exported)
		end

		if init_local then
			var lsym: pTSymbol = nil

			lsym := symtab_lookup_current(ctx^.scope, item^.var_item.name,
				item^.var_item.name_len)
			if lsym <> nil then
				lsym^.slice_local := true
			end
		end

		// Fold compile-time CONST values (needed for array[LIMIT], case, etc.)
		// if kind == SYM_KIND_CONST and item^.var_item.initializer <> nil then
		// A set constructor is not an integer. The C object keeps the shifts.
		if kind == SYM_KIND_CONST and item^.var_item.initializer <> nil and not set_ctor then
			var csym: pTSymbol = nil
			var cval: integer = 0
			csym := symtab_lookup_current(ctx^.scope, item^.var_item.name, item^.var_item.name_len)
			if csym == nil then
				semantic_error_at(item, "semantic_register_var_decl: CONST not in scope after define")
			end			
			if semantic_try_eval_const_expr(ctx, item^.var_item.initializer, @cval, nil) then
				csym^.has_const_value := true
				csym^.const_value := cval
				item^.resolved_sym := csym
			end
		end
	end
end


(**
 * True when C can step ty with ++ or --.
 * One alias step. Pointers pass. Arrays do not.
 *)
function semantic_for_type_is_stepable(ctx: pTSemanticContext, ty: pTType): bool
begin
	var seen: pTType = ty
	var sym: pTSymbol = nil

	if seen == nil then
		return false
	end
	if seen^.resolved_type <> nil then
		seen := seen^.resolved_type
	end
	if seen^.is_pointer then
		return true
	end
	if seen^.is_array then
		return false
	end
	if semantic_type_name_is(seen, "integer", 7) or
			semantic_type_name_is(seen, "int", 3) or
			semantic_type_name_is(seen, "char", 4) or
			semantic_type_name_is(seen, "byte", 4) or
			semantic_type_name_is(seen, "size_t", 6) or
			semantic_type_name_is(seen, "cardinal", 8) then
		return true
	end
	if seen^.name == nil or seen^.name_len == 0 then
		return false
	end
	sym := symtab_lookup(ctx^.scope, seen^.name, seen^.name_len)
	if sym <> nil and sym^.kind == SYM_KIND_TYPE and
			sym^.decl <> nil and sym^.decl^.kind == NODE_TYPE_DECL and
			sym^.decl^.type_decl.enum_type <> nil then
		return true
	end
	return false
end semantic_for_type_is_stepable


(**
 * FOR i = / FOR i: T =.
 * An ommited type comes from the start expression, or integer when that has none.
 * The index and bth bounds must be stepable.
 *)
procedure semantic_check_for_local(ctx: pTSemanticContext, n: pNode)
begin
	var ty: pTType = nil
	var bound_: pTType = nil

	if n == nil or not n^.for_stmt.declares then
		return
	end
	ty := n^.for_stmt.index_type
	if ty == nil then
		ty := semantic_type_of_expr(ctx, n^.for_stmt.start_)
		if ty == nil then
			ty := type_create_named(ctx^.arena, "integer", 7)
		else
			ty := type_copy_shell(ctx^.arena, ty)
		end
		n^.for_stmt.index_type := ty
	end
	semantic_resolve_type(ctx, ty, n)
	if not semantic_for_type_is_stepable(ctx, ty) then
		semantic_error_at(n, "semantic_check_for_local: FOR index type cannot be stepped")
	end
	bound_ := semantic_type_of_expr(ctx, n^.for_stmt.start_)
	if bound_ <> nil and not semantic_for_type_is_stepable(ctx, bound_) then
		semantic_error_at(n^.for_stmt.start_, 
			"semantic_check_for_local: FOR bound cannot be stepped")
	end
	bound_ := semantic_type_of_expr(ctx, n^.for_stmt.end_)
	if bound_ <> nil and not semantic_for_type_is_stepable(ctx, bound_) then
		semantic_error_at(n^.for_stmt.end_,
			"semantic_check_for_local: FOR bound cannot be stepped")
	end
end semantic_check_for_local


(**
 * Fold an optional loop BOUND. BOUND 0 is legal only on LOOP.
 *)
procedure semantic_bind_loop_bound(ctx: pTSemanticContext, n: pNode, expr: pNode)
begin
	var val: integer = 0

	if n == nil or expr == nil then
		return
	end
	semantic_resolve_expr(ctx, expr)
	val := semantic_eval_const_expr(ctx, expr)
	if val < 0 then
		semantic_error_at(expr,
			"semantic_bind_loop_bound: BOUND must be a non-negative integer")
	end
	if val == 0 and n^.kind <> NODE_LOOP then
		semantic_error_at(expr,
			"semantic_bind_loop_bound: BOUND 0 is legal only on LOOP")
	end
	if n^.kind == NODE_WHILE then
		n^.while_stmt.has_bound := true
		n^.while_stmt.bound_value := val as int
	elsif n^.kind == NODE_REPEAT_UNTIL then
		n^.repeat_until.has_bound := true
		n^.repeat_until.bound_value := val as int
	elsif n^.kind == NODE_LOOP then
		n^.loop_stmt.has_bound := true
		n^.loop_stmt.bound_value := val as int
	end
end semantic_bind_loop_bound


(*
 * A switch label may appear once. Folded integers share one value space.
 * Character literals match by token text. A label that does not fold is
 * left for the C compiler. default is not a label.
 *)
procedure semantic_switch_note(ctx: pTSemanticContext, lab: pNode,
		seen: ppvoid, seen_count: ^size_t, seen_cap: ^size_t)
begin
	var folded: integer = 0
	var is_char: bool = false
	var text: const ^char = nil
	var text_len: size_t = 0
	var i: size_t = 0
	var prev: ^SwitchSeen = nil
	var note: ^SwitchSeen = nil
	var arr: ppvoid = nil

	if ctx == nil or lab == nil or seen == nil or seen_count == nil or seen_cap == nil then
		return
	end

	if lab^.kind == NODE_LITERAL and lab^.token.kind == TOK_CHAR then
		is_char := true
		text := lab^.token.start
		text_len := lab^.token.length
	elsif semantic_try_eval_const_expr(ctx, lab, @folded, nil) then
		is_char := false
	else
		return
	end

	if seen_count^ > 0 then
		arr := seen^ as ppvoid
		for i := 1 to seen_count^ do
			prev := (arr[i - 1]) as ^SwitchSeen
			if prev == nil then
				continue
			end
			if is_char then
				if prev^.is_char and text_len == prev^.text_len and
						memcmp(text, prev^.text, text_len) == 0 then
					semantic_error_at(lab, "semantic_switch_note: duplicate switch label")
				end
			else
				if prev^.is_char == false and folded == prev^.value then
					semantic_error_at(lab, "semantic_switch_note: duplicate switch label")
				end
			end
		end
	end

	note := arena_alloc(ctx^.arena, sizeof(SwitchSeen))
	note^.value := folded
	note^.is_char := is_char
	note^.text := text
	note^.text_len := text_len
	arena_append_ptr(ctx^.arena, seen, seen_count, seen_cap, note)
end semantic_switch_note


(**
 * Resolve uses in one statement (no declaration registration).
 *)
recursive procedure semantic_resolve_stmt(ctx: pTSemanticContext, n: pNode)
begin
	var i: size_t = 0
	var j: size_t = 0
	var sc: ^TSwitchCase = nil

	if n == nil then
		return
	end

	switch n^.kind of
		case NODE_EXPR_STMT:
			// semantic_resolve_expr(ctx, n^.expr_stmt.expr)
			begin
				var e: pNode = n^.expr_stmt.expr
				var ty: pTType = nil

				semantic_resolve_expr(ctx, e)
				// 13b Policy A: bar call with a *known* result must use (f()).
				// Unknown result (procedure, untyped C import) may stay bare.
				if e <> nil and e^.kind == NODE_CALL then
					ty := semantic_type_of_expr(ctx, e)
					if ty <> nil then
						semantic_error_at(e, 
							"semantic_resolve_stmt: bare call discards a known result; use (f()) to discard")
					end
				end
			end

		case NODE_ASSIGN:
			semantic_forbid_for_control_write(ctx, n^.binary.left)
			begin
				var lhs: pNode = semantic_unwrap_paren(n^.binary.left)

				// A bare := writes. += and the rest read the old value.
				if lhs <> nil and lhs^.kind == NODE_IDENT and
						n^.binary.op == TOK_COLON_EQ then
					ctx^.count_local_read := false
				end
				semantic_resolve_expr(ctx, n^.binary.left)
				ctx^.count_local_read := true
			end
			semantic_forbid_param_mode_write(n^.binary.left)
			semantic_forbid_let_write(n^.binary.left)
			semantic_forbid_slice_const_write(ctx,n^.binary.left)
			semantic_resolve_expr(ctx, n^.binary.right)
			begin
				var lhs_ty: pTType = nil
				lhs_ty := semantic_type_of_expr(ctx, n^.binary.left)
				semantic_maybe_upcast(ctx, n^.binary.right, lhs_ty)
				if semantic_set_view(lhs_ty) <> nil then
					if n^.binary.op <> TOK_COLON_EQ then
						semantic_error_at(n, "semantic_resolve_stmt: set assignment is :=")
					end
					semantic_require_same_set(ctx, lhs_ty, n^.binary.right, n)
				end
				if semantic_expr_is_slice_struct(n^.binary.left) then
					if n^.binary.op <> TOK_COLON_EQ then
						semantic_error_at(n, "semantic_resolve_stmt: slice value assignment is :=")
					end
					semantic_require_slice_copy(ctx, lhs_ty, n^.binary.right,
						false, semantic_slice_dest_sym(n^.binary.left))
				end
			end

		case NODE_IF:
			semantic_resolve_expr(ctx, n^.if_stmt.cond)
			semantic_analyze_stmt_or_block(ctx, n^.if_stmt.then_)
			semantic_resolve_elsif_chain(ctx, n^.if_stmt.elsif_)
			semantic_analyze_stmt_or_block(ctx, n^.if_stmt.else_)

		case NODE_FOR:
			var saved_name: const ^char = nil
			var saved_len: size_t = 0
			var saved_scope: pTSymbolTable = nil
			var for_scope: pTSymbolTable = nil
			var sym: pTSymbol =  nil

			semantic_resolve_expr(ctx, n^.for_stmt.start_)
			semantic_resolve_expr(ctx, n^.for_stmt.end_)

			saved_name 			:= ctx^.for_var_name
			saved_len			:= ctx^.for_var_len
			ctx^.for_var_name	:= n^.for_stmt.var_name
			ctx^.for_var_len	:= n^.for_stmt.var_len
			if n^.for_stmt.declares then
				semantic_check_for_local(ctx, n)
				for_scope := symtab_create(ctx^.arena, ctx^.scope)
				saved_scope := ctx^.scope
				ctx^.scope := for_scope
				semantic_define(ctx, SYM_KIND_VAR,
					n^.for_stmt.var_name, n^.for_stmt.var_len,
					n^.for_stmt.index_type, n, false)
				sym := symtab_lookup_current(ctx^.scope,
					n^.for_stmt.var_name, n^.for_stmt.var_len)
				if sym <> nil then
					// The loop itself reads the index
					sym^.was_read := true
				end
			else
				sym := symtab_lookup(ctx^.scope, n^.for_stmt.var_name, n^.for_stmt.var_len)
				if sym <> nil then
					n^.for_stmt.index_type := sym^.symbol_type
					sym^.was_read := true
				end
			end
			for i := 1 to n^.for_stmt.invariant_count do
				semantic_resolve_expr(ctx, n^.for_stmt.invariants[i-1])
			end
			semantic_analyze_stmt_or_block(ctx, n^.for_stmt.body)
			if n^.for_stmt.declares then
				ctx^.scope := saved_scope
			end
			ctx^.for_var_name	:= saved_name
			ctx^.for_var_len 	:= saved_len

		case NODE_WHILE:
			semantic_resolve_expr(ctx, n^.while_stmt.cond)
			semantic_bind_loop_bound(ctx, n, n^.while_stmt.bound_expr)
			for i := 1 to n^.while_stmt.invariant_count do
				semantic_resolve_expr(ctx, n^.while_stmt.invariants[i-1])
			end
			semantic_analyze_stmt_or_block(ctx, n^.while_stmt.body)

		case NODE_REPEAT_UNTIL:
			semantic_analyze_stmt_or_block(ctx, n^.repeat_until.body)
			semantic_bind_loop_bound(ctx, n, n^.repeat_until.bound_expr)
			semantic_resolve_expr(ctx, n^.repeat_until.cond)
			for i := 1 to n^.repeat_until.invariant_count do
				semantic_resolve_expr(ctx, n^.repeat_until.invariants[i-1])
			end

		case NODE_LOOP:
			semantic_bind_loop_bound(ctx, n, n^.loop_stmt.bound_expr)
			for i := 1 to n^.loop_stmt.invariant_count do
				semantic_resolve_expr(ctx, n^.loop_stmt.invariants[i-1])
			end
			semantic_analyze_stmt_or_block(ctx, n^.loop_stmt.body)

		case NODE_RETURN:
			if n^.ret.expr <> nil then
				semantic_resolve_expr(ctx, n^.ret.expr)
				begin
					var ret_ty: pTType = nil
					var enc: pNode = ctx^.enclosing_func
					if enc <> nil then
						if enc^.kind == NODE_FUNC_DECL or enc^.kind == NODE_PROC_DECL then
							ret_ty := enc^.proc_decl.return_type
						elsif enc^.kind == NODE_PROGRAM then
							ret_ty := enc^.program_decl.return_type
						end
					end
					semantic_maybe_upcast(ctx, n^.ret.expr, ret_ty)
					semantic_require_same_set(ctx, ret_ty, n^.ret.expr, n^.ret.expr)
					semantic_require_slice_copy(ctx, ret_ty, n^.ret.expr, true, nil)
				end
			end

		case NODE_ASSERT:
			semantic_resolve_expr(ctx, n^.assert_stmt.condition)
			if n^.assert_stmt.const_expr <> nil then
				semantic_resolve_expr(ctx, n^.assert_stmt.const_expr)
			end

		case NODE_INC, NODE_DEC:
			semantic_forbid_for_control_write(ctx, n^.binary.left)
			semantic_resolve_expr(ctx, n^.binary.left)
			semantic_forbid_param_mode_write(n^.binary.left)
			semantic_forbid_let_write(n^.binary.left)
			semantic_forbid_slice_const_write(ctx, n^.binary.left)
			if n^.binary.right <> nil then
				semantic_resolve_expr(ctx, n^.binary.right)
			end

		case NODE_DEFER, NODE_DEBUG:
			semantic_analyze_stmt_or_block(ctx, n^.defer_stmt.action)

		case NODE_SWITCH:
			semantic_resolve_expr(ctx, n^.switch_stmt.expr)
			begin
				var seen: pvoid = nil
				var seen_count: size_t = 0
				var seen_cap: size_t = 0

				for i := 1 to n^.switch_stmt.case_count do
					sc := n^.switch_stmt.cases[i-1]
					if sc <> nil then
						for j := 1 to sc^.label_count do
							semantic_resolve_expr(ctx, sc^.labels[j-1])
							semantic_switch_note(ctx, sc^.labels[j-1], @seen, @seen_count, @seen_cap)
						end
						semantic_analyze_stmt_or_block(ctx, sc^.body)
					end
				end
				for j := 1 to n^.switch_stmt.else_label_count do
					semantic_resolve_expr(ctx, n^.switch_stmt.else_labels[j-1])
					semantic_switch_note(ctx, n^.switch_stmt.else_labels[j-1], @seen, @seen_count, @seen_cap)
				end
				semantic_analyze_stmt_or_block(ctx, n^.switch_stmt.else_body)
			end
		
		case NODE_BREAK, NODE_CONTINUE, NODE_DOC_COMMENT, NODE_PREPROCESSOR, NODE_DEFINE:
			// nothing to resolve

		else:
			// declarations handled in semantic_analyze_block_body
	end
end semantic_resolve_stmt


(**
 * Walk block statements: register local VAR/CONST/LET; recurese into nested BEGIN blocks.
 *)
recursive procedure semantic_analyze_block_body(ctx: pTSemanticContext, block: pNode)
begin
	var i: size_t = 0
	var saved: pTSymbolTable = nil
	var inner: pTSymbolTable = nil

	if block == nil or block^.kind <> NODE_BLOCK then
		return
	end

	// REQUIRE is parsed right before BEGIN, before this block's definitions
	for i := 1 to block^.block.require_count do
		semantic_resolve_expr(ctx, block^.block.requires[i-1])
	end
	
	for i := 1 to block^.block.count do
		let stmt: pNode = block^.block.stmts[i-1]
		if stmt == nil then
			continue
		end

		switch stmt^.kind of
			case NODE_VAR_DECL:
				semantic_register_var_decl(ctx, stmt, SYM_KIND_VAR)

			case NODE_CONST_DECL:
				semantic_register_var_decl(ctx, stmt, SYM_KIND_CONST)

			case NODE_LET_DECL:
				semantic_register_var_decl(ctx, stmt, SYM_KIND_LET)

			case NODE_BLOCK:
				inner 		:= symtab_create(ctx^.arena, ctx^.scope)
				saved 		:= ctx^.scope
				ctx^.scope 	:= inner
				semantic_analyze_block_body(ctx, stmt)		// recursive
				ctx^.scope 	:= saved

			// case NODE_DOC_COMMENT, NODE_PREPROCESSOR, NODE_PROC_DECL, NODE_FUNC_DECL, NODE_TYPE_DECL, 		\
			// 	NODE_IMPORT:
			// 	// ignore

			// case NODE_PROGRAM, NODE_VAR_ITEM, NODE_CONST_ITEM, NODE_LET_ITEM, NODE_PARAM, NODE_PARAM_LIST, 	\
			// 	NODE_IMPORT_ITEM, NODE_STRUCT_DECL, NODE_FIELD_DECL, NODE_METHOD_TYPE, NODE_ARRAY_TYPE, 	\
			// 	NODE_ARRAY_LITERAL, NODE_ARRAY_INDEX, NODE_FIELD_ACCESS, NODE_IF, NODE_ELSIF,				\
			// 	NODE_ELSE, NODE_FOR, NODE_WHILE, NODE_REPEAT_UNTIL, NODE_LOOP, NODE_BREAK, NODE_CONTINUE, 	\
			// 	NODE_RETURN, NODE_EXPR_STMT, NODE_ASSIGN, NODE_ASSERT, NODE_SIZEOF, NODE_INC, NODE_DEC, 	\
			// 	NODE_DEFER, NODE_DEBUG, NODE_SWITCH, NODE_PAREN, NODE_BINARY, NODE_UNARY, NODE_CAST, 		\
			// 	NODE_LITERAL, NODE_IDENT, NODE_CALL, NODE_TERNARY:

			else:
				semantic_resolve_stmt(ctx, stmt)
				// statements / control flow: phase 2
		end
	end

	// ENSURE is parsed after the statement-sequence; locals of this block are in scope.
	for i := 1 to block^.block.ensure_count do
		semantic_resolve_expr(ctx, block^.block.ensures[i-1])
	end
end


(**
 * Analyze a statement body that may be a BLOCK or a single statement
 *)
export recursive procedure semantic_analyze_stmt_or_block(ctx: pTSemanticContext, n: pNode)
begin
	var saved: pTSymbolTable = nil
	var inner: pTSymbolTable = nil

	if n == nil then
		return
	elsif n^.kind == NODE_BLOCK then
		inner 		:= symtab_create(ctx^.arena, ctx^.scope)
		saved 		:= ctx^.scope
		ctx^.scope 	:= inner
		semantic_analyze_block_body(ctx, n)
		ctx^.scope	:= saved
	else
		semantic_resolve_stmt(ctx, n)
	end
end semantic_analyze_stmt_or_block


(**
 * Walk ELSIF chain o an IF node.
 *)
export recursive procedure semantic_resolve_elsif_chain(ctx: pTSemanticContext, elsif_node: pNode)
begin
	var last: pNode = nil
	var elsif_: pNode = elsif_node

	while elsif_ <> nil do
		semantic_resolve_expr(ctx, elsif_^.if_stmt.cond)
		semantic_analyze_stmt_or_block(ctx, elsif_^.if_stmt.then_)
		last := elsif_
		elsif_ := elsif_^.if_stmt.elsif_
	end

	// ELSE is parsed onto the last ElSIF (or root IF when no ELSIF)
	if last <> nil and last^.if_stmt.else_ <> nil then
		semantic_analyze_stmt_or_block(ctx, last^.if_stmt.else_)
	end
end semantic_resolve_elsif_chain


(**
 * Analyze a procedure or function body (params + locals in one scope).
 *)
procedure semantic_analyze_proc(ctx: pTSemanticContext, decl: pNode, global: pTSymbolTable)
begin
	var body_scope: pTSymbolTable = nil
	var saved: pTSymbolTable = nil
	var params: ^pNode = nil
	var param_count: size_t = 0

	if decl == nil then
		return
	elsif decl^.kind <> NODE_PROC_DECL and decl^.kind <> NODE_FUNC_DECL then
		semantic_error_at(decl, "semantic_analyze_proc: internal error: expected procedure or function")
	end

	if decl^.proc_decl.body == nil then
		return		// prototype / EXTERN / FORWARD - no body to analyze
	end

	body_scope := symtab_create(ctx^.arena, global)
	saved := ctx^.scope
	ctx^.scope := body_scope
	ctx^.enclosing_func := decl

	semantic_verify_method_self(ctx, decl)

	if decl^.proc_decl.params <> nil and decl^.proc_decl.params^.kind == NODE_PARAM_LIST then
		params			:= decl^.proc_decl.params^.param_list.params
		param_count 	:= decl^.proc_decl.params^.param_list.count
		semantic_register_param_list(ctx, params, param_count)
	end

	semantic_analyze_block_body(ctx, decl^.proc_decl.body)
	semantic_warn_unread_locals(ctx)
	semantic_warn_unread_params(ctx, params, param_count)
	ctx^.enclosing_func := nil
	ctx^.scope := saved
end


(**
 * Synthetic PROC/FUNC decl for this MODULE's entry (same formals as program_decl).
 * Codegen auto-& only looks at NODE_PROC_DECL / NODE_FUNC_DECL.
 *)
function semantic_make_unit_entry_decl(ctx: pTSemanticContext, root: pNode): pNode
begin
	var decl: pNode = nil
	var pl: pNode = nil
	var nkind: NodeKind = NODE_PROC_DECL

	if ctx == nil or root == nil or root^.kind <> NODE_PROGRAM then
		return nil
	end
	if root^.program_decl.unit_kind <> TOK_KEYWORD_MODULE then
		return nil
	end
	if root^.program_decl.name == nil or root^.program_decl.name_len == 0 then
		return nil
	end

	if root^.program_decl.return_type <> nil then
		nkind := NODE_FUNC_DECL
	end

	decl := node_create(ctx^.arena, nkind, root^.token)
	decl^.proc_decl.name := root^.program_decl.name
	decl^.proc_decl.name_len := root^.program_decl.name_len
	decl^.proc_decl.method_owner := nil
	decl^.proc_decl.method_owner_len := 0
	decl^.proc_decl.body := nil
	decl^.proc_decl.is_exported := true
	decl^.proc_decl.is_recursive := false
	decl^.proc_decl.is_infix := false
	decl^.proc_decl.is_extern := false
	decl^.proc_decl.is_forward := false
	decl^.proc_decl.is_function := (nkind == NODE_FUNC_DECL)
	decl^.proc_decl.receiver := nil
	decl^.proc_decl.return_type := root^.program_decl.return_type

	pl := node_create(ctx^.arena, NODE_PARAM_LIST, root^.token)
	pl^.param_list.params := root^.program_decl.params
	pl^.param_list.count := root^.program_decl.param_count
	pl^.param_list.capacity := root^.program_decl.param_capacity
	decl^.proc_decl.params := pl

	return decl
end semantic_make_unit_entry_decl


(*
 * Return types and top-level VAR/CONST/LET types are resolved in pass 1,
 * before exported symbols receive c_name. Copy that spelling onto them.
 *)
procedure semantic_restamp_resolved_types(ctx: pTSemanticContext, root: pNode)
begin
	var i: size_t = 0
	var j: size_t = 0
	var decl: pNode = nil
	var item: pNode = nil
	var count: size_t = 0
	var items: ^pNode = nil

	if ctx == nil or root == nil or root^.kind <> NODE_PROGRAM then
		return
	end
	for i := 1 to root^.program_decl.count do
		decl := root^.program_decl.decls[i - 1]
		if decl == nil then
			continue
		end
		if decl^.kind == NODE_PROC_DECL or decl^.kind == NODE_FUNC_DECL then
			if decl^.proc_decl.return_type <> nil then
				semantic_stamp_c_name(ctx, decl^.proc_decl.return_type)
			end
		elsif decl^.kind == NODE_VAR_DECL or decl^.kind == NODE_CONST_DECL or
				decl^.kind == NODE_LET_DECL then
			if decl^.kind == NODE_VAR_DECL then
				count := decl^.var_decl.count
				items := decl^.var_decl.items
			elsif decl^.kind == NODE_CONST_DECL then
				count := decl^.const_decl.count
				items := decl^.const_decl.items
			else
				count := decl^.let_decl.count
				items := decl^.let_decl.items
			end
			for j := 1 to count do
				item := items[j - 1]
				if item <> nil and item^.var_item.item_type <> nil then
					semantic_stamp_c_name(ctx, item^.var_item.item_type)
				end
			end
		end
	end
end semantic_restamp_resolved_types


(* 
 * File-scope brace lists are resolved before enum members exist.
 * Bind them again so an exported enumerator uses its C name,
 * then check a SET OF constructor now that those names exist.
 *)
procedure semantic_rebind_decl_initializers(ctx: pTSemanticContext, root: pNode)
begin
	var i: size_t = 0
	var j: size_t = 0
	var decl: pNode = nil
	var item: pNode = nil
	var count: size_t = 0
	var items: ^pNode = nil

	if ctx == nil or root == nil or root^.kind <> NODE_PROGRAM then
		return
	end
	for i := 1 to root^.program_decl.count do
		decl := root^.program_decl.decls[i - 1]
		if decl == nil then
			continue
		end
		if decl^.kind == NODE_VAR_DECL then
			count := decl^.var_decl.count
			items := decl^.var_decl.items
		elsif decl^.kind == NODE_CONST_DECL then
			count := decl^.const_decl.count
			items := decl^.const_decl.items
		elsif decl^.kind == NODE_LET_DECL then
			count := decl^.let_decl.count
			items := decl^.let_decl.items
		else
			continue
		end
		for j := 1 to count do
			item := items[j - 1]
			if item <> nil and item^.var_item.initializer <> nil then
				semantic_resolve_expr(ctx, item^.var_item.initializer)
				semantic_note_set_ctor(ctx, item^.var_item.initializer,
					item^.var_item.item_type, true)
			end
		end
	end
end semantic_rebind_decl_initializers


(*
 * Index of a same-unit procedure body. count means "not in this graph".
 *)
function semantic_rec_index(g: ^TRecGraph, decl: pNode): size_t
begin
	var i: size_t = 0

	if decl == nil then
		return g^.count
	end
	for i := 1 to g^.count do
		if g^.decl[i - 1] == decl then
			return i - 1
		end
	end
	return g^.count
end semantic_rec_index


(*
 * Record a call from caller to another body in this unit.
 * A self-call is left to the direct check. A nil symbol is not an edge.
 *)
procedure semantic_rec_note(g: ^TRecGraph, caller: size_t, call: pNode)
begin
	var sym: pTSymbol = nil
 	var idx: size_t = 0
 	var slot: size_t = 0

 	if call == nil or call^.kind <> NODE_CALL then
 		return
 	end
 	sym := call^.resolved_sym
 	if sym == nil or sym^.decl == nil then
 		return
 	end
 	idx := semantic_rec_index(g, sym^.decl)
 	if idx >= g^.count or idx == caller then
 		return
 	end
 	if not g^.filling then
 		g.edge_count[caller] := g^.edge_count[caller] + 1
 		g^.edge_n := g^.edge_n + 1
 		return
 	end
 	slot := g^.edge_start[caller] + g^.edge_count[caller]
 	if g^.edge_to == nil or g^.edge_at == nil or slot >= g^.edge_n then
 		semantic_error_at(call, "semantic_rec_note: edge table exceeded")
 	end
 	g^.edge_to[slot] := idx
 	g^.edge_at[slot] := call
	g^.edge_count[caller] := g^.edge_count[caller] + 1
end semantic_rec_note


(*
 * Walk one procedure body. Calls in arguments, contracts, and defer are edges.
 *)
recursive procedure semantic_rec_walk(g: ^TRecGraph, caller: size_t, n: pNode)
begin
	var i: size_t = 0
	var sc: ^TSwitchCase = nil

	if n == nil then
		return
	end

	switch n^.kind of
		case NODE_CALL:
			if g^.ctx <> nil then
				semantic_note_slice_call(g^.ctx, n)
			end
			semantic_rec_walk(g, caller, n^.call.receiver_expr)
			semantic_rec_walk(g, caller, n^.call.callee_expr)
			for i := 1 to n^.call.argc do
				semantic_rec_walk(g, caller, n^.call.args[i - 1])
			end
			semantic_rec_note(g, caller, n)

		case NODE_BLOCK:
			for i := 1 to n^.block.require_count do
				semantic_rec_walk(g, caller, n^.block.requires[i - 1])
			end
			for i := 1 to n^.block.count do
				semantic_rec_walk(g, caller, n^.block.stmts[i - 1])
			end
			for i := 1 to n^.block.defer_count do
				semantic_rec_walk(g, caller, n^.block.defers[i - 1])
			end
			for i := 1 to n^.block.ensure_count do
				semantic_rec_walk(g, caller, n^.block.ensures[i - 1])
			end

		case NODE_VAR_DECL, NODE_CONST_DECL, NODE_LET_DECL:
			for i := 1 to n^.var_decl.count do
				if n^.var_decl.items[i - 1] <> nil then
					semantic_rec_walk(g, caller, n^.var_decl.items[i - 1]^.var_item.initializer)
				end
			end

		case NODE_EXPR_STMT:
			semantic_rec_walk(g, caller, n^.expr_stmt.expr)

		case NODE_ASSIGN, NODE_INC, NODE_DEC:
			semantic_rec_walk(g, caller, n^.binary.left)
			semantic_rec_walk(g, caller, n^.binary.right)

		case NODE_IF, NODE_ELSIF:
			semantic_rec_walk(g, caller, n^.if_stmt.cond)
			semantic_rec_walk(g, caller, n^.if_stmt.then_)
			semantic_rec_walk(g, caller, n^.if_stmt.elsif_)
			semantic_rec_walk(g, caller, n^.if_stmt.else_)

		case NODE_ELSE:
			semantic_rec_walk(g, caller, n^.if_stmt.else_)

		case NODE_FOR:
			semantic_rec_walk(g, caller, n^.for_stmt.start_)
			semantic_rec_walk(g, caller, n^.for_stmt.end_)
			for i := 1 to n^.for_stmt.invariant_count do
				semantic_rec_walk(g, caller, n^.for_stmt.invariants[i - 1])
			end
			semantic_rec_walk(g, caller, n^.for_stmt.body)

		case NODE_WHILE:
			semantic_rec_walk(g, caller, n^.while_stmt.cond)
			semantic_rec_walk(g, caller, n^.while_stmt.bound_expr)
			for i := 1 to n^.while_stmt.invariant_count do
				semantic_rec_walk(g, caller, n^.while_stmt.invariants[i - 1])
			end
			semantic_rec_walk(g, caller, n^.while_stmt.body)

		case NODE_REPEAT_UNTIL:
			semantic_rec_walk(g, caller, n^.repeat_until.body)
			semantic_rec_walk(g, caller, n^.repeat_until.cond)
			semantic_rec_walk(g, caller, n^.repeat_until.bound_expr)
			for i := 1 to n^.repeat_until.invariant_count do
				semantic_rec_walk(g, caller, n^.repeat_until.invariants[i - 1])
			end

		case NODE_LOOP:
			semantic_rec_walk(g, caller, n^.loop_stmt.bound_expr)
			for i := 1 to n^.loop_stmt.invariant_count do
				semantic_rec_walk(g, caller, n^.loop_stmt.invariants[i - 1])
			end
			semantic_rec_walk(g, caller, n^.loop_stmt.body)

		case NODE_RETURN:
			semantic_rec_walk(g, caller, n^.ret.expr)

		case NODE_ASSERT:
			semantic_rec_walk(g, caller, n^.assert_stmt.condition)
			semantic_rec_walk(g, caller, n^.assert_stmt.const_expr)

		case NODE_SWITCH:
			semantic_rec_walk(g, caller, n^.switch_stmt.expr)
			for i := 1 to n^.switch_stmt.case_count do
				sc := n^.switch_stmt.cases[i - 1]
				if sc <> nil then
					var j: size_t = 0

					for j := 1 to sc^.label_count do
						semantic_rec_walk(g, caller, sc^.labels[j - 1])
					end
					semantic_rec_walk(g, caller, sc^.body)
				end
			end
			for i := 1 to n^.switch_stmt.else_label_count do
				semantic_rec_walk(g, caller, n^.switch_stmt.else_labels[i - 1])
			end
			semantic_rec_walk(g, caller, n^.switch_stmt.else_body)

		case NODE_BINARY:
			semantic_rec_walk(g, caller, n^.binary.left)
			semantic_rec_walk(g, caller, n^.binary.right)

		case NODE_UNARY:
			semantic_rec_walk(g, caller, n^.unary.operand)

		case NODE_PAREN:
			semantic_rec_walk(g, caller, n^.paren.expr)

		case NODE_CAST:
			semantic_rec_walk(g, caller, n^.cast_expr.expr)

		case NODE_TERNARY:
			semantic_rec_walk(g, caller, n^.ternary.cond)
			semantic_rec_walk(g, caller, n^.ternary.then_expr)
			semantic_rec_walk(g, caller, n^.ternary.else_expr)

		case NODE_ARRAY_INDEX:
			semantic_rec_walk(g, caller, n^.array_index.array_)
			semantic_rec_walk(g, caller, n^.array_index.index)
			semantic_rec_walk(g, caller, n^.array_index.range_end)

		case NODE_FIELD_ACCESS:
			semantic_rec_walk(g, caller, n^.field_access.record_)

		case NODE_ARRAY_LITERAL:
			for i := 1 to n^.array_literal.count do
				semantic_rec_walk(g, caller, n^.array_literal.elements[i - 1])
			end

		case NODE_SIZEOF, NODE_COUNTOF:
			if not n^.sizeof_expr.is_type then
				semantic_rec_walk(g, caller, n^.sizeof_expr.target.designator)
			end

		else:
			// ident, literal, break, type, and nested declarations have no call
	end
end semantic_rec_walk


procedure semantic_rec_bodies(g: ^TRecGraph, root: pNode)
begin
	var i: size_t = 0
	var body: pNode = nil

	for i := 1 to g^.count do
		if g^.decl[i - 1] == g^.entry then
			body := nil
			if root <> nil then
				body := root^.program_decl.block
			end
		else
			body := g^.decl[i - 1]^.proc_decl.body
		end
		semantic_rec_walk(g, i - 1, body)
	end
end semantic_rec_bodies


(*
 * A back edge into a gray procedure. A fully marked cycle returns.
 *)
procedure semantic_rec_fail(g: ^TRecGraph, callee: size_t, at: pNode)
begin
	var origin: size_t = 0
	var i: size_t = 0
	var k: size_t = 0
	var bad: size_t = 0
	var found: bool = false
	var e: size_t = 0
	var slot: size_t = 0
	var dest: size_t = 0
	var site: pNode = nil

	if g^.frame_n == 0 then
		return
	end

	origin := g^.frame_n
	for i := 1 to g^.frame_n do
		if g^.frame[i - 1].node == callee then
			origin := i - 1
			break
		end
	end
	if origin >= g^.frame_n then
		origin := g^.frame_n - 1
	end

	for i := origin + 1 to g^.frame_n do
		k := g^.frame[i - 1].node
		if semantic_rec_needs_mark(g, k) then
			bad := k
			found := true
			break
		end
	end
	if not found then
		return
	end

	dest := callee
	for e := 1 to g^.edge_count[bad] do
		slot := g^.edge_start[bad] + (e - 1)
		if semantic_rec_on_stack(g, origin, g^.edge_to[slot]) then
			dest := g^.edge_to[slot]
			site := g^.edge_at[slot]
			break
		end
	end
	if site == nil then
		site := at
	end
	if site == nil then
		site := g^.decl[bad]
	end
	semantic_rec_error(site, g^.decl[dest])
end semantic_rec_fail


(*
 * Explicit stack. color 0 is unseen, 1 is on the stack, 2 is finished.
 *)
procedure semantic_rec_dfs(g: ^TRecGraph, start: size_t)
begin
	var top: size_t = 0
	var node: size_t = 0
	var ei: size_t = 0
	var slot: size_t = 0
	var callee: size_t = 0

	g^.color[start] := 1
	g^.frame[0].node := start
	g^.frame[0].next_edge := 0
	g^.frame_n := 1

	while g^.frame_n > 0 do
		top := g^.frame_n - 1
		node := g^.frame[top].node
		ei := g^.frame[top].next_edge
		if ei >= g^.edge_count[node] then
			g^.color[node] := 2
			g^.frame_n := top
		else
			slot := g^.edge_start[node] + ei
			callee := g^.edge_to[slot]
			g^.frame[top].next_edge := ei + 1
			if g^.color[callee] == 1 then
				semantic_rec_fail(g, callee, g^.edge_at[slot])
			elsif g^.color[callee] == 0 then
				if g^.frame_n >= MAX_REC_GRAPH then
					semantic_error_at(g^.decl[callee],
						"semantic_rec_dfs: call-graph stack exceeded")
				end
				g^.color[callee] := 1
				g^.frame[g^.frame_n].node := callee
				g^.frame[g^.frame_n].next_edge := 0
				g^.frame_n := g^.frame_n + 1
			end
		end
	end
end semantic_rec_dfs


(*
 * After bodies are resolved. Direct self-calls are already diagnosed.
 *)
procedure semantic_check_mutual(ctx: pTSemanticContext, root: pNode, unit_entry: pNode)
begin
	var g: TRecGraph
	var i: size_t = 0
	var pos: size_t = 0
	var nedges: size_t = 0
	var d: pNode = nil

	if ctx == nil or root == nil or root^.kind <> NODE_PROGRAM then
		return
	end

	g.count := 0
	g.entry := unit_entry
	g.filling := false
	g.ctx := nil
	g.edge_to := nil
	g.edge_at := nil
	g.edge_n := 0
	g.frame_n := 0
	for i := 1 to MAX_REC_GRAPH do
		g.decl[i - 1] := nil
		g.edge_start[i - 1] := 0
		g.edge_count[i - 1] := 0
		g.color[i - 1] := 0
	end

	for i := 1 to root^.program_decl.count do
		d := root^.program_decl.decls[i - 1]
		if d <> nil and
				(d^.kind == NODE_PROC_DECL or d^.kind == NODE_FUNC_DECL) and
				d^.proc_decl.body <> nil then
			if g.count >= MAX_REC_GRAPH then
				semantic_error_at(d, "semantic_check_mutual: too many procedures in one unit")
			end
			g.decl[g.count] := d
			g.count := g.count + 1
		end
	end
	if unit_entry <> nil then
		if g.count >= MAX_REC_GRAPH then
			semantic_error_at(unit_entry, "semantic_check_mutual: too many procedures in one unit")
		end
		g.decl[g.count] := unit_entry
		g.count := g.count + 1
	end
	if g.count == 0 then
		return
	end

	semantic_rec_bodies(@g, root)
	nedges := g.edge_n
	for i := 1 to g.count do
		g.edge_start[i - 1] := pos
		pos := pos + g.edge_count[i - 1]
		g.edge_count[i - 1] := 0
	end
	if nedges > 0 then
		g.edge_to := arena_alloc(ctx^.arena, nedges * sizeof(size_t)) as ^size_t
		g.edge_at := arena_alloc(ctx^.arena, nedges * sizeof(pNode)) as ^pNode
	end
	g.filling := true
	semantic_rec_bodies(@g, root)

	for i := 1 to g.count do
		if g.color[i - 1] == 0 then
			semantic_rec_dfs(@g, i - 1)
		end
	end
end semantic_check_mutual


(*
 * A call of a procedure that stored a slice formal outside its body.
 * A local argument is the same lifetime error.
 *)
procedure semantic_note_slice_call(ctx: pTSemanticContext, call: pNode)
begin
	var sym: pTSymbol = nil
	var i: size_t = 0

	if call == nil or call^.kind <> NODE_CALL or ctx == nil then
		return
	end
	sym := call^.resolved_sym
	if sym == nil or not sym^.slice_escapes then
		return
	end
	if call^.call.argc > 0 and call^.call.args <> nil then
		for i := 1 to call^.call.argc do
			if semantic_slice_points_local(ctx, call^.call.args[i - 1]) then
				semantic_error_at(call^.call.args[i - 1],
					"semantic_note_slice_call: slice of a local outlives that local")
			end
		end
	end
end semantic_note_slice_call


(*
 * After every body has been analyzed. The mutual walk leaves ctx nil.
 *)
procedure semantic_check_slice_calls(ctx: pTSemanticContext, root: pNode)
begin
	var g: TRecGraph
	var i: size_t = 0
	var d: pNode = nil

	if ctx == nil or root == nil or root^.kind <> NODE_PROGRAM then
		return
	end
	g.count := 0
	g.filling := false
	g.ctx := ctx
	for i := 1 to root^.program_decl.count do
		d := root^.program_decl.decls[i - 1]
		if d <> nil and
				(d.kind == NODE_PROC_DECL or d^.kind == NODE_FUNC_DECL) and
				d^.proc_decl.body <> nil then
			semantic_rec_walk(@g, 0, d^.proc_decl.body)
		end
	end
	semantic_rec_walk(@g, 0, root^.program_decl.block)
end semantic_check_slice_calls


(*
 * True when this graph node is a procedure that must carry RECURSIVE.
 *)
function semantic_rec_needs_mark(g: ^TRecGraph, index: size_t): bool
begin
	var decl: pNode = nil

	if index >= g^.count then
		return false
	end
	decl := g^.decl[index]
	if decl == nil or decl == g^.entry then
		return false
	end
	return not decl^.proc_decl.is_recursive
end semantic_rec_needs_mark


(*
 * True when node is on the gray stack from origin through the top.
 *)
function semantic_rec_on_stack(g: ^TRecGraph, origin: size_t, node: size_t): bool
begin
	var i: size_t = 0

	for i := origin + 1 to g^.frame_n do
		if g^.frame[i - 1].node == node then
			return true
		end
	end
	return false
end semantic_rec_on_stack


(*
 * Report one missing tag. callee names the other procedure on the cycle.
 *)
procedure semantic_rec_error(at: pNode, callee: pNode)
begin
	var who: array[128] of char
	var msg: array[256] of char
	var name: const ^char = nil
	var name_len: size_t = 0
	var owner: const ^char = nil
	var owner_len: size_t = 0

	if callee <> nil and
			(callee^.kind == NODE_PROC_DECL or callee^.kind == NODE_FUNC_DECL) then
		name := callee^.proc_decl.name
		name_len := callee^.proc_decl.name_len
		owner := callee^.proc_decl.method_owner
		owner_len := callee^.proc_decl.method_owner_len
	end
	if name == nil then
		//snprintf(@who[0], sizeof(who), "?")
		write_to(who, "?")
	elsif owner <> nil and owner_len > 0 then
		// snprintf(@who[0], sizeof(who), "%.*s::%.*s",
		// 	owner_len as int, owner, name_len as int, name)
		write_to(who, "%.*s::%.*s", owner_len as int, owner, name_len as int, name)
	else
		// snprintf(@who[0], sizeof(who), "%.*s", name_len as int, name)
		write_to(who, "%.*s", name_len as int, name)
	end
	// snprintf(@msg[0], sizeof(msg),
	// 	"semantic_check_mutual: inderect recursion requires RECURSIVE (calls %s)",
	// 	@who[0])
	write_to(msg, "semantic_rec_error: indirect recursion requires RECURSIVE (calls %s)", @who[0])
	semantic_error_at(at, @msg[0])
end semantic_rec_error


(**
 * Analyze PROGRAM / MODULE unit
 *)
procedure semantic_analyze_program(ctx: pTSemanticContext, root: pNode)
begin
	var i: size_t = 0
	var global: pTSymbolTable = nil
	var body_scope: pTSymbolTable = nil
	var saved: pTSymbolTable = nil
	var unit_entry: pNode = nil
	var unit_kind: SymbolKind = SYM_KIND_PROC

	if root == nil or root^.kind <> NODE_PROGRAM then
		semantic_error_at(root, "semantic_analye_program: expected PROGRAM or MODULE root node")
	end

	global := symtab_create(ctx^.arena, nil)
	ctx^.scope := global
	ctx^.package_path := root^.program_decl.package_path
	ctx^.package_path_len := root^.program_decl.package_path_len
	ctx^.unit_name := root^.program_decl.name
	ctx^.unit_name_len := root^.program_decl.name_len

	semantic_register_prelude(ctx)

	// Pass 0: register IMPORT ... FROM symbols before other declarations
	for i := 1 to root^.program_decl.count do
		let decl: pNode = root^.program_decl.decls[i-1]
		if decl <> nil and decl^.kind == NODE_IMPORT then
			semantic_register_import(ctx, root, decl)
		end
	end

	// Pass 1: register all top-level declarations (except imports)
	for i := 1 to root^.program_decl.count do
		let decl: pNode = root^.program_decl.decls[i-1]
		if decl <> nil and decl^.kind <> NODE_IMPORT then
			semantic_register_decl(ctx, decl)
		end
	end

	// 7a: MODULE name is a real PROC/FUNC in this unit (same-unit auto-&)
	if root^.program_decl.unit_kind == TOK_KEYWORD_MODULE then
		unit_entry := semantic_make_unit_entry_decl(ctx, root)
		if unit_entry <> nil then
			if root^.program_decl.return_type <> nil then
				unit_kind := SYM_KIND_FUNC
			end
			semantic_define(ctx, unit_kind,
				root^.program_decl.name, root^.program_decl.name_len,
				root^.program_decl.return_type, unit_entry, true)
		end
	end
	semantic_stamp_unit_exports(ctx, root)

	// Pass 1 1/2: resolve TYPE alias bodies (all TYPE names now in symtab)
	semantic_resolve_type_decls(ctx, root)
	semantic_stamp_unit_exports(ctx, root)
	semantic_rebind_decl_initializers(ctx, root)
	semantic_restamp_resolved_types(ctx, root)

	// HEADER declarations are prototypes. A procedure or function body is a BEGIN.
	if root^.program_decl.unit_kind == TOK_KEYWORD_HEADER then
		for i := 1 to root^.program_decl.count do
			let decl: pNode = root^.program_decl.decls[i-1]
			if decl <> nil and 
					(decl^.kind == NODE_PROC_DECL or decl^.kind == NODE_FUNC_DECL) and
						decl^.proc_decl.body <> nil then
				semantic_error_at(decl^.proc_decl.body,
					"BEGIN is not allowed in a HEADER unit")
			end
		end
	end
	// Pass 2: procedure / function bodies
	for i := 1 to root^.program_decl.count do
		let decl: pNode = root^.program_decl.decls[i-1]
		if decl <> nil then
			if decl^.kind == NODE_PROC_DECL or decl^.kind == NODE_FUNC_DECL then
				semantic_analyze_proc(ctx, decl, global)
			end
		end
	end

	// Pass 3: program/module body (parameters + locals)
	if root^.program_decl.block <> nil then
		body_scope := symtab_create(ctx^.arena, global)
		saved := ctx^.scope
		ctx^.scope := body_scope
		ctx^.enclosing_func := root

		if root^.program_decl.param_count > 0 then
			if root^.program_decl.return_type <> nil then
				semantic_resolve_type(ctx, root^.program_decl.return_type, root)
				semantic_reject_deep_slice(root^.program_decl.return_type, root)
			end
			semantic_register_param_list(ctx, root^.program_decl.params, root^.program_decl.param_count)
		end

		semantic_analyze_block_body(ctx, root^.program_decl.block)
		semantic_warn_unread_locals(ctx)
		semantic_warn_unread_params(ctx, root^.program_decl.params,
			root^.program_decl.param_count)
		ctx^.enclosing_func := nil
		ctx^.scope := saved
	end
	semantic_check_mutual(ctx, root, unit_entry)
	semantic_check_slice_calls(ctx, root)
end


(*
 * INFIX is an instance method with one formal after the receiver.
 * Checked on every tagged declaration, including FORWARD and EXTERN.
 *)
procedure semantic_check_infix_decl(ctx: pTSemanticContext, decl: pNode)
begin
	var pl: pNode = nil

	if decl == nil or not decl^.proc_decl.is_infix then
		return
	end
	if decl^.kind <> NODE_PROC_DECL and decl^.kind <> NODE_FUNC_DECL then
		return
	end
	if not semantic_method_is_instance(ctx, decl) then
		semantic_error_at(decl,
			"semantic_check_infix_decl: INFIX requires an instance method")
	end
	pl := decl^.proc_decl.params
	if pl == nil or pl^.kind <> NODE_PARAM_LIST or
			pl^.param_list.count <> 2 or pl^.param_list.has_ellipsis then
		semantic_error_at(decl,
			"semantic_check_infix_decl: INFIX requires one parameter after the receiver")
	end
end semantic_check_infix_decl


(**
 * Register one top-level (or scope-level) declaration.
 *)
export procedure semantic_register_decl(ctx: pTSemanticContext, decl: pNode)
begin
	if decl == nil then
		return
	end

	switch decl^.kind of
		case NODE_TYPE_DECL:
			if decl^.type_decl.name == nil or decl^.type_decl.name_len == 0 then
				semantic_error_at(decl, "semantic_register_decl: TYPE declaration has no name")
			end
			if decl^.type_decl.is_extern then
				if decl^.type_decl.defined_type <> nil then
					semantic_resolve_type(ctx, decl^.type_decl.defined_type, decl)
				end
				semantic_define_or_refine(ctx, SYM_KIND_TYPE, decl^.type_decl.name,			\
					decl^.type_decl.name_len, decl^.type_decl.defined_type, decl,			\
					decl^.type_decl.is_exported)
			elsif decl^.type_decl.is_forward then
				// Incomplete: name only until a later type Name = ... completes it.
				semantic_define_or_complete_forward(ctx, SYM_KIND_TYPE,
					decl^.type_decl.name, decl^.type_decl.name_len,
					nil, decl, decl^.type_decl.is_exported)
			else
				// Complete TYPE -- may refine a prior type Name FORWARD in this unit.
				semantic_define_or_complete_forward(ctx, SYM_KIND_TYPE,
					decl^.type_decl.name, decl^.type_decl.name_len,
					decl^.type_decl.defined_type, decl, decl^.type_decl.is_exported)
			end

		case NODE_VAR_DECL:
			semantic_register_var_decl(ctx, decl, SYM_KIND_VAR)

		case NODE_CONST_DECL:
			semantic_register_var_decl(ctx, decl, SYM_KIND_CONST)

		case NODE_LET_DECL:
			semantic_register_var_decl(ctx, decl, SYM_KIND_LET)

		case NODE_DEFINE:
			if decl^.define_stmt.name == nil or decl^.define_stmt.name_len == 0 then
				semantic_error_at(decl, "semantic_register_decl: DEFINE has no name")
			end
			semantic_define(ctx, SYM_KIND_IMPORT, decl^.define_stmt.name,
				decl^.define_stmt.name_len, nil, decl, decl^.define_stmt.is_exported)

		case NODE_PROC_DECL:
			begin
				var sym: TProcSymName

				if decl^.proc_decl.name == nil or decl^.proc_decl.name_len == 0 then
					semantic_error_at(decl, "semantic_register_decl: PROCEDURE has no name")
				end
				if decl^.proc_decl.return_type <> nil then
					semantic_resolve_type(ctx, decl^.proc_decl.return_type, decl)
					semantic_reject_incomplete(decl^.proc_decl.return_type, decl)
				end
				sym := semantic_proc_sym_name(ctx, decl)
				if decl^.proc_decl.is_extern then
					semantic_define_or_refine(ctx, SYM_KIND_PROC, sym.name, sym.length,
						decl^.proc_decl.return_type, decl, decl^.proc_decl.is_exported)
				elsif decl^.proc_decl.is_forward or decl^.proc_decl.body == nil then
					semantic_define_or_complete_forward(ctx, SYM_KIND_PROC, sym.name, sym.length,
						decl^.proc_decl.return_type, decl, decl^.proc_decl.is_exported)
				else
					semantic_define_or_complete_forward(ctx, SYM_KIND_PROC, sym.name, sym.length,
						decl^.proc_decl.return_type, decl, decl^.proc_decl.is_exported)
				end
				semantic_check_infix_decl(ctx, decl)
			end

		case NODE_FUNC_DECL:
			begin
				var sym: TProcSymName

				if decl^.proc_decl.name == nil or decl^.proc_decl.name_len == 0 then
					semantic_error_at(decl, "semantic_register_decl: FUNCTION has no name")
				end
				if decl^.proc_decl.return_type <> nil then
					semantic_resolve_type(ctx, decl^.proc_decl.return_type, decl)
					semantic_reject_incomplete(decl^.proc_decl.return_type, decl)
				end
				sym := semantic_proc_sym_name(ctx, decl)

				if decl^.proc_decl.is_extern then
					semantic_define_or_refine(ctx, SYM_KIND_FUNC, sym.name, sym.length,
						decl^.proc_decl.return_type, decl, decl^.proc_decl.is_exported)
				elsif decl^.proc_decl.is_forward or decl^.proc_decl.body == nil then
					semantic_define_or_complete_forward(ctx, SYM_KIND_FUNC, sym.name, sym.length,
						decl^.proc_decl.return_type, decl, decl^.proc_decl.is_exported)
				else
					semantic_define_or_complete_forward(ctx, SYM_KIND_FUNC, sym.name, sym.length,
						decl^.proc_decl.return_type, decl, decl^.proc_decl.is_exported)
				end
				semantic_check_infix_decl(ctx, decl)
			end

		case NODE_DOC_COMMENT, NODE_PREPROCESSOR, NODE_IMPORT:
			// skip

		case NODE_PROGRAM, NODE_VAR_ITEM, NODE_CONST_ITEM, NODE_LET_ITEM, NODE_PARAM, NODE_PARAM_LIST,
			NODE_IMPORT_ITEM, NODE_STRUCT_DECL, NODE_FIELD_DECL, NODE_METHOD_TYPE, NODE_ARRAY_TYPE,
			NODE_ARRAY_LITERAL, NODE_ARRAY_INDEX, NODE_FIELD_ACCESS, NODE_BLOCK, NODE_IF, NODE_ELSIF,
			NODE_ELSE, NODE_FOR, NODE_WHILE, NODE_REPEAT_UNTIL, NODE_LOOP, NODE_BREAK, NODE_CONTINUE,
			NODE_RETURN, NODE_EXPR_STMT, NODE_ASSIGN, NODE_ASSERT, NODE_SIZEOF, NODE_COUNTOF, NODE_INC, 
			NODE_DEC, NODE_DEFER, NODE_DEBUG, NODE_SWITCH, NODE_PAREN, NODE_BINARY, NODE_UNARY, NODE_CAST,
			NODE_LITERAL, NODE_IDENT, NODE_CALL, NODE_TERNARY:

		else:
			// ignore other top-level nodes for now
	end
end


(**
 * Entry point: analyze AST after parsing, before codegen.
 * Exits on error; returns normally on success.
 *)
export procedure semantic_analyze(arena: ^Arena, root: pNode, source_path: const ^char, 
		warn_unused_param: bool)
begin
	var ctx: TSemanticContext

	// debug fprintf(stderr, "DEBUG: HELLO FROM semantic_analyze\n")

	if arena == nil then
		semantic_error_at(nil, "semantic_analyze: NULL arena")
	elsif root == nil then
		semantic_error_at(nil, "semantic_analyze: NULL AST root")
	end

	ctx.arena 			:= arena
	ctx.source_path 	:= source_path
	ctx.scope 			:= nil
	ctx.enclosing_func 	:= nil
	ctx.package_path 	:= nil
	ctx.package_path_len 	:= 0
	ctx.unit_name 		:= nil
	ctx.unit_name_len 	:= 0
	ctx.star_count 		:= 0
	ctx.range_nodes 	:= nil
	ctx.range_count 	:= 0
	ctx.range_cap 		:= 0
	ctx.range_seq 		:= 0
	ctx.local_syms 		:= nil
	ctx.local_count 	:= 0
	ctx.local_cap		:= 0
	ctx.count_local_read 	:= true
	ctx.warn_unused_param := warn_unused_param

	semantic_analyze_program(@ctx, root)
	semantic_reject_bare_ranges(@ctx)
end


begin
end semantic


(* msr/gk/msr *)
