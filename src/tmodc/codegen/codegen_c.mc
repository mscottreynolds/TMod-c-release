module tmodc.codegen.codegen_c(ctx: CodegenContext)

(**
 * TMod-c
 * By M. Scott Reynolds
 * Date 18 April 2026
 *
 * codegen_c.c -    Basic C code generator from Mod-c AST
 *              Phase 1: simple translation of program, declarations,
 *              statements, expressions, and array indexing.
 *              Updated 23 April 2026: WHILE, FOR, REPEAT, LOOP
 *              full IF/ELSIF/ELSE, array literals beyond {0}, and
 *              compound assignments, ASSERT, SIZEOF, and
 *              remaining small self-hosting fixes.
 * 07 May 2026  Add NODE_BREAK, NODE_CONTINUE
 * 14 May 2026  Refactored to use CodegenContext (DynBuf*, indent, parent, etc.)
 *              for cleaner recursion and future scope/defer support.
 * 30 May 2026  RENAMED from codegen.c to codegen_c.c
 * 10 June 2026 Add codegen for SWITCH (explicit breaks for no-fallthrough,
 *              ELSE required -> default:, comma labels as cascaded cases).
 * Port to TMod-c started 6 Oct 2026.
 * Port to TMod-c finished 10 Oct 2026.
 *)

import pNode, TNode, NODE_ASSERT, NODE_IF, NODE_WHILE, NODE_FOR, NODE_REPEAT_UNTIL, NODE_LOOP,
    NODE_SWITCH, TSwitchCase, NODE_BLOCK, NODE_RETURN, NODE_PROGRAM, NODE_BREAK,
    NODE_CONTINUE, NODE_DOC_COMMENT, NODE_PREPROCESSOR, NODE_DEFINE, NODE_EXPR_STMT,
    NODE_ASSIGN, NODE_DEFER, NODE_DEBUG, NODE_LET_DECL, NODE_VAR_DECL, NODE_CONST_DECL,
    NODE_PROC_DECL, NODE_FUNC_DECL, NODE_TYPE_DECL, NODE_INC, NODE_DEC, NODE_STRUCT_DECL,
    NODE_VAR_ITEM, NODE_CONST_ITEM, NODE_LET_ITEM, NODE_PARAM, NODE_PARAM_LIST,
    NODE_IMPORT, NODE_IMPORT_ITEM, NODE_FIELD_DECL, NODE_METHOD_TYPE, NODE_ARRAY_TYPE,
    NODE_ARRAY_LITERAL, NODE_ARRAY_INDEX, NODE_FIELD_ACCESS, NODE_ELSIF, NODE_ELSE,
    NODE_SIZEOF, NODE_COUNTOF, NODE_BINARY, NODE_UNARY, NODE_TERNARY, NODE_CAST,
    NODE_LITERAL, NODE_IDENT, NODE_CALL, NODE_PAREN, TVarItem,
    from tmodc.node
import size_t, snprintf, fprintf, exit, memcmp,
    from System
import stderr,
    from "stdio.h"
import VERSION_BASE 
    from "version.h"

import dynbuf_append_char, dynbuf_appendn, dynbuf_append,
    from tmodc.dynbuf
import TokenKind, TokenKind::to_string, TOK_KEYWORD_PROGRAM, TOK_KEYWORD_MODULE, 
    TOK_KEYWORD_HEADER, TOK_STRING,
    from tmodc.lexer.Lexer
import TType
    from tmodc.ttype

import CodegenContext, codegen_common_proc_or_func, ctx_push, codegen_common_expr,
    emit_indent, codegen_common_type_decl, emit_return_type, emit_doc_comment_as_c,
    codegen_common_preprocessor, codegen_common_define, emit_type_specifier,
    emit_let_binding_name, emit_let_value_array, emit_var_decl, codegen_common_inc_dec, 
    emit_array_type, codegen_common_array_literal, emit_param_list,
    emit_program_c_name, codegen_emit_var_item, codegen_common_module_prototype,
    codegen_common_import, codegen_type_is_open_slice, codegen_decl_opens_type_order,
    codegen_type_in_file, codegen_const_is_value, codegen_emit_type_preamble,
    codegen_type_order_skip, codegen_type_order_after_type, codegen_type_order_check,
    codegen_stmt_range_decls, codegen_unit_has_range, codegen_emit_range_helper,
    codegen_emit_slice_typedefs, codegen_slice_value_item, codegen_emit_slice_type_name,
    codegen_try_emit_slice_pack, codegen_try_emit_fixed_array,
    from tmodc.codegen.codegen_common
import codegen_dbc_emit_invariants, codegen_dbc_emit_ensures_to_func,
    codegen_dbc_emit_invariants_to_loop, codegen_dbc_emit_requires, 
    codegen_dbc_emit_ensures,
    from tmodc.codegen.codegen_dbc


(**
 * Generate C source code from the given AST in the CodegenContext.
 * The output is written into the provided DynBuf (which must be initialized),
 * also set in the CodegenContext.
 * Exits program on fatal error.
 *)
// export procedure codegen_c(ctx: CodegenContext) forward


// procedure codegen_c_stmt(n: const ^TNode, ctx: CodegenContext) forward
// procedure codegen_c_block(n: const ^TNode, ctx: CodegenContext) forward
// procedure codegen_c_if_stmt(n: const ^TNode, ctx: CodegenContext) forward
// procedure codegen_c_while_stmt(n: const ^TNode, ctx: CodegenContext) forward
// procedure codegen_c_for_stmt(n: const ^TNode, ctx: CodegenContext) forward
// procedure codegen_c_repeat_until_stmt(n: const ^TNode, ctx: CodegenContext) forward
// procedure codegen_c_loop_stmt(n: const ^TNode, ctx: CodegenContext) forward
// procedure codegen_c_switch_stmt(n: const ^TNode, ctx: CodegenContext) forward
// procedure codegen_c_defer_stmt(n: const ^TNode, ctx: CodegenContext) forward
// procedure codegen_c_assert_stmt(n: const ^TNode, ctx: CodegenContext) forward
// procedure codegen_c_proc_or_func(n: const ^TNode, ctx: CodegenContext) forward
// procedure codegen_c_program(n: const ^TNode, ctx: CodegenContext) forward
// procedure codegen_c_type_decl(n: const ^TNode, ctx: CodegenContext) forward


(* ================================================
 * Codegen Node and Context routines
 * ================================================ *)


(**
 * Emit PROCEDURE or FUNCTION declaration.
 * Maps to C function with proper return type and parameters.
 * Body is emitted as a block.
 * If no body is defined, treat it as a prototype.
 *)
recursive procedure codegen_c_proc_or_func(n: const ^TNode, ctx: CodegenContext)
begin
    if n == nil then
        return
    end

    codegen_common_proc_or_func(n, ctx)

    // Body block
    if n.proc_decl.body <> nil then
        var child: CodegenContext;

        dynbuf_append_char(ctx.out, '\n')
        child := ctx_push(@ctx, n)
        codegen_c_block(n.proc_decl.body, child)
    else
        // Prototype function declaration
        dynbuf_append_char(ctx.out, ';')
    end
    dynbuf_append(ctx.out, "\n")
end codegen_c_proc_or_func


(**
 * Emit DEFER (phase 1: simple comment wrapper).
 *)
procedure codegen_c_defer_stmt(n: const ^TNode, ctx: CodegenContext)
begin
    if n == nil then
        return
    end

    dynbuf_append(ctx.out, "/* DEFER begin */\n")
end codegen_c_defer_stmt


(**
 * Emit DEBUG statements if debug flag has been set in the context.
 *)
recursive procedure codegen_c_debug_stmt(n: const ^TNode, ctx: CodegenContext)
begin
    if n == nil then
        return
    end

    if ctx.debug_enabled then
        // Generate code that followed a debug statement
        dynbuf_append(ctx.out, "/* DEBUG */\n")
        codegen_c_stmt(n.debug_stmt.action, ctx)
    end
end codegen_c_debug_stmt


(**
 * Emit ASSERT (cond [, hint])
 *)
procedure codegen_c_assert_stmt(n: const ^TNode, ctx: CodegenContext)
begin
    if n == nil or n.kind <> NODE_ASSERT or ctx.assert_off then
        return
    end

    dynbuf_append(ctx.out, "assert(")
    codegen_common_expr(n.assert_stmt.condition, ctx)
    dynbuf_append(ctx.out, ");")

    if n.assert_stmt.const_expr <> nil then
        dynbuf_append(ctx.out, " /* ")
        codegen_common_expr(n.assert_stmt.const_expr, ctx)
        dynbuf_append(ctx.out, " */")
    end

    dynbuf_append(ctx.out, "\n")
end codegen_c_assert_stmt


(**
 * Emit IF / ELSIF / ELSE chain.
 * Handles the full TMod-c if-then-elsif-else-end structure.
 *)
