# TMod-c Change Log

> **Rebrand (July 2026):** Public name **TMod-c**; legacy **Mod-c** during transition. Compiler binary target: **`tmodc`** ( **`modc`** alias retained).

## Version 0.29.2.307
- **`^Owner` formal.** One written `^Owner`, including `const ^Owner`, is an instance method. `^^Owner` and an array formal stay static. `Point::add(self: Point, …)` and `Point::add(self: ^Point, …)` remain one symbol, `Point__add`. `var p: ^Point; p.add(…)` and `Point::add(p, …)` pass `p`. The method call does not peel. A field `a.p` of type `^Point` is that receiver. When the holder is a pointer, the field read still peels the holder. A receiver whose type is the owner value is `semantic_resolve_call: ^Type method requires a ^Type receiver`. `Point::add(q, …)` with a `Point` value is `semantic_resolve_call: ^Type method requires a ^Type argument`. The programmer writes `@q`. The compiler does not insert `@`. `var self: ^Point` passes `&p`. `type pPoint = ^Point` stays its own owner. `INFIX` accepts the formal. The `.mh` word is `instance`, and the formal text is `^Point`.
- **Ancestor `^Owner`.** When `Child` has no `show`, `pc.show()` and `c.show()` reach `Parent::show(self: ^Parent)`. `pc.show()` is `Parent__show(&((*pc).base))`. `c.show()` is `Parent__show(&(c.base))`. A further extension uses `.base` once per step. `Parent::show(pc)` is the existing pointer upcast, applied once. `var self: ^Parent` on a child is `semantic_resolve_call: ^Type VAR method does not walk EXTENDS`. A bare formal and a `ref` formal take the address of the base. A by-value `self: Parent` keeps the peel it had.
- Tests: `tests/test_caret_owner.mc`, `tests/test_caret_extends.mc`. `tests/test3_caret_value.mc`, `tests/test3_caret_arg.mc`, `tests/test3_caret_var_extends.mc`, and `tests/test3_infix_ptr.mc` must fail. `tests/test3_infix_ptr.mc` calls `q add q` on a `Point` value.

## Version 0.29.2.306
- **Lookup file.** A plain `-M` writes `Unit.mh` beside the `.mc`. `-T` writes `Unit.mt` there. `-d` and `-b` change the auto-named `.c` and `.h` and leave those two files where import lookup reads them. An explicit `-M path` writes that copy and leaves the beside-source file alone. Help says the export table is written beside the source.
- **`-I`.** `-I directory` is searched when the usual `.mh` path cannot be opened. Repeatable, at most 16. A seventeenth is `ERROR: more than 16 -I directories`. The directories are tried in order. The first file that can be opened wins. An unquoted import tries the package-root path, then that path's `.mt`, and then each `-I` directory. A relative quoted path joins the compiling `.mc` and then tries `-I`. An absolute quoted path stays as written. A `-I` candidate opens `.mt` when that directory's `.mh` is missing. The generated `#include` uses the path lookup opened. `mh_set_include_dirs` is the setter. The pointers stay owned by the command line.
- **header System.** `export type pcchar = const ^char`. `export extern var stdin, stdout, stderr: ^FILE`. The `.mh` lines are `export type pcchar complete const ^char` and `export var stdin incomplete`, and the same for `stdout` and `stderr`. `include/System.h` is a symlink to `src/c/System.h`.
- **`tests/test_tmodc.mc`.** The program prints `sizeof` of `integer`, `cardinal`, `size_t`, `long`, and `unsigned long`.
- **Library trial.** Not a locked stdlib, and `make test-all` does not build it. `tests/lib/style-guide.md` is the naming table under trial. `tmodc.lib.Input` / `TInput` reads. `tmodc.lib.Output` / `TOutput` writes. `tests/lib/Makefile` passes `-I src`. `tests/lib/Files.mc` is still a mix of `Out`, `TOutput`, and `TIO`. `tests/lib/tmodc/tests/test_all.mc` still imports `tmodc.lib.IO`.

## Version 0.29.2.305
- **Unread local.** A `VAR`, `LET`, or `CONST` defined in a procedure body or the program body warns when it is never read. The warning is `semantic_warn_unread_locals: NAME is never read`. It names the declaration and increments the summary's warning count. The check is on by default.
- A bare `:=` does not count as a read. `+=` and the other compound assignments do. A name in `ASSERT`, a brace list, `countof`, or `@n` counts. A `for` index counts, including `for j :=` on an existing local. File-scope names are not checked.
- A call through a local, `fp(99)`, looks the name up on the call. That lookup sets the same read mark. `tests/test_callable_field.mc`, `tests/test_range.mc`, and `tests/test_slice_fp.mc` are quiet.
- `tests/test2_unread_local.mc` names `quiet`, `forgotten`, `LIMIT`, and `skipped`. Nine `test_*` files still warn, 24 times. Those locals are written and never read. A warning does not fail the compile.
- **Unread parameter.** The same mark covers a formal. The warning is `semantic_warn_unread_params: NAME is never read`. It runs only when `--unused-parameter` or `-Wunused-parameter` is passed. The two spellings are one switch. Help names `--unused-parameter`. A prototype with no body is not checked.
- `tests/test2_unread_param.mc` is silent with no flag. With either spelling it names `quiet` and `written`. `make test` does not pass the flag.

## Version 0.29.2.304
- **Imported `define` spelling.** An imported `define` from a package qualident keeps the macro text. `semantic_apply_import_c_name` returns before it stamps `c_name` when the export is `MH_KIND_DEFINE`. `export define INTEGER_MAX = INT_MAX` in `tmodc.tmodc` is `#define INTEGER_MAX INT_MAX` in the header, and a client emits `INTEGER_MAX`. The use is not `tmodc__tmodc__INTEGER_MAX`. A raw `#define` stays unbound. The `.mh` line stays `export define NAME complete`. The replacement list stays in the header.
- Two modules that export the same macro name still collide when both headers are included. `AS` renames the TMod-c binding and leaves both `#define` lines. Giving `define` a meaning apart from `#define` stays unscheduled.

## Version 0.29.2.303
- **One pointee `const`.** A decayed array parameter was emitted as `const const char *`. `const char[]`, `const s: char[]`, `const array[] of char`, and `array[] of const char` now emit one `const` on the pointer target. `char[]` stays `char *`. `VAR` and `REF` keep the previous path. A nested formal, `array[] of array[N]`, still uses the slice-pointer declarator. The C type is unchanged. `emit_type_specifier` in `codegen_common.mc` is the only compiler edit.
- **Tests.** Format strings match the emitted type. `integer` and `sizeof` use `%d`. `time_t` uses `%ld`. A `1ULL` shift uses `%llu`. `strlen` stored in an `integer` field is `as integer`. `writeln` passes a `string` without `as ^char`. Files: `tests/test_bitset.mc`, `tests/test_external.mc`, `tests/test_import_layout.mc`, `tests/test_method.mc`, `tests/test_packed.mc`, `tests/test_slice.mc`, and `tests/test_union.mc`.

## Version 0.29.2.302
- **AST summary.** After the tree, stdout prints one fact per line: lines, bytes, tokens, nodes, symbols, and warnings. `-a` prints it after semantic analysis. A run that prints the tree and does not generate C prints the same block. `-C`, `-H`, `-M`, and `-T` do not.
- Lines count source lines. A final newline does not add an empty line. Bytes are the source bytes up to the terminating NUL. Tokens are the lexer tokens, including newlines, comments, and EOF. `parse` primes the lexer and then sets the count to 0, so the summary adds that primed token back.
- Nodes are `node_create` calls on this unit's arena. Symbols are `symbol_create` calls. Without semantic analysis the symbol count stays 0. With `-a` the count includes declarations, formals, enum members, imports, and builtin types. A symbol created and later replaced still counts once.
- Warnings are the `WARNING` lines already printed: `error_at(..., false)`, an unrecognized statement, shadowing a builtin, and a pointer field whose peel was omitted. The counts live on `Arena` (`nodes`, `warnings`, `symbols`). `sizeof(Arena)` changes, so `make clean` is required after `arena.h` changes.
- `tests/test_not_reachable.mc` with `-a` reports 25 lines, 418 bytes, 97 tokens, 41 nodes, 16 symbols, and 2 warnings. Those two warnings are the unreachable statements after `break` and `continue`.
- An unused-parameter warning, and any later check that runs only when its flag is passed, stay unimplemented. Those warnings will use this same count.
- The user reported `make clean-all all test-all selfhost bootstrap promote` runs clean on all compiler chains, and promoted **0.29.2.302**. Stem **0.29.2**. `Makefile` `VERSION` is **0.29.2**. Branch **`TMod-c_0.29`**. Build **302**.
- Docs this round: `changelog.md`, `CURRENT.md`, `README.md`, `docs/grok_report-20261224-2205.md`, and the append in `docs/project_bible.md`. `docs/language-report.md` and `docs/syntax-ebnf.md` are unchanged. This is the driver, not a language rule.

## Version 0.29.2.301
- **Half-open slice.** `a[i..<j]` has length `end - start`, clamped at 0. `a[0..<4]` is `a[0..3]`. `a[i..<i]` is empty. `a[0..<countof(a)]` is the whole array. Inclusive `a[i..j]` is unchanged. `for … to` stays inclusive. `...` stays the variadic formal.
- The length is `__tmodc_range_len(lo, hi, incl)`. `incl` is 1 for `..` and 0 for `..<`. One helper covers both, so an unused static is not emitted. The stamp stays `-3`. The address rule, the const checks, and the lifetime checks stay. There is no bounds check.
- **Omitted end.** `a[i..]` is `a[i..countof(a) - 1]`. `a[..]` is `a[0..countof(a) - 1]`. The omitted end is passed as that last index with `incl` 1. `a[]` stays the stored pointer. `a[..j]`, `a[i..<]`, and `a[..<]` are parse errors.
- The base has a length: a string literal, a complete `array[N]` (a name, a field, or an index of that array), a slice formal, a slice value, or a call that returns a slice. A `string` variable, a `^T`, and `array[*]` are `semantic_resolve_expr: omitted range end requires a length`. A string literal's last index is `((integer)sizeof("…") - 2)`. A named `array[N]`, including a formal, uses `N - 1`, because a C parameter `array[N]` decays to a pointer. A call, a field, or an index used as that base is stored once in `__tmc_svN` before `.ptr` and `.length` are read.
- `countof(a[i..])` and `a[i..][k]` stay errors. A free `1..10` and a `case` label stay unparsed.
- **Tests:** `tests/test_slice_half.mc`, `tests/test_slice_tail.mc`. `tests/test3_slice_half.mc`, `tests/test3_slice_tail.mc`, and `tests/test3_slice_open.mc` must fail.
- The user reported `make clean-all all test-all selfhost bootstrap promote` runs clean on all compiler chains, and promoted **0.29.2.301**. Stem **0.29.2**. `Makefile` `VERSION` is **0.29.2**. Branch **`TMod-c_0.29`**. Build **301**.
- Docs this round: `changelog.md`, `CURRENT.md`, `README.md`, `docs/language-report.md`, `docs/syntax-ebnf.md`, `docs/grok_report-20261224-1635.md`, and the append in `docs/project_bible.md`.

## Version 0.29.2.300
- **Longer slice lifetime.** A slice copied into a variable that outlives the storage is `semantic_note_slice_lifetime: slice of a local outlives that local`. `s := buf[0..3]` is that error when `s` is outside the block that declares `buf`. `held := buf` is that error when `held` is file-scope. A copy inside one block stays legal. A later copy from a file-scope array does not undo the earlier copy.
- A same-unit procedure that stores a slice formal, or a slice copied from one, outside its body is marked. `keep(buf)` is `semantic_note_slice_call: slice of a local outlives that local` when `buf` is a local array. `keep(file_word)` and `keep` of a formal stay legal. An imported procedure is only an `.mh` prototype. A field is not followed. A procedure that only passes its formal onward is not marked. There is no codegen change.
- **Tests:** `tests/test_slice_block.mc`. `tests/test3_slice_block.mc`, `tests/test3_slice_held.mc`, and `tests/test3_slice_keep.mc` must fail.
- The user reported `make clean-all all test-all selfhost bootstrap promote` runs clean on all compiler chains, and promoted **0.29.2.300**. Stem **0.29.2**. `Makefile` `VERSION` is **0.29.2**. Branch **`TMod-c_0.29`**. Build **300**. There is no changelog section for **297**.
- Docs this round: `changelog.md`, `CURRENT.md`, `README.md`, `docs/language-report.md`, `docs/grok_report-20261223-1431.md`, and the append in `docs/project_bible.md`. That archive covers **296**, **298**, **299**, and **300**.

## Version 0.29.2.299
- **Local slice.** A returned slice must not point at an automatic array of this function. `return buf`, `return buf[i..j]`, and `return s` after that copy are `semantic_note_slice_lifetime: slice of a local outlives that local`. `s := buf[i..j]` inside the function is kept. One bool on the slice symbol records the copy. A later copy from a file-scope array, a formal, or a string clears it.
- A call that returns a slice is the same error when the receiver or any argument points into this frame. `return leaks(buf[0..3])` fails at the caller. A string literal, a file-scope array, and a formal stay legal. A formal of `array[N]` points at the caller until that formal is reseated from a local. A field is not followed. `var s: array[] of char = buf` marks `s` when `buf` is that local array. Every automatic array of the function is treated as live until the function returns. A callee that stores a formal is not seen. There is no codegen change.
- **Tests:** `tests/test_slice_local.mc`. `span` moved from `tests/test_slice_range.mc` to `tests/test3_slice_span.mc`. `take` and the program body's `s := buf[0..3]` stay. `tests/test3_slice_aret.mc`, `tests/test3_slice_mark.mc`, `tests/test3_slice_leak.mc`, and `tests/test3_slice_dinit.mc` must fail. Each of those five files reports `semantic_note_slice_lifetime: slice of a local outlives that local`.
- The user reported `make clean-all all test-all selfhost bootstrap promote` runs clean on all compiler chains, and promoted **0.29.2.299**. Stem **0.29.2**. `Makefile` `VERSION` is **0.29.2**. Branch **`TMod-c_0.29`**. Build **299**.
- Docs this round: `changelog.md`, `CURRENT.md`, `README.md`, and `docs/language-report.md`. `docs/project_bible.md` and the session archive wait until the five slice steps are done.

## Version 0.29.2.298
- **Slice of a slice.** `s[i..j]`, when `s` is a slice value, copies that view. The length is `__tmodc_range_len`. It is not checked against `countof(s)`. The address is the slice pointer: `s.ptr`, `r.buf.ptr`, or `pick().ptr`. A `char[]` formal stays the pointer parameter. Parentheses around the slice are the same range. `char` and `integer` use that rule. A slice of rows, `rows[0..0]`, is the same form.
- `const` on the slice freezes the pointer and the count, not the elements. A const slice variable matches `array[] of T`. `array[] of const T` still requires a const element. That mismatch is `semantic_accept_range_value: const index range requires a const slice`.
- A call used as the base runs once. `pick()[1..2]` stores `pick().ptr` in `__tmc_bN`. A field or an index that is split into the pointer and the count is stored once in `__tmc_svN`, then `.ptr` and `.length` are read from that temporary. `prow()^.buf`, `rows()[0]`, and `jagged[idx()]` are that form. A bare name stays `s.ptr` and `s.length`. `show(pick())` is unchanged. `pick()[i]` is `pick().ptr[i]`.
- `countof(s[i..j])` and `s[i..j][k]` stay errors. `countof` of a call stays `semantic_countof_value: operand must be a complete array`. A range initializer stays `codegen_slice_value_item: slice value initializer is not implemented`.
- **Tests:** `tests/test_slice_sub.mc`. The four call counts are 1. `tests/test3_slice_sub.mc` must fail.
- The user reported `make clean-all all test-all selfhost bootstrap promote` runs clean on all compiler chains, and also with `CC=/opt/zig/zig cc`, and promoted **0.29.2.298**. Stem **0.29.2**. `Makefile` `VERSION` is **0.29.2**. Branch **`TMod-c_0.29`**. Build **298**.
- Docs this round: `changelog.md`, `CURRENT.md`, `README.md`, and `docs/language-report.md`. `docs/project_bible.md` and the session archive wait until the five slice steps are done.

## Version 0.29.2.296
- **Whole array to slice value.** `s := nums` and `return nums`, when `nums` is a `var`, `let`, `const`, or formal of `array[N] of T`, through parentheses, build `(__tmc_slice_<element>){ name, ((integer)N) }`. `char` and `integer` use that rule. A field or an index stays `semantic_resolve_stmt: slice value copy is not a slice value`. `^T`, `string`, and `array[*]` stay that error.
- `array[0]` passes count 0. A call uses stamp `-5`, so the hidden length is still passed. Stamp 0 means no length argument. A positive bound stays the positive stamp.
- A const array matches `array[] of const T`. A const array copied into `array[] of T` is `semantic_accept_fixed_array: const array requires a const slice`. A mutable array copied into `array[] of const T` is `semantic_accept_fixed_array: mutable array cannot match a const slice`. A different element is `semantic_accept_fixed_array: array element does not match this slice`.
- `var s: integer[] = nums` is that same compound literal. A brace list on a slice stays a C array. A range initializer, and any other initializer that is not this name, stays `codegen_slice_value_item: slice value initializer is not implemented`.
- `procedure take(text: char[])` is the shape of a later `dynbuf_appends`. `dynbuf_appendn` stays `(b: ^DynBuf, str: const ^char, str_len: size_t)`.
- **Tests:** `tests/test_slice_array.mc`. `tests/test2_array0.mc` accepts `array[0]` under `-a`. `tests/test3_slice_array.mc`, `tests/test3_array0.mc`, `tests/test3_slice_amut.mc`, and `tests/test3_slice_aelem.mc` must fail.
- The user reported `make clean-all all test-all selfhost bootstrap promote` runs clean on all compiler chains, and promoted **0.29.2.296**. Stem **0.29.2**. `Makefile` `VERSION` is **0.29.2**. Branch **`TMod-c_0.29`**. Build **296**.
- Docs this round: `changelog.md`, `CURRENT.md`, `README.md`, and `docs/language-report.md`. `docs/project_bible.md` and the session archive wait until the five slice steps are done.

## Version 0.29.1.295
- **`INFIX` methods.** The keyword is a prefix on `PROCEDURE` or `FUNCTION`, in either order with `RECURSIVE`, each once. The declaration is an instance method with one formal after the receiver. A free procedure, a static method, a `^Owner` receiver, no extra formal, two extra formals, and `...` are errors. `FORWARD` and `EXTERN` are checked with the other tagged declarations. `const` or `var` on a receiver whose written type is the owner stays legal. `infix var` is `TParser::parse_decl: INFIX requires PROCEDURE or FUNCTION`.
- `p add q` is the call `p.add(q)`. The completing declaration must carry `INFIX`. The diagnostic is `semantic_resolve_call: infix call requires INFIX`. `p.add(q)` does not need the tag. Both forms lower to the same C name. Every marked name shares one left-associative rung, below the shifts and above the comparisons, `IN`, `AND`, and `OR`.
- The `.mh` line is `export infix function Point__add complete instance Point (Point, Point) : integer`. A line with no `infix` word still parses and is not an infix method. An imported use of that method as `p mix q` is the same call diagnostic.
- **Tests:** `tests/test_infix.mc`, `tests/test_infix_import.mc`, `tests/fixtures/infixpt.mc` with `infixpt.mh` and `infixpt.h`, and `integer::nand` plus `Point::add` in `tests/test_integer.mc`. `tests/test3_infix.mc`, `tests/test3_infix_decl.mc`, `tests/test3_infix_free.mc`, `tests/test3_infix_ptr.mc`, `tests/test3_infix_args.mc`, `tests/test3_infix_forward.mc`, and `tests/test3_infix_import.mc` must fail.
- The user reported `make clean-all all test-all selfhost bootstrap promote` runs clean on all compiler chains, and promoted **0.29.1.295**. Stem **0.29.1**. `Makefile` `VERSION` is **0.29.1**. Branch **`TMod-c_0.29`**. Build **295**.
- Docs this round: `changelog.md`, `CURRENT.md`, `README.md`, `docs/language-report.md`, `docs/syntax-ebnf.md`, `docs/grok_report-20261218-2213.md`, and the append in `docs/project_bible.md`. That archive covers the **294** parse-rung commit, **295**, and the **0.29.2** step 1 tests. The build stayed **295**.

## Version 0.29.1.293
- **Imported enumerators.** An exported enumerator is `export const NODE_FOR complete NodeKind 0`. The enum line stays `export enum NodeKind complete`. `export const Red complete` and `export const Limit complete 16` still parse. A template line stays `complete` because the value is not known yet. The next `-M` of a defining unit writes `complete Name N` for its members.
- `{ NODE_FOR }` in another unit is legal when that enum and that member are imported. `NODE_FOR IN s` uses the same member. A member of another enum is still an error.
- `type Local = set of NodeKind` is legal when the imported enum's `.mh` lines carry the owner and the value. The check walks every valued member, including names the import list does not mention. A constructor still names a member that was imported. An old enumerator line with no owner and no integer leaves an empty body, and `set of` that enum is `set base has no enumerators`.
- **Tests:** `tests/fixtures/setkind.mh`. `tests/test_set_import.mc`. `tests/test_set_import_base.mc`. `tests/test3_set_import.mc` must fail.
- The user reported `make clean-all all test-all selfhost bootstrap promote` runs clean on all compiler chains, and promoted **0.29.1.293**. Stem **0.29.1**. `Makefile` `VERSION` is **0.29.1**. Branch **`TMod-c_0.29`**. Build **293**.
- Docs this round: `changelog.md`, `CURRENT.md`, `README.md`, `docs/language-report.md`, `docs/syntax-ebnf.md`, `docs/grok_report-20261214-2023.md`, and the append in `docs/project_bible.md`. That archive covers **292** and **293**.

