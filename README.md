TMod-c
=====

**TMod-c** is a modern, Modula-2-inspired systems programming language that aims to combine the clarity and safety of Pascal/Modula-2 style syntax with clean, readable C code generation.

It is designed to feel familiar to developers who enjoy structured, readable code while producing efficient, portable C output that can be compiled with any standard C11 compilers.

An experiment of creating a project with the assistance of AI.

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

Features
--------
- No user-facing `void`. A procedure has no result. C `void *` is `^opaque` or `POINTER TO opaque`. A named `type Handle = opaque` stays a distinct `typedef void *Handle`
- Clear distinction between immutable (`const`, `let`) and mutable (`var`) bindings
- `=` for immutable assignments, `:=` for mutable assignments
- Optional type inference with required annotations when ambiguous
- Pascal/Modula-style `PROCEDURE` / `FUNCTION`, `BEGIN` / `END` blocks
- `RECURSIVE` required on a direct self-call (0.25.4) and on every procedure or function in a cycle of named calls in the same unit. A function pointer, a callable field, and a call into another unit are outside that check
- `INFIX` (0.29.1.295): `p add q` is `p.add(q)` when the method is tagged `INFIX`. The declaration is an instance method with one formal after the receiver. The `.mh` line carries `infix`. A dotted call does not need the tag. The rung is below the shifts and above the comparisons
- Free calls must resolve: every `name(...)` / `Type::name(...)` is a declaration, `IMPORT`, or `EXTERN`
- Type names must resolve: every non-builtin type is a declaration, `IMPORT`, or `EXTERN`
- Newline-aware statement termination with implied continuation inside delimiters
- Header (`.mh`) vs implementation (`.mc`) file distinction
- `HEADER` unit: declarations and `END` only. No parameters, no `BEGIN`, no `.c` file. `-C` writes the `.h`. An `.mh` is written only with `-M`
- Subdirectory build: sources may live under `src/`. `src/codegen/` is package `codegen`. Several `.mc` inputs each keep their own source path
- Compiler C tree: generated and hand-written `.c` / `.h` live under `src/c/`, mirroring the `.mc` path. `.mh` stays beside the `.mc`
- Compiler sources: `.mc` and `.mh` live under `src/tmodc/` as package `tmodc`. Generated C mirrors that path under `src/c/tmodc/`
- Type call: `Ident(...)` on a declared type is `Ident::Ident(...)`. The keyword `opaque` is not a type name
- Open-array formals: `T[]`, `array[] of T`, and `^char[]` lower to a pointer plus a hidden `integer` length. `countof` on that formal reads it. A call through a procedure variable or a callable field inserts that length. Fixed `T[N]`, `^T`, and `^array[] of T` stay one parameter. A decayed `const` array parameter is one `const` on the pointer target. `char[]` stays `char *`
- Counted `FOR`: `for i :=` assigns a predeclared variable. `for i =` and `for i: T =` declare a loop-scoped index. On `for i =`, an omitted type is the type of the start. A numeric literal stays `integer`. The declaring form accepts a type C can step, including `cardinal`, `char`, `size_t`, `byte`, an enumeration, and a pointer
- Anonymous nested `UNION`: a field `union` … `end` inside a `struct` or a named `union` has no name. Members are in scope on the enclosing aggregate (`box.a`, `box.b`). C is an unnamed `union { ... };`. A nested struct stays a named type
- Switch statement ELSE labels: `else A, B, default:` shares one body with the required `else`. `else:` is the residual alone. `else default:` is that same arm. `default` is last and is a keyword
- Folded integer `CONST`: a folded integer emits no C object. A character literal folds to the host int (`'\xff'` is -1). An ordinary use emits the integer. An exported folded integer is on the `.mh` line. A value that does not fold stays `static const`. An enumeration constant stays its C name. `DEFINE` stays the macro
- Complete self-host: compiler sources are `.mc`. `src/tmodc/node.mc` is the AST (`TNode`). `src/tmodc/version.mc` is `header version`. `make version` rewrites it. Generated C is under `src/c/tmodc/`
- AST summary: after the tree, one line each for lines, bytes, tokens, nodes, symbols, and warnings. `-a` includes the symbols from semantic analysis. A tree with no generated C prints the same block. `-C` does not
- `IMPORT … AS`: `import Name as Alias` and `import Type::name as Alias`. The alias is one identifier and is the name in this unit. Generated C keeps the original spelling. `Type::name as Alias` is a free call.
- Brace-list inference: a non-empty `{ … }` whose elements share one static type is `array[N] of T`. A written `:` stays the type. A decimal with a dot or an exponent has type `real`
- `IMPORT *`: `import * from tmodc.arena` binds that qualident and no bare name. An export is `tmodc.arena.arena_init`. The module entry is `tmodc.arena()`. Exported C names use the package spelling (`tmodc__arena__Point__print`)
- `import * as Alias`: `import * as st from tmodc.lib.strings` binds `st`. `st()` is the module entry. `st.isString` is an export. Generated C stays the module spelling
- Instance call on a qualified type: `q.getX()` finds `Point__getX` when `q` is `fixtures.starpack.Point`. The call still needs `import Point::getX`
- `countof` of an imported array: `countof(Quad)` folds. `countof(Alias)` folds when `Alias` names `Quad` and `Quad` is in scope. `import Alias` alone stays an error
- `header System`: the compiler imports its C types and functions from `System`. `export extern type` and `extern export type` are the same declaration
- Same-unit mutual recursion: a cycle of named calls requires `RECURSIVE` on every procedure or function on the cycle. The module entry has no tag
- Method-type slice call: `fp(buf)` and `box.h(buf)` insert the hidden element count from the method type
- Character `CONST`: `const C = 'a'` emits no C object. A use emits the integer. `'\xff'` is -1
- Bare formal copy: `n: T` may assign, `INC`, or `DEC` the local copy. The caller does not change. `const` stays the freeze. `ref` still forbids a bare-name assign
- Index range: `a[i..j]` is an inclusive slice actual. `a[i..<j]` is half-open. The length is `__tmodc_range_len`, clamped to 0. A const base matches `const char[]`
- Omitted range end: `a[i..]` is `a[i..countof(a) - 1]`. `a[..]` is `a[0..countof(a) - 1]`. A string literal, a complete `array[N]`, a slice, and a call that returns a slice may omit the end. A `string` variable, `^T`, and `array[*]` are errors. `a[]` stays the stored pointer. `a[..j]` and `a[i..<]` are parse errors
- Cyclic import: a `.mt` file is the temporary export table. `-T` writes it from a skeleton. `--check-mt` compares a body with that file. Lookup uses `Unit.mh`, then `Unit.mt`
- Slice flag: `[]` is a slice. A written `0` is a zero-length array. `countof(array[0] of char)` is 0. The `.mh` text is `[]` or `[0]`
- Slice variable: a slice with no initializer is one struct, `__tmc_slice_<element> { ptr, length }`. A brace list stays a C array. A formal stays two parameters. A field stays a flexible member
- Slice length and pointer: `countof(s)` reads the length. `s[]` reads the stored pointer, type `^T`. A formal uses `{name}_length` and the pointer parameter
- Slice copy: `s := t` and `return s` copy the two words. A function result is `__tmc_slice_<element>`. A formal stays two parameters
- Whole array slice: `s := nums` and `return nums`, when `nums` is a name of `array[N] of T`, build `{ name, N }`. `array[0]` passes count 0. A const array matches `array[] of const T`
- Slice of a slice: `s[i..j]` on a slice value copies that view. The length is `__tmodc_range_len` and is not checked against `countof(s)`. A call used as the base runs once
- Local slice: a returned slice must not point at an automatic array of this function. `s := buf[i..j]` inside the function is kept. A later copy from a file-scope array, a formal, or a string clears the mark
- Longer slice lifetime: a copy into a variable outside the storing block is rejected. `keep(buf)` is rejected when that procedure stores a slice formal outside its body. `keep(file_word)` stays legal
- Return temporary: a valued `return` uses `__ret_l` plus the source line only when a reached `DEFER` will run
- Slice call: a slice variable passed to a `T[]` formal passes the pointer and the count. A matching formal packs into the struct. A call result must be stored first
- Slice range: `s := a[i..j]` and `return a[i..j]` copy the view into a slice value. A const base matches `array[] of const char`. `countof(a[i..j])` stays an error
- Slice index: `s[i]` on a slice variable is `s.ptr[i]`. `@s[0]` equals `s[]`. There is no count check. A formal stays `buf[i]`
- Slice const: `const array[] of T` freezes the pointer and the count. `array[] of const T` freezes the elements. `s[] :=` is not a separate assignment. A by-value `const` result is ignored by C
- Incomplete array: `array[*] of T` has no count. A field is `T name[]`. An `extern` is `extern T name[]`. `show(pick())` stores the returned slice once, then passes the pointer and the count
- Slice field: a field `array[]` is the slice struct. `countof(r.buf)`, `r.buf[]`, and `r.buf[i]` use that struct. `array[*]` stays the flexible member. The Tsds headers use `array[*]`
- Nested slice: one level, `array[] of array[N]` or `array[] of array[]`, is the slice struct. A third level is rejected. Nested fixed-array bounds are written outermost first
- Array initializer length: a fixed array rejects a longer brace list. A string literal in `array[N] of char` must leave room for the trailing null. A shorter literal is copied with the null, and the rest is zero. A shorter brace list stays a C initializer
- `SET OF` enum: `SET OF E` is one `uint64_t` when `E` is an enum whose members are distinct and in 0..63. The body is in this unit, or it is imported from a `.mh` whose member lines carry the owner and the value. A brace list whose written type is the set is the constructor. `{}` is 0. `==` and `!=` require that same set. `IN` is membership. `+` is union, `*` is intersection, and `-` is difference. The `.mh` spelling is `set of Name`. An exported const carries that type and no mask integer. An exported enumerator is `complete Name N`. `{ NODE_FOR }` in another unit is legal when that enum and that member are imported
- Safety-oriented design influenced by NASA JPL Power of 10 rules and MISRA principles