recursive procedure codegen_c_if_stmt(n: const ^TNode, ctx: CodegenContext)
begin
    var else_: const ^TNode
    var elsif_: const ^TNode

    if n == nil or n.kind <> NODE_IF then
        dynbuf_append(ctx.out, "/* TODO: codegen_c_if_stmt: invalid if node */\n")
        return
    end

    dynbuf_append(ctx.out, "if (")
    codegen_common_expr(n.if_stmt.cond, ctx)
    dynbuf_append(ctx.out, ")\n")

    // if statements are stored as BLOCKs, with will take care of the matching {} pairs.
    begin
        var child: CodegenContext = ctx_push(@ctx, n)
        codegen_c_stmt(n.if_stmt.then_, child)
    end

    // ELSIF chain.
    // Final else statement is parsed onto the last elsif.
    else_ := n.if_stmt.else_
    elsif_ := n.if_stmt.elsif_
    while elsif_ <> nil do
        var child: CodegenContext

        emit_indent(ctx.out, ctx.indent)
        dynbuf_append(ctx.out, "else if (")

        codegen_common_expr(elsif_.if_stmt.cond, ctx)
        dynbuf_append(ctx.out, ")\n")

        child := ctx_push(@ctx, elsif_)
        codegen_c_stmt(elsif_.if_stmt.then_, child)

        else_ := elsif_.if_stmt.else_
        elsif_ := elsif_.if_stmt.elsif_
    end

    // Optional ELSE
    if else_ <> nil then
        var child: CodegenContext

        emit_indent(ctx.out, ctx.indent)
        dynbuf_append(ctx.out, "else\n")

        child := ctx_push(@ctx, n)
        codegen_c_stmt(else_, child)
    end
end codegen_c_if_stmt


(**
 * A positive BOUND emits a trip counter. An omitted BOUND and LOOP BOUND 0 do not.
 * --assert-off omits the counter. --dbc-off keeps it. 
 *)
function codegen_c_bound_active(has_bound: bool, bound_value: int, ctx: CodegenContext): bool
begin
    return has_bound and (bound_value > 0) and not ctx.assert_off   // TODO: why not --dbc-off?
end codegen_c_bound_active


procedure codegen_c_emit_bound_name(ctx: CodegenContext, n: const ^TNode)
begin
    var buf: array[32] of char

    dynbuf_append(ctx.out, "__bound_l")
    snprintf(buf, sizeof(buf), "%d_c%d", n.token.line, n.token.column)
    dynbuf_append(ctx.out, buf)
end codegen_c_emit_bound_name


procedure codegen_c_emit_bound_init(n: const ^TNode, ctx: CodegenContext)
begin
    emit_indent(ctx.out, ctx.indent)
    dynbuf_append(ctx.out, "cardinal ")
    codegen_c_emit_bound_name(ctx, n)
    dynbuf_append(ctx.out, " = 0;\n")
end codegen_c_emit_bound_init


procedure codegen_c_emit_bound_check(n: const ^TNode, value: int, ctx: CodegenContext)
begin
    var buf: array[32] of char

    emit_indent(ctx.out, ctx.indent)
    dynbuf_append(ctx.out, "assert(")
    codegen_c_emit_bound_name(ctx, n)
    dynbuf_append(ctx.out, " < ")
    snprintf(buf, sizeof(buf), "%u", value as cardinal)
    dynbuf_append(ctx.out, buf)
    dynbuf_append(ctx.out, ");\n")
    emit_indent(ctx.out, ctx.indent)
    codegen_c_emit_bound_name(ctx, n)
    dynbuf_append(ctx.out, "++;\n")
end codegen_c_emit_bound_check


(**
 * Emit WHILE ... DO ... END
 *)
recursive procedure codegen_c_while_stmt(n: const ^TNode, ctx: CodegenContext)
begin
    var active: bool = false

    if n == nil or n.kind <> NODE_WHILE then
        return
    end

    active := codegen_c_bound_active(n.while_stmt.has_bound, n.while_stmt.bound_value, ctx)
    if active then
        dynbuf_append(ctx.out, "{\n")
        inc(ctx.indent)
        codegen_c_emit_bound_init(n, ctx)
        emit_indent(ctx.out, ctx.indent)
    end

    dynbuf_append(ctx.out, "while (")
    codegen_common_expr(n.while_stmt.cond, ctx)
    dynbuf_append(ctx.out, ")\n")

    emit_indent(ctx.out, ctx.indent)
    dynbuf_append(ctx.out, "{\n")
    inc(ctx.indent)

    begin
        var child: CodegenContext = ctx_push(@ctx, n)

        child.enclosing_loop := n               // important for BREAK/CONTINUE
        if active then
            codegen_c_emit_bound_check(n, n.while_stmt.bound_value, child)
        end
        codegen_dbc_emit_invariants(n, child)
        codegen_c_stmt(n.while_stmt.body, child)
        dec(ctx.indent)
        emit_indent(ctx.out, ctx.indent)
        dynbuf_append(ctx.out, "}\n")
        codegen_dbc_emit_invariants(n, ctx)
    end
    if active then
        dec(ctx.indent)
        emit_indent(ctx.out, ctx.indent)
        dynbuf_append(ctx.out, "}\n")
    end
end codegen_c_while_stmt


(**
 * Emit FOR ... TO/DOWNTO ... BY ... DO ... END
 *)
recursive procedure codegen_c_for_stmt(n: const ^TNode, ctx: CodegenContext)
begin
    var buf: array[32] of char

    if n == nil or n.kind <> NODE_FOR then
        return
    end

    dynbuf_append(ctx.out, "{\n")
    inc(ctx.indent)

    // Evaluate end bound once, in the index type
    emit_indent(ctx.out, ctx.indent)
    if n.for_stmt.index_type <> nil then
        emit_type_specifier(ctx.out, n.for_stmt.index_type,
            nil, 0, false, false, false, true)
        dynbuf_append_char(ctx.out, ' ')
    else
        dynbuf_append(ctx.out, "const integer ")
    end
    dynbuf_append(ctx.out, "__for_end_l")
    snprintf(buf, sizeof(buf), "%d_c%d", n.token.line, n.token.column)
    dynbuf_append(ctx.out, buf)
    dynbuf_append(ctx.out, " = (")
    codegen_common_expr(n.for_stmt.end_, ctx)
    dynbuf_append(ctx.out, ");\n")

    emit_indent(ctx.out, ctx.indent)
    dynbuf_append(ctx.out, "for (")
    if n.for_stmt.declares then
        if n.for_stmt.index_type <> nil then
            emit_type_specifier(ctx.out, n.for_stmt.index_type,
                nil, 0, false, false, false, false)
            dynbuf_append_char(ctx.out, ' ')
        else
            dynbuf_append(ctx.out, "integer ")
        end
    end
    dynbuf_appendn(ctx.out, n.for_stmt.var_name, n.for_stmt.var_len)
    dynbuf_append(ctx.out, " = ")
    codegen_common_expr(n.for_stmt.start_, ctx)
    dynbuf_append(ctx.out, "; ")

    // Condition. Same type as the index.
    dynbuf_appendn(ctx.out, n.for_stmt.var_name, n.for_stmt.var_len)

    if n.for_stmt.step >= 0 then
        dynbuf_append(ctx.out, " <= __for_end_l")
    else
        dynbuf_append(ctx.out, " >= __for_end_l")
    end
    snprintf(buf, sizeof(buf), "%d_c%d", n.token.line, n.token.column)
    dynbuf_append(ctx.out, buf)
    dynbuf_append(ctx.out, "; ")

    // increment / decrement by step
    dynbuf_appendn(ctx.out, n.for_stmt.var_name, n.for_stmt.var_len)
    if n.for_stmt.step == 1 then
        dynbuf_append(ctx.out, "++")
    elsif n.for_stmt.step == -1 then
        dynbuf_append(ctx.out, "--")
    elsif n.for_stmt.step > 0 then
        dynbuf_append(ctx.out, " += ")
        // Simple integer literal for step
        snprintf(buf, sizeof(buf), "%d", n.for_stmt.step)
        dynbuf_append(ctx.out, buf)
    else
        dynbuf_append(ctx.out, " -= ")
        snprintf(buf, sizeof(buf), "%d", -n.for_stmt.step)
        dynbuf_append(ctx.out, buf)
    end

    dynbuf_append(ctx.out, ")\n")

    emit_indent(ctx.out, ctx.indent)
    dynbuf_append(ctx.out, "{\n")
    inc(ctx.indent)
    begin
        var child: CodegenContext = ctx_push(@ctx, n)

        child.enclosing_loop := n
        codegen_dbc_emit_invariants(n, child)
        codegen_c_stmt(n.for_stmt.body, child)
        dec(ctx.indent)
    end

    emit_indent(ctx.out, ctx.indent)
    dynbuf_append(ctx.out, "}\n")
    codegen_dbc_emit_invariants(n, ctx)

    dec(ctx.indent)
    emit_indent(ctx.out, ctx.indent)
    dynbuf_append(ctx.out, "}\n")
end codegen_c_for_stmt


(**
 * Emit REPEAT ... UNTIL ...
 *)