## Version 0.29.1.292
- **Set export.** An exported set is `export type NodeKindSet complete set of NodeKind`. A field or a formal written `set of NodeKind` uses that type-spec. A field or a formal written as the alias stays the alias. `export const LOOP_KINDS complete set of NodeKind` carries the type and no mask integer. The mask stays in the `.h`. A folded integer const is unchanged. An enum member stays `export const Red complete`.
- An imported set does not walk the enum again. `IN`, `+`, `*`, `-`, `==`, `!=`, and `:=` on that value are legal. `{}` is legal. A non-empty constructor in the importing unit is `semantic_note_set_ctor: set constructor needs the enum body`. `{ NODE_FOR }` across units waits until the enumerator value and its enum owner are exported. `^set of Name` is rejected.
- **Tests:** `tests/fixtures/setkind.mc` with `setkind.mh` and `setkind.h`. `tests/test_set_import.mc`. `tests/test3_set_import.mc` must fail.
- The user reported `make clean-all all test-all selfhost bootstrap promote` runs clean on all compiler chains, and promoted **0.29.1.292**. Stem **0.29.1**. `Makefile` `VERSION` is **0.29.1**. Branch **`TMod-c_0.29`**. Build **292**.
- Docs this round: `changelog.md`, `CURRENT.md`, `README.md`, `docs/language-report.md`, and `docs/syntax-ebnf.md`. `docs/project_bible.md` and the session archive wait.

## Version 0.29.1.291
- **Set membership and algebra.** `IN` is parsed with `<` `<=` `>` `>=`. `x IN s` is `bool`. `s` is `SET OF E`. `x` is an enumerator of that enum, or a value of that enum. An enumerator stays typed integer, so the test is the declaration. An integer and a member of another enum are errors. The C form is `(((s) & (1ULL << (x))) != 0)`. `IN` binds tighter than `+`. `FOR` does not read `IN`.
- `+` is union, `*` is intersection, and `-` is difference. Both sides are the same set. The result is that set. The C forms are `(s | t)`, `(s & t)`, and `(s & ~(t))`. Integer `+`, `*`, and `-` stay arithmetic. `|`, `&`, and `<` `<=` `>` `>=` on a set are `semantic_check_set_op: this operator is not allowed on a set`.
- A brace takes the other operand's set type. `s := {} + { NODE_FOR, NODE_WHILE }` takes the set from `s`, because neither brace is a set until that type is pushed into both operands. `semantic_check_set_compare` again applies only to `==` and `!=`.
- **Tests:** `tests/test_set.mc`. `tests/test3_set_in.mc`, `tests/test3_set_in_enum.mc`, `tests/test3_set_op.mc`, `tests/test3_set_rel.mc`, and `tests/test3_set_for.mc` must fail.
- The user reported `make clean-all all test-all selfhost bootstrap promote` runs clean on all compiler chains, and promoted **0.29.1.291**. Stem **0.29.1**. `Makefile` `VERSION` is **0.29.1**. Branch **`TMod-c_0.29`**. Build **291**.
- Docs this round: `changelog.md`, `CURRENT.md`, `README.md`, `docs/language-report.md`, `docs/syntax-ebnf.md`, `docs/grok_report-20261212-2235.md`, and the append in `docs/project_bible.md`. That archive covers **285** through **291**. The `.mh` spelling stays ahead.

## Version 0.29.1.290
- **Set equality.** `==` and `!=` on a set yield `bool`. Both sides are the same set. A brace on either side takes the other operand's set type. `LOOP_KINDS == { NODE_FOR, NODE_WHILE }` and `LOOP_KINDS != {}` are that form. `set of Hue` matches `set of NodeKind` when `Hue` is that enum. Integer `==` is unchanged.
- `:=` requires that same set. A declaration initializer, a `return`, and a call actual whose formal is a set use the same check. Other formals stay unchecked. `+=` and the other compounds are `semantic_resolve_stmt: set assignment is :=`. There is no implicit conversion to `cardinal 64`. An explicit `CAST` stays a C cast, and the check uses the cast's target type. A pointer or an array is not a set value.
- `IN`, `+`, `*`, `-`, and the `.mh` spelling stay ahead. `<`, `<=`, `>`, and `>=` on a set are not rejected yet.
- **Tests:** `tests/test_set_eq.mc`. `tests/test3_set_mix.mc`, `tests/test3_set_eq.mc`, `tests/test3_set_add.mc`, `tests/test3_set_ret.mc`, and `tests/test3_set_call.mc` must fail.
- The user reported `make clean-all all test-all selfhost bootstrap promote` runs clean on all compiler chains, and promoted **0.29.1.290**. Stem **0.29.1**. `Makefile` `VERSION` is **0.29.1**. Branch **`TMod-c_0.29`**. Build **290**.
- Docs this round: `changelog.md`, `CURRENT.md`, `README.md`, `docs/language-report.md`, and `docs/syntax-ebnf.md`. `docs/project_bible.md` and the session archive wait.

## Version 0.29.1.289
- **Set constructor.** A brace list is a `SET OF` constructor when the written type is the set. That type is the `:` on a declaration, the left side of `:=`, or the function result. A brace with no set type stays an array. `{}` is mask 0. A repeated enumerator is legal. Each element is an enumerator of that enum. An integer, another constant, or a member of another enum is an error. Parentheses around the brace or the element are the same constructor.
- A `CONST` set is a C object. It is not a folded integer. Empty lowers to `0`. One element lowers to `(1ULL << NAME)`. Several lower to `((1ULL << A) | (1ULL << B))`. The names are the enumerators. A file-scope brace is checked after those members are registered.
- `IN`, `+`, `*`, `-`, `==`, `!=`, and the `.mh` spelling stay ahead. `:=` of a value that is not a constructor is not checked yet.
- **Tests:** `tests/test_set_ctor.mc`. `tests/test3_set_ctor.mc` and `tests/test3_set_ctor_enum.mc` must fail. `tests/test_infer_brace.mc` still infers an array.
- The user reported `make clean-all all test-all selfhost bootstrap promote` passes on gcc, clang, and tcc, and also with `CC=/opt/fil/bin/filcc`, and promoted **0.29.1.289**. Stem **0.29.1**. `Makefile` `VERSION` is **0.29.1**. Branch **`TMod-c_0.29`**. Build **289**.
- Docs this round: `changelog.md`, `CURRENT.md`, `README.md`, `docs/language-report.md`, and `docs/syntax-ebnf.md`. `docs/project_bible.md` and the session archive wait.

## Version 0.29.1.288
- **String initializer and the trailing null.** The length check is semantic, so `-a` reports it. A string literal in a fixed `array[N] of char` must leave room for the trailing null. The count is the characters, not the quotes. One escape is one character. `N` characters in an array of `N` is an error. The message is `semantic_check_array_initializer: string initializer has N characters plus the trailing null; the array has M`. A shorter literal is still copied with the null, and the rest of the array is set to zero.
- A longer brace list is `semantic_check_array_initializer: brace initializer has N items; the array has M`. A shorter brace list stays a C initializer, and C zero-fills the tail. A brace list of character values is not a string. A slice is not this rule.
- Codegen keeps the same comparison before the byte copy and stores the null when the literal fits. A `const` or file-scope array that is not a brace list stays `codegen_c: a const or static array initializer must be a brace list`.
- **Tests:** `tests/test3_array_string.mc` and `tests/test3_array_brace.mc` must fail under `-a`. `tests/test_const_param.mc` still initializes `char[32]` from a shorter string.
- The user reported `make clean-all all test-all selfhost bootstrap promote` passes on gcc, clang, and tcc, and promoted **0.29.1.288**. Stem **0.29.1**. `Makefile` `VERSION` is **0.29.1**. Branch **`TMod-c_0.29`**. Build **288**.
- Docs this round: `changelog.md`, `CURRENT.md`, and `README.md`. `docs/language-report.md` §5.4 already states the rule. `docs/project_bible.md` and the session archive wait.

## Version 0.29.1.287
- **Array initializer length.** A fixed array rejects an initializer that is longer than the bound. The error is `codegen_c_reject_array_init`. A brace list reports `brace initializer has N items; the array has M`. A string in `array[N] of char` reports `string initializer`. The count is the characters, not the quotes and not the implicit null. One escape is one character. Parentheses around the initializer are the same check. A nested array is checked the same way.
- A shorter brace list is still the C initializer. C zero-fills the tail. A shorter string is a byte copy: the characters, then the null when the array has room, then zeros. An exact fit copies the characters and does not store the null. The copy reads only that prefix of the literal.
- A local array whose initializer is neither a brace list nor a string still copies `sizeof` of the destination. That is the ternary of brace lists. A `const` or file-scope array that is not a brace list stays `codegen_c: a const or static array initializer must be a brace list`.
- No new test file. `tests/test_const_param.mc` and `tests/test2_mixed_params.mc` still initialize a `char` array from a shorter string.
- The user reported `make clean-all all test-all selfhost bootstrap promote` passes on gcc, clang, and tcc, and promoted **0.29.1.287**. Stem **0.29.1**. `Makefile` `VERSION` is **0.29.1**. Branch **`TMod-c_0.29`**. Build **287**. Builds **285** and **286** are the `SET` keyword and `SET OF` parsing. This entry does not restate them.
- Docs this round: `changelog.md`, `CURRENT.md`, `README.md`, and `docs/language-report.md`. `docs/project_bible.md` and the session archive wait.

## Version 0.29.1.286
- **`SET OF` type.** `SET OF E` is one `uint64_t`. `E` is an enum declared in this unit. Each enumerator value is distinct and in 0..63. The enumerators stay integer constants. An alias of that enum is a legal base. An imported enum is rejected. `const set of E` is a const set. A named set is `typedef uint64_t Name`.
- `^set of E` is a parse error. `^Name` stays a pointer to the alias. `array[N] of set of E` and `array[N] of Name` are rejected.
- **Tests:** `tests/test_set_type.mc`. `tests/test3_set_base.mc`, `tests/test3_set_range.mc`, `tests/test3_set_dup.mc`, `tests/test3_set_array.mc`, and `tests/test3_set_alias.mc` must fail.
- The user reported `make clean-all all test-all selfhost bootstrap promote` passes on gcc, clang, and tcc, and promoted **0.29.1.286**. Stem **0.29.1**. `Makefile` `VERSION` is **0.29.1**. Branch **`TMod-c_0.29`**. Build **286**.

## Version 0.29.1.285
- **`SET` keyword.** The lexer reserves `SET` in either case. `set of E` was not yet a type. `T::set` in `tests/fixtures/method.mc` and `Handle::set` in `tests/test_method_named_ptr.mc` are `put`. `sds::setLength`, `sds::setAlloc`, and `EditorConfig::setStatusMessage` stay.
- The user reported the change tested and promoted **0.29.1.285**. Stem **0.29.1**. `Makefile` `VERSION` is **0.29.1**. Branch **`TMod-c_0.29`**. Build **285**.

## Version 0.28.1.284
- **One nested level.** `array[] of array[N] of T` is `__tmc_slice_aN_<element>`. `ptr` is `T (*ptr)[N]`. `rows[i][j]` is `rows.ptr[i][j]`. `countof(rows[i])` is `N`. `array[] of array[] of T` is `__tmc_slice_s_<element>`. `ptr` is `__tmc_slice_<element> *`. `jagged[i][j]` is `jagged.ptr[i].ptr[j]`. `countof(jagged[i])` reads `.length`. A fixed `array[N] of array[] of T` is `__tmc_slice_<element> name[N]`. A formal stays two parameters, and the pointer parameter has that element type. A third level is `semantic_reject_deep_slice: nested slice is only one level`. An actual such as `jagged[i]` is evaluated once for the pointer and again for the count.
- **Array bounds.** The outer bound is written first. `array[2] of array[4] of char` is `char name[2][4]`. `names: array[32] of array[128] of char` is `char names[32][128]`.
- **Tests:** `tests/test_slice_nest.mc`. `tests/test3_slice_deep.mc` must fail.
- The user reported `make clean-all all test-all selfhost bootstrap promote` passes on gcc, clang, and tcc, and promoted **0.28.1.284**. Stem **0.28.1**. `Makefile` `VERSION` is **0.28.1**. Branch **`TMod-c_0.28`**. Build **284**. A `T[]` formal still lowers as it did in **0.27.1.219**. A brace-initialized `array of T` still compiles. This is the last numbered step of item **29**.
- Docs this round: `changelog.md`, `CURRENT.md`, `README.md`, `docs/language-report.md`, `docs/syntax-ebnf.md`, `docs/parameter-passing.md`, `docs/grok_report-20261207-2009.md`, and the append in `docs/project_bible.md`. That archive covers **275** through **284**.

## Version 0.28.1.283
- **Slice field.** A field `buf: array[] of char` is the slice struct `__tmc_slice_<element>`. `const array[] of T` is `const __tmc_slice_<element>`. The typedef is emitted with the struct. An exported struct puts it in the `.h`. A local struct puts it in the `.c`. `countof(r.buf)` reads `.length`. `r.buf[]` reads `.ptr`. `r.buf[i]` is `r.buf.ptr[i]`. Parentheses are the same field. `r.buf := s`, `s := r.buf`, and `return r.buf` copy the two words. `p^.buf := buf` packs a matching formal. `show(r.buf)` passes `.ptr` and `.length`.
- A call in the field base, such as `f().buf`, is evaluated once for the pointer and again for the count. A slice whose element is an array stays the old C array. One nested level stays ahead.
- **Flexible member.** `array[*]` stays `T name[]`. The five `buf` fields in `examples/sds/Tsds.mc` (`sdshdr5`, `sdshdr8`, `sdshdr16`, `sdshdr32`, and `sdshdr64`) are `array[*] of char`.
- **Tests:** `tests/test_slice_field.mc`. `tests/test3_slice_fconst.mc` and `tests/test3_slice_fptr.mc` must fail.
- The user reported `make clean-all all test-all selfhost bootstrap promote` passes on gcc, clang, and tcc, including Tsds, and promoted **0.28.1.283**. Stem **0.28.1**. `Makefile` `VERSION` is **0.28.1**. Branch **`TMod-c_0.28`**. Build **283**. A `T[]` formal still lowers as it did in **0.27.1.219**. A brace-initialized `array of T` still compiles.
- Docs this round: `changelog.md`, `CURRENT.md`, `README.md`, `docs/language-report.md`, `docs/syntax-ebnf.md`, and `docs/parameter-passing.md`. The session archive and the `docs/project_bible.md` append for **275** through **283** wait until check-in.

## Version 0.28.1.282
- **Incomplete array.** `array[*] of T` and `T[*]` are an incomplete array. There is no count. `[*]` is not a slice and not a written `0`. `-a` prints `ARRAY[*]`. The `.mh` text is `[*]`.
- A struct field lowers to a C flexible member, `T name[]`. An `extern` variable lowers to `extern T name[]`. A local `VAR`, `LET`, or `CONST`, a formal, and a function result are `semantic_resolve_decl: incomplete array is a field or an extern`. `countof` of an incomplete array is `semantic_countof_value: operand must be a complete array`. It does not fold to 0.
- **Slice call result.** `show(pick())` stores the returned slice once in `__tmc_svN`, then passes `__tmc_svN.ptr` and `__tmc_svN.length`. Parentheses around the call are the same actual. A bare slice variable stays `s.ptr` and `s.length`. `tests/test3_slice_call.mc` now passes an `integer` slice to a `char[]` formal and must fail.
- A field `array[]` is still a flexible member. Tsds is unchanged. Nested `array[] of array[]` stays ahead.
- **Tests:** `tests/test_array_star.mc`, `tests/test_slice_call.mc`. `tests/test3_array_star.mc`, `tests/test3_array_count.mc`, and `tests/test3_slice_call.mc` must fail.
- The user reported `make clean-all all test-all selfhost bootstrap promote` passes on gcc, clang, and tcc, and promoted **0.28.1.282**. Stem **0.28.1**. `Makefile` `VERSION` is **0.28.1**. Branch **`TMod-c_0.28`**. Build **282**. A `T[]` formal still lowers as it did in **0.27.1.219**. A brace-initialized `array of T` still compiles.
- Docs this round: `changelog.md`, `CURRENT.md`, `README.md`, `docs/language-report.md`, `docs/syntax-ebnf.md`, and `docs/parameter-passing.md`. The session archive and the `docs/project_bible.md` append for **275** through **282** wait until check-in.

## Version 0.28.1.281
- **Slice const.** `const array[] of T` freezes the pointer and the count. A variable is `const __tmc_slice_<element>`. `s := t` is `semantic_forbid_slice_const_write: const slice cannot be assigned`. `array[] of const T` freezes the elements. `s[i] :=` is `semantic_forbid_slice_const_write: const slice element cannot be assigned`. `s[] := p` on a slice variable is `semantic_forbid_slice_const_write: slice pointer is not assignable`. The pointer and the count are copied together.
- A copy compares the elements. Slice-level `const` is not part of that match, so a const slice value can be copied into a mutable slice of the same element. Element `const` must still match.
- A function result `const array[] of T` emits `const __tmc_slice_<element>`. C ignores a qualifier on a by-value return, and GCC warns `-Wignored-qualifiers`. `tests/test_slice_const.mc` returns `array[] of char`.
- **Tests:** `tests/test_slice_const.mc`. `tests/test3_slice_const.mc`, `tests/test3_slice_elem.mc`, and `tests/test3_slice_ptr2.mc` must fail. `tests/test3_slice_ptr.mc` passes `^char` to a `char[]` formal and must fail.
- The user reported `make clean-all all test-all selfhost bootstrap promote` passes on gcc, clang, and tcc, and promoted **0.28.1.281**. Stem **0.28.1**. `Makefile` `VERSION` is **0.28.1**. Branch **`TMod-c_0.28`**. Build **281**. A `T[]` formal still lowers as it did in **0.27.1.219**. A brace-initialized `array of T` still compiles.
- Docs this round: `changelog.md`, `CURRENT.md`, `README.md`, `docs/language-report.md`, `docs/syntax-ebnf.md`, and `docs/parameter-passing.md`. The session archive and the `docs/project_bible.md` append for **275** through **281** wait until check-in.

## Version 0.28.1.280
- **Slice index.** `s[i]` on a slice variable is `s.ptr[i]`. Parentheses around the variable are the same index. The element type supplies the pointer type, so an `integer` or a struct element is addressed by `sizeof` of that element. A write through `s[i]` changes the element. `@s[0]` is `&s.ptr[0]` and equals `s[]`. There is no count check. A `char[]` formal stays `buf[i]`. A brace list and a slice of an array have no `.ptr`.
- `s[i..j]` stays `semantic_accept_range_value: index of a slice value is not implemented`. `countof(a[i..j])` and `a[i..j][k]` stay errors. `show(pick())` and `array[*]` stay ahead. A field `array[] of char` is still a flexible member.
- **Tests:** `tests/test_slice_index.mc`.
- The user reported `make clean-all all test-all selfhost bootstrap promote` passes on gcc, clang, and tcc, and promoted **0.28.1.280**. Stem **0.28.1**. `Makefile` `VERSION` is **0.28.1**. Branch **`TMod-c_0.28`**. Build **280**. A `T[]` formal still lowers as it did in **0.27.1.219**. A brace-initialized `array of T` still compiles.
- Docs this round: `changelog.md`, `CURRENT.md`, `README.md`, `docs/language-report.md`, `docs/syntax-ebnf.md`, and `docs/parameter-passing.md`. The session archive and the `docs/project_bible.md` append for **275** through **280** wait until check-in.

## Version 0.28.1.279
- **Slice range.** `s := a[i..j]` and `return a[i..j]` copy the view into the slice struct. The length is `__tmodc_range_len`, so `buf[0..3]` has length 4 and `buf[2..1]` has length 0. The address is the same pointer a call would pass. Parentheses around the range are the same value. A const base, including a string, matches `array[] of const char`. `"hello"[0..4]` has length 5. A mutable array matches `array[] of char`.
- A const base copied into `array[] of char` is `semantic_bind_range_actual: const index range requires a const slice`. A mutable range copied into `array[] of const char` is `semantic_accept_range_value: mutable index range cannot match a const slice`. A range of a slice variable is `semantic_accept_range_value: index of a slice value is not implemented`.
- `countof(a[i..j])` and `a[i..j][k]` stay errors. A range passed to a `T[]` formal stays the split actual. A declaration initializer `var s: array[] of char = buf[0..1]` stays `codegen_slice_value_item: slice value initializer is not implemented`. `return buf[0..1]` from an `integer` function stays `index range is only legal as a slice actual`. `s[i]`, `show(pick())`, and `array[*]` stay ahead. A field `array[] of char` is still a flexible member.
- **Tests:** `tests/test_slice_range.mc`. `tests/test3_slice_range.mc` must fail.
- The user reported `make clean-all all test-all selfhost bootstrap promote` passes on gcc, clang, and tcc, and promoted **0.28.1.279**. Stem **0.28.1**. `Makefile` `VERSION` is **0.28.1**. Branch **`TMod-c_0.28`**. Build **279**. A `T[]` formal still lowers as it did in **0.27.1.219**. A brace-initialized `array of T` still compiles.
- Docs this round: `changelog.md`, `CURRENT.md`, `README.md`, `docs/language-report.md`, `docs/syntax-ebnf.md`, and `docs/parameter-passing.md`. The session archive and the `docs/project_bible.md` append for **275** through **279** wait until check-in.

## Version 0.28.1.278
- **Slice call.** A slice variable passed to a `T[]` formal passes `.ptr` and `.length`. The stamp is `-4`, so a count of 0 is still passed. Parentheses around the variable are the same actual. `type Buf = array[] of char` is that struct. A fixed array still passes its folded bound. A `char[]` formal passed onward still passes `{name}_length`.
- `s := buf` and `return buf`, when `buf` is a `T[]` formal of the same element type, build `(__tmc_slice_<element>){ buf, buf_length }`. A different element type is `semantic_resolve_stmt: slice value types differ`. A const element passed to a plain slice formal is `semantic_bind_slice_actual: const slice value requires a const slice`.
- `show(pick())`, where `pick` returns the struct, is `semantic_bind_slice_actual: slice value actual must be a variable`. Store the result, then pass the variable. `return a[i..j]`, `s[i]`, and `array[*]` stay ahead. A field `array[] of char` is still a flexible member.
- **Tests:** `tests/test_slice_call.mc`. `tests/test3_slice_call.mc` must fail. `tests/test3_slice_copy.mc` now returns `integer[]` as `array[] of char` and must fail.
- The user reported `make clean-all all test-all selfhost bootstrap promote` passes on gcc, clang, and tcc, and promoted **0.28.1.278**. Stem **0.28.1**. `Makefile` `VERSION` is **0.28.1**. Branch **`TMod-c_0.28`**. Build **278**. Build **277** is the return temporary below. A `T[]` formal still lowers as it did in **0.27.1.219**. A brace-initialized `array of T` still compiles.
- Docs this round: `changelog.md`, `CURRENT.md`, `README.md`, `docs/language-report.md`, `docs/syntax-ebnf.md`, and `docs/parameter-passing.md`. The Language Report §7.3 note for **277** is in this pass. The session archive and the `docs/project_bible.md` append for **275** through **278** wait until check-in.

