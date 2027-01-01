module tmodc.codegen.codegen_common()

(**
 * CodegenCommon.mc
 * 5 June 2026
 * 
 * Shared code generation helpers used by both the full C emitter (codegen_c.c)
 * and the header emitter (codegen_header.mc).
 * This file should contain only low-level emission primatives and context
 * management that are independent of "full program" vs "header only" logic.
 *
 * 28 August 2026 - Conversion form .c to .mc started
 *)


// import from "tmodc.h"
import size_t, snprintf, fprintf, exit, strncmp, memcmp, memcpy, 
    from System
import stderr,
    from "stdio.h"

import ppvoid, pchar 
    from tmodc.arena
import DynBuf, pDynBuf, dynbuf_append, dynbuf_appendn, dynbuf_append_char,
    from tmodc.dynbuf
IMPORT TOK_AT, TokenKind, TOK_COLON_EQ, TOK_ADD_EQ, TOK_SUB_EQ, TOK_MUL_EQ, TOK_DIV_EQ, 
    TOK_MOD_EQ, TOK_AND_EQ, TOK_OR_EQ, TOK_BITWISE_NOT_EQ, TOK_LSHIFT_EQ, TOK_RSHIFT_EQ, 
    TOK_KEYWORD_DIV, TOK_POWER, TOK_KEYWORD_AND, TOK_KEYWORD_OR, TOK_KEYWORD_MOD, 
    TOK_KEYWORD_XOR, TOK_KEYWORD_IN, TOK_ADD, TOK_SUB, TOK_MUL,
    TokenKind::to_string, TOK_CARET, TOK_KEYWORD_NOT, TOK_NUMBER, TOK_STRING, TOK_REAL,
    from tmodc.lexer.Lexer
import mh_path_is_mh, mh_format_h_include,
    from tmodc.mh.mh_reader    
import TNode, pNode, NODE_PROC_DECL, NODE_FUNC_DECL, NODE_FOR, NODE_WHILE, NODE_REPEAT_UNTIL,
    NODE_LOOP, NODE_DOC_COMMENT, NODE_PROGRAM, NODE_TYPE_DECL, NODE_IMPORT, NODE_IMPORT_ITEM,
    NODE_PARAM, NODE_PARAM_LIST, NODE_UNARY, NODE_STRUCT_DECL, NODE_ENUM_TYPE, NODE_ENUM_ITEM,
    NODE_METHOD_TYPE, NODE_IDENT, NODE_LITERAL, NODE_ARRAY_INDEX, NODE_FIELD_ACCESS, NODE_CALL,
    NODE_ASSIGN, NODE_BINARY, NODE_TERNARY, NODE_CAST, NODE_PAREN, NODE_ARRAY_LITERAL, NODE_SIZEOF,
    NODE_COUNTOF, NODE_INC, NODE_DEC, NODE_PREPROCESSOR, NODE_SWITCH, NODE_DEBUG, NODE_VAR_DECL,
    NODE_CONST_DECL, NODE_LET_DECL, NODE_VAR_ITEM, NODE_CONST_ITEM, NODE_LET_ITEM, NODE_FIELD_DECL,
    NODE_ARRAY_TYPE, NODE_BLOCK, NODE_IF, NODE_ELSIF, NODE_ELSE, NODE_BREAK, NODE_CONTINUE, 
    NODE_RETURN, NODE_EXPR_STMT, NODE_ASSERT, NODE_DEFER, NODE_DEFINE, 
    TSymbol, SYM_KIND_CONST, SYM_KIND_LET, SYM_KIND_PARAM, SYM_KIND_VAR, TSwitchCase, TVarDecl, TLetDecl,
    TConstDecl, TSwitchStmt, TVarItem, TConstItem, TLetItem,
    pSwitchCase,
    from tmodc.node
import TType, pTType, type_c_spelling, type_is_portable_rebindable,
    from tmodc.ttype
import long_long, utils_parse_integer_literal,
    from tmodc.utils


(** ===================================
 *  Codegen Context
 *  ===================================
 *)


(**
 * Target backend selection
 *)
export type CodegenTarget = enum
  TARGET_C,         // Current c backend (default)
  TARGET_HEADER,    // Header .h backend conaining exports.
  TARGET_MH,        // modc-mh/1 export table backend.
  TARGET_VM,        // Future bytecode VM
  TARGET_WASM,      // Future WebAssembly (optional)
  TARGET_JSON,      // JSON representation of the AST.
end


(**
 * Context passed through all recursive codegen functions.
 * Contains the output buffer, current indentation, and parent/scope intormation.
 * This eliminates long parameter lists and makes future extensions (symbol table,
 * defer lists, etc.) trivial. This is setup by the main codegen_generate function.
 *)
export type CodegenContext = struct
    out: pDynBuf                        // REQUIRED: Output buffer - never NULL after init
    ast: const ^TNode                          // REQUIRED: Top of the AST.
    indent: integer                     // REQUIRED: Current indentation level
    debug_enabled: bool                 // REQUIRED: Indicate if debug mode is on or not.
    assert_off: bool                    // REQUIRED: Turn off assert statemetns if true
    dbc_off: bool                       // REQUIRED: Turn off DbC statements if true
    target: CodegenTarget               // REQUIRED: Code generation target.
    parent_ctx: const ^CodegenContext   // NULL: parent ctx. May be NULL.
    parent_node: const ^TNode            // NULL: immediate parent node (may be NULL)
    enclosing_func: const ^TNode         // NULL: nearest function/procedure for RETURN/DEFER
    enclosing_loop: const ^TNode         // NULL: nearest loop (for BREAK/CONTINUE)
    stmt_index: size_t                  // When parent ode is a BLOCK: index in
                                        // block.stmts of the statement being
                                        // emitted (or block.count at fall-through
                                        // END). Cutoff for DEFER: only stmts[i]
                                        // with i < stmt_index have been executed.
    header_base: const ^char            // header filename stem. Nil uses the unit name.
    header_base_len: size_t
    source_path: const ^char            // compiling .mc path. Nil if unknown
end
export type pCodegenContext = ^CodegenContext



(* ============================================
 * Implementation
 * ============================================ *)


(**
 * Module or program entry. No package path keeps the unit name.
 * program tmodc.modc is tmodc__modc. main stays main.
 *)
export procedure emit_program_c_name(out: pDynBuf, n: const ^TNode)
begin
    var buf: array[512] of char
    var len: size_t = 0
    var i: size_t = 0
    var path: const ^char = nil
    var path_len: size_t = 0

    if out == nil or n == nil or n.kind <> NODE_PROGRAM then
        return
    end
    if n.program_decl.package_path == nil or n.program_decl.package_path_len == 0 then
        dynbuf_appendn(out, n.program_decl.name, n.program_decl.name_len)
        return
    end
    path := n.program_decl.package_path
    path_len := n.program_decl.package_path_len
    if path_len + 1 + n.program_decl.name_len >= 512 then
        fprintf(stderr, "FATAL ERROR: emit_program_c_name: C name exceeds 512\n")
        exit(1)
    end
    while i < path_len do
        if path[i] == '.' then
            buf[len] := '_'
            buf[len + 1] := '_'
            len += 2
        else
            buf[len] := path[i]
            len += 1
        end
        inc(i)
    end
    buf[len] := '_'
    buf[len + 1] := '_'
    len += 2
    memcpy(@buf[len], n.program_decl.name, n.program_decl.name_len)
    len := len + n.program_decl.name_len
    buf[len] := 0
    dynbuf_appendn(out, @buf[0], len)
end emit_program_c_name


export procedure codegen_emit_var_item(out: pDynBuf, item: const ^TNode, t: const ^TType)
begin
    var name: const ^char = nil
    var name_len: size_t = 0

    if item == nil then
        return
    end
    name := item.var_item.name
    name_len := item.var_item.name_len
    if item.resolved_sym <> nil and item.resolved_sym^.c_name <> nil and
            item.resolved_sym^.c_name_len > 0 then
        name := item.resolved_sym^.c_name
        name_len := item.resolved_sym^.c_name_len
    end
    if codegen_slice_value_item(item) then
        codegen_emit_slice_type_name(out, t)
        dynbuf_append_char(out, ' ')
        dynbuf_appendn(out, name, name_len)
    else
        emit_var_decl(out, name, name_len, t)
    end
end codegen_emit_var_item


procedure emit_type_leaf_name(out: pDynBuf, t: const ^TType)
begin
    var s: const ^char = nil
    var n: size_t = 0

    if t == nil then
        dynbuf_append(out, "int")
        return
    end

    if t.is_set then
        dynbuf_append(out, "uint64_t")
        return
    end

    if type_c_spelling(t, @s, @n) and s <> nil and n > 0 then
        dynbuf_appendn(out, s, n)
        return
    end

    if t.name <> nil and t.name_len > 0 then
        dynbuf_appendn(out, t.name, t.name_len)
        return
    end

    // ^opaque / POINTER TO opaque has no name. Callers add '*' when is_pointer.
    if t.is_opaque then
        dynbuf_append(out, "void")
        return
    end

    dynbuf_append(out, "int")
end emit_type_leaf_name


(**
 * Create a child context for a nested node.
 * Struct copy is cheap and safe.
 * Exits on fatal error (should never happen in normal use.).
 *)
export function ctx_push(ctx: const ^CodegenContext, new_parent: const ^TNode): CodegenContext
begin
    require ctx <> nil and ctx.out <> nil

    var child: CodegenContext = ctx^        // struct copy
    child.parent_node := new_parent
    child.parent_ctx := ctx

    // Update enclosing scopes when appropriate
    if new_parent <> nil then
        if new_parent.kind == NODE_PROC_DECL or
                new_parent.kind == NODE_FUNC_DECL then
            child.enclosing_func := new_parent
        end

        if new_parent.kind == NODE_FOR or
                new_parent.kind == NODE_WHILE or
                new_parent.kind == NODE_REPEAT_UNTIL or
                new_parent.kind == NODE_LOOP then
            child.enclosing_loop := new_parent
        end
    end
    return child
end ctx_push


(* ================================================================
 * Emit routines
 * ================================================================ *)


(**
 * Emit indentation (4 spaces per level)
 * Safe, clear, and silences -Wstrict-overflow without complexity.
 *)
export procedure emit_indent(out: pDynBuf, indent: int)
begin
    var i: int = 0

    while i < indent do
        dynbuf_append(out, "    ")
        inc(i)
    end
end


(**
 * Emit Doc Comment, both Pascal and C style as C style comments.
 *)
export procedure emit_doc_comment_as_c(out: pDynBuf, n: const ^TNode)
begin
    if n == nil or n.kind <> NODE_DOC_COMMENT then
        return
    end

    let text_len: size_t = n.doc_comment.text_len
    let text: const ^char = n.doc_comment.text
    
    // Doc comments should at least be 6 chars long: "(** *)"
    if text_len > 5 then
        // if C style comments, full text can be output.
        if strncmp(text, "/**", 3) == 0 and text[text_len-1] == '/' then
            // output as is.
            dynbuf_appendn(out, text, text_len)

        // Pascal style comments need to be converted.
        elsif strncmp(text, "(**", 3) == 0 and text[text_len-1] == ')' then
            // Pascal style. Switch to C style.
            dynbuf_append_char(out, '/')
            dynbuf_appendn(out, text+1, text_len-2)
            dynbuf_append_char(out, '/')
        end
        dynbuf_append_char(out, '\n')
    end
end emit_doc_comment_as_c


(**
 * True if this unit has type Name = ... for a portable rebindable name.
 *)
export function codegen_unit_binds_portable(prog: const ^TNode, name: const ^char, name_len: size_t): bool
begin
    var i: size_t
    var d: const ^TNode
    var j: size_t
    var item: const ^TNode
    var bind: const ^char
    var bind_len: size_t = 0

    if prog == nil or prog.kind <> NODE_PROGRAM or name == nil or name_len == 0 then
        return false
    end
    for i := 1 to prog.program_decl.count do
        d := prog.program_decl.decls[i-1]
        if d == nil then
            continue
        end
        if d.kind == NODE_TYPE_DECL then
            if d.type_decl.is_forward or d.type_decl.is_extern then
                continue
            end
            if d.type_decl.name == nil or d.type_decl.name_len <> name_len then
                continue
            end
            if memcmp(d.type_decl.name, name, name_len) == 0 then
                return true
            end
            continue
        end
        if d.kind <> NODE_IMPORT then
            continue
        end
        if d.import_stmt.from_path == nil or
                not mh_path_is_mh(d.import_stmt.from_path, d.import_stmt.path_len) then
            continue
        end
        for j := 1 to d.import_stmt.count do
            item := d.import_stmt.items[j-1]
            if item == nil or item.kind <> NODE_IMPORT_ITEM then
                continue
            end
            // AS renames a foreign export. It does not bind the portable name.
            if item.import_item.import_alias <> nil and 
                    item.import_item.import_alias_len > 0 then
                continue
            end
            bind := item.import_item.qualident
            bind_len := item.import_item.qualident_len
            if bind <> nil and bind_len == name_len and
                    memcmp(bind, name, name_len) == 0 then
                return true
            end
        end
    end
    return false
end codegen_unit_binds_portable


(**
 * C ABI prelude for a generated .h (includes, nil, byte, portable four).
 * Unit TYPE binds replace the default typedef for that name.
 *)
export procedure codegen_emit_c_prelude(out: pDynBuf, prog: const ^TNode)
begin
    if out == nil then
        return
    end

    dynbuf_append(out, "#include <stdint.h>\n")
    dynbuf_append(out, "#include <stdbool.h>\n")
    dynbuf_append(out, "#include <assert.h>\n")
    dynbuf_append_char(out, '\n')

    dynbuf_append(out, "#define nil ((void *)0)\n")
    dynbuf_append(out, "#define NIL nil\n")
    dynbuf_append(out, "typedef uint8_t byte;\n")

    // Portable four: unit TYPE rebind replaces the default
    if not codegen_unit_binds_portable(prog, "string", 6) then
        dynbuf_append(out, "typedef const char* string;\n")
    end
    if not codegen_unit_binds_portable(prog, "integer", 7) then
        dynbuf_append(out, "typedef int integer;\n")
    end
    if not codegen_unit_binds_portable(prog, "cardinal", 8) then
        dynbuf_append(out, "typedef unsigned int cardinal;\n")
    end
    if not codegen_unit_binds_portable(prog, "real", 4) then
        dynbuf_append(out, "typedef float real;\n")
    end
    dynbuf_append_char(out, '\n')
end codegen_emit_c_prelude


(**
 * Emit return type.
 * A slice value is the named struct. A fixed array still decays to a pointer.
 *)
export procedure emit_return_type(out: pDynBuf, t: const ^TType)
begin
    if t == nil then
        dynbuf_append(out, "int")       // default to int return type
        return
    end

    if codegen_slice_value_view(t) <> nil then
        codegen_emit_slice_type_name(out, t)
        return
    end

    if t.is_const then
        dynbuf_append(out, "const ")
    end

    if t.is_pointer then
        emit_type_leaf_name(out, t)
        dynbuf_append_char(out, '*')
    elsif t.is_array and t.element_type <> nil then
        emit_type_leaf_name(out, t.element_type)
        if t.element_type.is_pointer then
            dynbuf_append_char(out, '*')
        end
        dynbuf_append_char(out, '*')
    else
        emit_type_leaf_name(out, t)
    end
end emit_return_type


(*
 * Base type of an arrya, with no brackets and no name.
 * array[2] of array[4] of char yields char.
 * array[N] of a slice yields the slice typedef.
 *)
procedure emit_array_base(out: pDynBuf, t: const ^TType)
begin
    var cur: const ^TType = t

    while cur <> nil and cur.is_array and cur.element_type <> nil do
        if not cur.is_slice and codegen_slice_value_view(cur.element_type) <> nil then
            codegen_emit_slice_type_name(out, cur.element_type)
            return
        end
        if not cur.element_type.is_array then
            if cur.element_type.is_const then
                dynbuf_append(out, "const ")
            end
            if cur.element_type.is_pointer then
                if cur.element_type.name <> nil and cur.element_type.name_len > 0 then
                    emit_type_leaf_name(out, cur.element_type)
                else
                    dynbuf_append(out, "void")
                end
                dynbuf_append_char(out, '*')
            else
                emit_type_leaf_name(out, cur.element_type)
            end
            return
        end
        cur := cur.element_type
    end
    dynbuf_append(out, "int")
end emit_array_base


(*
 * Bounds from the outside in. array[2] of array[4] of T yields [2][4].
 *)
procedure emit_array_bounds(out: pDynBuf, t: const ^TType)
begin
    var cur: const ^TType = t
    var buf: array[32] of char

    while cur <> nil and cur.is_array and cur.element_type <> nil do
        dynbuf_append_char(out, '[')
        if cur.array_size > 0 then
            snprintf(buf, sizeof(buf), "%zu", cur.array_size)
            dynbuf_append(out, buf)
        end
        dynbuf_append_char(out, ']')
        if not cur.is_slice and codegen_slice_value_view(cur.element_type) <> nil then
            return
        end
        cur := cur.element_type
    end
end emit_array_bounds


(**
 * Emit C array type syntax for typedefs and declarations.
 * Recursively handles nested arrays and the ARRAY[N] of syntax.
 * Produces correct C syntax, for example: int Matrix[4][4] or int Vector3[3]
 *
 * Called with name = nil when emitting only the base type (inner recursion).
 *)
export recursive procedure emit_array_type(out: pDynBuf, t: const ^TType, name: const ^char, name_len: size_t)
begin
    if t == nil then
        dynbuf_append(out, "int")
        if name <> nil and name_len > 0 then
            dynbuf_append_char(out, ' ')
            dynbuf_appendn(out, name, name_len)
        end
        return
    end

    if t.is_array and t.element_type <> nil then
        emit_array_base(out, t)
        if name <> nil and name_len > 0 then
            dynbuf_append_char(out, ' ')
            dynbuf_appendn(out, name, name_len)
        end
        emit_array_bounds(out, t)
        return
    end

    // Leaf / base type (int, ^char, String, etc.)
    if t.is_const then
        dynbuf_append(out, "const ")
    end
    if t.is_pointer then
        if t.name <> nil and t.name_len > 0 then
            emit_type_leaf_name(out, t)
        else
            dynbuf_append(out, "void")
        end
        dynbuf_append_char(out, '*')
    else
        emit_type_leaf_name(out, t)
    end

    if name <> nil and name_len > 0 then
        dynbuf_append_char(out, ' ')
        dynbuf_appendn(out, name, name_len)
    end
end emit_array_type