recursive procedure codegen_c_repeat_until_stmt(n: const ^TNode, ctx: CodegenContext)
begin
    var active: bool = false

    if n == nil or n.kind <> NODE_REPEAT_UNTIL then
        return
    end

    active := codegen_c_bound_active(n.repeat_until.has_bound, n.repeat_until.bound_value, ctx)
    if active then
        dynbuf_append(ctx.out, "{\n")
        inc(ctx.indent)
        codegen_c_emit_bound_init(n, ctx)
        emit_indent(ctx.out, ctx.indent)
    end

    dynbuf_append(ctx.out, "do\n")

    emit_indent(ctx.out, ctx.indent)
    dynbuf_append(ctx.out, "{\n")
    inc(ctx.indent)
    begin
        var child: CodegenContext = ctx_push(@ctx, n)

        if active then
            codegen_c_emit_bound_check(n, n.repeat_until.bound_value, child)
        end
        codegen_dbc_emit_invariants(n, child)
        codegen_c_stmt(n.repeat_until.body, child)
        dec(ctx.indent)
    end
    emit_indent(ctx.out, ctx.indent)
    dynbuf_append(ctx.out, "}\n")

    emit_indent(ctx.out, ctx.indent)
    dynbuf_append(ctx.out, "while (!(")
    codegen_common_expr(n.repeat_until.cond, ctx)
    dynbuf_append(ctx.out, "));\n")
    codegen_dbc_emit_invariants(n, ctx)
    if active then
        dec(ctx.indent)
        emit_indent(ctx.out, ctx.indent)
        dynbuf_append(ctx.out, "}\n")
    end
end codegen_c_repeat_until_stmt


(**
 * Emit LOOP ... END (infinite loop)
 *)
recursive procedure codegen_c_loop_stmt(n: const ^TNode, ctx: CodegenContext)
begin
    var active: bool = false

    if n == nil or n.kind <> NODE_LOOP then
        return
    end

    active := codegen_c_bound_active(n.loop_stmt.has_bound, n.loop_stmt.bound_value, ctx)
    if active then
        dynbuf_append(ctx.out, "{\n")
        inc(ctx.indent)
        codegen_c_emit_bound_init(n, ctx)
        emit_indent(ctx.out, ctx.indent)
    end

    dynbuf_append(ctx.out, "while (1)\n")

    emit_indent(ctx.out, ctx.indent)
    dynbuf_append(ctx.out, "{\n")
    inc(ctx.indent)
    begin
        var child: CodegenContext = ctx_push(@ctx, n)
        child.enclosing_loop := n
        if active then
            codegen_c_emit_bound_check(n, n.loop_stmt.bound_value, child)
        end
        codegen_dbc_emit_invariants(n, child)
        codegen_c_stmt(n.loop_stmt.body, child)
        dec(ctx.indent)
    end
    emit_indent(ctx.out, ctx.indent)
    dynbuf_append(ctx.out, "}\n")
    codegen_dbc_emit_invariants(n, ctx)
    if active then
        dec(ctx.indent)
        emit_indent(ctx.out, ctx.indent)
        dynbuf_append(ctx.out, "}\n")
    end
end codegen_c_loop_stmt