## Version 0.28.1.277
- **Return temporary.** A valued `return` stores the result in `__ret_l` plus the source line only when a `DEFER` before that `return` will run. `codegen_c_return_has_defer` walks the same blocks as the cleanup and stops at the enclosing function. The value is assigned, the defers run, and the function returns the temporary. A valued `return` with no reached `DEFER` is `return` of the expression. A `return` with no expression still runs its defers and then returns. `ENSURE` still runs before the return. A `DEFER` that control did not pass is still skipped.
- No new test file. `tests/test_dbc.mc` returns a value after a `defer`, so that return still uses `__ret_l`.
- The user reported `make clean-all all test-all selfhost bootstrap promote` passes on gcc, clang, and tcc, and promoted **0.28.1.277**. Stem **0.28.1**. `Makefile` `VERSION` is **0.28.1**. Branch **`TMod-c_0.28`**. Build **277**. A program that compiled before still compiles. Generated C for a valued `return` with no reached `DEFER` no longer contains `__ret_l`.
- Docs this round: `changelog.md` and `CURRENT.md`. The Language Report §7.3 note and the README line were written with the **278** docs. The session archive and the `docs/project_bible.md` append wait until check-in.

## Version 0.28.1.276
- **Slice copy.** `s := t` and `return s` copy the two words of the slice struct. The elements stay where they are. The right-hand side is a bare slice variable, through parentheses, or a call whose result is that struct. `type Buf = array[] of char` is the same struct as a written `array[] of char`. The C result is `__tmc_slice_<element>`. An exported function's typedef is in the `.h`. A local function's typedef is in the `.c`. A module result and a method type whose result is a slice use that typedef. A fixed-array result still decays to a pointer. A slice whose element is an array stays the old array lowering.
- `return buf` on a `char[]` formal is `semantic_resolve_stmt: packing a slice formal is not implemented`. Another right-hand side is `semantic_resolve_stmt: slice value copy is not a slice value`. A different element type is `semantic_resolve_stmt: slice value types differ`. Compound assignment is `semantic_resolve_stmt: slice value assignment is :=`. A declaration initializer other than a brace list stays `codegen_slice_value_item: slice value initializer is not implemented`.
- Passing the struct into a `T[]` formal, packing a formal into the struct, `return a[i..j]`, `s[i]`, and `array[*]` stay ahead. A field `array[] of char` is still a flexible member.
- **Tests:** `tests/test_slice_copy.mc`. `tests/test3_slice_copy.mc` must fail.
- The user reported `make clean-all all test-all selfhost bootstrap promote` passes on gcc, clang, and tcc, and promoted **0.28.1.276**. Stem **0.28.1**. `Makefile` `VERSION` is **0.28.1**. Branch **`TMod-c_0.28`**. Build **276**. A `T[]` formal still lowers as it did in **0.27.1.219**. A brace-initialized `array of T` still compiles.
- Docs this round: `changelog.md`, `CURRENT.md`, `README.md`, `docs/language-report.md`, `docs/syntax-ebnf.md`, and `docs/parameter-passing.md`. The session archive and the `docs/project_bible.md` append for **275** and **276** wait until check-in.

## Version 0.28.1.275
- **Slice length and pointer.** On a bare slice variable, through parentheses, `countof(s)` reads `.length` and is not a constant. A zeroed variable has count 0. `s[]` reads `.ptr`. Its type is `^T`, including when the count is 0. On a `char[]` formal, `countof(s)` stays `{name}_length` and `s[]` is the pointer parameter. A brace-initialized `array of T` has neither word, so both stay errors. `a[]` on a fixed array is `empty brackets require a slice`. A field, an index, and `@s` are not this spelling yet.
- Assignment, `return`, passing the struct to a formal, `s[i]`, and `return a[i..j]` stay ahead. `array[*]` is not parsed. A field `array[] of char` is still a flexible member.
- **Tests:** `tests/test_slice_len.mc`. `tests/test3_slice_empty.mc` must fail.
- The user reported `make clean-all all test-all selfhost bootstrap promote` passes on gcc, clang, and tcc, and promoted **0.28.1.275**. Stem **0.28.1**. `Makefile` `VERSION` is **0.28.1**. Branch **`TMod-c_0.28`**. Build **275**. A `T[]` formal still lowers as it did in **0.27.1.219**. A brace-initialized `array of T` still compiles.
- Docs this round: `changelog.md`, `CURRENT.md`, `README.md`, `docs/language-report.md`, `docs/syntax-ebnf.md`, and `docs/parameter-passing.md`. The session archive and the `docs/project_bible.md` append wait until check-in.

## Version 0.28.1.274
- **Slice flag (0.28.1.273).** `[]` and `array of T` with no brackets are a slice. A written `0`, including a const expression that folds to 0, is a zero-length array. The flag is `is_slice`. `type_equals` treats the two as different types. `-a` prints `ARRAY[]` and `ARRAY[0]`. A formal follows the flag, so `array[0] of T` is not a slice formal. `countof(array[0] of char)` folds to 0. `countof` of a slice type stays rejected. The `.mh` text is `[]` or `[0]`. The reader accepts `[0]`. A generated C declarator for a zero-length array still uses empty brackets.
- **Slice variable (0.28.1.274).** A `VAR`, `LET`, or `CONST` whose type is a slice, and whose initializer is absent, lowers to one struct. The C name is `__tmc_slice_` plus the element spelling (`__tmc_slice_char`, `__tmc_slice_const_char`, `__tmc_slice_p_char`). The members are `ptr` and `integer length`. The declaration is `= {0}`. A brace list stays a C array, so `array of integer = { 1, 2, 3 }` is still three integers. Any other initializer is `codegen_slice_value_item: slice value initializer is not implemented`. A slice whose element is itself an array stays the old C array. A field stays a flexible array member. A formal stays `T *` plus the hidden length. The typedef is emitted once. An exported variable's typedef is in the `.h`. A local's typedef is in the `.c`. One unit may have 32 distinct slice typedefs.
- `countof(s)`, `s[]`, assignment, `return`, passing the struct to a formal, and `return a[i..j]` stay ahead. `array[*]` is not parsed. A field `array[] of char` is still a flexible member.
- **Tests:** `tests/test_array0.mc`, `tests/test3_array0.mc`, `tests/test_slice_var.mc`.
- The user reported `make clean-all all test-all selfhost bootstrap promote` passes on gcc, clang, and tcc, and promoted **0.28.1.274**. Stem **0.28.1**. `Makefile` `VERSION` is **0.28.1**. Branch **`TMod-c_0.28`**. Build **274**. Build **273** is the flag. Build **272** has no separate feature. **`TMod-c_0.27`** closed at **0.27.12.271**. The stem moved because a slice variable with no initializer is a struct, and a written `0` is no longer an open slice. A `T[]` formal still lowers as it did in **0.27.1.219**. A brace-initialized `array of T` still compiles.
- Docs this round: `changelog.md`, `CURRENT.md`, `README.md`, `docs/language-report.md`, `docs/syntax-ebnf.md`, `docs/parameter-passing.md`, `docs/grok_report-20261203-1909.md`, and an append in `docs/project_bible.md`.

## Version 0.27.12.271
- **Cyclic `IMPORT` (item 15a).** A `.mt` file is an export table in the same `# modc-mh/1` text as an `.mh`. It is the temporary interface while two units import each other. The compiler still analyzes one unit at a time.
- `-T` parses a skeleton and writes `Unit.mt` beside the `.mc`. It does not run semantic analysis. A local integer literal such as `const LIM = 4` is written with that number. A `CONST` whose initializer is any other expression is written with no integer. Types, including `instance` and `static`, come from the source spelling. `-T` is refused with `-a`, `-C`, `-H`, `-M`, `--check-mt`, and `--require-mt`.
- `--check-mt` runs semantic analysis and compares the exports `-M` would write with `Unit.mt`. The generated-by line is ignored. A private procedure may exist only in the `.mc`. A missing export, an extra export, or a different signature fails. The command writes nothing.
- When `Unit.mt` is beside the source, `-C`, `-H`, and `-M` run that comparison and write nothing if it fails. A unit with no `.mt` is unchanged. `--require-mt` fails when the template is missing. `-t` stays token tracing.
- An unquoted import opens `Unit.mh` when that file exists, and `Unit.mt` only when it does not. The open is `fopen`. A note on stderr names the template. A quoted `"foo.mh"` does not open `foo.mt`. The generated `#include` stays a `.h`.
- A plain `-M` still writes the `.mh` beside the `.mc`. An explicit `-M path` writes a copy. `-d` still moves that default `.mh`. The lookup does not read the `-d` directory. Leaving `-d` off the lookup file is agreed and not in this promote.
- A bound written `array[LIM]` is not folded by `-T`. A numeric bound is folded by the parser.
- **Tests:** `tests/cyclea.mc`, `tests/cycleb.mc`, and `tests/mt_skel.mc`, with the templates written and removed by hand. They are not part of `make test`.
- The user reported `make clean-all all test-all selfhost bootstrap promote` passes on gcc, clang, and tcc, and promoted **0.27.12.271**. Stem **0.27.12**. `Makefile` `VERSION` is **0.27.12**. Branch **`TMod-c_0.27`**. Build **271**. A unit that already has its `.mh` still compiles.
- Docs this round: `changelog.md`, `CURRENT.md`, `README.md`, `docs/language-report.md`, `docs/grok_report-20261201-2019.md`, and an append in `docs/project_bible.md`.

## Version 0.27.12.270
- **Index range (item 22).** `a[i..j]` is an inclusive slice actual, the same bounds as `for … to`. Both ends are required. Each side is a full expression. The length is `end - start + 1`. Signed overflow wraps like a C `int`. A negative result becomes 0 in `__tmodc_range_len`. The call passes `&base[start]` and that count. When the count is 0 and the start is negative, the address is the base, so `[0..-1]` does not form `&base[-1]`. A `VAR` or `REF` open array does not add a second `&`.
- The range is legal only as a slice actual: a direct call, a procedure variable, or a callable field. Assignment, `return`, `countof(a[i..j])`, and `a[i..j][k]` are `index range is only legal as a slice actual`. A fixed `array[N]` formal is the same error. A const base matches `const char[]`. It does not match a plain `char[]` or a `VAR` or `REF` slice. A `string`, a string literal, a fixed array, a slice formal, a `^T`, and a flexible array member are bases. A free `1..10` and a `case` label stay unparsed. There is no bounds check and no `strlen`.
- The hidden-length stamp uses `-3` for a range. `0` still means "not a slice," so an empty range can pass a real 0. Temps `__tmc_bN`, `__tmc_loN`, `__tmc_hiN`, and `__tmc_nN` are assigned once, in that order, immediately before the call. Another argument of the same call is evaluated when the call runs.
- A field after an index of a written `^Alias`, where `Alias` is a pointer, warns `the peel was omitted` and does not peel. The index keeps the name and clears the pointer flag. A written `^` still peels. The warning count is not yet printed after `-a` (item **28**).
- **Tests:** `tests/test_range.mc`. `tests/test3_range_return.mc`, `tests/test3_range_assign.mc`, `tests/test3_range_const.mc`, `tests/test3_range_fixed.mc`.
- The user reported `make clean-all all test-all selfhost bootstrap promote` passes on gcc, clang, and tcc, and promoted **0.27.12.270**. Stem **0.27.12**. `Makefile` `VERSION` is **0.27.12**. Branch **`TMod-c_0.27`**. Build **270**. Build **269** has no separate feature. The stem moved because a call that was an error now compiles. A program that compiled before still compiles.
- Docs this round: `changelog.md`, `CURRENT.md`, `README.md`, `docs/language-report.md`, `docs/syntax-ebnf.md`, `docs/grok_report-20261128-2026.md`, and an append in `docs/project_bible.md`. That report also records **0.27.11.268**.

## Version 0.27.11.268
- **Bare formal is a writable copy.** `n: T` may be the target of `:=`, `INC`, and `DEC`. The write changes the local copy. The caller does not change. Passing stays by value, so an expression actual stays legal. Generated C for a program that already compiled is unchanged: the formal is already a C local.
- `const n: T` stays the freeze. A write through that formal is still `cannot write through CONST parameter`. `ref n: T` still forbids a bare-name assign. `var n: T` still writes the caller.
- **Tests:** `tests/test_bare_param.mc`. `tests/test3_var_ref2.mc` and `tests/test3_var_pointer.mc` use `CONST` on the formal that must not be assigned. `tests/test3_var_pointer2.mc` uses `CONST REF`. `tests/test3_const_param.mc` and `tests/test3_ref_rebind.mc` stay failures.
- The user reported `make clean-all all test-all selfhost bootstrap promote` passes on gcc, clang, and tcc, and promoted **0.27.11.268**. Stem **0.27.11**. `Makefile` `VERSION` is **0.27.11**. Branch **`TMod-c_0.27`**. Build **268**. The stem moved because this is a language change. A program that compiled before still compiles.
- Docs this round: `changelog.md`, `CURRENT.md`, `README.md`, `docs/language-report.md`, and `docs/parameter-passing.md`. The session archive that also records this promote is `docs/grok_report-20261128-2026.md`.

## Version 0.27.10.267
- **Character `CONST` (19 remainder).** A character literal folds to the host `int`. `const C = 'a'` emits no C object. A use emits the integer. An export is `export const C complete 97`. A client folds that integer. `'\n'` is 10. `'\x41'` and `'\101'` are 65. A byte in 128..255 is sign-extended, so `'\xff'` and `'\377'` are -1. An octal value above 255 is masked to eight bits, so `'\400'` is 0. Named escapes are the C set. Any other `\q` is `q`. Hex is `\x` and two digits. Octal is one to three digits.
- `'a' + 1` folds when the declaration has a type. That initializer has no inferred type, because `char` is not an integer-ish name. Write `const PLUS: integer = 'a' + 1`. Unary minus keeps `char`, so `const NEG = -'a'` infers `char` and folds to -97.
- A string, a real, an array, a record, and a brace list stay `static const`. An enumeration constant stays its C name.
- A character literal in a `case` label still matches by token text. `case 'a'` and `case 97` stay separate in that check. A folded `const C = 'a'` is the integer 97, so `case C` collides with `case 97` in the front end. `case C` and `case 'a'` collide when the generated C is compiled.
- **Test:** `tests/test_char_const.mc`.
- The user reported `make clean-all all test-all selfhost bootstrap promote` passes on gcc, clang, and tcc, and promoted **0.27.10.267**. Stem **0.27.10**. `Makefile` `VERSION` is **0.27.10**. Branch **`TMod-c_0.27`**. Build **267**.
- Docs this round: `changelog.md`, `CURRENT.md`, `README.md`, `docs/language-report.md`, `docs/parameter-passing.md`, `docs/grok_report-20261125-2147.md`, and an append in `docs/project_bible.md`. That report also records the `.mt` plan for cyclic `IMPORT`. The plan is not implemented. `docs/syntax-ebnf.md` is unchanged.

## Version 0.27.10.265
- **Slice length on a method-type call (10c hole).** A call through a procedure variable or a callable field inserts the hidden element count. The formals come from the method type. `fp(buf)` and `box.h(buf)` pass the folded bound. A slice formal passes that formal's `_length`. An actual with no count is `semantic_resolve_call: open_array actual has no element count`. The typedef already carried `{name}_length`. The parser, the stamp emitter, and `.mh` are unchanged.
- A non-slice `VAR` or `REF` formal on a method type still does not gain `&`.
- **Tests:** `tests/test_slice_fp.mc`, `tests/test3_slice_fp.mc`, `tests/test3_slice_field.mc`.
- The user reported `make clean-all all test-all selfhost bootstrap promote` passes on gcc, clang, and tcc, and promoted **0.27.10.265**. Stem **0.27.10**. `Makefile` `VERSION` is **0.27.10**. Branch **`TMod-c_0.27`**. Build **265**.
- Docs this round: with **0.27.10.267**. Session archive: `docs/grok_report-20261125-2147.md`.

## Version 0.27.10.264
- **Same-unit mutual recursion (10b).** After procedure bodies are resolved, `semantic_check_mutual` builds a call graph of procedures and functions that have a body, plus the module entry. An edge is a `NODE_CALL` whose resolved symbol is another of those bodies. A self-call is left to the direct check. Every other procedure or function on a cycle must carry `RECURSIVE` on the completing declaration. The diagnostic is `semantic_rec_error: indirect recursion requires RECURSIVE (calls …)` at a call on that cycle. A call through a function pointer or a callable field has no resolved procedure and is not an edge. A call into another unit is not an edge. The module `begin` block is the entry's body. The entry itself has no `RECURSIVE` tag, so a module that calls only its own entry is not reported. The graph holds 256 procedures (`MAX_REC_GRAPH`).
- **Tests:** `tests/test_mutual.mc` (both marked), `tests/test3_mutual.mc` (neither marked), `tests/test3_mutual_one.mc` (one marked). `tests/test_proc_order.mc` marks `Ping` and `Pong`.
- **Tags the compiler's own cycles needed.** The statement walkers in `codegen_c.mc`, the expression helpers in `codegen_common.mc` (`codegen_emit_call_arg_deref`, `codegen_common_array_literal`, `codegen_common_field_access`, `codegen_common_countof_expr`, `codegen_common_sizeof_expr`, `codegen_common_inc_dec`), and `TParser::parse_block` and `TParser::parse_stmt` in `parser_main.mc`. The semantic walkers that share a cycle with `semantic_resolve_expr` and `semantic_analyze_block_body` are marked in `semantic.mc`. Generated C is unchanged. The keyword is a review flag.
- **`tmodc.lib.Strings`.** `write_to` formats the cycle diagnostic. `header System` exports `va_list` and `vsnprintf` for that helper. `va_start` and `va_end` stay `import … from "stdarg.h"` because they are macros.
- The user reported `make clean-all all test-all selfhost bootstrap promote` passes on gcc, clang, and tcc, and promoted **0.27.10.264**. Stem **0.27.10**. `Makefile` `VERSION` is **0.27.10**. Branch **`TMod-c_0.27`**. Build **264**. The stem moved because an unmarked cycle is now an error.
- Docs this round: `changelog.md`, `CURRENT.md`, `README.md`, `docs/language-report.md`, `docs/grok_report-20261124-1947.md`, and an append in `docs/project_bible.md`. `docs/syntax-ebnf.md` is unchanged. The keyword was already in the grammar.

## Version 0.27.9.261
- **`export extern type`.** `export extern type Name` reaches `parse_extern_type_decl`. `extern export type Name` already did. A bare foreign type emits no typedef. The `.mh` line is `export type Name opaque`.
- **`header System`.** `src/System.mc` gathers the C types and functions the compiler calls. `size_t` and `FILE` are foreign types. The functions are the ones from `stdio`, `stdlib`, `string`, and `ctype` that the `.mc` sources call. Generated C keeps those spellings. `^opaque` lowers to `void *`. `strtol`'s `endptr` is `char **`. `stderr`, `SEEK_END`, `SEEK_SET`, `LLONG_MAX`, and `LLONG_MIN` stay direct imports because they are macros. `strncasecmp` stays `import strncasecmp from "strings.h"` in `semantic.mc`. `header tmodc` still imports `size_t` from `"stddef.h"`.
- The user reported a clean rebuild on gcc, clang, and tcc, with no warnings, and promoted **0.27.9.261**. Stem **0.27.9**. `Makefile` `VERSION` is **0.27.9**. Branch **`TMod-c_0.27`**. Build **261**.
- Docs this round: `changelog.md`, `CURRENT.md`, `README.md`, `docs/language-report.md`, `docs/syntax-ebnf.md`, `docs/grok_report-20261120-2025.md`, and an append in `docs/project_bible.md`.

## Version 0.27.9.260
- **`COUNTOF` of an imported array type.** An imported name whose type is a complete fixed array folds. `export type Quad complete integer[4]` makes `countof(Quad)` the constant 4, and `countof(fixtures.arralias.Quad)` does the same. An alias `export type Alias complete Quad` follows `Quad` when that type is in this scope or in a star scope. `array[countof(Alias)]` is a constant bound. `countof(a)` on `var a: Alias` folds. `import Alias` alone has no bound and stays `semantic_countof_value: operand must be a complete array`. A pointer, a builtin, and an open array stay rejected. `SIZEOF` is unchanged.
- A star-imported alias used as a written type still resolves its right-hand name from the program scope. `var a: fixtures.arralias.Alias` is that case. `countof(fixtures.arralias.Alias)` does not need the variable.
- **Tests:** `tests/test_countof_import.mc`, `tests/test3_countof_alias.mc`, `tests/fixtures/arralias.mh`, `tests/fixtures/arralias.h`.
- The user reported `make clean-all all test-all selfhost bootstrap promote` passes on gcc, clang, and tcc, and promoted **0.27.9.260**. Stem **0.27.9**. `Makefile` `VERSION` is **0.27.9**. Branch **`TMod-c_0.27`**. Build **260**.
- Docs this round: `changelog.md`, `CURRENT.md`, `README.md`, `TODO-items-for-0.27.md`, and `docs/language-report.md`. No new grok report.

