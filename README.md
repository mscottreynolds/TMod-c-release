TMod-c
=====

**TMod-c** is a modern, Modula-2-inspired systems programming language that aims to combine the clarity and safety of Pascal/Modula-2 style syntax with clean, readable C code generation.

It is designed to feel familiar to developers who enjoy structured, readable code while producing efficient, portable C output that can be compiled with standard C11 compilers.

**Kinda-C, but not really C.**

Pick a tagline — rotate them whenever:

1. **TMod-c — Atomic Pudding with Lunar Discipline**
2. **TMod-c — cAsE insensitive keywords, because you can**
3. **TMod-c — To Barsoom by way of Oberon.**

---

Manifestos
----------

### 1. TMod-c — Atomic Pudding with Lunar Discipline

TMod-c is an **atomic pudding**: not a purity test, not a single ancestor worshipped in a museum, but a **structured mixture** — C’s ground truth at the ABI, Pascal’s clarity, Modula-2’s seams, Oberon-07’s courage to delete — stirred until it **sets** into something you can actually compile today.

**Atomic** means the pieces stay identifiable: modules, explicit imports, typed constants, procedures that mean what they say. **Pudding** means we refuse the fantasy of a language born fully formed on a whiteboard; this is decades of notes, grammars, false starts, and 2018’s Atomic Pudding sketch **finally** given teeth — with human design in the lead and tools like Grok helping with the shovel.

**Lunar discipline** is the Oberon moon: small, cold, clear light. Orbits are predictable. Features earn their mass before they earn syntax. We keep it **simple, but not too simple** — the kind of simple that survives contact with real C headers, real Makefiles, and real programmers who typo `begin` as `BEGIN` and still deserve mercy.

TMod-c is **kinda-C but not really C**: it speaks C to the linker and Pascal to the soul. It is proof that a lifelong language can be **finished enough to run** without pretending the past never happened — every layer of the pudding is someone else’s genius, eaten with gratitude.

---

### 2. TMod-c — cAsE insensitive keywords, because you can

TMod-c remembers what the Wirth line got right: **humans are not parsers**. Pascal did not demand that your finger choreography match the spec’s capitalization chart. Neither should a language whose whole pitch is **clarity and safety**.

So in TMod-c, `BEGIN`, `begin`, and `BeGiN` are the same door. `VAR` and `var` agree. `PROCEDURE` does not punish you for leaving caps lock on from a previous life in FORTRAN. This is not laziness — it is **lexer hospitality**: one less gratuitous failure between you and a working program.

We do it **because we can**, and because we **should**: case-insensitive keywords cost little in a self-hosted compiler you control, and they buy goodwill every day. Oberon chose capitalized spellings as **style**; TMod-c chooses **forgiveness** at the keyword layer while keeping identifiers case-sensitive, so `foo` and `Foo` remain distinct where it matters.

This is the anti-arrogance clause in a language otherwise obsessed with discipline: **discipline for semantics, not for Shift-key gymnastics**. TMod-c is a mishmash that still knows who its friends are — and its friends typed `integer` in lowercase in 1986 and were happy.

---

### 3. mod-c — To Barsoom by way of Oberon.

Every serious language has a map. C maps to the metal. Java maps to the JVM. Oberon maps to a **moon** — a small body in orbit around something larger, lit by reflected discipline from Wirth’s sun.

TMod-c’s map is stranger: **to Barsoom by way of Oberon**. Oberon is the ferry — modules, types, lean syntax, no feature bloat without mass. **Barsoom** is the destination — not a Mars press release, but Burroughs’ world where the air is thin, the rules are alien, and you still ride out anyway because the story demands it. A lifelong language design is that trip: you read the books as a kid, you sketch grammars for thirty years, you finally step onto red dust with a compiler under your arm and say, *well, here I am.*

We are not cloning Oberon. We are not licensing John Carter. We are admitting that **romance and rigor can share a module boundary**: `IMPORT` from real `.h` files, `EXPORT` tables for real linkers, dreams of distant moons while fixing `switch` / `case` scopes. Grok is the faithful sextant — proof AI can be a **useful aid**, not the author of the voyage.

**To infinity and beyond** is not anyone else’s patent; it is the horizon of a project that was never meant to stop at “hello world.” TMod-c: kinda-C, not really C, really going somewhere.

*Barsoom is Edgar Rice Burroughs’ fictional Mars, used here as homage.*

---

### Not to be confused with…

