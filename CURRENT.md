# TMod-c — Current Status

> **Rebrand (July 2026):** Public project and language name is **TMod-c** (TYPE compiler). Development tree is **TMod-c-dev** (the old **Mod-c** directory and the **TMod-c** symlink are gone). **Mod-c** remains the legacy name for the `modc` binary and the `modc-mh/1` format id until that cutover. Target compiler binary: **`tmodc`**; system ABI module: **`tmodc.mc`** / **`tmodc.h`**. Domains: tmodc.com, tmodc.org, tmodc.net.

**Version:** 0.29.2 (build 306)  
**Last updated:** 2026-12-30  
**Active branch:** `TMod-c_0.29`  
**Public source drop:** [TMod-c-release](https://github.com/mscottreynolds/TMod-c-release) — contents of `make tar` only (`build/tmod-c-VERSION.BUILD/`). Development tree is **TMod-c-dev** (this clone). Do not push development branches or tags to GitHub.

History through **0.28.1.284** is in `changelog.md`. **0.29.1.285** through **0.29.1.293**, **0.29.1.295**, **0.29.2.296**, **0.29.2.298**, **0.29.2.299**, **0.29.2.300**, **0.29.2.301**, **0.29.2.302**, **0.29.2.303**, **0.29.2.304**, **0.29.2.305**, and **0.29.2.306** are there too. The session archive for **255**–**258** is `docs/grok_report-20261120-0212.md`. **259**–**261** are `docs/grok_report-20261120-2025.md`. **264** is `docs/grok_report-20261124-1947.md`. **265**, **267**, and the `.mt` plan are `docs/grok_report-20261125-2147.md`. **268** and **270** are `docs/grok_report-20261128-2026.md`. **271** is `docs/grok_report-20261201-2019.md`. **273** and **274** are `docs/grok_report-20261203-1909.md`. `docs/project_bible.md` runs through the 30 December 2026 append for **306**. The session archive for **275** through **284** is `docs/grok_report-20261207-2009.md`. The session archive for **285** through **291** is `docs/grok_report-20261212-2235.md`. The session archive for **292** and **293** is `docs/grok_report-20261214-2023.md`. The session archive for the **294** parse-rung commit, **295**, and the **0.29.2** step 1 tests is `docs/grok_report-20261218-2213.md`. The session archive for **296**, **298**, **299**, and **300** is `docs/grok_report-20261223-1431.md`. The session archive for **301** is `docs/grok_report-20261224-1635.md`. The session archive for **302** is `docs/grok_report-20261224-2205.md`. **303** has no session archive. The session archive for **304** and **305** is `docs/grok_report-20261226-1530.md`. The session archive for **306** is `docs/grok_report-20261230-2315.md`. **273** and **274** remain `docs/grok_report-20261203-1909.md`. This file is the live focus.

## Current Focus

**Where we are.** Branch **`TMod-c_0.29`**, stem **0.29.2**, build **306**. A plain `-M` writes the `.mh` beside the `.mc`, and `-d` and `-b` apply to `.c` and `.h` (**0.29.2.306**). `-I directory` searches for a missing `.mh` (**0.29.2.306**). `header System` exports `pcchar`, `stdin`, `stdout`, and `stderr` (**0.29.2.306**). An unused local warns by default. An unused parameter warns when `--unused-parameter` or `-Wunused-parameter` is passed (**0.29.2.305**). An imported `define` keeps the macro text (**0.29.2.304**). A decayed array parameter is emitted with one pointee `const` (**0.29.2.303**). After the AST, the compiler prints lines, bytes, tokens, nodes, symbols, and warnings (**0.29.2.302**). `a[i..<j]` is a half-open slice, and `a[i..]` and `a[..]` take the last element as the inclusive end (**0.29.2.301**). A slice copied into a longer-lived variable is rejected, and `keep(buf)` is rejected when `keep` stores a slice formal outside its body (**0.29.2.300**). A returned slice must not point at an automatic array of this function (**0.29.2.299**). `s[i..j]` on a slice value copies that view, and a call used as the base runs once (**0.29.2.298**). `s := nums` and `return nums`, when `nums` is a name of `array[N] of T`, build `{ name, N }` (**0.29.2.296**). `p add q` is `p.add(q)` when the completing declaration is tagged `INFIX` (**0.29.1.295**). The method is an instance method with one formal after the receiver. The `.mh` line carries `infix`. A dotted call does not need the tag. An exported enumerator is `export const NODE_FOR complete NodeKind 0` (**0.29.1.293**). `{ NODE_FOR }` in another unit is legal when that enum and that member are imported. `type Local = set of NodeKind` is legal when the imported enum's `.mh` lines carry the owner and the value. An exported set, field, formal, and const are `set of Name`, with no mask integer (**0.29.1.292**). An imported set does not walk the enum again. `IN`, `+`, `*`, `-`, `==`, `!=`, and `:=` on that value are legal. `x IN s` is membership. `+` is union, `*` is intersection, and `-` is difference (**0.29.1.291**). A brace takes the other operand's set type, and `s := {} + { … }` takes the set from `s`. `|`, `&`, and `<` `<=` `>` `>=` are errors on a set. `for k in s` stays a parse error. `==` and `!=` on a set yield `bool` (**0.29.1.290**). A brace list whose written type is a set is the constructor (**0.29.1.289**). `SET` is a keyword (**0.29.1.285**). `SET OF E` is one `uint64_t` when `E` is an enum in this unit whose members are distinct and in 0..63 (**0.29.1.286**). A string literal in a fixed `array[N] of char` must leave room for the trailing null (**0.29.1.288**). The check is semantic. A shorter literal is copied with the null, and the rest is zero. A longer brace list is the same semantic error (**0.29.1.287**, moved in **288**). A shorter brace list stays a C initializer, and C zero-fills the tail. **`TMod-c_0.28`** closed at **0.28.1.284**. One nested slice level is in (**0.28.1.284**). `array[] of array[N]` is a slice of fixed rows. `array[] of array[]` is a slice of slices. A third level is rejected. A field `array[]` is the slice struct, and the Tsds headers use `array[*]` (**0.28.1.283**). `array[*] of T` is an incomplete array with no count, and `show(pick())` stores the returned slice once (**0.28.1.282**). `const array[] of T` freezes the pointer and the count, and `array[] of const T` freezes the elements (**0.28.1.281**). `s[i]` on a slice variable is `s.ptr[i]`, and `@s[0]` equals `s[]` (**0.28.1.280**). `s := a[i..j]` and `return a[i..j]` copy that view into a slice value (**0.28.1.279**). A slice variable passed to a `T[]` formal passes the pointer and the count, and a matching formal packs into the struct (**0.28.1.278**). A valued `return` uses `__ret_l` plus the line only when a `DEFER` before that `return` will run (**0.28.1.277**). **`TMod-c_0.27`** closed at **0.27.12.271**. `s := t` and `return s` copy the two slice words (**0.28.1.276**). `countof(s)` reads the length and `s[]` reads the stored pointer (**0.28.1.275**). A slice variable with no initializer is one struct (**0.28.1.274**). `[]` and a written `0` are different types (**0.28.1.273**). Build **272** has no separate feature. A `.mt` file is the temporary export table for a cyclic import (**0.27.12.271**). `-T` writes it from a skeleton. `--check-mt` compares a body with that file. Lookup uses `Unit.mh`, then `Unit.mt`. `a[i..j]` is an inclusive slice actual (**0.27.12.270**). The length is `end - start + 1`, clamped to 0. Build **269** has no separate feature. A bare formal may assign its local copy (**0.27.11.268**). The caller does not change. `const` stays the freeze, and `ref` still forbids a bare-name assign. **`mod-c_0.26`** closed at **0.26.12.213**. Self-host is complete (**0.27.8.250**). No hand-written compiler C remains. A character `CONST` folds to the host int (**0.27.10.267**). A call through a procedure variable or a callable field inserts the hidden slice length (**0.27.10.265**). Same-unit mutual recursion is **0.27.10.264**. A cycle of named calls requires `RECURSIVE` on every procedure on the cycle. `header System` and `export extern type` are **0.27.9.261**. `countof` of an imported array alias is **0.27.9.260**. `import Alias` alone stays an error. `q.getX()` finds `Point__getX` when `q` is declared `fixtures.starpack.Point` (**0.27.9.259**). The call still needs `import Point::getX`. `import * as Alias` is **0.27.9.258**. `import *` and the package C spelling are **0.27.9.257**. The unused keyword `IS` was dropped in **0.27.8.255**. Brace-list inference is **0.27.8.254**. `IMPORT … AS` is **0.27.8.253**.

**Next:** Stem **0.29.2**, build **306**. A plain `-M` writes the lookup `.mh` beside the source, and `-I` is the fallback search (**0.29.2.306**). An unused local warns by default, and an unused parameter warns when its flag is passed (**0.29.2.305**). An imported `define` keeps its macro spelling (**0.29.2.304**). A decayed array parameter has one pointee `const` (**0.29.2.303**). The AST summary is in (**0.29.2.302**). Steps 1 through 5 are in. Half-open `a[i..<j]` and the omitted ends `a[i..]` and `a[..]` are in (**0.29.2.301**). Item **30** is in. The next open compiler item is a first formal written `^Owner`, which is still not an instance method. Item **29** is done through **0.28.1.284**. A whole array name copies into a slice (**0.29.2.296**). A slice of a slice copies that view (**0.29.2.298**). A returned slice must not point at a local array (**0.29.2.299**). A copy into a longer-lived variable, and a call that passes a local to a same-unit procedure which stored a slice formal, are rejected (**0.29.2.300**). The approved `SET OF` work is in through a constructor in another unit and `set of` an imported enum (**0.29.1.293**). `INFIX` method names are in (**0.29.1.295**).

**Still open**

- **0.29.2 step 1. Slice edge tests.** Entered. No compiler change. No build bump. `tests/test_slice_array.mc` calls an `integer[]` formal and a `char[]` formal with `array[1]` and a longer array, and checks `countof` and the first element. `s := nums[0..countof(nums) - 1]` covers an `integer` array. `nums[0..-1]` is the empty span, and that span is passed to both formals. Step 2 then accepted a whole array and retargeted the two failures this step had kept. The user reported the tests green.
- **0.29.2 step 2. Whole array to slice value.** Entered (**0.29.2.296**). `s := nums` and `return nums`, when `nums` is a `var`, `let`, `const`, or formal of `array[N] of T`, through parentheses, build `(__tmc_slice_<element>){ name, ((integer)N) }`. `char` and `integer` use that rule. `array[0]` passes count 0. The call stamp is `-5`, because stamp 0 means no length argument. A const array matches `array[] of const T`. A field, an index, `^T`, `string`, and `array[*]` stay `semantic_resolve_stmt: slice value copy is not a slice value`. `var s: integer[] = nums` is that same lowering. A brace list stays a C array. A range initializer stays `codegen_slice_value_item: slice value initializer is not implemented`. `procedure take(text: char[])` is the shape of a later `dynbuf_appends`. `dynbuf_appendn` stays `(b: ^DynBuf, str: const ^char, str_len: size_t)`. `Makefile` `VERSION` is **0.29.2**.
- **0.29.2 step 3. Slice of a slice.** Entered (**0.29.2.298**). `s[i..j]`, when `s` is a slice value, through parentheses, copies that view. The length is `__tmodc_range_len`. It is not checked against `countof(s)`. The address is the slice pointer. A `char[]` formal stays the pointer parameter. `const` on the slice does not freeze the elements. `array[] of const T` still requires a const element. `countof(s[i..j])` and `s[i..j][k]` stay errors. `countof` of a call stays `semantic_countof_value: operand must be a complete array`. A call used as the base runs once. `pick()[1..2]` stores the pointer in `__tmc_bN`. A field or an index split into the pointer and the count is stored once in `__tmc_svN`. A bare name stays `s.ptr` and `s.length`. Tests: `tests/test_slice_sub.mc`. `tests/test3_slice_sub.mc` must fail. `Makefile` `VERSION` stays **0.29.2**.
- **0.29.2 step 4. Slice of a local.** Entered (**0.29.2.299**). A returned slice that points at an automatic array of this function is `semantic_note_slice_lifetime: slice of a local outlives that local`. `return buf[i..j]` and `return buf` are that error when `buf` is a local `array[N]`. `s := buf[i..j]` between locals is kept. One bool on the symbol marks `s`, and `return s` is the same error. A later copy from a file-scope array, a formal, or a string clears the mark. A call that returns a slice is marked when the receiver or any argument points into this frame, so `return leaks(buf[0..3])` is the same error at the caller. A string literal, a file-scope array, and a formal stay legal. A formal of `array[N]` points at the caller until it is reseated. A field is not followed. `var s: array[] of char = buf` marks `s` when `buf` is that local array. Every automatic array of the function is treated as live until the function returns. No codegen change. Tests: `tests/test_slice_local.mc`. `tests/test3_slice_span.mc`, `tests/test3_slice_aret.mc`, `tests/test3_slice_mark.mc`, `tests/test3_slice_leak.mc`, and `tests/test3_slice_dinit.mc` must fail. `take` and the program body's `s := buf[0..3]` in `tests/test_slice_range.mc` stay. `Makefile` `VERSION` stays **0.29.2**.
- **0.29.2 step 5. Slice lifetime, further.** Entered (**0.29.2.300**). A copy into a variable whose scope encloses the source is `semantic_note_slice_lifetime: slice of a local outlives that local`. `s := buf[0..3]` is that error when `s` is outside the block that declares `buf`. `held := buf` is that error when `held` is file-scope. A copy inside one block stays legal. A later copy from a file-scope array does not undo the earlier copy. A same-unit procedure that stores a slice formal outside its body is marked. `keep(buf)` is `semantic_note_slice_call: slice of a local outlives that local` when `buf` is a local array. `keep(file_word)` stays legal. A procedure in another unit is only an `.mh` prototype. A field is not followed. A wrapper that only passes the formal on is not marked. No codegen change. Tests: `tests/test_slice_block.mc`. `tests/test3_slice_block.mc`, `tests/test3_slice_held.mc`, and `tests/test3_slice_keep.mc` must fail. `Makefile` `VERSION` stays **0.29.2**.
- **0.29.2 unread local and unread parameter.** Entered (**0.29.2.305**). An unused local warns by default. The warning is `semantic_warn_unread_locals: NAME is never read`. A bare `:=` does not count. A `for` index does. A call `fp(99)` counts. File-scope names are not checked. An unused parameter warns only when `--unused-parameter` or `-Wunused-parameter` is passed. The two spellings are one switch. The warning is `semantic_warn_unread_params: NAME is never read`. A prototype with no body is not checked. `tests/test2_unread_local.mc` names `quiet`, `forgotten`, `LIMIT`, and `skipped`. `tests/test2_unread_param.mc` is silent with no flag and names `quiet` and `written` with either spelling. Nine `test_*` files still warn, 24 times. Those locals are written and never read. A warning does not fail the compile. `was_read` is on `TSymbol`. `Makefile` `VERSION` stays **0.29.2**.
- **0.29.2 define spelling.** Entered (**0.29.2.304**). An imported `define` from a package qualident keeps the macro text. `semantic_apply_import_c_name` returns before it stamps `c_name` when the export is `MH_KIND_DEFINE`. `export define INTEGER_MAX = INT_MAX` in `tmodc.tmodc` is `#define INTEGER_MAX INT_MAX` in the header, and a client emits `INTEGER_MAX`. The use is not `tmodc__tmodc__INTEGER_MAX`. A raw `#define` stays unbound. `Makefile` `VERSION` stays **0.29.2**.
- **0.29.2 one pointee const.** Entered (**0.29.2.303**). A decayed array parameter that is not `VAR` or `REF` writes one `const` on the pointer target. The const may come from the parameter, the array, or the element. `const char[]`, `const s: char[]`, `const array[] of char`, and `array[] of const char` are `const char *`. `char[]` stays `char *`. `VAR` and `REF` are unchanged. `array[] of array[N]` still uses the slice-pointer declarator. Tests match the emitted types: `%d` for `integer` and `sizeof`, `%ld` for `time_t`, `%llu` for a `1ULL` shift, `strlen(...) as integer`, and a `string` passed to `%s` without `as ^char`. `Makefile` `VERSION` stays **0.29.2**.
- **0.29.2 AST summary.** Entered (**0.29.2.302**). After the tree, stdout prints lines, bytes, tokens, nodes, symbols, and warnings. `-a` prints that block after semantic analysis. A run that prints the tree and does not generate C prints the same block. `-C`, `-H`, `-M`, and `-T` do not. Lines ignore a final empty line. Bytes stop at the terminating NUL. Tokens include newlines, comments, and EOF, plus the primed token `parse` clears. Nodes are `node_create` calls. Symbols are `symbol_create` calls, and stay 0 when semantic analysis does not run. Warnings are `error_at(..., false)`, an unrecognized statement, shadowing a builtin, and a pointer field whose peel was omitted. The counts are fields of `Arena`. `tests/test_not_reachable.mc` with `-a` reports 25 lines, 418 bytes, 97 tokens, 41 nodes, 16 symbols, and 2 warnings. `Makefile` `VERSION` stays **0.29.2**.
- **0.29.2 half-open range and omitted end.** Entered (**0.29.2.301**). `a[i..<j]` has length `end - start`. `a[i..]` is `a[i..countof(a) - 1]`. `a[..]` is `a[0..countof(a) - 1]`. The length is `__tmodc_range_len(lo, hi, incl)`, with `incl` 1 for `..` and 0 for `..<`. A string literal, a complete `array[N]`, a slice formal, a slice value, and a call that returns a slice may omit the end. A `string` variable, a `^T`, and `array[*]` are `semantic_resolve_expr: omitted range end requires a length`. `a[..j]`, `a[i..<]`, and `a[..<]` are parse errors. `a[]` stays the stored pointer. `countof(a[i..])` and `a[i..][k]` stay errors. A call used as the base runs once. Tests: `tests/test_slice_half.mc`, `tests/test_slice_tail.mc`. `tests/test3_slice_half.mc`, `tests/test3_slice_tail.mc`, and `tests/test3_slice_open.mc` must fail. `Makefile` `VERSION` stays **0.29.2**.
- **30.** Lookup file. Entered (**0.29.2.306**). A plain `-M` writes `Unit.mh` beside the `.mc`. `-T` writes `Unit.mt` there. `-d` and `-b` change auto-named `.c` and `.h`. An explicit `-M path` writes that copy. Lookup reads the beside-source file. `Makefile` `VERSION` stays **0.29.2**.
- **0.29.2 `.mh` search.** Entered (**0.29.2.306**). `-I directory` runs when the usual path cannot be opened. Repeatable, at most 16. The first existing file wins. An unquoted import tries the package-root `.mh`, then that path's `.mt`, then each `-I` directory. A relative quoted path joins the compiling `.mc`, then tries `-I`. An absolute quoted path stays as written. A `-I` candidate opens `.mt` when that directory's `.mh` is missing. The generated `#include` uses the path lookup opened. `tests/lib` passes `-I src`.
- **header System streams.** Entered (**0.29.2.306**). `export type pcchar = const ^char`. `export extern var stdin, stdout, stderr: ^FILE`. The `.mh` lines are `export var stdin incomplete`, and the same for `stdout` and `stderr`. `include/System.h` points at `src/c/System.h`.
- **Library trial.** Not a locked stdlib. `tests/lib/style-guide.md` holds the naming table under trial: keywords lowercase, packages lowercase, module and file stem PascalCase and the same word, types PascalCase with a `T` prefix, procedures and fields camelCase, constants `SCREAMING_SNAKE_CASE`. `Input` / `TInput` reads. `Output` / `TOutput` writes. `tests/lib/Files.mc` still mixes `Out`, `TOutput`, and `TIO`. `tests/lib/tmodc/tests/test_all.mc` still imports `tmodc.lib.IO`. `make test-all` does not build this tree.
- **Instance methods.** A first formal written `^Owner` is still not instance. Language Report §8.3.
- **Focus 13 / TODO 23.** `SET OF` enum. The keyword, the type, the constructor, `==` and `!=`, `IN`, `+`, `*`, `-`, the `.mh` spelling, a constructor in another unit, and `set of` an imported enum are in (**0.29.1.285**–**293**). The deferred line also names a stdlib `BitSet`. Borrowed-buffer `init_at` waits until a stdlib is designed. See [SET OF](#future-plan-set-of-enum-wirth-bitset) and [borrowed buffers](#stdlib-borrowed-buffers-when-designed).
- **Focus 14.** Shebang / `-run` scripts. `tmodc -run` exists. The parser does not yet accept a leading `#!`. See [shebang](#future-plan-shebang--run-scripts).
- **`DEFINE`, later.** Macro expansion, `#undef`, `#if` as TMod-c, and a feature-test macro before includes.
- **Exported const object.** Not scheduled. A folded integer `const` emits no C object. A value that does not fold is `static const` in the `.c`. `codegen_header_emit_exported` writes that object into the `.h` as a defining declaration, with the initializer and without `static` or `extern`. In C a file-scope `const` has external linkage, so each translation unit that includes the header defines the symbol. gcc reports multiple definitions. The note is `docs/audit-report-20260817-1425.md`. A string, a record, a brace list, a set, and `INT_MAX` take this path. `export const Limit: integer = 256` still folds.
- **`define` apart from `#define`.** Not scheduled. `define` binds a TMod-c name and still emits a C `#define` under that spelling (**0.29.2.304** keeps that spelling). A raw `#define` in a `.mc` file stays pass-through and unbound. Two modules that export the same macro name collide in one translation unit when both headers are included, including when the second name was not imported. `AS` renames the TMod-c binding and leaves both `#define` lines. Look at giving `define` its own meaning so the replacement is not a shared C macro. The **`DEFINE`, later** line stays macro expansion, `#undef`, and `#if`.
- **`FORWARD`.** The keyword stays until the remaining `forward` lines are gone. Postfix `FORWARD` is already optional (**0.27.6.237**).
- **`-W` warning family.** Not scheduled. `-Wname` turns one warning on. `-Wno-name` turns it off. `-Wunused-parameter` is the first name, and it is the same switch as `--unused-parameter`. A later set can add names as semantic analysis grows. The unused-local warning is on by default and has no switch yet. gcc and clang use this spelling. gcc enables that one warning with `-Wall -Wextra`. clang enables it with `-Wextra`. tcc 0.9.27 has no `-Wunused-parameter` and ignores an unknown `-W` name. Bundles such as `-Wall` and `-Wextra` stay out until more checks exist.
- **28.** AST summary. Entered (**0.29.2.302**). After the tree, one line each for lines, bytes, tokens, nodes, symbols, and warnings. The four warnings that exist today increment that count. Entered (**0.29.2.305**): an unused local warns by default and increments that count. The warning names the local. The body named or computed a value and never read it: a logic error, or a patch that left the old name behind. A name that appears only in `ASSERT` is still used. An unused parameter warns only when `--unused-parameter` or `-Wunused-parameter` is passed. The two spellings are the same switch. The warning names that formal. The formal may be a signature the body must keep, a design flaw, or a formal the body was supposed to use. A test-by-test pass over generated C sorts each diagnostic: a warning about the C we emit is a codegen fix, and a warning about the TMod-c source is a flag of this kind. `make test` records the C compiler's stderr in `build/test/test1_results.out` and still passes.
- **29.** Slice value and `[*]`. Done (**0.28.1.273**–**284**). A whole array name copies as `{ name, N }` (**0.29.2.296**). `s[i..j]` on a slice value copies that view, and a call used as the base runs once (**0.29.2.298**). A returned slice must not point at an automatic array of this function (**0.29.2.299**). A copy into a longer-lived variable, and `keep(buf)` when `keep` stores a slice formal, are rejected (**0.29.2.300**). `[]` and `array of T` are a slice. A written `0` is a zero-length array. `array[*] of T` is an incomplete array with no count: a flexible member, or an `extern` array. A `VAR`, `LET`, or `CONST` with no initializer is the struct `__tmc_slice_<element> { ptr, length }`. A brace list on a leaf slice stays a C array. `countof(s)` reads the length. `s[]` reads the stored pointer, type `^T`. `s[i]` is `s.ptr[i]`. `@s[0]` equals `s[]`. There is no count check. `s := t` and `return s` copy the two words. A function result is that struct. `const array[] of T` freezes the pointer and the count. `array[] of const T` freezes the elements. `s[] :=` is not a separate assignment. A slice variable passed to a `T[]` formal passes the pointer and the count. A matching formal packs into the struct. A call that returns a slice is stored once, then split. `s := a[i..j]` and `return a[i..j]` copy that view. A formal stays two C parameters. A field `array[]` is that struct. One nested level is the struct too (**0.28.1.284**). A third level is rejected. Language Report §5.4.
- **Later slice checks.** Not scheduled, apart from the five **0.29.2** steps above. `countof(a[i..j])` and `a[i..j][k]` stay errors. A brace list on a leaf slice stays a C array. TMod-c source does not name `.ptr` or `.length`. A third slice level is `semantic_reject_deep_slice: nested slice is only one level`. There is no runtime bounds check.
- **Slice bounds checks.** Not scheduled. Explore a check on a slice index that stays as close as practical to NASA/JPL Power of Ten Rule 5 and JPL D-60411 Rules 15 and 16, and to MISRA C:2012 Directive 4.1, Rule 1.3, and Rule 18.1. The safety build keeps the test. The failure path is a Boolean recovery the program defines, not `abort` (MISRA Rule 21.8). Omit the test when a tool can prove the index is in range (Power of Ten Rule 5, MISRA Rule 14.3). A pointer and `array[*]` have no length. `--assert-off` remains a non-safety switch, as it is for `ASSERT` and `BOUND`. `@s[0]` and `a[i..j]` stay decisions. A computed base is evaluated once.
- **Boolean `IF` condition.** Not scheduled. Require the condition of `IF` and `ELSIF` to be `bool`, as in Modula-2 and Oberon. `if n then` is rejected when `n` is a pointer or an integer. The nil test remains `n <> nil`. Today the condition is unchecked (Language Report §6.3) and lowers to C `if (n)`.
- **Bitwise `nand`, `nor`, `xnor`.** Not scheduled. Keywords, case-insensitive, on the same integer family as `xor` (`integer`, `int`, `cardinal`). Both sides are evaluated. The C forms are `~((a) & (b))`, `~((a) | (b))`, and `~((a) ^ (b))`. The result is that integer type. `nand` binds with `&`, `nor` with `|`, and `xnor` with `xor`. All three associate left. A `bool` operand is rejected. The logic forms stay `not (a and b)`, `not (a or b)`, and `a == b`. A `SET OF` value is rejected. No compound assignment. `nand` and `nor` are not associative. `a xnor b xnor c` has the same bits as `a xor b xor c`. `!` stays with `not`. `^` stays dereference. `and` / `&&` and `or` / `||` stay the short-circuit pair. `==`, `!=`, and `<>` evaluate both sides. Language Report §6.3 and `docs/syntax-ebnf.md` are updated with the implementation.
- **Strategic 0.** Rebrand cutover of the `modc` binary and the `modc-mh/1` format id. Multi-TU generated C does not yet `#include` `tmodc.h`.

**Parked or closed by decision**

- **Symbol operators.** Not scheduled. `+` does not mean `plus`. An `INFIX` name is the form that is in (**0.29.1.295**). Language Report §6.3 and §8.3.

- **15a.** Cyclic `IMPORT`. Done (**0.27.12.271**). A `.mt` is the temporary export table. `-T` writes it beside the `.mc` with no semantic analysis. `--check-mt` compares and writes nothing. When the template is present, `-C`, `-H`, and `-M` write nothing if the check fails. Lookup uses `Unit.mh`, then `Unit.mt`. A quoted `"foo.mh"` does not open `foo.mt`. Language Report §3.2.

- **22.** Bracket range `a[i..j]`. Done (**0.27.12.270**). Inclusive slice actual. Length `end - start + 1`, clamped to 0. `s := a[i..j]` and `return a[i..j]` copy that view into a slice value (**0.28.1.279**). `a[i..<j]` is half-open, and `a[i..]` and `a[..]` omit the end (**0.29.2.301**). `countof(a[i..j])` and `a[i..j][k]` stay illegal. A free `1..10` and a `case` label stay deferred. Language Report §5.4.

- **#11.** `TMODC_ARCH` / compiler-build defaults, indefinitely (12 October 2026). Widths, import-bind, `.mh` alias RHS, and the in-tree packs are done. Unbound units stay `cint`.
- **8.** `FORWARD … END` / `EXTERN … END` blocks, indefinitely (19 October 2026). Per-line `EXTERN`, postfix `FORWARD`, and `type T FORWARD` stay.
- **7b.** No generated calls of imported module bodies. Call the module entry explicitly.
- **24.** Discard `_` is dropped (12 October 2026). `(f())` is the discard.
- **26.** Drop unused keyword `IS`. Done (**0.27.8.255**). The lexer no longer reserves it. `IN` stays reserved. See [Drop `IS`](#drop-is-no-type-guards).
- **7 remainder.** `IMPORT *` and the package C spelling. Done (**0.27.9.257**). `import * as Alias` is done (**0.27.9.258**). Language Report §3.2.
- **`COUNTOF` of an imported array type.** Done (**0.27.9.260**). An alias follows its target when that type is in scope. `import Alias` alone stays an error. Language Report §10.2.
- **10b remainder.** Mutual recursion of named calls in one unit. Done (**0.27.10.264**). A function pointer, a callable field, and a call into another unit are not edges. The module entry has no tag. Language Report §8.1.
- **10c hole.** A call through a function pointer or a callable field inserts the hidden slice length. Done (**0.27.10.265**). Language Report §5.4.
- **19 remainder.** A character literal `CONST` folds to the host int and emits no C object. Done (**0.27.10.267**). Language Report §4.2.
- **DbC.** `REQUIRE` / `ENSURE` already resolve like `ASSERT`. A nil-check of a `REF T` is a separate check of `^T`. Side-effect-free contract lint and a `--pot` assertion quota are not planned.

**Ongoing.** Expand the test suite as features land. `test_*` compiles and runs. `test2_*` is a semantic or `-a` success. `test3_*` is any non-zero exit. Message text is not locked.

**Scratch, not scheduled.**

- `semantic_resolve_type_inner: unknown type` still prints the whole node under `tmodc -a`. A shorter message would help.
- `WHILE`, `REPEAT`, and `LOOP` store both `bound_expr` and `has_bound`. The printer tests `bound_expr`. Codegen reads `has_bound`. Whether the flag is redundant is open.
- `var n: const pNode` is illegal when `type pNode = ^TNode`. Write `var n: const ^TNode` or `var n: pNode`.

## Future plan: `SET OF` enum (Wirth bitset)

**Status:** The approved set surface is in (**0.29.1.285**–**293**). That includes the `.mh` spelling, a constructor in another unit, and `set of` an imported enum. Language Report §5 and `docs/syntax-ebnf.md`.

**Why:** `IN` is in the grammar for **set membership**, not type guards (`IS` is dropped). Compiler source wants named groups (`LOOP_KINDS`) and `kind in LOOP_KINDS` instead of `or` chains. This is Pascal/Modula-2 `SET OF`: a **bit vector** on a small ordinal, not Julia/Python `Set{T}` (hash table, heap, arbitrary `T`). Hash sets, if ever, are stdlib — not `IN`.

**v1 surface**

- Type: `SET OF E` where `E` is an **enum**. Every enumerator value is a distinct constant in **0 .. 63**. One `cardinal 64` / `uint64_t` mask.
- Constructor: Modula-2 **`{ a, b, c }`** — same braces as `array-literal`. The written target decides set or array. A brace list with no target is an array (§6.3 of the Language Report). Empty `{}` needs a type ascription.
- Named sets: `type NodeKindSet = set of NodeKind` then `const LOOP_KINDS: NodeKindSet = { NODE_FOR, NODE_WHILE, NODE_REPEAT_UNTIL, NODE_LOOP }`.
- `x IN s` — `x` is `E`, `s` is `SET OF E`.
- `s + t` union, `s * t` intersection, `s - t` difference, `s == t` / `s != t`. Include/exclude via `s := s + { x }` / `s := s - { x }`.
- Do **not** use `|` / `&` on sets (those stay integer/enum flags). `SET OF E` and `SET OF F` are different types.

```
type NodeKindSet = set of NodeKind

const LOOP_KINDS: NodeKindSet =
    { NODE_FOR, NODE_WHILE, NODE_REPEAT_UNTIL, NODE_LOOP }

if new_parent^.kind in LOOP_KINDS then
    child.enclosing_loop := new_parent
end
```

**Codegen** — bit test / mask; no heap:

```c
typedef uint64_t NodeKindSet;
static const NodeKindSet LOOP_KINDS =
    (1ULL << NODE_FOR) | (1ULL << NODE_WHILE) |
    (1ULL << NODE_REPEAT_UNTIL) | (1ULL << NODE_LOOP);

if (LOOP_KINDS & (1ULL << new_parent->kind))
    child.enclosing_loop = new_parent;
```

`==`, `!=`, and `:=` reject mixing `ColorSet` with `NodeKindSet`. Both are `uint64_t` in C.

**v1 rejects:** `SET OF integer` / `real` / `struct` / `string`; enumerator `= 1000` or more than 64 members; `SET OF char` (256 bits — later); `FOR x IN s`; `CARD`; hash `Set`. Optional later: `<=` subset, `XOR` symmetric difference, `NOT` complement in `E`, Ada-style `x in (A, B)` sugar. `IS` is an identifier. `IN` is set membership (**291**).

**In:** keyword `SET` (**285**). `set-type` in `type-expression` and `type-specifier` (**286**). The brace constructor when the written type is the set (**289**). `==` and `!=`, and same-type `:=`, `return`, and set formals (**290**). `IN`, `+`, `*`, and `-` (**291**). The `.mh` spelling (**292**). An exported enumerator is `complete Name N`, a constructor in another unit, and `set of` an imported enum (**293**). `|`, `&`, and `<` `<=` `>` `>=` are errors on a set. Tests: `tests/test_set_type.mc`, `tests/test_set_ctor.mc`, `tests/test_set_eq.mc`, `tests/test_set.mc`, `tests/test_set_import.mc`, `tests/test_set_import_base.mc`, and the `test3_set_*` files.

**Still ahead:** nothing from the approved set plan. A `.mt` line still has no enumerator value. An old `export const Red complete` line still has no owner, so `set of` that enum is `set base has no enumerators`. The next `-M` of a defining unit writes `complete Name N`.

## Future plan: shebang / `-run` scripts

**Status:** Noted 14 September 2026. **Not implemented.** Sometime later; do not slip into 0.26.x calm-path. **#11** is parked indefinitely. `bin/tmodc` already supports **`tmodc -run file.mc [args…]`** (temp `.c` / `.h` / binary, then exec).

**Intent:** a unit can be `chmod +x` and run as:

```
#!/usr/bin/env -S tmodc -run
program hello()
import printf from "stdio.h"
begin
	printf("hello\n")
end
```

Use **`/usr/bin/env`**, not `/bin/env`. GNU `env -S` is required so the kernel does not treat `tmodc -run` as one program name.

**Wrapper (`tmodc.sh.in`):** after `-run`, the next existing file is the unit (not only `*.mc` — a shebang of `./hello` has no extension). Program argv follows that path. Optional: if argv[1] is a file whose first line is `#!`, implied `-run`.

**Parser:** `parse_program` already skips blanks, `;`, and comments before `PROGRAM`/`MODULE`. A shebang is `#` at column 1 → `TOK_PREPROCESSOR`, which is an error today. Allow preprocessor tokens before the unit keyword:

- `#!…` — accept; **do not emit** (invalid C).
- Other leading `#include` / `#define` / `#if` — keep on the program node; emit at the top of generated C (and `.h` if they must precede `<stdint.h>`). That is the deferred feature-test-before-includes rule (`_GNU_SOURCE`). A `DEFINE` after the unit `.h` is still too late.

Lexer already slurps `#` at column 1; no new token.

**Cache (`-run` binaries):** hosted convenience in the wrapper, not in `modc`. Keep the executable under `${XDG_CACHE_HOME:-$HOME/.cache}/tmodc/` (not `/tmp`). Reuse when the cached binary still exists, the unit `.mc` is not newer (mtime or content hash), and compiler identity matches (`modc` version / build.number, `CC`, `TMODC_CFLAGS`). Key: hash of absolute path + compiler-id + cflags. First cut may hash only the main unit; later include imported `.mh` / `.h` (or rebuild if any sibling is newer) — a stale import with an unchanged script mtime is the main foot-gun. Write to a temp name then `mv`. `TMODC_NOCACHE=1` or `-run -B` forces a rebuild. `TMODC_KEEP` may print the cache path. Flight builds must not depend on a user cache.

**Not that slice:** `...` formals; changing `DEFINE`; making unary `env` without `-S` work on non-GNU.

## Future plan: module `tests`

**Status:** Design, 4 December 2026. **Not scheduled.** After item 29. The note is [`docs/test-framework.md`](docs/test-framework.md). A `tests` section on a module, run with `--test` as straight-line direct calls. The flight `.c` and the `.mh` omit the section. Power of 10 and MISRA C:2012 are the constraint on the generated runner.

## Stdlib: borrowed buffers (when designed)

**Not scheduled.** `tests/StringBuffer.mc` today `malloc`s / `realloc`s / owns `_data` — fine for hosted tests, not a flight/Wasm default.

When a real stdlib is designed, prefer **caller RAM**:

```
procedure TStringBuffer::init_at(ref b: TStringBuffer, buf: ^char, cap: integer)
```

- `require buf <> nil` and `cap > 0`; no `malloc` / `realloc`; append **fails** (bool or `assert`) at capacity.
- `free` of `_data` only if an optional hosted `init` set an owns-flag; `init_at` does not own.
- Same pattern for other containers: `ARRAY[N]`, or `init_at(p, n)`, never “grow until the heap says no.”

Hosted growing `StringBuffer` may remain for the compiler and Linux tests. Flight / `--pot` / wasm32 guests should not need `realloc`.

## Design Decisions (still in force)

See **`docs/language-report.md`** (prose) and **`docs/syntax-ebnf.md`** (full EBNF). Filenames use hyphens (no `_`; `syntax-ebnf.md` not `syntax.ebnf.md`). Former monolithic `docs/grammar.md` is a redirect; archive in `docs/grammar_working_notes.md`. Highlights:

- **`.mh` / `.h` split** — `.mh` for modc semantics (export table); `.h` for C ABI (`#include` in generated C). Same stem/path layout rule.
- **Import sources** — quoted `"stdio.h"` / `"symbols/foo.h"` = foreign; unquoted qualident (`symtab`, `fixtures.minimod`, `codegen.codegen_header`) = Mod-c module (0.24.5). Resolution relative to compiling unit directory; project-root `src/` search paths deferred. `import from "…"` / `import from M.N` = include-only, no symtab. `import * from …` = bulk `.mh` import (deferred). **Package path (Done 0.26.12.212)** — the unit qualident's last identifier is the unit name. An unquoted import is one directory file from that unit's package root (Language Report §3.1.1). **Type call (Done 0.26.12.212)** — `Ident(...)` on a declared type is `Ident::Ident(...)` (§8.3). The keyword `opaque` is not that call.
- **`HEADER` unit (Done 0.26.11.208)** — `header Name` … `end`. No parameters, no return type, no `BEGIN`. Prototypes only. No `.c` file. `-C` writes the `.h`. An `.mh` is written only with `-M` (**0.27.2.222**). No unit-entry export. `@module` still names the unit. See Language Report §3.1.
- **`EXTERN`** — prefix only; never a body in this unit; refines `IMPORT`.
- **`FORWARD`** — postfix on proc/func; **`type ident FORWARD`** incomplete types **Done (0.24.17.135)** (complete later in the same unit).
- **Blocks** — `extern … end` / `forward … end` **parked indefinitely (19 October 2026).** Per-line `extern`, postfix `forward`, and `type T forward` stay.
- **`CONST` declarations** — compile-time named constants (Pascal/Oberon); block-head with `VAR`, mid-block is `LET`. **`LET`** — runtime rebind lock (**Done 0.26.5.181**); through-writes legal (rule 2 / `REF` body). **No C `const` on LET locals (Done 0.26.5.183).** `@` of `LET` / declaration `CONST` illegal (**183**). Parameter **`CONST`** — deep read-only qualifier, separate from compile-time `CONST`. A bare formal's copy may be assigned (**Done 0.27.11.268**; §8.2). `ref` still forbids a bare-name assign. Unbound **`string`** = **`const ^char`**. A folded integer emits no C object (**0.27.7.243**). A character literal folds to the host int (**0.27.10.267**). A value that does not fold stays `static const`. Preprocessor constants use **`DEFINE`**.
- **`CONST` codegen** — **Done (0.27.7.243, item 19; character literal 0.27.10.267).** A folded integer has no C object in the `.c` or the `.h`. An ordinary use emits the integer. An exported folded integer is `export const Name complete N`. A character literal is that integer (`'\xff'` is -1). An enumeration constant stays its C name. A string, an array, a record, or a brace list stays `static const`. Integer fold for bounds remains `has_const_value` (0.24.8). C `#define` names are **`DEFINE`**.
- **`DEFINE` (Done 0.26.5.188; `=` required 0.27.1.216; imported spelling 0.29.2.304)** — `define Name = replacement` and `define Name(params) = replacement`. The `=` is required and is omitted from `#define`. A `(` with no space after the name selects the function-like arm. `#define` pass-through still does **not** enter the symbol table. An imported `define` keeps the macro text. A package qualident does not prefix that name (**0.29.2.304**). Feature-test macros stay `-D` on the Makefile. The 0.26.5.188 rest-of-line form is a parse error. See Language Report §4.1.1.
- **No user-facing `void`** — **`OPAQUE` implemented (13a):** TYPE RHS `opaque` / `^opaque` / `POINTER TO opaque` names an alias (`typedef void *Name`). **0.26.9.200:** `^opaque` and `POINTER TO opaque` are also type-specifiers (`void *`; `const ^opaque` is `const void *`). Bare `opaque` stays a TYPE RHS. Procedures have no result type.
- **Discard (13b Policy A — Done 0.24.15)** — `(expression)` as statement; bare call only when result type unknown; known results require `(f())` or use. C may lower with `(void)`.
- **`OPAQUE` vs `.mh` `opaque`** — source type constructor vs export completeness flag (same word, different grammars).
- **`STRUCT EXTENDS`** — Oberon-shaped record **layout** (single base at offset 0, unique field names, flat `c.x` in source); C lowering **option A** (`Parent base;`, emit `c.base.x` for parent fields). Synthetic `base` reserved **only on EXTENDS** types. Not class/vtable; **no hidden RTTI**. See Language Report §5.4.0. **13d Done (0.24.13)**; **by-value auto-upcast Done (0.24.16)**; **`p^.x` / `as` → `.base` / pointer·`REF` upcast Done (0.26.5.175)**; **Oberon `p.x` auto-deref Done (0.26.5.176)**; **`p[i]` peel + instance on `^T` Done (0.26.5.178)**; **`Type::m(p)` peel Done (0.26.5.179)**; **parent-chain methods Done (0.26.5.180)**.
- **`type_of_expr` / init inference (21a)** — **Done (0.24.14)**. Ternary/`? :` typing **Done (0.26.10.203)**. Brace-list inference **Done (0.27.8.254)**. A non-empty brace list whose elements share one static type is `array[N] of T`. A written `:` stays the type. A fixed array rejects a longer brace list (**0.29.1.288**). A string literal in a fixed `array[N] of char` must leave room for the trailing null. A shorter literal is copied with the null, and the rest is zero. A shorter brace list stays a C initializer. Language Report §5.4.
- **Bare `UNION`** — C overlapping members; `codegen_common_union_decl`; no EXTENDS; not language-level tagged unions. A nested struct is a named type used as a field type. An anonymous `union` … `end` promotes its members into the enclosing struct or union (**0.27.4.228**).
- **Arena** — linked chunks (pointer-stable); no whole-buffer `realloc` of live AST/symtab storage.
- **Portable builtins (Option A — Phase A Done 0.24.18; widths Done 0.26.5; import-bind / `.mh` widths Done 0.26.5.174; alias RHS / packs Done 0.26.8.194)** — Only `integer`, `cardinal`, `real`, `string` may be **bound once per compilation unit** via top-level `TYPE` **or** a named `.mh` import of that name. Unbound → defaults `int` / `unsigned int` / `float` / `const char *` (`cint`). Width forms **`integer N` / `cardinal N` / `real N`** are exact, RHS-only constructors (closed *N*); `.mh` type-spec may carry the same tail; **alias RHS** `export type integer complete integer 64`. Packs: `tests/fixtures/lp64`, `ilp32`. **Parked indefinitely (12 October 2026):** build-time defaults, until another architecture can prove `TMODC_ARCH`. Not C rank. See Language Report §5.5 / §10.1.
- **`RECURSIVE` (0.25.4 / 0.27.10.264)** — required on a **direct** self-call (same PROC/FUNC node as `enclosing_func`), and on every procedure or function in a cycle of named calls in the same unit. A function pointer, a callable field, and a call into another unit are not edges. The module entry has no tag. Review/lint flag for JPL rule 1.
- **`SIZEOF` (0.25.4)** — TMod-c type `integer`; C emit `((integer)sizeof(...))`. Not C `size_t`.
- **`COUNTOF` (0.26.9.198)** — `countof(designator | type)`; outermost bound of a complete fixed array; type `integer`; folded `((integer)N)`. `len` is an identifier. Pointers, scalars, `string`, and slices are errors. A written `array[0]` folds to 0 (**0.28.1.273**). A slice formal's `countof` is the hidden length (**0.27.1.219**). A bare slice variable's `countof` reads the struct length (**0.28.1.275**). A slice field's `countof` reads that same length (**0.28.1.283**). A call through a procedure variable or a callable field inserts that length (**0.27.10.265**). An imported array type folds, and an alias follows its target when that type is in scope (**0.27.9.260**). `import Alias` alone stays an error. Replaces interim **`LEN` (0.26.8.194)**. Not string length.
- **Generated C prelude (0.26.1 / 0.26.5)** — `<stdint.h>` `<stdbool.h>` `<assert.h>` only; `byte` = `uint8_t`; `#define nil ((void *)0)` / `#define NIL nil`. No automatic `<stddef.h>`. **0.26.5:** prelude and unit prototype live in the generated `.h`; `.c` includes `"Unit.h"`; `-C` writes a companion `.h`.
- **Name soft-miss** — **closed.** Calls **0.26.0**; types **0.26.1**.
- **Cyclic TMod-c `IMPORT`** — done (**0.27.12.271**). A `.mt` is the temporary export table. `-T` writes it. `--check-mt` compares and writes nothing. `--require-mt` makes a missing template a failure. See Language Report §3.2.
- **Identifiers ≤ 255 (0.26.3.170)** — lexer / `.mh` error if longer. Mangled `Owner__name` may be 512. See Language Report §2.2.
- **`.mh` type layouts (0.26.3.170 / 0.26.4 / 0.26.5.174 / 0.26.8.194)** — one physical line; field tail on `complete struct`/`union` / `extends`; method-type `complete function|procedure ( … ) [ : T ]`; type-spec may be `integer N` / `cardinal N` / `real N`, or an array (`Node[]`, `^Node[]`, `integer[4]`, `^array[] of Node`, **0.27.1.217**); **alias RHS** after `complete` (`export type integer complete integer 64`); whole-file reader; `DynBuf` writer; synthetic struct / `NODE_METHOD_TYPE` on import. See Language Report §3.2.

## TODO / Next Actions

Open work and the scratch notes are [Current Focus](#current-focus). `TODO-items-for-0.27.md` is retired. Finished items from **0.26** and earlier, and the promotes through **0.28.1.284**, are in `changelog.md`. `docs/project_bible.md` runs through the 30 December 2026 append for **306**. **265**, **267**, and the `.mt` plan are `docs/grok_report-20261125-2147.md`. **268** and **270** are `docs/grok_report-20261128-2026.md`. **271** is `docs/grok_report-20261201-2019.md`. **273** and **274** are `docs/grok_report-20261203-1909.md`. **275** through **284** are `docs/grok_report-20261207-2009.md`.

## Useful Commands

```bash
make
make CC=clang
make CC=tcc
make clean && make CC=clang test-all
make clean && make CC=tcc test-all

make test
make test2
make test3
make test-all

make version
make selfhost
make bootstrap
make promote

./bin/tmodc --help
./bin/tmodc -C input.mc
./bin/tmodc -C -d dir *.mc
./bin/tmodc -H input.mc
./bin/tmodc -M [file.mh]
./bin/tmodc -I dir input.mc
./bin/tmodc -a input.mc
```

## Archive

Closed releases and session notes are in `changelog.md`, `docs/project_bible.md`, and `docs/grok_report-*.md`. The latest session archive is `docs/grok_report-20261230-2315.md` (**0.29.2.306**). **0.28.1.273** and **0.28.1.274** are `docs/grok_report-20261203-1909.md`. Language prose is `docs/language-report.md`. The EBNF is `docs/syntax-ebnf.md`.