## Version 0.27.9.259
- **Instance call on a package-qualified type.** `q.getX()` looks up `Point__getX` when `q` is declared `fixtures.starpack.Point`. The written qualident is reduced to the export's source name before the search. `p.getX()` is unchanged. The call still needs a selective `import Point::getX`. `fixtures.starpack.Point::getX(q)` is the same method.
- **Test:** `tests/test_import_star2.mc`.
- The user reported `make clean-all all test-all selfhost bootstrap promote` passes on gcc, clang, and tcc, and promoted **0.27.9.259**. Stem **0.27.9**. `Makefile` `VERSION` is **0.27.9**. Branch **`TMod-c_0.27`**. Build **259**.
- Docs this round: `changelog.md`, `CURRENT.md`, `README.md`, and `docs/language-report.md`. No new grok report.

## Version 0.27.9.258
- **`import * as Alias`.** `import * as st from tmodc.lib.strings` binds `st` and does not also bind the qualident. `st()` is the module entry. `st.isString` is an export. `st.Point::print` is a method. `var p: st.Point` is a type. Generated C stays the module spelling (`tmodc__lib__strings__isString`, entry `tmodc__lib__strings`). `import * as integer` is a duplicate of the prelude name. A second star of the same module is still a duplicate.
- **Tests:** `tests/test_import_star_as.mc`, `tests/test3_import_star_as_int.mc`, `tests/test3_import_star_as_qual.mc`.
- The user reported `make clean-all all test-all selfhost bootstrap promote` passes on gcc, clang, and tcc, and promoted **0.27.9.258**. Stem **0.27.9**. `Makefile` `VERSION` is **0.27.9**. Branch **`TMod-c_0.27`**. Build **258**.
- Docs this round: `changelog.md`, `CURRENT.md`, `README.md`, `TODO-items-for-0.27.md`, `docs/language-report.md`, `docs/syntax-ebnf.md`, `docs/grok_report-20261120-0212.md`, and an append in `docs/project_bible.md`.

## Version 0.27.9.257
- **`IMPORT *` and the package C spelling (7 remainder).** `import * from tmodc.arena` binds that qualident and no bare name. A use is `tmodc.arena.arena_init`, `tmodc.arena.TChunk`, or `tmodc.arena.Point::print`. The longest imported qualident matches. The next identifier is the export. The module entry is the qualident call, `tmodc.arena()`. A dotted qualident is a type name. A selective import stays the bare name and may stand beside the star. `import * from "stdio.h"` is an error. A second star of the same module is a duplicate. `import * as Alias` is not in this promote.
- Every exported procedure, function, method, type, variable, enumeration constant, and the module entry uses that spelling in C. Each `.` and each `::` becomes `__` (`tmodc__arena__Point__print`, `tmodc__lib__String`). An exported struct or union prefixes both the tag and the typedef. Inside the defining unit the source stays bare. A unit with no package path keeps today's C names. Hosted `main` stays `main`. A non-exported procedure stays `static` under its source name. A quoted path, a `.h` import, an `EXTERN`, and `DEFINE` keep their spelling. The `.mh` line keeps the source name. `@format` stays 1.
- A return type and a file-scope brace list are stamped after the enumerators exist, so `pvoid` and `TOK_KEYWORD_AND` use the same C spelling as their declarations.
- **Tests:** `tests/test_import_star.mc`, `tests/test_pack_entry.mc`, `tests/test3_import_star_h.mc`, `tests/test3_import_star_bare.mc`, `tests/fixtures/starpack.mh`, `tests/fixtures/starpack.h`.
- The user reported `make clean-all all test-all selfhost bootstrap promote` passes on gcc, clang, and tcc, and promoted **0.27.9.257**. Stem **0.27.9**. `Makefile` `VERSION` is **0.27.9**. Branch **`TMod-c_0.27`**. Build **257**.
- Docs this round: `changelog.md`, `CURRENT.md`, `README.md`, `TODO-items-for-0.27.md`, `docs/language-report.md`, and `docs/syntax-ebnf.md`.

## Version 0.27.8.255
- **Drop `IS` (item 26).** `TOK_KEYWORD_IS` is commented out of the lexer enum, the keyword table, and the token-string case. `is` is an identifier. `IN` stays reserved for set membership. The parser never used `IS`. The EBNF already omitted it.
- The user reported that the complete test suite passes on gcc, clang, and tcc, and promoted **0.27.8.255**. Stem **0.27.8**. `Makefile` `VERSION` is **0.27.8**. Branch **`TMod-c_0.27`**. Build **255**.
- Docs this round: `changelog.md`, `CURRENT.md`, `README.md`, `TODO-items-for-0.27.md`, and `docs/language-report.md`.

## Version 0.27.8.254
- **Brace-list inference (21a remainder).** A non-empty `{ … }` whose elements share one static type is `array[N] of T`. `N` is the element count. The comparison is the same one `? :` uses. A nested brace is an element. An empty `{}`, an element with no type, or two elements that differ stays untyped, and a declaration that omits `:` reports `cannot infer type from initializer`. A written `:` stays the type, including a record initializer. `true`, `false`, and `nil` still have no type. Two ternary arms that are brace lists follow that rule: equal bounds and element types give the array type; different bounds are an error.
- A direct brace list stays a C initializer (`integer xs[3] = {1, 2, 3}`). A `LET` of an anonymous array places the mangled name inside the declarator (`integer row_l8_c5[3]`). A local `VAR` or `LET` array whose initializer is not itself a brace list is declared without an initializer and then filled by a byte copy from a compound literal, so `var pick = 0 < 1 ? {7, 8} : {9, 10}` compiles. A `const` or file-scope array whose initializer is not a brace list stops in codegen. A brace list on the right of `:=`, in `return`, or as a call argument is still a raw `{ … }`.
- **Real literals.** A decimal number with a dot and a following digit, or with an exponent, is `TOK_REAL` and has type `real`. `1.0`, `12.3`, `4.567E8`, and `1e-3` are reals. `1.` stays the integer `1`. One trailing `f`, `F`, `l`, or `L` stays on the real, so `3.14f` is one token. Integer `u` and `l` suffixes stay on `TOK_NUMBER`. `0x`, `0o`, and `0b` stop before a dot. Codegen strips `_` and does not treat a real as a based integer. `{ 1, 1.0 }` therefore stays untyped.
- **Tests:** `tests/test_infer_brace.mc`. `tests/test3_infer_brace_empty.mc`. `tests/test3_infer_brace_mixed.mc`. `tests/test3_infer_brace_width.mc`.
- The planned `IMPORT *` rule is locked in Language Report §3.2 and `docs/syntax-ebnf.md`. The compiler does not implement it. A `.` peels an imported pointer field only when the struct that declares that field is imported (§5.3).
- The user reported that all tests pass on gcc, clang, and tcc, and promoted **0.27.8.254**. Stem **0.27.8**. `Makefile` `VERSION` is **0.27.8**. Branch **`TMod-c_0.27`**. Build **254**.
- Docs this round: `changelog.md`, `docs/language-report.md`, `docs/syntax-ebnf.md`, `CURRENT.md`, `README.md`, `TODO-items-for-0.27.md`, `docs/grok_report-20261117-2142.md`, and an append in `docs/project_bible.md`.

## Version 0.27.8.253
- **`IMPORT … AS` (item 7 remainder).** `import Name as Alias` and `import Type::name as Alias`. `Alias` is one identifier. The binding in this unit is `Alias`. Generated C keeps the original spelling. `import printf as say` calls `say`. A later `printf(...)` is unknown. `import TPoint as Pt` writes `var p: Pt` and emits `TPoint`. A type use spelled with the C name resolves, so a `.mh` formal typed `Pair` resolves after `import Pair as Point`. `AS` is not the portable bind. `import integer from` a pack still rebinds `integer`. `import TPoint as integer` is a duplicate of the prelude name. `import Type::name as Alias` is the free call `Alias(...)`. `obj.name()` and `Type::name(...)` need `Type::name` with no alias. The dot call looks up `CName__name`.
- **Tests:** `tests/test_import_as.mc`. `tests/test3_import_as_shadow.mc`. `tests/test3_import_as_orig.mc`.
- `IMPORT *` and the module-name prefix stay later.
- The user reported `make clean-all all test-all selfhost bootstrap promote` succeeds on gcc, clang, and tcc, and promoted **0.27.8.253**. Stem **0.27.8**. `Makefile` `VERSION` is **0.27.8**. Branch **`TMod-c_0.27`**. Build **253**.
- Docs this round: `changelog.md`, `CURRENT.md`, `README.md`, `TODO-items-for-0.27.md`, `docs/language-report.md`, and `docs/syntax-ebnf.md`. No new grok report. The session archive remains `docs/grok_report-20261109-2011.md`.

## Version 0.27.8.252
- **Builtin type names.** `bit` is no longer a prelude type. Width forms (`integer N`, `cardinal N`) replaced it. `signed` and `unsigned` are reserved C spellings, in the same group as `int` and `long`. A bare `signed` lowers to C `signed` (`int`). A bare `unsigned` lowers to C `unsigned` (`unsigned int`). The documented prelude is unchanged: `bool`, `byte`, `char`, `integer`, `cardinal`, `real`, `string`.
- The user promoted **0.27.8.252**. Stem **0.27.8**. `Makefile` `VERSION` is **0.27.8**. Branch **`TMod-c_0.27`**. Build **252**. No suite result is recorded for this promote.
- Docs this round: `changelog.md`, `CURRENT.md`, `README.md`, and `docs/language-report.md`.

## Version 0.27.8.251
- **Self-host cleanup.** The self-host and bootstrap comments match the recipes. They regenerate every `src/**/*.mc` and do not copy hand-written C. A header unit still has no `.c`.
- Parser spellings on the paths that used them: `parse_switch_stmt`, `ELSE labels`, and `after`. That covers the switch, `SIZEOF`, `FOR`, and `INC` / `DEC` messages that had the old spelling.
- `node_create` allocates `sizeof(TNode)`.
- `tests/test_forward.mc` drops `procedure ProcD() forward`. `ProcC` still calls `ProcD`. The keyword stays.
- `src/tmodc/version.mh` is stamped `Generated by Mod-c 0.27.8`. `VERSION` is `0.27.8.251`.
- The user reported `make clean-all all test-all selfhost bootstrap promote` succeeds on gcc, clang, and tcc, and promoted **0.27.8.251**. Stem **0.27.8**. `Makefile` `VERSION` is **0.27.8**. Branch **`TMod-c_0.27`**. Build **251**.
- Docs this round: `changelog.md`, `CURRENT.md`, `README.md`, `TODO-items-for-0.27.md`, and `AGENTS.md`. `docs/language-report.md` and `docs/syntax-ebnf.md` are unchanged. No new grok report. The session archive remains `docs/grok_report-20261109-2011.md`.

## Version 0.27.8.250
- **Complete self-host** — `src/tmodc/version.mc` is `header version`. `make version` increments `src/build.number` and rewrites that file. The exports are `VERSION`, `VERSION_BASE`, and `BUILD_NUMBER`. `BUILD_NUMBER` is an integer `define`. The compiler lowers the unit to `src/c/tmodc/version.h`. No hand-written compiler C remains.
- `src/tmodc/parser/statement.mc` imports `from tmodc.node`.
- **`SIZEOF` of an imported type** — the parser's type list does not include imports, so `sizeof(TSwitchCase)` arrived as a designator and stopped with `semantic_resolve_sizeof: SIZEOF: type name is not a designator`. A name whose symbol is `SYM_KIND_TYPE` is promoted to a type operand. A builtin name on that arm is still an error. A `.h` import stays a designator. `COUNTOF` of an imported type name is unchanged.
- The user promoted **0.27.8.250**. Stem **0.27.8**. `Makefile` `VERSION` is **0.27.8**. Branch **`TMod-c_0.27`**. Build **250**. A three-compiler suite was not restated for this promote. The suite named under **0.27.8.247** is the one on record. This promote is in the working tree. HEAD is `2eba890` (**0.27.7.243**).
- Docs this round: `changelog.md`, `CURRENT.md`, `README.md`, `TODO-items-for-0.27.md`, `docs/language-report.md`, `docs/grok_report-20261109-2011.md`, and an append in `docs/project_bible.md`. `docs/syntax-ebnf.md` is unchanged. `AGENTS.md` still describes hand-written `node.c`.

## Version 0.27.8.247
- **Node port** — the live AST is `src/tmodc/node.mc` (`module tmodc.node`). Generated C is `src/c/tmodc/node.c` and `src/c/tmodc/node.h`. The struct is `TNode`. `export type Node = TNode`. `node_create` returns `^TNode`. `src/c/node.c` and `src/c/node.h` are archived.
- `symbol` and `symkind` moved into `node.mc`, which avoids an import cycle. `SymbolKind` order is unchanged. Item **15a** stays open. This merge is the workaround. `src/tmodc/symbol.mc` and `src/tmodc/symkind.mc` are archived.
- The user reported `make clean-all all test-all selfhost bootstrap promote` succeeds on gcc, clang, and tcc, and promoted **0.27.8.247**. Stem **0.27.8**. `Makefile` `VERSION` is **0.27.8**. Branch **`TMod-c_0.27`**. Build **247**. At that promote, `statement.mc` still imported `from "node.h"`.
- Docs this round: with **0.27.8.250**.

## Version 0.27.7.243
- **Folded integer `CONST` (item 19)** — a declaration `CONST` whose initializer folds to an integer emits no C object in the `.c` and none in the `.h`. A use that already folded stays a number. An ordinary use emits the integer. A negative value is parenthesized. `DEFINE` stays the macro. A value that does not fold (a string, an array, a record, or a brace list) still lowers to `static const`. An enumeration constant stays its C name.
- An exported folded integer is published as `export const LIM complete 4`. A line with no integer still parses (`export const Red complete` for an enum member). A client folds the imported integer the same way.
- A bare name in a brace list binds when it is already in scope. A name that is not yet in scope keeps its source spelling, so a top-level keyword table can still name an enumeration constant. A nested expression inside a brace still resolves strictly.
- A local `DEFINE`, `VAR`, or `LET` used as a constant expression reports `semantic_eval_const_expr: DEFINE is not a constant expression`, `VAR is not a constant expression`, or `LET is not a constant expression`. A character literal still lowers to an object. The folder accepts an integer literal.
- **Tests:** `tests/test_bound.mc` exports `const LIM = 4`. `tests/test3_bound_define.mc` rejects `define LIM = 4` as a `BOUND`. `tests/test3_bound_var.mc` rejects `var LIM = 4`. `tests/test_array.mc` prints `LIMIT`, so a dropped object without the integer fails the C compile.
- `make test`, `make test2`, and `make test3` append to `build/test/test1_results.out`, `test2_results.out`, and `test3_results.out`. A few gcc warnings in those logs are still being cleaned up.
- Expand the test suite as features land. `test_*` compiles and runs. `test2_*` is a semantic or `-a` success. `test3_*` is any non-zero exit. Message text is not locked.
- The user reported that all tests pass and that `make selfhost bootstrap` passes on gcc, clang, and tcc, and promoted **0.27.7.243**. Stem **0.27.7**. `Makefile` `VERSION` is **0.27.7**. Branch **`TMod-c_0.27`**. Build **243**. `src/c/version.h` is `0.27.7.243`.
- Docs this round: `changelog.md`, `CURRENT.md`, `README.md`, `TODO-items-for-0.27.md`, and `docs/language-report.md`. `docs/syntax-ebnf.md` is unchanged. The grok report and the `docs/project_bible.md` append wait until **0.27.8**.

## Version 0.27.7.242
- **Else labels (item 10d)** — `else A, B, default:` shares one body with the required `else`. `else` stays the last arm. `else:` is the residual alone. `else default:` is that same arm. A list that names a constant ends with `default`, and `default` is last. `else A, B:`, `else A default:`, `else default, A:`, and `else case A, default:` are parse errors.
- `default` is a keyword. Generated C lists the names and ends the arm with `default:`, then the body and `break`.
- A folded integer value appears once in the switch, on a `case` arm or on the else arm. A character literal matches another character literal with the same token text. The error is `semantic_switch_note: duplicate switch label`. A label that does not fold is left to the C compiler.
- **Tests:** `tests/test_else_label.mc`. `tests/test3_else_label_tail.mc`, `tests/test3_else_label_comma.mc`, `tests/test3_else_label_order.mc`, `tests/test3_else_label_case.mc`, `tests/test3_else_label_dup.mc`.
- The user reported `make clean-all all test-all selfhost bootstrap promote` clean on gcc, clang, and tcc, and promoted **0.27.7.242**. Stem **0.27.7**. `Makefile` `VERSION` is **0.27.7**. Branch **`TMod-c_0.27`**. Build **242**. `src/c/version.h` is `0.27.7.242`. This promote is in the tree with these docs.
- Docs this round: `changelog.md`, `CURRENT.md`, `README.md`, `TODO-items-for-0.27.md`, `docs/language-report.md`, `docs/syntax-ebnf.md`, `docs/grok_report-20261106-1854.md`, and an append in `docs/project_bible.md`.

## Version 0.27.6.240
- **Import list separator** — a `:` where an import list expects `,` is a parse error. `parse_import_item` may return nil when the token is not an identifier. Its postcondition is `item == nil or item^.kind == NODE_IMPORT_ITEM`. The old `ensure` read `item^.kind` on that nil return and aborted. After an item, the next token must be `,` or `FROM`. The message is `parse_import_stmt: expected ',' or FROM in IMPORT`.
- A newline before `from`, and a trailing comma before `from`, stay legal.
- The user applied the change, tested it, and promoted **0.27.6.240**. Stem **0.27.6**. `Makefile` `VERSION` is **0.27.6**. Branch **`TMod-c_0.27`**. Build **240**.
- Docs this round: `changelog.md`.

## Version 0.27.6.239
- **Package root** — an unquoted import finds its root from the compiling file's directory and the declared package path. The filename is not part of that match. `src/tmodc/node.mc.inprogress` declared `module tmodc.node` has the same root as `src/tmodc/node.mc`.
- The import still names one file. `from tmodc.arena` opens `<root>/tmodc/arena.mh`, the export table beside a finished `tmodc/arena.mc`. No other suffix is tried.
- The user promoted **0.27.6.239**. Stem **0.27.6**. `Makefile` `VERSION` is **0.27.6**. Branch **`TMod-c_0.27`**. Build **239**.
- Docs this round: `changelog.md`, `docs/language-report.md`.

## Version 0.27.6.238
- **`forward` lines** — compiler sources comment out procedure `forward` declarations now that a later procedure can be called without the marker. `examples/kilo/kilo.mc` and `examples/sds/Tsds.mc` drop theirs. The keyword stays. `tests/test_forward.mc` still has `procedure ProcD() forward`.
- Stem **0.27.6**. `Makefile` `VERSION` is **0.27.6**. Branch **`TMod-c_0.27`**. Build **238**. Commit `b95bd9b`. No suite result is in the commit message.
- Docs this round: this entry, with **0.27.7.242**.

## Version 0.27.6.237
- **Optional procedure `FORWARD`** — a top-level procedure or function may call one defined later in the same file. The keyword stays legal. Semantic analysis already registers every top-level procedure before bodies. Generated C writes one `static` prototype for each non-exported procedure or function that has a body, after the other declarations, then the bodies in source order. An exported procedure is prototyped in the `.h`. A `forward` line completed by a later body is not emitted again. A `forward` with no body, and `EXTERN`, stay where they are written. A function that returns a struct by value is emitted after that struct's body. `RECURSIVE` is unchanged. A header unit is unchanged.
- A doc comment `(** … *)` above a moved body, or above the program or module `begin`, is emitted with that body. The program entry comment sits above `int modc(...)`. An ordinary `(* *)` comment is not a node and stays where the source walk leaves it. A comment above an import, a type, or `EXTERN` stays in place.
- **Tests:** `tests/test_forward.mc` (`ProcB` calls `ProcA` with no `forward`; `ProcD() forward` is still completed by a later body). `tests/test_proc_order.mc` (`Use` calls `Make(): Box` before `type Box`; `Ping` and `Pong` call each other). `tests/test_type_forward.mc` drops `type TString forward`. The method type before the struct body stays.
- `FORWARD` remains a reserved keyword. Removing it waits until existing `forward` lines are deleted. A lone signature with no `BEGIN` and no `EXTERN` in a program was left as it is.
- The user reported `make clean-all all test-all selfhost bootstrap promote` clean on gcc, clang, and tcc, and promoted **0.27.6.237**. Stem **0.27.6**. `Makefile` `VERSION` is **0.27.6**. Branch **`TMod-c_0.27`**. Build **237**. Commit `34763ce` is **0.27.5.234**. This promote is in the tree with these docs.
- Docs this round: `README.md`, `CURRENT.md`, `changelog.md`, `docs/language-report.md`, `docs/syntax-ebnf.md`, `docs/grok_report-20261102-1834.md`, and an append in `docs/project_bible.md`.

## Version 0.27.5.234
- **Struct and union typedef order (item 17)** — generated C emits one incomplete `typedef struct Name Name` or `typedef union Name Name` for each aggregate this file owns, then pointer aliases whose pointees are ready (`type p = ^T`, then `type pp = ^p`), then the remaining declarations in source order. The body keeps the tag (`typedef struct Name {`, `typedef union Name {`). `.mh` stays source order. The grammar is unchanged.
- A same-file struct or union may omit `type Name FORWARD`. The marker remains an incomplete tag when the file has no body. `opaque` and `^opaque` are left in source order. A pointer to an enum, or a non-pointer alias, waits for that declaration. A by-value field of a later struct still needs that struct's body earlier in the source. A method type that names the struct before the body stays legal. `type A = ^B` and `type B = ^A` remains a semantic error.
- The header uses the same order for the types it already emits. `extern` types are skipped. More than 1024 top-level declarations is `codegen_emit_type_preamble: too many declarations`.
- **Tests:** `tests/test_type_order.mc`, `tests/test3_type_ptr_cycle.mc`. The same commit adds the `char` and `cardinal` loops in `tests/test_for.mc` and `tests/test3_for_index.mc` (`real` rejected). Those lock the **0.27.3.227** index gate.
- The user reported `make clean-all all test-all selfhost bootstrap promote` clean on gcc, clang, and tcc, and promoted **0.27.5.234**. Stem **0.27.5**. `Makefile` `VERSION` was **0.27.5**. Branch **`TMod-c_0.27`**. Build **234**. Commit `34763ce`.
- Docs this round: with **0.27.6.237**.