(**
 * Emit SWITCH ... OF ... CASE ... ELSE ... END
 * Maps to a C switch. No fallthrough (we emit explic break; after each arm's body).
 * Comma labels become successive "case X:" (they share the following body until the break)
 * ELSE (required in source) becomes "default". Labels written on ELSE are case
 * labels before that default, so default stays last. A break; is emitted after
 * the defualt arm for symetry.
 *)
recursive procedure codegen_c_switch_stmt(n: const ^TNode, ctx: CodegenContext)
begin
    if n == nil or n.kind <> NODE_SWITCH then
        dynbuf_append(ctx.out, "/* TODO: codegen_c_switch_stmt: invalid switch node */\n")
        return
    end

    // The caller (codegen_c_stmt) has already done emit_indent for the statement start.
    dynbuf_append(ctx.out, "switch (")
    codegen_common_expr(n.switch_stmt.expr, ctx)
    dynbuf_append(ctx.out, ")\n")

    // Opening { for the switch (at the same indent level as the "switch" line).
    emit_indent(ctx.out, ctx.indent)
    dynbuf_append(ctx.out, "{\n")

    // Everything for cases/default/breaks + the arm bodies (which are NODE_BLOCKS)
    // lives at +1
    begin
        var arm_ctx: CodegenContext = ctx_push(@ctx, n)
        var i: size_t
        var k: size_t

        arm_ctx.indent := ctx.indent + 1

        // CASE arms (zero or more)
        for i := 1 to n.switch_stmt.case_count do 
            var c: ^TSwitchCase = n.switch_stmt.cases[i-1]
            var j: size_t

            if c == nil then
                continue
            end

            for j := 1 to c.label_count do
                emit_indent(ctx.out, arm_ctx.indent)
                dynbuf_append(ctx.out, "case ")
                codegen_common_expr(c.labels[j-1], arm_ctx)
                dynbuf_append(ctx.out, ":\n")
            end

            // Body is a statement-sequence -> NODE_BLOCK from parse_statement_sequence.
            // It will emit its own { ... } (with inner indent + 1) and handle
            // any defers in the arm.
            codegen_c_stmt(c.body, arm_ctx)

            // Envorce TMod-c "no fallthrough" semantics in the generated C.
            emit_indent(ctx.out, arm_ctx.indent)
            dynbuf_append(ctx.out, "break;\n")
        end

        // ELSE labels, then default. else: and else default: have no labels.
        for k := 1 to n.switch_stmt.else_label_count do
            emit_indent(ctx.out, arm_ctx.indent)
            dynbuf_append(ctx.out, "case ")
            codegen_common_expr(n.switch_stmt.else_labels[k-1], arm_ctx)
            dynbuf_append(ctx.out, ":\n")
        end

        // Else (required) -> default
        emit_indent(ctx.out, arm_ctx.indent)
        dynbuf_append(ctx.out, "default:\n")
        codegen_c_stmt(n.switch_stmt.else_body, arm_ctx)

        // Explicit break after the final arm too (symmetry + matches "after each arm"
        // comment)
        emit_indent(ctx.out, arm_ctx.indent)
        dynbuf_append(ctx.out, "break;\n")
    end

    // Close the switch compound statement.
    emit_indent(ctx.out, ctx.indent)
    dynbuf_append(ctx.out, "}\n")
end codegen_c_switch_stmt


(**
 * Emit a TYPE declaration.
 * Simple types for now.
 *)
procedure codegen_c_type_decl(n: const ^TNode, ctx: CodegenContext)
begin
    if n == nil then
        return
    end

    // If type is exported, skip because they will be exported in the definition header.
    if codegen_type_in_file(n, false) then
        codegen_common_type_decl(n, ctx)
    end

end codegen_c_type_decl


(**
 * Index of stmt in block->block.stmts, or (size_t) - 1 if not direct child.
 * DEFER nodes are stored both in stmts[] and in defers[]; pointer equality
 * is the link.
 *)
function codegen_c_block_stmt_index(block: const ^TNode, stmt: const ^TNode): size_t
begin
    var i: size_t

    if block == nil or block.kind <> NODE_BLOCK or stmt == nil then
        return (-1) as size_t
    end

    for i := 1 to block.block.count do
        if block.block.stmts[i-1] == stmt then
            return i-1
        end
    end
    return (-1) as size_t

end codegen_c_block_stmt_index


function codegen_c_block_has_reached_defer(block: const ^TNode, cutoff: size_t): bool
begin
    var i: size_t
    var at: size_t

    if block == nil or block.kind <> NODE_BLOCK then
        return false
    end

    for i := 1 to block.block.defer_count do
        var d: const ^TNode = block.block.defers[i-1]
        if d == nil then
            continue
        end
        at := codegen_c_block_stmt_index(block, d)
        if at <> (-1) as size_t and at < cutoff then
            return true
        end
    end
    return false

end codegen_c_block_has_reached_defer


(**
 * Emit a DEFER statement.
 * C2y / Language Report 7.3: a defer runs only if contorl passed the
 * DEFER stateent. ctx.stmt_index is the cutoff in this block (see
 * CodegenContext.stmt_index); LIFO amongh those that qualify.
 *)
recursive procedure codegen_c_emit_defers(block_node: const ^TNode, ctx: CodegenContext)
begin
    var cutoff: size_t
    var i: size_t

    if block_node == nil or block_node.kind <> NODE_BLOCK then
        return
    end

    cutoff := ctx.stmt_index

    // Emit in reverse order (LIFO)
    for i := block_node.block.defer_count downto 1 do
        var d: const ^TNode = block_node.block.defers[i - 1]
        var at: size_t

        if d == nil then
            continue
        end
        at := codegen_c_block_stmt_index(block_node, d)
        if at == (-1) as size_t or at >= cutoff then
            continue
        end

        emit_indent(ctx.out, ctx.indent)
        dynbuf_append(ctx.out, "/* DEFER end */\n")
        codegen_c_stmt(d.defer_stmt.action, ctx)
    end
end codegen_c_emit_defers


(**
 * Emit defers by walking up the context chain until we reach the
 * enclosing function. Used by RETURN statements.
 *)
recursive procedure codegen_c_emit_defers_to_func(ctx: CodegenContext)
begin
    var current: CodegenContext = ctx
    var target_func: const ^TNode = ctx.enclosing_func

    while current.parent_ctx <> nil do
        if current.parent_node <> nil and current.parent_node.kind == NODE_BLOCK then
            if codegen_c_block_has_reached_defer(current.parent_node, current.stmt_index) then
                emit_indent(ctx.out, ctx.indent)
                dynbuf_append(ctx.out, "/* DEFER cleanup (unwinding to function) */\n")
                codegen_c_emit_defers(current.parent_node, current)
            end
        end

        // Stop when w ereach the function body block
        if current.enclosing_func <> nil and current.parent_node == target_func then
            break
        end

        current := current.parent_ctx^
    end
end codegen_c_emit_defers_to_func


(**
 * Emit defers by walking up the context chain until we reach the
 * enclosing loop. Used by BREAK and CONTINUE statements.
 *)
recursive procedure codegen_c_emit_defers_to_loop(ctx: CodegenContext)
begin
    var current: CodegenContext = ctx
    var target_loop: const ^TNode = ctx.enclosing_loop

    while current.parent_ctx <> nil do
        if current.parent_node <> nil and current.parent_node.kind == NODE_BLOCK then
            if codegen_c_block_has_reached_defer(current.parent_node, current.stmt_index) then
                dynbuf_append(ctx.out, "/* DEFER cleanup (unwinding to loop) */\n")
                codegen_c_emit_defers(current.parent_node, current)
            end
        end

        // Stop before processing the loop's own block
        if current.parent_node <> nil and current.parent_node == target_loop then
            break
        end

        current := current.parent_ctx^
    end
end codegen_c_emit_defers_to_loop


(*
 * True when this RETURN will run a DEFER.
 * Same walk and stop as codegen_c_emit_defers_to_func.
 * The return temporary exists only then.
 *)
function codegen_c_return_has_defer(ctx: CodegenContext): bool
begin
    var current: CodegenContext = ctx
    var target_func: const ^TNode = ctx.enclosing_func

    while current.parent_ctx <> nil do
        if current.parent_node <> nil and current.parent_node.kind == NODE_BLOCK then
            if codegen_c_block_has_reached_defer(current.parent_node, current.stmt_index) then
                return true
            end
        end

        if current.enclosing_func <> nil and current.parent_node == target_func then
            break
        end

        current := current.parent_ctx^
    end
    return false
end codegen_c_return_has_defer


procedure codegen_c_emit_return_expr(n: const ^TNode, ctx: CodegenContext)
begin
    var ret_type: const ^TType = nil

    if n == nil then
        return
    end
    if ctx.enclosing_func <> nil then
        ret_type := ctx.enclosing_func.func_decl.return_type
    elsif ctx.ast <> nil and ctx.ast.kind == NODE_PROGRAM then
        ret_type := ctx.ast.program_decl.return_type
    end
    if not codegen_try_emit_slice_pack(n.ret.expr, ret_type, ctx) and
            not codegen_try_emit_fixed_array(n.ret.expr, ret_type, ctx) then
        codegen_common_expr(n.ret.expr, ctx)
    end
end codegen_c_emit_return_expr


(**
 * Emit RETURN statement with proper DEFER cleanup.
 * Grammar: "RETURN" [ expression ]
 *)
recursive procedure codegen_c_return_stmt(n: const ^TNode, ctx: CodegenContext)
begin
    if n == nil or n.kind <> NODE_RETURN then
        return
    end

    codegen_dbc_emit_ensures_to_func(ctx)

    if n.ret.expr <> nil then
        // Capture only when a reached DEFER will run. The temporary
        // keeps the value stable across that cleanup.
        if codegen_c_return_has_defer(ctx) then
            var line: int = n.token.line
            var ret_type: ^TType = nil
            var buf: array[32] of char

            dynbuf_append(ctx.out, "/* return value captured before defers */\n")

            emit_indent(ctx.out, ctx.indent)

            if ctx.enclosing_func <> nil then
                ret_type := ctx.enclosing_func.func_decl.return_type
            elsif ctx.ast <> nil and ctx.ast.kind == NODE_PROGRAM then
                ret_type := ctx.ast.program_decl.return_type
            end
            emit_return_type(ctx.out, ret_type)

            dynbuf_append_char(ctx.out, ' ')
            dynbuf_append(ctx.out, "__ret_l")

            snprintf(buf, sizeof(buf), "%d", line)
            dynbuf_append(ctx.out, buf)

            dynbuf_append(ctx.out, " = ")
            codegen_c_emit_return_expr(n, ctx)
            dynbuf_append(ctx.out, ";\n")

            codegen_c_emit_defers_to_func(ctx)

            emit_indent(ctx.out, ctx.indent)
            dynbuf_append(ctx.out, "return __ret_l")
            dynbuf_append(ctx.out, buf)
            dynbuf_append(ctx.out, ";\n")
        else
            emit_indent(ctx.out, ctx.indent)
            dynbuf_append(ctx.out, "return ")
            codegen_c_emit_return_expr(n, ctx)
            dynbuf_append(ctx.out, ";\n")
        end
    else
        // Plain return with no value
        codegen_c_emit_defers_to_func(ctx)

        emit_indent(ctx.out, ctx.indent)
        dynbuf_append(ctx.out, "return;\n")
    end
end codegen_c_return_stmt


(**
 * Emit BREAK statement with proper DEFER cleaup
 * Grammar "BREAK"
 *)
recursive procedure codegen_c_break_stmt(n: const ^TNode, ctx: CodegenContext)
begin
    if n == nil or n.kind <> NODE_BREAK then
        return
    end

    // 1. Run any pending DEFERs for the current enclosing block
    codegen_c_emit_defers_to_loop(ctx)

    codegen_dbc_emit_invariants_to_loop(ctx)

    // 2. Emit the actual break
    emit_indent(ctx.out, ctx.indent)
    dynbuf_append(ctx.out, "break;\n")
end codegen_c_break_stmt


(**
 * Emit CONTINUE statement wiht proper DEFER cleanup.
 * Grammar: "CONTINUE"
 *)
recursive procedure codegen_c_continue_stmt(n: const ^TNode, ctx: CodegenContext)
begin
    if n == nil or n.kind <> NODE_CONTINUE then
        return
    end

    // 1. Run any pending DEFERs for the current enclosing block
    codegen_c_emit_defers_to_loop(ctx)

    codegen_dbc_emit_invariants_to_loop(ctx)

    // 2. Emit the actual continue
    emit_indent(ctx.out, ctx.indent)
    dynbuf_append(ctx.out, "continue;\n")
end codegen_c_continue_stmt


function codegen_c_peel_type(ty: const ^TType): const ^TType
begin
    if ty <> nil and ty.resolved_type <> nil then
        return ty.resolved_type
    end
    return ty
end codegen_c_peel_type


(*
 * Fixed array, indlucding a written bound of 0. Not a slice or [*].
 *)
function codegen_c_fixed_array(ty: const ^TType): const ^TType
begin
    ty := codegen_c_peel_type(ty)
    if ty == nil or not ty.is_array or ty.is_slice or ty.is_incomplete or
            ty.is_pointer or ty.element_type == nil then
        return nil
    end
    return ty
end codegen_c_fixed_array


function codegen_c_type_is_char(ty: const ^TType): bool
begin
    ty := codegen_c_peel_type(ty)
    if ty == nil or ty.is_pointer or ty.is_array or ty.name == nil or
            ty.name_len <> 4 then
        return false
    end
    return memcmp(ty.name, "char", 4) == 0
end codegen_c_type_is_char


function codegen_c_unwrap_paren(n: const ^TNode): const ^TNode
begin
    var dn: const ^TNode = n

    while dn <> nil and dn.kind == NODE_PAREN do
        dn := dn.paren.expr
    end
    return dn
end codegen_c_unwrap_paren


function codegen_c_is_hex(c: char): bool
begin
    return (c >= '0' and c <= '9') or (c >= 'a' and c <= 'f') or
        (c >= 'A' and c <= 'F')
end codegen_c_is_hex


(*
 * Characters is a string literal. Quotes and the implicit null are not counted.
 * One escape is one character.
 *)
function codegen_c_string_chars(n: const ^TNode): size_t
begin
    var s: const ^char = nil
    var len: size_t = 0
    var i: size_t = 0
    var nchars: size_t = 0

    if n == nil or n.kind <> NODE_LITERAL or n.token.kind <> TOK_STRING or
            n.token.start == nil or n.token.length < 2 then
        return 0
    end
    s := n.token.start
    len := n.token.length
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
                if i + 1 < len and codegen_c_is_hex(s[i]) then
                    inc(i)
                end
                if i + 1 < len and codegen_c_is_hex(s[i]) then
                    inc(i)
                end
            elsif s[i] >= '0' and s[i] <= '7' then
                inc(i)
                if i + 1 < len and s[i] >= '0' and s[i] <= '7' then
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
end codegen_c_string_chars


procedure codegen_c_reject_array_init(n: const ^TNode, what: const ^char,
        got: size_t, room: size_t)
begin
    if n == nil then
        fprintf(stderr, "ERROR: codegen_c_reject_array_init: %s\n", what)
    else
        fprintf(stderr,
            "ERROR: line %d col %d: codegen_c_reject_array_init: %s has %zu items; the array has %zu\n",
            n.token.line, n.token.column, what, got, room)
    end
    exit(1)
end codegen_c_reject_array_init


(*
 * Too many brace elements, or a string longer than a char array, is an error.
 * A short brace list is emitted unchanged. C zero-fills that tail.
 *)
recursive procedure codegen_c_check_array_initializer(ty: const ^TType, n: const ^TNode)
begin
    var arr: const ^TType = nil
    var i: size_t = 0
    var nchars: size_t = 0

    n := codegen_c_unwrap_paren(n)
    arr := codegen_c_fixed_array(ty)
    if arr == nil or n == nil then
        return
    end
    if n.kind == NODE_LITERAL and n.token.kind == TOK_STRING and
            codegen_c_type_is_char(arr.element_type) then
        nchars := codegen_c_string_chars(n)
        // if nchars > arr.array_size then
        //     codegen_c_reject_array_init(n, "string initializer",
        //         nchars, arr.array_size)
        if nchars >= arr.array_size then
            codegen_c_reject_array_init(n,
                "string initializer, including the trailing null,",
                nchars + 1, arr.array_size)
        end
        return
    end
    if n.kind <> NODE_ARRAY_LITERAL then
        return
    end
    if n.array_literal.count > arr.array_size then
        codegen_c_reject_array_init(n, "brace initializer",
            n.array_literal.count, arr.array_size)
    end
    if not arr.element_type.is_array then
        return
    end
    for i := 1 to n.array_literal.count do
        codegen_c_check_array_initializer(arr.element_type,
            n.array_literal.elements[i - 1])
    end
end codegen_c_check_array_initializer


function codegen_c_char_string_init(ty: const ^TType, n: const ^TNode): bool
begin
    var arr: const ^TType = nil

    n := codegen_c_unwrap_paren(n)
    arr := codegen_c_fixed_array(ty)
    if arr == nil or n == nil or n.kind <> NODE_LITERAL or
            n.token.kind <> TOK_STRING then
        return false
    end
    return codegen_c_type_is_char(arr.element_type)
end codegen_c_char_string_init


(*
 * C name of one VAR / COST / LET item.
 *)
procedure codegen_c_emit_item_name(n: const ^TNode, item: const ^TNode, ctx: CodegenContext)
begin
    if n.kind == NODE_LET_DECL then
        emit_let_binding_name(ctx.out, item.var_item.name, item.var_item.name_len, item)
    else
        dynbuf_appendn(ctx.out, item.var_item.name, item.var_item.name_len)
    end
end codegen_c_emit_item_name


(*
 * Brace list used as a value. C has no brace expression, so the list
 * is a compound literal of ty. Nested braces stay initializer lists.
 * A ternary repeats the same array type on each brace arm.
 *)
recursive procedure codegen_c_emit_array_value(n: const ^TNode, ty: const ^TType, ctx: CodegenContext)
begin
    if n == nil then
        return
    end
    if n.kind == NODE_ARRAY_LITERAL then
        dynbuf_append_char(ctx.out, '(')
        emit_array_type(ctx.out, ty, nil, 0)
        dynbuf_append_char(ctx.out, ')')
        codegen_common_array_literal(n, ctx)
    elsif n.kind == NODE_TERNARY then
        dynbuf_append_char(ctx.out, '(')
        codegen_common_expr(n.ternary.cond, ctx)
        dynbuf_append(ctx.out, " ? ")
        codegen_c_emit_array_value(n.ternary.then_expr, ty, ctx)
        dynbuf_append(ctx.out, " : ")
        codegen_c_emit_array_value(n.ternary.else_expr, ty, ctx)
        dynbuf_append_char(ctx.out, ')')
    elsif n.kind == NODE_PAREN then
        codegen_c_emit_array_value(n.paren.expr, ty, ctx)
    else
        codegen_common_expr(n, ctx)
    end
end codegen_c_emit_array_value


(*
 * Local array whose initializer is not a brace list. Copy the value in.
 * unsigned char may alias the object. A string copies its characters and
 * the null when the array has room, then zeros the tail.
 *)
procedure codegen_c_emit_array_copy(n: const ^TNode, item: const ^TNode, ctx: CodegenContext)
begin
    var buf: array[512] of char
    var ind: integer = 0
    var is_str: bool = false
    var ncopy: size_t = 0
    var arr: const ^TType = nil

    ind := ctx.indent
    is_str := codegen_c_char_string_init(item.var_item.item_type,
        item.var_item.initializer)
    if is_str then
        arr := codegen_c_fixed_array(item.var_item.item_type)
        ncopy := codegen_c_string_chars(
            codegen_c_unwrap_paren(item.var_item.initializer))
        if arr <> nil and ncopy >= arr.array_size then
            codegen_c_reject_array_init(
                codegen_c_unwrap_paren(item.var_item.initializer),
                "string initializer, including the trailing null,", ncopy + 1, arr.array_size)
        end
        inc(ncopy)
    end
    dynbuf_append(ctx.out, "{\n")
    inc(ind)
    emit_indent(ctx.out, ind)
    snprintf(buf, sizeof(buf), "unsigned char *__ad_l%d_c%d;\n",
        item.token.line, item.token.column)
    dynbuf_append(ctx.out, buf)
    emit_indent(ctx.out, ind)
    snprintf(buf, sizeof(buf), "const unsigned char *__as_l%d_c%d;\n",
        item.token.line, item.token.column)
    dynbuf_append(ctx.out, buf)
    emit_indent(ctx.out, ind)
    snprintf(buf, sizeof(buf), "integer __an_l%d_c%d;\n",
        item.token.line, item.token.column)
    dynbuf_append(ctx.out, buf)
    emit_indent(ctx.out, ind)
    snprintf(buf, sizeof(buf), "integer __ai_l%d_c%d;\n",
        item.token.line, item.token.column)
    dynbuf_append(ctx.out, buf)
    if is_str then
        emit_indent(ctx.out, ind)
        snprintf(buf, sizeof(buf), "integer __ns_l%d_c%d = %zu;\n",
            item.token.line, item.token.column, ncopy)
        dynbuf_append(ctx.out, buf)
    end
    emit_indent(ctx.out, ind)
    snprintf(buf, sizeof(buf), "__ad_l%d_c%d = (unsigned char *)",
        item.token.line, item.token.column)
    dynbuf_append(ctx.out, buf)
    codegen_c_emit_item_name(n, item, ctx)
    dynbuf_append(ctx.out, ";\n")
    emit_indent(ctx.out, ind)
    snprintf(buf, sizeof(buf), "__as_l%d_c%d = (const unsigned char*)(",
        item.token.line, item.token.column)
    dynbuf_append(ctx.out, buf)
    codegen_c_emit_array_value(item.var_item.initializer, item.var_item.item_type, ctx)
    dynbuf_append(ctx.out, ");\n")
    emit_indent(ctx.out, ind)
    snprintf(buf, sizeof(buf), "__an_l%d_c%d = (integer)sizeof(",
        item.token.line, item.token.column)
    dynbuf_append(ctx.out, buf)
    codegen_c_emit_item_name(n, item, ctx)
    dynbuf_append(ctx.out, ");\n")
    emit_indent(ctx.out, ind)
    if is_str then
        snprintf(buf, sizeof(buf),
            "for (__ai_l%d_c%d = 0; __ai_l%d_c%d < __ns_l%d_c%d; __ai_l%d_c%d++)\n",
            item.token.line, item.token.column,
            item.token.line, item.token.column,
            item.token.line, item.token.column,
            item.token.line, item.token.column)
        dynbuf_append(ctx.out, buf)
        emit_indent(ctx.out, ind + 1)
        snprintf(buf, sizeof(buf),
            "__ad_l%d_c%d[__ai_l%d_c%d] = __as_l%d_c%d[__ai_l%d_c%d];\n",
            item.token.line, item.token.column,
            item.token.line, item.token.column,
            item.token.line, item.token.column,
            item.token.line, item.token.column)
        dynbuf_append(ctx.out, buf)
        emit_indent(ctx.out, ind)
        snprintf(buf, sizeof(buf),
            "for (; __ai_l%d_c%d < __an_l%d_c%d; __ai_l%d_c%d++)\n",
            item.token.line, item.token.column,
            item.token.line, item.token.column,
            item.token.line, item.token.column)
        dynbuf_append(ctx.out, buf)
        emit_indent(ctx.out, ind + 1)
        snprintf(buf, sizeof(buf), "__ad_l%d_c%d[__ai_l%d_c%d] = 0;\n",
            item.token.line, item.token.column,
            item.token.line, item.token.column)
        dynbuf_append(ctx.out, buf)
    else 
        snprintf(buf, sizeof(buf),
            "for (__ai_l%d_c%d = 0; __ai_l%d_c%d < __an_l%d_c%d; __ai_l%d_c%d++)\n",
            item.token.line, item.token.column,
            item.token.line, item.token.column,
            item.token.line, item.token.column,
            item.token.line, item.token.column)
        dynbuf_append(ctx.out, buf)
        emit_indent(ctx.out, ind + 1)
        snprintf(buf, sizeof(buf),
            "__ad_l%d_c%d[__ai_l%d_c%d] = __as_l%d_c%d[__ai_l%d_c%d];\n",
            item.token.line, item.token.column,
            item.token.line, item.token.column,
            item.token.line, item.token.column,
            item.token.line, item.token.column)
        dynbuf_append(ctx.out, buf)
    end
    emit_indent(ctx.out, ctx.indent)
    dynbuf_append(ctx.out, "}\n")
end codegen_c_emit_array_copy


(**
 * Emit a single statement
 *)
recursive procedure codegen_c_stmt(n: const ^TNode, ctx: CodegenContext)
begin
    if n == nil then
        return
    end

    codegen_stmt_range_decls(n, ctx)
    emit_indent(ctx.out, ctx.indent)

    switch n.kind of
        case NODE_DOC_COMMENT:
            emit_doc_comment_as_c(ctx.out, n)

        case NODE_PREPROCESSOR:
            codegen_common_preprocessor(n, ctx)

        case NODE_DEFINE:
            codegen_common_define(n, ctx)

        case NODE_EXPR_STMT:
            codegen_common_expr(n.expr_stmt.expr, ctx)
            dynbuf_append(ctx.out, ";\n")

        case NODE_ASSIGN:
            codegen_common_expr(n, ctx)
            dynbuf_append(ctx.out, ";\n")

        case NODE_RETURN:
            codegen_c_return_stmt(n, ctx)

        case NODE_BREAK:
            codegen_c_break_stmt(n, ctx)

        case NODE_CONTINUE:
            codegen_c_continue_stmt(n, ctx)

        case NODE_DEFER:
            codegen_c_defer_stmt(n, ctx)        // Only puts a comment i noutput.

        case NODE_DEBUG:
            codegen_c_debug_stmt(n, ctx)        // Handle debug statements

        case NODE_IF:
            codegen_c_if_stmt(n, ctx)

        case NODE_WHILE:
            codegen_c_while_stmt(n, ctx)

        case NODE_FOR:
            codegen_c_for_stmt(n, ctx)

        case NODE_REPEAT_UNTIL:
            codegen_c_repeat_until_stmt(n, ctx)

        case NODE_LOOP:
            codegen_c_loop_stmt(n, ctx)

        case NODE_SWITCH:
            codegen_c_switch_stmt(n, ctx)

        case NODE_ASSERT:
            codegen_c_assert_stmt(n, ctx)

        case NODE_LET_DECL, NODE_VAR_DECL, NODE_CONST_DECL:
            var i: size_t
            var emitted: bool = false

            for i := 1 to n.var_decl.count do
                var item: const ^TNode = n.var_decl.items[i-1]

                if item == nil then
                    continue
                end
                // Folded integer CONST: the uses emit the integer.
                if n.kind == NODE_CONST_DECL and codegen_const_is_value(item) then
                    continue
                end
                if emitted then
                    emit_indent(ctx.out, ctx.indent)
                end
                emitted := true

                if n.var_decl.is_extern then
                    dynbuf_append(ctx.out, "extern ")
                elsif n.var_decl.is_static or ctx.parent_node == nil then
                    dynbuf_append(ctx.out, "static ")
                end

                // CONST declarations only. LET is a rebind lock in
                // TMod-c; C must not freeze the object or pointee.
                if n.kind == NODE_CONST_DECL then
                    dynbuf_append(ctx.out, "const ")
                end

                if n.kind == NODE_LET_DECL then
                    if codegen_slice_value_item(item) then
                        codegen_emit_slice_type_name(ctx.out, item.var_item.item_type)
                        dynbuf_append_char(ctx.out, ' ')
                        emit_let_binding_name(ctx.out,
                            item.var_item.name,
                            item.var_item.name_len,
                            item)
                    elsif  item.var_item.item_type <> nil and
                        item.var_item.item_type.is_array and
                        item.var_item.item_type.element_type <> nil and
                    not item.var_item.item_type.is_pointer then
                        emit_let_value_array(ctx.out, item.var_item.item_type, item)
                    elsif item.var_item.item_type <> nil then
                        emit_type_specifier(ctx.out, item.var_item.item_type,
                            nil, 0, false, false, false, false)
                        dynbuf_append_char(ctx.out, ' ')
                        emit_let_binding_name(ctx.out,
                            item.var_item.name,
                            item.var_item.name_len,
                            item)
                    else
                        dynbuf_append(ctx.out, "int ")
                        emit_let_binding_name(ctx.out,
                            item.var_item.name,
                            item.var_item.name_len,
                            item)
                    end
                else
                    codegen_emit_var_item(ctx.out, item, item.var_item.item_type)
                end

                if item.var_item.initializer <> nil and
                        item.var_item.item_type <> nil then
                    codegen_c_check_array_initializer(item.var_item.item_type,
                        item.var_item.initializer)
                end

                // if not n.var_decl.is_extern then
                if not n.var_decl.is_extern and
                        item.var_item.initializer <> nil and
                        item.var_item.initializer^.kind <> NODE_ARRAY_LITERAL and
                        item.var_item.item_type <> nil and
                        item.var_item.item_type.is_array and
                        item.var_item.item_type.element_type <> nil and
                        not codegen_slice_value_item(item) and
                        not item.var_item.item_type.is_pointer then
                    if n.kind == NODE_CONST_DECL or n.var_decl.is_static or
                            ctx.parent_node == nil then
                        fprintf(stderr, "codegen_c: a const or static array initializer must be a brace list\n")
                        exit(1)
                    end
                    dynbuf_append(ctx.out, ";\n")
                    codegen_c_emit_array_copy(n, item, ctx)
                elsif not n.var_decl.is_extern then
                    if item.var_item.initializer <> nil then
                        dynbuf_append(ctx.out, " = ")
                        if not codegen_try_emit_fixed_array(item.var_item.initializer,
                                item.var_item.item_type, ctx) then
                            codegen_common_expr(item.var_item.initializer, ctx)
                        end
                    else
                        // Zero-initialize structs/arrays by defualt (common pattern)
                        // another safe fallback
                        // TODO: if non-struct/array...
                        dynbuf_append(ctx.out, " = {0}")
                    end
                end
                dynbuf_append(ctx.out, ";\n")
            end

        case NODE_PROC_DECL, NODE_FUNC_DECL:
            codegen_c_proc_or_func(n, ctx)

        case NODE_BLOCK:
            codegen_c_block(n, ctx)

        case NODE_TYPE_DECL:
            codegen_c_type_decl(n, ctx)

        case NODE_INC, NODE_DEC:
            codegen_common_inc_dec(n, ctx, true)            // statement context

        // Supress unhandled case warnings.
        case NODE_STRUCT_DECL, NODE_PROGRAM, NODE_VAR_ITEM, NODE_CONST_ITEM, NODE_LET_ITEM,
            NODE_PARAM, NODE_PARAM_LIST, NODE_IMPORT, NODE_IMPORT_ITEM, NODE_FIELD_DECL,
            NODE_METHOD_TYPE, NODE_ARRAY_TYPE, NODE_ARRAY_LITERAL, NODE_ARRAY_INDEX,
            NODE_FIELD_ACCESS, NODE_ELSIF, NODE_ELSE, NODE_SIZEOF, NODE_COUNTOF, 
            NODE_BINARY, NODE_UNARY, NODE_TERNARY, NODE_CAST, NODE_LITERAL, NODE_IDENT,
            NODE_CALL, NODE_PAREN:

            dynbuf_append(ctx.out, "/* TODO: codegen_c_stmt: stmt kind ")
            dynbuf_append(ctx.out, TokenKind__to_string(n.token.kind as TokenKind))
            dynbuf_append(ctx.out, " */\n")

        else:
            dynbuf_append(ctx.out, "/* TODO: codegen_c_stmt: stmt kind ")
            dynbuf_append(ctx.out, TokenKind__to_string(n.token.kind as TokenKind))
            dynbuf_append(ctx.out, " */\n")
    end
end codegen_c_stmt


(**
 * Emit BEGIN ... END block (statement sequence)
 *)
recursive procedure codegen_c_block(n: const ^TNode, ctx: CodegenContext)
begin
    if n == nil then
        return
    end

    dynbuf_append(ctx.out, "{\n")

    begin
        var child_ctx: CodegenContext = ctx_push(@ctx, n)
        var i: size_t
        var early_exit_in_block: bool = false

        child_ctx.indent := ctx.indent + 1

        codegen_dbc_emit_requires(n, child_ctx)

        for i := 1 to n.block.count do
            child_ctx.stmt_index := i-1
            codegen_c_stmt(n.block.stmts[i-1], child_ctx)
        end

        // C2y-style: emit defers at block exit UNLESS we already did so via early exit.
        if n.block.count > 0 then
            var last: const ^TNode = n.block.stmts[n.block.count - 1]

            if last <> nil and 
                    (last.kind == NODE_RETURN or
                        last.kind == NODE_BREAK OR
                        last.kind == NODE_CONTINUE) then
                early_exit_in_block := true
            end
        end

        if not early_exit_in_block then
            child_ctx.stmt_index := n.block.count       // All DEFERs in this block were reached.
            codegen_dbc_emit_ensures(n, child_ctx)
            codegen_c_emit_defers(n, child_ctx)
        end
    end

    emit_indent(ctx.out, ctx.indent)
    dynbuf_append(ctx.out, "}\n")
end codegen_c_block


(*
 * Call the program from hosted main.
 * An open-array formal is passed as argv plus argc as its length.
 * The first other formal is argc. The second is argv.
 *)
procedure codegen_c_emit_program_call(n: const ^TNode, ctx: CodegenContext)
begin
    var i: size_t = 0
    var host: size_t = 0
    var any: bool = false
    var param: const ^TNode = nil

    emit_program_c_name(ctx.out, n)
    dynbuf_append_char(ctx.out, '(')
    if n.program_decl.param_count == 0 or n.program_decl.params == nil then
        dynbuf_append(ctx.out, ");\n")
        return
    end
    for i := 1 to n.program_decl.param_count do
        param := n.program_decl.params[i-1]
        if any then
            dynbuf_append(ctx.out, ", ")
        end
        any := true
        if param <> nil and codegen_type_is_open_slice(param.param.param_type) then
            dynbuf_append(ctx.out, "argv, argc")
        elsif host == 0 then
            dynbuf_append(ctx.out, "argc")
            host := host + 1
        elsif host == 1 then
            dynbuf_append(ctx.out, "argv")
            host := host + 1
        else
            dynbuf_append(ctx.out, "0")
        end
    end
    dynbuf_append(ctx.out, ");\n")
end codegen_c_emit_program_call


(**
 * Generate a separate main(...) wraper for NODE_PROGRAM
 *)
procedure codegen_c_main_wrapper(n: const ^TNode, ctx: CodegenContext)
begin
    // Return type
    if n.program_decl.return_type <> nil then
        emit_return_type(ctx.out, n.program_decl.return_type)
        dynbuf_append_char(ctx.out, ' ')
    else
        dynbuf_append(ctx.out, "void ")
    end

    // Program / module name
    emit_program_c_name(ctx.out, n)

    // Parameter list
    emit_param_list(ctx.out, n.program_decl.params, n.program_decl.param_count,
        true, false)

    dynbuf_append_char(ctx.out, '\n')

    // Body
    if n.program_decl.block <> nil then
        codegen_c_block(n.program_decl.block, ctx)
    else
        dynbuf_append(ctx.out, "{\n")
        emit_indent(ctx.out, ctx.indent + 1)
        dynbuf_append(ctx.out, "/* Empty body */\n")
        dynbuf_append(ctx.out, "}\n")
    end

    dynbuf_append(ctx.out, "\n")

    // Now generate the main(...) wrapper.
    dynbuf_append(ctx.out, "int main")

    if n.program_decl.param_count == 0 then
        dynbuf_append(ctx.out, "(void)\n")
    else
        dynbuf_append(ctx.out, "(int argc, char **argv)\n")
    end
    dynbuf_append(ctx.out, "{\n")
    emit_indent(ctx.out, ctx.indent + 1)
    if n.program_decl.param_count > 0 then
        dynbuf_append(ctx.out, "(void)argc;\n")
        emit_indent(ctx.out, ctx.indent + 1)
        dynbuf_append(ctx.out, "(void)argv;\n")
        emit_indent(ctx.out, ctx.indent + 1)
    end
    if n.program_decl.return_type <> nil then
        // Assuming program returns same type as main(...)
        dynbuf_append(ctx.out, "return ")
    end
    codegen_c_emit_program_call(n, ctx)
    if n.program_decl.return_type == nil then
        // default return value from main.
        emit_indent(ctx.out, 1)
        dynbuf_append(ctx.out, "return 0;\n")
    end
    dynbuf_append(ctx.out, "}\n")
end codegen_c_main_wrapper


(**
 * Generate module entry point using module name, parameters, and block.
 *)
procedure codegen_c_module(n: const ^TNode, ctx: CodegenContext)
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

    // Parameter list
    emit_param_list(ctx.out, n.program_decl.params, n.program_decl.param_count,
        true, false)

    dynbuf_append_char(ctx.out, '\n')

    // Body
    if n.program_decl.block <> nil then
        codegen_c_block(n.program_decl.block, ctx)
    else
        dynbuf_append(ctx.out, "{\n")
        emit_indent(ctx.out, ctx.indent + 1)
        dynbuf_append(ctx.out, "/* Empty body */\n")
        dynbuf_append(ctx.out, "}\n")
    end
end codegen_c_module


procedure codegen_c_emit_top(n: const ^TNode, ctx: CodegenContext)
begin
    if n == nil then
        return
    end
    if n.kind == NODE_IMPORT then
        codegen_common_import(n, ctx)
    else
        codegen_c_stmt(n, ctx)
    end
end codegen_c_emit_top


(*
 * Top-level procedures and functions with a body get one prototype in the
 * .c before any body. An exported body is already prototyped in the header.
 * A FORWARD line completed by a later body is skipped so the prototype is
 * not written twice. FORWARD with no body, and EXTERN, stay in place.
 * A doc comment above a moved body, or above the program begin, is emitted
 * with that body.
 *)
function codegen_c_text_equal(a: const ^char, a_len: size_t,
        b: const ^char, b_len: size_t): bool
begin
    var i: size_t = 0

    if a_len <> b_len then
        return false
    end
    if a_len == 0 then
        return true
    end
    if a == nil or b == nil then
        return false
    end
    for i := 1 to a_len do
        if a[i - 1] <> b[i - 1] then
            return false
        end
    end
    return true
end codegen_c_text_equal


function codegen_c_same_proc(a: const ^TNode, b: const ^TNode): bool
begin
    if a == nil or b == nil then
        return false
    end
    if a.kind <> b.kind then
        return false
    end
    return codegen_c_text_equal(a.proc_decl.name, a.proc_decl.name_len,
            b.proc_decl.name, b.proc_decl.name_len) and
        codegen_c_text_equal(a.proc_decl.method_owner, a.proc_decl.method_owner_len,
            b.proc_decl.method_owner, b.proc_decl.method_owner_len)
end codegen_c_same_proc


function codegen_c_completing_body(prog: const ^TNode, sig: const ^TNode): const ^TNode
begin
    var i: size_t = 0
    var d: const ^TNode = nil

    if prog == nil or prog.kind <> NODE_PROGRAM or prog.program_decl.decls == nil then
        return nil
    end
    for i := 1 to prog.program_decl.count do
        d := prog.program_decl.decls[i - 1]
        if d == nil or d == sig then
            continue
        end
        if d.kind <> NODE_PROC_DECL and d.kind <> NODE_FUNC_DECL then
            continue
        end
        if d.proc_decl.body == nil then
            continue
        end
        if codegen_c_same_proc(sig, d) then
            return d
        end
    end
    return nil
end codegen_c_completing_body


function codegen_c_defer_proc(prog: const ^TNode, d: const ^TNode): bool
begin
    if d == nil then
        return false
    end
    if d.kind <> NODE_PROC_DECL and d.kind <> NODE_FUNC_DECL then
        return false
    end
    if d.proc_decl.is_extern then
        return false
    end
    if d.proc_decl.body <> nil then
        return true
    end
    return codegen_c_completing_body(prog, d) <> nil
end codegen_c_defer_proc


function codegen_c_prev_index(prog: const ^TNode, index: size_t): size_t
begin
    var j: size_t = 0

    if prog == nil or prog.program_decl.decls == nil or index <= 1 then
        return 0
    end
    j := index - 1
    while j >= 1 do
        if prog.program_decl.decls[j - 1] <> nil then
            return j
        end
        if j == 1 then
            return 0
        end
        j := j - 1
    end
    return 0
end codegen_c_prev_index


function codegen_c_next_index(prog: const ^TNode, index: size_t): size_t
begin
    var j: size_t = 0
    var count: size_t = 0

    if prog == nil or prog.program_decl.decls == nil then
        return 0
    end
    count := prog.program_decl.count
    j := index + 1
    while j <= count do
        if prog.program_decl.decls[j - 1] <> nil then
            return j
        end
        j := j + 1
    end
    return 0
end codegen_c_next_index


function codegen_c_doc_before(prog: const ^TNode, index: size_t): const ^TNode
begin
    var prev: size_t = 0
    var d: const ^TNode = nil

    prev := codegen_c_prev_index(prog, index)
    if prev == 0 then
        return nil
    end
    d := prog.program_decl.decls[prev - 1]
    if d.kind <> NODE_DOC_COMMENT then
        return nil
    end
    return d
end codegen_c_doc_before


function codegen_c_hold_doc(prog: const ^TNode, index: size_t): bool
begin
    var d: const ^TNode = nil
    var next: size_t = 0

    if prog == nil or prog.program_decl.decls == nil or index == 0 or
            index > prog.program_decl.count then
        return false
    end
    d := prog.program_decl.decls[index - 1]
    if d == nil or d.kind <> NODE_DOC_COMMENT then
        return false
    end
    next := codegen_c_next_index(prog, index)
    if next == 0 then
        return true
    end
    return codegen_c_defer_proc(prog, prog.program_decl.decls[next - 1])
end codegen_c_hold_doc


function codegen_c_body_comment(prog: const ^TNode, index: size_t,
        body: const ^TNode): const ^TNode
begin
    var direct: const ^TNode = nil
    var i: size_t = 0
    var d: const ^TNode = nil

    direct := codegen_c_doc_before(prog, index)
    if direct <> nil then
        return direct
    end
    if prog == nil or prog.program_decl.decls == nil or body == nil then
        return nil
    end
    for i := 1 to prog.program_decl.count do
        d := prog.program_decl.decls[i - 1]
        if d == nil or d == body then
            continue
        end
        if d.kind <> NODE_PROC_DECL and d.kind <> NODE_FUNC_DECL then
            continue
        end
        if d.proc_decl.body <> nil or d.proc_decl.is_extern then
            continue
        end
        if not codegen_c_same_proc(body, d) then
            continue
        end
        return codegen_c_doc_before(prog, i)
    end
    return nil
end codegen_c_body_comment


function codegen_c_entry_comment(prog: const ^TNode): const ^TNode
begin
    var i: size_t = 0
    var last: size_t = 0
    var d: const ^TNode = nil

    if prog == nil or prog.program_decl.decls == nil then
        return nil
    end
    for i := 1 to prog.program_decl.count do
        if prog.program_decl.decls[i - 1] <> nil then
            last := i
        end
    end
    if last == 0 or not codegen_c_hold_doc(prog, last) then
        return nil
    end
    d := prog.program_decl.decls[last - 1]
    return d
end codegen_c_entry_comment


procedure codegen_c_emit_proc_prototypes(prog: const ^TNode, ctx: CodegenContext)
begin
    var i: size_t = 0
    var d: const ^TNode = nil

    if prog == nil or prog.program_decl.decls == nil or ctx.out == nil then
        return
    end
    for i := 1 to prog.program_decl.count do
        d := prog.program_decl.decls[i - 1]
        if d == nil then
            continue
        end
        if d.kind <> NODE_PROC_DECL and d.kind <> NODE_FUNC_DECL then
            continue
        end
        if d.proc_decl.body == nil or d.proc_decl.is_extern or
                d.proc_decl.is_exported then
            continue
        end
        codegen_common_proc_or_func(d, ctx)
        dynbuf_append(ctx.out, ";\n")
    end
end codegen_c_emit_proc_prototypes


procedure codegen_c_emit_proc_bodies(prog: const ^TNode, ctx: CodegenContext)
begin
    var i: size_t = 0
    var note: const ^TNode = nil
    var d: const ^TNode = nil

    if prog == nil or prog.program_decl.decls == nil then
        return
    end
    for i := 1 to prog.program_decl.count do
        d := prog.program_decl.decls[i - 1]
        if d == nil then
            continue
        end
        if d.kind <> NODE_PROC_DECL and d.kind <> NODE_FUNC_DECL then
            continue
        end
        if d.proc_decl.body == nil or d.proc_decl.is_extern then
            continue
        end
        note := codegen_c_body_comment(prog, i, d)
        if note <> nil then
            emit_doc_comment_as_c(ctx.out, note)
        end
        codegen_c_emit_top(d, ctx)
    end
end codegen_c_emit_proc_bodies


(**
 * Emit top-level program / module
 *)
procedure codegen_c_program(n: const ^TNode, ctx: CodegenContext)
begin
    if n == nil or n.kind <> NODE_PROGRAM then
        fprintf(stderr, "FATAL ERROR: codegen_c_program: expected NODE_PROGRAM\n")
        exit(1)
    end

    dynbuf_append(ctx.out, "/* =====================================\n")
    dynbuf_append(ctx.out, " * Generated by Mod-c ")
    dynbuf_append(ctx.out, VERSION_BASE)
    dynbuf_append(ctx.out, "\n")

    if n.program_decl.unit_kind == TOK_KEYWORD_PROGRAM then
        dynbuf_append(ctx.out, " * PROGRAM ")
    elsif n.program_decl.unit_kind == TOK_KEYWORD_MODULE then
        dynbuf_append(ctx.out, " * MODULE ")
    else
        dynbuf_append(ctx.out, " * UNKNOWN ")
    end
    dynbuf_appendn(ctx.out, n.program_decl.name, n.program_decl.name_len)
    dynbuf_append_char(ctx.out, '\n')
    dynbuf_append(ctx.out, " * ===================================== */\n\n")

    dynbuf_append(ctx.out, "#include \"")
    // dynbuf_appendn(ctx.out, n.program_decl.name, n.program_decl.name_len)
    if ctx.header_base <> nil and ctx.header_base_len > 0 then
        dynbuf_appendn(ctx.out, ctx.header_base, ctx.header_base_len)
    else
        dynbuf_appendn(ctx.out, n.program_decl.name, n.program_decl.name_len)
    end
    dynbuf_append(ctx.out, ".h\"\n\n")

    if codegen_unit_has_range(n) then
        codegen_emit_range_helper(ctx)
    end
    codegen_emit_slice_typedefs(n, ctx, false)

    // Does it make sense to have the module prototype between imports and
    // declarations? Assuming there are any?
    if ctx.debug_enabled then
        dynbuf_append(ctx.out, "/********** Module Prototype ****************/\n\n")
    end

    // if MODULE, include module definition header, which will have the prototype.
    if n.program_decl.unit_kind == TOK_KEYWORD_MODULE then
        codegen_common_module_prototype(n, ctx)
    end

    // Declaration sequence. It is possible for decls to be NIL.
    if n.program_decl.decls <> nil then
        var i: size_t
        var cap: size_t = 1024
        var preamble_done: bool = false
        var order_flags: array[1024] of bool

        // Emit imports and declarations.
        if ctx.debug_enabled then
            dynbuf_append(ctx.out, "/********** Top Level Declarations ********/\n\n")
        end

        for i := 1 to n.program_decl.count do
            var d: const ^TNode = n.program_decl.decls[i-1]

            // if d.kind == NODE_IMPORT then
            //     codegen_common_import(d, ctx)
            // else
            //     codegen_c_stmt(d, ctx)
            if d == nil then
                continue
            end
            if codegen_c_hold_doc(n, i) then
                continue
            end
            if not preamble_done and not codegen_decl_opens_type_order(d) then
                codegen_c_emit_top(d, ctx)
                continue
            end
            if not preamble_done then
                codegen_emit_type_preamble(n, ctx, false, @order_flags[0], cap)
                preamble_done := true
            end
            if codegen_type_order_skip(n, d, false, @order_flags[0], cap, i - 1) then
                continue
            end
            if codegen_c_defer_proc(n, d) then
                continue
            end
            codegen_c_emit_top(d, ctx)
            if d.kind == NODE_TYPE_DECL and codegen_type_in_file(d, false) then
                codegen_type_order_after_type(n, ctx, false, @order_flags[0], cap, i - 1)
            end
        end
        if not preamble_done then
            codegen_emit_type_preamble(n, ctx, false, @order_flags[0], cap)
        end
        codegen_type_order_check(n, false, @order_flags[0], cap)
        codegen_c_emit_proc_prototypes(n, ctx)
        codegen_c_emit_proc_bodies(n, ctx)
        dynbuf_append_char(ctx.out, '\n')
    end

    // Program / module function.
    if n.program_decl.unit_kind == TOK_KEYWORD_PROGRAM then
        // Always create a main() wrapper.
        emit_doc_comment_as_c(ctx.out, codegen_c_entry_comment(n))
        codegen_c_main_wrapper(n, ctx)
    elsif n.program_decl.unit_kind == TOK_KEYWORD_MODULE then
        if ctx.debug_enabled then
            dynbuf_append(ctx.out, "/********** Module Body **********/\n\n")
        end
        emit_doc_comment_as_c(ctx.out, codegen_c_entry_comment(n))
        codegen_c_module(n, ctx)
    end
end codegen_c_program


(**
 * Public entry point: generate C code from AST
 * Writes to the provided DynBuf.
 * Exits on fatal error.
 *)
begin
    if ctx.ast == nil or ctx.out == nil then
        fprintf(stderr, "FATAL ERROR: codegen_c_ NULL arguments\n")
        exit(1)
    end

    // HEADER has no translation unit. Leave the buffer emtpy.
    if ctx.ast.kind == NODE_PROGRAM and 
            ctx.ast.program_decl.unit_kind == TOK_KEYWORD_HEADER then
        return
    end

    // TODO: Check AST and call codegen_program for PROGRAM or 
    // call codegen_c_module for MODULE.
    codegen_c_program(ctx.ast, ctx)
end codegen_c

(* msr/gk/msr *)