(**
 * Array view of a formal type.
 * A written integer[] is alread is_array. A name sunch as 
 * type array_of_integer = integer[] keeps the array on resolved_type.
 * One step. Pointer aliases (pTType = ^TType) are not arrays.
 * Do not copy is_array onto the use type: method owner is the written name.
 *)
function codegen_param_array_view(t: const ^TType): const ^TType
begin
    if t == nil then
        return nil
    end
    if t.is_array and t.element_type <> nil then
        return t
    end
    if t.resolved_type <> nil and t.resolved_type.is_array and
            t.resolved_type.element_type <> nil and
            not t.resolved_type.is_pointer then
        return t.resolved_type
    end
    return nil
end codegen_param_array_view


(**
 * Open-array slice. is_slice, and not a pointer-to-array.
 * ^array[] of T stays one C parameter. ^char[] does not.
 *)
export function codegen_type_is_open_slice(t: const ^TType): bool
begin
    var view: const ^TType = nil

    view := codegen_param_array_view(t)
    if view == nil or view.is_pointer or not view.is_slice then
        return false
    end
    return true
end codegen_type_is_open_slice


(*
 * One array level under a slice. A fixed array[N] of a non-array,
 * or a slice of a non-array.
 *)
function codegen_slice_elem_one(elem: const ^TType): bool
begin
    if elem == nil then
        return false
    end
    if not elem.is_array then
        return true
    end
    if elem.is_incomplete or elem.is_pointer then
        return false
    end
    if elem.element_type == nil or elem.element_type.is_array then
        return false
    end
    return true
end codegen_slice_elem_one


(*
 * Slice value view. Nil for a formal's pointer-to-array, a fixed array,
 * and a slice nested more than one level.
 *)
function codegen_slice_value_view(t: const ^TType): const ^TType
begin
    var view: const ^TType = nil

    view := codegen_param_array_view(t)
    if view == nil or view.is_pointer or not view.is_slice then
        return nil
    end
    if not codegen_slice_elem_one(view.element_type) then
        return nil
    end
    return view
end codegen_slice_value_view


(**
 * True when this VAR, LET, or CONST Item lowers to the slice struct.
 * A brace list stays a C array. A whole array[N] is { name, N }.
 *)
export function codegen_slice_value_item(item: const ^TNode): bool
begin
    var view: const ^TType = nil

    if item == nil or item.var_item.item_type == nil then
        return false
    end
    view := codegen_slice_value_view(item.var_item.item_type)
    if view == nil then
        return false
    end
    if item.var_item.initializer <> nil then
        if item.var_item.initializer^.kind == NODE_ARRAY_LITERAL and
                (view.element_type == nil or not view.element_type.is_array) then
            return false
        end
        if codegen_fixed_array_ident(item.var_item.initializer) <> nil then
            return true
        end
        fprintf(stderr, "codegen_slice_value_item: slice value initializer is not implemented\n")
        exit(1)
    end
    return true
end codegen_slice_value_item


(*
 * __tmc_slicechar, __tmc_slice_const_char, __tmc_slice_p_char.
 * Writes a trailing NUL. Retunrs the length without that NUL.
 *)