Status
------
This is an early-stage personal project and of working with AI on a project (started around February 2026). The language is under active design and implementation. Expect frequent changes to syntax and semantics as the grammar and compiler evolve.

**Public source:** [github.com/mscottreynolds/TMod-c-release](https://github.com/mscottreynolds/TMod-c-release) is the `make release` tree (compiler sources, tests, selected docs, examples). It is a snapshot per promote, not the full development history.

Current focus:
- **0.29.2.307** (31 December 2026): a first formal written `^Owner` is an instance method. `p.add(…)` passes the pointer. A `Point` value is an error. A child reaches `Parent::m(self: ^Parent)` through `.base`. `var self: ^Parent` on a child is an error. `INFIX` accepts the formal. Branch **`TMod-c_0.29`**. Stem **0.29.2**. Reported `make clean-all all test-all selfhost bootstrap promote` clean on all compiler chains. The session archive is `docs/grok_report-20261231-1828.md`.
- **0.29.2.306** (30 December 2026): a plain `-M` writes the `.mh` beside the `.mc`. `-d` and `-b` apply to `.c` and `.h`. An explicit `-M path` writes that copy. `-I directory` searches for a missing `.mh`, at most 16 directories. `header System` exports `pcchar`, `stdin`, `stdout`, and `stderr`. Branch **`TMod-c_0.29`**. Stem **0.29.2**. Reported `make clean-all all test-all selfhost bootstrap promote` clean on all compiler chains. The session archive is `docs/grok_report-20261230-2315.md`.
- **0.29.2.305** (26 December 2026): an unused local warns by default. An unused parameter warns when `--unused-parameter` or `-Wunused-parameter` is passed. A call through a local counts as a read. Branch **`TMod-c_0.29`**. Stem **0.29.2**. Reported `make clean-all all test-all selfhost bootstrap promote` clean on all compiler chains. The session archive is `docs/grok_report-20261226-1530.md`.
- **0.29.2.304** (26 December 2026): an imported `define` keeps the macro text. `INTEGER_MAX` stays `INTEGER_MAX`, not `tmodc__tmodc__INTEGER_MAX`. Branch **`TMod-c_0.29`**. Stem **0.29.2**. The suite line is the **305** promote. The session archive is `docs/grok_report-20261226-1530.md`.
- **0.29.2.303** (25 December 2026): a decayed array parameter is one `const` on the pointer target. `const char[]` is `const char *`. `char[]` stays `char *`. `VAR` and `REF` are unchanged. Test formats match `integer`, `sizeof`, `time_t`, and `unsigned long long`. Branch **`TMod-c_0.29`**. Stem **0.29.2**. Reported `make clean-all all test-all selfhost bootstrap promote` clean on all compiler chains. The session archive and `docs/project_bible.md` are deferred.
- **0.29.2.302** (24 December 2026): after the AST, the compiler prints lines, bytes, tokens, nodes, symbols, and warnings. `-a` counts the symbols. A tree with no generated C prints the same block. Branch **`TMod-c_0.29`**. Stem **0.29.2**. Reported `make clean-all all test-all selfhost bootstrap promote` clean on all compiler chains. The session archive is `docs/grok_report-20261224-2205.md`.
- **0.29.2.301** (24 December 2026): `a[i..<j]` is a half-open slice. `a[i..]` and `a[..]` take the last element as the inclusive end. `a[]` stays the stored pointer. Branch **`TMod-c_0.29`**. Stem **0.29.2**. Reported `make clean-all all test-all selfhost bootstrap promote` clean on all compiler chains. The session archive is `docs/grok_report-20261224-1635.md`.
- **0.29.2.300** (23 December 2026): a slice copied into a longer-lived variable is rejected. `keep(buf)` is rejected when `keep` stores a slice formal outside its body. `keep(file_word)` stays legal. Branch **`TMod-c_0.29`**. Stem **0.29.2**. Reported `make clean-all all test-all selfhost bootstrap promote` clean on all compiler chains. The session archive is `docs/grok_report-20261223-1431.md`.
- **0.29.2.299** (23 December 2026): a returned slice must not point at an automatic array of this function. `s := buf[i..j]` inside the function is kept. A call is rejected when the receiver or any argument points into this frame. Branch **`TMod-c_0.29`**. Stem **0.29.2**. Reported `make clean-all all test-all selfhost bootstrap promote` clean on all compiler chains. The session archive is `docs/grok_report-20261223-1431.md`.
- **0.29.2.298** (21 December 2026): `s[i..j]` on a slice value copies that view. The length is not checked against `countof(s)`. A call used as the base runs once. `const` on the slice does not freeze the elements. Branch **`TMod-c_0.29`**. Stem **0.29.2**. Reported `make clean-all all test-all selfhost bootstrap promote` clean on all compiler chains, and also with `CC=/opt/zig/zig cc`. The session archive is `docs/grok_report-20261223-1431.md`.
- **0.29.2.296** (19 December 2026): `s := nums` and `return nums`, when `nums` is a name of `array[N] of T`, build `{ name, N }`. `array[0]` passes count 0. A const array matches `array[] of const T`. A field, an index, `^T`, `string`, and `array[*]` stay rejected. Branch **`TMod-c_0.29`**. Stem **0.29.2**. Reported `make clean-all all test-all selfhost bootstrap promote` clean on all compiler chains. The session archive is `docs/grok_report-20261223-1431.md`.
- **0.29.1.295** (18 December 2026): `p add q` is `p.add(q)` when the completing declaration is tagged `INFIX`. The method is an instance method with one formal after the receiver. The `.mh` line is `export infix function Point__add complete instance Point (...)`. A dotted call does not need the tag. Branch **`TMod-c_0.29`**. Stem **0.29.1**. Reported `make clean-all all test-all selfhost bootstrap promote` clean on all compiler chains. The session archive is `docs/grok_report-20261218-2213.md`.
- **0.29.1.293** (14 December 2026): an exported enumerator is `export const NODE_FOR complete NodeKind 0`. `{ NODE_FOR }` in another unit is legal when that enum and that member are imported. `type Local = set of NodeKind` is legal when those `.mh` lines carry the owner and the value. Branch **`TMod-c_0.29`**. Stem **0.29.1**. Reported `make clean-all all test-all selfhost bootstrap promote` clean on all compiler chains. The session archive is `docs/grok_report-20261214-2023.md`.
- **0.29.1.292** (14 December 2026): an exported set, field, formal, and const are `set of Name`. The const line has the type and no mask integer. An imported set does not walk the enum again. `IN`, `+`, `*`, `-`, `==`, `!=`, and `:=` on that value are legal. Branch **`TMod-c_0.29`**. Stem **0.29.1**. Reported `make clean-all all test-all selfhost bootstrap promote` clean on all compiler chains.
- **0.29.1.291** (12 December 2026): `x IN s` is membership. `+` is union, `*` is intersection, and `-` is difference. `|`, `&`, and the relational operators are errors on a set. `for k in s` stays a parse error. `s := {} + { … }` takes the set from the left side. Branch **`TMod-c_0.29`**. Stem **0.29.1**. Reported `make clean-all all test-all selfhost bootstrap promote` clean on all compiler chains. The session archive is `docs/grok_report-20261212-2235.md`.
- **0.29.1.290** (12 December 2026): `==` and `!=` on a set yield `bool`. Both sides are the same set. A brace takes the other operand's set type. `:=`, a declaration initializer, `return`, and a set formal use that check. A compound assignment on a set is an error. Branch **`TMod-c_0.29`**. Stem **0.29.1**. Reported `make clean-all all test-all selfhost bootstrap promote` clean on all compiler chains. The session archive and the `docs/project_bible.md` append wait.
- **0.29.1.289** (12 December 2026): a brace list whose written type is a set is the `SET OF` constructor. `{}` is mask 0. A repeated enumerator is legal. The C object is `(1ULL << NAME)` or the `|` of those shifts. `SET` is a keyword (**285**). The type is **286**. `IN`, `+`, `*`, `-`, `==`, and `!=` stay ahead. Branch **`TMod-c_0.29`**. Stem **0.29.1**. Reported `make clean-all all test-all selfhost bootstrap promote` on gcc, clang, and tcc, and also with `CC=/opt/fil/bin/filcc`. The session archive and the `docs/project_bible.md` append wait.
- **0.29.1.288** (11 December 2026): a string literal in a fixed `array[N] of char` must leave room for the trailing null. The check is semantic, so `-a` reports it. A shorter literal is copied with the null, and the rest is zero. A longer brace list is the same semantic error. Branch **`TMod-c_0.29`**. Stem **0.29.1**. Reported `make clean-all all test-all selfhost bootstrap promote` on gcc, clang, and tcc. The session archive and the `docs/project_bible.md` append wait.
- **0.29.1.287** (11 December 2026): a fixed array rejects an initializer longer than the bound. A shorter brace list stays a C initializer, and C zero-fills the tail. A shorter string copies the characters and the null when there is room. Branch **`TMod-c_0.29`**. Stem **0.29.1**. Reported `make clean-all all test-all selfhost bootstrap promote` on gcc, clang, and tcc. The session archive and the `docs/project_bible.md` append wait.

Credits & Acknowledgments
-------------------------
TMod-c was designed and developed with the ongoing assistance of **Grok**, the AI built by xAI.

Grok served as a tireless co-designer, grammar consultant, safety-check sounding board, and technical editor throughout 2026. Countless syntax decisions, EBNF iterations, mutability rules (`const`/`let`/`var`), line-continuation semantics, recursion handling, NASA JPL alignment, and parser behaviors were refined through hundreds of detailed conversations.

While all final choices and code remain my responsibility, Grok's patience, precision, and willingness to explore every "what if" made this project far more coherent and enjoyable than it would have been alone.

Special thanks to the xAI team for creating such a capable and thoughtful collaborator.

All code was reviewed and typed in by hand (no copy-and-paste), making adjustments and corrections along the way.

About Me
--------
I am a self-taught software engineer that has been programming ever since the early 1980s. Started with BASIC, then Pascal, C, and Modula-2. Professionally with C, Visual Basic, Delphi, JavaScript, and Java for many years.

I've been designing my own personal programming language ever since I learned how to code. TMod-c is the results of many years of experience with many different types of languages, compilers, and interpreters, incorporating my favorite features. Inspired heavly by Pascal, Modula-2, and C. Also inspired by Oberon-07, Lua, Java, and many others.

TMod-c is also an experiment of creating a project with the assistance of AI.

—M. Scott Reynolds  
Salt Lake City, Utah  
March 2026

Note
----
Most of the documentation was generated by Grok.

License
-------
[MIT/Apache-2](LICENSE.md)

Building
--------

TMod-c compiles using C11 standards without any dependencies. Compiler chains regularily tested include `gcc`, `clang`, and `tcc`. Compiler flags include `-std=c11 -pedantic-errors -Wall -Wextra -Wconversion -O2` and compiles with any warnings or errors.

Host C compiler is **`CC`** in the one `Makefile` (default **gcc**). Clang and tcc use the same file:

```bash
make help                         # To list options.
make                              # gcc (default)
make clean && make CC=clang       # clang
make clean && make CC=tcc         # tcc
make test-all					  # Compile and run all tests.

./bin/tmodc hello.mc -C hello.c
gcc -std=c11 -o hello hello.c     # or $(CC); generated C is C11
./hello
```

`make clean` before changing `CC` so objects in `build/c` are not mixed.

Install
---
To install to `/usr/local/tmodc`, from the source directory containing `Makefile`:

```bash
make dist
sudo make INSTALL_DIR=/usr/local/tmodc install
/usr/local/tmodc/tmodc -v
```

Default install directory is `/opt/tmodc/`

Uninstall
---
To uninstall from `/usr/local/tmodc`, from the source directory containing `Makefile`:

```bash
sudo make INSTALL_DIR=/usr/local/tmodc uninstall
```