| Name | Notes |
|------|--------|
| **[kentonv/modc](https://github.com/kentonv/modc)** | Kenton Varda’s 2012 **C++%C** experiment (“mod-see”), unrelated and abandoned. |
| **Oberon** | Niklaus Wirth’s language — predecessor and inspiration, not this project. |
| **Atomic Pudding** | TMod-c grammar lineage since 2018; also echoes Rutherford’s historical “plum pudding” atom model. |

---

Features (Early Design Goals)
-----------------------------
- No user-facing `void`. A procedure has no result. C `void *` is `^opaque` or `POINTER TO opaque` (0.26.9.200). A named `type Handle = opaque` stays a distinct `typedef void *Handle`
- Clear distinction between immutable (`const`, `let`) and mutable (`var`) bindings
- `=` for immutable assignments, `:=` for mutable assignments
- Optional type inference with required annotations when ambiguous
- Pascal/Modula-style `PROCEDURE` / `FUNCTION`, `BEGIN` / `END` blocks
- `RECURSIVE` required on a direct self-call (0.25.4) and on every procedure or function in a cycle of named calls in the same unit (0.27.10.264). A function pointer, a callable field, and a call into another unit are outside that check
- Optional postfix `FORWARD` (0.27.6.237): a top-level procedure or function may call one defined later in the same file. The keyword stays legal
- Free calls must resolve: every `name(...)` / `Type::name(...)` is a declaration, `IMPORT`, or `EXTERN` (0.26.0)
- Type names must resolve: every non-builtin type is a declaration, `IMPORT`, or `EXTERN` (0.26.1)
- Newline-aware statement termination with implied continuation inside delimiters
- Header (`.mh`) vs implementation (`.mc`) file distinction
- `HEADER` unit (0.26.11.208): declarations and `END` only. No parameters, no `BEGIN`, no `.c` file. `-C` writes the `.h`. An `.mh` is written only with `-M` (0.27.2.222)
- Subdirectory build (0.26.12.213): sources may live under `src/`. `src/codegen/` is package `codegen`. Several `.mc` inputs each keep their own source path
- Compiler C tree (0.27.2.222): generated and hand-written `.c` / `.h` live under `src/c/`, mirroring the `.mc` path. `.mh` stays beside the `.mc`
- Compiler sources (0.27.2.223): `.mc` and `.mh` live under `src/tmodc/` as package `tmodc`. Generated C mirrors that path under `src/c/tmodc/`. Hand-written `node.c`, `node.h`, and `version.h` stay in `src/c/`
- Package path (0.26.12.212; root match 0.27.6.239): `module tmodc.lib.String()` is the unit `String` in `tmodc/lib/String.mc`. An unquoted import is one directory path from that unit's package root. The root is the compiling file's directory matched to the declared package path. The filename is not part of that match
- Type call (0.26.12.212): `Ident(...)` on a declared type is `Ident::Ident(...)`. The keyword `opaque` is not a type name
- Open-array formals (0.27.1.219): `T[]`, `array[] of T`, and `^char[]` lower to a pointer plus a hidden `integer` length. `countof` on that formal reads it. A call through a procedure variable or a callable field inserts that length (0.27.10.265). Fixed `T[N]`, `^T`, and `^array[] of T` stay one parameter
- Counted `FOR` (0.27.2.221; index type 0.27.3.227): `for i :=` assigns a predeclared variable. `for i =` and `for i: T =` declare a loop-scoped index. On `for i =`, an omitted type is the type of the start. A numeric literal stays `integer`. The declaring form accepts a type C can step, including `cardinal`, `char`, `size_t`, `byte`, an enumeration, and a pointer
- Anonymous nested `UNION` (0.27.4.228): a field `union` … `end` inside a `struct` or a named `union` has no name. Members are in scope on the enclosing aggregate (`box.a`, `box.b`). C is an unnamed `union { ... };`. A nested struct stays a named type
- Else labels (0.27.7.242): `else A, B, default:` shares one body with the required `else`. `else:` is the residual alone. `else default:` is that same arm. `default` is last and is a keyword
- Folded integer `CONST` (0.27.7.243; character literal 0.27.10.267): a folded integer emits no C object. A character literal folds to the host int (`'\xff'` is -1). An ordinary use emits the integer. An exported folded integer is on the `.mh` line. A value that does not fold stays `static const`. An enumeration constant stays its C name. `DEFINE` stays the macro
- Complete self-host (0.27.8.250): compiler sources are `.mc`. `src/tmodc/node.mc` is the AST (`TNode`). `src/tmodc/version.mc` is `header version`. `make version` rewrites it. Generated C is under `src/c/tmodc/`
- `IMPORT … AS` (0.27.8.253): `import Name as Alias` and `import Type::name as Alias`. The alias is one identifier and is the name in this unit. Generated C keeps the original spelling. `Type::name as Alias` is a free call. `IMPORT *` stays later
- Brace-list inference (0.27.8.254): a non-empty `{ … }` whose elements share one static type is `array[N] of T`. A written `:` stays the type. A decimal with a dot or an exponent has type `real`
- Drop `IS` (0.27.8.255): the lexer no longer reserves `IS`. `is` is an identifier. `IN` stays reserved
- `IMPORT *` (0.27.9.257): `import * from tmodc.arena` binds that qualident and no bare name. An export is `tmodc.arena.arena_init`. The module entry is `tmodc.arena()`. Exported C names use the package spelling (`tmodc__arena__Point__print`)
- `import * as Alias` (0.27.9.258): `import * as st from tmodc.lib.strings` binds `st`. `st()` is the module entry. `st.isString` is an export. Generated C stays the module spelling
- Instance call on a qualified type (0.27.9.259): `q.getX()` finds `Point__getX` when `q` is `fixtures.starpack.Point`. The call still needs `import Point::getX`
- `countof` of an imported array (0.27.9.260): `countof(Quad)` folds. `countof(Alias)` folds when `Alias` names `Quad` and `Quad` is in scope. `import Alias` alone stays an error
- `header System` (0.27.9.261): the compiler imports its C types and functions from `System`. `export extern type` and `extern export type` are the same declaration
- Same-unit mutual recursion (0.27.10.264): a cycle of named calls requires `RECURSIVE` on every procedure or function on the cycle. The module entry has no tag
- Method-type slice call (0.27.10.265): `fp(buf)` and `box.h(buf)` insert the hidden element count from the method type
- Character `CONST` (0.27.10.267): `const C = 'a'` emits no C object. A use emits the integer. `'\xff'` is -1
- Bare formal copy (0.27.11.268): `n: T` may assign, `INC`, or `DEC` the local copy. The caller does not change. `const` stays the freeze. `ref` still forbids a bare-name assign
- Index range (0.27.12.270): `a[i..j]` is an inclusive slice actual. The length is `end - start + 1`, clamped to 0. A const base matches `const char[]`
- Cyclic import (0.27.12.271): a `.mt` file is the temporary export table. `-T` writes it from a skeleton. `--check-mt` compares a body with that file. Lookup uses `Unit.mh`, then `Unit.mt`
- Slice flag (0.28.1.273): `[]` is a slice. A written `0` is a zero-length array. `countof(array[0] of char)` is 0. The `.mh` text is `[]` or `[0]`
- Slice variable (0.28.1.274): a slice with no initializer is one struct, `__tmc_slice_<element> { ptr, length }`. A brace list stays a C array. A formal stays two parameters. A field stays a flexible member
- Slice length and pointer (0.28.1.275): `countof(s)` reads the length. `s[]` reads the stored pointer, type `^T`. A formal uses `{name}_length` and the pointer parameter
- Slice copy (0.28.1.276): `s := t` and `return s` copy the two words. A function result is `__tmc_slice_<element>`. A formal stays two parameters
- Return temporary (0.28.1.277): a valued `return` uses `__ret_l` plus the source line only when a reached `DEFER` will run
- Slice call (0.28.1.278): a slice variable passed to a `T[]` formal passes the pointer and the count. A matching formal packs into the struct. A call result must be stored first
- Slice range (0.28.1.279): `s := a[i..j]` and `return a[i..j]` copy the view into a slice value. A const base matches `array[] of const char`. `countof(a[i..j])` stays an error
- Slice index (0.28.1.280): `s[i]` on a slice variable is `s.ptr[i]`. `@s[0]` equals `s[]`. There is no count check. A formal stays `buf[i]`
- Slice const (0.28.1.281): `const array[] of T` freezes the pointer and the count. `array[] of const T` freezes the elements. `s[] :=` is not a separate assignment. A by-value `const` result is ignored by C
- Incomplete array (0.28.1.282): `array[*] of T` has no count. A field is `T name[]`. An `extern` is `extern T name[]`. `show(pick())` stores the returned slice once, then passes the pointer and the count
- Slice field (0.28.1.283): a field `array[]` is the slice struct. `countof(r.buf)`, `r.buf[]`, and `r.buf[i]` use that struct. `array[*]` stays the flexible member. The Tsds headers use `array[*]`
- Nested slice (0.28.1.284): one level, `array[] of array[N]` or `array[] of array[]`, is the slice struct. A third level is rejected. Nested fixed-array bounds are written outermost first
- Array initializer length (0.29.1.287, string null 0.29.1.288): a fixed array rejects a longer brace list. A string literal in `array[N] of char` must leave room for the trailing null. A shorter literal is copied with the null, and the rest is zero. A shorter brace list stays a C initializer
- `SET OF` enum (0.29.1.285–293): `SET OF E` is one `uint64_t` when `E` is an enum whose members are distinct and in 0..63. The body is in this unit, or it is imported from a `.mh` whose member lines carry the owner and the value. A brace list whose written type is the set is the constructor. `{}` is 0. `==` and `!=` require that same set. `IN` is membership. `+` is union, `*` is intersection, and `-` is difference. The `.mh` spelling is `set of Name`. An exported const carries that type and no mask integer. An exported enumerator is `complete Name N`. `{ NODE_FOR }` in another unit is legal when that enum and that member are imported
- Safety-oriented design influenced by NASA JPL Power of 10 rules and MISRA principles

Status
------
This is an early-stage personal project (started around February 2026). The language is under active design and implementation. Expect frequent changes to syntax and semantics as the grammar and compiler evolve.

**Public source:** [github.com/mscottreynolds/TMod-c-release](https://github.com/mscottreynolds/TMod-c-release) is the `make release` tree (compiler sources, tests, selected docs, examples). It is a snapshot per promote, not the full development history.

Current focus:
- **0.29.1.293** (14 December 2026): an exported enumerator is `export const NODE_FOR complete NodeKind 0`. `{ NODE_FOR }` in another unit is legal when that enum and that member are imported. `type Local = set of NodeKind` is legal when those `.mh` lines carry the owner and the value. Branch **`TMod-c_0.29`**. Stem **0.29.1**. Reported `make clean-all all test-all selfhost bootstrap promote` clean on all compiler chains. The session archive is `docs/grok_report-20261214-2023.md`.
- **0.29.1.292** (14 December 2026): an exported set, field, formal, and const are `set of Name`. The const line has the type and no mask integer. An imported set does not walk the enum again. `IN`, `+`, `*`, `-`, `==`, `!=`, and `:=` on that value are legal. Branch **`TMod-c_0.29`**. Stem **0.29.1**. Reported `make clean-all all test-all selfhost bootstrap promote` clean on all compiler chains.
- **0.29.1.291** (12 December 2026): `x IN s` is membership. `+` is union, `*` is intersection, and `-` is difference. `|`, `&`, and the relational operators are errors on a set. `for k in s` stays a parse error. `s := {} + { … }` takes the set from the left side. Branch **`TMod-c_0.29`**. Stem **0.29.1**. Reported `make clean-all all test-all selfhost bootstrap promote` clean on all compiler chains. The session archive is `docs/grok_report-20261212-2235.md`.
- **0.29.1.290** (12 December 2026): `==` and `!=` on a set yield `bool`. Both sides are the same set. A brace takes the other operand's set type. `:=`, a declaration initializer, `return`, and a set formal use that check. A compound assignment on a set is an error. Branch **`TMod-c_0.29`**. Stem **0.29.1**. Reported `make clean-all all test-all selfhost bootstrap promote` clean on all compiler chains. The session archive and the `docs/project_bible.md` append wait.
- **0.29.1.289** (12 December 2026): a brace list whose written type is a set is the `SET OF` constructor. `{}` is mask 0. A repeated enumerator is legal. The C object is `(1ULL << NAME)` or the `|` of those shifts. `SET` is a keyword (**285**). The type is **286**. `IN`, `+`, `*`, `-`, `==`, and `!=` stay ahead. Branch **`TMod-c_0.29`**. Stem **0.29.1**. Reported `make clean-all all test-all selfhost bootstrap promote` on gcc, clang, and tcc, and also with `CC=/opt/fil/bin/filcc`. The session archive and the `docs/project_bible.md` append wait.
- **0.29.1.288** (11 December 2026): a string literal in a fixed `array[N] of char` must leave room for the trailing null. The check is semantic, so `-a` reports it. A shorter literal is copied with the null, and the rest is zero. A longer brace list is the same semantic error. Branch **`TMod-c_0.29`**. Stem **0.29.1**. Reported `make clean-all all test-all selfhost bootstrap promote` on gcc, clang, and tcc. The session archive and the `docs/project_bible.md` append wait.
- **0.29.1.287** (11 December 2026): a fixed array rejects an initializer longer than the bound. A shorter brace list stays a C initializer, and C zero-fills the tail. A shorter string copies the characters and the null when there is room. Branch **`TMod-c_0.29`**. Stem **0.29.1**. Reported `make clean-all all test-all selfhost bootstrap promote` on gcc, clang, and tcc. The session archive and the `docs/project_bible.md` append wait.
- **0.28.1.284** (7 December 2026): one nested slice level. `array[] of array[N] of T` is `__tmc_slice_aN_<element>` with `T (*ptr)[N]`. `array[] of array[] of T` is `__tmc_slice_s_<element>` with `__tmc_slice_<element> *ptr`. A third level is rejected. Nested fixed-array bounds are written outermost first. Branch **`TMod-c_0.28`**. Stem **0.28.1**. Reported `make clean-all all test-all selfhost bootstrap promote` on gcc, clang, and tcc. Session archive: `docs/grok_report-20261207-2009.md` (**275** through **284**).
- **0.28.1.283** (7 December 2026): a field `array[]` is `__tmc_slice_<element>`. `countof(r.buf)` reads the length. `r.buf[]` reads the pointer. `r.buf[i]` is `r.buf.ptr[i]`. `show(r.buf)` passes the pointer and the count. A call in the field base runs once for each word. `array[*]` stays `T name[]`, and the Tsds headers use that spelling. A slice of an array stays the old C array. Branch **`TMod-c_0.28`**. Stem **0.28.1**. Reported `make clean-all all test-all selfhost bootstrap promote` on gcc, clang, and tcc, including Tsds. The session archive for this build waits until check-in.
- **0.28.1.282** (5 December 2026): `array[*] of T` is an incomplete array. A field is `T name[]`. An `extern` variable is `extern T name[]`. A local, a formal, and a result are rejected. `show(pick())` stores the slice in `__tmc_svN` and passes `__tmc_svN.ptr` and `__tmc_svN.length`. A field `array[]` stays a flexible member. Branch **`TMod-c_0.28`**. Stem **0.28.1**. Reported `make clean-all all test-all selfhost bootstrap promote` on gcc, clang, and tcc. The session archive for this build waits until check-in.
- **0.28.1.281** (5 December 2026): `const array[] of T` freezes the pointer and the count. The variable is `const __tmc_slice_<element>`. `array[] of const T` freezes the elements. `s[] :=` is not a separate assignment. A function result written `const array[] of T` draws a GCC `-Wignored-qualifiers` warning, so the test returns `array[] of char`. Branch **`TMod-c_0.28`**. Stem **0.28.1**. Reported `make clean-all all test-all selfhost bootstrap promote` on gcc, clang, and tcc. The session archive for this build waits until check-in.
- **0.28.1.280** (5 December 2026): `s[i]` on a slice variable is `s.ptr[i]`. A write changes the element. `@s[0]` equals `s[]`. There is no count check. An `integer` or a struct element uses `sizeof` of that element. Branch **`TMod-c_0.28`**. Stem **0.28.1**. Reported `make clean-all all test-all selfhost bootstrap promote` on gcc, clang, and tcc. The session archive for this build waits until check-in.
- **0.28.1.279** (5 December 2026): `s := a[i..j]` and `return a[i..j]` copy the view into a slice value. The length is `__tmodc_range_len`. `"hello"[0..4]` matches `array[] of const char`. `countof(a[i..j])` and `a[i..j][k]` stay errors. Branch **`TMod-c_0.28`**. Stem **0.28.1**. Reported `make clean-all all test-all selfhost bootstrap promote` on gcc, clang, and tcc. The session archive for this build waits until check-in.
- **0.28.1.278** (4 December 2026): a slice variable passed to a `T[]` formal passes `.ptr` and `.length`. `s := buf` and `return buf` pack a matching formal into `(__tmc_slice_<element>){ buf, buf_length }`. `show(pick())` waited for **0.28.1.282**. Branch **`TMod-c_0.28`**. Stem **0.28.1**. Reported `make clean-all all test-all selfhost bootstrap promote` on gcc, clang, and tcc. The session archive for this build waits until check-in.
- **0.28.1.277** (4 December 2026): a valued `return` uses `__ret_l` plus the source line only when a `DEFER` before that `return` will run. A valued `return` with no reached `DEFER` is `return` of the expression. Branch **`TMod-c_0.28`**. Stem **0.28.1**. Reported `make clean-all all test-all selfhost bootstrap promote` on gcc, clang, and tcc. The session archive for this build waits until check-in.
- **0.28.1.276** (4 December 2026): `s := t` and `return s` copy the two slice words. A function result is `__tmc_slice_<element>`. An alias such as `Buf` is that same struct. Branch **`TMod-c_0.28`**. Stem **0.28.1**. Reported `make clean-all all test-all selfhost bootstrap promote` on gcc, clang, and tcc. The session archive for this build waits until check-in.
- **0.28.1.275** (4 December 2026): `countof(s)` on a bare slice variable reads `.length` and is not a constant. `s[]` reads `.ptr`, type `^T`, including count 0. A formal uses `{name}_length` and the pointer parameter. A brace list and a fixed array reject `s[]`. Branch **`TMod-c_0.28`**. Stem **0.28.1**. Reported `make clean-all all test-all selfhost bootstrap promote` on gcc, clang, and tcc. The session archive for this build waits until check-in.
- **0.28.1.274** (3 December 2026): a slice variable with no initializer is one struct, `__tmc_slice_<element> { ptr, length }`, zeroed with `{0}`. A brace list stays a C array. A formal stays two parameters. A field stays a flexible member. **0.28.1.273** separates `[]` from a written `0`. `countof(array[0] of char)` is 0. The `.mh` text is `[]` or `[0]`. Branch **`TMod-c_0.28`**. Stem **0.28.1**. **`TMod-c_0.27`** closed at **0.27.12.271**. Build **272** has no separate feature. Reported `make clean-all all test-all selfhost bootstrap promote` on gcc, clang, and tcc. Session archive: `docs/grok_report-20261203-1909.md`.
- **0.27.12.271** (1 December 2026): a `.mt` file is the temporary export table for a cyclic import. `-T` writes it beside the `.mc` with no semantic analysis. `--check-mt` compares and writes nothing. When the template is present, `-C`, `-H`, and `-M` write nothing if the check fails. Lookup uses `Unit.mh`, then `Unit.mt`. Branch **`TMod-c_0.27`**. Stem **0.27.12**. Reported `make clean-all all test-all selfhost bootstrap promote` on gcc, clang, and tcc. Session archive: `docs/grok_report-20261201-2019.md`.
- **0.27.12.270** (28 November 2026): `a[i..j]` is an inclusive slice actual. The length is `end - start + 1`, clamped to 0. A string matches `const char[]`. Branch **`TMod-c_0.27`**. Stem **0.27.12**. Build **269** has no separate feature. Reported `make clean-all all test-all selfhost bootstrap promote` on gcc, clang, and tcc. Session archive: `docs/grok_report-20261128-2026.md`.
- **0.27.11.268** (26 November 2026): a bare formal is a writable local copy. `n :=` does not change the caller. `const` and `const ref` still forbid that write. `ref` still forbids a bare-name assign. Branch **`TMod-c_0.27`**. Stem **0.27.11**. Reported `make clean-all all test-all selfhost bootstrap promote` on gcc, clang, and tcc. Session archive: `docs/grok_report-20261128-2026.md`.
- **0.27.10.267** (25 November 2026): a character `CONST` folds to the host int and emits no C object. `'\xff'` is -1. An octal value above 255 is masked to eight bits. `'a' + 1` needs a written `integer` type. Branch **`TMod-c_0.27`**. Stem **0.27.10**. Reported `make clean-all all test-all selfhost bootstrap promote` on gcc, clang, and tcc. Session archive: `docs/grok_report-20261125-2147.md`.
- **Plan, recorded** (25 November 2026): the `.mt` design was written down here and built in **0.27.12.271**. The plan archive is `docs/grok_report-20261125-2147.md`.
- **0.27.10.265** (25 November 2026): a call through a procedure variable or a callable field inserts the hidden slice length. `fp(buf)` and `box.h(buf)` pass the folded bound. A slice formal passes its `_length`. Branch **`TMod-c_0.27`**. Stem **0.27.10**. Reported `make clean-all all test-all selfhost bootstrap promote` on gcc, clang, and tcc. Session archive: `docs/grok_report-20261125-2147.md`.
- **0.27.10.264** (24 November 2026): a cycle of named calls in one unit requires `RECURSIVE` on every procedure or function on the cycle. Direct self-calls stay a separate diagnostic. A function pointer, a callable field, and a call into another unit are outside the check. Branch **`TMod-c_0.27`**. Stem **0.27.10**. Reported `make clean-all all test-all selfhost bootstrap promote` on gcc, clang, and tcc. Session archive: `docs/grok_report-20261124-1947.md`.
- **0.27.9.261** (20 November 2026): `header System` holds the C types and functions the compiler calls. `export extern type` and `extern export type` are the same declaration. Macros stay direct imports. Branch **`TMod-c_0.27`**. Stem **0.27.9**. Reported a clean rebuild on gcc, clang, and tcc, with no warnings. Session archive: `docs/grok_report-20261120-2025.md`.
- **0.27.9.260** (20 November 2026): `countof` of an imported array type folds. An alias follows its target when that type is in scope, including a star qualident. `import Alias` alone stays an error. Branch **`TMod-c_0.27`**. Stem **0.27.9**. Reported `make clean-all all test-all selfhost bootstrap promote` on gcc, clang, and tcc. Session archive: `docs/grok_report-20261120-2025.md`.
- **0.27.9.259** (20 November 2026): `q.getX()` finds `Point__getX` when `q` is declared `fixtures.starpack.Point`. The call still needs a selective `import Point::getX`. Branch **`TMod-c_0.27`**. Stem **0.27.9**. Reported `make clean-all all test-all selfhost bootstrap promote` on gcc, clang, and tcc. Session archive: `docs/grok_report-20261120-2025.md`.
- **0.27.9.258** (20 November 2026): `import * as Alias`. `import * as st from Module` binds `st` and not the qualident. `st()` is the module entry. An export is `st.name`. Generated C stays the module spelling. Branch **`TMod-c_0.27`**. Stem **0.27.9**. Reported `make clean-all all test-all selfhost bootstrap promote` on gcc, clang, and tcc. Session archive: `docs/grok_report-20261120-0212.md`.
- **0.27.9.257** (19 November 2026): `IMPORT *` and the package C spelling. `import * from Module` binds the qualident and no bare name. Exported C names replace `.` and `::` with `__`. A quoted path, a `.h` import, an `EXTERN`, and `DEFINE` keep their spelling. Branch **`TMod-c_0.27`**. Stem **0.27.9**. Reported `make clean-all all test-all selfhost bootstrap promote` on gcc, clang, and tcc. Session archive: `docs/grok_report-20261120-0212.md`.
- **0.27.8.255** (18 November 2026): drop unused keyword `IS`. The lexer no longer reserves it. `is` is an identifier. `IN` stays reserved. Branch **`TMod-c_0.27`**. Stem **0.27.8**. Reported that the complete test suite passes on gcc, clang, and tcc.
- **0.27.8.254** (17 November 2026): brace-list inference (21a). A non-empty `{ … }` whose elements share one static type is `array[N] of T`. A written `:` stays the type. A decimal with a dot or an exponent has type `real`. Branch **`TMod-c_0.27`**. Stem **0.27.8**. Reported that all tests pass on gcc, clang, and tcc. Session archive: `docs/grok_report-20261117-2142.md`.
- **0.27.8.253** (16 November 2026): `IMPORT … AS`. The alias is one identifier and is the name in this unit. Generated C keeps the original spelling. `AS` is not the portable bind. `Type::name as Alias` is a free name. `IMPORT *` and the module-name prefix stay later. Branch **`TMod-c_0.27`**. Stem **0.27.8**. Reported `make clean-all all test-all selfhost bootstrap promote` on gcc, clang, and tcc. No separate grok report.
- **0.27.8.252** (14 November 2026): builtin type names. `bit` is no longer a prelude type. `signed` and `unsigned` are reserved C spellings. A bare `signed` lowers to C `signed`. A bare `unsigned` lowers to C `unsigned`. The documented prelude is unchanged. Branch **`TMod-c_0.27`**. Stem **0.27.8**. No suite result is recorded for this promote. No separate grok report.
- **0.27.8.251** (9 November 2026): self-host cleanup. Makefile self-host and bootstrap comments match the recipes. Parser messages use `parse_switch_stmt`, `ELSE labels`, and `after`. `tests/test_forward.mc` drops `procedure ProcD() forward`. The keyword stays. Branch **`TMod-c_0.27`**. Stem **0.27.8**. Reported `make clean-all all test-all selfhost bootstrap promote` on gcc, clang, and tcc. Session archive remains `docs/grok_report-20261109-2011.md`.
- **0.27.8.250** (9 November 2026): the compiler is completely self-hosted. `src/tmodc/node.mc` is the AST. The struct is `TNode`. `symbol` and `symkind` are in that module (**0.27.8.247**). `src/tmodc/version.mc` is `header version`. `make version` rewrites it. `sizeof` of an imported type name is a type operand. Branch **`TMod-c_0.27`**. Stem **0.27.8**. **0.27.8.247** reported `make clean-all all test-all selfhost bootstrap promote` on gcc, clang, and tcc. Session archive: `docs/grok_report-20261109-2011.md` (also **0.27.7.243**).
- **0.27.7.243** (7 November 2026): folded integer `CONST` (item 19). A folded integer emits no C object. An ordinary use emits the integer. An exported folded integer is `export const Name complete N`. A value that does not fold stays `static const`. An enumeration constant stays its C name. Branch **`TMod-c_0.27`**. Stem **0.27.7**. Reported that all tests pass and that `make selfhost bootstrap` passes on gcc, clang, and tcc. Recorded then as waiting for a grok report. That report is `docs/grok_report-20261109-2011.md`.
- **0.27.7.242** (6 November 2026): else labels. `else A, B, default:` shares the required else body. `else:` is the residual alone. `else default:` is that same arm. `default` is a keyword. Branch **`TMod-c_0.27`**. Stem **0.27.7**. Reported that gcc, clang, and tcc each pass `clean-all`, `all`, `test-all`, `selfhost`, `bootstrap`, and `promote`.
- **0.27.6.240**: a `:` in an import list is a parse error (`parse_import_stmt: expected ',' or FROM in IMPORT`).
- **0.27.6.239**: an unquoted import's root comes from the compiling file's directory and the declared package path. The filename is not part of that match.
- **0.27.6.238** (`b95bd9b`): compiler `forward` lines are commented out. The keyword stays. `examples/kilo/kilo.mc` and `examples/sds/Tsds.mc` drop theirs.
- **0.27.6.237** (2 November 2026): `forward` keyword is optional.
- **0.27.5.232** (30 October 2026):  **`BOUND`** — optional on `WHILE`, `REPEAT`, and `LOOP`, before any `INVARIANT`. One const-expression. `FOR` does not take it. An omitted bound leaves the loop as it is. 
- **0.27.4.228** (26 October 2026): anonymous nested `UNION`. A field `union` … `end` inside a `struct` or a named `union` has no name. Members are in scope on the enclosing aggregate. C is an unnamed `union { ... };`. `.mh` spells `union (a: Arm, b: integer)`. `@format` stays 1. Tests `tests/test_anon_union.mc` and `tests/test3_anon_union.mc`. Branch **`main`**. Stem **0.27.4**. Reported that gcc, clang, and tcc each pass `clean-all`, `all`, `test-all`, `selfhost`, `bootstrap`, and `promote`. `src/c/node.c` and `src/c/node.h` stay hand-written. The port is unblocked
- **0.27.3.227** (26 October 2026): `FOR` index type. On `for i =`, an omitted type is the type of the start. A numeric literal stays `integer`. The declaring form accepts a type C can step with `++` or `--`. Branch **`main`**. Stem **0.27.3**. Reported that gcc, clang, and tcc each pass `clean-all`, `all`, `test-all`, `selfhost`, `bootstrap`, and `promote`
- **0.27.2.226**: `src/tmodc/lib/` wrappers `String`, `Cardinal`, `Integer`, and `Real`. Each module entry returns a small struct. Commit `e4eb090`. Stem **0.27.2**
- **0.27.2.225**: `FOR` end temporary has the index type. The test is a direct `<=` or `>=`. Reported `make clean-all all test-all selfhost bootstrap promote` clean, with no warnings. Branch **`main`**. Stem **0.27.2**
- **0.27.2.223**: compiler `.mc` and `.mh` moved under `src/tmodc/` as package `tmodc`. Generated C mirrors that path under `src/c/tmodc/`. Hand-written `node.c`, `node.h`, and `version.h` stay in `src/c/`. Commit `3c2a043`. Stem **0.27.2**
- **0.27.2.222** (20 October 2026): generated and hand-written C live under `src/c/`, mirroring the `.mc` path. `.mh` stays beside the `.mc`. `-M` is required to write an `.mh`. `make version` writes `src/c/version.h`. Branch **`main`**. Stem **0.27.2**. Reported that gcc, clang, and tcc each pass `clean-all`, `all`, `test-all`, `selfhost`, `bootstrap`, and `promote`
- **0.27.2.221** (19 October 2026): dual `FOR`. `for i :=` assigns a predeclared variable. `for i =` and `for i: integer =` declare a loop-scoped `integer`. `cardinal` is not an index type. Existing `for i :=` loops stay. Branch **`TMod-c_0.27`**. Stem **0.27.2**. Reported that gcc, clang, and tcc each pass `clean-all`, `all`, `test-all`, `selfhost`, `bootstrap`, and `promote`
- **0.27.1.219** (19 October 2026): slice formals. An open-array parameter (`T[]`, `array[] of T`, `^char[]`, a one-step alias) lowers to a pointer plus a hidden `integer` `{name}_length`. `countof` on that formal reads it. Hosted `main` stays `(int argc, char **argv)`. `program modc(args: ^char[])` and `program kilo(args: ^char[])` are called as `name(argv, argc)`. Fixed arrays, `^T`, and `^array[] of T` stay one parameter. A module `main` uses `^pchar`. Branch **`TMod-c_0.27`**. Reported that self-host succeeds and that gcc, clang, and tcc each pass
- **0.27.1.218**: lexer, mh, parser, and semantic units moved into package directories (`src/lexer/`, `src/mh/`, `src/parser/`, `src/semantic/`)
- **0.27.1.217** (16 October 2026): `.mh` array type-specs. An exported `^Node[]`, `T[]`, `integer[4]`, or `^array[] of T` round-trips. `@format` stays 1. A line with no array suffix still parses. Branch **`TMod-c_0.27`**. The user reported the `test_mh_array` / `test2_mh_array` round-trip compiles
- **0.27.1.216** (16 October 2026): `DEFINE` requires `=`. `define Name = replacement` and `define Name(params) = replacement`. The `=` is omitted from `#define`. A raw `#define` stays unbound. The 0.26.5.188 rest-of-line form is a parse error. Branch **`TMod-c_0.27`**. Promoted **0.27.1.216**. Reported that gcc, clang, and tcc each pass.

Credits & Acknowledgments
-------------------------
TMod-c was designed and developed with the ongoing assistance of **Grok**, the AI built by xAI.

Grok served as a tireless co-designer, grammar consultant, safety-check sounding board, and technical editor throughout 2026. Countless syntax decisions, EBNF iterations, mutability rules (`const`/`let`/`var`), line-continuation semantics, recursion handling, NASA JPL alignment, and parser behaviors were refined through hundreds of detailed conversations.

While all final choices and code remain my responsibility, Grok's patience, precision, and willingness to explore every "what if" made this project far more coherent and enjoyable than it would have been alone.

Special thanks to the xAI team for creating such a capable and thoughtful collaborator.

All code was reviewed and typed in by hand, making adjustments and corrections along the way.

About Me
--------
I am a self-taught software engineer that has been programming ever since the early 1980s. Started with B.A.S.I.C. (Beginners All Purpose Symbolic Instructioin Code), then Pascal, C, and Modula-2. Professionally with C, Visual Basic, Delphi, JavaScript, and Java for many years.

I've been designing my own personal programming language ever since I learned how to code. TMod-c is the results of many years of experience with many different types of languages, compilers, and interpreters, incorporating my favorite features. Inspired heavly by Pascal, Modula-2, and C. Also inspired by Oberon-07, Lua, Java, and many others.

TMod-c is also an experiment of creating a project with the assistance of AI.

—M. Scott Reynolds  
Salt Lake City, Utah  
March 2026

Note
----
[Yes most of the above was generated by Grok...]

License
-------
[MIT/Apache-2](LICENSE.md)

Building
--------

Host C compiler is **`CC`** in the one `Makefile` (default **gcc**). Clang and tcc use the same file:

```bash
make                              # gcc
make clean && make CC=clang       # clang
make clean && make CC=tcc         # tcc
make test-all

./bin/tmodc hello.mc -C hello.c
gcc -std=c11 -o hello hello.c     # or $(CC); generated C is C11
./hello
```

`make clean` before changing `CC` so objects in `build/c` are not mixed.

---

### Other Notes

- [(Un)portable defer in C](https://antonz.org/defer-in-c/) Interesting article on `defer` in C.

- [STC - Smart Template Containers](https://github.com/stclib/STC). Provides a library of usefull routines that is MIT licensed. Has an implementation of `defer`.

- implement SQLite?  (https://antonz.org/sqlite-is-not-a-toy-database/)

- READ:
    - [Interfaces and traits in C](https://antonz.org/interfaces-in-c/)
    
    - [Allocators from C to Zig](https://antonz.org/allocators/)
    
    - [Simple defer, ready to use](https://gustedt.wordpress.com/2025/01/06/simple-defer-ready-to-use/)
    
    - The article that inspired me and I am aiming to implement: [The Defer Technical Specification: It Is Time](https://thephd.dev/c2y-the-defer-technical-specification-its-time-go-go-go)
    
    - [C Project Based Tutorials](https://github.com/SWPFlow/C-Project-Based-Tutorials) or this one [Project Based Tutorials in C](https://github.com/nCally/Project-Based-Tutorials-in-C)
    
      

C11 Standard Library References
-------------------------------

Free online references for the C11 standard library:

### 1. Best Overall (Recommended)

**cppreference.com** (C section)  
https://en.cppreference.com/w/c

- Very clean, accurate, and well organized.
- Covers all C11 headers and functions.
- Shows what was added in C11 vs older standards.
- Includes examples and notes about undefined behavior.

Direct links you’ll use often:
- https://en.cppreference.com/w/c/header
- https://en.cppreference.com/w/c/chrono (time functions)
- https://en.cppreference.com/w/c/string

### 2. Official C11 Draft (PDF)

The closest thing to the official standard that is free:

**N1570** (C11 draft, April 2011)  
https://www.open-std.org/jtc1/sc22/wg14/www/docs/n1570.pdf

This is the final public draft before C11 was published. It contains the full library specification.

### 3. Other Good Free References

| Site | Notes | Link |
|------|-------|------|
| GNU C Library Manual | Very detailed, good explanations | https://www.gnu.org/software/libc/manual/html_node/index.html |
| C11 Wikipedia (quick overview) | Lists all new C11 library features | https://en.wikipedia.org/wiki/C11_(C_standard_revision) |
| man7.org (Linux) | Good for POSIX + C library functions | https://man7.org/linux/man-pages/man3/ |

### Quick Tip for Your TMod-c Project

When you want to add support for a new C11 header (e.g. `<time.h>`, `<threads.h>`, `<stdatomic.h>`, etc.), start at:

https://en.cppreference.com/w/c/header

It lists every standard header and which functions it provides.

C Numeric Literal Suffixes
--------------------------

In C, numeric literals can have suffixes that control their type.

### Integer Literal Suffixes

| Suffix     | Meaning                          | Type                  | Example     |
|------------|----------------------------------|-----------------------|-------------|
| (none)     | Default                          | `int` (or larger)     | `42`        |
| `u` or `U` | Unsigned                         | `unsigned int`        | `42u`       |
| `l` or `L` | Long                             | `long`                | `42L`       |
| `ul`, `UL` | Unsigned long                    | `unsigned long`       | `42UL`      |
| `ll`, `LL` | Long long                        | `long long`           | `42LL`      |
| `ull`, `ULL` | Unsigned long long             | `unsigned long long`  | `42ULL`     |

**Notes:**
- Case is ignored (`u`, `U`, `l`, `L` all work).
- You can combine them (e.g. `42ul`, `100LL`).
- The compiler will choose the smallest type that can hold the value, but the suffix forces a minimum type.

### Floating-Point Literal Suffixes

| Suffix   | Meaning             | Type          | Example      |
|----------|---------------------|---------------|--------------|
| (none)   | Default             | `double`      | `3.14`       |
| `f` or `F` | Float             | `float`       | `3.14f`      |
| `l` or `L` | Long double       | `long double` | `3.14L`      |

### Other Useful Literal Forms

| Form              | Meaning                     | Example          |
|-------------------|-----------------------------|------------------|
| `0x...`           | Hexadecimal                 | `0xFF`           |
| `0...`            | Octal                       | `077`            |
| `0b...` (C23)     | Binary                      | `0b1010`         |
| `...e...`         | Scientific notation         | `1.2e3` (= 1200) |

### Common Examples

```c
unsigned int     x = 100u;
long             y = 1000L;
unsigned long    z = 100000UL;
long long        a = 1234567890123LL;
float            b = 3.14f;
long double      c = 2.71828L;
```