## Version 0.27.5.232
- **`BOUND` (item 25)** — optional on `WHILE`, `REPEAT`, and `LOOP`, before any `INVARIANT`. One const-expression. `FOR` does not take it. An omitted bound leaves the loop as it is. A second `BOUND` is a parse error.
- The value is a compile-time integer. The largest trusted value is **2,147,483,647**. Default `integer` is C `int`. A larger literal is cut to 32 bits before the sign check. A negative value is an error. `0` is legal only on `LOOP` and emits no counter.
- A positive bound counts body entries with `cardinal __bound_l{line}_c{column}`. The check is `assert(__bound < Nu)` at the start of the body, then the counter increments. The next entry aborts. `--assert-off` omits the counter. `--dbc-off` leaves it. `BOUND` is not a contract clause.
- **Tests:** `tests/test_bound.mc`. `tests/test3_bound_while0.mc`, `tests/test3_bound_repeat0.mc`, `tests/test3_bound_neg.mc`, `tests/test3_bound_var.mc`.
- **19 remainder** stays open. `const LIM = 4` then `bound LIM` still emits `static const integer LIM` and gcc warns that `LIM` is unused.
- The user reported that all tests pass and that gcc, clang, and tcc each pass, and promoted **0.27.5.232**. Stem **0.27.5**. `Makefile` `VERSION` is **0.27.5**. Branch **`main`**. Build **232**.
- Docs this round: `changelog.md`, `CURRENT.md`, `TODO-items-for-0.27.md`, `docs/language-report.md`, `docs/syntax-ebnf.md`, `docs/grok_report-20261030-2000.md`, and an append in `docs/project_bible.md`.

## Version 0.27.4.230
- **`VAR` / `REF` designator** — a `VAR` or `REF` formal that codegen addresses requires a designator. A designator is a name, or that name through a field, an index, or a postfix `^`. Parentheses are skipped.
- `semantic_formal_needs_address` uses the written formal's `is_pointer`, the same test as `codegen_args_needs_address`. `type Object = ^TObject` keeps `is_pointer` false, so `var self: Object` and `ref self: Object` both require a variable. A written `ref p: ^T` passes the pointer value.
- `self as Object` is `semantic_check_byref_actual: VAR or REF parameter requires a designator`. A designator with `upcast_ptr` set is `semantic_check_byref_actual: pointer upcast is not a variable of this VAR or REF type`. That call is the one that lowered to `&&`.
- `@` of a designator is accepted, including `(@p[1])`. `tests/test_ptr_index.mc` keeps `(@p[1]).bump()`.
- A `CONST` formal and a bare formal stay by value. A child variable passed to `ref Parent` stays legal.
- **Tests:** `tests/test3_byref_cast.mc` (`var self: Object`), `tests/test3_byref_ref.mc` (`ref self: Object`). `tests/Nodes.mc` is renamed `tests/test_Nodes.mc`, so `make test` runs it. `Node::free` copies `var object: Object = self as Object` and calls `object.free()`.
- The user reported that gcc, clang, and tcc each pass, and promoted **0.27.4.230**. Stem **0.27.4**. `Makefile` `VERSION` is **0.27.4**. Branch **`main`**. Build **230**.
- Docs this round: `changelog.md`, `CURRENT.md`.

## Version 0.27.4.229
- **Pointer-alias `as`** — `semantic_type_is_pointer` reads the type and one `resolved_type` step. `semantic_maybe_upcast` and an explicit `as` set `upcast_ptr` from that. `type Node = ^TNode` emits `&((*(expr)).base)`.
- **`.mh` free** — `mh_module_free` frees each export's `name` and `method_owner` and sets them to nil. Those two are `mh_strdup_n` copies. The other name pointers remain inside `source`.
- `tests/Nodes.mc` is the program that showed the pointer-alias cast (`Object(...) as Node`). **0.27.4.230** renames that file to `tests/test_Nodes.mc`.
- Stem **0.27.4**. `Makefile` `VERSION` is **0.27.4**. Branch **`main`**. Build **229**. Commit `7e157f7`. Recorded from that commit. No suite result is in the commit message.
- Docs this round: this entry, with **0.27.4.230**.

## Version 0.27.4.228
- **Anonymous nested `UNION`** — a field written `union` … `end` inside a `struct` or a named `union` has no name. Its members are in scope on the enclosing aggregate (`box.tag`, `box.a.n`, `box.b`). C is an unnamed `union { ... };`.
- A promoted name that clashes with the parent, a sibling promoted member, or an `EXTENDS` ancestor is an error. Nested anonymous unions are allowed. A nested struct stays a named type. Named `type T = union` is unchanged and still has no `EXTENDS`.
- `.mh` spells that field `union (a: Arm, b: integer)` inside the field list. `@format` stays 1. The word `union` followed by `:` is a field name. An older reader rejects a line that contains `union (`.
- **Tests:** `tests/test_anon_union.mc` (`tag` stays 1 while `b` reads 7). `tests/test3_anon_union.mc` rejects a promoted `tag` that repeats the parent field. `tests/test_union.mc` and `tests/test3_union.mc` stay.
- `src/c/node.c` and `src/c/node.h` stay hand-written. This form is what a later port of `Node` needs. The port is not started.
- The user reported `make CC=gcc clean-all all test-all selfhost bootstrap promote` clean on gcc, clang, and tcc, and promoted **0.27.4.228**. Stem **0.27.4**. `Makefile` `VERSION` is **0.27.4**. Branch **`main`**. Build **228**.
- Docs this round: `changelog.md`, `CURRENT.md`, `README.md`, `TODO-items-for-0.27.md`, `AGENTS.md`, `docs/language-report.md`, `docs/syntax-ebnf.md`, `docs/grok_report-20261026-1932.md`, and an append in `docs/project_bible.md`.

## Version 0.27.3.227
- **`FOR` index type (item 28)** — on `for i =`, an omitted type is the type of the start expression. A numeric literal is `integer`, so `for i = 1 to count` stays `integer`. An unknown start type is `integer`. `for i: T =` uses `T`. `for i :=` uses the variable's type.
- The declaring form accepts a type C can step with `++` or `--`: `integer`, `int`, `char`, `size_t`, `cardinal`, `byte`, an enumeration, or a pointer. `real`, `bool`, `string`, arrays, and structs are rejected. Both bounds use that test. `for c = 'A' to 'Z'` is legal.
- An enumeration constant is typed `integer`. `for i = Red to Blue` is an `integer` loop. `for e: Color = Red to Blue` is the enumeration.
- The end temporary already has this type (item 18, **0.27.2.225**). The test stays a direct `<=` or `>=`.
- **Tests:** `tests/test_for.mc` covers `char`, `cardinal`, `byte`, `size_t`, a `size_t` start, `^char`, and `Color`. `tests/test3_for_real.mc` rejects `real`. `tests/test3_for_cardinal.mc` is removed. `tests/test3_for_assign.mc` and `tests/test3_for_mix.mc` stay.
- The user reported `make CC=gcc clean-all all test-all selfhost bootstrap promote` clean on gcc, clang, and tcc, and promoted **0.27.3.227**. Stem **0.27.3**. `Makefile` `VERSION` is **0.27.3**. Branch **`main`**. Build **227**.
- Docs this round: `changelog.md`, `CURRENT.md`, `TODO-items-for-0.27.md`, `docs/language-report.md`.

## Version 0.27.2.226
- **`tmodc.lib` wrappers** — `src/tmodc/lib/String.mc`, `Cardinal.mc`, `Integer.mc`, and `Real.mc`. Each module entry fills a small struct (`TString` also stores `length`) and returns it. `TString::value`, `TCardinal::value`, `TInteger::value`, and `TReal::value` read that field.
- Stem **0.27.2**. `Makefile` `VERSION` is **0.27.2**. Branch **`main`**. Build **226**. Commit `e4eb090`. Recorded from that commit. No suite result is in the commit message.
- Docs this round: this entry, with **0.27.4.228**.

## Version 0.27.2.225
- **`FOR` end temporary (item 18)** — the saved end has the index type. The name stays `__for_end_l{line}_c{column}`. The test is a direct `<=` or `>=`. No `long long` cast.
- `for i :=` uses the type of the variable already in scope. A `size_t` index stores a `const size_t` end. At this build, `for i =` with no written type is `integer`. `for i: T =` uses `T`. An unknown type falls back to `integer`. Item **28** (**0.27.3.227**) takes that omitted type from the start expression.
- Compiler loops that were `for i := 0 to n - 1` are `for i := 1 to n`, and the body indexes `i - 1`. An empty `size_t` count is `1 <= 0`, which does not run.
- `NUM_KEYWORDS` returns `integer`. The keyword scan casts that result to `size_t` so it matches its index. The exported-declaration loop in `codegen_header.mc` uses `var i: size_t`.
- `BY` is unchanged: a numeric literal. `BY 0` is rewritten to step 1.
- The user reported `make clean-all all test-all selfhost bootstrap promote` clean, with no warnings, and promoted **0.27.2.225**. Stem **0.27.2**. `Makefile` `VERSION` is **0.27.2**. Branch **`main`**. Build **225**.
- Docs this round: `changelog.md`, `CURRENT.md`, `TODO-items-for-0.27.md`.

## Version 0.27.2.223
- **Compiler sources** — `.mc` and `.mh` moved under `src/tmodc/` as package `tmodc`. `module tmodc.parser.parser_main()` is the unit `parser_main`. Generated C mirrors that path (`src/c/tmodc/parser/parser_main.c`). Hand-written `src/c/node.c`, `src/c/node.h`, and Makefile-written `src/c/version.h` stay in `src/c/`.
- `header tmodc.tmodc` is `src/tmodc/tmodc.mc`. It generates `src/c/tmodc/tmodc.h` and `src/tmodc/tmodc.mh`, and no `.c`. `program tmodc.modc` is `src/tmodc/modc.mc`. The `Makefile` follows the package.
- Stem **0.27.2**. `Makefile` `VERSION` is **0.27.2**. Branch **`main`**. Build **223**. Commit `3c2a043`. Recorded from that commit. No suite result is in the commit message.
- Docs this round: this entry, with **0.27.4.228**.

## Version 0.27.2.222
- **C tree** — generated and hand-written C live under `src/c/`, mirroring the `.mc` path. `src/parser/parser_main.mc` lowers to `src/c/parser/parser_main.c`. `.mh` stays beside the `.mc`. Hand-written `node.c` / `node.h` and Makefile-written `version.h` are under `src/c/`.
- `-M` is the only flag that writes an `.mh`. `-C` writes the `.c` and the companion `.h`. With no `-d` and no explicit `-M` path, the `.mh` is written beside the `.mc`. `-d` uses the basename only, so a package unit needs an explicit `-C` and `-H`.
- `make`, `selfhost`, `bootstrap`, and `promote` compile and copy through `src/c`. Objects stay `build/c/<rel>.o`. `make version` writes `src/c/version.h`. `src/build.number` stays in `src/`.
- A `HEADER` unit still has no `.c`. Promote removes a stale `.c` under `src/c/` when the verified output has none.
- The user reported `make CC=gcc clean-all all test-all selfhost bootstrap promote` clean on gcc, clang, and tcc. Stem **0.27.2**. `Makefile` `VERSION` is **0.27.2**. Branch **`main`**. Build **222**. `TMod-c_0.27` is still at **0.27.1.216**.
- Docs this round: `CURRENT.md`, `changelog.md`, `README.md`, `TODO-items-for-0.27.md`, `AGENTS.md`, Language Report §3.1 / §3.1.1, `sqlite3/SQLite3-wrapper-for-TMod-c.md`, `docs/grok_report-20261020-222.md`, and an append in `docs/project_bible.md`.

## Version 0.27.2.221
- **Dual `FOR`** — `for i := start` still assigns a variable already in scope. `for i = start` and `for i: integer = start` declare an `integer` whose scope ends at `end`. The index may shadow an outer variable. After `end`, that outer variable is unchanged.
- An omitted type is `integer`. The written type is `integer` or `int`. `cardinal` is rejected as the index type (`semantic_check_for_local: FOR index type must be integer`). A `cardinal` bound expression is still accepted. `for i: integer :=` is a parse error.
- The body must not assign, `INC`, or `DEC` the control name. That rule covers both forms.
- The end temporary stays `const long long __for_end_l{line}_c{column}` (item **18**). `BY` is still a numeric literal. `BY 0` is rewritten to step 1.
- **Tests:** `tests/test_for.mc` (outer `shadow` stays 40, `for k =`, `for k: integer =`, plus the existing `:=` and same-line nested loops). `tests/test3_for_assign.mc` (`i := 2` inside `for i =`). `tests/test3_for_cardinal.mc`. `tests/test3_for_mix.mc` (`for i: integer :=`).
- The user reported `make CC=gcc clean-all all test-all selfhost bootstrap promote` clean on gcc, clang, and tcc, and promoted **0.27.2.221**. Stem **0.27.2**. `Makefile` `VERSION` is **0.27.2**. Branch **`TMod-c_0.27`**. Build **221**.
- Language Report §7.1 and §11. EBNF `for-statement`. Docs this round: `CURRENT.md`, `changelog.md`, `README.md`, `TODO-items-for-0.27.md`, `docs/language-report.md`, `docs/syntax-ebnf.md`, `docs/grok_report-20261019-221.md`.

## Version 0.27.1.219
- **Slice formals** — an open-array parameter lowers to the pointer plus a hidden `integer` immediately after it. The C name is `{name}_length`. It is not a TMod-c identifier. A parameter that already has that spelling is a semantic error.
- Open means `array_size == 0` and the array is not a pointer: `char[]`, `array[] of char`, a one-step alias (`type Buf = char[]`), and `^char[]`. Each open formal gets its own count, before the next source formal and before `...`.
- Not a slice: fixed `array[N]` / `T[N]`; `^T` including `^pchar`; pointer-to-array `^array[] of T` / `^array[N] of T`; a field `buf: array[] of char` (flexible array member).
- Calls insert the count. A fixed-array actual passes `((integer)N)`. A slice-formal actual passes that formal's `_length`. A `VAR` / `REF` actual written `@array` counts the operand. `^char`, `string`, a scalar, or a local open array is `semantic_resolve_call: open_array actual has no element count`. No `strlen`.
- `countof` on a slice formal is `integer` and is not a constant. It emits `{name}_length`. `array[countof(s)]` stays illegal. Fixed-array `countof` is unchanged.
- Hosted `main` stays `int main(int argc, char **argv)`. `program kilo(args: ^char[])` is called as `kilo(argv, argc)`. `program Demo(argc, argv: ^char[])` is called as `Demo(argc, argv, argc)`. `countof` on that program slice is `argc` (includes `args[0]`, excludes the `NULL` at `argv[argc]`). A module `function main` with `argv: ^char[]` grows `argv_length` that the operating system does not pass. Use `^pchar` there.
- A call through a function pointer or a callable field does not insert the length yet. `.mh` already spells `[]` (**0.27.1.217**). No new export flag. Parser unchanged.
- **Programs:** `src/modc.mc` and `examples/kilo/kilo.mc` are `program …(args: ^char[])`. `countof(args)` is the argument count. `examples/sds/Tsds.mc` writes `sds::freeSplitRes(tokens: ^sds, count: int)` so that formal stays one pointer. `tests/test_mh_array.mc` uses `argv: ^pchar` on its module `main`. `examples/ComputePi.mc` still uses `(argc, argv: ^char[])`.
- **Tests:** `tests/test_slice.mc`, `tests/test_slice_argv.mc`, `tests/test3_slice_ptr.mc`. `tests/test2_var_ref.mc` (`PrintArray(@data, 5)`) stamps the folded bound.
- The user reported that self-host succeeds and that gcc, clang, and tcc each pass. Stem **0.27.1**. `Makefile` `VERSION` is **0.27.1**. Branch **`TMod-c_0.27`**. Build **219**.
- Language Report §3.1, §5.3, §5.4, §10.2, and §11. Docs this round: `CURRENT.md`, `changelog.md`, `README.md`, `TODO-items-for-0.27.md`, `docs/parameter-passing.md`, `docs/grok_report-20261019-1430.md`.

## Version 0.27.1.218
- Moved Lexer.mc to lexer/ (lexer.Lexer.mc). Moved mh_* to mh/. Moved declaration, statement, expression, parser_* to parser/. Moved semantic.mc to semantic/.
## Version 0.27.1.217
- **`.mh` array type-specs** — an anonymous array on an export round-trips. `@format` stays 1. A line with no array suffix still parses. An older compiler rejects a new array line.
- Suffix form when the element is a named or `opaque` leaf, the array is not a pointer, and the const flags match: `Node[]`, `^Node[]`, `const ^char[]`, `integer 32[4]`, `^opaque[]`. Open is `[]`. A folded bound is `[N]`.
- Keyword form otherwise: `const array[] of Node`, `array[] of const Node`, `^array[] of Node`, `array[] of integer[4]`. A named formal (`s: Buf`) still emits the name.
- A `CONST` formal of `array[] of Node` prints the same text as a formal of type `const array[] of Node`. The slice shapes do not hit that hole.
- **Tests:** `tests/test_mh_array.mc`, `tests/test2_mh_array.mc` (`countof(r.cells) == 4`). The user reported the round-trip compiles after regenerating `src/codegen/codegen_mh.mc`.
- Language Report §3.2 and §5.4. EBNF comment on `array-suffix`. Stem **0.27.1**. `Makefile` `VERSION` is **0.27.1**. Branch **`TMod-c_0.27`**.
- Docs this round: `CURRENT.md`, `changelog.md`, `README.md`, Language Report §3.2 / §5.4 / §11, `TODO-items-for-0.27.md`, `docs/syntax-ebnf.md`. Session report next time. Slice formals (the hidden length) stay open.