function codegen_slice_typedef_name(elem: const ^TType, buf: ^char, buf_len: size_t): size_t
begin
    var spell: const ^char = nil
    var spell_len: size_t = 0
    var n: size_t = 0
    var i: size_t = 0

    if elem == nil or buf == nil or buf_len < 16 then
        fprintf(stderr, "codegen_slice_typedef_name: missing elements\n")
        exit(1)
    end
    memcpy(buf, "__tmc_slice_", 12)
    n := 12
    if elem.is_array then
        var leaf: const ^TType = nil
        var num: array[32] of char
        var nlen: int = 0

        if not codegen_slice_elem_one(elem) or elem.element_type == nil then
            fprintf(stderr, "codegen_slice_typedef_name: nested slice is only one level\n")
            exit(1)
        end
        leaf := elem.element_type
        if elem.is_slice then
            if n + 2 >= buf_len then
                fprintf(stderr, "codegen_slice_typedef_name: name exceeds %zu\n", buf_len)
                exit(1)
            end
            memcpy(@buf[n], "s_", 2)
            n := n + 2
        else
            nlen := snprintf(num, sizeof(num), "a%zu_", elem.array_size)
            if nlen < 0 or n + (nlen as size_t) >= buf_len then
                fprintf(stderr, "codegen_slice_typedef_name: name exceeds %zu\n", buf_len)
                exit(1)
            end
            memcpy(@buf[n], num, nlen as size_t)
            n += nlen as size_t
        end
        elem := leaf
    end
    if elem.is_const then
        if n + 6 >= buf_len then
            fprintf(stderr, "codegen_slice_typedef_name: name exceeds %zu\n", buf_len)
            exit(1)
        end
        memcpy(@buf[n], "const_", 6)
        n := n + 6
    end
    if elem.is_pointer then
        if n + 2 >= buf_len then
            fprintf(stderr, "codegen_slice_typedef_name: nae exceeds %zu\n", buf_len)
            exit(1)
        end
        memcpy(@buf[n], "p_", 2)
        n := n + 2
    end
    if not type_c_spelling(elem, @spell, @spell_len) or spell == nil or spell_len == 0 then
        fprintf(stderr, "codegen_slice_typedef_name: element has no C spelling\n")
        exit(1)
    end
    if n + spell_len + 1 > buf_len then
        fprintf(stderr, "codegen_slice_typedef_name: name exceeds %zu\n", buf_len)
        exit(1)
    end
    i := 0
    while i < spell_len do
        var ch: char = spell[i]

        if (ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z') or
                (ch >= '0' and ch <= '9') or ch == '_' then
            buf[n] := ch
        else
            buf[n] := '_'
        end
        inc(n)
        inc(i)
    end
    buf[n] := 0
    return n
end codegen_slice_typedef_name


(**
 * Write thetypedef name for a slice value. No trailing space.
 *)
export procedure codegen_emit_slice_type_name(out: pDynBuf, t: const ^TType)
begin
    var view: const ^TType = nil
    var buf: array[128] of char
    var n: size_t = 0

    view := codegen_slice_value_view(t)
    if out == nil or view == nil then
        fprintf(stderr, "codegen_emit_slice_type_name: not a slice value\n")
        exit(1)
    end
    if view.is_const then
        dynbuf_append(out, "const ")
    end
    n := codegen_slice_typedef_name(view.element_type, buf, sizeof(buf))
    dynbuf_appendn(out, buf, n)
end codegen_emit_slice_type_name


type TSliceTypedefSeen = struct
    names: array[32] of array[128] of char
    count: integer
end


(*
 * Pointer to one slice element. A fixed row is T ( *name )[N].
 * A slice element is the inner typedef, then *name.
 *)
recursive procedure codegen_emit_slice_ptr_declarator(out: pDynBuf, elem: const ^TType,
        name: const ^char, name_len: size_t)
begin
    var buf: array[32] of char

    if elem == nil then
        dynbuf_append(out, "int *")
        if name <> nil and name_len > 0 then
            dynbuf_appendn(out, name, name_len)
        end
        return
    end
    if elem.is_array and elem.is_slice then
        codegen_emit_slice_type_name(out, elem)
        dynbuf_append(out, " *")
        if name <> nil and name_len > 0 then
            dynbuf_appendn(out, name, name_len)
        end
        return
    end
    if elem.is_array and not elem.is_slice and not elem.is_incomplete and
            not elem.is_pointer and elem.element_type <> nil then
        emit_type_specifier(out, elem.element_type, nil, 0, false, false, false, false)
        dynbuf_append(out, " (*")
        if name <> nil and name_len > 0 then
            dynbuf_appendn(out, name, name_len)
        end
        dynbuf_append(out, ")[")
        snprintf(buf, sizeof(buf), "%zu", elem.array_size)
        dynbuf_append(out, buf)
        dynbuf_append_char(out, ']')
        return
    end
    emit_type_specifier(out, elem, nil, 0, false, false, false, false)
    dynbuf_append(out, " *")
    if name <> nil and name_len > 0 then
        dynbuf_appendn(out, name, name_len)
    end
end codegen_emit_slice_ptr_declarator


recursive procedure codegen_slice_emit_typedef(out: pDynBuf, elem: const ^TType,
        seen: ^TSliceTypedefSeen, do_emit: bool)
begin
    var buf: array[128] of char
    var n: size_t = 0
    var i: integer = 0

    if elem == nil or seen == nil then
        return
    end
    if elem.is_slice and elem.element_type <> nil then
        codegen_slice_emit_typedef(out, elem.element_type, seen, do_emit)
    end
    n := codegen_slice_typedef_name(elem, buf, sizeof(buf))
    i := 0
    while i < seen^.count do
        if strncmp(seen^.names[i], buf, n) == 0 and seen^.names[i][n] == 0 then
            return
        end
        i += 1
    end
    if seen^.count >= 32 then
        fprintf(stderr, "codegen: more than 32 slice typedefs in one unit\n")
        exit(1)
    end
    memcpy(seen^.names[seen^.count], buf, n + 1)
    seen^.count := seen^.count + 1
    if not do_emit or out == nil then
        return
    end
    dynbuf_append(out, "typedef struct ")
    dynbuf_appendn(out, buf, n)
    dynbuf_append(out, " {\n    ")
    // emit_type_specifier(out, elem, nil, 0, false, false, false, false)
    // dynbuf_append(out, " *ptr;\n    integer length;\n} ")
    codegen_emit_slice_ptr_declarator(out, elem, "ptr", 3)
    dynbuf_append(out, ";\n    integer length;\n} ")
    dynbuf_appendn(out, buf, n)
    dynbuf_append(out, ";\n\n")
end codegen_slice_emit_typedef


(*
 * Record one slice-value result. The element supplies the typedef name.
 *)
procedure codegen_slice_note_type(t: const ^TType, out: pDynBuf, do_emit: bool,
    seen: ^TSliceTypedefSeen)
begin
    var view: const ^TType = nil

    view := codegen_slice_value_view(t)
    if view <> nil then
        codegen_slice_emit_typedef(out, view.element_type, seen, do_emit)
    end
end codegen_slice_note_type


procedure codegen_slice_note_decl(n: const ^TNode, out: pDynBuf, match_exported: bool, 
        do_emit: bool, seen: ^TSliceTypedefSeen)
begin
    var i: size_t = 0
    var item: const ^TNode = nil
    var view: const ^TType = nil

    if n == nil or n.var_decl.is_exported <> match_exported then
        return
    end
    for i := 1 to n.var_decl.count do 
        item := n.var_decl.items[i - 1]
        if item <> nil and codegen_slice_value_item(item) then
            view := codegen_slice_value_view(item^.var_item.item_type)
            if view <> nil then
                codegen_slice_emit_typedef(out, view^.element_type, seen, do_emit)
            end
        elsif item <> nil and item^.var_item.item_type <> nil and
                item^.var_item.item_type^.is_array and
                codegen_slice_value_view(item^.var_item.item_type^.element_type) <> nil then
            codegen_slice_note_type(item^.var_item.item_type^.element_type,
                out, do_emit, seen)
        end
    end
end codegen_slice_note_decl


(*
 * Slice fields of this struct. The caller decided export.
 * A nested union uses the same typedef list.
 *)
recursive procedure codegen_slice_note_struct_fields(st: const ^TNode, out: pDynBuf,
        do_emit: bool, seen: ^TSliceTypedefSeen)
begin
    var i: size_t = 0
    var f: const ^TNode = nil
    var view: const ^TType = nil

    if st == nil or st.kind <> NODE_STRUCT_DECL then
        return
    end
    for i := 1 to st.struct_decl.field_count do
        f := st.struct_decl.fields[i - 1]
        if f == nil then
            continue
        end
        if f.field_decl.nested <> nil then
            codegen_slice_note_struct_fields(f.field_decl.nested, out, do_emit, seen)
            continue
        end
        view := codegen_slice_value_view(f.field_decl.field_type)
        if view <> nil then
            codegen_slice_emit_typedef(out, view.element_type, seen, do_emit)
        end
    end
end codegen_slice_note_struct_fields


recursive procedure codegen_walk_slice_typedefs(n: const ^TNode, out: pDynBuf, 
        match_exported: bool, do_emit: bool, seen: ^TSliceTypedefSeen)
begin
    var i: size_t = 0

    if n == nil then
        return
    end
    switch n.kind of
        case NODE_PROGRAM:
            if match_exported then
                codegen_slice_note_type(n.program_decl.return_type, out, do_emit, seen)
            end
            for i := 1 to n.program_decl.count do
                codegen_walk_slice_typedefs(n.program_decl.decls[i - 1], out, match_exported, 
                    do_emit, seen)
            end
            codegen_walk_slice_typedefs(n.program_decl.block, out, match_exported,
                do_emit, seen)

        case NODE_PROC_DECL, NODE_FUNC_DECL:
            if n.proc_decl.is_exported == match_exported then
                codegen_slice_note_type(n.proc_decl.return_type, out, do_emit, seen)
                codegen_slice_note_params(n, out, do_emit, seen)
            end
            codegen_walk_slice_typedefs(n.proc_decl.body, out, match_exported,
                do_emit, seen)

        case NODE_BLOCK:
            for i := 1 to n.block.count do
                codegen_walk_slice_typedefs(n.block.stmts[i - 1], out, match_exported,
                    do_emit, seen)
            end

        case NODE_IF:
            codegen_walk_slice_typedefs(n.if_stmt.then_, out, match_exported,
                do_emit, seen)
            codegen_walk_slice_typedefs(n.if_stmt.else_, out, match_exported, 
                do_emit, seen)
            codegen_walk_slice_typedefs(n.if_stmt.elsif_, out, match_exported,
                do_emit, seen)

        case NODE_WHILE:
            codegen_walk_slice_typedefs(n.while_stmt.body, out, match_exported,
                do_emit, seen)

        case NODE_FOR:
            codegen_walk_slice_typedefs(n.for_stmt.body, out, match_exported,
                do_emit, seen)

        case NODE_REPEAT_UNTIL:
            codegen_walk_slice_typedefs(n.repeat_until.body, out, match_exported,
                do_emit, seen)

        case NODE_LOOP:
            codegen_walk_slice_typedefs(n.loop_stmt.body, out, match_exported, 
                do_emit, seen)

        case NODE_SWITCH:
            codegen_walk_slice_typedefs(n.switch_stmt.else_body, out, match_exported,
                do_emit, seen)
            for i := 1 to n.switch_stmt.case_count do
                if n.switch_stmt.cases[i - 1] <> nil then
                    codegen_walk_slice_typedefs(n.switch_stmt.cases[i - 1]^.body, out,
                        match_exported, do_emit, seen)
                end
            end

        case NODE_DEFER, NODE_DEBUG:
            codegen_walk_slice_typedefs(n.defer_stmt.action, out, match_exported,
                do_emit, seen)

        case NODE_VAR_DECL, NODE_CONST_DECL, NODE_LET_DECL:
            codegen_slice_note_decl(n, out, match_exported, do_emit, seen)

        case NODE_TYPE_DECL:
            if n.type_decl.is_exported == match_exported and
                    n.type_decl.method_type <> nil then
                codegen_slice_note_type(
                    n.type_decl.method_type^.method_type.return_type,
                    out, do_emit, seen)
            end
            if n.type_decl.is_exported == match_exported and
                    n.type_decl.struct_body <> nil then
                codegen_slice_note_struct_fields(n.type_decl.struct_body,
                    out, do_emit, seen)
            end

        else:
    end
end codegen_walk_slice_typedefs


(**
 * Emit slice typedefs once per unit.
 * exported_only writes the ones an exported variable or result needs.
 * The .c pass records those names and emits only the reset.
 *)
export procedure codegen_emit_slice_typedefs(n: const ^TNode, ctx: CodegenContext, 
        exported_only: bool)
begin
    var seen: TSliceTypedefSeen

    if n == nil then
        return
    end
    seen.count := 0
    if exported_only then
        codegen_walk_slice_typedefs(n, ctx.out, true, true, @seen)
    else
        codegen_walk_slice_typedefs(n, ctx.out, true, false, @seen)
        codegen_walk_slice_typedefs(n, ctx.out, false, true, @seen)
    end
end codegen_emit_slice_typedefs


(*
 * Bare slice-formal identifier, through parens. Nil otherwise.
 *)
function codegen_bare_slice_ident(d: const ^TNode): const ^TNode
begin
    var dn: const ^TNode = d
    var decl: const ^TNode = nil

    while dn <> nil and dn.kind == NODE_PAREN do
        dn := dn.paren.expr
    end
    if dn == nil or dn.kind <> NODE_IDENT then
        return nil
    end
    if dn.resolved_sym == nil or dn.resolved_sym^.kind <> SYM_KIND_PARAM then
        return nil
    end
    decl := dn.resolved_sym^.decl
    if decl == nil or decl.kind <> NODE_PARAM then
        return nil
    end
    if not codegen_type_is_open_slice(decl.param.param_type) then
        return nil
    end
    return dn
end codegen_bare_slice_ident


(*
 * Bare slice variable, through parentheses. Not a formal. Not a brace list.
 *)
function codegen_slice_value_ident(d: const ^TNode): const ^TNode
begin
    var dn: const ^TNode = d
    var decl: const ^TNode = nil

    while dn <> nil and dn.kind == NODE_PAREN do
        dn := dn.paren.expr
    end
    if dn == nil or dn.kind <> NODE_IDENT or dn.resolved_sym == nil then
        return nil
    end
    if dn.resolved_sym^.kind <> SYM_KIND_VAR and
            dn.resolved_sym^.kind <> SYM_KIND_LET and
            dn.resolved_sym^.kind <> SYM_KIND_CONST then
        return nil
    end
    if not codegen_type_is_open_slice(dn.resolved_sym^.symbol_type) then
        return nil
    end
    decl := dn.resolved_sym^.decl
    if decl <> nil and (decl.kind == NODE_VAR_ITEM or
            decl.kind == NODE_CONST_ITEM or decl.kind == NODE_LET_ITEM) and
            decl.var_item.initializer <> nil and
            decl.var_item.initializer^.kind == NODE_ARRAY_LITERAL then
        return nil
    end
    return dn
end codegen_slice_value_ident


(*
 * Field access whose C object is the slice struct, through parentheses.
 * Semantic sets is_slice_value. A flexible member and a slice of an array do not.
 *)
function codegen_slice_value_field(d: const ^TNode): const ^TNode
begin
    while d <> nil and d.kind == NODE_PAREN do
        d := d.paren.expr
    end
    if d == nil or d.kind <> NODE_FIELD_ACCESS then
        return nil
    end
    if not d.field_access.is_slice_value then
        return nil
    end
    return d
end codegen_slice_value_field


(*
 * Index whose value is a slice struct, through parentheses.
 *)
function codegen_slice_result_index(d: const ^TNode): const ^TNode
begin
    while d <> nil and d.kind == NODE_PAREN do
        d := d.paren.expr
    end
    if d <> nil and d.kind == NODE_ARRAY_INDEX and d.array_index.slice_result then
        return d
    end
    return nil
end codegen_slice_result_index


(*
 * Slice formals whose element is one array level need that elment's typedef.
 *)
procedure codegen_slice_note_params(n: const ^TNode, out: pDynBuf, do_emit: bool,
        seen: ^TSliceTypedefSeen)
begin
    var i: size_t = 0
    var p: const ^TNode = nil
    var view: const ^TType = nil

    if n == nil or n.proc_decl.params == nil or
            n.proc_decl.params^.kind <> NODE_PARAM_LIST then
        return
    end
    for i := 1 to n.proc_decl.params^.param_list.count do
        p := n.proc_decl.params^.param_list.params[i - 1]
        if p == nil or p.param.param_type == nil then
            continue
        end
        view := codegen_param_array_view(p.param.param_type)
        if view <> nil and view.is_slice and not view.is_pointer and
                view.element_type <> nil and view.element_type.is_array and
                codegen_slice_elem_one(view.element_type) then
            codegen_slice_note_type(p.param.param_type, out, do_emit, seen)
        end
    end
end codegen_slice_note_params


(*
 * Bare slice variable whose C object is the struct. Not a formal,
 * not a brace list, and not a slice of an array.
 *)
function codegen_slice_value_index_base(d: const ^TNode): const ^TNode
begin
    var id: const ^TNode = nil

    id := codegen_slice_value_ident(d)
    if id == nil or id.resolved_sym == nil then
        return nil
    end
    if codegen_slice_value_view(id.resolved_sym^.symbol_type) == nil then
        return nil
    end
    if codegen_slice_value_view(id.resolved_sym^.symbol_type) == nil then
        return nil
    end
    return id
end codegen_slice_value_index_base


(**
 * Pack a slice formal into the destination struct.
 * True when the compund literal was written.
 *)
export function codegen_try_emit_slice_pack(expr: const ^TNode, dest: const ^TType,
        ctx: CodegenContext): bool
begin
    var id: const ^TNode = nil

    id := codegen_bare_slice_ident(expr)
    if id == nil or codegen_slice_value_view(dest) == nil then
        return false
    end
    if id.token.start == nil or id.token.length == 0 then
        fprintf(stderr, "codegen_try_emit_slice_pack: formal has no name\n")
        exit(1)
    end
    dynbuf_append(ctx.out, "(")
    codegen_emit_slice_type_name(ctx.out, dest)
    dynbuf_append(ctx.out, "){")
    emit_let_ident(ctx.out, id)
    dynbuf_append(ctx.out, ", ")
    dynbuf_appendn(ctx.out, id.token.start, id.token.length)
    dynbuf_append(ctx.out, "_length }")
    return true
end codegen_try_emit_slice_pack


(*
 * Folded element count of a complete array, or -1.
 * array[0] is 0. A slice, a pointer, and array[*] are -1.
 *)
function codegen_fixed_array_count(t: const ^TType): int
begin
    var view: const ^TType = nil

    view := codegen_param_array_view(t)
    if view == nil or view.is_pointer or view.is_slice or view.is_incomplete then
        return -1
    end
    return view.array_size as int
end codegen_fixed_array_count


(*
 * Whole array[N] of T. A name, through parentheses.
 * var, let, const, or a formal.
 *)
function codegen_fixed_array_ident(n: const ^TNode): const ^TNode
begin
    var sym: const ^TSymbol = nil

    while n <> nil and n.kind == NODE_PAREN do
        n := n.paren.expr
    end
    if n == nil or n.kind <> NODE_IDENT or n.resolved_sym == nil then
        return nil
    end
    sym := n.resolved_sym
    if sym^.kind <> SYM_KIND_VAR and sym^.kind <> SYM_KIND_LET and
            sym^.kind <> SYM_KIND_CONST and sym^.kind <> SYM_KIND_PARAM then
        return nil
    end
    if codegen_fixed_array_count(sym^.symbol_type) < 0 then
        return nil
    end
    return n
end codegen_fixed_array_ident


(**
 * { name, N } for a whole array copied into a slice.
 * Nil dest means the caller already knows the left side is a slice.
 * The typedef name follows the source element. A CONST array is const.
 *)
export function codegen_try_emit_fixed_array(expr: const ^TNode, dest: const ^TType,
        ctx: CodegenContext): bool
begin
    var id: const ^TNode = nil
    var view: const ^TType = nil
    var elem: TType
    var n: int = 0
    var buf: array[128] of char
    var nlen: size_t = 0
    var decl: const ^TNode = nil

    if dest <> nil and codegen_slice_value_view(dest) == nil then
        return false
    end
    id := codegen_fixed_array_ident(expr)
    if id == nil or id.resolved_sym == nil then
        return false
    end
    view := codegen_param_array_view(id.resolved_sym^.symbol_type)
    if view == nil or view.element_type == nil then
        return false
    end
    n := codegen_fixed_array_count(id.resolved_sym^.symbol_type)
    memcpy(@elem, view.element_type, sizeof(TType))
    if view.is_const then
        elem.is_const := true
    end
    if id.resolved_sym^.kind == SYM_KIND_CONST then
        elem.is_const := true
    end
    decl := id.resolved_sym^.decl
    if id.resolved_sym^.kind == SYM_KIND_PARAM and decl <> nil and
            decl.kind == NODE_PARAM and decl.param.is_const then
        elem.is_const := true
    end
    nlen := codegen_slice_typedef_name(@elem, buf, sizeof(buf))
    dynbuf_append(ctx.out, "(")
    dynbuf_appendn(ctx.out, buf, nlen)
    dynbuf_append(ctx.out, "){")
    emit_let_ident(ctx.out, id)
    dynbuf_append(ctx.out, ", ")
    snprintf(buf, sizeof(buf), "((integer)%d)", n)
    dynbuf_append(ctx.out, buf)
    dynbuf_append(ctx.out, " }")
    return true
end codegen_try_emit_fixed_array


(*
 * >0 when this expression is stored in __tmc_svN.
 * A call, a field, or an index. A bare name is 0.
 *)
function codegen_slice_temp_id(n: const ^TNode): int
begin
    while n <> nil and n.kind == NODE_PAREN do
        n := n.paren.expr
    end
    if n == nil then
        return 0
    end
    if n.kind == NODE_CALL and n.call.slice_temp > 0 then
        return n.call.slice_temp
    end
    if n.kind == NODE_FIELD_ACCESS and n.field_access.slice_temp > 0 then
        return n.field_access.slice_temp
    end
    if n.kind == NODE_ARRAY_INDEX and n.array_index.slice_temp > 0 then
        return n.array_index.slice_temp
    end
    return 0
end codegen_slice_temp_id


recursive procedure codegen_emit_slice_value_member(actual: const ^TNode, member: const ^char,
        ctx: CodegenContext)
begin
    var id: const ^TNode = nil
    var call: const ^TNode = actual

    while call <> nil and call.kind == NODE_PAREN do
        call := call.paren.expr
    end
    if codegen_slice_temp_id(call) > 0 then
        if member == nil then
            fprintf(stderr, "codegen_emit_slice_value_member: slice value actual must be a variable\n")
            exit(1)
        end
        dynbuf_append(ctx.out, "__tmc_sv")
        codegen_emit_range_num(ctx, codegen_slice_temp_id(call))
        dynbuf_append(ctx.out, member)
        return
    end
    if call <> nil and call.kind == NODE_FIELD_ACCESS and
            call.field_access.is_slice_value then
        if member == nil then
            fprintf(stderr, "codegen_emit_slice_value_member: sice value actual must be a variable\n")
            exit(1)
        end
        codegen_common_expr(call, ctx)
        dynbuf_append(ctx.out, member)
        return
    end
    if call <> nil and call.kind == NODE_ARRAY_INDEX and
            call.array_index.slice_result then
        if member == nil then
            fprintf(stderr, "codegen_emit_slice_value_member: slice value actual must be a variable\n")
            exit(1)
        end
        codegen_common_expr(call, ctx)
        dynbuf_append(ctx.out, member)
        return
    end
    id := codegen_slice_value_ident(actual)
    if id == nil or member == nil then
        fprintf(stderr, "codegen_emit_slice_value_member: slice value actual must be a variable\n")
        exit(1)
    end
    emit_let_ident(ctx.out, id)
    dynbuf_append(ctx.out, member)
end codegen_emit_slice_value_member


(*
 * a[i..j], through parentheses. One leading @ is the same range.
 * The address is already @base[start], so that @ is not emitted.
 *)
function codegen_range_node(n: const ^TNode): const ^TNode
begin
    var d: const ^TNode = n

    while d <> nil and d.kind == NODE_PAREN do
        d := d.paren.expr
    end
    if d <> nil and d.kind == NODE_UNARY and d.unary.op == TOK_AT then
        d := d.unary.operand
        while d <> nil and d.kind == NODE_PAREN do
            d := d.paren.expr
        end
    end
    if d <> nil and d.kind == NODE_ARRAY_INDEX and
            (d.array_index.range_end <> nil or d.array_index.range_to_end) then
        return d
    end
    return nil
end codegen_range_node


procedure codegen_emit_range_num(ctx: CodegenContext, id: int)
begin
    var buf: array[16] of char

    snprintf(buf, sizeof(buf), "%d", id)
    dynbuf_append(ctx.out, buf)
end codegen_emit_range_num


(*
 * Last index of a[i..] or a[..]. The caller wraps this in the hi parens.
 * A string literal counts the trailing null, so the last index is sizeof - 2.
 * A named array[N], including a formal, uses the folded count. C decays
 * that formal to a pointer, and sizeof of the name would be the pointer.
 *)
recursive procedure codegen_emit_range_last(rng: const ^TNode, ctx: CodegenContext)
begin
    var base: const ^TNode = nil
    var id: const ^TNode = nil
    var sym: const ^TSymbol = nil
    var n: int = 0
    var tid: int = 0
    var buf: array[64] of char

    if rng == nil then
        fprintf(stderr, "ERROR: codegen_emit_range_last: omitted end has no base\n")
        exit(1)
    end
    base := rng.array_index.array_
    while base <> nil and base.kind == NODE_PAREN do
        base := base.paren.expr
    end
    if base == nil then
        fprintf(stderr, "ERROR: codegen_emit_range_last: omitted range has no base\n")
        exit(1)
    end
    if base.kind == NODE_LITERAL and base.token.kind == TOK_STRING then
        dynbuf_append(ctx.out, "((integer)sizeof(")
        codegen_common_emit_literal(base, ctx)
        dynbuf_append(ctx.out, ") - 2)")
        return
    end
    id := codegen_bare_slice_ident(base)
    if id <> nil and id.token.start <> nil and id.token.length > 0 then
        dynbuf_append(ctx.out, "(")
        dynbuf_appendn(ctx.out, id.token.start, id.token.length)
        dynbuf_append(ctx.out, "_length - 1)")
        return
    end
    tid := codegen_slice_temp_id(base)
    if tid > 0 then
        dynbuf_append(ctx.out, "(__tmc_sv")
        codegen_emit_range_num(ctx, tid)
        dynbuf_append(ctx.out, ".length - 1)")
        return
    end
    if codegen_slice_value_ident(base) <> nil or 
            codegen_slice_value_field(base) <> nil or
            codegen_slice_result_index(base) <> nil then
        dynbuf_append(ctx.out, "(")
        codegen_common_expr(base, ctx)
        dynbuf_append(ctx.out, ".length - 1)")
        return
    end
    if base.kind == NODE_IDENT and base.resolved_sym <> nil then
        sym := base.resolved_sym
        n := codegen_fixed_array_count(sym^.symbol_type)
        if n >= 0 then
            snprintf(buf, sizeof(buf), "((integer)%d) - 1", n)
            dynbuf_append(ctx.out, buf)
            return
        end
    end
    // Non-VLA sizeof does not evaluate the base. The pointer store does.
    dynbuf_append(ctx.out, "(((integer)(sizeof(")
    if rng.array_index.auto_deref then
        dynbuf_append(ctx.out, "*(")
    end
    codegen_common_expr(base, ctx)
    if rng.array_index.auto_deref then
        dynbuf_append(ctx.out, ")")
    end
    dynbuf_append(ctx.out, ") / sizeof((")
    if rng.array_index.auto_deref then
        dynbuf_append(ctx.out, "*(")
    end
    codegen_common_expr(base, ctx)
    if rng.array_index.auto_deref then
        dynbuf_append(ctx.out, ")")
    end
    dynbuf_append(ctx.out, ")[0]))) - 1)")
end codegen_emit_range_last


(*
 * Assign base, start, and end once, then the clamped length.
 * An omitted end uses 0 for a missing start and the last index for hi.
 * A slice base that is not a bare name is stored in __tmc_svN first.
 * The trailing comma sequences this before the call.
 *)
recursive procedure codegen_emit_range_setup(rng: const ^TNode, ctx: CodegenContext)
begin
    var id: int = 0
    var sv: int = 0

    if rng == nil or rng.array_index.range_id <= 0 then
        fprintf(stderr, "codegen_emit_range_setup: index range has no id\n")
        exit(1)
    end
    id := rng.array_index.range_id
    sv := codegen_slice_temp_id(rng.array_index.array_)
    if sv > 0 then
        dynbuf_append(ctx.out, "__tmc_sv")
        codegen_emit_range_num(ctx, sv)
        dynbuf_append(ctx.out, " = (")
        codegen_common_expr(rng.array_index.array_, ctx)
        dynbuf_append(ctx.out, "), ")
    end
    dynbuf_append(ctx.out, "__tmc_b")
    codegen_emit_range_num(ctx, id)
    dynbuf_append(ctx.out, " = (")
    if sv > 0 and rng.array_index.base_slice then
        dynbuf_append(ctx.out, "__tmc_sv")
        codegen_emit_range_num(ctx, sv)
        dynbuf_append(ctx.out, ".ptr")
    elsif rng.array_index.base_slice then
        codegen_common_expr(rng.array_index.array_, ctx)
        dynbuf_append(ctx.out, ".ptr")
    else
        if rng.array_index.auto_deref then
            dynbuf_append(ctx.out, "*(")
        end
        codegen_common_expr(rng.array_index.array_, ctx)
        if rng.array_index.auto_deref then
            dynbuf_append(ctx.out, ")")
        end
    end
    dynbuf_append(ctx.out, "), __tmc_lo")
    codegen_emit_range_num(ctx, id)
    dynbuf_append(ctx.out, " = (")
    if rng.array_index.index == nil then
        dynbuf_append(ctx.out, "0")
    else
        codegen_common_expr(rng.array_index.index, ctx)
    end
    dynbuf_append(ctx.out, "), __tmc_hi")
    codegen_emit_range_num(ctx, id)
    dynbuf_append(ctx.out, " = (")
    if rng.array_index.range_to_end then
        codegen_emit_range_last(rng, ctx)
    else
        codegen_common_expr(rng.array_index.range_end, ctx)
    end
    dynbuf_append(ctx.out, "), __tmc_n")
    codegen_emit_range_num(ctx, id)
    dynbuf_append(ctx.out, " = __tmodc_range_len(__tmc_lo")
    codegen_emit_range_num(ctx, id)
    dynbuf_append(ctx.out, ", __tmc_hi")
    codegen_emit_range_num(ctx, id)
    if rng.array_index.range_half then
        dynbuf_append(ctx.out, ", 0), ")
    else
        dynbuf_append(ctx.out, ", 1), ")
    end
end codegen_emit_range_setup


procedure codegen_emit_range_addr(rng: const ^TNode, ctx: CodegenContext)
begin
    var id: int = rng.array_index.range_id

    dynbuf_append(ctx.out, "((__tmc_n")
    codegen_emit_range_num(ctx, id)
    dynbuf_append(ctx.out, " == 0 && __tmc_lo")
    codegen_emit_range_num(ctx, id)
    dynbuf_append(ctx.out, " < 0) ? __tmc_b")
    codegen_emit_range_num(ctx, id)
    dynbuf_append(ctx.out, " : &__tmc_b")
    codegen_emit_range_num(ctx, id)
    dynbuf_append(ctx.out, "[__tmc_lo")
    codegen_emit_range_num(ctx, id)
    dynbuf_append(ctx.out, "])")
end codegen_emit_range_addr


(*
 * The range as one slice struct. Setup runs in the comma expression.
 * The address and the clamped length are the two words.
 *)
recursive procedure codegen_emit_range_value(rng: const ^TNode, ctx: CodegenContext)
begin
    var buf: array[128] of char
    var nlen: size_t = 0
    var id: int = 0

    if rng == nil or rng.array_index.range_id <= 0 or
            rng.array_index.range_elem == nil then
        fprintf(stderr, "codegen_emit_range_value: index range has no id\n")
        exit(1)
    end
    id := rng.array_index.range_id
    nlen := codegen_slice_typedef_name(rng.array_index.range_elem, buf, sizeof(buf))
    dynbuf_append(ctx.out, "(")
    codegen_emit_range_setup(rng, ctx)
    dynbuf_append(ctx.out, "(")
    dynbuf_appendn(ctx.out, buf, nlen)
    dynbuf_append(ctx.out, "){ ")
    codegen_emit_range_addr(rng, ctx)
    dynbuf_append(ctx.out, ", __tmc_n")
    codegen_emit_range_num(ctx, id)
    dynbuf_append(ctx.out, " })")
end codegen_emit_range_value


function codegen_call_has_slice_temp(n: const ^TNode): bool
begin
    var i: size_t = 0
    // var d: const ^TNode = nil

    if n == nil or n.kind <> NODE_CALL then
        return false
    end
    if codegen_slice_temp_id(n.call.receiver_expr) > 0 then
        return true
    end
    for i := 1 to n.call.argc do
        if codegen_slice_temp_id(n.call.args[i - 1]) > 0 then
            return true
        end
    end
    return false
end codegen_call_has_slice_temp


recursive procedure codegen_emit_slice_temp_setups(n: const ^TNode, ctx: CodegenContext)
begin
    var i: size_t = 0
    var d: const ^TNode = nil
    var id: int = 0

    d := n.call.receiver_expr
    while d <> nil and d.kind == NODE_PAREN do
        d := d.paren.expr
    end
    id := codegen_slice_temp_id(d)
    if id > 0 then
        dynbuf_append(ctx.out, "__tmc_sv")
        codegen_emit_range_num(ctx, id)
        dynbuf_append(ctx.out, " = ")
        codegen_common_expr(d, ctx)
        dynbuf_append(ctx.out, ", ")
    end
    for i := 1 to n.call.argc do
        d := n.call.args[i - 1]
        while d <> nil and d.kind == NODE_PAREN do
            d := d.paren.expr
        end
        id := codegen_slice_temp_id(d)
        if id > 0 then
            dynbuf_append(ctx.out, "__tmc_sv")
            codegen_emit_range_num(ctx, id)
            dynbuf_append(ctx.out, " = ")
            codegen_common_expr(d, ctx)
            dynbuf_append(ctx.out, ", ")
        end
    end
end codegen_emit_slice_temp_setups


recursive procedure codegen_emit_range_setups(n: const ^TNode, ctx: CodegenContext)
begin
    var i: size_t = 0
    var rng: const ^TNode = nil

    if n.call.receiver_expr <> nil then
        rng := codegen_range_node(n.call.receiver_expr)
        if rng <> nil then
            codegen_emit_range_setup(rng, ctx)
        end
    end
    for i := 1 to n.call.argc do
        rng := codegen_range_node(n.call.args[i - 1])
        if rng <> nil then
            codegen_emit_range_setup(rng, ctx)
        end
    end
end codegen_emit_range_setups


function codegen_call_has_range(n: const ^TNode): bool
begin
    var i: size_t = 0

    if n == nil or n.kind <> NODE_CALL then
        return false
    end
    if codegen_range_node(n.call.receiver_expr) <> nil then
        return true
    end
    for i := 1 to n.call.argc do
        if codegen_range_node(n.call.args[i - 1]) <> nil then
            return true
        end
    end
    return false
end codegen_call_has_range


(*
 * Hidden slice length after an actual. code > 0 is the folded bound.
 * code < 0 passes the actual formal's _length name. The leading comma
 * is included. code -3 passes the range temp __tmc_nN.
 * code -4 passes the slice variable's .length.
 * code -5 is the folded count 0.
 *)
recursive procedure codegen_emit_slice_stamp(actual: const ^TNode, code: int, ctx: CodegenContext)
begin
    var buf: array[64] of char
    var id: const ^TNode = nil
    var rng: const ^TNode = nil

    if code == 0 then
        return
    end
    dynbuf_append(ctx.out, ", ")
    if code == -3 then
        rng := codegen_range_node(actual)
        if rng == nil or rng.array_index.range_id <= 0 then
            dynbuf_append(ctx.out, "0")
            return
        end
        dynbuf_append(ctx.out, "__tmc_n")
        codegen_emit_range_num(ctx, rng.array_index.range_id)
        return
    end
    if code == -4 then
        codegen_emit_slice_value_member(actual, ".length", ctx)
        return
    end
    if code == -5 then
        dynbuf_append(ctx.out, "((integer)0)")
        return
    end
    if code < 0 then
        id := codegen_bare_slice_ident(actual)
        if id <> nil and id.token.start <> nil and id.token.length > 0 then
            dynbuf_appendn(ctx.out, id.token.start, id.token.length)
            dynbuf_append(ctx.out, "_length")
        else
            dynbuf_append(ctx.out, "0")
        end
        return
    end
    snprintf(buf, sizeof(buf), "((integer)%d)", code)
    dynbuf_append(ctx.out, buf)
end codegen_emit_slice_stamp


(*
 * One __tmpc_svN for a slice value evaluated once.
 * The space before the name keeps the typedef and the variable apart.
 *)
procedure codegen_declare_slice_temp(elem: const ^TType, id: int, ctx: CodegenContext)
begin
    var buf: array[128] of char
    var nlen: size_t = 0

    if elem == nil or id <= 0 then
        fprintf(stderr, "codegen_declare_slice_temp: slice temp has no element\n")
        exit(1)
    end
    nlen := codegen_slice_typedef_name(elem, buf, sizeof(buf))
    emit_indent(ctx.out, ctx.indent)
    dynbuf_appendn(ctx.out, buf, nlen)
    dynbuf_append(ctx.out, " __tmc_sv")
    codegen_emit_range_num(ctx, id)
    dynbuf_append(ctx.out, ";\n")
end codegen_declare_slice_temp


recursive procedure codegen_expr_range_decls(n: const ^TNode, ctx: CodegenContext)
begin
    var i: size_t = 0
    var id: int = 0

    if n == nil then
        return
    end
    if n.kind == NODE_ARRAY_INDEX then
        if n.array_index.range_id > 0 then
            if n.array_index.range_elem == nil then
                fprintf(stderr, "codegen_expr_range_decls: index range has no element type\n")
                exit(1)
            end
            id := n.array_index.range_id
            begin
                var bname: array[32] of char
                var blen: int = 0

                blen := snprintf(bname, sizeof(bname), "__tmc_b%d", id)
                if blen < 0 or (blen as size_t) >= sizeof(bname) then
                    fprintf(stderr, "codegen_expr_range_decls: range temp name exceeds %d\n", sizeof(bname))
                    exit(1)
                end
                emit_indent(ctx.out, ctx.indent)
                codegen_emit_slice_ptr_declarator(ctx.out, n.array_index.range_elem, 
                    bname, blen as size_t)
                dynbuf_append(ctx.out, ";\n")
            end
            emit_indent(ctx.out, ctx.indent)
            dynbuf_append(ctx.out, "integer __tmc_lo")
            codegen_emit_range_num(ctx, id)
            dynbuf_append(ctx.out, ";\n")
            emit_indent(ctx.out, ctx.indent)
            dynbuf_append(ctx.out, "integer __tmc_hi")
            codegen_emit_range_num(ctx, id)
            dynbuf_append(ctx.out, ";\n")
            emit_indent(ctx.out, ctx.indent)
            dynbuf_append(ctx.out, "integer __tmc_n")
            codegen_emit_range_num(ctx, id)
            dynbuf_append(ctx.out, ";\n")
        end
        if n.array_index.slice_temp > 0 then
            codegen_declare_slice_temp(n.array_index.slice_elem,
                n.array_index.slice_temp, ctx)
        end
        codegen_expr_range_decls(n.array_index.array_, ctx)
        codegen_expr_range_decls(n.array_index.index, ctx)
        codegen_expr_range_decls(n.array_index.range_end, ctx)
        return
    end

    switch n.kind of
        case NODE_PAREN:
            codegen_expr_range_decls(n.paren.expr, ctx)

        case NODE_CALL:
            if n.call.slice_temp > 0 then
                var ret: const ^TType = nil
                var view: const ^TType = nil

                if n.resolved_sym == nil then
                    fprintf(stderr, "codegen_expr_range_decls: slice call has no type\n")
                    exit(1)
                end
                ret := n.resolved_sym^.symbol_type
                view := codegen_slice_value_view(ret)
                if view == nil or view.element_type == nil then
                    fprintf(stderr, "codegen_expr_range_decls: slice call is not a slice value\n")
                    exit(1)
                end
                codegen_declare_slice_temp(view.element_type, n.call.slice_temp, ctx)
            end
            codegen_expr_range_decls(n.call.callee_expr, ctx)
            codegen_expr_range_decls(n.call.receiver_expr, ctx)
            for i := 1 to n.call.argc do
                codegen_expr_range_decls(n.call.args[i - 1], ctx)
            end

        case NODE_BINARY, NODE_ASSIGN, NODE_INC, NODE_DEC:
            codegen_expr_range_decls(n.binary.left, ctx)
            codegen_expr_range_decls(n.binary.right, ctx)

        case NODE_UNARY:
            codegen_expr_range_decls(n.unary.operand, ctx)

        case NODE_CAST:
            codegen_expr_range_decls(n.cast_expr.expr, ctx)

        case NODE_TERNARY:
            codegen_expr_range_decls(n.ternary.cond, ctx)
            codegen_expr_range_decls(n.ternary.then_expr, ctx)
            codegen_expr_range_decls(n.ternary.else_expr, ctx)

        case NODE_FIELD_ACCESS:
            if n.field_access.slice_temp > 0 then
                codegen_declare_slice_temp(n.field_access.slice_elem,
                    n.field_access.slice_temp, ctx)
            end
            codegen_expr_range_decls(n.field_access.record_, ctx)

        case NODE_SIZEOF, NODE_COUNTOF:
            if not n.sizeof_expr.is_type then
                codegen_expr_range_decls(n.sizeof_expr.target.designator, ctx)
            end
        else:
    end
end codegen_expr_range_decls


(**
 * Temps for ranges evalutated by this statement. Nested statement bodies
 * declare their own when they are emitted.
 *)
export procedure codegen_stmt_range_decls(n: const ^TNode, ctx: CodegenContext)
begin
    var i: size_t = 0
    var e: const ^TNode = nil

    if n == nil then
        return
    end

    switch n.kind of
        case NODE_EXPR_STMT:
            codegen_expr_range_decls(n.expr_stmt.expr, ctx)

        case NODE_ASSIGN, NODE_INC, NODE_DEC:
            codegen_expr_range_decls(n, ctx)

        case NODE_RETURN:
            codegen_expr_range_decls(n.ret.expr, ctx)

        case NODE_ASSERT:
            codegen_expr_range_decls(n.assert_stmt.condition, ctx)
            codegen_expr_range_decls(n.assert_stmt.const_expr, ctx)

        case NODE_IF:
            codegen_expr_range_decls(n.if_stmt.cond, ctx)
            e := n.if_stmt.elsif_
            while e <> nil do
                codegen_expr_range_decls(e.if_stmt.cond, ctx)
                e := e.if_stmt.elsif_
            end

        case NODE_WHILE:
            codegen_expr_range_decls(n.while_stmt.cond, ctx)
            codegen_expr_range_decls(n.while_stmt.bound_expr, ctx)
            for i := 1 to n.while_stmt.invariant_count do
                codegen_expr_range_decls(n.while_stmt.invariants[i - 1], ctx)
            end

        case NODE_FOR:
            codegen_expr_range_decls(n.for_stmt.start_, ctx)
            codegen_expr_range_decls(n.for_stmt.end_, ctx)
            for i := 1 to n.for_stmt.invariant_count do
                codegen_expr_range_decls(n.for_stmt.invariants[i - 1], ctx)
            end

        case NODE_REPEAT_UNTIL:
            codegen_expr_range_decls(n.repeat_until.cond, ctx)
            codegen_expr_range_decls(n.repeat_until.bound_expr, ctx)
            for i := 1 to n.repeat_until.invariant_count do
                codegen_expr_range_decls(n.repeat_until.invariants[i - 1], ctx)
            end

        case NODE_LOOP:
            codegen_expr_range_decls(n.loop_stmt.bound_expr, ctx)
            for i := 1 to n.loop_stmt.invariant_count do
                codegen_expr_range_decls(n.loop_stmt.invariants[i - 1], ctx)
            end

        case NODE_SWITCH:
            codegen_expr_range_decls(n.switch_stmt.expr, ctx)

        case NODE_VAR_DECL, NODE_CONST_DECL, NODE_LET_DECL:
            for i := 1 to n.var_decl.count do
                if n.var_decl.items[i - 1] <> nil then
                    codegen_expr_range_decls(n.var_decl.items[i - 1]^.var_item.initializer, ctx)
                end
            end

        case NODE_BLOCK:
            for i := 1 to n.block.require_count do
                codegen_expr_range_decls(n.block.requires[i - 1], ctx)
            end
            for i := 1 to n.block.ensure_count do
                codegen_expr_range_decls(n.block.ensures[i - 1], ctx)
            end

        else:
    end
end codegen_stmt_range_decls


recursive function codegen_tree_has_range(n: const ^TNode): bool
begin
    var i: size_t = 0

    if n == nil then
        return false
    end
    if n.kind == NODE_ARRAY_INDEX and
            (n.array_index.range_end <> nil or n.array_index.range_to_end) then
        return true
    end
    switch n.kind of
        case NODE_PROGRAM:
            for i := 1 to n.program_decl.count do
                if codegen_tree_has_range(n.program_decl.decls[i - 1]) then
                    return true
                end
            end
            return codegen_tree_has_range(n.program_decl.block)

        case NODE_PROC_DECL, NODE_FUNC_DECL:
            return codegen_tree_has_range(n.proc_decl.body)

        case NODE_BLOCK:
            for i := 1 to n.block.count do
                if codegen_tree_has_range(n.block.stmts[i - 1]) then
                    return true
                end
            end
            for i := 1 to n.block.require_count do
                if codegen_tree_has_range(n.block.requires[i - 1]) then
                    return true
                end
            end
            for i := 1 to n.block.ensure_count do
                if codegen_tree_has_range(n.block.ensures[i - 1]) then
                    return true
                end
            end
            return false

        case NODE_IF:
            if codegen_tree_has_range(n.if_stmt.cond) or
                    codegen_tree_has_range(n.if_stmt.then_) or
                    codegen_tree_has_range(n.if_stmt.else_) then
                return true
            end
            return codegen_tree_has_range(n.if_stmt.elsif_)

        case NODE_WHILE:
            if codegen_tree_has_range(n.while_stmt.cond) or
                    codegen_tree_has_range(n.while_stmt.body) then
                return true
            end
            return codegen_tree_has_range(n.while_stmt.bound_expr)

        case NODE_FOR:
            if codegen_tree_has_range(n.for_stmt.start_) or
                    codegen_tree_has_range(n.for_stmt.end_) or
                    codegen_tree_has_range(n.for_stmt.body) then
                return true
            end
            return false

        case NODE_REPEAT_UNTIL:
            if codegen_tree_has_range(n.repeat_until.body) or
                    codegen_tree_has_range(n.repeat_until.cond) then
                return true
            end
            return false

        case NODE_LOOP:
            return codegen_tree_has_range(n.loop_stmt.body)

        case NODE_SWITCH:
            if codegen_tree_has_range(n.switch_stmt.expr) or
                    codegen_tree_has_range(n.switch_stmt.else_body) then
                return true
            end
            for i := 1 to n.switch_stmt.case_count do
                if n.switch_stmt.cases[i - 1] <> nil and
                        codegen_tree_has_range(n.switch_stmt.cases[i - 1]^.body) then
                    return true
                end
            end
            return false

        case NODE_RETURN:
            return codegen_tree_has_range(n.ret.expr)

        case NODE_EXPR_STMT:
            return codegen_tree_has_range(n.expr_stmt.expr)

        case NODE_ASSIGN, NODE_INC, NODE_DEC, NODE_BINARY:
            if codegen_tree_has_range(n.binary.left) or
                    codegen_tree_has_range(n.binary.right) then
                return true
            end
            return false

        case NODE_UNARY:
            return codegen_tree_has_range(n.unary.operand)

        case NODE_ASSERT:
            if codegen_tree_has_range(n.assert_stmt.condition) or
                    codegen_tree_has_range(n.assert_stmt.const_expr) then
                return true
            end
            return false

        case NODE_VAR_DECL, NODE_CONST_DECL, NODE_LET_DECL:
            for i := 1 to n.var_decl.count do
                if n.var_decl.items[i - 1] <> nil and
                        codegen_tree_has_range(n.var_decl.items[i - 1]^.var_item.initializer) then
                    return true
                end
            end
            return false

        case NODE_CALL:
            if codegen_tree_has_range(n.call.callee_expr) or
                    codegen_tree_has_range(n.call.receiver_expr) then
                return true
            end
            for i := 1 to n.call.argc do
                if codegen_tree_has_range(n.call.args[i - 1]) then
                    return true
                end
            end
            return false

        case NODE_PAREN:
            return codegen_tree_has_range(n.paren.expr)

        case NODE_ARRAY_INDEX:
            if codegen_tree_has_range(n.array_index.array_) or
                    codegen_tree_has_range(n.array_index.index) or
                    codegen_tree_has_range(n.array_index.range_end) then
                return true
            end
            return false

        case NODE_FIELD_ACCESS:
            return codegen_tree_has_range(n.field_access.record_)

        case NODE_CAST:
            return codegen_tree_has_range(n.field_access.record_)

        case NODE_TERNARY:
            if codegen_tree_has_range(n.ternary.cond) or
                    codegen_tree_has_range(n.ternary.then_expr) or
                    codegen_tree_has_range(n.ternary.else_expr) then
                return true
            end
            return false

        else:
            return false
    end
end codegen_tree_has_range


export function codegen_unit_has_range(n: const ^TNode): bool
begin
    return codegen_tree_has_range(n)
end codegen_unit_has_range


export procedure codegen_emit_range_helper(ctx: CodegenContext)
begin
    dynbuf_append(ctx.out, "static integer __tmodc_range_len(integer lo, integer hi, integer incl)\n")
    dynbuf_append(ctx.out, "{\n")
    dynbuf_append(ctx.out, "    integer n;\n")
    dynbuf_append(ctx.out, "\n")
    dynbuf_append(ctx.out, "    n = hi - lo + incl;\n")
    dynbuf_append(ctx.out, "    if (n < 0) {\n")
    dynbuf_append(ctx.out, "        n = 0;\n")
    dynbuf_append(ctx.out, "    }\n")
    dynbuf_append(ctx.out, "    return n;\n")
    dynbuf_append(ctx.out, "}\n\n")
end codegen_emit_range_helper


(**
 * Emit type specifier (for typedef, function returns, parameters, etc.)
 * Supports: normal types, open arrays T[], fixed arrays T[N]. If type is an array
 * it needs the name of an identifier associated with the type as array information
 * will be declared after the identifier name. If name = nil or len = 0, then array
 * information will collaps into just a '*' after the type name.
 * New Parameter Passing Model:
 *  - VAR   -> T*
 *  - REF   -> T*
 *  - CONST -> const T* (or const T for small types)
 *  - default -> T (or const T* for aggregates)
 *
 * @param out = output buffer
 * @param t = TType to generate code for
 * @param name = name of the identifier associated with type. Needed for arrays
 * @param len = length of the name.
 *)
export recursive procedure emit_type_specifier(out: pDynBuf, t: const ^TType, 
            name: const ^char, length: size_t,
            is_param: bool, is_var: bool, is_ref: bool, is_const: bool)
begin
    var ty: const ^TType = t
    var decay: bool = false

    if ty == nil then
        dynbuf_append(out, "int ")
        if name <> nil and length > 0 then
            dynbuf_appendn(out, name, length)
        end
        return
    end

    // VAR/REF of a named array alias decays like the written array.
    if is_param and (is_var or is_ref) then
        var view: const ^TType = codegen_param_array_view(ty)
        if view <> nil then
            ty := view
        end
    end

    // Decayed array parameter, not VAR or REF. The element call writes
    // one pointee const. A prefix here is a second const.
    if is_param and not (is_var or is_ref) and ty.is_array and
            ty.element_type <> nil and not ty.is_pointer then
        if not (ty.is_slice and codegen_slice_elem_one(ty.element_type) and
                ty.element_type.is_array) then
            decay := true
        end
    end

    // Parameter qualifiers take precedence
    if (is_const or ty.is_const) and not decay then
        if not (is_param and (is_var or is_ref)) then
            dynbuf_append(out, "const ")
        end
    end

    // Base type. Full support for nested arrays (ARRAY[N] OF ... and [N])
    // Pointer-to-array (^array[N] of T): both flags on one TType.
    // Must not take array decay (params) or emit_array_type (T name[N]).
    // C: T (*name)[N]. Open N => T (*name)[]. Named ^Vector3 is not this
    // arm (is_pointer only on the use type -> Vector3 *p below).
    // v1: element is a leaf (integer, struct name), not a nested array.
    if ty.is_array and ty.element_type <> nil and ty.is_pointer then
        var buf: array[32] of char

        emit_type_leaf_name(out, ty.element_type)
        dynbuf_append(out, " (*")
        if name <> nil and length > 0 then
            dynbuf_appendn(out, name, length)
        end
        dynbuf_append(out, ")")
        dynbuf_append_char(out, '[')
        if ty.array_size > 0 then
            snprintf(buf, sizeof(buf), "%zu", ty.array_size)
            dynbuf_append(out, buf)
        end
        dynbuf_append_char(out, ']')
        return
    end

    if ty.is_array and ty.element_type <> nil then
        if is_param and ty.is_slice and not ty.is_pointer and
                codegen_slice_elem_one(ty.element_type) and
                ty.element_type.is_array then
            codegen_emit_slice_ptr_declarator(out, ty.element_type, name, length)
            return
        end
        if is_param then
            var pointee_const: bool = is_const
            
            // Parameters: array decay to pointer (C standard).
            // Fold a const parameter or a const array into that one call.
            if decay then
                pointee_const := is_const or ty.is_const
            end
            emit_type_specifier(out, ty.element_type, nil, 0, true, false, false, pointee_const)
            dynbuf_append_char(out, '*')        // ensure pointer

            if name <> nil and length > 0 then
                dynbuf_append_char(out, ' ')
                dynbuf_appendn(out, name, length)
            end
        else
            // Typedefs / variable declarations: emit full C array syntax
            emit_array_type(out, ty, name, length)
            return      // recursion already emitted everything.
        end
        return
    end

    // Normal non-array type (pointer, named type, etc.)
    if ty.is_pointer then
        if ty.name <> nil and ty.name_len > 0 then
            emit_type_leaf_name(out, ty)
        else
            dynbuf_append(out, "void")
        end
        dynbuf_append_char(out, '*')
    else
        emit_type_leaf_name(out, ty)
    end

    // VAR/REF on a non-pointer T => T* (alias / reference to value).
    // REF on ^T => leave as T* (pointer by value; no rebind of caller's pointer).
    // VAR on ^T => T** so p := nil can rebind the caller's pointer variable.
    if is_param and (is_var or is_ref) and not ty.is_pointer then
        dynbuf_append_char(out, '*')
    elsif is_param and is_var and ty.is_pointer then
        dynbuf_append_char(out, '*')        // T** for VAR p: ^T
    end

    if name <> nil and length > 0 then
        dynbuf_append_char(out, ' ')
        dynbuf_appendn(out, name, length)
    end
end emit_type_specifier


(**
 * Emit parameter list
 *)
export procedure emit_param_list(out: pDynBuf, params: ^pNode, count: size_t, is_parameter: bool,
        has_ellipsis: bool)
begin
    var i: size_t = 0

    // Parameter list
    dynbuf_append(out, "(")

    if params <> nil and count > 0 then
        for i := 1 to count do
            var param: const ^TNode = params[i-1]
            if i > 1 then
                dynbuf_append(out, ", ")
            end

            emit_type_specifier(out, 
                param.param.param_type,
                param.param.name,
                param.param.name_len,
                is_parameter,
                param.param.is_var,
                param.param.is_ref,
                param.param.is_const)
            if is_parameter and param.param.name <> nil and
                    codegen_type_is_open_slice(param.param.param_type) then
                dynbuf_append(out, ", integer ")
                dynbuf_appendn(out, param.param.name, param.param.name_len)
                dynbuf_append(out, "_length")
            end
        end
        if has_ellipsis then
            dynbuf_append(out, ", ...")
        end
    else
        dynbuf_append(out, "void")      // no parameters
    end

    dynbuf_append(out, ")")
end emit_param_list


(** 
 * Emit a full variable declaration (name + array brackets in correct position)
 * Example bool is_prime[101] = {0}
 *)
export procedure emit_var_decl(out: pDynBuf, name: const ^char, name_len: size_t, t: const ^TType)
begin
    if t == nil then
        dynbuf_append(out, "int ")
        dynbuf_appendn(out, name, name_len)
        return
    end

    emit_type_specifier(out, t, name, name_len, false, false, false, false)
end emit_var_decl


(*
 * LET binding spelling: name_l{line}_c{column}. Writes buf and returns
 * the length. Exits when the name does not fit.
 *)
function format_let_binding_name(buf: ^char, buf_len: size_t,
        name: const ^char, name_len: size_t,
        binding_decl: const ^TNode): size_t
begin
    var n: int = 0

    n := snprintf(buf, buf_len, "%.*s_l%d_c%d",
        name_len as int, name,
        binding_decl.token.line, binding_decl.token.column)
    if n < 0 or (n as size_t) >= buf_len then
        fprintf(stderr, "format_let_binding_name: binding name exceeds %zu\n", buf_len)
        exit(1)
    end
    return n as size_t
end format_let_binding_name


(**
 * Emit a LET binding name: name_l{line}_c{col}
 * binding_decl is the NODE_LET_ITEM (sym-decl or let item node).
 *)
export procedure emit_let_binding_name(out: pDynBuf, name: const ^char, name_len: size_t, 
        binding_decl: const ^TNode)
begin
    var buf: array[512] of char
    var n: size_t = 0

    if out == nil or name == nil or name_len == 0 or binding_decl == nil then
        return
    end

    n := format_let_binding_name(buf, sizeof(buf), name, name_len, binding_decl)
    dynbuf_appendn(out, buf, n)
end emit_let_binding_name


(**
 * LET of an anonymous array. The mangled name sites inside the declarator:
 * integer row_l8_c5[3]. A named alias such as Vector3 uses emit_let_binding_name.
 *)
export procedure emit_let_value_array(out: pDynBuf, ty: const ^TType,
        binding_decl: const ^TNode)
begin
    var buf: array[512] of char
    var n: size_t = 0

    if out == nil or ty == nil or binding_decl == nil or
            binding_decl.var_item.name == nil or
            binding_decl.var_item.name_len == 0 then
        return
    end

    n := format_let_binding_name(buf, sizeof(buf),
        binding_decl.var_item.name,
        binding_decl.var_item.name_len,
        binding_decl)
    emit_array_type(out, ty, buf, n)
end emit_let_value_array


(*
 * Codegen_param_is_by_ref
 *)
function codegen_param_is_by_ref(param_decl: const ^TNode): bool
begin
    if param_decl == nil or param_decl.kind <> NODE_PARAM then
        return false
    end
    return param_decl.param.is_var or param_decl.param.is_ref
end codegen_param_is_by_ref


(*
 * True when C formal is T* alias of value T (not when formal type is already ^U).
 *)
function codegen_param_needs_pointee_load(param_decl: const ^TNode): bool
begin
    var ty: const ^TType

    if not codegen_param_is_by_ref(param_decl) then
        return false
    end
    ty := param_decl.param.param_type
    if ty == nil then
        return false
    end

    // Open array already decays to pointer; use name as pointer
    if codegen_param_array_view(ty) <> nil then
        return false
    end

    // REF/VAR on non-pointer T => (*p). REF on ^T => p. VAR on ^T => (*p) is T*.
    if ty.is_pointer then
        return param_decl.param.is_var          // only VAR ^T uses (*p) as T*
    end
    return true         // VAR/REF T
end codegen_param_needs_pointee_load


(*
 * Formal for call arg index (0-based). Instance sugar: receiver is formal 0,
 * so args[i] maps to formals[i + 1].
 *)
function codegen_call_formal_for_arg(call: const ^TNode, arg_index: size_t): const ^TNode
begin
    var decl: const ^TNode
    var pl: const ^TNode
    var fi: size_t

    if call == nil or call.resolved_sym == nil or call.resolved_sym^.decl == nil then
        return nil
    end
    decl := call.resolved_sym^.decl
    if decl.kind <> NODE_PROC_DECL and decl.kind <> NODE_FUNC_DECL then
        return nil
    end
    pl := decl.proc_decl.params
    if pl == nil or pl.kind <> NODE_PARAM_LIST or pl.param_list.params == nil then
        return nil
    end
    fi := arg_index
    if call.call.receiver_expr <> nil then
        fi := arg_index + 1
    end
    if fi >= pl.param_list.count then
        return nil
    end
    return pl.param_list.params[fi]
end codegen_call_formal_for_arg


(*
 * codgen_call_formal_receiver
 *)
function codegen_call_formal_receiver(call: const ^TNode): const ^TNode
begin
    var decl: const ^TNode
    var pl: const ^TNode

    if call == nil or call.call.receiver_expr == nil then
        return nil
    end
    if call.resolved_sym == nil or call.resolved_sym^.decl == nil then
        return nil
    end
    decl := call.resolved_sym^.decl
    if decl.kind <> NODE_PROC_DECL and decl.kind <> NODE_FUNC_DECL then
        return nil
    end
    pl := decl.proc_decl.params
    if pl == nil or pl.kind <>  NODE_PARAM_LIST or pl.param_list.count == 0 then
        return nil
    end
    return pl.param_list.params[0]
end codegen_call_formal_receiver


(*
 * True when this actual should be emitted with a leading '&' for a VAR/REF formal
 *)
function codegen_args_needs_address(formal: const ^TNode, arg: const ^TNode): bool
begin
    var ty: const ^TType

    if formal == nil or arg == nil or formal.kind <> NODE_PARAM then
        return false
    end

    // Already address-of (@x => &x).
    if arg.kind == NODE_UNARY and arg.unary.op == TOK_AT then
        return false
    end
    if not codegen_param_is_by_ref(formal) then
        return false
    end
    ty := formal.param.param_type
    if ty == nil then
        return false
    end
    if codegen_param_array_view(ty) <> nil then
        return false
    end
    if ty.is_pointer then
        // VAR p: ^T => T**; need &ptr_var. REF p: ^T => T*; pass pointer as-is.
        return formal.param.is_var
    end

    // VAR/REF p: T => T*; need &value
    return true
end codegen_args_needs_address


(*
 * codegen_emit_call_arg_deref
 *)
recursive procedure codegen_emit_call_arg_deref(formal: const ^TNode, arg: const ^TNode,
        auto_deref: bool, base_depth: size_t, ctx: CodegenContext)
begin
    var need_addr: bool
    var wrap: bool
    var i: size_t
    var rng: const ^TNode = nil

    rng := codegen_range_node(arg)
    if rng <> nil then
        codegen_emit_range_addr(rng, ctx)
        return
    end

    need_addr := codegen_args_needs_address(formal, arg)
    // ^Owner on an ancestor: address of the base. VAR is rejected earlier.
    if not need_addr and base_depth > 0 and formal <> nil and
            formal.kind == NODE_PARAM and formal.param.param_type <> nil and
            formal.param.param_type^.is_pointer and not formal.param.is_var then
        need_addr := true
    end
    wrap := need_addr and (auto_deref or base_depth > 0)

    if need_addr then
        dynbuf_append_char(ctx.out, '&')
    end
    if wrap then
        dynbuf_append_char(ctx.out, '(')
    end
    if auto_deref then
        dynbuf_append(ctx.out, "(*")
    end
    codegen_common_expr(arg, ctx)
    if auto_deref then
        dynbuf_append_char(ctx.out, ')')
    end
    for i := 1 to base_depth do
        dynbuf_append(ctx.out, ".base")
    end
    if wrap then
        dynbuf_append_char(ctx.out, ')')
    end
end codegen_emit_call_arg_deref


(**
 * True for a folded integer declaration CONST.
 * An enumeration constant keeps its C name.
 *)
export function codegen_const_is_value(n: const ^TNode): bool
begin
    if n == nil or n.resolved_sym == nil then
        return false
    end
    if n.resolved_sym^.kind <> SYM_KIND_CONST then
        return false
    end
    if n.resolved_sym^.decl <> nil and n.resolved_sym^.decl^.kind == NODE_ENUM_ITEM then
        return false
    end
    return n.resolved_sym^.has_const_value
end codegen_const_is_value


procedure codegen_emit_const_value(out: pDynBuf, value: integer)
begin
    var buf: array[32] of char

    if value < 0 then
        dynbuf_append_char(out, '(')
    end
    snprintf(buf, sizeof(buf), "%d", value as int)
    dynbuf_append(out, buf)
    if value < 0 then
        dynbuf_append_char(out, ')')
    end
end codegen_emit_const_value


(**
 * Emit an identifier expression (mangles LET uses via resolved_sym).
 *)
export procedure emit_let_ident(out: pDynBuf, n: const ^TNode)
begin
    if n == nil or out == nil then
        return
    end
    if codegen_const_is_value(n) then
        codegen_emit_const_value(out, n.resolved_sym^.const_value)
        return
    end

    if n.resolved_sym <> nil and n.resolved_sym^.kind == SYM_KIND_LET and
            n.resolved_sym^.decl <> nil then
        emit_let_binding_name(out, n.resolved_sym^.name,
            n.resolved_sym^.name_len,
            n.resolved_sym^.decl)
    elsif n.resolved_sym <> nil and n.resolved_sym^.kind == SYM_KIND_PARAM and
            codegen_param_needs_pointee_load(n.resolved_sym^.decl) then
        // VAR/REF formal is T* in C; surface name is the pointee.
        dynbuf_append(out, "(*")
        dynbuf_appendn(out, n.token.start, n.token.length)
        dynbuf_append_char(out, ')')
    elsif n.resolved_sym <> nil and n.resolved_sym^.c_name <> nil and
            n.resolved_sym^.c_name_len > 0 then
        dynbuf_appendn(out, n.resolved_sym^.c_name, n.resolved_sym^.c_name_len)
    elsif n.token.length > 0 and n.token.start <> nil then
        dynbuf_appendn(out, n.token.start, n.token.length)
    end
end emit_let_ident


(**
 * True when this TYPE is emitted in the header (for_header) or in the .c.
 * Matches the historical split: exported types go to the header, and a
 * non-exported portable rebind (integer / cardinal / real / string) does too.
 *)
export function codegen_type_in_file(n: const ^TNode, for_header: bool): bool
begin
    if n == nil or n.kind <> NODE_TYPE_DECL then
        return false
    end
    if for_header then
        if n.type_decl.is_exported then
            return true
        end
        if n.type_decl.is_forward or n.type_decl.is_extern then
            return false
        end
        if n.type_decl.name <> nil and
                type_is_portable_rebindable(n.type_decl.name, n.type_decl.name_len) then
            return true
        end
        return false
    end
    return not n.type_decl.is_exported
end codegen_type_in_file


(**
 * A declaration that can use a type name. The type-order preamble runs
 * just before the first one, after any leading imports and comments.
 *)
export function codegen_decl_opens_type_order(n: const ^TNode): bool
begin
    if n == nil then
        return false
    end
    if n.kind == NODE_TYPE_DECL or n.kind == NODE_PROC_DECL or
            n.kind == NODE_FUNC_DECL or n.kind == NODE_VAR_DECL or
            n.kind == NODE_CONST_DECL or n.kind == NODE_LET_DECL or
            n.kind == NODE_DEFINE then
        return true
    end
    return false
end codegen_decl_opens_type_order


function codegen_names_equal(a: const ^char, a_len: size_t,
        b: const ^char, b_len: size_t): bool
begin
    if a == nil or b == nil or a_len <> b_len then
        return false
    end
    return memcmp(a, b, a_len) == 0
end codegen_names_equal


(*
 * Pointer alias: type P = ^Target. Not opaque, not an array, not a
 * struct, union, enum, method type, FORWARD, or extern.
 * The pointee name is defined_type.name (the name as written).
 *)
function codegen_type_is_pointer_alias(n: const ^TNode): bool
begin
    var dt: const ^TType = nil

    if n == nil or n.kind <> NODE_TYPE_DECL then
        return false
    end
    if n.type_decl.is_forward or n.type_decl.is_extern then
        return false
    end
    if n.type_decl.struct_body <> nil or n.type_decl.enum_type <> nil or
            n.type_decl.method_type <> nil then
        return false
    end
    dt := n.type_decl.defined_type
    if dt == nil or dt.is_opaque or dt.is_array or not dt.is_pointer then
        return false
    end
    if dt.name == nil or dt.name_len == 0 then
        return false
    end
    return true
end codegen_type_is_pointer_alias


(*
 * This file defines a struct or union body with this typedef name.
 *)
function codegen_file_has_aggregate_body(prog: const ^TNode, for_header: bool,
        name: const ^char, name_len: size_t): bool
begin
    var i: size_t = 0
    var d: const ^TNode = nil

    if prog == nil or prog.kind <> NODE_PROGRAM or prog.program_decl.decls == nil then
        return false
    end
    if name == nil or name_len == 0 then
        return false
    end
    for i := 1 to prog.program_decl.count do
        d := prog.program_decl.decls[i - 1]
        if not codegen_type_in_file(d, for_header) then
            continue
        end
        if d.type_decl.struct_body == nil or d.type_decl.is_extern then
            continue
        end
        if codegen_names_equal(d.type_decl.name, d.type_decl.name_len, name, name_len) then
            return true
        end
    end
    return false
end codegen_file_has_aggregate_body

(*
 * An incomplete struct or union tag in this file is enough for a pointer.
 *)
function codegen_aggregate_tag_ready(prog: const ^TNode, for_header: bool,
        name: const ^char, name_len: size_t): bool
begin
    var i: size_t = 0
    var d: const ^TNode = nil

    if prog == nil or prog.kind <> NODE_PROGRAM or prog.program_decl.decls == nil then
        return false
    end
    for i := 1 to prog.program_decl.count do
        d := prog.program_decl.decls[i - 1]
        if not codegen_type_in_file(d, for_header) then
            continue
        end
        if d.type_decl.is_extern then
            continue
        end
        if not codegen_names_equal(d.type_decl.name, d.type_decl.name_len, name, name_len) then
            continue
        end
        if d.type_decl.struct_body <> nil or d.type_decl.is_forward then
            return true
        end
    end
    return false
end codegen_aggregate_tag_ready


(* 
 * The written pointee is a C type already: a builtin, an import, an
 * incomplete aggregate in this file, or a typedef this file has emitted.
 *)
function codegen_pointee_ready(prog: const ^TNode, decl: const ^TNode,
        for_header: bool, flags: ^bool, cap: size_t): bool
begin
    var pname: const ^char = nil
    var plen: size_t = 0
    var i: size_t = 0
    var d: const ^TNode = nil
    var blocked: bool = false
    var dt: const ^TType = nil

    if decl == nil or decl.type_decl.defined_type == nil or flags == nil then
        return false
    end
    dt := decl.type_decl.defined_type
    pname := dt.name
    plen := dt.name_len
    if codegen_aggregate_tag_ready(prog, for_header, pname, plen) then
        return true
    end
    if prog == nil or prog.program_decl.decls == nil then
        return true
    end
    for i := 1 to prog.program_decl.count do
        if i - 1 >= cap then
            return false
        end
        d := prog.program_decl.decls[i - 1]
        if not codegen_type_in_file(d, for_header) then
            continue
        end
        if not codegen_names_equal(d.type_decl.name, d.type_decl.name_len, pname, plen) then
            continue
        end
        if d.type_decl.is_extern and not d.type_decl.is_extern_struct then
            continue
        end
        if flags[i - 1] then
            return true
        end
        blocked := true
    end
    return not blocked
end codegen_pointee_ready


procedure codegen_append_c_name(out: pDynBuf, n: const ^TNode,
        fallback: const ^char, fallback_len: size_t)
begin
    if n <> nil and n.resolved_sym <> nil and
            n.resolved_sym^.c_name <> nil and n.resolved_sym^.c_name_len > 0 then
        dynbuf_appendn(out, n.resolved_sym^.c_name, n.resolved_sym^.c_name_len)
    else
        dynbuf_appendn(out, fallback, fallback_len)
    end
end codegen_append_c_name


procedure codegen_emit_incomplete(ctx: CodegenContext, for_header: bool,
        is_union: bool, name: const ^char, name_len: size_t)
begin
    if ctx.out == nil or name == nil or name_len == 0 then
        return
    end
    if for_header then
        emit_indent(ctx.out, ctx.indent)
        dynbuf_append(ctx.out, "/* == TYPE EXPORT ==== */\n")
    end
    emit_indent(ctx.out, ctx.indent)
    if is_union then
        dynbuf_append(ctx.out, "typedef union ")
    else
        dynbuf_append(ctx.out, "typedef struct ")
    end
    dynbuf_appendn(ctx.out, name, name_len)
    dynbuf_append_char(ctx.out, ' ')
    dynbuf_appendn(ctx.out, name, name_len)
    dynbuf_append(ctx.out, ";\n")
    if for_header then
        dynbuf_append_char(ctx.out, '\n')
    end
end codegen_emit_incomplete


procedure codegen_emit_alias(n: const ^TNode, ctx: CodegenContext, for_header: bool)
begin
    if for_header then
        emit_indent(ctx.out, ctx.indent)
        dynbuf_append(ctx.out, "/* == TYPE EXPORT == */\n")
    end
    codegen_common_type_decl(n, ctx)
    if for_header then
        dynbuf_append_char(ctx.out, '\n')
    end
end codegen_emit_alias


(*
 * Emit pointer aliases whose pointee is ready, in source order.
 * Repeat so type pp = ^p follows type p=^T.
 *)
procedure codegen_flush_pointer_aliases(prog: const ^TNode, ctx: CodegenContext,
        for_header: bool, flags: ^bool, cap: size_t)
begin
    var wave: size_t = 0
    var i: size_t = 0
    var count: size_t = 0
    var progress: bool = false
    var d: const ^TNode = nil

    if prog == nil or prog.kind <> NODE_PROGRAM or prog.program_decl.decls == nil then
        return
    end
    if flags == nil then
        return
    end
    count := prog.program_decl.count
    for wave := 1 to count do
        progress := false
        for i := 1 to count do
            if i - 1 >= cap then
                return
            end
            d := prog.program_decl.decls[i - 1]
            if not codegen_type_in_file(d, for_header) then
                continue
            end
            if not codegen_type_is_pointer_alias(d) then
                continue
            end
            if flags[i - 1] then
                continue
            end
            if not codegen_pointee_ready(prog, d, for_header, flags, cap) then
                continue
            end
            codegen_emit_alias(d, ctx, for_header)
            flags[i - 1] := true
            progress := true
        end
        if not progress then
            break
        end
    end
end codegen_flush_pointer_aliases


(**
 * Incomplete aggregate typedefs, then every pointer alias that can use them.
 * flags has cap entries, indexed by declaration index. Cleared here.
 *)
export procedure codegen_emit_type_preamble(prog: const ^TNode, ctx: CodegenContext,
        for_header: bool, flags: ^bool, cap: size_t)
begin
    var i: size_t = 0
    var count: size_t = 0
    var d: const ^TNode = nil
    var is_union: bool = false

    if prog == nil or prog.kind <> NODE_PROGRAM or flags == nil or ctx.out == nil then
        return
    end
    if prog.program_decl.decls == nil or prog.program_decl.count == 0 then
        return
    end
    count := prog.program_decl.count
    if count > cap then
        fprintf(stderr, "ERROR: codegen_emit_type_preamble: too many declarations\n")
        exit(1)
    end
    for i := 1 to count do
        flags[i - 1] := false
    end
    for i := 1 to count do
        d := prog.program_decl.decls[i - 1]
        if not codegen_type_in_file(d, for_header) then
            continue
        end
        if d.type_decl.is_extern then
            continue
        end
        if d.type_decl.name == nil or d.type_decl.name_len == 0 then
            continue
        end
        if d.type_decl.struct_body <> nil then
            var spell: const ^char = d.type_decl.name
            var spell_len: size_t = d.type_decl.name_len

            if d.resolved_sym <> nil and d.resolved_sym^.c_name <> nil and
                    d.resolved_sym^.c_name_len > 0 then
                spell := d.resolved_sym^.c_name
                spell_len := d.resolved_sym^.c_name_len
            end
            is_union := d.type_decl.struct_body^.struct_decl.is_union
            codegen_emit_incomplete(ctx, for_header, is_union, spell, spell_len)
        elsif d.type_decl.is_forward then
            flags[i - 1] := true
            if not codegen_file_has_aggregate_body(prog, for_header,
                    d.type_decl.name, d.type_decl.name_len) then
                var spell: const ^char = d.type_decl.name
                var spell_len: size_t = d.type_decl.name_len

                if d.resolved_sym <> nil and d.resolved_sym^.c_name <> nil and
                        d.resolved_sym^.c_name_len > 0 then
                    spell := d.resolved_sym^.c_name
                    spell_len := d.resolved_sym^.c_name_len
                end
                codegen_emit_incomplete(ctx, for_header, false, spell, spell_len)
            end
        end
    end
    codegen_flush_pointer_aliases(prog, ctx, for_header, flags, cap)
end codegen_emit_type_preamble


(**
 * True when the walk must not emit this declaration. Already emitted,
 * or a pointer alias whose pointee is not a C type yet.
 *)
export function codegen_type_order_skip(prog: const ^TNode, n: const ^TNode,
        for_header: bool, flags: ^bool, cap: size_t, index: size_t): bool
begin
    if n == nil or n.kind <> NODE_TYPE_DECL or flags == nil then
        return false
    end
    if not codegen_type_in_file(n, for_header) then
        return false
    end
    if index >= cap then
        return false
    end
    if flags[index] then
        return true
    end
    if codegen_type_is_pointer_alias(n) and
            not codegen_pointee_ready(prog, n, for_header, flags, cap) then
        return true
    end
    return false
end codegen_type_order_skip


(**
 * The walk just emitted this type. Pointer aliases waiting on it can follow.
 *)
export procedure codegen_type_order_after_type(prog: const ^TNode, ctx: CodegenContext,
        for_header: bool, flags: ^bool, cap: size_t, index: size_t)
begin
    if flags == nil or index >= cap then
        return
    end
    flags[index] := true
    codegen_flush_pointer_aliases(prog, ctx, for_header, flags, cap)
end codegen_type_order_after_type


(**
 * A pointer alias in this file that was never emitted has no C order.
 *)
export procedure codegen_type_order_check(prog: const ^TNode, for_header: bool,
        flags: ^bool, cap: size_t)
begin
    var i: size_t = 0
    var d: const ^TNode = nil

    if prog == nil or prog.kind <> NODE_PROGRAM or prog.program_decl.decls == nil then
        return
    end
    if flags == nil then
        return
    end
    for i := 1 to prog.program_decl.count do
        if i - 1 >= cap then
            return
        end
        d := prog.program_decl.decls[i - 1]
        if not codegen_type_in_file(d, for_header) then
            continue
        end
        if not codegen_type_is_pointer_alias(d) then
            continue
        end
        if flags[i - 1] then
            continue
        end
        fprintf(stderr, 
            "ERROR: line %d col %d: codegen_type_order: pointer typedef has no C order\n",
            d.token.line, d.token.column)
        exit(1)
    end
end codegen_type_order_check


(**
 * Emit a TYPE declaration.
 * Simple types for now.
 *)
export procedure codegen_common_type_decl(n: const ^TNode, ctx: CodegenContext)
begin
    if n == nil then
        return
    end

    emit_indent(ctx.out, ctx.indent)

    // type Name FORWARD.The union preable emits this typedef once.
    // Kept for a direct call. A protype may use the incomplete name.
    // The complete struct stays where it was written.
    if n.type_decl.is_forward then
        if n.type_decl.name == nil or n.type_decl.name_len == 0 then
            dynbuf_append(ctx.out, "/* type FORWARD (unnamed) */\n")
            return
        end
        dynbuf_append(ctx.out, "typedef struct ")
        codegen_append_c_name(ctx.out, n, n.type_decl.name, n.type_decl.name_len)
        dynbuf_append_char(ctx.out, ' ')
        codegen_append_c_name(ctx.out, n, n.type_decl.name, n.type_decl.name_len)
        dynbuf_append(ctx.out, ";\n")
        return
    end

    // extern type Name = struct [tag] -- alias for the C tag; layout from #include
    if n.type_decl.is_extern and n.type_decl.is_extern_struct then
        var tag: const ^char
        var tag_len: size_t

        if n.type_decl.name == nil or n.type_decl.name_len == 0 then
            dynbuf_append(ctx.out, "/* extern type struct (unnamed) */\n")
            return
        end
        if n.type_decl.c_tag_name <> nil and n.type_decl.c_tag_name_len > 0 then
            tag := n.type_decl.c_tag_name
            tag_len := n.type_decl.c_tag_name_len
        else
            tag := n.type_decl.name
            tag_len := n.type_decl.name_len
        end
        dynbuf_append(ctx.out, "typedef struct ")
        dynbuf_appendn(ctx.out, tag, tag_len)
        dynbuf_append_char(ctx.out, ' ')
        dynbuf_appendn(ctx.out, n.type_decl.name, n.type_decl.name_len)
        dynbuf_append(ctx.out, ";\n")
        return
    end

    // Opaque EXTERN TYPE: C definition comes from #include, not typedef here.
    if n.type_decl.is_extern and n.type_decl.defined_type == nil then
        dynbuf_append(ctx.out, "/* extern type ")
        dynbuf_appendn(ctx.out, n.type_decl.name, n.type_decl.name_len)
        dynbuf_append(ctx.out, " (foreign) */\n")
        return
    end

    if n.type_decl.name == nil or n.type_decl.name_len == 0 then
        dynbuf_append(ctx.out, "/* TODO: codegen_common_type_decl: Invalid TYPE node */\n")
        return
    end

    begin
        var spell: const ^char = n.type_decl.name
        var spell_len: size_t = n.type_decl.name_len

        if n.resolved_sym <> nil and n.resolved_sym^.c_name <> nil and 
                n.resolved_sym^.c_name_len > 0 then
            spell := n.resolved_sym^.c_name
            spell_len := n.resolved_sym^.c_name_len
        end

        dynbuf_append(ctx.out, "typedef ")

        // Check if this TYPE is defining a STRUCT or UNION
        if n.type_decl.struct_body <> nil then
            // Emit the struct inline
            if n.type_decl.struct_body^.struct_decl.is_union then
                codegen_common_union_decl(n.type_decl.struct_body, ctx)
            else
                codegen_common_struct_decl(n.type_decl.struct_body, ctx)
            end

        // ENUM types
        elsif n.type_decl.enum_type <> nil then
            codegen_common_enum_type(n.type_decl.enum_type, spell, spell_len, ctx)

        // Method types
        elsif n.type_decl.method_type <> nil then
            codegen_common_method_type(n.type_decl.method_type, n, ctx)

        // Regular type (alias, pointer, array, etc.)
        elsif n.type_decl.defined_type <> nil then
            var dt: const ^TType = n.type_decl.defined_type

            if dt.is_opaque then
                // v1: both opaque and ^opaque => void * alias
                dynbuf_append(ctx.out, "void *")
                dynbuf_appendn(ctx.out, spell, spell_len)
            elsif n.type_decl.defined_type^.is_array and n.type_decl.defined_type^.element_type <> nil then
                emit_type_specifier(ctx.out, 
                    n.type_decl.defined_type,
                    spell,
                    spell_len,
                    false, false, false, false)
            else
                // Normal type or pointer
                emit_type_specifier(ctx.out, n.type_decl.defined_type, spell, spell_len,
                    false, false, false, false)
            end
        else
            emit_type_specifier(ctx.out, n.type_decl.defined_type, spell, spell_len,
                false, false, false, false)
        end

        dynbuf_append(ctx.out, ";\n")
        return
    end

end codegen_common_type_decl


(**
 * Emit Declaration portion of PROCEDURE or FUNCTION.
 * To be called by codegen_c or codegen_header.
 *)
export procedure codegen_common_proc_or_func(n: const ^TNode, ctx: CodegenContext)
begin
    if n == nil then
        return
    end

    if n.kind <> NODE_PROC_DECL and n.kind <> NODE_FUNC_DECL then
        dynbuf_append(ctx.out, "/* TODO: codegen_common_proc_or_func: unexpected node */\n")
        return
    end

    emit_indent(ctx.out, ctx.indent)

    if n.proc_decl.is_extern then
        dynbuf_append(ctx.out, "extern ")
    elsif not n.proc_decl.is_exported then
        dynbuf_append(ctx.out, "static ")
    end

    // Return type
    if n.kind == NODE_FUNC_DECL and n.proc_decl.return_type <> nil then
        emit_return_type(ctx.out, n.proc_decl.return_type)
        dynbuf_append_char(ctx.out, ' ')
    else
        dynbuf_append(ctx.out, "void ")
    end

    // Function name
    if n.resolved_sym <> nil and n.resolved_sym^.c_name <> nil and
            n.resolved_sym^.c_name_len > 0 then
        dynbuf_appendn(ctx.out, n.resolved_sym^.c_name, n.resolved_sym^.c_name_len)
    elsif n.proc_decl.method_owner <> nil and n.proc_decl.method_owner_len > 0 then
        dynbuf_appendn(ctx.out, n.proc_decl.method_owner, n.proc_decl.method_owner_len)
        dynbuf_append(ctx.out, "__")
        dynbuf_appendn(ctx.out, n.proc_decl.name, n.proc_decl.name_len)
    else
        dynbuf_appendn(ctx.out, n.proc_decl.name, n.proc_decl.name_len)
    end

    // Parameter list
    if n.proc_decl.params <> nil then
        emit_param_list(ctx.out, n.proc_decl.params^.param_list.params, 
            n.proc_decl.params^.param_list.count, 
            true,
            n.proc_decl.params^.param_list.has_ellipsis)
    else
        emit_param_list(ctx.out, nil, 0, false, false)
    end
end codegen_common_proc_or_func


(*
 * One struct or union field. A slice value is the named struct.
 * array[*] and a fixed array stay emit_type_specifier.
 *)
procedure codegen_emit_struct_field(out: pDynBuf, f: const ^TNode)
begin
    if f == nil then
        return
    end
    if f.field_decl.field_type <> nil and
            codegen_slice_value_view(f.field_decl.field_type) <> nil then
        codegen_emit_slice_type_name(out, f.field_decl.field_type)
        dynbuf_append_char(out, ' ')
        if f.field_decl.name <> nil and f.field_decl.name_len > 0 then
            dynbuf_appendn(out, f.field_decl.name, f.field_decl.name_len)
        end
        return
    end
    if f.field_decl.field_type <> nil then
        emit_type_specifier(out, f.field_decl.field_type,
            f.field_decl.name, f.field_decl.name_len,
            false, false, false, false)
        return
    end
    dynbuf_append(out, "int ")
end codegen_emit_struct_field


recursive procedure codegen_emit_anon_union(n: const ^TNode, ctx: CodegenContext)
begin
    var i: size_t = 0
    var inner: CodegenContext = ctx         // gcc complains about a potential overflow if we don't do this.

    if n == nil or n.kind <> NODE_STRUCT_DECL or not n.struct_decl.is_union then
        dynbuf_append(ctx.out, "/* TODO: codegen_emit_anon_union: invalid UNION */\n")
        return
    end

    emit_indent(ctx.out, ctx.indent + 1)
    dynbuf_append(ctx.out, "union {\n")
    inner.indent := ctx.indent + 1              // gcc hack.
    for i := 1 to n.struct_decl.field_count do
        var f: const ^TNode = n.struct_decl.fields[i - 1]

        if f == nil then
            continue
        end
        if f.field_decl.nested <> nil then
            codegen_emit_anon_union(f.field_decl.nested, inner)     // gcc hack (inner)
            continue
        end
        emit_indent(ctx.out, ctx.indent + 1)
        dynbuf_append(ctx.out, "    ")          // gcc hack to get the indent right.
        codegen_emit_struct_field(ctx.out, f)
        if f.field_decl.initializer <> nil then
            dynbuf_append(ctx.out, " = ")
            codegen_common_expr(f.field_decl.initializer, ctx)
        end
        dynbuf_append(ctx.out, ";\n")
    end
    emit_indent(ctx.out, ctx.indent + 1)
    dynbuf_append(ctx.out, "};\n")
end codegen_emit_anon_union


(**
 * Emit STRUCT declaration.
 * Maps to a C typedef struct with named fields.
 *)
export procedure codegen_common_struct_decl(n: const ^TNode, ctx: CodegenContext)
begin
    var i: size_t = 0

    if n == nil or n.kind <> NODE_STRUCT_DECL or n.struct_decl.is_union then
        dynbuf_append(ctx.out, "/* TODO: codegen_common_struct_decl: invalid STRUCT node */\n")
        return
    end

    // Caller wrote "typedef ". The union preamble emits
    // "typedef struct Name Name;" once, before any use.
    dynbuf_append(ctx.out, "struct ")
    if n.struct_decl.is_packed then
        dynbuf_append(ctx.out, "__attribute__((packed)) ")
    end

    codegen_append_c_name(ctx.out, n, n.struct_decl.name, n.struct_decl.name_len)
    dynbuf_append(ctx.out, " {\n")

    // EXTENDS support for STRUCT: embed base struct as first member (C composition)
    if n.struct_decl.extends_type <> nil then
        emit_indent(ctx.out, ctx.indent + 1)
        dynbuf_append(ctx.out, "struct ")
        if n.struct_decl.extends_type^.c_name <> nil and
                n.struct_decl.extends_type^.c_name_len > 0 then
            dynbuf_appendn(ctx.out, n.struct_decl.extends_type^.c_name,
                n.struct_decl.extends_type^.c_name_len)
        elsif n.struct_decl.extends_type^.name <> nil and
                n.struct_decl.extends_type^.name_len > 0 then
            dynbuf_appendn(ctx.out, n.struct_decl.extends_type^.name,
                n.struct_decl.extends_type^.name_len)
        else
            dynbuf_append(ctx.out, "Base")          // fallback
        end
        dynbuf_append(ctx.out, " base;\n")
    end

    // Emit fields
    for i := 1 to n.struct_decl.field_count do
        var f: pNode = n.struct_decl.fields[i-1]
        if f == nil then
            continue
        end
        if f.field_decl.nested <> nil then
            codegen_emit_anon_union(f.field_decl.nested, ctx)
            continue
        end

        emit_indent(ctx.out, ctx.indent + 1)

        // Field type
        codegen_emit_struct_field(ctx.out, f)

        // Optional initialzer (rare in struct fields)
        if f.field_decl.initializer <> nil then
            dynbuf_append(ctx.out, " = ")
            codegen_common_expr(f.field_decl.initializer, ctx)
        end

        dynbuf_append(ctx.out, ";\n")
    end

    emit_indent(ctx.out, ctx.indent)
    dynbuf_append(ctx.out, "} ")
    codegen_append_c_name(ctx.out, n, n.struct_decl.name, n.struct_decl.name_len)
end codegen_common_struct_decl


(**
 * Emit UNION declaration. (Uses NODE_STRUCT_DECL)
 * Maps to a C typedef union with named field.s
 *)
export procedure codegen_common_union_decl(n: const ^TNode, ctx: CodegenContext)
begin
    var i: size_t = 0

    if n == nil or n.kind <> NODE_STRUCT_DECL or not n.struct_decl.is_union then
        dynbuf_append(ctx.out, "/* TODO: codegen_common_union_decl: invalid UNION node */\n")
        return
    end

    // Caller wrote "typedef ". The union preamble emits
    // "typedef union Name Name;" once, before any use.
    dynbuf_append(ctx.out, "union ")
    codegen_append_c_name(ctx.out, n, n.struct_decl.name, n.struct_decl.name_len)
    dynbuf_append(ctx.out, " {\n")

    // Emit fields
    for i := 1 to n.struct_decl.field_count do
        var f: const ^TNode = n.struct_decl.fields[i-1]
        if f == nil then
            continue
        end
        if f.field_decl.nested <> nil then
            codegen_emit_anon_union(f.field_decl.nested, ctx)
            continue
        end

        emit_indent(ctx.out, ctx.indent + 1)

        // Field type
        codegen_emit_struct_field(ctx.out, f)

        // Optional initializer (rare in struct fields)
        if f.field_decl.initializer <> nil then
            dynbuf_append(ctx.out, " = ")
            codegen_common_expr(f.field_decl.initializer, ctx)
        end

        dynbuf_append(ctx.out, ";\n")
    end

    emit_indent(ctx.out, ctx.indent)
    dynbuf_append(ctx.out, "} ")
    codegen_append_c_name(ctx.out, n, n.struct_decl.name, n.struct_decl.name_len)
end codegen_common_union_decl


(**
 * Emit ENUM type body for TYPE T = ENUM ... END.
 * Emits: enum { M = n, ... } TypeName
 * (Caller adds 'typedf' and trailing ';')
 *)
export procedure codegen_common_enum_type(en: const ^TNode, type_name: const ^char,
        type_name_len: size_t, ctx: CodegenContext)
begin
    var i: size_t

    if en == nil or en.kind <> NODE_ENUM_TYPE or type_name == nil or type_name_len == 0 then
        dynbuf_append(ctx.out, "/* TODO: codegen_common_enum_type: invalid ENUM node */\n")
    end

    emit_indent(ctx.out, ctx.indent)
    dynbuf_append(ctx.out, "enum {\n")

    for i := 1 to en.enum_type.count do
        var item: const ^TNode = en.enum_type.elements[i-1]

        if item == nil or item.kind <> NODE_ENUM_ITEM then
            continue
        end

        emit_indent(ctx.out, ctx.indent + 1)
        if item.resolved_sym <> nil and item.resolved_sym^.c_name <> nil and
                item.resolved_sym^.c_name_len > 0 then
            dynbuf_appendn(ctx.out, item.resolved_sym^.c_name,
                item.resolved_sym^.c_name_len)
        else
            dynbuf_appendn(ctx.out, item.enum_item.name, item.enum_item.name_len)
        end
        if item.enum_item.value_known then
            dynbuf_append(ctx.out, " = ")
            // small int - snprintf avoids int-string helper
            begin
                var num: array[32] of char

                snprintf(num, sizeof(num), "%d", item.enum_item.int_value)
                dynbuf_append(ctx.out, num)
            end
        end
        if i < en.enum_type.count then
            dynbuf_append(ctx.out, ",")
        end
        dynbuf_append_char(ctx.out, '\n')
    end

    emit_indent(ctx.out,ctx.indent)
    dynbuf_append(ctx.out, "} ")
    dynbuf_appendn(ctx.out, type_name, type_name_len)
end codegen_common_enum_type


(**
 * Generate method type.
 *)
export procedure codegen_common_method_type(method: const ^TNode, type_decl: const ^TNode, ctx: CodegenContext)
begin
    if method == nil or method.kind <> NODE_METHOD_TYPE then
        dynbuf_append(ctx.out, "/* TODO: codegen_common_method_type: invalid METHOD_TYPE node */")
        return
    end

    // Emit return type
    if method.method_type.return_type <> nil then
        emit_return_type(ctx.out, method.method_type.return_type)
    else
        dynbuf_append(ctx.out, "void ")
    end

    // Emit " (*Name)"
    dynbuf_append(ctx.out, " (*")
    codegen_append_c_name(ctx.out, type_decl,
        type_decl.type_decl.name, type_decl.type_decl.name_len)
    dynbuf_append(ctx.out, ")")

    // Emit parameter list using the existing helper (include names)
    if method.method_type.params <> nil and
            method.method_type.params^.kind == NODE_PARAM_LIST then
        var plist: pNode = method.method_type.params
        emit_param_list(ctx.out,
            plist.param_list.params,
            plist.param_list.count,
            true,
            plist.param_list.has_ellipsis)
    else
        dynbuf_append(ctx.out, "(void)")
    end
end codegen_common_method_type


(*
 * One resolved step. A pointer or an array is not a set value.
 *)
function codegen_type_is_set(t: const ^TType): bool
begin
    if t == nil then
        return false
    end
    if t.resolved_type <> nil and t.resolved_type^.is_set then
        t := t.resolved_type
    elsif not t.is_set then
        return false
    end
    if t.is_pointer or t.is_array then
        return false
    end
    return t.is_set
end codegen_type_is_set


(*
 * True when this expression lowers to a set mask.
 *)
recursive function codegen_expr_is_set(n: const ^TNode): bool
begin
    if n == nil then
        return false
    end
    if n.kind == NODE_PAREN then
        return codegen_expr_is_set(n.paren.expr)
    end
    if n.kind == NODE_ARRAY_LITERAL then
        return n.array_literal.is_set_ctor
    end
    if n.kind == NODE_IDENT and n.resolved_sym <> nil then
        return codegen_type_is_set(n.resolved_sym^.symbol_type)
    end
    if n.kind == NODE_CAST then
        return codegen_type_is_set(n.cast_expr.target_type)
    end
    if n.kind == NODE_CALL and n.resolved_sym <> nil and
            n.resolved_sym^.decl <> nil and
            n.resolved_sym^.decl^.kind == NODE_FUNC_DECL then
        return codegen_type_is_set(n.resolved_sym^.decl^.proc_decl.return_type)
    end
    if n.kind == NODE_BINARY and
            (n.binary.op == TOK_ADD or n.binary.op == TOK_SUB or
                n.binary.op == TOK_MUL) then
        return codegen_expr_is_set(n.binary.left) or codegen_expr_is_set(n.binary.right)
    end
    return false
end codegen_expr_is_set


(*
 * IN, union, interesection, and difference. Integer + * - are not handled.
 *)
recursive function codegen_emit_set_op(n: const ^TNode, ctx: CodegenContext): bool
begin
    if n == nil or n.kind <> NODE_BINARY then
        return false
    end
    if n.binary.op == TOK_KEYWORD_IN then
        dynbuf_append(ctx.out, "(((")
        codegen_common_expr(n.binary.right, ctx)
        dynbuf_append(ctx.out, ") & (1ULL << (")
        codegen_common_expr(n.binary.left, ctx)
        dynbuf_append(ctx.out, "))) != 0)")
        return true
    end
    if not codegen_expr_is_set(n.binary.left) and not codegen_expr_is_set(n.binary.right) then
        return false
    end
    if n.binary.op <> TOK_ADD and n.binary.op <> TOK_SUB and n.binary.op <> TOK_MUL then
        return false
    end
    dynbuf_append_char(ctx.out, '(')
    codegen_common_expr(n.binary.left, ctx)
    if n.binary.op == TOK_ADD then
        dynbuf_append(ctx.out, " | ")
    elsif n.binary.op == TOK_MUL then
        dynbuf_append(ctx.out, " & ")
    else
        dynbuf_append(ctx.out, " & ~(")
        codegen_common_expr(n.binary.right, ctx)
        dynbuf_append(ctx.out, "))")
        return true
    end
    codegen_common_expr(n.binary.right, ctx)
    dynbuf_append_char(ctx.out, ')')
    return true
end codegen_emit_set_op


(**
 * Emit expression
 *)
export recursive procedure codegen_common_expr(n: const ^TNode, ctx: CodegenContext)
begin
    var up, ui, i: size_t

    if n == nil then
        dynbuf_append(ctx.out, "NULL")
        return
    end

    up := n.upcast_depth
    if up > 0 then
        if n.upcast_ptr then
            dynbuf_append(ctx.out, "&((*(")
        else
            dynbuf_append(ctx.out, "((")
        end
    end

    switch n.kind of
        case NODE_IDENT:
            emit_let_ident(ctx.out, n)

        case NODE_LITERAL:
            codegen_common_emit_literal(n, ctx)

        case NODE_ARRAY_INDEX:
            if n.array_index.index == nil and n.array_index.range_end == nil and
                    not n.array_index.range_to_end then
                if codegen_bare_slice_ident(n.array_index.array_) <> nil then
                    codegen_common_expr(n.array_index.array_, ctx)
                    return
                end
                if n.array_index.base_slice or
                        codegen_slice_value_ident(n.array_index.array_) <> nil or
                        codegen_slice_value_field(n.array_index.array_) <> nil then
                    codegen_common_expr(n.array_index.array_, ctx)
                    dynbuf_append(ctx.out, ".ptr")
                    return
                end
                fprintf(stderr, "codegen_common_expr: empty brackets require a slice\n")
                exit(1)
            end
            if n.array_index.range_end <> nil or n.array_index.range_to_end then
                if n.array_index.range_id > 0 then
                    codegen_emit_range_value(n, ctx)
                    return
                end
                fprintf(stderr, "ERROR: line %d col %d: codegen_common_expr: index range is not a value\n",
                    n^.token.line, n^.token.column)
                exit(1)
            end
            if n.array_index.base_slice or
                    codegen_slice_value_index_base(n.array_index.array_) <> nil or
                    codegen_slice_value_field(n.array_index.array_) <> nil then
                codegen_common_expr(n.array_index.array_, ctx)
                dynbuf_append(ctx.out, ".ptr[")
                codegen_common_expr(n.array_index.index, ctx)
                dynbuf_append_char(ctx.out, ']')
                return
            end
            if n.array_index.auto_deref then
                dynbuf_append(ctx.out, "(*")
            end
            codegen_common_expr(n.array_index.array_, ctx)
            if n.array_index.auto_deref then
                dynbuf_append_char(ctx.out, ')')
            end
            dynbuf_append_char(ctx.out, '[')
            codegen_common_expr(n.array_index.index, ctx)
            dynbuf_append_char(ctx.out, ']')

        case NODE_FIELD_ACCESS:
            codegen_common_field_access(n, ctx)

        case NODE_CALL:
            if codegen_call_has_range(n) or codegen_call_has_slice_temp(n) then
                dynbuf_append(ctx.out, "(")
                codegen_emit_range_setups(n, ctx)
                codegen_emit_slice_temp_setups(n, ctx)
            end
            // Field / value call-through: emit designator, then (args). No receiver prepend
            if n.call.callee_expr <> nil then
                dynbuf_append_char(ctx.out, '(')
                codegen_common_expr(n.call.callee_expr, ctx)
                dynbuf_append_char(ctx.out, ')')
            elsif n.resolved_sym <> nil then
                if n.resolved_sym^.c_name <> nil and n.resolved_sym^.c_name_len > 0 then
                    dynbuf_appendn(ctx.out, n.resolved_sym^.c_name,
                        n.resolved_sym^.c_name_len)
                else
                    dynbuf_appendn(ctx.out, n.resolved_sym^.name, n.resolved_sym^.name_len)
                end
            elsif n.call.method_owner <> nil and n.call.method_owner_len > 0 then
                dynbuf_appendn(ctx.out, n.call.method_owner, n.call.method_owner_len)
                dynbuf_append(ctx.out, "__")
                dynbuf_appendn(ctx.out, n.call.name, n.call.name_len)
            else
                dynbuf_appendn(ctx.out, n.call.name, n.call.name_len)
            end
            dynbuf_append(ctx.out, "(")

            // Instance sugar only when not a field call-through
            if n.call.callee_expr == nil and n.call.receiver_expr <> nil then
                if n.call.receiver_slice == -4 then
                    codegen_emit_slice_value_member(n.call.receiver_expr, ".ptr", ctx)
                else
                    codegen_emit_call_arg_deref(codegen_call_formal_receiver(n),
                        n.call.receiver_expr, n.call.auto_deref,
                        n.call.base_depth, ctx)
                end
                if n.call.receiver_slice <> 0 then
                    codegen_emit_slice_stamp(n.call.receiver_expr,
                        n.call.receiver_slice, ctx)
                end
            end
            for i := 1 to n.call.argc do
                if i > 1 or (n.call.callee_expr == nil and n.call.receiver_expr <> nil) then
                    dynbuf_append(ctx.out, ", ")
                end
                if n.call.slice_arg <> nil and n.call.slice_arg[i - 1] == -4 then
                    codegen_emit_slice_value_member(n.call.args[i - 1], ".ptr", ctx)
                else
                    codegen_emit_call_arg_deref(codegen_call_formal_for_arg(n, i-1),
                        n.call.args[i-1],
                        (i == 1 and n.call.receiver_expr == nil and
                            n.call.callee_expr == nil and n.call.auto_deref),
                        (i == 1 and n.call.receiver_expr == nil and
                            n.call.callee_expr == nil) ? n.call.base_depth : 0,
                        ctx)
                end
                if n.call.slice_arg <> nil and n.call.slice_arg[i-1] <> 0 then
                    codegen_emit_slice_stamp(n.call.args[i-1], n.call.slice_arg[i-1], ctx)
                end
            end

            dynbuf_append(ctx.out, ")")
            if codegen_call_has_range(n) or codegen_call_has_slice_temp(n) then
                dynbuf_append(ctx.out, ")")
            end

        case NODE_ASSIGN:
            var op_str: const ^char
            var op: TokenKind
            var lhs_id: const ^TNode = nil
            var fid: const ^TNode = nil
            var formal_ty: const ^TType = nil
            var packed_: bool = false

            codegen_common_expr(n.binary.left, ctx)
            dynbuf_append_char(ctx.out, ' ')

            // Support compound assignment
            op := n.binary.op
            if op == TOK_COLON_EQ then
                op_str := "="
            elsif op == TOK_ADD_EQ then
                op_str := "+="
            elsif op == TOK_SUB_EQ then
                op_str := "-="
            elsif op == TOK_MUL_EQ then
                op_str := "*="
            elsif op == TOK_DIV_EQ then
                op_str := "/="
            elsif op == TOK_MOD_EQ then
                op_str := "%="
            elsif op == TOK_AND_EQ then
                op_str := "&="
            elsif op == TOK_OR_EQ then
                op_str := "|="
            elsif op == TOK_BITWISE_NOT_EQ then
                op_str := "^="          // ~ becomes ^ in C for bitwise not.
            elsif op == TOK_LSHIFT_EQ then
                op_str := "<<=" 
            elsif op == TOK_RSHIFT_EQ then
                op_str := ">>="
            end
            dynbuf_append(ctx.out, op_str)
            dynbuf_append_char(ctx.out, ' ')
            lhs_id := codegen_slice_value_ident(n.binary.left)
            if lhs_id <> nil and lhs_id.resolved_sym <> nil then
                packed_ := codegen_try_emit_slice_pack(n.binary.right,
                    lhs_id.resolved_sym^.symbol_type, ctx)
            end
            if not packed_ and (codegen_slice_value_field(n.binary.left) <> nil or
                        codegen_slice_result_index(n.binary.left) <> nil) then
                fid := codegen_bare_slice_ident(n.binary.right)
                if fid <> nil and fid.resolved_sym <> nil and
                        fid.resolved_sym^.decl <> nil and
                        fid.resolved_sym^.decl^.kind == NODE_PARAM then
                    formal_ty := fid.resolved_sym^.decl^.param.param_type
                end
                if formal_ty <> nil then
                    packed_ := codegen_try_emit_slice_pack(n.binary.right, formal_ty, ctx)
                end
            end
            if not packed_ and (lhs_id <> nil or
                    codegen_slice_value_field(n.binary.left) <> nil or
                    codegen_slice_result_index(n.binary.left) <> nil) then
                packed_ := codegen_try_emit_fixed_array(n.binary.right,
                    lhs_id <> nil ? lhs_id. resolved_sym^.symbol_type : nil, ctx)
            end
            if not packed_ then
                codegen_common_expr(n.binary.right, ctx)
            end

        case NODE_BINARY:
            if codegen_emit_set_op(n, ctx) then
                break
            elsif n.binary.op == TOK_KEYWORD_DIV then
                // Special handling for DIV: cast both sides to long (integer division)
                dynbuf_append(ctx.out, "(long)(")
                codegen_common_expr(n.binary.left, ctx)
                dynbuf_append(ctx.out, ") / (long)(")
                codegen_common_expr(n.binary.right, ctx)
                dynbuf_append(ctx.out, ")")
            elsif n.binary.op == TOK_POWER then
                dynbuf_append(ctx.out, "pow((")
                codegen_common_expr(n.binary.left, ctx)
                dynbuf_append(ctx.out, "),(")
                codegen_common_expr(n.binary.right, ctx)
                dynbuf_append(ctx.out, "))")
            else
                codegen_common_expr(n.binary.left, ctx)
                dynbuf_append_char(ctx.out, ' ')
                if n.binary.op == TOK_KEYWORD_AND then
                    dynbuf_append(ctx.out, "&&")
                elsif n.binary.op == TOK_KEYWORD_OR then
                    dynbuf_append(ctx.out, "||")
                elsif n.binary.op == TOK_KEYWORD_MOD then
                    dynbuf_append(ctx.out, "%")
                elsif n.binary.op == TOK_KEYWORD_XOR then
                    dynbuf_append(ctx.out, "^")
                else
                    dynbuf_append(ctx.out, TokenKind::to_string(n.binary.op))
                end
                dynbuf_append_char(ctx.out, ' ')
                codegen_common_expr(n.binary.right, ctx)
            end

        case NODE_TERNARY:
            dynbuf_append_char(ctx.out, '(')
            codegen_common_expr(n.ternary.cond, ctx)
            dynbuf_append(ctx.out, " ? ")
            codegen_common_expr(n.ternary.then_expr, ctx)
            dynbuf_append(ctx.out, " : ")
            codegen_common_expr(n.ternary.else_expr, ctx)
            dynbuf_append_char(ctx.out, ')')

        case NODE_CAST:
            if n.upcast_depth > 0 then
                // EXTENDS: g as Parent => (g).base, not (Parent)g
                codegen_common_expr(n.cast_expr.expr, ctx)
            else
                dynbuf_append_char(ctx.out, '(')
                emit_type_specifier(ctx.out, n.cast_expr.target_type, nil, 0, false, false, false, false)
                dynbuf_append(ctx.out, ")")
                codegen_common_expr(n.cast_expr.expr, ctx)
            end

        case NODE_UNARY:
            if n.unary.op == TOK_AT then
                dynbuf_append_char(ctx.out, '&')
            elsif n.unary.op == TOK_CARET then
                // Parenthesize so p^[i] is (*p)[i], not *p[i] ([] binds tighter).
                dynbuf_append(ctx.out, "(*")
                codegen_common_expr(n.unary.operand, ctx)
                dynbuf_append_char(ctx.out, ')')
                break
            elsif n.unary.op == TOK_KEYWORD_NOT then
                dynbuf_append(ctx.out, "!")
            else
                dynbuf_append(ctx.out, TokenKind::to_string(n.unary.op))
            end
            codegen_common_expr(n.unary.operand, ctx)

        case NODE_PAREN:
            dynbuf_append_char(ctx.out, '(')
            codegen_common_expr(n.paren.expr, ctx)
            dynbuf_append_char(ctx.out, ')')

        case NODE_ARRAY_LITERAL:
            codegen_common_array_literal(n, ctx)

        case NODE_SIZEOF:
            codegen_common_sizeof_expr(n, ctx)

        case NODE_COUNTOF:
            codegen_common_countof_expr(n, ctx)

        case NODE_INC, NODE_DEC:
            codegen_common_inc_dec(n, ctx, false)       // expression context

        case NODE_PREPROCESSOR:
            codegen_common_preprocessor(n, ctx)

        case NODE_DOC_COMMENT:
            // i DON'T THINK THEY SHOULD BE APPEARING IN THE MIDDLE OF EXPRESSIONS?
            ;

        // Supress unhandled case warnings.
        case NODE_SWITCH, NODE_DEBUG, NODE_PROGRAM, NODE_PROC_DECL, NODE_FUNC_DECL, NODE_VAR_DECL,
                NODE_CONST_DECL, NODE_LET_DECL, NODE_VAR_ITEM, NODE_CONST_ITEM, NODE_LET_ITEM, NODE_TYPE_DECL,
                NODE_PARAM, NODE_PARAM_LIST, NODE_IMPORT, NODE_IMPORT_ITEM, NODE_STRUCT_DECL, NODE_FIELD_DECL,
                NODE_METHOD_TYPE, NODE_ARRAY_TYPE, NODE_BLOCK, NODE_IF, NODE_ELSIF, NODE_ELSE, NODE_FOR,
                NODE_WHILE, NODE_REPEAT_UNTIL, NODE_LOOP, NODE_BREAK, NODE_CONTINUE, NODE_RETURN, NODE_EXPR_STMT,
                NODE_ASSERT, NODE_DEFER, NODE_DEFINE:
            // TODO: expand as we add more expression kinds
            dynbuf_append(ctx.out, "/* TODO: codegen_common_expr: expr kind ")
            dynbuf_append(ctx.out, TokenKind::to_string(n.token.kind as TokenKind))
            dynbuf_append(ctx.out, " */")

        else:
            // TODO: expand as we add more expression kinds
            dynbuf_append(ctx.out, "/* TODO: codegen_common_expr: expr kind ")
            dynbuf_append(ctx.out, TokenKind::to_string(n.token.kind as TokenKind))
            dynbuf_append(ctx.out, " */")
    end

    if up > 0 then
        if n.upcast_ptr then
            dynbuf_append(ctx.out, "))")
        else
            dynbuf_append_char(ctx.out, ')')
        end
        for ui := 1 to up do
            dynbuf_append(ctx.out, ".base")
        end
        dynbuf_append_char(ctx.out, ')')
    end
end codegen_common_expr


(**
 * Emit a literal value as C11-compatible source text.
 *  -   Decimal, hex (0x), octal (converted from 0o to 0), binary
 *      converted from 0b to octal or decimal.
 *  -   Strips all '_' separators.
 *  -   Preserves original token text for strings and chars.
 *)
export procedure codegen_common_emit_literal(n: const ^TNode, ctx: CodegenContext)
begin
    if n == nil then
        dynbuf_append(ctx.out, "0")
        return
    end

    if n.token.kind <> TOK_NUMBER and n.token.kind <> TOK_REAL then
        // String char, etc. - emit as-is
        dynbuf_appendn(ctx.out, n.token.start, n.token.length)
        return
    end

    // === Handle integer literal with possible base prefix and _ separators ===
    begin
        var s: const ^char = n.token.start
        var len: size_t = n.token.length
        var i: size_t

        if n.token.kind == TOK_NUMBER and len >= 2 and s[0] == '0' then
            var prefix: char = s[1]

            if prefix == 'x' or prefix == 'X' then
                // Hex is already C11 compatible
                for i := 1 to len do
                    if s[i-1] <> '_' then
                        dynbuf_append_char(ctx.out, s[i-1])
                    end
                end
                return
            elsif prefix == 'o' or prefix == 'O' then
                // Convert 0o77 -> 077 (C11 octal)
                dynbuf_append_char(ctx.out, '0')
                for i := 3 to len do
                    if s[i-1] <> '_' then
                        dynbuf_append_char(ctx.out, s[i-1])
                    end
                end
                return
            elsif prefix == 'b' or prefix == 'B' then
                // Convert 0b1010 --> decimal (safest for C11)
                var value: long_long = utils_parse_integer_literal(s, len)
                var buf: array[32] of char
                snprintf(buf, sizeof(buf), "%lld", value)
                dynbuf_append(ctx.out, buf)
                return
            end
        end

        // Default: decimal with possible _ separators
        for i := 1 to len do
            if s[i-1] <> '_' then
                dynbuf_append_char(ctx.out, s[i-1])
            end
        end
    end
end codegen_common_emit_literal


(** 
 * Emit array literal: { expr, expr, ... }
 * Special fast path for the extremly common {0} zero-initializer.
 *)
export recursive procedure codegen_common_array_literal(n: const ^TNode, ctx: CodegenContext)
begin
    var i: size_t

    if n == nil or n.kind <> NODE_ARRAY_LITERAL then
        dynbuf_append(ctx.out, "{0}")
        return
    end

    // SET OF constructor. Empty is 0. Each name is the enumerator.
    if n.array_literal.is_set_ctor then
        if n.array_literal.count == 0 or n.array_literal.elements == nil then
            dynbuf_append(ctx.out, "0")
            return
        end
        if n.array_literal.count > 1 then
            dynbuf_append(ctx.out, "(")
        end
        for i := 1 to n.array_literal.count do
            if i > 1 then
                dynbuf_append(ctx.out, " | ")
            end
            dynbuf_append(ctx.out, "(1ULL << ")
            codegen_common_expr(n.array_literal.elements[i - 1], ctx)
            dynbuf_append(ctx.out, ")")
        end
        if n.array_literal.count > 1 then
            dynbuf_append(ctx.out, ")")
        end
        return
    end
    
    if n.array_literal.count == 1 then
        var elem: const ^TNode = n.array_literal.elements[0]

        if elem <> nil and elem.kind == NODE_LITERAL and
                elem.token.length == 1 and elem.token.start[0] == '0' then
            dynbuf_append(ctx.out, "{0}")
            return
        end
    end

    dynbuf_append(ctx.out, "{")
    for i := 1 to n.array_literal.count do
        if i > 1 then
            dynbuf_append(ctx.out, ", ")
        end
        codegen_common_expr(n.array_literal.elements[i-1], ctx)
    end
    dynbuf_append(ctx.out, "}")
end codegen_common_array_literal


(**
 * Preprocessor directives.
 *)
export procedure codegen_common_preprocessor(n: const ^TNode, ctx: CodegenContext)
begin
    if n == nil or n.kind <> NODE_PREPROCESSOR then
        return
    end

    dynbuf_appendn(ctx.out, n.preprocessor.text, n.preprocessor.length)
    dynbuf_append_char(ctx.out, '\n')
end codegen_common_preprocessor


(**
 * Emit define
 *)
export procedure codegen_common_define(n: const ^TNode, ctx: CodegenContext)
begin
    if n == nil or n.kind <> NODE_DEFINE then
        return
    end

    dynbuf_append(ctx.out, "#define ")
    dynbuf_appendn(ctx.out, n.define_stmt.text, n.define_stmt.length)
    dynbuf_append_char(ctx.out, '\n')
end codegen_common_define


(**
 * Emit field access: record.field
 *)
export recursive procedure codegen_common_field_access(n: const ^TNode, ctx: CodegenContext)
begin
    if n == nil then
        return
    end
    if n.resolved_sym <> nil then
        if n.resolved_sym^.c_name <> nil and n.resolved_sym^.c_name_len > 0 then
            dynbuf_appendn(ctx.out, n.resolved_sym^.c_name, n.resolved_sym^.c_name_len)
        else
            dynbuf_appendn(ctx.out, n.resolved_sym^.name, n.resolved_sym^.name_len)
        end
        return
    end
    if n.field_access.auto_deref then
        dynbuf_append(ctx.out, "(*")
    end
    dynbuf_append_char(ctx.out, '(')
    codegen_common_expr(n.field_access.record_, ctx)
    dynbuf_append_char(ctx.out, ')')
    if n.field_access.auto_deref then
        dynbuf_append_char(ctx.out, ')')
    end
    begin
        var d: size_t = n.field_access.base_depth
        var i: size_t

        for i := 1 to d do
            dynbuf_append(ctx.out, ".base")
        end

        // If record_ lowered as (*p), we need (*p).field not (*p)->field.
        // emit_let_ident already wraps (*p), so '.'' is correct.
        // Only use '->' if we emit base p without (*). Prefer (*p).x always.
        dynbuf_append_char(ctx.out, '.')
        dynbuf_appendn(ctx.out, n.field_access.field_name, n.field_access.field_len)
    end
end codegen_common_field_access


(**
 * Emit COUNTOF. Semantic stores the outermost bound in count.
 * ((integer)N)
 *)
export recursive procedure codegen_common_countof_expr(n: const ^TNode, ctx: CodegenContext)
begin
    var buf: array[64] of char

    if n == nil or n.kind <> NODE_COUNTOF then
        dynbuf_append(ctx.out, "((intger)0)")
        return
    end
    if n.sizeof_expr.folded then
        snprintf(buf, sizeof(buf), "((integer)%d)", n.sizeof_expr.count)
        dynbuf_append(ctx.out, buf)
        return
    end
    if n.sizeof_expr.is_type or n.sizeof_expr.target.designator == nil then
        dynbuf_append(ctx.out, "((integer)0)")
        return
    end

    // Unfolded designator: C11 has no _Countof.
    begin
        var d: const ^TNode
        var id: const ^TNode = nil

        d := n.sizeof_expr.target.designator
        id := codegen_bare_slice_ident(d)
        if id <> nil and id.token.start <> nil and id.token.length > 0 then
            dynbuf_appendn(ctx.out, id.token.start, id.token.length)
            dynbuf_append(ctx.out, "_length")
            return
        end
        if codegen_slice_result_index(d) <> nil or
                codegen_slice_value_ident(d) <> nil or
                codegen_slice_value_field(d) <> nil then
            codegen_common_expr(d, ctx)
            dynbuf_append(ctx.out, ".length")
            return
        end
        dynbuf_append(ctx.out, "((integer)(sizeof(")
        codegen_common_expr(d, ctx)
        dynbuf_append(ctx.out, ") / sizeof((")
        codegen_common_expr(d, ctx)
        dynbuf_append(ctx.out, ")[0])))")
    end
end codegen_common_countof_expr


(**
 * Emit SIZEOF (type or designator)
 *)
export recursive procedure codegen_common_sizeof_expr(n: const ^TNode, ctx: CodegenContext)
begin
    if n == nil or n.kind <> NODE_SIZEOF then
        dynbuf_append(ctx.out, "((integer)sizeof(0))")      // safe fallback
        return
    end

    dynbuf_append(ctx.out, "((integer)sizeof(")

    if n.sizeof_expr.is_type and n.sizeof_expr.target.sizeof_type <> nil then
        emit_type_specifier(ctx.out, n.sizeof_expr.target.sizeof_type, nil, 0, false, false, false, false)
    elsif not n.sizeof_expr.is_type and n.sizeof_expr.target.designator <> nil then
        codegen_common_expr(n.sizeof_expr.target.designator, ctx)
    else
        dynbuf_append(ctx.out, "0")         // fallback
    end

    dynbuf_append(ctx.out, "))")
end codegen_common_sizeof_expr


(**
 * Emit INC / DEC statement (works for both statements and expressions)
 *
 * Statement context:   INC(x)      => x++
 *                      INC(x, 5)   => x += 5
 *
 * Expression context:  INC(x)      => x++
 *                      INC(x, 5)   => (x += 5)     <<-- parentheses added here
 *)
export recursive procedure codegen_common_inc_dec(n: const ^TNode, ctx: CodegenContext, as_statement: bool)
begin
    if n == nil then
        return
    end

    let is_compound: bool = (n.binary.right <> nil)

    if is_compound and not as_statement then
        dynbuf_append_char(ctx.out, '(')        // protect precedence
    end

    codegen_common_expr(n.binary.left, ctx)     // designator

    if is_compound then
        // compound for with step
        if n.kind == NODE_INC then
            dynbuf_append(ctx.out, " += ")
        else
            dynbuf_append(ctx.out, " -= ")
        end
        codegen_common_expr(n.binary.right, ctx)
    else
        // simple form
        if n.kind == NODE_INC then
            dynbuf_append(ctx.out, "++")
        else
            dynbuf_append(ctx.out, "--")
        end
    end

    if is_compound and not as_statement then
        dynbuf_append_char(ctx.out, ')')        // close protected parentheses
    end

    if as_statement then
        dynbuf_append(ctx.out, ";\n")
    end
end codegen_common_inc_dec


(**
 * Write out module prototype.
 *)
export procedure codegen_common_module_prototype(n: const ^TNode, ctx: CodegenContext)
begin
    // Return type
    if n.program_decl.return_type <> nil then
        emit_return_type(ctx.out, n.program_decl.return_type)
        dynbuf_append_char(ctx.out, ' ')
    else
        dynbuf_append(ctx.out, "void ")
    end

    // module name
    emit_program_c_name(ctx.out, n)

    // parameter list
    emit_param_list(ctx.out, n.program_decl.params, n.program_decl.param_count, true, false)
    dynbuf_append(ctx.out, ";\n\n")
end codegen_common_module_prototype


// const MAX_INCLUDE_PATH_LEN = 4096

(**
 * Emit a C #include from IMPORT ... FROM "path"
 * The string-literal token includes quotes.
 * .mh paths: emit the associated .h (same step/path); tmodc reads .mh at compile time only.
 *)
export procedure codegen_common_import(n: const ^TNode, ctx: CodegenContext)
begin
    var from_path: const ^char
    var path_len: size_t
    var include_path: array[4096] of char
    var package_path: const ^char = nil
    var package_len: size_t = 0
    var unit_name: const ^char = nil
    var unit_len: size_t = 0

    if n == nil or n.kind <> NODE_IMPORT then
        return
    end

    from_path := n.import_stmt.from_path
    path_len := n.import_stmt.path_len
    if from_path == nil or path_len == 0 then
        return
    end

    dynbuf_append(ctx.out, "#include ")
    if mh_path_is_mh(from_path, path_len) then
        if ctx.ast <> nil and ctx.ast.kind == NODE_PROGRAM then
            package_path := ctx.ast.program_decl.package_path
            package_len := ctx.ast.program_decl.package_path_len
            unit_name := ctx.ast.program_decl.name
            unit_len := ctx.ast.program_decl.name_len
        end
        if not mh_format_h_include(ctx.source_path, package_path, package_len,
                unit_name, unit_len, from_path, path_len,
                include_path, sizeof(include_path)) then
            return
        end
        dynbuf_append_char(ctx.out, '"')
        dynbuf_append(ctx.out, include_path)
        dynbuf_append_char(ctx.out, '"')
    else
        dynbuf_appendn(ctx.out, from_path, path_len)
    end
    dynbuf_append_char(ctx.out, '\n')
end codegen_common_import


begin
end CodegenCommon


(* msr/gk/msr *)