## Version 0.27.1.216
- **`DEFINE` with `=`** — `define Name = replacement` and `define Name(params) = replacement`. The `=` is required TMod-c punctuation and is omitted from `#define`. A `(` with no space after the name selects the function-like arm. The replacement stays C text (`\`, `#`, `##`, and a later `=`). It may be empty. A missing space before the replacement is inserted, so `define ANSWER=42` emits `#define ANSWER 42`.
- A raw `#define` line stays pass-through and unbound. `#define INIT = 0` keeps the `=`. The 0.26.5.188 rest-of-line form is a parse error.
- **Tests:** `tests/test_define.mc` (spacing around `=`, empty body, `##`, variadic, raw `#define INIT = 0`). `tests/test3_define.mc` (missing name). `tests/test3_define_eq.mc` (missing `=`).
- **Examples:** `examples/kilo/kilo.mc`, `examples/kilo/read_key.mc`, `examples/sds/Tsds.mc`.
- Language Report §4.1.1 and §11. EBNF `define-decl` (user). Stem **0.27.1**.
- User promoted **0.27.1.216**. `Makefile` `VERSION` is **0.27.1**. Branch **`TMod-c_0.27`**. Development tree is **TMod-c-dev**.
- Docs this round: `CURRENT.md`, `changelog.md`, `README.md`, Language Report §4.1.1 / §11, `docs/grok_report-20261016-1455.md`. `docs/syntax-ebnf.md` was already updated by the user.

## Version 0.26.12.213
- **`src/` tree** — `make`, `selfhost`, `bootstrap`, and `promote` keep the path under `src/`. `src/codegen/foo.c` compiles to `build/c/codegen/foo.o`. Each directory that holds a `.h` is an `-I` root. The self-host mirror is searched before `-Isrc`.
- **`codegen` package** — the six codegen units moved to `src/codegen/` as `module codegen.<unit>`. The package root peels to `src/`. `from arena` opens `src/arena.mh`. The `.mc`, `.c`, `.h`, and `.mh` moved together.
- **Several inputs** — semantic analysis, `context.source_path`, and output paths use the file being compiled. They were using the first `.mc` on the command line, so a later prefixed unit looked for `.mh` files beside that first file.
- **Docs:** Language Report §4.2 constant expressions (a `const` object is not an ISO C constant expression). **`DEFINE` with `=`** planned for **0.27**, not implemented. **0.26.5.188** still parses `DEFINE identifier rest-of-line`.
- Stem stays **0.26.12**. User promoted **0.26.12.213**. Last planned build on branch **`mod-c_0.26`**.
- Docs this round: `CURRENT.md`, `changelog.md`, `README.md`, Language Report §3.2 / §4.1.1 / §4.2 / §11, `docs/syntax-ebnf.md`, `docs/grok_report-20261015-1939.md`.

## Version 0.26.12.212
- **Package path** — a `PROGRAM`, `MODULE`, or `HEADER` name may be a qualident. The last identifier is the unit name (`module tmodc.lib.String()` is `String()`). The prefix is the package path. The `end` tag repeats the unit name (`end String`).
- **Directory import** — an unquoted qualident has one file, `<root>/dots/as/slashes.mh`. No flat `something.else.Something.mh` probe. A quoted path is the written file. A quote that does not end in `.mh` is a C `#include`. The root peels only when the source path is the directory form of the declared qualident. A unit with no prefix uses the directory that contains the source.
- **Output names** — the default stem is the source filename. The unit's own `#include` and header guard use the `.h` basename. `tmodc/lib/String.mc` writes `String.h`, includes `"String.h"`, and guards `MODC_MODULE_String_H`. The C function stays `String`.
- **Bootstrap verify** — stage 5 writes `build/bootstrap-verify/<stem>.c` and `.h`, the same basenames as stage 1. A `*.regen.h` name would change the guard and the `#include`.
- **Type call** — `Ident(...)` on a declared type is `Ident::Ident(...)` when that function is in scope. Struct, union, enum, alias, method type, and `type Handle = opaque` all qualify. Prelude names such as `integer` stay non-callable. The keyword `opaque` is not a type name. C remains `Ident__Ident`. Another unit imports `Ident::Ident`. The lookup does not walk `EXTENDS`.
- **Tests:** `tests/test_struct_ctor.mc`, `tests/test_type_ctor.mc`, `tests/test3_struct_ctor.mc`, `tests/test3_opaque_ctor.mc`. Package samples live under `tests/tmodc/`.
- Language Report §3.1.1, §3.2, §8.3. EBNF `module-name = qualident`. Stem **0.26.12**.
- User promoted **0.26.12.212** after `make clean-all all test-all selfhost bootstrap promote` on gcc, clang, and tcc. Branch **`mod-c_0.26`**.

## Version 0.26.11.208
- **`HEADER` unit** — `header Name` then a declaration sequence and `END`. No parameter list and no return type. The source is `header Name`, not `header Name()`. `BEGIN` is an error: the unit body is rejected in the parser, and a procedure or function body is rejected in semantic analysis. `EXTERN`, `FORWARD`, and a body-less procedure stay prototypes.
- **No `.c` file** — `codegen_c` leaves the buffer empty. `generate_from_ast` writes a file only when `out_buffer.used > 0`. `-C` still writes the companion `.h` and, when the unit has an export, the `.mh`. The `.h` has no unit prototype. The `.mh` keeps `@module` and does not emit a unit-entry export, so an importer does not bind a callable entry.
- **`src/tmodc.mc`** is that unit. `src/tmodc.h` and `src/tmodc.mh` are generated. `node.c` / `node.h` stay hand-written C.
- **Bootstrap** — before each `-C`, the `.c` path is removed. Stage 5 treats both `.c` files absent as agreement. One side present is still an error. `make promote` copies a `.c` only when it exists, and removes a stale `src/*.c` when the verified output has none.
- **Tests:** `tests/test2_header.mc` (a `FORWARD` prototype), `tests/test3_header.mc` (a procedure body).
- Language Report §3.1. EBNF `header-unit`. Stem **0.26.11**.
- User promoted **0.26.11.208**. Branch **`mod-c_0.26`**.
- Docs this round: `CURRENT.md`, `changelog.md`, `README.md`, Language Report §3.1, `docs/syntax-ebnf.md`. Grok report later.

## Version 0.26.10.206
- **`@` binds tighter than `as`** — `@e as T` is `(@e) as T`. The operand of `@` is a postfix. `as` stays tighter than `&` and the arithmetic operators (`exp & 1 as cardinal` is `exp & (1 as cardinal)`). Other prefixes still wrap a cast (`-n as integer`, `^p as T`). `(@e) as T` stays legal. EBNF: `@` leaves `prefix-op`. Parser: `parse_unary` on `@` parses a postfix, then an optional `as`.
- **Same-line `FOR` temporary** — the end bound is `__for_end_l{line}_c{column}`. Nested `FOR`s on one line no longer share a name (`-Wshadow` on clang and tcc). Each `FOR` still has its own C block. Test `tests/test_for.mc`.
- **Kilo** — status-bar ternaries cast the pointer arm to `string` so it matches the string literal (`E.filename as string`, `E.syntax.filetype as string`).
- Language Report §6.3. EBNF updated. Stem stays **0.26.10**.
- User reported `make all` (compiler, string lib, examples) after the Kilo casts. Build **206**. Branch **`mod-c_0.26`**. Promoted **0.26.10.206**.
- Docs this round: `CURRENT.md`, `changelog.md`, `README.md`, Language Report §6.3, `docs/grok_report-20261012-1618.md`.

## Version 0.26.10.204
- **Named open-array alias formals** — `VAR` / `REF` of a named array alias (`type array_of_integer = integer[]`) decays like a written `integer[]`: C `integer *`, call passes the array, body indexes `arr[i]`. `codegen_param_array_view` reads one `resolved_type` step when that step is an array and not a pointer. The use type’s `is_array` flag stays clear, so a method owner stays the written name (`pTType` and `TType` stay distinct). Bare `arr: array_of_integer` is unchanged. No hidden length (that remains the **0.27** slice plan).
- **Tests:** `tests/test_var_ref.mc` (`IncrementAll` on the alias, `IncrementAllWritten` on `integer[]`). `tests/test2_var_ref.mc` stays an `-a` dump and still writes `@data`.
- Tests green on **gcc**, **clang**, and **tcc** through **make test-all** / **selfhost** / **bootstrap** / **promote**. Build **204**. Branch **`mod-c_0.26`**. Promoted **0.26.10.204**. Stem stays **0.26.10**.

## Version 0.26.10.203
- **21a-ternary** — `cond ? a : b` has the type of the then arm when both arms have one static type. `semantic_types_same` follows one `resolved_type` step, then `type_equals` (name, width, pointer, array, `const`). `integer`, `integer 32`, `cardinal`, and `real` stay distinct. Both arms known and different: semantic error. Either arm untyped: the conditional has no type. The condition is unchecked. Brace lists stay untyped. A `CONST` ternary is not folded.
- A string literal’s type is `string`. In `? :`, `string`, `^char`, and `const ^char` are three types. `as` gives that arm the target type. Recorded in Language Report §6.3 with the 12 October docs.
- **Tests:** `tests/test_infer.mc`, `tests/test3_infer.mc` (integer vs string), `tests/test3_ternary_width.mc` (`integer 32` vs an integer literal).
- Codegen was already `(cond ? a : b)`. Parser and EBNF unchanged for this item.
- Tests green on **gcc**, **clang**, and **tcc** through **make test-all** / **selfhost** / **bootstrap** / **promote**. Build **203**. Branch **`mod-c_0.26`**. Promoted **0.26.10.203**. Stem **0.26.10** (functionality).
- Docs this round: `CURRENT.md`, `changelog.md`, `README.md`, Language Report §6.3, `docs/grok_report-20261012-1618.md`.

## Version 0.26.9.201
- **Self-host: `codegen_c.c` → `codegen_c.mc`** — statement and full-program emitter (banner, imports, declarations, program or module body, hosted `main` wrapper, `if` / loops / `switch` / blocks / `return` / `break` / `continue` / `DEFER` unwind). `src/codegen_c.c`, `.h`, and `.mh` are generated by Mod-c 0.26.9. Expressions, types, parameters, and imports stay in `codegen_common.mc`. `src/codegen.mc` calls `codegen_c` for `TARGET_C`.
- **Port fix** — `codegen_c_block_has_reached_defer` used `for i := 0 to defer_count`. `to` includes the end, so a block with no `DEFER` (`defer_count` 0, null `defers`) read `defers[0]` and the compiler segfaulted on `return`, `break`, and `continue`. Bound is `to defer_count - 1`. The LIFO `downto` loop already matched the C `i > 0` loop. Empty module body comment is `/* Empty body */`.
- **Still hand-written C:** `src/node.c` / `src/node.h` (AST). `src/tmodc.h` stays the hand ABI header.
- Language Report / EBNF unchanged. No new language behavior. Version stem stays **0.26.9**.
- Tests green on **gcc**, **clang**, and **tcc** through **make test-all** / **selfhost** / **bootstrap** / **promote**. Build **201**. Branch **`mod-c_0.26`**. Promoted **0.26.9.201**.
- Docs this round: `CURRENT.md`, `changelog.md`, `README.md`, `docs/grok_report-20261010-1958.md`.

## Version 0.26.9.200
- **`^opaque` is a type-specifier** — `^opaque` and `POINTER TO opaque` are legal on formals, fields, `VAR` / `LET`, results, casts, and `sizeof`. C is `void *`. `const ^opaque` is `const void *`. `^opaque[N]` and `array[N] of ^opaque` are arrays of `void *`. An open-array parameter `array[] of ^opaque` decays to `void **`.
- **Bare `opaque` stays a TYPE RHS** — `var x: opaque`, `procedure f(p: opaque)`, and `array[N] of opaque` are errors (`bare opaque is only legal on a TYPE right-hand side`).
- **Named aliases unchanged (v1)** — `type Handle = opaque` and `type address = ^opaque` still emit `typedef void *Name`. `const` on that typedef is still dropped. A named alias is distinct from a written `^opaque`.
- **Codegen** — `emit_type_leaf_name` prints `void` for an unnamed opaque type; callers add `*` when `is_pointer`. Parameters, fields, and variables already used that `void *` arm in `emit_type_specifier`. Function results go through `emit_return_type`.
- **`.mh`** — the writer already spelled `^opaque`. `semantic_mh_make_type` now builds an unnamed pointer-to-opaque when the type-spec name is `opaque` and the pointer flag is set. A bare `opaque` type-spec is fatal. No reader or writer change.
- **`sizeof(^opaque)`** is legal. A nameless non-opaque type is still rejected.
- **Tests:** `tests/test_opaque_ptr.mc`, `tests/test2_opaque_import.mc`, `tests/fixtures/opqview.mh`, `tests/test3_opaque_param.mc`, `tests/test3_opaque_array.mc`. `tests/test3_opaque_parse.mc` (`var z: opaque`) still fails as required. `tests/test_opaque.mc` (named aliases) unchanged.
- Tests green on **gcc**, **clang**, and **tcc**. Build **200**. Branch **`mod-c_0.26`**. Version stem stays **0.26.9**. Promoted **0.26.9.200**.
- Docs this round: `CURRENT.md`, `changelog.md`, `README.md`, Language Report §5.1 / §5.2 / §5.3 / §8.1 / §11, `docs/syntax-ebnf.md`, `docs/grok_report-20261006.md`.

## Version 0.26.9.199
- **Self-host: `codegen_common.c` → `codegen_common.mc`** — shared emitter (C prelude, types, parameters, struct / union / enum / method, expressions, `sizeof`, `countof`, `inc` / `dec`, imports). `src/codegen_common.c`, `.h`, and `.mh` are generated by Mod-c 0.26.9. `emit_array_type`, `emit_type_specifier`, and `codegen_common_expr` are `RECURSIVE`. File-local helpers stay unexported.
- **`emit_param_list`** — C `Node **` is `params: ^pNode` after unit-local `type pNode = ^Node`. `^Node[]` compiles in the `.mc` and is written as `?` in the `.mh` (writer spells `[const] [^] Name` only). Workaround stands until array type-specs round-trip. Spelled in **0.27.1.217**. See `CURRENT.md` future plan.
- **Still hand-written C:** `src/codegen_c.c` (full-program statements); `src/node.c` / `src/node.h` (AST). `src/tmodc.h` stays the hand ABI header.
- Language Report / EBNF unchanged. Version stem stays **0.26.9**.
- Tests green on **gcc**, **clang**, and **tcc**. Build **199**. Branch **`mod-c_0.26`**. Promoted **0.26.9.199**.
- Docs this round: `CURRENT.md`, `changelog.md`.

## Version 0.26.9.198
- **`COUNTOF` replaces interim `LEN`** — keyword `COUNTOF` (case-insensitive). `len` is an identifier again. `TOK_KEYWORD_LEN` and `NODE_LEN` renamed in place (`TOK_KEYWORD_COUNTOF`, `NODE_COUNTOF`).
- **Operand** — type or designator. Outermost bound of a complete fixed array (`is_array`, not a pointer, `array_size > 0`). One `resolved_type` chase, so `type Buf = array[4] of integer` works. Nested arrays report the outer bound (`countof` of `array[7] of array[3] of integer` is 7).
- **Result** — type `integer`. Known bounds fold (`sizeof_expr.folded` / `count`), so `array[countof(a)]` is a constant bound. C emit `((integer)N)`. An unfolded designator falls back to `((integer)(sizeof(n) / sizeof((n)[0])))`.
- **Rejected** — pointers, scalars, `string`, and open arrays. `array_size == 0` is both an open array and `array[0]`. Error: `semantic_countof_value: operand must be a complete array`. Not string length. No VLAs.
- **Tests:** `tests/test_countof.mc`, `tests/test3_countof.mc` (`countof(integer)`), `tests/test3_countof_ptr.mc`. Removed `tests/test_len.mc` and `tests/test3_len.mc`.
- **Kilo** — highlighter keyword `countof|`. Locals that call `ERow::` methods are written `^ERow`. `type pERow = ^ERow` remains a different method owner (Language Report §8.3, recorded 2 October 2026 for the 0.26.8.196 rule).
- Compiler tests pass. Build **198**. Branch **`mod-c_0.26`**. Version **0.26.9**.
- Docs this round: `CURRENT.md`, `changelog.md`, `README.md`, Language Report §9.1 / §10.2, `docs/syntax-ebnf.md` (already updated), `docs/grok_report-20261002.md`.

## Version 0.26.8.196
- **Named type is the method owner** — instance iff the first formal’s **written** type name is the owner and that spelling is not `^Owner`. `type sds = ^char` then `sds::free(s: sds)` is instance (`x.free()`); `s: ^sds` is not (v1). Do not chase `resolved_type` / `is_pointer` after alias expansion. Tests: `test_method_named_ptr`, `test3_method_named_ptr`.
- **C-index of written `^T`** — `tokens: ^sds` then `tokens[0]` has type `sds` (keep the name; do not chase `sds → ^char` first). `x: sds` then `x[0]` is still `char` (index the buffer). `p[0].get()` in `test_method_named_ptr`. SDS: `tokens[0].length()`.
- **Unreachable after `RETURN` / `BREAK` / `CONTINUE`** is a **warning** (was a fatal parse error since 0.24.3). Dead statements are still dropped from the AST. Lets a C preprocessor line follow `return` (TSDSLib `#endif` after `return 0` in `sdsTest`).
- **TSDSLib 2.0** — TMod-c port of [antirez/sds](https://github.com/antirez/sds) 2.0 in `examples/sds/Tsds.mc`. Type-bound wrappers; `var s: sds` on grow; `sds::free` nils the handle. BSD notices kept; not an official SDS/Redis release.
- **Kilo `ABuffer`** — grow-by-doubling from a 1024-byte first allocation (`capacity`); fewer `realloc`s on refresh.
- **Public source drop** — [TMod-c-release](https://github.com/mscottreynolds/TMod-c-release) is the `make tar` tree (not the development history).
- Tests green. **make test-all** / **selfhost** / **bootstrap** / **promote** green on **gcc**, **clang**, and **tcc**. Build **196**. Branch **`mod-c_0.26`**. Promoted **0.26.8.196**.
- Docs this round: `CURRENT.md`, `changelog.md`, `README.md`, Language Report §6.2 / §7.1 / §8.3, `docs/syntax-ebnf.md`, `docs/grok_report-20260930.md`.

## Version 0.26.8.194
- **`.mh` alias RHS** — optional type-spec after `complete`/`opaque` on alias TYPE: `export type integer complete integer 64`, `export type string complete const ^char`. Writer `mh_append_type_spec`; reader `mh_parse_alias_rhs`; import `symbol_type`. Old lines without a tail stay valid. Regenerated committed `.mh` files — **0.26.8** stem.
- **In-tree packs** — `tests/fixtures/lp64` (64/64/64) and `ilp32` (32/32/32). Lean `.h`; `-M` only. Stand-in for `tmodc.lp64` / `tmodc.ilp32` until item **15**.
- **`LEN(designator)`** — type `integer`; C `((integer)(sizeof(n) / sizeof((n)[0])))`. Not a type operand. Interim until language-level array / string length. Tests `test_len` / `test3_len`.
- **#11 build-time defaults deferred** — unbound units stay `cint` (`int` / `unsigned int` / `float` / `const char *`).
- Tests green. **make test-all** / **selfhost** / **bootstrap** / **promote** green on **gcc**, **clang**, and **tcc**. Build **194**. Branch **`mod-c_0.26`**. Promoted **0.26.8.194**.
- Docs this round: `CURRENT.md`, `changelog.md`, `README.md`, Language Report §3.2 / §5.5 / §10.1 / §10.2, `docs/syntax-ebnf.md`, `docs/grok_report-20260922.md`.

## Version 0.26.7.192
- **Several `.mc` inputs** — leftover non-options are input files (`tmodc *.mc -C` and `tmodc -C *.mc`). Each unit is a fresh arena / parser / source buffer (`process_one_unit` in `src/modc.mc`). Nothing shared.
- **Several inputs:** bare `-C` / `-H` / `-M` (auto names from PROGRAM/MODULE) and optional `-d`. Explicit `-C file.c` / `-H` / `-M` / `-b` is an error. `-C`/`-H`/`-M` never consume a following `.mc`. Cap 512 (`MAX_MC_INPUTS`).
- **Fail-fast** — `error_at` still `exit(1)`; generate error or missing file stops the batch (missing file returns 1).
- **Loop** — `while i < mc_input_count` (not `FOR … TO count - 1`) so gcc `-Wstrict-overflow` is quiet.
- **Not this slice:** `--deps` / `--print-imports`; compiling the import graph; item **15**. Language Report / EBNF unchanged.
- Promoted **0.26.7.192**. Branch **`mod-c_0.26`**. Build **192**.
- Docs this round: `CURRENT.md`, `changelog.md`, `README.md`, `AGENTS.md` (Key Commands), `docs/grok_report-20260921.md`.

## Examples — Kilo tutorial (19 September 2026)

- **Done** — full [snaptoken Kilo](https://viewsourcecode.org/snaptoken/kilo/index.html) port in `examples/kilo/kilo.mc` (started 7 September 2026; author M. Scott Reynolds). Not a compiler version bump.
- TYPE-bound `EditorConfig::`, `ERow::`, and `ABuffer::`. `E.row[at].updateRow()` (C-index `p[i]` on `^ERow`, **0.26.7.191**). **0.26.8.196:** `ABuffer` grow-by-doubling from 1024 (`capacity`).
- Uses `DEFINE`, `...` + `stdarg.h` FFI, `DEFER`, `RECURSIVE`, `extern type Termios = struct termios`. Extra HLDB entry for TMod-c (`.mc` / `.mh`).
- Build: `examples/kilo/` — `make kilo` (`TMODC=../../bin/tmodc`).
- Docs this round: `CURRENT.md`, `changelog.md`, `README.md`, `docs/grok_report-20260919.md`.

## Version 0.26.7.191
- **C-index `p[i]` on `^T`** — if `p` is `^T` (or a named alias) and `T` is not an array, `p[i]` has type `T` (C `*(p + i)`). `semantic_type_of_designator` copy-shells and clears `is_pointer` after the array-element branch. Same strip as `p^`.
- **Not a peel** — do not set `array_index.auto_deref`. Pointer-to-array (`^array[N] of T` / `^Vector3`) still yields the array element and C `(*(p))[i]` (**0.26.5.178**). `^char[]` `argv[i]` unchanged.
- **Methods / fields** — `p[i].m()` is an ordinary `T` receiver (`REF` auto-`&` → `Type__m(&p[i])`). `Type::m(p[i])` and `(@p[i]).m()` work. Unknown fields on `p[i]` are checked.
- **Kilo** — `E.row[at].updateRow()`; `ERow::` and `Editor::` type-bound procedures (`E.open` / `E.refreshScreen` / `E.processKeypress`).
- **Tests:** `tests/test_ptr_index.mc`; `tests/test3_ptr_index.mc` (`p[0].no_such_field`).
- **Not this slice:** first formal `^Owner` as instance; turning `realloc` buffers into real `array[N]` types.
- Tests green. **make test-all** / **selfhost** / **bootstrap** / **promote** green on **gcc**, **clang**, and **tcc**. Build **191**. Branch **`mod-c_0.26`**. Promoted **0.26.7.191**.
- Docs this round: `CURRENT.md`, `changelog.md`, `README.md`, Language Report §5.3 / §6.2 / §8.3, `docs/syntax-ebnf.md` (designator comment), `docs/grok_report-20260918.md`.

## Version 0.26.7.190
- **`...` last-formal pass-through** — at least one named formal, then `, ...` last. Flag `NODE_PARAM_LIST.has_ellipsis` (not a dummy param). Emit `, ...` in generated C. Extra call actuals already parsed; without the C ellipsis, gcc errors on too many arguments.
- **No language stdarg** — TMod-c does not type extra actuals and has no `va_list` / `va_arg`. Consume extras via FFI: `import va_list, va_start, va_end from "stdarg.h"` plus `vprintf` / `vsnprintf`.
- **PROGRAM / MODULE** — `...` rejected on unit parameter lists.
- **`.mh`** — signatures may end `(string, ...)`; `MhFormal.is_ellipsis`; import rebuild sets `has_ellipsis` and skips a `NODE_PARAM` for that slot.
- **Kilo** — `define CTRL_KEY(k) ((k) & 0x1f)`; `editorSetStatusMessage(fmt: string, ...)` with `vsnprintf`; `type puchar = ^uchar` for C `unsigned char *`.
- **Docs** — Language Report §8.2 (`...`) and §5.3 (C specifier order: `^unsigned char`, not `unsigned ^char`). EBNF `formal-parameters`.
- **Tests:** `tests/test_ellipsis.mc`; `tests/test3_ellipsis.mc` (bare `...`); `tests/test3_ellipsis_tail.mc` (`...` not last).
- **Not this slice:** stdarg builtins; printf format checking; `TYPEOF`; vendoring single-file C libs.
- Promoted **0.26.7.190** (minor bump: language-surface C ABI). Branch **`mod-c_0.26`**.
- Docs this round: `CURRENT.md`, `changelog.md`, `README.md`, Language Report §5.3 / §8.2, `docs/syntax-ebnf.md`, `docs/parameter-passing.md`, `docs/grok_report-20260917-ellipsis.md`.

## Version 0.26.5.188
- **`DEFINE` declaration** — `[EXPORT] DEFINE identifier RestOfLine`. Top-level only. Rest of line is C (including `\` continuations); the compiler does not parse object-like vs function-like. Emit `#define ` + identifier + rest. Bind the name like an untyped `IMPORT` (`SYM_KIND_IMPORT`) so `case CTRL_KEY('q'):` is a legal TMod-c name (C ICE after preprocess).
- **`EXPORT`** — also the generated `.h` and `export define Name complete` in the `.mh` (`MH_KIND_DEFINE`). Importer `FROM "unit.mh"` already `#include`s the paired `.h` (no self-include of `"thisunit.h"`).
- **Unchanged:** `#define` / `#if` pass-through stays unbound. `CONST` stays `static const` (item 19 demoted). Feature-test macros (`_GNU_SOURCE`) stay Makefile `-D`.
- **`TLexer::capture_line_from`** — rewind to the identifier and slurp through newline with `\` continuations. `p.lexer` is a legal `ref` actual (no `@` required).
- **Tests:** `tests/test_define.mc` (object-like, function-like, continuation, `export define`, `switch` `case`); `tests/test3_define.mc` (`define` without identifier).
- Tests green. **make clean tmodc test-all selfhost bootstrap promote** green on **gcc**, **clang**, and **tcc**. Build **188**. Branch **`mod-c_0.26`**. Promoted **0.26.5.188**.
- Docs this round: `CURRENT.md`, `changelog.md`, Language Report §3.2 / §4.1 / §4.2 / §11, `docs/syntax-ebnf.md`, `docs/grok_report-20260914-define.md`.

## Version 0.26.5.187
- **`DEFER` only if executed (§7.3)** — a deferred statement runs only if control passed that `DEFER` (C2y / Language Report). Codegen no longer inserts the action on `RETURN` / `BREAK` / `CONTINUE` that appear *before* the `DEFER` in the same `BEGIN`/`END`. Nested `if … then return end` then later `defer free(buf)` (kilo `editorSave`) does not `free` on the early return. Fall-through of the block still runs every defer that was reached, LIFO.
- **`CodegenContext.stmt_index`** — cutoff in `block.stmts` while emitting that block; unwind walkers (`codegen_c_emit_defers_to_func` / `_to_loop`) emit only defers with index `< stmt_index`. Unwind comments are printed only when at least one defer qualifies (no empty `/* DEFER cleanup (unwinding to function) */`).
- **Tests:** `tests/test_defer.mc` — return before defer; return after defer; first defer runs and second skipped; `continue` before defer in a `FOR` body.
- Tests green. **make clean tmodc test-all selfhost bootstrap promote** green on **gcc**, **clang**, and **tcc**. Build **187**. Branch **`mod-c_0.26`**. Promoted **0.26.5.187**.
- Docs this round: `changelog.md` only. Language Report §7.3 and `CURRENT.md` later.

## Version 0.26.5.186
- **`extern type Name = struct [tag]`** — C struct-tag alias without a shim header. `extern type FILE` still emits nothing. `extern type termios = struct` → `typedef struct termios termios;`. `extern type Foo = struct bar` → `typedef struct bar Foo;`. Not `opaque`, not `FORWARD`. Tests: `tests/test_extern_struct.mc`, `tests/fixtures/ctag.h`. Example: `examples/kilo/kilo.mc`.
- **Char escapes** — `'\x1b'` (`\x` + two hex digits, EBNF); octal `\` + 1..3 digits. `scan_char_escape` in `Lexer.mc`. Test: `tests/test_char_esc.mc`.
- **`parse_primary` no silent `nil`** — unexpected token is `error_at` + exit. `'&' is bitwise AND; use '@' for address-of`. Fixes kilo core dump on C-style `&ws`. Unary `&` is not `@`.
- **Array-literal trailing comma** — `{ a, b, }` no longer needs `parse_expr` to return `nil` (`Lexer.mc` keyword table). `parse_array_literal` breaks on `}` after a comma.
- Builds **184–185** were intermediate promotes of this arc.
- Tests green. **make clean tmodc test-all selfhost bootstrap promote** green on **gcc**, **clang**, and **tcc**. Build **186**. Branch **`mod-c_0.26`**. Promoted **0.26.5.186**.
- Docs: `CURRENT.md`, `changelog.md`, `README.md`, Language Report §2.3 / §3.2 / §6.2, `docs/syntax-ebnf.md`, `docs/grok_report-20260908-ffi-parse.md`.

## Version 0.26.5.183
- **Drop C `const` on LET (27b)** — `NODE_LET_DECL` is an ordinary C local (`codegen_c.c`, `codegen_header.mc`). Declaration `CONST` still emits `const` (item **19**). Type-qualifier `const` unchanged.
- **`@` of `LET` / declaration `CONST` illegal** — `semantic_forbid_at_immutable`. Closes `let n; pc := @n; pc^ :=` without freezing `let p: Point` then `p.x :=`. Read-only `@n` as `const ^T` deferred.
- **Static text:** unbound **`string`** is **`const ^char`** (`typedef const char* string`). Use `let s: string = "…"` (or explicit `const ^char`) so gcc does not see a discarded const after LET is no longer C `const`.
- **Tests:** `tests/test_let_field.mc`; `tests/test3_let_addr.mc`; `tests/test3_let_addr_var.mc`.
- **Still deferred:** item **19** `CONST` codegen; `@n` as `const ^T`.
- Tests green. **make clean tmodc test-all selfhost bootstrap promote** green on **gcc**, **clang**, and **tcc**. Build **183**. Branch **`mod-c_0.26`**. Promoted **0.26.5.183**.
- Docs: `CURRENT.md`, `changelog.md`, `README.md`, Language Report §4.2 / §6.2 / §10.1, `docs/parameter-passing.md`, `docs/grok_report-20260907-let-const-addr.md`.

## Version 0.26.5.181
- **`LET` write-forbid Done (§4.2)** — TMod-c owns rebind of `LET` names. Bare `n :=` / `INC(n)` / `DEC(n)` on a `LET` is a semantic error (statements and `INC`/`DEC` as expressions). Through-writes (`p.x`, `pc^`, `a[i]`) stay legal (same **body** rule as `REF` / bare formals).
- **Three states locked:** `VAR` = rebind + through; `LET` / `REF` / bare = no rebind, through OK; `CONST` formals = deep freeze. Declaration `CONST` stays compile-time, block-head with `VAR` — not mid-block like `LET`.
- **Not pointer-to-const:** `let pc: ^T` may mutate a `VAR` object. C still prefixes `const` on LET locals (wrong for `^T`; **27b** drops it).
- **Tests:** `tests/test3_let_assign.mc`, `tests/test3_let_inc.mc`, `tests/test3_let_inc_expr.mc`; positive `test_let_rebind`. Parked `tests/test3_let_field.mc.keep` until 27b (`-a` OK; gcc `const` member assign still fails).
- **Still deferred:** drop C `const` on `NODE_LET_DECL` (**27b**); item **19** `CONST` codegen.
- Tests green. **make clean tmodc test-all selfhost bootstrap promote** green on **gcc**, **clang**, and **tcc**. Build **181**. Branch **`mod-c_0.26`**. Promoted **0.26.5.181**.
- Docs: `CURRENT.md`, `changelog.md`, `README.md`, Language Report §4.2 / §8.2, `docs/parameter-passing.md`, `docs/grok_report-20260907-let-write-forbid.md`.

## Version 0.26.5.180
- **Parent-chain instance methods (§5.4.0 / §8.3)** — `c.m()` / `p.m()` walk `EXTENDS` and bind `Parent::m` when the receiver is `Child` / `^Child` / further descendant. First instance hit wins (Child shadows Parent). A static `Type__name` at that level is an error; the walk does not skip it.
- **`call.base_depth`** — `.base` hops after peel (0 = method on the receiver type). Receiver upcast uses this flag, **not** `maybe_upcast` on `receiver_expr` (would double `.base`). Argument `maybe_upcast` unchanged (`Parent::show(c)` by value).
- **C** — callee `Parent__show`; value `c.base` × N; pointer `(*pc).base` × N; `REF` `&((*pc).base)` (`.` binds tighter than `&`). No `->`.
- **`Type::m(p)`** — peel if the pointee **is** the owner **or an EXTENDS descendant** (`Parent::show(pc)` when `pc` is `^Child`). Still skip `@`. Qualified `Child::show` does **not** walk.
- **Tests:** `tests/test_extends.mc` (`c.show()` / `g.show()` / `pc.show()` / `Parent::show(pc)` / `pc.bump` / `Child::ownY` on Child and Grand).
- **Still deferred:** first formal `^Owner` as instance.
- Tests green. **make clean tmodc test-all selfhost bootstrap promote** green on **gcc**, **clang**, and **tcc**. Build **180**. Branch **`mod-c_0.26`**. Promoted **0.26.5.180**.
- Docs: `CURRENT.md`, `changelog.md`, `README.md`, Language Report §5.4.0 / §8.3, `docs/grok_report-20260904-parent-chain-methods.md`.

## Version 0.26.5.179
- **`Type::m(p)` peel (§8.3)** — qualified instance call peels the **first** actual when it is `^Owner` (same C as `p.m()`). `Point::print(pp)` → `Point__print((*pp))`; `REF` `Point::scale(pp, n)` → `Point__scale(&(*pp), n)`.
- **Do not peel `@`:** `TLexer::next(@p.lexer)` stays `&(p.lexer)`. `(*&x)` was passing a struct by value (broke selfhost `TParser::advance`).
- **Do not peel `pp^`:** actual is already `Point` (one caret wrap).
- **Placement:** after args are resolved; only when `receiver_expr == nil` (must not clear `pp.getX()`’s flag; `argc` is 0 on that form). Field call-through still clears `auto_deref`.
- **Tests:** `tests/test_smoke.mc` (`Point::print(pp)` / `Point::scale(pp, 3)` / `Point::getX(pp)`). Selfhost `TLexer::next(@p.lexer)`.
- **Still deferred then (closed 0.26.5.180):** parent-chain method lookup. **Still deferred:** first formal `^Owner` as instance.
- Tests green. **make test-all** / **selfhost** / **bootstrap** / **promote** green on **gcc**, **clang**, and **tcc**. Build **179**. Branch **`mod-c_0.26`**. Promoted **0.26.5.179**.
- Docs: `CURRENT.md`, `changelog.md`, `README.md`, Language Report §8.3, `docs/grok_report-20260904-type-m-peel.md`.

## Version 0.26.5.178
- **Oberon `p[i]` peel and instance method on `^T` (§5.3 / §8.3)** — remaining auto-deref after field `.` (176). One implied peel per `[]` or per instance `.method`. AST flags only; no inserted caret. Explicit `p^[i]` / `p^.method` unchanged.
- **`p[i]`** — peel iff pointer-to-array (`^array[N] of T` or `^Name` where `Name` is an array typedef). Do **not** peel `^char[]` `argv[i]` (array-of-`^char`). C `(*(p))[i]`.
- **Anonymous `^array[N] of T`** — `emit_type_specifier` emits `T (*name)[N]` (no longer `T name[N]` / param decay `T *name`). Named `^Vector3` was already `Vector3 *p`.
- **Explicit `p^[i]`** — postfix `^` emits `(*(expr))` so C `[]` does not bind tighter than unary `*` (`*p[i]` was `*(p[i])`).
- **`p.method` on `^T`** — `call.auto_deref`; owner name after the pointer test. First formal still owner **value** (`self: Point` / `ref self: Point`), not `^Point`. C by-value `Type__m((*p))`; `REF`/`VAR` auto-`&` outside the peel (`Type__scale(&(*p), n)`). `Type::m(p)` closed in **179**. No `->`.
- **Tests:** `tests/test_array.mc` (`pv[i]` / `pv^[i]` / `pa[i]` / `argv[0]`); `tests/test_smoke.mc` (`pp.getX()` / `pp.print()` / `pp.scale(2)` / `Point::print(pp^)`).
- **Still deferred then (closed 0.26.5.179):** auto-peel of `Type::m(p)`. **Still deferred then (closed 0.26.5.180):** parent-chain method lookup. **Still deferred:** first formal `^Owner` as instance.
- Tests green. **make test-all** / **selfhost** / **bootstrap** green on **gcc**, **clang**, and **tcc**. Build **178**. Branch **`mod-c_0.26`**. Promoted **0.26.5.178**.
- Docs: `CURRENT.md`, `changelog.md`, `README.md`, Language Report §5.3 / §5.4.0 / §6.2 / §8.3, `docs/grok_report-20260904-ptr-index-method.md`.

## Version 0.26.5.177
- Light refactoring. Include examples/Shapes.mc, an example demonstrating EXTENDS and auto-deref.

## Version 0.26.5.176
- **Oberon `p.x` auto-deref (§5.3)** — one implied peel per `.` when the left side is a pointer (`^T` or alias such as `pNode = ^Node`). Same meaning as `p^.x`. AST stays `NODE_FIELD_ACCESS`; no inserted caret node. Explicit `p^.x` unchanged.
- **Semantic** — `field_access.auto_deref` if the use type or its `resolved_type` is a pointer (do not chase alias first; that would drop `^Child` to named `Child`). Field lookup / `base_depth` already saw `^Child` by name.
- **Codegen** — `(*(p)).field`, then `.base` × N. No `->`. `REF`/`VAR` formals unchanged (`emit_let_ident` already loads `(*formal)`).
- **Tests:** `tests/test_extends.mc` — `c5.x` / `c5.y`, `pp.x`, `pg.z` / `pg.x`, `p.x` in `takeParentPtr` beside `p^.x`. `tests/test_pointer_var.mc` — `root.value` / `p.next.value` beside `^.` forms.
- **Still deferred then (closed 0.26.5.178):** `p[i]` peel for pointer-to-array (do **not** peel `^char[]` `argv[i]`); instance method on `^T`.
- Tests green. **make test-all** / **selfhost** / **bootstrap** green on **gcc**, **clang**, and **tcc**. Build **176**. Branch **`mod-c_0.26`**. Promoted **0.26.5.176**.
- Docs: `CURRENT.md`, `changelog.md`, `README.md`, Language Report §5.3 / §5.4.0 / §6.2, `docs/grok_report-20260903-auto-deref.md`.

## Version 0.26.5.175
- **EXTENDS polish (optional #4)** — three slices; Oberon `p.x` auto-deref **not** in this build.
- **`p^.field` parent fields** — `semantic_type_of_designator` peels postfix `^` and `AS` so `c5^.x` gets `base_depth` (C `(*c5).base.x`). Child fields `c5^.y` were already fine.
- **Aggregate `as` → `.base`** — `g as Parent` records `upcast_depth` from inner vs target; codegen skips `(Parent)g` (invalid C for structs) and emits `((g).base × N)`.
- **Pointer / `REF` upcast** — `semantic_extends_upcast_depth` walks when **both** sides are pointers or **both** are values (mixed still 0). `Node.upcast_ptr`: value `((expr).base × N)` so `REF` actuals are `&((c).base)`; pointer `&((*(pc)).base × N)`.
- **Tests:** `tests/test_extends.mc` — `c5^.x`, `g as Parent` / `g as Child`, `^Parent` init from `^Grand`, `takeParentPtr` / `takeParentRef`.
- **Still deferred then:** Oberon `p.x` / `p[i]` auto-deref (§5.3); instance method on pointer receiver. *(Field `.` closed in 0.26.5.176.)*
- Tests green. Build **175**. Branch **`mod-c_0.26`**.
- Docs: `CURRENT.md`, `changelog.md`, `README.md`, Language Report §5.4.0 / §6.2, `docs/grok_report-20260902-extends-polish.md`.

## Version 0.26.5.174
- **#11 import as the one unit bind** — named `.mh` import of `integer` / `cardinal` / `real` / `string` refines the prelude (once per unit). Foreign `.h` and include-only do not. `AS` alias is not the portable bind.
- Codegen skips the default `typedef` when that name is a listed `.mh` import item; the pack `.h` is the C ABI. Qualident is the bind name unless `AS` is present.
- **`.mh` width spelling** — type-spec tails `integer N` / `cardinal N` / `real N` on fields, formals, and results. Reader stores `type_width` / `result_width`; semantic copies onto imported `TType`. Old lines without a tail stay legal.
- Width token: decimal, no leading zeros, at most two digits (closed *N*; avoids `-Wstrict-overflow` on `n * 10`).
- **Tests:** `test_import_rebind` + `fixtures/lp64`; `test3_import_rebind_second` / `test3_import_then_rebind`; `test2_export_width` / `test2_import_width`; `test_import_width` + `fixtures/wpoint`; `test3_import_width`.
- **Still deferred (#11):** arch packs; build-time defaults; `.mh` alias RHS (`export type integer complete integer 64`).
- Tests green. Build **174**. Branch **`mod-c_0.26`**.
- **31 August 2026 — one Makefile:** `CC ?= gcc`; `make CC=clang` / `make CC=tcc` (family from the `CC` string). Per-family `CFLAGS` / `DEBUG_FLAGS` (no `-lasan`; tcc has no ASan). `make clean` when switching `CC`. `Makefile.clang` and `Makefile.tcc` moved to `archive/`. `make tar` ships only `Makefile`. **make test-all** green on gcc, clang, and tcc.
- Docs: `CURRENT.md`, `changelog.md`, `README.md`, `AGENTS.md`, Language Report §3.2 / §5.5 / §10.1, `docs/syntax-ebnf.md`, `docs/grok_report-20260828-import-bind.md`. Doc filenames: `language-report.md`, `syntax-ebnf.md` (hyphens).

## Version 0.26.5.173
- **Width forms** — `integer N` / `cardinal N` / `real N` (exact C11). Closed *N:* 8/16/32/64; `real` 32/64. Decimal *N* only. `TType.width`; C `intN_t` / `uintN_t` / `float` / `double`.
- `type integer = integer 64` is the Phase A unit bind with a width RHS. Width forms are not rebindable names.
- **Generated `.h` owns the C prelude** — stdint/stdbool/assert, `nil`/`NIL`, `byte`, portable four unless this unit bound the name. Unexported portable `TYPE` binds still appear in the `.h`.
- Generated `.c` `#include "UnitName.h"`; no second prelude. **`-C` writes a companion `.h`**. Header always emits the unit prototype.
- **PROGRAM/MODULE name must match the output stem** (`#include "Name.h"`).
- **Tests:** `test_width`, `test_width_rebind`, `test3_width`, `test3_width_real`.
- **Still deferred (#11 at 173):** import as the one unit bind; arch packs; `.mh` width spelling on fields/formals. *(Import-bind and `.mh` widths closed in 0.26.5.174.)*
- **make test-all**, **promote** green on **gcc**, **clang**, and **tcc**. Promoted **0.26.5.173**.
- Branch **`mod-c_0.26`**; docs: `CURRENT.md`, `changelog.md`, `README.md`, Language Report §5.5 / §10.1 / §11, `docs/syntax-ebnf.md`, `docs/grok_report-20260827-1548.md`

## Version 0.26.4.172
- **Method-type `.mh` RHS** — `export type TFn complete function (integer) : integer` (and `procedure`). Always `(…)` on the type line.
- Reader: `is_func_type` + signature parse after `complete` when the type is not `struct`/`union`.
- Semantic: synthetic `NODE_METHOD_TYPE` on import (`type_decl.method_type := mt`). Cross-module `obj.field(...)` call-through; import the method type **and** the struct.
- Policy A: known function result as a statement still requires `(f())`.
- **Tests:** `test2_export_fn_type` / `test2_import_fn_type` / `test3_import_fn_type`; `test_import_fn_type` + `fixtures/fnbox`. Field lists from **0.26.3.170**.
- **make test-all**, **promote** green on **gcc**, **clang**, and **tcc**. Promoted **0.26.4.172**.
- Branch **`mod-c_0.26`**; docs: `CURRENT.md`, `changelog.md`, `README.md`, Language Report §2.2 / §3.2 / §8.3, `docs/grok_report-20260826-2130.md`

## Version 0.26.3.170
- **`.mh` field lists** — `export type Name complete struct (f: T { , … })`; `union`; optional `extends Parent`. `opaque` unchanged for `EXTERN TYPE` and `type T = opaque`.
- Writer: `mh_type_opaque` no longer treats a struct body as opaque; field tail on `DynBuf` (same one-line `@format 1` as 6a signatures).
- Reader: whole-file load (parse in place); `MhField` on `MhExport`; bare `complete` / `opaque` still legal.
- Semantic: synthetic `NODE_TYPE_DECL` + `struct_body` on import; unknown field is an error. `EXTENDS` parent fields require the parent type imported.
- **Identifiers ≤ 255** — lexer and `.mh` reader; `test3_ident_long.mc`.
- **Tests:** `test2_export_struct` / `test2_import_struct` / `test3_import_struct_field`; union and EXTENDS import pair; `test_import_struct` + `fixtures/tpoint`. Export `.mh` still produced with `-M`.
- **Still deferred (closed in 0.26.4):** method-type RHS / cross-module field call-through.
- **make test-all** green. Branch **`mod-c_0.26`**.

## Version 0.26.3.168
- **Parser self-host closed** — `parser.c` replaced by `parser_common.mc` + `parser_main.mc`.
- Shared helpers in `parser_common` (`TParser` / `pParser`, token/EOS/`error_at` family). Dual exports: `advance(p: pParser)` (declaration / expression / statement) and `TParser::advance(ref p: TParser)` (`parser_main` only).
- `parser_main` is the recursive-descent driver. `modc` includes `parser_common.h` + `parser_main.h`.
- **Cyclic `.mh` imports noted** (parser_main ↔ declaration / expression / statement). Do not design until after Makefile subdirectory compilation (item 15). Interim: extract a common module.
- **make test-all**, **selfhost**, **bootstrap**, **promote** green on **gcc**, **clang**, and **tcc**. Promoted **0.26.3.168**.
- Branch **`mod-c_0.26`**; docs: `CURRENT.md`, `changelog.md`, `README.md`, Language Report §3.2, `docs/grok_report-20260824-parser-split.md`

## Version 0.26.3.167
- Conversion from parser.c to parser_main.mc complete and integrated.

## Version 0.26.2.164
- Renamed struct Parser to TParser

## Version 0.26.1.161
- Extract advance, check, match, error_at, consume, checkEOS, matchEOS, check_comment, match_comment,
  check_assignment, skip_empty_statements, skip_layout_breaks, isEOF 
  from parser.c to parser_common.mc. 
- Update declaration.mc, statement.mc, expression.mc accordingly.

## Version 0.26.1.159
- REQUIRE/ENSURE statements now go through semantic_resolve_expr(...) so REF/VAR parameters are processed.

## Version 0.26.1.158
- **Unknown type names closed (breaking)** — unbound single-word type is an error (`semantic_resolve_type_inner`).
- Still legal: prelude builtins; `IMPORT` / `EXTERN TYPE`; `.mh` opaques; multi-word C (`long long`, `unsigned int`). Bare `unsigned` is not a type.
- **Automatic `<stddef.h>` dropped** — prelude is `<stdint.h>` / `<stdbool.h>` / `<assert.h>`; `#define nil ((void *)0)` / `#define NIL nil`. Import `size_t` (and `FILE`, `void`, …) when used.
- **Tests:** `test3_undef_type.mc`; type import sweep on `src/*.mc`, tests, examples.
- **make test-all**, **selfhost**, **bootstrap**, **promote** green on **gcc**, **clang**, and **tcc**. Promoted.
- Branch **`mod-c_0.26`**; docs: `CURRENT.md`, `changelog.md`, `README.md`, Language Report §3.2 / §11

## Version 0.26.0.156
- **Free-call soft-miss closed (breaking)** — unresolved free `name(...)` and `Type::name(...)` are errors (`semantic_resolve_call`).
- Still legal: same-unit `PROC`/`FUNC`; named `IMPORT` / `EXTERN`; 7a module-entry bind; method-typed values; field call-through.
- Include-only `IMPORT FROM` binds no names. Quoted `FROM "hdr.h"` does not parse the header.
- **C preprocessor** is copied to generated C only; `#define` does not bind TMod-c names. Macros used from `.mc` belong in a real `.h` plus `IMPORT`.
- **Not this bump:** unknown type names (`size_t`, `FILE`) still soft-miss; automatic `<stddef.h>` stays.
- **Tests:** `test3_undef_call.mc`, `test3_undef_method.mc`; `test_tmodc.mc` rewritten to a real `TSTRING` function. Compiler `src/*.mc` import sweep.
- **make test-all**, **selfhost**, **bootstrap**, **promote** green on **gcc**, **clang**, and **tcc**. Promoted.
- Branch **`mod-c_0.26`**; docs: `CURRENT.md`, `changelog.md`, `README.md`, Language Report §3.2 / §11, `docs/syntax.ebnf.md`, `docs/grok_report-20260818-1311.md`

## Version 0.25.4.154
- **`RECURSIVE` enforced** — direct self-call (`resolved_sym.decl == enclosing_func`) requires `RECURSIVE` on the completing PROC/FUNC (the body). `FORWARD` tag on the incomplete decl alone is not enough. Mutual recursion not checked.
- Compiler `.mc` sweep (`semantic`, `ttype`, `expression`, …) so self-host stays legal.
- **Tests:** `tests/test3_recursive.mc`; factorial/fib demos already tagged.
- **`SIZEOF`** — type was already `integer`; C emit is now `((integer)sizeof(...))` (`codegen_common_sizeof_expr`). `LEN` still not emitted.
- **Lean generated prelude** — `#include` only `<stddef.h>`, `<stdint.h>`, `<stdbool.h>`, `<assert.h>`; `typedef uint8_t byte`; `#define nil`/`NIL` `NULL`. No automatic `<stdlib.h>` (import `exit`). Tests, examples, and `src/*.mc` updated.
- **Design notes (0.26):** drop `<stddef.h>` and require every non-builtin name on an `IMPORT`; lengths/indexes stay signed `integer`; `cardinal` for bits/C unsigned; `size_t` imported.
- **make test-all**, **selfhost**, **bootstrap** green on **gcc**, **clang**, and **tcc**. Promoted.
- Branch **`mod-c_0.25`** (stem closed); docs: `CURRENT.md`, `changelog.md`, Language Report §8.1 / §10.1–§10.2 / §11, `docs/syntax.ebnf.md`, `docs/grok_report-20260814-1645.md`

## Version 0.25.3.150
- **Item 7a Done** — module entry is a real `PROC`/`FUNC` symbol (same-unit and on `.mh` import)
- **Same-unit:** `MODULE` name bound after pass 1; synthetic decl shares `program_decl` formals so call-site auto-`&` applies (`ModuleName(obj)` needs no `@`)
- **Import:** any named import from an `.mh` also binds the `@module` unit-entry export (skip if already in scope or no matching export; include-only `import from "x.mh"` unchanged). `PROGRAM` names not bound
- **Names:** `semantic_bind_mh_export` arena-copies bind names before `mh_module_free` (fixes dangling constructor names / false `duplicate TType`)
- **Callee ABI:** module/program `emit_param_list(..., true)` so `VAR`/`REF` formals lower to `T*` (e.g. `module Lexer(ref lexer: TLexer, …)`)
- **Tests:** `tests/test_module_ref.mc`; `tests/test_module_entry.mc` + `fixtures/bumpint.mh` (`import TBump` only). **make test** green on **gcc**, **clang**, and **tcc**
- **Not 7b** — no generated startup calls of imported module bodies
- Branch **`mod-c_0.25`**; docs: `CURRENT.md` (Language Report / grok report later)

## Version 0.25.3.149
- **`.mh` formal signatures (item 6a) Done** — still `@format 1` / one line per export
- **Writer:** `( [var|ref|const] type-spec { , … } ) [ : result ]`; prefer surface type names (aliases); optional multi-word C types when written that way
- **Reader:** `MhFormal` + result fields; multi-word type-spec (`long long`, `unsigned int`); free formals on unload
- **Import:** synthetic `NODE_PROC_DECL` / `NODE_FUNC_DECL` with formals (arena-copied); existing codegen call-site auto-`&` works **cross-module** for `VAR`/`REF`
- Builds on **0.25.2** method Phase A (`instance`/`static`, `import Type::name`, `obj.method`)
- **Tests:** `tests/test5_mh_method_import_string.mc` (`modc -a`); `tests/test4_string.mc` + `make string-lib` / `-ltmod_string` (manual; not default `make test`)
- **Self-host / suite:** `make test` / `test2` / `test3` green; selfhost path loads enriched `.mh` (e.g. `utils.mh`)
- **Deferred:** complete struct field lists in `.mh`; field call-through across modules; module-entry bind (**7a**) / startup init (**7b**)
- Branch **`mod-c_0.25`**; docs: `CURRENT.md`, Language Report §3.2 / §8.2–§8.3, `docs/parameter-passing.md`, `docs/grok_report-20260811-2216.md`

## Version 0.25.2.146
- **Cross-module method Phase A** — `.mh` `instance`/`static` Owner; `import Type::name`; `TSymbol.is_method_instance`; `obj.method` across modules
- Create a small String library for testing with `make string-lib`
- `test4_*` run tests for the library; `test5_*` semantic (`-a`) library import tests
- String library targets must be manually run (depend on regenerated `include/*.mh` + archive)

## Version 0.25.1.144
- Start conversion of parser.c to parser.mc
- Add `pDynBuf` to dynbuf.mc
- "Mod-c" to "TMod-c" in README.md
- Update html from .md

## Version 0.25.1.142
- **Callable field call-through Done** — `obj.field(args)` when `field` has a method type (`TYPE T = PROCEDURE/FUNCTION …`)
- **Oberon rule:** no auto-receiver on field calls; C lowering `(obj.field)(args)` (args as written)
- **Disambiguation:** if both an instance `Type::name` and a method-typed field apply, compile-time error (use `Type::name(obj, …)`)
- **Values:** free call `fp(args)` when `fp` is `VAR` / `PARAM` / `LET` / `CONST` of method type
- **AST / semantic / codegen:** `call.callee_expr`; helpers `semantic_method_type_node`, `semantic_field_type_on`, `semantic_sym_is_method_value`; instance sugar still uses `receiver_expr` prepend
- Tests: `tests/test_callable_field.mc`, `tests/test3_callable_field_ambig.mc`; idiom demo **`tests/test_Math.mc`** (struct ops + `Type::create` / module entry factory; no vtables)
- **make test-all** green on **gcc**, **clang**, and **tcc**; promote verified
- Branch **`mod-c_0.25`**; docs: `CURRENT.md`, `changelog.md`

## Version 0.25.0.140
- **Item 20 Done (breaking)** — formal parameter modes **VAR** / **REF** / **CONST** end-to-end
- **Semantics:** only **`VAR`** may appear as the bare LHS of `:=` / `INC` / `DEC`; **`CONST`** forbids any write through the formal (name, fields, indices); **`REF`** allows through-selectors (`p.x`, `a[i]`) but not bare-name assign
- **Codegen 20A:** `VAR`/`REF` on non-pointer `T` → `T*`; body loads `(*p)` where needed; `REF p: ^T` stays one pointer level; `VAR p: ^T` → `T**`
- **Codegen 20B:** call-site auto-`&` for by-ref value formals (`Swap(x, y)` → `Swap(&x, &y)`); already-`@` args not double-addressed
- **Self-host:** `arena.mc` / `semantic.mc` / `utils.mc` (and related) use locals for scratch mutation of non-`VAR` formals
- Tests: `test_var_ref`, `test_var_pointer`, `test_const_param`, `test3_var_ref*`, `test3_const_param*`, `test3_var_pointer*`; **make test-all**, **selfhost**, **bootstrap**, **promote** green
- Known soft spot: named open-array typedefs used as `REF`/`VAR` formals (prefer true open-array type-specifiers until alias chase lands)
- Branch **`mod-c_0.25`**; docs: `CURRENT.md`, Language Report §8.2, `docs/grok_report-20260806-2042.md`

## Version 0.24.18.136
- **Item #11 Phase A Done** — portable unit rebind of **`integer`**, **`cardinal`**, **`real`**, **`string`** only (Wirth-family names; not C type names)
- One top-level `TYPE` bind per name per compilation unit; second bind and rebind of fixed builtins (`bool` / `byte` / `char`, …) are errors
- Unbound C defaults: `typedef int integer`, `unsigned int cardinal`, **`float real`**, `const char* string` (rebind skips the default and emits the unit’s `TYPE` typedef)
- Helpers: `type_is_portable_rebindable`; semantic prelude refine; `codegen_c_unit_binds_portable`
- Tests: `tests/test_rebind.mc`, `tests/test3_rebind_second.mc`, `tests/test3_rebind_bool.mc`; **make test-all** green
- **Deferred (#11):** width forms `integer N` / `cardinal N` / `real N`; import as the unit bind; architecture packs; compiler-build default selection
- Docs: `CURRENT.md`, `changelog.md`

## Version 0.24.17.135
- **`type Name FORWARD`** — incomplete TYPE in this unit; complete later with `type Name = …` (symtab refine, same family as proc postfix `FORWARD`)
- Codegen incomplete tag/typedef and method-type ordering so C accepts formals that name the type before the full layout
- Tests: `tests/test_type_forward.mc`, `tests/test3_type_forward_dup.mc`, `tests/test3_type_forward_reforward.mc` (as applicable)
- Docs: `CURRENT.md`, `changelog.md`

## Version 0.24.17.134
- **Item 21 Done** — type-bound **instance** methods: `obj.method(args)` → `Type__method(obj, args…)`
- **Instance vs static** by first formal type (formal name free): instance if first formal type is the owner; else static / factory (`Type::` only)
- Expression + **statement** postfix chains (e.g. `p.print()`, `b.topLeft().print()`)
- Optional **`end Type::name`** (and bare `end name`) after procedure/function bodies
- Factories: e.g. `Point::new(x, y)`; instance call on static methods is an error
- Tests: `tests/test_smoke.mc`, `tests/test3_smoke.mc`; **make test-all** green on **gcc**, **clang**, and **tcc**
- Deferred: callable function-pointer field call-through; pointer/`VAR` self; parent-chain method lookup
- Docs: `CURRENT.md`, `changelog.md`, Language Report §8.3, `docs/grok_report-20260803-2318.md`

## Version 0.24.16.130
- **Self-host: declaration** — hand-written `declaration.c` replaced by **`src/declaration.mc`**; generated `declaration.c` (and build-paired header / `.mh` as applicable)
- Conversion cleanup: stale comments removed; most obsolete **receiver** parse path dropped (type-qualified methods)
- **EXTENDS by-value auto-upcast** — child/descendant used as ancestor → C `.base` × N (option A); `Node.upcast_depth`; sites: typed init, `:=`, `RETURN`, same-unit call formals; multi-level
- **Design lock:** no hidden type tags / RTTI / vtables on structs (Modula-2 + C stance); programmer tags optional; no Oberon `IS` without future opt-in
- Deferred polish: pointer/`REF` upcast; aggregate `as` → `.base`; `^T` parent field lookup; richer `.mh` formals
- **make test-all** green on **gcc**, **clang**, and **tcc**
- Docs: `CURRENT.md`, `changelog.md`, Language Report §5.4.0, `docs/syntax.ebnf.md`, `docs/grok_report-080126-2008.md`, `docs/project_bible.md` append

## Version 0.24.15.128
- **Item 13b Done (Policy A)** — bare call as statement illegal when result type is **known** (`semantic_type_of_expr`); require `(f())` or use the value
- Unknown result (procedure, untyped foreign import e.g. bare `printf`) still allowed as bare call
- Explicit discard remains `(expression)` / `(f())` (`NODE_PAREN` statement)
- Tests: `tests/test_discard.mc`, `tests/test3_discard.mc`; **make test-all** green on **gcc**, **clang**, and **tcc**
- Deferred: discard binding `_` (item **24**); C `(void)` hygiene optional in codegen
- Docs: `CURRENT.md`, Language Report §7.2, `docs/syntax.ebnf.md`

## Version 0.24.14.126
- **Item 21a Done** — `semantic_type_of_expr` + simple init inference when `:` omitted on `VAR` / `LET` / `CONST`
- Typing: literals; designators; paren; cast; sizeof; call returns; unary `-` / `not` / `~` / `@` / `^`; binary arith / bitwise / logical / compare; real arith
- Tests: `tests/test_infer.mc` (and suite); prelude `string` as `const char*` where needed for C
- **Deferred:** ternary `? :` (and array-literal) typing — TODO **21a-ternary**
- Unlocks: discard (**13b**), EXTENDS auto-upcast, **`obj.method` (21)**, **`VAR` formals (20)**
- Docs: `CURRENT.md` calm path step 4 complete

## Version 0.24.14.125
- **Self-host: Lexer** — hand-written `lexer.c` / `lexer.h` replaced by **`src/Lexer.mc`** (module `Lexer`); generated `Lexer.c` / `Lexer.h` / `Lexer.mh`
- Tokenizer is now compiled from TMod-c source in the normal / self-host / bootstrap chain
- Exports: `TokenKind` enum, `TToken` / `TLexer`, `TLexer::init`, `TLexer::next`, `TokenKind::string`, `TToken::print`
- Keyword table includes correctly spelled **`OPAQUE`**
- Docs: `CURRENT.md`, `docs/grok_report-20260728-2052.md`, `docs/project_bible.md` append

## Version 0.24.13.122
- **Linked-chunk arena** — growth never relocates live slabs (fixes ASan heap-use-after-free when `realloc` moved a full 1 MiB arena under AST/symtab pointers during large `-a` runs). `ArenaChunk` chain; `calloc` new chunks; `memset` each `arena_alloc` slice; default `ARENA_MIN_SIZE` 1 MiB
- **`STRUCT EXTENDS` option A (item 13d / calm path step 3) Done** — unique field names on chain; synthetic embed `Parent base`; `field_access.base_depth` → C `.base` × depth; flat `c.x` in source; explicit `c.base`
- Synthetic name **`base` reserved only on types that use `EXTENDS`** (plain structs may declare a field `base`)
- Semantic helpers: designator typing for field lookup; clash / base-must-be-struct checks
- Tests: `tests/test_extends.mc`, `test3_extends_clash.mc`, `test3_extends_base_reserved.mc` (plus existing `test2_extends.mc`)
- Auto-upcast still deferred (after **21a** `type_of_expr`)
- Docs: `CURRENT.md`, Language Report §5.4.0, `docs/syntax.ebnf.md`, `docs/grok_report-20260725-2251.md`

## Version 0.24.12.118
- **Bare `UNION` types (item 13c / calm path step 2) Done** — `type T = union … end`; lexer `UNION`; `struct_decl.is_union`; `parse_union_type`; semantic (no EXTENDS on union); **`codegen_common_union_decl`** → C `union`
- Nested aggregates: define named type first, then use as field type (no anonymous nested union/struct yet). Anonymous nested `union` … `end` is **0.27.4.228**.
- Tests: `test_union.mc`, `test3_union.mc` (and opaque suite from 0.24.11)
- Promoted; **make test-all** green on **gcc**, **clang**, and **tcc**
- Docs: `CURRENT.md`, Language Report §5.4.1, `docs/grok_report-20260723-2250.md`

## Version 0.24.11.116
- Remove an unnecessary space before ';' production for 'typedef'.

## Version 0.24.11.115
- **`OPAQUE` types (item 13a / calm path step 1) Done** — `type T = opaque`, `^opaque`, `POINTER TO opaque` on TYPE RHS; `TType.is_opaque` / parse / codegen (`typedef void *Name`); bare `opaque` rejected in type-specifier; tests green

## Version 0.24.11.112
- expression.c is now selfhosted with expression.mc

## Documentation (21–25 July 2026)
- **`STRUCT EXTENDS` design** then **implementation (0.24.13 / 13d)** — Oberon record model + C option A
- **`union-type` EBNF** then **implementation (0.24.12)** — bare C union; not language-level tagged unions
- Language SSOT: `language_report.md` + `syntax.ebnf.md` (from 18 July); session report `docs/grok_report-20260725-2251.md`

## Documentation (18 July 2026)
- **Language SSOT:** `docs/language_report.md` (Wirth-style Language Report draft); `docs/syntax.ebnf.md` (complete formal EBNF only)
- **`docs/grammar.md`** — redirect stub; full prior content archived as `docs/grammar_working_notes.md`
- Design captured in report: `OPAQUE`, discard `(f())`, Oberon auto-deref intent, ownership modes, no mandatory GC, `VAR`/`LET` placement

## Version 0.24.10.110
- statement.c to statement.mc, now selfhosted.

## Version 0.24.9.106
- Converted symkind.h to symkind.mc and mh_exportkind.h to mh_exportkind.mc

## Version 0.24.8.104
- **Named `CONST` in array bounds** — `array[LIMIT] of T` and `array[LIMIT+1] of T` when `LIMIT` is a compile-time integer `CONST`
- **`TType.size_expr`** — deferred bound until semantic fold; `type_create_array_expr`; parser accepts const-expr in `array[…] of T` and `T[…]`
- **`semantic_try_eval_const_expr`** — soft integer fold with optional message out-parameter; `semantic_eval_const_expr` is a thin fatal wrapper (no duplicated logic)
- **`CONST` registration** — set `has_const_value` / `const_value` only when integer fold succeeds; string/pointer `CONST` unchanged (e.g. `const c2: ^char = "bye"`)
- **Operators** — binary `mod` accepts `TOK_MOD` and `TOK_KEYWORD_MOD`
- **Review fixes** — fallback message when hard eval fails without msg; typo in register error string
- Self-host, bootstrap, and promote verified green

## Version 0.24.7.101
- **ENUM Phase C** — `MH_KIND_ENUM`; `.mh` `export enum` + member `export const` lines; cross-module enum import
- **Tests:** `test_mh_enum_export.mc`, `test2_mh_enum_import.mc`, `test_mh_enum_import.mc`; `fixtures/colors.{mh,h}`
- **`.mh` negative import tests** — tier-3 `test3_*` coverage for bad imports
- **Makefile test CFLAGS (gcc)** — `-I$(SRC_DIR) -I$(INCLUDE_DIR) -I$(LIB_DIR)`; `include/fixtures` symlink for fixture headers
- **Design:** `WHILE … BY` not planned — use `defer` at loop head for iteration step (`docs/grammar.md`)

## Version 0.24.7.100
- **ENUM Phase A/B** — `parse_enum_type`, `NODE_ENUM_TYPE` / `NODE_ENUM_ITEM`; `semantic_register_enum_type`, `semantic_eval_const_expr`; `codegen_common_enum_type` (C `typedef enum`)
- `TSymbol.const_value` for enum member constants; duplicate-member negative test
- Experimental **`src/tmodc.h`** — shared C ABI prelude for hand-written C including generated headers
- **TMod-c rebrand (documentation)** — `docs/grammar.md`, `CURRENT.md`, `AGENTS.md`, `changelog.md`; archival `docs/grok_report-20260714-1939.md`
- Tests: `tests/test2_enum_parse.mc`, `tests/test_enum.mc`, `tests/test3_enum_dup.mc`
- Add `src/tmodc.h` for TMod-c symbol types that can be imported by C files.

## Version 0.24.5.97
- Add `skip_layout_breaks` to `parse_param_list`.

## Version 0.24.5.96
- Qualident `IMPORT … FROM` — `import-source = string-literal | qualident`
- Unquoted qualident → Mod-c module (`.mh` symtab + `.h` `#include`); quoted paths unchanged
- `mh_reader`: `mh_qualident_to_mh_relpath`, `mh_format_h_include`; updated path helpers
- `tests/test2_mh_import_qual.mc`; `docs/grammar.md` updated

## Version 0.24.4.93
- See docs/grok_report-20260711-1911.md
- Converted codegen_header.c to codegen_header.mc (functional parity; minor 0.24.4 bump)
- docs/grammar.md: import phase 1 / phase 2 documented

## Version 0.24.3.90
- See docs/grok_report-20260710-1200.md
- `skip_layout_breaks` in `parse_unary` (expression operands) and inside `consume` (required keywords)
- `RETURN`: newline after bare `return` ends statement; multiline values use parentheses
- Unreachable code after `RETURN`/`BREAK`/`CONTINUE` is fatal error (was warning)
- Added tests/test_layout.mc, tests/test3_loop.mc

## Version 0.24.3.79
- See docs/grok_report-20260709-2338.md
- Lowered `integer` and `cardinal` down to `int` and `unsigned int`
- Updated parser so '\' isn't required when statement has an explicit end-of-statement keyword, like `IMPORT` ... `FROM "filename"`. Import items can be left on one line or spread out with one item on each line. Rules spelled out in docs/grammar.md. 
- Added tests/test_import_layout.mc

## Version 0.24.2.76
- Add counters to tests in Makefile.
- Add negative tests, (test3_*) to Makefle.
- Update many sections of Makefile.
- Update several test .mc files.
- Updated Makefile.clang and Makefile.tcc to match Makefile.
- Build number only updates when 'make version' is executed.

## Version 0.24.2
- Add helper to include MODULE name in '.mh' file export list for codegen_mh.mc.
- Update codegen.mc to use corresponding '.mh' files for imports.
- Update the rest of the source files to use the corresponding '.mh' files if there is one.
- Add VERSION, VERSION_BASE, and BUILD_NUMBER to version.h, updated by Makefile everytime a build is done.
- Add changelog.md
- Update version number.

