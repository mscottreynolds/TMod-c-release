# TMod-c Language Report (Draft)

**Status:** Living draft — Wirth-style language report.  
**Version alignment:** Compiler **0.28.1** (see `CURRENT.md` for implementation status).  
**Last updated:** 7 December 2026  

**Author:** M. Scott Reynolds  

**Purpose:** Define the **TMod-c** programming language: informal rules and semantics, bottom-up.  
**Formal syntax:** Complete EBNF is **only** in [`syntax-ebnf.md`](syntax-ebnf.md).  
**Not this document:** Build numbers, test status, session diaries — see `CURRENT.md`, `changelog.md`, `docs/grok_report-*.md`, `docs/project_bible.md`.

> **Draft policy:** Rules marked *Implemented* are intended to match the current compiler. Rules marked *Planned* are language intent; the compiler may not enforce them yet. When prose and EBNF disagree, fix both; prefer explicit update over silent drift.

**Public name:** **TMod-c** (TYPE compiler). **Mod-c** / `modc` are legacy names during transition. Target binary: **`tmodc`**; system ABI module: **`tmodc.mc`** / **`tmodc.h`**.

This report is **not** a programmer’s tutorial. It is a concise reference for programmers, implementors, and manual writers — the same role as Wirth’s Oberon report. What remains unsaid is mostly left so intentionally. Examples show the **look** of the language; they are not complete programs unless labelled as such. The expected reader already programs in **C** (and may know Pascal or Oberon). Comments marked `(* C: … *)` are a lowering hint, not TMod-c syntax.

---

## Table of contents

1. [Introduction and model](#1-introduction-and-model)  
2. [Notation and vocabulary](#2-notation-and-vocabulary)  
3. [Compilation units and modules](#3-compilation-units-and-modules)  
4. [Declarations](#4-declarations)  
5. [Types](#5-types)  
6. [Expressions and designators](#6-expressions-and-designators)  
7. [Statements](#7-statements) ([§7.5 Design by contract](#75-design-by-contract-dbc-implemented-core))  
8. [Procedures, functions, and parameters](#8-procedures-functions-and-parameters)  
9. [Storage, ownership, and memory](#9-storage-ownership-and-memory)  
10. [Builtins and standard facilities](#10-builtins-and-standard-facilities)  
11. [C lowering and interop](#11-c-lowering-and-interop)  
12. [Complete syntax](#12-complete-syntax)  
13. [Document map](#13-document-map)  

---

## 1. Introduction and model

TMod-c is a **statically typed** language in the Pascal / Modula-2 / Oberon family, with selected modern conveniences, that **compiles to C11**. It is aimed at readable, reviewable systems and compiler construction code — not at replacing C’s entire ecosystem.

A compilation unit is a finite sequence of **lexical symbols** (identifiers, numbers, strings, operators, keywords, comments). The compiler emits ordinary C; the linker sees a `.c` / `.h` pair, never `.mh`.

**Example** (complete program):

```mod-c
program Hello()

import printf from "stdio.h"

begin
	printf("Hello, TMod-c\n")
end
```

`(* C: #include "Hello.h"; int main-shaped unit Hello(void) that calls printf. *)`

### 1.1 Design principles

| Principle | Meaning |
|-----------|---------|
| **Clarity over cleverness** | Assignments are statements only; control flow is explicit (`begin`…`end`, required `ELSE` in `SWITCH`, …). |
| **Simple but not too simple** | Small surface language; hard problems (ownership, modules) get short explicit rules rather than hidden runtime magic. |
| **No mandatory GC** | Default model is explicit allocation, `defer`, and arenas — not a tracing collector. |
| **No hidden allocations (policy)** | Standard library and builtins that allocate must make **who owns / who frees** obvious. |
| **Plan mutability** | Mutable locals (`VAR`) are declared at the **beginning of a block**; immutable bindings (`LET`) may bind when the value is known. |
| **Contracts, not comments** | `REQUIRE` / `ENSURE` / loop `INVARIANT` are executable Design by Contract (§7.5). They lower to C `assert`. |
| **Lower to ordinary C** | Generated code links as normal C; no required heavy runtime for the core language. |

### 1.2 What TMod-c is not

- Not a beginner tutorial.  
- Not classic Oberon System (no mandatory GC heap).  
- Not “C with different braces” — modules, `EXPORT` / `.mh`, and declaration style are first-class.

### 1.3 Source and product files

| Kind | Extension | Role |
|------|-----------|------|
| Author source | `.mc` | Only files programmers edit for TMod-c code |
| Generated C | `.c`, `.h` | Input to the host C compiler |
| Export table | `.mh` | Machine-readable exports for **modc** / **tmodc** (not hand-authored) |

The `PROGRAM` or `MODULE` name must match the output stem (`Hello.mc` → `Hello.c` / `Hello.h`, unit `Hello`).

---

## 2. Notation and vocabulary

### 2.1 Syntax notation

Productions use **Wirth EBNF** as in [`syntax-ebnf.md`](syntax-ebnf.md):

- `"X"` — terminal  
- `name` — nonterminal  
- `[ X ]` — optional  
- `{ X }` — zero or more  
- `X | Y` — alternative  
- `( X )` — grouping  

Illustrative fragments in this report are **non-normative** if they disagree with the syntax document.

### 2.2 Keywords and identifiers

- **Keywords** are **case-insensitive** (`IF`, `if`, `If`).  
- **Identifiers** are **case-sensitive** (`MyVar` ≠ `myvar`).  
- **Length *Implemented (0.26.3.170)*** — an identifier is at most **255** characters. Longer is a compile-time error (lexer / `.mh` reader). A mangled C name may be 512. That budget covers `Owner__name` and a package-mangled export (`tmodc__arena__Point__print`, §3.2). Those spellings are not source identifiers.  
- Full keyword list: EBNF production `keyword`.
- `default` is a keyword (**0.27.7.242**). It marks the residual on an else arm (§7.1).

**Examples:**

```
x    scan    TModc    getSymbol    firstLetter
IF    if    If          (* same keyword *)
Point    point          (* distinct identifiers *)
```

### 2.3 Numbers, strings, and comments

Integers are decimal digit sequences. Reals contain a decimal point. Strings use `"…"`. Character literals use `'x'`. Escapes follow C (`'\n'`, `'\x1b'` = two hex digits, octal `'\033'`). *Char `\x` implemented 0.26.5.186.*

**Examples:**

```
1987
12.3
4.567E8
"TMod-c"
"Don't worry"
'A'
'\x1b'
"\x1b[2J"
```

Comments: `//` to end of line, or `(* … *)` / `(** … *)`. They may appear between symbols. They do not affect meaning. A `(** … *)` doc comment is copied into the generated C. When a procedure body is emitted later than its place in the source, or when the comment sits above the program or module `begin`, that comment is emitted with the body (**0.27.6.237**). An ordinary `(* … *)` comment is not.

```mod-c
var n: integer = 1    // working set
(* block comment *)
```

### 2.4 Layout and end-of-statement *Implemented (core)*

- Prefer **one statement per line**.  
- **`;`** separates multiple statements on one line.  
- **Indentation is not significant.**  
- Newlines end statements except for continuations (trailing operators, open brackets, trailing commas in declaration lists, `IMPORT … FROM`, explicit `\`, etc.).

**Examples:**

```mod-c
x := 1
y := 2; z := 3
s := a +
     b            (* continuation after trailing operator *)
```

---

## 3. Compilation units and modules

### 3.1 Programs, modules, and headers

A compilation unit is a **`PROGRAM`**, a **`MODULE`**, or a **`HEADER`**. A program or a module has a declaration sequence and a body. A header has a declaration sequence and `END`, and no `BEGIN`. Exact productions: `program-unit`, `module-unit`, `header-unit` in the syntax document.

A **program** is the application entry. A **module** is a compilable collection of declarations (and an optional body) meant to be imported. A **header** is that declaration list with no entry function. It takes no parameters and has no return type. The source is `header Name`, not `header Name()`. `-C` writes the `.h` and does not write a `.c` file. An `.mh` is written only with `-M` (0.27.2.222).

**Examples:**

```mod-c
program kilo(args: ^char[]): integer
begin
	var argc: integer = countof(args)
end kilo

program Demo(argc: integer, argv: ^char[])
begin
	(* … *)
end Demo

module Counters()
	export type TCounter = struct
		n: integer
	end
	export procedure bump(ref c: TCounter)
	begin
		c.n := c.n + 1
	end bump
begin
end Counters

header tmodc
	export type int8 = int8_t
	export procedure Valid() forward
end tmodc
```

`(* C: integer kilo(char **args, integer args_length);
      hosted main calls kilo(argv, argc).
      void Demo(integer argc, char **argv, integer argv_length);
      hosted main calls Demo(argc, argv, argc).
      void Counters(void); *)`

A program formal `args: ^char[]` is a slice (§5.4). `countof(args)` is the host argument count. `^pchar` after `type pchar = ^char` is one pointer and is not a slice. A module `function main` is not this wrapper. Write `argv: ^pchar` there.

A header writes no unit prototype. `BEGIN` anywhere in a header is an error. A procedure or function there is a prototype (`EXTERN`, `FORWARD`, or no body). `@module` still names the unit. The `.mh` has no unit-entry export, so an importer does not bind a callable entry.

Optional `end` tag may repeat the unit or procedure name (`end Demo`, `end Type::name`).

### 3.1.1 Package path *Implemented (0.26.12.212); filename omitted from the root match (0.27.6.239)*

A `PROGRAM`, `MODULE`, or `HEADER` name may be a qualident. The last identifier is the unit name. The identifiers before it are the package path, with no trailing dot. `module tmodc.lib.String()` is the unit `String`, and its entry is `String()`. `header tmodc.lib.tmodc` is the unit `tmodc` and has no entry. `module String()` has an empty path. The optional `end` tag repeats the unit name (`end String`), not the whole qualident.

The C function, `@module`, and the auto-bound import entry use that unit name. `import String::new from tmodc.lib.String` binds `String::new` and, when `String` is not already in scope, the entry `String`. A second unit whose unit name is also `String` does not bind another `String`.

A finished source file is the directory form `tmodc/lib/String.mc`, and its export table is `tmodc/lib/String.mh`. The compiler does not check the compiling file's name against the unit name. `-C` writes `String.c` and `String.h` from that filename's stem. `-d` puts those files in another directory. `-b` changes that stem. A plain `-M` writes `String.mh` beside the source (**0.29.2.306**). `-d` and `-b` leave that file, and `String.mt`, where import lookup reads them. An explicit `-M path` writes that copy and leaves the beside-source file alone. `-C` does not write the `.mh` (0.27.2.222). The unit's own `#include` and header guard use the basename of the `.h` file. A character in that stem that is not an identifier character becomes `_`. The example includes `"String.h"` and guards `MODC_MODULE_String_H`. A header unit guards `MODC_HEADER_…_H`. The C function remains `String`. Two linked units with that unit name define the same C function.

A quoted import path is the written file. A relative quote is joined only to the directory that contains the compiling `.mc`. A quote that does not end in `.mh` is a C `#include`, and the C compiler searches its include paths. A quote that ends in `.mh` is read as that path, and the `#include` is the same path with `.h`.

An unquoted qualident has one candidate. `from something.else.Something` is the file `<root>/something/else/Something.mh`. The last identifier is that filename, and the extension is `.mh`. There is no flat `something.else.Something.mh` probe, and a mixed spelling such as `something.else/Something.mh` is not a candidate. A qualident with no dot is `<root>/Name.mh`. The paired `.h` is that path with `.h`, spelled relative to the compiling `.mc`. An importer at `tmodc/tests/test_String.mc` includes `"../lib/String.h"`. The compiler does not open another suffix for that designator. `from tmodc.arena` opens `<root>/tmodc/arena.mh`, which is the export table beside a finished `tmodc/arena.mc`.

The root comes from the importing unit's declared package path and the directory that contains the source file. As of **0.27.6.239** the filename is not used.

- The directory ends in the package path (`…/tmodc/lib` for `module tmodc.lib.String`). The root is the directory above `tmodc/`. A directory that is exactly that path, with nothing before it, has an empty root (the current directory). A leading `/` at that boundary means the root is `/`. `src/tmodc/node.mc` and `src/tmodc/node.mc.inprogress`, both declared `module tmodc.node`, have the same root, `src`.
- Any other directory, including a flat dotted filename such as `tmodc.lib.String.mc`, uses the directory that contains the file. That path is not peeled.
- A declaration with no prefix (`module String`) uses the directory that contains the source file.

The search does not walk to the filesystem root, and it does not also look beside a nested source file. From `tmodc/lib/String.mc`, `from something.else.Something` does not open `tmodc/lib/something/else/Something.mh`. A program with no prefix, compiled from `tests/`, still resolves `from fixtures.minimod` as `tests/fixtures/minimod.mh`.

On 13 October 2026 the lock was two candidates, flat file then directory, flat winning. That flat probe was dropped the same day. The directory candidate is the rule that shipped.

### 3.2 Import and export *Partly implemented*

- **`.mh` / `.h` split:** `.mh` carries TMod-c export semantics; `.h` is the C ABI. Generated C **`#include`s `.h` only**, never `.mh`.  
- **`IMPORT … FROM`:**  
  - **Quoted string** — foreign/C path or explicit path (`"stdio.h"`, `"path.mh"`).  
  - **Qualident** — TMod-c module. Dots become directory separators under the importing unit's package root (§3.1.1). The root is the directory above the compiling file's package path. The compiling file's name is not used. *Directory form implemented (0.26.12.212). Filename omitted from the root match (0.27.6.239).* A unit with no package prefix still resolves beside the compiling file, which is what 0.24.5 did for every unquoted import.  
  - **Import items:** plain names, or **`Type::name`** for type-bound methods (*0.25.2*); lookup uses C mangling `Type__name`.  
  - **`AS` (0.27.8.253):** `import Name as Alias` and `import Type::name as Alias`. `Alias` is one identifier. A dot or `::` after it is a parse error. The binding in this unit is `Alias`. Generated C keeps the original spelling: `say(...)` emits `printf`, and `var p: Pt` emits `TPoint`. `printf(...)` after `import printf as say` is unknown. A type use spelled with the C name resolves, because a `.mh` formal is written that way (`Pair` on `Pair__sum` after `import Pair as Point`). `AS` is not the portable bind. `import integer from` a pack still rebinds `integer`. `import TPoint as integer` is a duplicate of the prelude name. `import Type::name as Alias` is the free call `Alias(...)`. `obj.name()` and `Type::name(...)` need `Type::name` with no alias. The dot call looks up `CName__name`.  
- **Include-only:** `IMPORT FROM source` with no item list — `#include` only, no TMod-c names.  
- **Module entry (7a, 0.25.3.150):** a named import from an `.mh` also binds the `@module` unit-entry export. Include-only does not. `PROGRAM` names are not bound. A `HEADER` unit writes `@module` and does not write a unit-entry export, so nothing is bound.  
- **`EXPORT`** — marks declarations written into the unit’s `.mh` table.  
- **`EXTERN`** — symbol implemented elsewhere (typically C); no body in this unit.  
- **`EXTERN TYPE`** — foreign type name.  
  - `extern type FILE` — C already has that typedef; compiler emits nothing.  
  - `extern type termios = struct` — `typedef struct termios termios;` (C tag with no typedef).  
  - `extern type Foo = struct bar` — `typedef struct bar Foo;`.  
  Not `type T = opaque` (`void *`). Not `type T FORWARD` (must complete in this unit). Layout and fields come from the `#include`. *Implemented (0.26.5.186).* `export extern type Name` and `extern export type Name` are the same declaration (*0.27.9.261*). A bare name emits no typedef. The `.mh` line is `export type Name opaque`.  
- **Calls (0.26.0):** unresolved free `name(...)` / `Type::name(...)` is an error. A declared type name `Ident(...)` is `Ident::Ident(...)` when that function is in scope (**0.26.12.212**, §8.3).  
- **Types (0.26.1; bare `signed` / `unsigned` 0.27.8.252):** unknown **single-word** type is an error. Multi-word C spellings (`long long`, `unsigned int`) remain legal without import. Bare `signed` and bare `unsigned` are reserved C spellings. `unsigned` is not a modifier on `^T` or on a typedef name — see §5.3.  
- **C preprocessor:** `#define` / `#if` lines are copied into generated C; they do **not** bind TMod-c names. A name the unit must see (e.g. `switch` `case`) is **`DEFINE`** (§4.1.1), not a pass-through line.

**Examples:**

```mod-c
import printf, FILE from "stdio.h"
import size_t from "stddef.h"
import tcgetattr from "termios.h"
extern type FILE
extern type TTermios = struct termios
import TPoint from "fixtures/tpoint.mh"
import mini_answer from fixtures.minimod
import Point::print from geometry
import printf as say, FILE as File from "stdio.h"
import Pair as Point, Pair::sum, Pair::sum as total from "fixtures/asmethod.mh"

import from "extra.h"          (* include-only: no names bound *)

export type TPoint = struct
	x: integer
	y: integer
end

export function mini_answer(): integer
begin
	return 42
end
```

Quoted `FROM "stdio.h"` does **not** parse the C header. The item list is the programmer’s claim that C will provide those names after the include.

**`.mh` export lines** (`modc-mh/1`, `@format 1`): one physical line per export. Signatures, field lists, method-type RHS, width tails (`integer 32`), and **alias RHS** (`export type integer complete integer 64`) are described in §3.2 of earlier revisions and in `CURRENT.md`. An array type-spec uses the same suffix as source (`Node[]`, `^Node[]`, `integer 32[4]`) or the keyword form (`^array[] of Node`, `array[] of integer[4]`) when a suffix would not round-trip (**0.27.1.217**). A set type-spec is `set of Name` (**0.29.1.292**). An exported set is `export type NodeKindSet complete set of Name`. A field or a formal written that way uses the same spelling. A named alias stays the name. An exported set const is `export const LOOP_KINDS complete set of Name`, with no mask integer. An exported enumerator is `export const NODE_FOR complete NodeKind 0` (**0.29.1.293**). A line with no owner still parses. A client that imports the enumerator and the enum keeps that C name. A client that imports only the enumerator emits the ordinal (§4.2). An infix method is `export infix function Point__add complete instance Point (Point, Point) : integer` (**0.29.1.295**). A procedure or function line with no `infix` word still parses and is not an infix method. A line with no array suffix still parses. An anonymous nested union inside that field list is `union (a: Arm, b: integer)` (**0.27.4.228**). The word `union` followed by `:` is a field name. An older compiler rejects a line that contains `union (`. Parent fields on `EXTENDS` require the parent type imported. Field call-through requires importing the method type as well as the struct. A pointer field peels only when the struct that declares it is imported (§5.3).

**Example** (generated `.mh` line, not source):

```
export type TPoint complete struct (x: integer, y: integer)
export type integer complete integer 64
export type I32 complete integer 32
export function mini_answer complete () : integer
export procedure Point__print complete instance Point (Point)
```

**`IMPORT *` and the C spelling (0.27.9.257).** `import * as Alias` is **0.27.9.258**. `AS` on a selective import stays the rule above.

- `import * from Module` brings that module in under its package qualident. The longest imported qualident matches. The next identifier is the export: `tmodc.arena.arena_init`, `tmodc.arena.TChunk`, `tmodc.arena.Point::print`. The module entry is the qualident call, `tmodc.arena()`. A shorter prefix is not a name. A dotted qualident is a type name (`var p: tmodc.arena.TChunk`). The star adds no bare name. A qualified `tmodc.pack.integer` is a different name from the prelude `integer`.
- `import * as st from tmodc.lib.strings` binds `st` and does not also bind the qualident. `st()` is the module entry. `st.isString` is an export. `st.Point::print` is a method. `var p: st.Point` is a type. Generated C stays `tmodc__lib__strings__isString`. `import * as integer` is a duplicate of the prelude name.
- A selective import is the bare name only. `import arena_init from tmodc.arena` is `import tmodc.arena.arena_init as arena_init`. A star and a selective import from the same module may stand together. A quoted path such as `"fixtures/i32alias.mh"` is a file path, not a package qualident.
- `import *` is an `.mh` import. `import * from "stdio.h"` is an error. A second star of the same module is a duplicate. Include-only `import from` still binds nothing.
- `obj.print()` still needs a selective `import Point::print`. A receiver written `fixtures.starpack.Point` uses the source name `Point` for that lookup (**0.27.9.259**), so `q.print()` finds the same method as `p.print()`. The star also supplies `tmodc.arena.Point::print(p)`.
- Inside the defining unit the source name stays bare: `arena_init`, `Point::print`. A unit with no package path keeps its source names in C. Hosted `main` stays `main`.
- `import integer from` a width pack still rebinds `integer`. `import integer as i64` does not. `import TPoint as integer` is still a duplicate of the prelude name. The same four names are `integer`, `cardinal`, `real`, and `string`. A star cannot rebind them, because it creates no bare name.

Every exported procedure, function, method, type, variable, enumeration constant, and the module entry uses the package spelling in C. Each `.` and each `::` becomes `__`.

```
tmodc.arena.Point::print    →    tmodc__arena__Point__print
module tmodc.lib.String     →    tmodc__lib__String
```

A selective import emits that same C spelling. `AS` does not change it. An exported struct or union prefixes both the tag and the typedef. Field names stay as written. A `.h` import and an `EXTERN` keep the C spelling, so `fprintf` stays `fprintf`. `DEFINE` stays the macro text. A non-exported procedure stays `static` under its source name. The `.mh` line keeps the source name (`export procedure arena_init`). The importer builds the C spelling from an unquoted module qualident. This changes the generated `.h`. `@format` stays 1.

`Point::print` and a procedure named `Point__print` are one C symbol. `tmodc.arena.Point::print` and `tmodc.arena.Point.print` are the same pair. That clash is the programmer's to avoid.

**Mutual TMod-c `IMPORT`:** *Implemented (0.27.12.271).* Makefile subdirectory compilation landed in **0.26.12.213**. The compiler still analyzes one unit at a time. An import reads an export table and runs no module body.

A `.mt` file is that export table in the same text as an `.mh` (`# modc-mh/1`). It is the temporary interface. `-M` still writes the `.mh`, and only after semantic analysis.

`-T` parses a skeleton `.mc` and writes `Unit.mt` beside it. It does not run semantic analysis. It is refused together with `-a`, `-C`, `-H`, `-M`, `--check-mt`, and `--require-mt`. A local integer literal such as `const LIM = 4` is folded. A `CONST` whose initializer is any other expression is written without an integer. A type is copied from the source spelling. A bound written `array[LIM]` is not folded.

`--check-mt` analyzes the `.mc` and compares the exports `-M` would write with the `.mt`. It writes nothing. The generated-by line is ignored. `-t` stays token tracing. The comparison is the export surface. A private procedure may exist in the `.mc`. A missing export, an extra export, or a different signature fails. A passing check means the body matches that interface.

A unit with no `.mt` is unchanged. When `Unit.mt` is present, `-C`, `-H`, and `-M` run that comparison and write nothing if it fails. `--require-mt` makes a missing `.mt` a failure, so deleting the template cannot skip the check.

Lookup opens `Unit.mh` when that file exists, and `Unit.mt` only when it does not. Importing a template is reported. A quoted `"foo.mh"` beside the source does not open `foo.mt`. `-C`, `-H`, `-M`, and `--check-mt` use that lookup, so one side of a cycle can be checked while the other side is still a template. After both `.mh` files exist, the lookup stops opening the `.mt` files.

When that usual path cannot be opened, each `-I directory` is joined with the same relative name (**0.29.2.306**). The flag is repeatable, at most 16, and the directories are tried in the order written. The first file that can be opened wins. A `-I` candidate opens `.mt` when that directory's `.mh` is missing. An absolute quoted path is used as written. The generated `#include` is the `.h` for the file lookup opened.

A name can be copied onto a `.mt` without the other module. An imported array bound, an imported width, and a `CONST` taken from another unit stay without a number. A struct that `EXTENDS` another can name the parent. Two structs that embed each other by value stay illegal.

### 3.3 `.mh` completeness vs source `OPAQUE`

In **export tables**, `export type Name opaque` means “name only, no layout.”  
In **source**, `type Name = opaque` defines an opaque type (§5.2). Same English word; **different languages**.

---

## 4. Declarations

Every identifier that is not a prelude builtin must be introduced by a declaration. A declaration also states whether the name is a constant, a type, a variable, or a procedure. The name may be used from the point of declaration to the end of the enclosing block. No identifier may denote more than one object in the same scope.

### 4.1 Declaration classes

Typical forms: `TYPE`, `CONST`, `LET`, `VAR`, **`DEFINE`**, procedures/functions, methods (`Type::name`), `EXTERN` variants.

**Examples:**

```mod-c
type Point = struct
	x, y: integer
end

const N = 100
let title: string = "demo"
var i: integer
var p: Point
define CTRL_KEY(k) = ((k) & 0x1f)
```

### 4.1.1 `DEFINE` *Implemented (0.26.5.188); `=` required (0.27.1.216)*

`DEFINE` introduces a **C preprocessor macro** as a TMod-c name in this unit. The body is **C text**, not a TMod-c expression. The formal production is in [`syntax-ebnf.md`](syntax-ebnf.md).

```
define-decl     = [ "EXPORT" ] "DEFINE" identifier [ "(" define-params ")" ] "=" [ replacement-list ] ;
define-params   = "..."
                | identifier { "," identifier } [ "," "..." ] ;
```

- **Top-level only.** Illegal inside `BEGIN`/`END`.
- The `=` is required TMod-c punctuation. Generated C is `#define`, and that `=` is omitted. The 0.26.5.188 rest-of-line form (`DEFINE identifier rest-of-line`) is a parse error.
- A `(` with no space after the identifier selects the function-like arm. The source span from the name through the matching `)` is copied. `define-params` are C macro names, and `...`. They carry no types and are not procedure formals.
- `replacement-list` is C text from after `=` through the newline, including `\` continuations. It may be empty. It is not tokenized as TMod-c. `#`, `##`, and a later `=` stay in that text. `define INIT = = 0` emits `#define INIT = 0`.
- Spaces around `=` are insignificant, except that a `(` with no space after the name selects the function-like arm. If the replacement is non-empty and does not already start with whitespace, one space is inserted, so `define ANSWER=42` emits `#define ANSWER 42`. Spaces the author wrote are kept.
- The name is bound like an untyped **`IMPORT`**: it exists; the C preprocessor owns the meaning. `case CTRL_KEY('q'):` is a legal TMod-c name (C makes it an integer constant expression after preprocess).
- No `EXPORT` → generated **`.c`** only.
- `EXPORT` → also the generated **`.h`**, and `export define Name complete` in the `.mh` table so another unit can `IMPORT` it from `"thisunit.mh"` (the importer already `#include`s the paired `.h`; no self-include of `"thisunit.h"`). The `.mh` record does not carry the body.
- Feature-test macros (`_GNU_SOURCE`) stay on the **Makefile** (`-D`). A `DEFINE` in the `.mc` is still too late if it lands after the unit `.h` / system headers.

A raw `#define` / `#if` line in the `.mc` remains pass-through and **does not** enter the symbol table. `#define INIT = 0` keeps the `=`. If the name is required, write `DEFINE`.

**Examples:**

```mod-c
define CTRL_KEY(k) = ((k) & 0x1f)
define ANSWER = 42
define SUM = 1 + \
	2
export define PUBLIC_FLAG = 1
export define SDS_HDR_VAR(T, s) = struct sdshdr##T *sh = (void*)((s)-(sizeof(struct sdshdr##T)));
```

```c
#define CTRL_KEY(k) ((k) & 0x1f)
#define ANSWER 42
#define SUM 1 + \
	2
#define PUBLIC_FLAG 1
#define SDS_HDR_VAR(T, s) struct sdshdr##T *sh = (void*)((s)-(sizeof(struct sdshdr##T)));
```

### 4.2 `CONST`, `LET`, and `VAR` *Design locked; LET rebind implemented (0.26.5.181); C `const` dropped (0.26.5.183)*

| Form | Role | Binding |
|------|------|---------|
| **`CONST`** | Compile-time named constant (Pascal/Oberon). May fold in array bounds, case labels. *Not* a C `const` object. | `=` |
| **`LET`** | Runtime binding after initialization. **Rebind lock** (rule 2): no `n :=` / `INC(n)` / `DEC(n)` on the **name**. Through-writes (`p.x`, `pc^`, `a[i]`) are allowed. Same **body** rule as a `REF` formal (§8.2). Not a `CONST` formal. A bare formal is a writable copy. | `=` |
| **`VAR`** | Mutable binding (rebind and through-writes). | `:=` for later assignment; optional `=` at init |

**Three states** (locals vs formals share **body** rules; ABI of `REF`/`VAR` is separate):

| State | Rebind | Through | Locals | Formals |
|-------|--------|---------|--------|---------|
| **1** | Yes | Yes | `VAR` | `VAR` |
| **2** | No | Yes | `LET` | `REF` |
| **3** | No | No | declaration `CONST` (compile-time) | `CONST` |

A bare formal is a local copy (**0.27.11.268**). `n :=`, `INC(n)`, and `DEC(n)` change that copy. They do not change the caller. Passing stays by value. `const n: T` stays the freeze.

`LET` is not `REF`: `REF` is a view of the caller’s object. A second `let x = …` in the same scope is a **new** binding (mangled C name), not `x :=`.

**Address-of:** `@e` is illegal if `e` is rooted at a `LET` or a declaration `CONST` (*0.26.5.183*). That blocks mutable aliasing (`let n; pc := @n; pc^ := …`) without freezing `let p: Point` then `p.x :=`. `@` of a `VAR` remains legal. Read-only `@n` as `const ^T` is deferred.

**Static text:** a string literal has C type `const char[]`. Unbound **`string`** is **`const ^char`** (`typedef const char* string`; §10.1). Prefer `let s: string = "ok"`. `let t: const ^char = "ok"` is the same pointee `const`. Do not write `let t: ^char = "ok"` (discards const). Do not put C `const` on every LET — that would freeze `let pc: ^T` pointees.

**Block placement (intent):** `VAR` and **`CONST`** at the **beginning of the block**. `LET` may appear when the value becomes known. `CONST` is a `const-expression` — it is **not** allowed mid-block like `LET`.

**`const-expression`.** An expression that can be computed at compile time: an integer literal, an enumeration constant, a character constant, or arithmetic on those. That is the comment on `const-expression` in [`syntax-ebnf.md`](syntax-ebnf.md). The grammar uses one for a `CONST` initializer, a fixed array bound, an enumerator value, a `case` label, `FOR` `BY`, and a loop `BOUND`.

**Examples:**

```mod-c
const Limit = 256
const Mask = 2 * Limit - 1
const Name = "Oberon"

var i, j, k: integer
var x, y: real
var s: string = "ok"

let n = f()           (* type inferred from initializer *)
let xs = { 1, 2, 3 }  (* array[3] of integer; §6.3 *)
let msg: string = "done"
(* n := 3  — illegal: LET does not rebind *)
i := 0                (* VAR *)
```

`(* C: A folded integer CONST emits the integer and has no C object. A negative value is parenthesized. A character literal folds to that integer (0.27.10.267). '\xff' is -1. A string, an array, a record, or a brace list stays static const. An enumeration constant stays its C name when the enum is in scope. An import of the enumerator alone emits the ordinal. DEFINE (0.26.5.188) is the macro. LET / VAR are ordinary locals (0.26.5.183). *)`

**ISO C constant expressions (C11 §6.6).** A constant expression is evaluated at translation time. An integer constant expression has integer type. Its operands are integer constants, enumeration constants, character constants, `sizeof` and `_Alignof` expressions whose results are integer constants, and floating constants that are the immediate operands of casts. A cast in an integer constant expression converts an arithmetic type to an integer type. In an initializer, a constant expression may also be an arithmetic constant expression, a null pointer constant, or an address constant. An address constant is a pointer to a function, or to an object of static storage duration, written with `&`, with a cast of an integer constant to a pointer type, or with an array or function designator. Forming it does not read an object's value. A static initializer is a constant expression or a string literal (C11 §6.7.9). An implementation may accept further forms (C11 §6.6 paragraph 10).

A `const` object is read-only. Naming it reads the object, so the name is not a constant expression.

These are constant expressions:

```c
3
2 * 256 - 1
'q'
sizeof(int)
(int)3.0
```

```c
enum { Limit = 256 };
int a[2 * Limit - 1];            /* enumeration constant */
static int *p = &table;          /* address constant; table has static storage */
#define TIMES 3
static int quit_times = TIMES;   /* integer constant after preprocessing */
```

These are not constant expressions:

```c
const int times = 3;
static int quit_times = times;   /* reads a const object */
n + 1                            /* n names an object */
f()                              /* function call */
```

A declaration `CONST` whose value folds to an integer is that integer. It is in the first group. Naming it does not read an object, and generated C emits no declaration for it. An exported folded integer is an optional integer after `complete` on the `.mh` line (`export const Limit complete 256`). A line with no integer still parses. An exported set const is `export const LOOP_KINDS complete set of NodeKind` (**0.29.1.292**). The line carries the type and no mask integer. The mask stays in the `.h`. The `.h` does not declare a C object. A client folds the imported integer the same way. A value that does not fold still lowers to a `static const` object, which is the second group. A folded integer named in a brace list is the integer when that name is already in scope. A bare name that is not yet in scope keeps its source spelling. An enumeration constant stays its C name when this unit declares the enum, or when the import names both the enumerator and the enum. An import of the enumerator alone emits the ordinal on its `.mh` line, so `import TOK_NUMBER` emits `2` and `import TOK_NUMBER, TokenKind` emits `TOK_NUMBER`. A character literal folds to the host int (**0.27.10.267**). `const C = 'a'` emits `97` and has no C object. `'\n'` is 10. `'\x41'` and `'\101'` are 65. A byte in 128..255 is sign-extended, so `'\xff'` is -1. An octal value above 255 is masked to eight bits, so `'\400'` is 0. Named escapes are the C set. Any other `\q` is `q`. Hex is `\x` and two digits. `'a' + 1` folds when the declaration writes `integer`. That initializer has no inferred type. Unary minus keeps `char`, so `const NEG = -'a'` infers `char` and folds to -97. An export is the integer after `complete`. A `DEFINE` (§4.1.1) whose replacement list is an integer constant is in the first group after preprocessing.

### 4.3 Grouped trailing types

A trailing type on a comma list applies to each name (Oberon / C grouping).

**Examples:**

```mod-c
var x, y, z: integer
var p, q: ^Point
```

### 4.4 `FORWARD` and incomplete types

`FORWARD` remains a keyword. A same-file body may omit the marker. The old spelling still compiles.

- **`type T FORWARD`** — an incomplete struct or union tag, completed later in this unit. *Implemented (0.24.17.135).* As of **0.27.5.234**, a struct or union whose body is in the same file may omit this line. Generated C emits one incomplete `typedef struct Name Name` or `typedef union Name Name` for each aggregate this file owns, then pointer aliases whose pointees are ready (`type p = ^T`, then `type pp = ^p`), then the remaining declarations in source order. The body keeps the tag (`typedef struct Name {`, `typedef union Name {`). `.mh` stays source order. A pointer to an enum, or a non-pointer alias, waits for that declaration. `opaque` and `^opaque` stay in source order. A by-value field of a later struct still needs that struct's body earlier in the source. A method type may name the struct before the body. `type A = ^B` together with `type B = ^A` remains a semantic error. `type Name FORWARD` with no body in the file remains the incomplete tag. `EXTERN TYPE` is unchanged.
- Postfix **`FORWARD`** on a procedure or function stays legal. As of **0.27.6.237**, a later top-level procedure or function may be called without it. Semantic analysis registers every top-level procedure before bodies. Generated C writes one `static` prototype for each non-exported procedure or function that has a body, after the other declarations, then the bodies. An exported procedure is prototyped in the `.h`. A `forward` line that a later body completes is emitted once. A `forward` with no body, and `EXTERN`, stay where they are written. A function that returns a struct by value is emitted after that struct's body. `RECURSIVE` is unchanged. The program `begin` stays last. A header procedure is still a prototype (`EXTERN`, `FORWARD`, or no body).
- Declaration blocks `forward … end` / `extern … end` — *parked indefinitely (19 October 2026).* Per-line `extern` and postfix `forward` stay.
- Removing `FORWARD` from the keyword list is a later step, after existing `forward` lines have been deleted.

**Examples:**

```mod-c
type pNode = ^TNode

type TNode = struct
	key: integer
	next: pNode
end

procedure B(n: integer)
begin
	if n > 0 then A(n - 1) end
end
procedure A(n: integer)
begin
	if n > 0 then B(n - 1) end
end
```

`type Node forward` before `type Node = struct`, and `procedure A(n: integer) forward` before the body, remain legal.

---

## 5. Types

A type determines the set of values a variable of that type may assume, and the operators that apply.

### 5.1 Type expressions vs type specifiers

- **Full `type-expression`:** RHS of `TYPE` (and optional `EXTERN TYPE … = …`) — structs, enums, method types, **opaque**, arrays, …  
- **`type-specifier`:** formals, fields, `VAR`/`LET`, casts, `sizeof`. **`^OPAQUE`** and **`POINTER TO OPAQUE`** are legal (*0.26.9.200*). **Bare `OPAQUE`** is still only a type-expression.

**Examples:**

```mod-c
type Handle = opaque              (* type-expression *)
var h: Handle                     (* type-specifier: named alias *)
var p: ^opaque = nil              (* type-specifier; C void * *)
(* var x: opaque  — illegal *)
```

### 5.2 Opaque types *Implemented (0.24.11); `^opaque` type-specifier (0.26.9.200)*

```mod-c
type Handle  = opaque
type address = ^opaque            (* or POINTER TO opaque *)

var p: ^opaque = nil
var c: const ^opaque = nil        (* C const void * *)
procedure take(p: ^opaque)
function id(p: POINTER TO opaque): ^opaque
var a: array[2] of ^opaque        (* C void *a[2] *)
```

- **Bare `OPAQUE`** is a TYPE RHS only (`opaque-type-expression`). `var x: opaque`, `procedure f(p: opaque)`, and `array[N] of opaque` are errors.  
- **`^opaque` and `POINTER TO opaque`** are type-specifiers (*0.26.9.200*). C is `void *`. `const ^opaque` is `const void *`. `sizeof(^opaque)` is legal.  
- **`^opaque[N]`** and **`array[N] of ^opaque`** are arrays of `void *`. An open-array parameter `array[] of ^opaque` decays to `void **` plus the hidden length (§5.4). A block-scope `var a: ^opaque[]` is an incomplete C array, the same constraint as `var a: char[]`.  
- Distinct named opaques are **not** freely interchangeable (`Handle` ≠ `File`). A named alias is also distinct from a written `^opaque`.  
- No user-facing type named **`void`**. A procedure has no result type. C `void *` is written `^opaque`.  
- **C lowering:** a written `^opaque` / `POINTER TO opaque` emits `void *` (`const void *` when `CONST`). A named alias still emits **`typedef void *Name`** for both `type Handle = opaque` and `type address = ^opaque` (v1; `const` on that typedef is not kept).

### 5.3 Pointers and auto-dereference *Types implemented (one `^`); field / `p[i]` / instance on `^T` Implemented (0.26.5.176–178)*

A type-specifier may include **at most one** pointer constructor: `^T` or `POINTER TO T`. That matches the current parser. It is also the JPL Power of Ten **rule 9** stance on declarations: do not make `char **` / `T ***` the everyday type language.

Need another level? **Name the inner type**, or use an array of pointers (`^char[]`). Do **not** write `^^char`.

**C specifier order (common trap):** `^` is **prefix** (Pascal/Modula), not C postfix `*`. C `unsigned char *` is a pointer **to** `unsigned char`, so TMod-c writes the pointer in front of the whole C spelling.

| C | TMod-c | Notes |
|---|--------|-------|
| `unsigned char` | `unsigned char` | Multi-word C spelling (§3.2) |
| `unsigned char *` | `^unsigned char` | or `type uchar = unsigned char` then `^uchar` |
| `const char *` | `const ^char` | `CONST` is prefix too; same as unbound `string` |
| `void *` | `^opaque` | or `POINTER TO opaque`. `const void *` is `const ^opaque` (*0.26.9.200*) |
| `void **` | `^opaque[]` or `array[] of ^opaque` | array of `void *`; a parameter decays. Not `^^opaque` |
| `char **` | `^char[]` or `^pchar` after `type pchar = ^char` | not `^^char` |

Do **not** write `unsigned ^char`. After `unsigned` the parser is collecting C words (`unsigned int`, `unsigned char`); `^` is not a word in `type-name`, so a `TYPE` declaration errors with “expected end-of-statement … (got ^)”. There is also no C type “unsigned pointer to char”: `unsigned` qualifies integer types only.

`unsigned` is **not** a modifier on a named alias either. Consecutive identifiers are one C spelling and are passed through (0.26.1: only unknown *single-word* names are rejected). So:

```mod-c
type pchar  = ^char
type upchar = unsigned pchar    (* TMod-c accepts; emits illegal C *)
```

lowers to `typedef unsigned pchar upchar;`. GCC/clang reject that: `unsigned` / `signed` / `short` / `long` combine only with `char` / `int` / `long` / …, never with a typedef name.

Prefer `^unsigned char` or name `unsigned char` first, then take a pointer.

| Form | Meaning |
|------|---------|
| `p := q` | Always **rebinds** the pointer variable |
| `p.field` | **Auto-deref** if `p` is a pointer (same as `p^.field`) — **Done (0.26.5.176)**, Oberon-07 §8.1 |
| `p[i]` | **Auto-deref** if `p` is a pointer-to-array (same as `p^[i]`) — **Done (0.26.5.178)**. Do **not** peel `^char[]` `argv[i]` |
| `p[i]` | If `p` is `^T` and `T` is **not** an array: C index, type `T` (`*(p + i)`) — **Done (0.26.7.191)**. **Not** a peel — C stays `p[i]`, not `(*p)[i]`. Enables `p[i].method()` |
| `p^` | Explicit **pointee** (one peel) |
| `@e` | **Address-of** (expression context only) |

**Not used:** `@p := …` as a special rebind form. Rebind is bare `p := …`. Existing `p^.field` remains valid (explicit peel; AST is postfix `^` then `.`). Auto-deref does **not** insert a caret node.

**C `char **argv`:** a program formal `args: ^char[]` is a slice (§5.4). The pointer is `char **` and `countof(args)` is the host `argc`. `type pchar = ^char` then `argv: ^pchar` is one pointer and is not a slice. In-tree: `modc` and Kilo use `args: ^char[]`. `ComputePi` still writes `(argc: integer, argv: ^char[])`. A module `main` uses `^pchar`.

**APIs that would be `T **` in C:** prefer **`VAR` / `REF` on `T`** (§8.2). The extra star is ABI, not a second pointer type in the source. That is the intended way to avoid stacked `^`.

**Explicit deref in expressions:** postfix `^` may be repeated (`p^^`) because a value of type `^pchar` is still a pointer, and C interop sometimes peels twice. That is **legal**, not the preferred style. Power of Ten rule 9 wants **at most one dereference per expression** (Holzmann allows N=2 only with justification). Prefer:

```mod-c
let q = p^
x := q^
```

over `x := p^^`. v1 does **not** make `p^^` a parse error. A later lint may warn. Field auto-deref is **one** implied peel per `.` selector, not sugar for `^^`. Linked-list `p.next.next` is multiple peels via fields (Oberon allows it; rule 9 is stricter on that shape — review, not a grammar ban). A peel is emitted only when this unit can see that the left side is a pointer. A declaration written here is visible, so `var p: ^Node` and a field `next: ^Node` on a struct in this file make `p.next.value` peel at `p` and again at `next`. An imported field peels only when the struct that declares that field is imported. `import TNode` is enough for `item.var_item` when `item` is `^TNode` and `var_item` is a field of `TNode`. `item.var_item.item_type.is_array` peels at `item_type` only when `TVarItem` is imported as well, because that struct declares `item_type: ^TType`. `TType` must be imported for `is_array` to be a known field. Without `TVarItem`, the field name is still accepted and the generated C has no peel. A written `item_type^.is_array` peels without that import. Index auto-deref is the same rule for `[]` when `p` is a pointer-to-array. `argv: ^char[]` stays one index (`s := argv[i]` is `^char`, not a peel of a pointer-to-array-of-char). Explicit `p^[i]` emits parenthesized C `(*(p))[i]` so `[]` does not bind tighter than unary `*`. If `p` is `^T` and `T` is not an array, `p[i]` is the `i`-th `T` (C `p[i]`); that is pointer arithmetic, not a peel (**0.26.7.191**). An index of a written `^Alias`, where `Alias` is itself a pointer, keeps the name `Alias` and clears the pointer flag. A following `.field` warns that the peel was omitted (**0.27.12.270**). A written `^.` still peels.

Rule 9 also objects to **hiding** a dereference in a typedef. Named `type pchar = ^char` is still one visible `^` on that line; `^pchar` is a second pointer type with a name, not a silent `**`. Do not use typedefs to pretend `p^^` is a single star.

**Examples:**

```mod-c
type pNode = ^Node
var p, q: pNode
p := q                 (* rebind *)
p := nil
n := p^                (* pointee — one peel *)
k := p^.key            (* explicit peel *)
k := p.key             (* auto-deref; still one peel; C: (*(p)).key *)
q := @node             (* address-of *)

type pchar = ^char
var argv: ^char[]      (* C char ** — not ^^char *)
s := argv[i]           (* one index; result is ^char — not peeled *)

var pv: ^Vector3 = @v  (* Vector3 = array[3] of int *)
x := pv[i]             (* auto-deref; C: (*(pv))[i] *)
x := pv^[i]            (* explicit; same C *)
(* var bad: ^^char   — not a type-specifier *)
```

`(* C: Node *p;  p = q;  n = *p;  k = (*p).key;  q = &node;  char **argv as ^char[] *)`

### 5.4 Structured types

#### Arrays

An array has a fixed number of elements of one type. Indices are **signed** (`integer`), from 0. The bound may be a named `CONST` or integer const-expression (*0.24.8*).

**Examples:**

```mod-c
const N = 32
type Vector = array[N] of real
type Matrix = array[10] of array[20] of real
var a: array[100] of integer
var buf: array[N] of char
```

Open / suffix forms (`T[]`, `integer[8]`) follow the syntax document.

**Initializer (0.29.1.287).** A fixed array may be initialized with a shorter brace list. The list is emitted as a C initializer, and C zero-fills the tail. More elements than the bound is `semantic_check_array_initializer: brace initializer has N items; the array has M`. A nested array is checked the same way. Parentheses around the list do not change the check. A brace list of character values is not a string, so it does not grow a null.

A string literal may initialize a fixed `array[N] of char`. The length is the number of characters. The quotes are not counted. One escape is one character. The literal includes its trailing null, and `N` must have room for that null. `array[11] of char = "Hello Mod-C"` does not fit. `array[12] of char = "Hello Mod-C"` holds the characters and the null. A shorter literal is copied with the null, and the rest of the array is set to zero. The error is `semantic_check_array_initializer: string initializer has N characters plus the trailing null; the array has M`. A slice is not this rule. Its length is the element count, and it is not required to end in a null.

A local array whose initializer is neither a brace list nor a string still copies `sizeof` of the destination. That is how a ternary of brace lists is filled. A `const` or file-scope array that is not a brace list stays `codegen_c: a const or static array initializer must be a brace list`.

#### Slice formals *Implemented (0.27.1.219)*

An open-array formal is a **slice**. `s: char[]`, `s: array[] of char`, and a one-step alias (`type Buf = char[]`, then `s: Buf`) are the same formal. `^char[]` is an array of pointers and is a slice too. The source parameter list has no length argument. Generated C keeps the pointer and inserts an **`integer`** element count immediately after it. The C name is `{name}_length`. It is not a TMod-c identifier. If a parameter already has that spelling, that is a semantic error. `countof(s)` reads that word.

```mod-c
function show(s: char[]): integer
begin
	return countof(s)
end

var buf: array[32] of char
n := show(buf)          (* passes buf and 32 *)
```

`(* C: integer show(char *s, integer s_length);  show(buf, ((integer)32)); *)`

The count is the number of elements, not the result of `strlen`. Each open-array formal gets its own count, placed after that pointer and before the next source formal or `...`. `f(a: char[], n: integer, b: integer[])` lowers to `f(char *a, integer a_length, integer n, integer *b, integer b_length)`.

A slice `countof` is `integer` and is not a constant. `array[countof(s)]` is illegal when `s` is a slice. Passing a slice formal through to another slice formal passes that formal's hidden integer. A fixed-array actual passes the folded bound. An actual with no element count (`^char`, `string`, a scalar, a local open array) is an error.

A `VAR` or `REF` open-array formal still decays to one pointer. The length is a by-value `integer`. The call writes `@array`. That one `@` is peeled, and the count comes from the operand. A plain `@` in front of a non-`VAR` / non-`REF` `char[]` formal is still an error.

These stay one C parameter, with no hidden length:

- `array[N] of T` and `T[N]`. The bound is the type. `countof` folds, as in §10.2.
- `^T`, including `^pchar` after `type pchar = ^char`. Use this for a C function that takes one pointer. A `char[]` formal would pass a count that definition does not take.
- `^array[] of T` and `^array[N] of T`. The pointer is on the array (`T (*p)[]`).

A field `buf: array[] of char` is the slice struct (*0.28.1.283*). `countof` of that field reads the stored length. A flexible member is `buf: array[*] of char`.

#### Slice values and `[*]` *Implemented (0.28.1.273–284).*

**Flag (0.28.1.273).** `[]` and `array of T` with no brackets are a slice (`is_slice`). A written `0`, including a const expression that folds to 0, is a zero-length array. The two types compare different. `-a` prints `ARRAY[]` and `ARRAY[0]`. A formal follows the flag, so `array[0] of T` is not a slice formal. `countof(array[0] of char)`, `countof(array[N] of char)` when `N` is 0, and `countof(char[0])` fold to 0. `countof` of a slice type stays rejected. The `.mh` text is `[]` or `[0]`, and the reader accepts `[0]`. A generated C declarator for a zero-length array still uses empty brackets.

**Variable (0.28.1.274).** A `VAR`, `LET`, or `CONST` whose type is a slice, and whose initializer is absent, is one struct. The C name is `__tmc_slice_` plus the element spelling. `const char` is `__tmc_slice_const_char`. A pointer element is `__tmc_slice_p_char`. The members the compiler writes are `ptr` and `integer length`. TMod-c source does not name them. The declaration is zeroed:

```c
typedef struct __tmc_slice_char {
    char *ptr;
    integer length;
} __tmc_slice_char;

__tmc_slice_char s = {0};
```

A brace list stays a C array. `var table: array of integer = { 1, 2, 3 }` is `integer table[] = { 1, 2, 3 }`. A whole array name is the compound literal below (*0.29.2.296*). Any other initializer is `codegen_slice_value_item: slice value initializer is not implemented`. One nested level is below (*0.28.1.284*). The typedef is emitted once. An exported variable's typedef is in the `.h`. A local's typedef is in the `.c`. One unit may have 32 distinct slice typedefs.

**Length and pointer (0.28.1.275).** On a bare slice variable, through parentheses, `countof(s)` reads `.length` and is not a constant. `s[]` reads `.ptr`. Its type is `^T`, including when the count is 0. A zeroed variable has `countof(s)` 0 and `s[]` nil. On a `char[]` formal the same spellings read `{name}_length` and the pointer parameter. A brace-initialized `array of T` has neither word, so `countof` and `s[]` stay errors there. `a[]` on a fixed array is `empty brackets require a slice`. A slice field uses the same spellings (*0.28.1.283*).

**Copy (0.28.1.276).** `s := t` copies the two words. `return s` copies the two words. The elements stay where they are. The right-hand side is a bare slice variable, through parentheses, or a call whose result is that struct. `type Buf = array[] of char` is the same struct as a written `array[] of char`. The C result is `__tmc_slice_<element>`. An exported function puts that typedef in the `.h`. A local function puts it in the `.c`. A module result and a method type whose result is a slice use the same typedef. A fixed-array result still decays to a pointer. One nested level uses the same struct (*0.28.1.284*). A third level is rejected.

A whole array name is also a right-hand side (*0.29.2.296*). Any other right-hand side is `semantic_resolve_stmt: slice value copy is not a slice value`. Compound assignment is `semantic_resolve_stmt: slice value assignment is :=`. A declaration initializer other than a brace list or that whole array name stays `codegen_slice_value_item: slice value initializer is not implemented`.

**Whole array (0.29.2.296).** `s := nums` and `return nums` copy a complete `array[N] of T` into the slice struct. `nums` is a `var`, a `let`, a `const`, or a formal, through parentheses. The C form is `(__tmc_slice_<element>){ name, ((integer)N) }`. `char` and `integer` use that rule. `N` may be 0. A call of that array passes the same count. The hidden-length stamp for 0 is `-5`, so the length argument is still passed. Stamp 0 means no length argument. A positive bound stays the positive stamp. A const array, including `array[N] of const T`, matches `array[] of const T`. A const array copied into `array[] of T` is `semantic_accept_fixed_array: const array requires a const slice`. A mutable array copied into `array[] of const T` is `semantic_accept_fixed_array: mutable array cannot match a const slice`. A different element is `semantic_accept_fixed_array: array element does not match this slice`. A field, an index, `^T`, `string`, and `array[*]` are `semantic_resolve_stmt: slice value copy is not a slice value`. `var s: integer[] = nums` is that same compound literal. A brace list stays a C array. `var s: array[] of char = buf[0..1]` stays `codegen_slice_value_item: slice value initializer is not implemented`. Returning a local array is the lifetime check below (*0.29.2.299*).

**Call (0.28.1.278).** A slice variable passed to a `T[]` formal passes `.ptr` and `.length`. The stamp is `-4`, so a count of 0 is still passed. Parentheses around the variable are the same actual. `type Buf = array[] of char` is that struct. A fixed array still passes its folded bound. A `char[]` formal passed onward still passes `{name}_length`.

`s := buf` and `return buf`, when `buf` is a `T[]` formal of the same element type, build `(__tmc_slice_<element>){ buf, buf_length }`. A different element type is `semantic_resolve_stmt: slice value types differ`. A const element passed to a plain slice formal is `semantic_bind_slice_actual: const slice value requires a const slice`.

`show(pick())`, where `pick` returns the struct, stores that value once in `__tmc_svN` and then passes `__tmc_svN.ptr` and `__tmc_svN.length` (*0.28.1.282*). Parentheses around the call are the same actual.

**Range value (0.28.1.279).** `s := a[i..j]` and `return a[i..j]` copy the view into the slice struct. The length is `__tmodc_range_len`. The address is the same pointer a call would pass. Parentheses around the range are the same value. A const base, including a string, matches `array[] of const char`. `"hello"[0..4]` has length 5. A mutable array matches `array[] of char`. A const base copied into `array[] of char` is `semantic_bind_range_actual: const index range requires a const slice`. A mutable range copied into `array[] of const char` is `semantic_accept_range_value: mutable index range cannot match a const slice`. A range of a slice value is the same copy (*0.29.2.298*). Returning a range of a local array is the lifetime check below (*0.29.2.299*).

**Slice of a slice (0.29.2.298).** `s[i..j]` and `return s[i..j]`, when `s` is a slice value, copy that view. `s` is a `var`, a `let`, a `const`, a field, an index that yields a slice, or a call that returns a slice, through parentheses. A `char[]` formal stays the pointer parameter it already was. The length is `__tmodc_range_len`. It is not checked against `countof(s)`. The address is the slice pointer, so the C base is `s.ptr`, `r.buf.ptr`, or `pick().ptr`. `char` and `integer` use that rule. A slice of rows uses it too. `const` on the slice freezes the pointer and the count, not the elements, so a const slice variable matches `array[] of T`. `array[] of const T` still requires a const element. That copy into `array[] of T` is `semantic_accept_range_value: const index range requires a const slice`. A call used as the base runs once. `pick()[1..2]` stores `pick().ptr` in `__tmc_bN` with the two bounds. A field or an index passed to a `T[]` formal is stored once in `__tmc_svN`, and the pointer and the count are read from that temporary. `prow()^.buf`, `rows()[0]`, and `jagged[idx()]` are that form. A bare name stays `s.ptr` and `s.length`. `show(pick())` is unchanged. `countof` of a call stays `semantic_countof_value: operand must be a complete array`.

`countof(a[i..j])` and `a[i..j][k]` stay errors. A range passed to a `T[]` formal stays the split actual. A declaration initializer `var s: array[] of char = buf[0..1]` stays `codegen_slice_value_item: slice value initializer is not implemented`. `return buf[0..1]` from an `integer` function stays `index range is only legal as a slice actual`.

**Local slice (0.29.2.299).** A returned slice must not point at an automatic array of this function. `return buf`, `return buf[i..j]`, and `return s` after `s` was copied from that array are `semantic_note_slice_lifetime: slice of a local outlives that local`. `s := buf[i..j]` inside the function is kept. The mark is one bool on the slice symbol. A later copy from a file-scope array, a formal, or a string clears it, and `return s` is then legal. A call that returns a slice is the same error when the receiver or any argument points into this frame, so `return leaks(buf[0..3])` fails at the caller. A string literal, a file-scope array, and a formal stay legal. A formal of `array[N]` points at the caller until that formal is reseated from a local. A field is not followed, so `return r.buf` is not this check. `var s: array[] of char = buf` marks `s` when `buf` is that local array. Every automatic array of the function is treated as live until the function returns. A same-unit callee that stores a formal is the check below (*0.29.2.300*). There is no codegen change.

**Longer lifetime (0.29.2.300).** A slice copied into a variable that outlives the storage is `semantic_note_slice_lifetime: slice of a local outlives that local`. The check compares the scope of the destination with the scope of the array. `s := buf[0..3]` is that error when `s` is declared outside the block that declares `buf`. `held := buf` is that error when `held` is a file-scope slice. A copy between two names in the same block stays legal, and that slice may be used before the block ends. A later assignment from a file-scope array does not undo the earlier copy. A same-unit procedure that stores a slice formal, or a slice copied from one, into a variable outside that procedure is marked. A call that passes a local array to that procedure is `semantic_note_slice_call: slice of a local outlives that local`. `keep(file_word)` and `keep` of a formal stay legal. An imported procedure is only an `.mh` prototype, so its body is not seen. A field is not followed. A procedure that only passes its formal to another procedure is not marked. There is no codegen change.

**Index (0.28.1.280).** `s[i]` on a slice variable, through parentheses, is `s.ptr[i]`. The type is the element type. A write through `s[i]` changes that element. The pointer field is `T *`, so an `integer` or a struct element is addressed by `sizeof` of that element. `@s[0]` is `&s.ptr[0]`. It equals `s[]`. There is no count check. A `char[]` formal stays `buf[i]`. A slice field is `r.buf.ptr[i]` (*0.28.1.283*). One nested level uses `.ptr` (*0.28.1.284*). A brace list has no `.ptr`. `pick()[i]`, when `pick` returns a slice, is `pick().ptr[i]` (*0.29.2.298*). `s[i..j]` is a slice of that slice (*0.29.2.298*).

**Const (0.28.1.281).** `const array[] of T` freezes the pointer and the count. The variable is `const __tmc_slice_<element>`. `s.ptr[i]` stays writable. `s := t` is `semantic_forbid_slice_const_write: const slice cannot be assigned`. `array[] of const T` freezes the elements. `s[i] :=` and `INC`/`DEC` of that element are `semantic_forbid_slice_const_write: const slice element cannot be assigned`. `s[] := p` on a slice variable is `semantic_forbid_slice_const_write: slice pointer is not assignable`. The pointer and the count are copied together.

A copy compares the elements. Slice-level `const` is not part of that match, so a const slice value can be copied into a mutable slice of the same element. Element `const` must still match. A function result written `const array[] of T` emits `const __tmc_slice_<element>`. C ignores a qualifier on a by-value return, and GCC warns `-Wignored-qualifiers`. A result used from C is `array[] of T`.

**Field (0.28.1.283).** A field `buf: array[] of char` is `__tmc_slice_<element>`. `const array[] of T` on that field is `const __tmc_slice_<element>`. The typedef is emitted with the struct. An exported struct puts it in the `.h`. A local struct puts it in the `.c`. `countof(r.buf)` reads `.length` and is not a constant. `r.buf[]` reads `.ptr`. `r.buf[i]` is `r.buf.ptr[i]`. Parentheses are the same field. `r.buf := s`, `s := r.buf`, and `return r.buf` copy the two words. `p^.buf := buf` packs a matching formal into `(__tmc_slice_<element>){ buf, buf_length }`. `show(r.buf)` passes `.ptr` and `.length`. A call in the field base, such as `prow()^.buf`, is stored once in `__tmc_svN` before those two reads (*0.29.2.298*). `array[*]` stays the flexible member. The `buf` fields of `sdshdr5`, `sdshdr8`, `sdshdr16`, `sdshdr32`, and `sdshdr64` are `array[*] of char`.

**Nested (0.28.1.284).** One array level under a slice is the slice struct. `array[] of array[N] of T` is `__tmc_slice_aN_<element>`, and `ptr` is `T (*ptr)[N]`. `rows[i][j]` is `rows.ptr[i][j]`. `countof(rows[i])` is `N`. `array[] of array[] of T` is `__tmc_slice_s_<element>`, and `ptr` is `__tmc_slice_<element> *`. `jagged[i][j]` is `jagged.ptr[i].ptr[j]`. `countof(jagged[i])` reads `.length`. A fixed `array[N] of array[] of T` is `__tmc_slice_<element> name[N]`. A formal stays two parameters. The pointer parameter is `T (*a)[N]` or `__tmc_slice_<element> *a`. A third level is `semantic_reject_deep_slice: nested slice is only one level`. An actual such as `jagged[i]` or `rows()[0]` is stored once in `__tmc_svN` before the pointer and the count are read (*0.29.2.298*). Nested fixed-array bounds are written outermost first, so `array[2] of array[4] of char` is `char name[2][4]`.

`[]` is a slice: a pointer to the first element and an `integer` count. `array[] of T` and `T[]` are the same type. A bare name is the whole slice and does not decay. `countof(s)` reads the count. `s[]` reads the stored pointer. Its type is `^T`, including when the count is 0. That spelling is the same on a slice variable and on a `char[]` formal. `s[i]` is `s.ptr[i]` (*0.28.1.280*). `@s[0]` is `&s.ptr[0]` and equals `s[]`. There is no count check. `@s` is the address of the slice struct. One `[]` is one slice. `array[] of array[N] of T` is a slice of fixed rows. `array[] of array[] of T` is a slice of slices, and each inner slice has its own count. A fixed `array[N] of T` stays one contiguous block. A written bound of 0 is a zero-length array. A name of that array copies into a slice as `{ name, N }` (*0.29.2.296*). `s[i..j]` on a slice value copies that view (*0.29.2.298*). A returned slice must not point at a local array (*0.29.2.299*). A copy into a longer-lived variable is rejected (*0.29.2.300*).

A formal stays the lowering above: `T *` and a hidden `integer`. A function result is one struct of those two words (*0.28.1.276*). A variable declaration with no initializer is that struct, as above. `s := t` and `return s` copy the two words. The elements stay where they are. A slice variable passed to a `T[]` formal passes the pointer and the count (*0.28.1.278*). A `T[]` formal used as a slice value packs its pointer and its hidden length into the struct (*0.28.1.278*). A field `array[]` is that struct (*0.28.1.283*). One nested level is that struct (*0.28.1.284*). A third level is rejected.

`return "hello"[0..1]` is that slice when the result type is `array[] of const char` (*0.28.1.279*). A range passed to a `T[]` formal stays the split actual above. `array[] of const char` freezes the elements (*0.28.1.281*). `const array[] of char` freezes the pointer and the count (*0.28.1.281*).

`^T` stays one C pointer. `p[i]` is address arithmetic. A C parameter `T a[]` or `T *a` is `^T`.

`array[*] of T` and `T[*]` are an incomplete array (*0.28.1.282*). There is no count. A field is a C flexible array member, `T name[]`. An `extern` variable is `extern T name[]`. The bound lives in another unit. A local `VAR`, `LET`, or `CONST`, a formal, and a function result are `semantic_resolve_decl: incomplete array is a field or an extern`. `countof` of an incomplete array is `semantic_countof_value: operand must be a complete array`. `[*]` is not a slice and not a written `0`. `-a` prints `ARRAY[*]`. The `.mh` text is `[*]`. There is no `slice` keyword.

#### Index range *Implemented (0.27.12.270)*

`a[i..j]` is an inclusive view, the same bounds as `for … to`. Each written side is a full expression, so `a[i + 1..j - 1]` is `(i + 1)` through `(j - 1)`. The length is `end - start + 1`. `a[i..<j]` is half-open (*0.29.2.301*). Its length is `end - start`, so `a[0..<4]` is `a[0..3]`, `a[i..<i]` is empty, and `a[0..<countof(a)]` is the whole array. A free `1..10` and a `case` label stay deferred. `for` keeps `to` and `downto`.

The range is a slice actual. A direct call, a procedure variable, and a callable field accept it. `s := a[i..j]` and `return a[i..j]` copy the view when the destination is that slice (*0.28.1.279*). `countof(a[i..j])` and `a[i..j][k]` are errors. The base is any value that already allows one index: a fixed array, a slice formal, a slice value, a `^T`, a `string`, or a flexible array member. A slice value uses its stored pointer, and the length is not checked against `countof` of that slice (*0.29.2.298*). A call in that base runs once. The element type is the type of `base[start]`, including const. A `string` or a string literal matches `const char[]`. A mutable array matches `char[]` and `const char[]`. A const base does not match a plain `char[]`, and it does not match a `VAR` or `REF` formal. A range does not match a fixed `array[N]` formal. For a `VAR` or `REF` open-array formal the pointer is already `&base[start]`. The call does not add a second `@`.

`a[i..]` is `a[i..countof(a) - 1]` (*0.29.2.301*). `a[..]` is `a[0..countof(a) - 1]`. The omitted end is that last index, and the length still uses the inclusive form. The base has a length: a string literal, a complete `array[N]` (a name, a field, or an index of that array), a slice formal, a slice value, or a call that returns a slice. A `string` variable, a `^T`, and `array[*]` are `semantic_resolve_expr: omitted range end requires a length`. `a[..j]`, `a[i..<]`, and `a[..<]` are parse errors. `a[]` remains the stored pointer. `countof(a[i..])` and `a[i..][k]` stay errors. A call used as that base runs once.

A written start, the base, and a written end are evaluated once, left to right. The length arithmetic is signed `integer`. Overflow wraps like a C `int`. `__incl` is 1 for `..` and 0 for `..<`. An omitted end passes the last index as `__hi` and `__incl` as 1. When the result is negative, the count is 0:

```c
integer __n;
__n = __hi - __lo + __incl;
if (__n < 0) __n = 0;
```

If that count is 0 and the start is negative, the address is the base. `[0..-1]` does not form `&base[-1]`. Any other start is `&base[start]`, including a negative start with a positive count and a start past the object. The compiler does not check the start against a known length, at compile time or at run time, and it does not call `strlen`. `"hello world"[0..10]` is the 11 letters. `[0..4]` lowers to `&"hello world"[0]` and `5`. A string literal's last index is `((integer)sizeof("…") - 2)`, because `sizeof` counts the trailing null. `""[..]` has last index `-1` and length 0. A named `array[N]`, including a formal, uses `N - 1`. A C parameter `array[N]` decays to a pointer, so `sizeof` of that name is not the element count. There is no step, no from-the-end index, no reversed view, and no comparison of a range with a string.

That function is `__tmodc_range_len(lo, hi, incl)`. The call's hidden-length stamp is `-3`, so a count of 0 is still passed. The base, the start, and the end are stored once, in that order, immediately before the call. An omitted end stores the base, then reads the length from that stored value when the base is a call, a field, or an index. Another argument of the same call is evaluated when the call runs.

Hosted `main` stays `int main(int argc, char **argv)`, or `(void)` when the program has no parameters. The program function gains the length. The wrapper does not copy the program list onto `main`.

- `program kilo(args: ^char[])` is called as `kilo(argv, argc)`. `countof(args)` is `argc`. That count includes `args[0]` and excludes the `NULL` at `argv[argc]`.
- `program Demo(argc: integer, argv: ^char[])` lowers to `(integer argc, char **argv, integer argv_length)`. The wrapper calls `Demo(argc, argv, argc)`.
- `program Demo(argc: integer, argv: ^pchar)` is not a slice. The wrapper calls `Demo(argc, argv)`.

A module `function main` is emitted as written. `argv: ^char[]` there grows `argv_length`, and the operating system does not pass it. Write `argv: ^pchar`. Do not use `countof` on that formal.

Same-unit calls do not need `.mh`. An exported slice spells `[]` (**0.27.1.217**). Both sides insert the length from the type. There is no new export flag. A call through a procedure variable or a callable field uses that method type's formals and inserts the same count (**0.27.10.265**). `fp(buf)` and `box.h(buf)` pass the folded bound. A slice formal passes its hidden integer. An actual with no element count is the same error. A non-slice `VAR` or `REF` formal on a method type does not gain `&`. Parser unchanged.

#### Enumerations *Implemented (0.24.6–0.24.7)*

```mod-c
type Color = enum
	Red,
	Green,
	Blue
end

var c: Color = Green
```

`(* C: typedef enum { Red, Green, Blue } Color; *)`

Members are integer constants. Duplicate members are an error. Cross-module import uses `export enum` in `.mh`.

#### Sets of enumerations *Implemented (0.29.1.285–293).*

A **set** is a bit vector over a small enum, not a hash table. `SET OF E` is legal when `E` is an enumeration whose members are distinct constants in **0 .. 63**. The body is written in this unit, or it is imported from a `.mh` whose member lines carry the owner and the value (**0.29.1.293**). The value is one `uint64_t`. A named alias is `typedef uint64_t Name`. Julia/Python-style `Set` of arbitrary values is not this type. `SET` is a keyword (**0.29.1.285**). The lexer matches it in either case.

```mod-c
type NodeKind = enum
	NODE_FOR,
	NODE_WHILE
end

type NodeKindSet = set of NodeKind

const LOOP_KINDS: NodeKindSet = { NODE_FOR, NODE_WHILE }
var s: NodeKindSet = {}
s := { NODE_FOR }
assert LOOP_KINDS == { NODE_FOR, NODE_WHILE }
assert LOOP_KINDS != {}
s := s + { NODE_FOR }
assert NODE_FOR IN s
```

`(* C: typedef uint64_t NodeKindSet; static const NodeKindSet LOOP_KINDS = ((1ULL << NODE_FOR) | (1ULL << NODE_WHILE)); NodeKindSet s = 0; s = (1ULL << NODE_FOR); *)`

**Type (0.29.1.286, imported base 0.29.1.293).** The base is a type name. The enum body is in this unit, or it is an imported enum whose `.mh` member lines are `export const NODE_FOR complete NodeKind 0`. An alias of a local enum is a legal base (`type Hue = NodeKind`, then `set of Hue`). An imported enum with no owner and no integer on its member lines has an empty body here and is rejected. Each enumerator value is distinct and in 0..63. The enumerators stay integer constants. `const set of E` is a const set. `^set of E` is a parse error. `^NodeKindSet` is a pointer to the alias. `array[N] of set of E` and `array[N] of NodeKindSet` are rejected.

**Constructor (0.29.1.289).** `{ a, b, … }` uses the same braces as an array literal. The written set type decides. That type is the `:` on a declaration, the left side of `:=`, or the function result. A brace with no set type stays the array rule in §6.3. `{}` is mask 0 and needs that written type. A repeated enumerator is legal. Each element is an enumerator of that enum. Parentheses around the brace or the element are the same constructor. An integer, a constant that is not that enumerator, or a member of another enum is an error. A `CONST` set is a C object. It is not a folded integer. One element is `(1ULL << NAME)`. Several are `((1ULL << A) | (1ULL << B))`. Empty is `0`. The names are the enumerators.

**Equality and assignment (0.29.1.290).** `==` and `!=` on a set yield `bool`. Both sides are the same set. A brace on either side takes the other operand's set type. `set of Hue` and `set of NodeKind` match when `Hue` is that enum. `:=` requires that same set, as does a declaration initializer, a `return`, and a call actual whose formal is a set. `+=` and the other compounds are errors on a set. Integer `==` is unchanged. There is no implicit conversion to `cardinal 64`. An explicit `CAST` is a C cast, and the check uses the cast's target type. A pointer or an array is not a set value. `SET OF E` and `SET OF F` stay distinct.

**Membership and algebra (0.29.1.291).** `x IN s` yields `bool`. `s` is `SET OF E`. `x` is an enumerator of that enum, or a value of that enum. An integer and a member of another enum are errors. `IN` binds with `<`, so it is tighter than `+`. `s + t` is union, `s * t` is intersection, and `s - t` is difference. Both sides are that same set, and the result is that set. A brace takes the other operand's set type. A sum of two braces takes the set from `:=`, `==`, or `!=` (`s := {} + { NODE_FOR, NODE_WHILE }`). `|` and `&` stay integer operations and are errors on a set. `<`, `<=`, `>`, and `>=` are errors on a set. `FOR` does not read `IN`. The C forms are `(((s) & (1ULL << (x))) != 0)`, `(s | t)`, `(s & t)`, and `(s & ~(t))`. There is no runtime 0..63 check.

**Export (0.29.1.292).** An exported set is `export type NodeKindSet complete set of Name`. A field or a formal written `set of Name` uses that type-spec. A field or a formal written as the alias stays the alias. An exported const is `export const LOOP_KINDS complete set of Name`. The line carries the type and no mask integer. The mask stays in the `.h`. An imported set does not walk the enum again. `IN`, `+`, `*`, `-`, `==`, `!=`, and `:=` on that value are legal. `{}` is legal. `^set of Name` is rejected.

**Imported enum (0.29.1.293).** An exported enumerator is `export const NODE_FOR complete NodeKind 0`. The enum line stays `export enum NodeKind complete`. `{ NODE_FOR }` in another unit is legal when that enum and that member are imported. `type Local = set of NodeKind` uses the same body. The 0..63 check sees every valued member in the `.mh`, including a name the import list does not mention. A constructor still names a member that was imported. The ordinal is that check. A use of the enumerator keeps the C name when this unit also imports the enum, so the mask stays `(1ULL << NODE_FOR)`. A use in a unit that imports only the enumerator emits the ordinal. `export const Red complete` and `export const Limit complete 16` still parse. A line with no owner and no integer does not add a member. A `.mt` line has no value yet, so it does not either.

Not v1: `SET OF integer` / `char` / structs; more than 64 members; `FOR x IN s`; heap sets.

The approved set surface is in. See `CURRENT.md`.

#### Records (`STRUCT`)

A struct is a fixed number of named fields, possibly of different types. A nested struct is a named type used as a field type. An anonymous nested union is a field (*0.27.4.228*, §5.4.1).

**Examples:**

```mod-c
type Date = struct
	day, month, year: integer
end

type Person = struct
	name: array[32] of char
	age: integer
	born: Date
end

var d: Date
d.day := 28
d.month := 8
d.year := 2026
```

`PACKED` is available on structs (see syntax). Field lists may group trailing types (`x, y: integer`).

#### Method types

A `TYPE` whose RHS is `PROCEDURE` / `FUNCTION` is a first-class procedure type (C function pointer). See §8.3.

```mod-c
type TFn = function (n: integer): integer
var fp: TFn
```

### 5.4.0 Record extension (`STRUCT` … `EXTENDS`) — Oberon model *Implemented (0.24.13)*

TMod-c treats **`EXTENDS` as record / struct extension**, not as a class system. Single inheritance; base as prefix. A future **`CLASS`** is out of scope.

#### Intent (locked)

| Rule | Meaning |
|------|---------|
| **Single inheritance only** | At most one `EXTENDS` base type |
| **Base at offset 0** | Child layout begins with a full parent value |
| **Flat field namespace** | Parent and child fields form one set of names |
| **No name clashes** | A field name must be unique along the entire chain |
| **Access** | `c.x` whether `x` was declared on the child or on a base |
| **Synthetic `base`** | On **EXTENDS** types only: reserved name for the embedded parent (`c.base`). Plain structs may use a field named `base` |
| **Upcast (by value)** | Child where parent is required — **Done (0.24.16)**; C `.base` × N |
| **Upcast (pointer / `REF`)** | `^Child` where `^Parent` is required; `REF Parent` + Child actual — **Done (0.26.5.175)** |
| **`AS` ancestor** | `g as Parent` → `.base` × N, not `(Parent)g` — **Done (0.26.5.175)** |
| **`p^.field`** | Parent fields through postfix `^` — **Done (0.26.5.175)** |
| **`p.field` auto-deref** | Same as `p^.field` when `p` is `^T` — **Done (0.26.5.176)**. C `(*(p)).field` then `.base` × N |
| **No vtable / no hidden RTTI** | Compile-time layout only. No `IS` / type guards on structs |
| **Parent-chain methods** | `c.m()` binds `Parent::m` when `c` is `Child` / `^Child` — **Done (0.26.5.180)**. Static lookup; Child shadows Parent |

#### C lowering — option A (chosen)

Named embedded base member (portable C11). Not GNU anonymous structs; not flattened parent fields (option B).

```c
typedef struct Parent { /* … */ } Parent;
typedef struct Child {
    Parent base;     /* always first — offset 0 */
    /* child-only fields */
} Child;
```

| Layer | Behavior |
|-------|----------|
| **TMod-c source** | `c.x` for any unique field on the chain |
| **Generated C** | Parent fields via `.base` (`c.base.x`); multi-level `g.x` → `g.base.base.x` |
| **Upcast codegen** | Insert `.base` × N (not a blind struct cast) |

#### Example

```mod-c
type Parent = struct
	name: array[20] of char
end

type Child = struct extends Parent
	age: integer
end

var c: Child
c.name := …           (* parent field; C: c.base.name *)
c.age := …            (* child field;  C: c.age *)
use_parent(c)         (* auto-upcast by value; C: use_parent(((c).base)) *)
use_parent(c.base)    (* equivalent explicit parent value *)
p := @c               (* ^Child *)
use_parent_ptr(p)     (* ^Child where ^Parent; C: &((*(p)).base) *)
q := c as Parent      (* C: ((c).base) — not (Parent)c *)
k := p^.name          (* parent field; C: (*(p)).base.name *)
k := p.name           (* auto-deref; same peel; C: (*(p)).base.name *)
(* type Bad = struct extends Parent; name: integer end  — clash *)
(* type Bad2 = struct extends Parent; base: integer end — 'base' reserved *)
```

`p[i]` auto-deref for pointer-to-array and instance method on `^T` — **Done (0.26.5.178)** (§5.3 / §8.3). Parent-chain `c.m()` / `pc.m()` — **Done (0.26.5.180)** (§8.3). C-index `p[i]` when `p` is `^T` and `T` is not an array — **Done (0.26.7.191)** (§5.3 / §6.2 / §8.3).

### 5.4.1 Union types *Implemented (0.24.12)*

C-compatible **overlapping** members — sibling of `STRUCT`, **not** `EXTENDS`. **Not** language-level tagged unions.

```mod-c
type Value = union
	i: integer
	f: real
	p: ^char
end

var u: Value
u.i := 3
u.f := 1.5            (* overlays u.i — C-like; no active-member check in v1 *)
```

No `EXTENDS` on a named union. An anonymous nested union is a field written `union` … `end` with no name, inside a `struct` or a named `union` (*0.27.4.228*). Its members are in scope on the enclosing aggregate. A name that is also a field of the parent, a sibling promoted member, or an `EXTENDS` ancestor is an error. Nested anonymous unions are allowed. A nested struct stays a named type. A named `type T = union` is unchanged.

```mod-c
type Arm = struct
	n: integer
end

type Box = struct
	tag: integer
	union
		a: Arm
		b: integer
	end
end

var box: Box
box.tag := 1
box.a.n := 7          (* overlays box.b *)
```

C is an unnamed `union { ... };`. There is no extra dot for the union itself. `.mh` spells that field `union (a: Arm, b: integer)` inside the one-line field list. `@format` stays 1.

### 5.5 Built-in type names

Reserved lowercase prelude names: `bool`, `byte`, `char`, `integer`, `cardinal`, `real`, `string` (see §10).

Of these, only **`integer`**, **`cardinal`**, **`real`**, and **`string`** may be **bound once per compilation unit**:

- by a top-level `TYPE` alias, or  
- by importing that type name from another module (e.g. a pack such as `tmodc.lp64`).

A second binding of the same name in the same unit is an error. Binding affects **only that compilation unit**. If a name is never bound, the **compiler default** applies (§10.1).

`bool`, `byte`, and `char` are **not** rebindable. Width forms (`integer N`, …) are **not** rebindable names; they are type constructors on the RHS / in type positions. Closed *N:* 8/16/32/64 for integers; 32/64 for `real`. `integer 128` is illegal until the closed set is extended.

*Status: Phase A (0.24.18); widths (0.26.5); import-as-bind and `.mh` width tails (0.26.5.174); alias RHS and in-tree packs (0.26.8.194). Build-time defaults parked indefinitely (12 October 2026) until another architecture can prove them. Unbound units stay `cint`.*

**Examples:**

```mod-c
type integer = integer 64     (* this unit: integer is int64_t *)
type i32 = integer 32         (* alias; width form is not a bindable name *)
var x: integer
var w: integer 32
(* type integer = long
   type integer = int           — second bind: error *)
import integer from "fixtures/lp64.mh"   (* import is the one bind *)
```

---

## 6. Expressions and designators

Expressions denote rules of computation. Parentheses group. Assignments are **not** expressions.

### 6.1 Assignments are not expressions *Implemented*

`:=` and compound assignments are **statements only**. This avoids C-style “assignment in condition.”

**Examples:**

```mod-c
i := 0
(* if (i := f()) then …  — not TMod-c *)
if i == 0 then … end
```

### 6.2 Designators

`designator = qualident { selector }` with selectors `.`, `[]`, `^`.  
Address-of is a **prefix expression** (`@`), not part of a designator — so **`@n := …` is not an assignment target**. `@` of a `LET` or declaration `CONST` is a semantic error (*0.26.5.183*; §4.2). `@` of a `VAR` (including `@n` then `let pc: ^T = @n`) is legal.

If `A` is an array, `A[E]` is the element at index `E` (`E` is `integer`). If `r` is a struct, `r.f` is field `f`. If `p` is a pointer, `p^` is the pointee; `p^.f` and auto-deref `p.f` are a field of the pointee, including **EXTENDS** parent fields (**`p^.f` Done 0.26.5.175; `p.f` Done 0.26.5.176**). Auto-deref `p[i]` when `p` is a pointer-to-array — **Done (0.26.5.178)** (§5.3); not `^char[]` `argv[i]`. If `p` is `^T` and `T` is not an array, `p[i]` is the `i`-th `T` (C `p[i]`); type is `T` (same strip as `p^`) — **Done (0.26.7.191)**. **Written `^` first (0.26.8.196):** `tokens: ^sds` with `type sds = ^char` yields `tokens[0]: sds` (keep the name; do not chase the alias before stripping). `x: sds` with no extra `^` still indexes the buffer (`char`). Instance `p[i].method` then follows ordinary named-owner rules (`tokens[0].length()`). Instance `p.method` when `p` is `^T` — **Done (0.26.5.178)** (§8.3). Parent-chain `c.method` when the method is on an `EXTENDS` ancestor — **Done (0.26.5.180)** (§8.3). Postfix `^` may chain (`p^^`) — legal, not preferred; see §5.3 / Power of Ten rule 9.

**Examples** (see types in §5):

```
i              (* integer *)
a[i]           (* element *)
d.day          (* field *)
p^.key         (* pointer then field — one peel *)
p.key          (* auto-deref; same as p^.key *)
pv[i]          (* auto-deref pointer-to-array; same as pv^[i] *)
row[at]        (* ^ERow C-index; type ERow; C row[at] *)
row[at].updateRow()  (* instance on indexed ^T; C ERow__updateRow(&row[at]) *)
pp.getX()      (* instance on ^Point; same peel as pp^.getX() *)
t.left^.key
t.left.key     (* auto-deref through a pointer field; the struct that declares left must be visible, §5.3 *)
argv[i]        (* ^char[] — one index; not a pointer-to-array peel *)
@i             (* address-of; expression, not a designator target *)
(* &i  — illegal as address-of: '&' is bitwise AND; use '@'  — 0.26.5.186 *)
```

Growable C buffer (`realloc` of `^T`), not a pointer-to-array:

```mod-c
type ERow = struct
	size: integer
end
type pERow = ^ERow
procedure ERow::updateRow(ref row: ERow)
begin
	(* … *)
end ERow::updateRow

var row: pERow
row[at].size := n
row[at].updateRow()     (* C: ERow__updateRow(&row[at]) *)
```

`row[at].updateRow()` works because the index of `pERow` has type `ERow`. The alias name is a different owner: `row.updateRow()` looks up `pERow::updateRow`. A receiver written `var q: ^ERow` calls `ERow::updateRow`, as does `row^.updateRow()`. See §8.3.

### 6.3 Operators

Precedence is C-like: conditional `? :`, then `or`, `and`, equality (`==`, `!=` / `<>`), relational, infix method names, shifts, additive, multiplicative (`*`, `/`, `DIV`, `MOD`, `%`), power `**` (right-associative), unary (`not`, `~`, `+`, `-`, `^`, `@`).

An infix method name sits between the shifts and the comparisons (**0.29.1.295**). `p add q` is the call `p.add(q)`. The name is an identifier, so `and`, `or`, `xor`, `div`, `mod`, and `in` are not this form. Every such name shares that one rung and associates left. `5 nand 3 == -2` is `(5 nand 3) == -2`. The declaration must be tagged `INFIX` (§8.3). A dotted call does not use this rung.

`@e as T` is `(@e) as T` (**0.26.10.206**). The operand of `@` is a postfix. `as` stays tighter than `&` and the arithmetic operators: `exp & 1 as cardinal` is `exp & (1 as cardinal)`. Other prefixes still apply outside the cast: `-n as integer` is `-(n as integer)`, and `^p as T` is `^(p as T)`.

Logical `and` / `or` are sequential (short-circuit), like C `&&` / `||`.

**Examples:**

```
1987                 (* integer *)
i DIV 3
not p or q
(i + j) * (i - j)
(0 <= i) and (i < 100)
t.key == 0
x < 0 ? -x : x
n as integer 64
CAST(integer, c)
```

`cond ? a : b` has the type of `a` when `a` and `b` have the same static type (**0.26.10.203**). One alias step counts (`type Count = integer` matches `integer`). Name, width, pointer, array, and `const` all count. `integer`, `integer 32`, `cardinal`, and `real` are distinct types. An arm with no type leaves the conditional untyped. The condition is unchecked, as with `IF`.

A non-empty brace list whose elements share one static type has type `array[N] of T`. `N` is the element count. `T` is that shared type. The comparison is the same one static type as `? :`. A nested brace is an element, so `{ { 1, 2 }, { 3, 4 } }` is `array[2] of array[2] of integer`. An empty `{}`, an element with no type, or two elements that differ has no type. `true`, `false`, and `nil` still have no type, so a brace list of those has no type. A declaration that omits `:` then reports `cannot infer type from initializer`. A written `:` is the type of the declaration. That covers a record initializer (`let q: Point = { 3, 4 }`) and a `SET OF` constructor when that written type is the set (**0.29.1.289**). A brace beside `==` or `!=` takes the other operand's set type (**0.29.1.290**). A brace beside `+`, `*`, or `-` does the same (**0.29.1.291**). A brace with no set type stays the array. The brace list does not replace a written type. Two ternary arms that are brace lists use that same rule: equal bounds and element types give the array type; different bounds are an error.

A string literal has type `string`. In `? :`, `string`, `^char`, and `const ^char` are three types. `as` gives that arm the target type (`"no filetype" as pchar` has type `pchar`).

`IN` is *Planned* as set membership (`x IN s` for `SET OF` enum; §5). It is not a type guard. `IS` is **dropped** (no RTTI / no `IS` on structs). The lexer does not reserve it (**0.27.8.255**). `is` is an identifier.

### 6.4 Casts

Prefer postfix **`AS`**. `CAST(type, expr)` is also accepted.

```mod-c
r := i as real
w := n as integer 32
```

---

## 7. Statements

Statements denote actions. A statement may be empty. Structured statements contain statement sequences.

### 7.1 Control structures

`IF`, `SWITCH` (no fallthrough; **required** `ELSE`), `WHILE`, `REPEAT`, `FOR`, `LOOP`, `BREAK`, `CONTINUE`, `RETURN`, `DEFER`, `ASSERT`.

**`WHILE … BY`:** not planned; use `defer` at loop head for an end-of-iteration step.

#### If

```mod-c
if ch >= "A" and ch <= "Z" then
	ReadIdentifier
elsif ch >= "0" and ch <= "9" then
	ReadNumber
else
	ReadOther
end
```

#### Switch *no fallthrough*

```mod-c
switch c of
	case Red:    name := "red"
	case Green:  name := "green"
	case Blue:   name := "blue"
	else:        name := "?"
end
```

`ELSE` is mandatory and is the last arm. Comma labels on one `CASE` share one body. There is no fallthrough from one arm into the next. Each arm lowers to its labels, the body, and one C `break`. `ELSE` lowers to `default:`.

**Else labels *Implemented (0.27.7.242)*.** Constants that share the else body are written after `else`. The list ends with `default`. A scan still sees `else` first:

```mod-c
switch kind of
	case Node_Inc, Node_Dec:
		emit_inc_dec()
	else Node_Paren, Node_Call, default:
		emit_unhandled()
end
```

`else:` is the residual alone. `else default:` is that same arm. A list that names a constant ends with `default`, and `default` is the last item. `else Node_Paren, Node_Call:` and `else default, Node_Paren:` are errors.

Those constants and every unnamed value select that one arm. A folded integer value appears once among the `CASE` labels and these labels. A character literal matches another character literal with the same token text. `case 'a'` and `case 97` stay separate in that check. A folded `const C = 'a'` is the integer 97 (**0.27.10.267**), so `case C` shares that integer. The error is `semantic_switch_note: duplicate switch label`. A label that does not fold is left to the C compiler. `default` is a keyword (`default`, `Default`, and `DEFAULT`) and is not looked up as a constant. Generated C lists the names and ends the arm with `default:`, so the default label is last in the switch (MISRA C:2012 Rule 16.5; MISRA C:2004 Rule 15.3):

```c
case Node_Paren:
case Node_Call:
default:
    emit_unhandled();
    break;
```

The named labels are what `-Wswitch-enum` checks. The required `ELSE` remains the default for a value outside the enumeration (MISRA C:2012 Rule 16.4).

#### While / repeat / for / loop

```mod-c
while j > 0 do
	j := j DIV 2
	inc(i)
end

repeat
	k := k + 1
until k >= n

for i := 1 to n do
	sum := sum + a[i]
end

for i = 1 to n do
	sum := sum + a[i]
end

for c = 'A' to 'Z' do
	(* char index, from the start literal *)
end

for i: integer = 0 to n do
	(* … *)
end

for i := n downto 1 by 1 do
	(* … *)
end

loop
	if done then break end
end

while p <> nil do
	bound 4096
	p := p^.next
end

loop
	bound 0
	(* idle task loop: no counter *)
end
```

`for i :=` assigns a variable already in scope. `for i =` and `for i: T =` declare an index whose scope is the loop (*0.27.2.221*; index type *0.27.3.227*). On `for i =`, an omitted type is the type of the start expression. A numeric literal is `integer`, so `for i = 1 to n` stays `integer`. An unknown start type is `integer`. `for i: T =` uses `T`. `for i :=` uses the variable's type. A type is legal when C can step it with `++` or `--`: `integer`, `int`, `char`, `size_t`, `cardinal`, `byte`, an enumeration, or a pointer. `real`, `bool`, `string`, arrays, and structs are rejected. Both bounds use that test, so `for c = 'A' to 'Z'` is legal. An enumeration constant is typed `integer`, so `for i = Red to Blue` is an `integer` loop. `for e: Color = Red to Blue` is the enumeration. The loop index may shadow an outer variable. After `end`, that outer variable is unchanged. Writing `=` where the source had `:=` leaves the outer variable unchanged. The body must not assign, `INC`, or `DEC` the control name. Bounds and `BY` are evaluated once at entry. `for i: integer :=` is a parse error.

**`BOUND` (0.27.5.232, item 25).** Optional on `WHILE`, `REPEAT`, and `LOOP`, after `DO` / `REPEAT` / `LOOP` and before any `INVARIANT`. One const-expression, then end of statement. `FOR` has `TO` / `DOWNTO` and does not take `BOUND`. An omitted bound leaves the loop as it is. A second `BOUND` is a parse error.

The value is a compile-time integer. The largest value the folder can trust is **2,147,483,647** (`2^31 - 1`). Default `integer` is C `int`, 32 bits on this host. The folder parses the literal with `strtol` into a `long`, then stores an `integer`. A number above that maximum is cut to 32 bits before the sign check. It is not a wider ceiling. A result that is negative is an error. `0` is legal only on `LOOP`. That is the idle loop: no counter. A unit that rebinds `integer` to `integer 64` does not widen the value the compiler folds.

A positive bound wraps the loop and counts body entries. The counter is `cardinal __bound_l{line}_c{column}`, starting at 0. At the start of the body, before `INVARIANT`, the generated C checks `assert(__bound < Nu)` and then increments. That many entries are allowed. The next entry aborts. `CONTINUE` still costs a trip. `BREAK` does not check again. `--assert-off` omits the counter. `--dbc-off` leaves it. `BOUND` is a trip ceiling. It is not a `REQUIRE`, `ENSURE`, or `INVARIANT` clause (§7.5). `--pot` is not this build.

Statements after `RETURN`, `BREAK`, or `CONTINUE` in the same sequence are **unreachable**. Since **0.26.8.196** this is a **warning** (it was a fatal parse error from 0.24.3). Those statements are still omitted from the AST. A C preprocessor line may follow `return` (for example `#endif` after `sdsTest`). An early exit inside a nested `if` does not mark the rest of the enclosing sequence unreachable.

### 7.2 Calls and discarded results *Implemented (Policy A — 0.24.15)*

| Form | Intent |
|------|--------|
| `proc()` | Call with **no useful result** (procedure, or untyped foreign import) |
| `x := f()` | Use function result |
| `(f())` | Call and **intentionally discard** result |

A bare call as a statement is an error when the result type is **known**. Unknown result (procedure, untyped `printf`) may be called bare. C may lower discards as `(void) f(...)`.

**Examples:**

```mod-c
printf("n=%d\n", n)     (* unknown C result: bare OK *)
x := f()
(f())                   (* discard known result *)
(* f()  — error if f is a typed function *)
```

### 7.3 `DEFER` *Implemented (core)*

`DEFER statement` schedules work on **scope exit**, LIFO (last deferred runs first). Primary tool for pairing acquire with release.

**Runs** only if control **passed that `DEFER`** (*0.26.5.187*). Then LIFO on language-level exit of that scope: falling off the end, **`RETURN`**, **`BREAK`**, and **`CONTINUE`**. A `return` in a nested `if` **before** a later `defer` in the same `BEGIN`/`END` does not run that defer. Nested scopes run their own defers when *they* exit.

**Does not run** if the process **aborts** or calls C **`exit`** (or `_Exit`, `abort`, a failing `assert` / `REQUIRE` / `ENSURE` that aborts). Like C, TMod-c has **no exception processing** — there is no `try`/`finally`, no unwind past `exit`. Resource cleanup across a hard abort is the operating system’s job.

**Examples:**

```mod-c
procedure load(path: string)
begin
	var f: ^FILE = fopen(path, "r")
	if f == nil then return end
	defer fclose(f)
	(* … use f; RETURN still closes *)
end

for i := 1 to n do
	defer printf("iter %d done\n", i)
	if i == 3 then break end      (* defer for this iteration still runs *)
	if i == 1 then continue end
end
```

`(* C: not a destructor; compiler inserts the deferred statement before each in-scope RETURN/BREAK/CONTINUE and at the closing brace. exit(1) skips it. *)`

A valued `return` stores the result in `__ret_l` plus the source line only when a `DEFER` that this `return` will run is already in scope (*0.28.1.277*). The value is assigned, those defers run, and the function returns the temporary. A valued `return` with no reached `DEFER` is `return` of the expression. `ENSURE` still runs before that return.

### 7.4 `INC` / `DEC` / `ASSERT`

```mod-c
inc(i)
inc(i, 2)
dec(n)
assert i >= 0
```

`ASSERT` lowers to C `assert`. `INC`/`DEC` on a `REF` formal require **`VAR`** for the bare name, like `:=`. A bare formal's copy may use `INC`/`DEC` (**0.27.11.268**). `CONST` forbids both.

`ASSERT` is a **statement** (anywhere a statement is allowed). `REQUIRE` / `ENSURE` / `INVARIANT` are **contract clauses** with fixed positions (§7.5), not general statements.

### 7.5 Design by contract (DbC) *Implemented (core)*

TMod-c supports a small **Eiffel-style** contract: executable boolean expressions that document and check what a block or loop owes its caller and itself. They are not comments. A false contract is a failed C `assert` (abort in a typical host build).

| Clause | Role | Where it may appear |
|--------|------|---------------------|
| **`REQUIRE` expression** | **Precondition** — must hold on **entry** | Immediately after `BEGIN`, before the statement sequence |
| **`ENSURE` expression** | **Postcondition** — must hold on **exit** (including `RETURN`) | After the statement sequence **and after** the block’s `RETURN` (if any); immediately before `END`. **Not** before `RETURN`. |
| **`INVARIANT` expression** | **Loop invariant** — must hold at the invariant point of each iteration | Immediately inside `WHILE` / `FOR` / `REPEAT` / `LOOP`, before the body statements |

Keywords are case-insensitive (`require`, `REQUIRE`). Parentheses around the expression are optional (`require p <> nil` or `require (p <> nil)`).

**Not** class/object invariants on `STRUCT`. **Not** a separate proof language. Side effects in a contract expression are allowed by the grammar and **discouraged** (same as Holzmann: assertions should be observational).

**`ASSERT` vs DbC:** `ASSERT` is an ad-hoc check in the middle of a body (Power of Ten rule 5: many assertions). `REQUIRE`/`ENSURE`/`INVARIANT` name **entry**, **exit**, and **loop** obligations so a reviewer can see the contract without reading the whole body. Loop `BOUND` (§7.1) is a trip count, not one of these clauses. `--dbc-off` removes the three clauses and leaves a `BOUND` counter in place.

**C lowering:** each clause becomes `assert(expr); /* precondition */` (or `postcondition` / invariant). A compiler flag (`dbc_off`) omits them. `<assert.h>` is in the generated prelude.

**Nil:** `nil` belongs to **pointer types**. `require p <> nil` is for `p: ^T`. A `REF n: integer` is the object, not a nullable pointer — do not write `require n <> nil` to mean “the caller passed a real variable” (see §8.2 and `parameter-passing.md`).

**Examples:**

```mod-c
procedure bump(ref c: TCounter, n: integer)
begin
	require n >= 0
	c.n := c.n + n
	ensure c.n >= n
end bump

recursive function Fact(n: integer): integer
begin
	require n >= 0
	if n <= 1 then
		return 1
	end
	return n * Fact(n - 1)
	ensure n >= 0
end Fact

procedure load(path: string)
begin
	require path <> nil
	var f: ^FILE = fopen(path, "r")
	if f == nil then return end
	defer fclose(f)
	(* … *)
	ensure true                       (* or omit ENSURE *)
end
```

`ENSURE` is evaluated on the way out of the **block** (codegen re-emits postconditions at return sites). In source it **follows** `RETURN`: locked when 0.25 closed / 0.26 opened — there is no `ENSURE` then `RETURN`. There is **no** special `Result` / `old` syntax in v1: a function postcondition can mention formals and (if still in scope) locals, not a built-in result name. Assign to a local, `RETURN` that local, then `ENSURE` it.

```mod-c
function clamp(n, lo, hi: integer): integer
begin
	require lo <= hi
	var r: integer = n
	if r < lo then r := lo end
	if r > hi then r := hi end
	return r
	ensure (r >= lo) and (r <= hi)
end clamp
```

Loop invariant — checked at the start of each iteration (and thus before the body for `WHILE` / `FOR` / `LOOP`; at the corresponding point for `REPEAT`):

```mod-c
i := 0
while i < n do
	invariant i >= 0
	invariant i <= n
	inc(i)
end
```

Several `REQUIRE` / `ENSURE` / `INVARIANT` lines may appear; each is a separate `assert`. Nested `BEGIN`…`END` blocks may have their own contracts.

```mod-c
begin
	require p <> nil
	require n > 0
	(* statements *)
	ensure p^.n >= 0
end
```

`(* C: assert(p != nil); /* precondition */  …  assert(p->n >= 0); /* postcondition */ *)`

---

## 8. Procedures, functions, and parameters

### 8.1 Procedure vs function

- **`PROCEDURE`** — no result type.  
- **`FUNCTION`** — has a result type; the body must `RETURN` a value.  

Avoid “returns void” as a type. C `void *` is `^opaque` (§5.2), not a type named `void`.

**`INFIX` (0.29.1.295):** a prefix on `PROCEDURE` or `FUNCTION`, in either order with `RECURSIVE`. The use `p name q` is §6.3 and §8.3. A declaration that is not an instance method with one formal after the receiver is an error.

**`RECURSIVE` (direct calls 0.25.4, same-unit cycles 0.27.10.264):** required on the completing declaration of a procedure or function that calls itself directly. It is also required on every procedure or function in a cycle of named calls in the same unit. The direct check reports the self-call at the call. The cycle check reports the first procedure on the cycle that lacks the tag, and names the procedure it calls. A call through a function pointer or a callable field is not an edge. A call into another unit is not an edge. The module `begin` block is in that graph. The module entry has no `RECURSIVE` tag. A module that calls only its own entry is not reported.

**Examples:**

```mod-c
procedure Swap(var a: integer, var b: integer)
begin
	var temp: integer = a
	a := b
	b := temp
end Swap

recursive function Fact(n: integer): integer
begin
	if n <= 1 then
		return 1
	end
	return n * Fact(n - 1)
end Fact
```

`(* C: void Swap(integer *a, integer *b);  integer Fact(integer n); *)`

### 8.2 Parameter modes *Implemented (0.25.0 / item 20; bare copy assign 0.27.11.268)*

Formals may be prefixed with **`VAR`**, **`REF`**, or **`CONST`**. Parameter **`CONST`** is a **passing-mode / deep read-only** qualifier — not a compile-time `CONST` declaration.

| Mode | Bare name as LHS of `:=` / `INC` / `DEC` | Through designator (`p.x`, `a[i]`, `p^`) |
|------|------------------------------------------|------------------------------------------|
| **`VAR p: T`** | **Allowed** | Allowed |
| **`REF p: T`** | **Forbidden** | Allowed |
| **Bare `p: T`** | **Allowed** (the copy; **0.27.11.268**) | Selectors if used; writes hit the copy |
| **`CONST p: T`** | **Forbidden** | **Forbidden** (deep freeze) |

**Scalar `REF n: integer`:** no fields → effectively read-only for updates. Use **`VAR`** to change the caller’s integer. A bare `n: integer` may assign the copy. That does not change the caller.

**`VAR` / `REF` vs stacked pointers:** C out-parameters and “pointer to the caller’s object” are **`VAR p: T` / `REF p: T`**, not `^^T`. That is how TMod-c keeps APIs to one `^` in source (Power of Ten rule 9 on types; §5.3). Field auto-deref on `^T` (`p.x`) is **Done (0.26.5.176)** and does **not** replace `VAR`/`REF`. An instance method whose first formal is written `^Owner` is **Done (0.29.2.307)**. §8.3.

**Bare formals are by-value** in C (expression actuals allowed). The copy may be assigned (**0.27.11.268**). They are **not** full `REF` at the ABI. `REF` still forbids a bare-name assign. `CONST` and `CONST REF` still forbid a write through the formal. See [`parameter-passing.md`](parameter-passing.md).

**C `...` last formal (0.26.7):** After at least one named formal, `, ...` is legal and lowers to C `, ...`. TMod-c does **not** type extra actuals and has **no** `va_list` / `va_arg` builtin. Extra actuals at the call site already parse; the C compiler accepts them only because of the emitted ellipsis. Consuming them is FFI: `import va_list, va_start, va_end from "stdarg.h"` and `vprintf` / `vsnprintf`. Illegal: `procedure f(...)` (no named formal); `...` not last; `PROGRAM` / `MODULE` parameter lists. `.mh` may write `(string, ...)`.

**Examples:**

```mod-c
procedure Swap(var a: integer, var b: integer)
	(* … *)
procedure Scale(ref p: Point, n: integer)     (* mutate p.x; cannot p := … *)
procedure Show(const p: Point)                (* no writes through p *)
procedure Id(n: integer): integer             (* bare: by-value; n := changes the copy *)

Swap(x, y)          (* auto-& → Swap(&x, &y) *)
Scale(pt, 2)
Show(pt)
k := Id(a + b)      (* expression actual: needs bare, not VAR/REF on T *)

procedure log_msg(fmt: string, ...)
begin
	var ap: va_list
	va_start(ap, fmt)
	vprintf(fmt, ap)
	va_end(ap)
end
```

| Formal | Typical C |
|--------|-----------|
| `VAR` / `REF` on non-pointer `T` | `T *p` |
| `REF p: ^T` | `T *p` |
| `VAR p: ^T` | `T **p` |
| Bare `p: T` | `T p` |

Expression actuals (`a + b`, `g()`) are **illegal** for `VAR`/`REF` on non-pointer `T` (no address). `REF p: ^T` does not auto-`&`.

### 8.3 Type-qualified methods *Implemented (0.23.9–0.25.3; 0.26.4; `^T` instance 0.26.5.178; `Type::m(p)` 0.26.5.179; parent-chain 0.26.5.180; C-index `p[i].m()` 0.26.7.191; named-type owner 0.26.8.196; type call 0.26.12.212; `^Owner` formal 0.29.2.307)*

Methods are ordinary `procedure` / `function` declarations whose name is **`Type::identifier`**. They are **not** declared inside `STRUCT` bodies. C mangling: `Type::name` → **`Type__name`**. A package prefix on that name is §3.2: `tmodc.arena.Point::print` lowers to `tmodc__arena__Point__print`. `obj.print()` still needs a selective `import Point::print`. A receiver written `fixtures.starpack.Point` uses `Point` for that lookup (**0.27.9.259**).

Classification uses the **written type of the first formal** only. The formal’s name is free (need not be `self`). The **owner is the name**, not the layout after aliases: `type sds = ^char` then `s: sds` is instance; `s: ^sds` is not (**0.26.8.196**). Do not treat a named pointer alias as “not a type.” A first formal written `^Owner`, including `const ^Owner`, is instance (**0.29.2.307**). `^^Owner` and an array formal stay static.

**A pointer alias is not a written `^`.** `type pERow = ^ERow` makes `pERow` its own name. For a type-bound call, `var row: pERow` looks up `pERow::updateRow`. `var q: ^ERow` looks up `ERow::updateRow`, because the `^` is written at the use site and the name under it is `ERow`. `row^.updateRow()` and `row[i].updateRow()` also call `ERow::`: the caret and the index both yield `ERow`. Field auto-deref still follows the alias, so `row.size` stays legal. Declare `pERow::updateRow(row: pERow)` when the alias itself should own the method, the same way `sds` and `Handle` do.

| Kind | First formal | Call |
|------|----------------|------|
| **Instance** | Written name is the owner `Type`, or one written `^Type` (**0.29.2.307**) | `Type::m(obj, …)` and `obj.m(…)`; `p.m(…)` when `p` is written `^Type` peels a by-value formal (**0.26.5.178**) and passes `p` when the formal is `^Type` (**0.29.2.307**); a TYPE alias of that pointer is a different owner (`type pERow = ^ERow`, then `row: pERow` looks up `pERow::`, not `ERow::`) (**0.26.8.196**); `Type::m(p)` when `p` is `^Type` (**0.26.5.179**); `c.m()` / `pc.m()` when `m` is on an `EXTENDS` ancestor (**0.26.5.180**, caret formal **0.29.2.307**); `p[i].m()` when `p` is `^Type` (**0.26.7.191**); `tokens[0].m()` when `tokens` is `^sds` (**0.26.8.196**) |
| **Static / factory** | No formals, or first type ≠ `Type` | **`Type::m(…)` only**, and `Type(…)` when the method is `Type::Type` (**0.26.12.212**) |

**Calling the type name.** `Ident(...)`, when `Ident` is a declared type, is the call `Ident::Ident(...)` if that function is in scope. The type may be a struct, a union, an enum, an alias, a method type, or a named opaque (`type Handle = opaque`). The alias is its own name: `type Alias = Point` calls `Alias::Alias`, not `Point::Point`. Prelude names such as `integer` have no declaration of their own and stay non-callable. The keyword `opaque` is not a type name, so `opaque(...)` and `opaque::opaque` are not this form. `^opaque` has no name and owns no method. A free `function Ident()` cannot share the ordinary name with `type Ident`. The explicit call `Ident::Ident(...)` remains. Another unit lists the function in its import (`import Ident, Ident::Ident`). The lookup does not walk `EXTENDS`. C is still `Ident__Ident`. When `Ident::Ident` is an instance method, the peel above applies. A declared type with no `Ident::Ident` is an error.

**`INFIX` (0.29.1.295).** The prefix marks an instance method that may be written between the receiver and one argument. `infix function Point::add(self: Point, other: Point): integer` makes `p add q` the same call as `p.add(q)`. Both lower to `Point__add`. The dotted call stays legal when the tag is absent. The infix spelling requires the tag on the completing declaration. `INFIX` and `RECURSIVE` may appear in either order, each once.

The receiver's written type is the owner, as for any instance method. `infix function Point::add(self: ^Point, other: Point)` is legal (**0.29.2.307**). `p add q` requires `p` to be a `^Point`. A `Point` value on the left is `semantic_resolve_call: ^Type method requires a ^Type receiver`. A static method and a free procedure are `semantic_check_infix_decl: INFIX requires an instance method`. The parameter list is the receiver plus one formal. No extra formal, two extra formals, and `...` are `semantic_check_infix_decl: INFIX requires one parameter after the receiver`. `const` or `var` on that receiver stays legal when the written type is the owner. The check runs on every tagged declaration, including `FORWARD` and `EXTERN`. `infix var` is a parse error.

Another unit uses the method when the `.mh` line says `export infix function Point__add complete instance Point (Point, Point) : integer` and the import lists `Point::add`. `p add q` and `p.add(q)` are both legal. A line without `infix` still parses. `p mix q` on that method is `semantic_resolve_call: infix call requires INFIX`.

Method-typed **fields** are Oberon procedure variables: `obj.field(args)` → `(obj.field)(args)` — **no** auto-receiver. If the same identifier is both an instance method and a method-typed field, `obj.name(...)` is a **compile-time error**; use `Type::name(obj, …)`.

**Examples:**

```mod-c
function Point::getX(self: Point): integer
begin
	return self.x
end Point::getX

function Point::new(x: integer, y: integer): Point
begin
	var p: Point
	p.x := x
	p.y := y
	return p
end Point::new

function Point::Point(x: integer, y: integer): Point
begin
	return Point::new(x, y)
end Point::Point

procedure Point::print(self: Point)
begin
	printf("(%d, %d)\n", self.getX(), self.y)
end Point::print

type THandler = procedure (n: integer)
type Box = struct
	h: THandler
	n: integer
end

var p: Point = Point::new(5, 6)
var q: Point = Point(3, 4)    (* Point::Point, when that function is in scope *)
Point::print(p)
p.print()
p.getX()
(* p.new(1, 2)  — illegal: new is static *)

var pp: ^Point = @p
n := pp.getX()         (* C: Point__getX((*pp)) *)
pp.print()             (* C: Point__print((*pp)) *)
Point::print(pp)       (* same peel; C: Point__print((*pp)) *)
Point::print(pp^)      (* explicit caret; still one peel *)
var pts: ^Point
pts[i].print()         (* C-index; type Point; C: Point__print(&pts[i]) *)
Point::print(pts[i])
(* kilo: E.row[at].updateRow() → ERow__updateRow(&E.row[at]) *)

type pERow = ^ERow
var row: pERow
var q: ^ERow
q.updateRow()           (* written ^ERow; ERow__updateRow *)
row[at].updateRow()     (* index type is ERow *)
row^.updateRow()        (* explicit pointee is ERow *)
(* row.updateRow() — looks up pERow__updateRow *)
(* TLexer::next(@p.lexer) — @ already an address; do not wrap (*&) *)
(* Child extends Parent: c.show() → Parent__show(c.base); pc.show() → Parent__show((*pc).base) *)
(* Child::show(c) looks up Child__show only — not a chain walk *)

var box: Box
box.h := say
box.h(42)              (* (box.h)(42) — no auto-self *)
```

No vtables. Cross-module: `import Type::name`; `import Type::name as Alias` binds the free name `Alias` (§3.2). `.mh` carries `instance`/`static` and formals; `VAR`/`REF` auto-`&` applies. `REF`/`VAR` first formal on a `^T` receiver: auto-`&` outside the peel (`Type__scale(&(*pp), n)`). `Type::m(@x)` is not peeled (`@` is already the address). Parent-chain: `c.m()` walks `EXTENDS` (first instance hit; Child shadows Parent); C `.base` × N after peel (`Parent__show((*pc).base)`; `REF` `&((*pc).base)`). A `^Owner` formal on that ancestor is `&((*pc).base)` or `&(c.base)` (**0.29.2.307**). `Parent::show(pc)` is the pointer upcast, once. `VAR` on that `^Parent` formal does not walk. Qualified `Child::m` does not walk. C-index: `p[i].m()` when `p` is `^T` (**0.26.7.191**) is an ordinary `T` receiver — C `Type__m(&p[i])` for `REF`; not `(*p)[i]`.

**`^Owner` formal (0.29.2.307).** One written `^Owner`, including `const ^Owner`, is instance. `^^Owner` and an array formal stay static. `Point::add(self: Point, …)` and `Point::add(self: ^Point, …)` are one symbol, `Point__add`. `var p: ^Point; p.add(…)` and `Point::add(p, …)` pass `p`. The method call does not peel. A field `a.p` of type `^Point` is that same receiver. When `a` is a `^A`, the field read still peels `a`. A receiver whose type is the owner value is an error: `q.add(…)`, `a.p.add(…)` when the field is a `Point`, and `pp^.add(…)`. The programmer writes `@q` or `Point::add(@q, …)`. The compiler does not insert `@`. When `Child` has no method of that name, `pc.show()` and `c.show()` reach `Parent::show(self: ^Parent)`. `pc.show()` is `Parent__show(&((*pc).base))`. `c.show()` is `Parent__show(&(c.base))`. A further extension adds one `.base` per step. `Parent::show(pc)` is the pointer upcast `&((*pc).base)`, applied once. `var self: ^Parent` on a child is `semantic_resolve_call: ^Type VAR method does not walk EXTENDS`. A by-value `self: Parent` keeps its peel. `const`, `ref`, and `var` follow the existing formal rules. `var self: ^Point` passes `&p`. `type pPoint = ^Point` stays its own owner, so a `pPoint` receiver looks up `pPoint::`. `INFIX` accepts this formal. `p add q` requires `p` to be a `^Point`. The `.mh` word is `instance`, and the formal text is `^Point`.

---

## 9. Storage, ownership, and memory

### 9.1 No mandatory garbage collector

Safety comes from types, explicit pointers, structured `defer`, allocator discipline, and `countof` on complete arrays — not a tracing collector.

### 9.2 Ownership modes (API contracts)

| Mode | Who allocates | Who frees |
|------|---------------|-----------|
| **Borrow** | Caller (or static) | Caller |
| **Transfer** | Callee | Caller (`create` / `new` / `copy` + `defer`) |
| **Arena / region** | From arena `a` | Arena end / reset |
| **Optional RC** | Shared heap | Last `release` — not the default |

### 9.3 `defer` and leaks

On successful acquisition of an owned resource, schedule release with `defer` on the next lines. One owner, one free path on success. `RETURN` / `BREAK` / `CONTINUE` still run it; `exit` / abort do not (§7.3).

### 9.4 Arenas

Phased work: one compilation unit, one request, one parse. Initialize / reset at phase start; bulk free at phase end; **copy out** only what must outlive the arena.

### 9.5 Block `VAR` vs heap

- **Block `VAR`:** mutable **locals** (frame).  
- **Arena / heap:** dynamic structures; ownership per §9.2.  
Declaring `VAR` up front does **not** replace explicit heap policy.

---

## 10. Builtins and standard facilities

### 10.1 Builtin types *Partially implemented*

Everyday portable names answer **“what exactly is this?”** — not C’s rank ladder.

| Name | Role | Default lowering (unbound unit) |
|------|------|----------------------------------|
| `integer` | Everyday signed | `int` |
| `cardinal` | Everyday unsigned | `unsigned int` |
| `real` | Everyday floating | `float` |
| `string` | Immutable text (TMod-c **`const ^char`**) | `const char *` |
| `bool`, `byte`, `char` | Fixed small types | `bool`; `byte` is `uint8_t`; `char` is host `char`. Not rebindable |

**Unit binding:** at most one bind per unit via `TYPE` or named `.mh` import. Unbound defaults as above. `import integer as i64` does not bind `integer` (**0.27.8.253**). Include-only and foreign `.h` imports do not count.

**Width forms:** exact C11 `intN_t` / `uintN_t` / `float` / `double`. `.mh` type-spec may write `integer 32`. **Alias RHS** in the export table: `export type integer complete integer 64` (optional; old lines without a tail stay valid). **Packs:** `tests/fixtures/lp64` and `ilp32` (lean `.h`; stand-in for `tmodc.lp64`). Directory compilation landed in **0.26.12.213**. **Build-time defaults** (unbound `cint` vs `lp64`) are parked indefinitely (12 October 2026) until another architecture can prove a compiler-build default. Unbound units stay `cint`.

**Not C rank:** bare `integer` always has a known unit binding or a documented default.

**`string` and literals:** unbound `string` **is** `const ^char`. That is the portable spelling for a pointer to static text (`let s: string = "ok"`). After LET locals are ordinary C (0.26.5.183), `let t: ^char = "hello"` discards C const; use `string` or `const ^char`.

**Examples:**

```mod-c
var i: integer = 1              (* typedef int integer; unless rebound *)
var u: cardinal
var r: real
var s: string = "ok"
var w: integer 32               (* int32_t *)
assert sizeof(w) == 4
```

### 10.2 `COUNTOF` and `SIZEOF`

`countof(designator | type)` — outermost element count of a **complete fixed array**. Type **`integer`**. Keyword `COUNTOF` (case-insensitive); the identifier `len` is not reserved (*0.26.9.198*). A known bound folds, so `array[countof(a)]` is a constant bound and C emits `((integer)N)`. An unfolded designator falls back to `((integer)(sizeof(n) / sizeof((n)[0])))`.

A type operand is legal (`countof(array[4] of integer)`). A type alias of a fixed array is legal (`type Buf = array[4] of integer`). Nested arrays report the outer bound only.

An imported array type folds (*0.27.9.260*). `export type Quad complete integer[4]` makes `countof(Quad)` and `countof(fixtures.arralias.Quad)` the constant 4. `export type Alias complete Quad` follows `Quad` when that name is in scope, including a star scope, so `countof(Alias)`, `countof(a)` on `var a: Alias`, and `array[countof(Alias)]` fold. `import Alias` alone does not carry the bound, and that `countof` is an error.

Rejected: pointers, scalars, `string`, and a slice. A written bound of 0 is a zero-length array. `countof(array[0] of T)` folds to 0 (*0.28.1.273*). This is not string length. No VLAs.

**Slice formal (0.27.1.219):** `countof` of an open-array formal reads the hidden `integer` length inserted after the pointer (§5.4). That result is not a constant. `countof` of a fixed array is unchanged. `countof` of a flexible array member stays rejected. `countof` of a bare slice variable reads the struct's length and is not a constant (*0.28.1.275*). `countof` of a slice field reads that same length (*0.28.1.283*). `array[countof(s)]` stays illegal. `countof` of `array[*] of T` is rejected (*0.28.1.282*).

Interim `LEN(designator)` (*0.26.8.194*) is removed. It accepted a designator only and always emitted the sizeof division.

`SIZEOF(...)` — size in bytes; type **`integer`**; C `((integer)sizeof(...))` — not `size_t` (*0.25.4*). An imported type name is a type operand (*0.27.8*).

Lengths and indexes are **signed**. `cardinal` is for bits / wrap / C unsigned ABI. `size_t` is an imported C name.

**Examples:**

```mod-c
n := sizeof(integer)
n := sizeof(p)
var len: integer
var a: array[4] of integer
var m: array[7] of array[3] of integer
len := countof(a)                         (* 4; C ((integer)4) *)
var b: array[countof(a)] of integer
n := countof(array[4] of integer)
n := countof(m)                           (* 7 — outer bound *)
```

### 10.3 Standard library

Richer facilities (`StringBuffer`, containers, …) are **stdlib**, not core syntax.

---

## 11. C lowering and interop

Generated C is **C11**, intended for pedantic/warning-heavy flags.

- **Automatic includes (0.26.1):** `<stdint.h>`, `<stdbool.h>`, `<assert.h>` only. Prelude: `typedef uint8_t byte;`, `#define nil ((void *)0)`, `#define NIL nil`, plus the portable four typedefs unless rebound.  
- **Prelude location (0.26.5):** prelude and unit prototype live in the generated **`.h`**. Generated `.c` begins with `#include "UnitName.h"`. **`-C` writes a companion `.h`**.  
- Multi-TU hand-written C: `#include "tmodc.h"` (planned `tmodc.mc` → `tmodc.h`). Per-unit binds stay on that unit’s `.h`.  
- Foreign functions: `IMPORT` / `EXTERN`. Unresolved free calls and unknown types are errors.
- **`^opaque` (0.26.9.200):** a type-specifier `^opaque` / `POINTER TO opaque` lowers to `void *`. `const ^opaque` lowers to `const void *`. Named `type Name = opaque` and `type Name = ^opaque` stay `typedef void *Name`. See §5.2.  
- **Slice formals (0.27.1.219):** an open-array parameter lowers to `T *name, integer name_length`. The length follows the pointer. `countof` on that formal is the inserted integer. Fixed arrays, `^T`, and `^array[] of T` do not gain a parameter. Hosted `main` stays `(int argc, char **argv)` and passes `argc` as the length of a program `^char[]` formal. See §5.4.  
- **`FOR` (0.27.3.227):** `for i :=` lowers to `for (i = start; …)`. `for i =` and `for i: T =` lower to `for (T i = start; …)` inside the loop block. An omitted `T` is the type of the start, or `integer` when that type is unknown. A numeric literal start stays `integer`. The end temporary is `const T __for_end_l{line}_c{column}` and the test is `<=` or `>=` (*0.27.2.225*). See §7.1.  
- **Anonymous nested `UNION` (0.27.4.228):** a field `union` … `end` lowers to an unnamed C11 `union { ... };`. Members are accessed on the enclosing aggregate. See §5.4.1.  
- **`BOUND` (0.27.5.232):** a positive bound on `WHILE`, `REPEAT`, or `LOOP` wraps the loop in a block and counts body entries with `cardinal __bound_l{line}_c{column}`. The check is `assert(__bound < Nu)` before `INVARIANT`. `LOOP` `BOUND 0` and an omitted bound emit no counter. The largest trusted value is 2,147,483,647. See §7.1.  
- Preprocessor lines (`#define` / `#if`) in `.mc` are emitted as-is; they do not create TMod-c symbols. **`DEFINE`** (§4.1.1) emits `#define` **and** binds the name.
- **`DEFINE` with `=` (0.27.1.216):** `define Name = replacement` and `define Name(params) = replacement`. The `=` is required and is omitted from the emitted `#define`. The 0.26.5.188 rest-of-line form is a parse error. A raw `#define` stays unbound. See §4.1.1.
- **`SET OF` (0.29.1.286, constructor 0.29.1.289, equality 0.29.1.290, algebra 0.29.1.291, export 0.29.1.292, import 0.29.1.293):** the type lowers to `uint64_t`. A named alias is `typedef uint64_t Name`. A constructor lowers to `0`, `(1ULL << NAME)`, or `((1ULL << A) | (1ULL << B))`. A `CONST` set is that object. It is not a folded integer. `==` and `!=` are the C operators. `IN` is `(((s) & (1ULL << (x))) != 0)`. `+` is `(s | t)`, `*` is `(s & t)`, and `-` is `(s & ~(t))`. The `.mh` spelling is `set of Name`. An enumerator line is `complete Name N`. A set constructor still lowers to `(1ULL << NAME)` when the enum is imported. A use of the enumerator in a unit that does not import the enum emits that ordinal. See §5.

**Example** — source:

```mod-c
program Sum()
	type integer = integer 32
	var a: integer = 1
begin
	a := a + 1
end
```

Sketch of generated header (shape, not a golden file):

```c
#ifndef MODC_PROGRAM_Sum_H
#define MODC_PROGRAM_Sum_H
#include <stdint.h>
#include <stdbool.h>
#include <assert.h>
#define nil ((void *)0)
typedef uint8_t byte;
typedef const char* string;
typedef uint32_t cardinal;
typedef float real;
typedef int32_t integer;     /* unit bind; default typedef skipped */
void Sum(void);
#endif
```

---

## 12. Complete syntax

**Normative formal grammar:**

### → [`syntax-ebnf.md`](syntax-ebnf.md)

Do not maintain a second full EBNF elsewhere.

---

## 13. Document map

| Document | Role |
|----------|------|
| **[`language-report.md`](language-report.md)** (this file) | What the **language** is — prose, rules, intent, examples |
| **[`syntax-ebnf.md`](syntax-ebnf.md)** | Complete **formal EBNF** only |
| **[`parameter-passing.md`](parameter-passing.md)** | Parameter Passing Rules |
| **[`../CURRENT.md`](../CURRENT.md)** | What the **compiler** is doing this week; TODOs; version |
| **[`../changelog.md`](../changelog.md)** | Version-oriented change list |
| **[`../README.md`](../README.md)** | Main README |
| **[`../LICENSE.md`](../LICENSE.md)** | MIT/Apache-2 License |
| **`grok_report-*.md`**, **`project_bible.md`** | Session history — **not** daily language reference |

`grammar.md` is a stub pointing here. Filenames use hyphens (`language-report.md`, `syntax-ebnf.md`).

---

## Revision notes (report only)

| Date | Change |
|------|--------|
| 18 July 2026 | Initial draft report; SSOT split from monolithic `grammar.md`. Incorporates `OPAQUE`, discard, Oberon auto-deref intent, ownership modes, no mandatory GC, `VAR`/`LET` placement. |
| 21 July 2026 | `union-type` EBNF drafted (sibling of `struct-type`; no `EXTENDS`). Implementation TBD. |
| 21 July 2026 | **`STRUCT EXTENDS`:** Oberon record model + C lowering **option A**. |
| 21 July 2026 | **`OPAQUE` types implemented** (item 13a). |
| 23 July 2026 | **Bare `UNION` implemented** (item 13c). |
| 29 July 2026 | **Discard enforcement (Policy A / item 13b).** |
| 1 August 2026 | **EXTENDS by-value auto-upcast** (0.24.16). |
| 3 August 2026 | **Type-qualified methods §8.3** (0.24.17 / item 21). |
| 6 August 2026 | **§5.5 / §10.1 portable rebind Phase A** (0.24.18). |
| 6 August 2026 | **§8.2 parameter modes implemented** (0.25.0 / item 20). |
| 7 August 2026 | **§8.2 actuals:** bare stays by-value. **§8.3 callable fields** (0.25.1). |
| 11–12 August 2026 | Cross-module methods, formal signatures, **7a** module-entry bind. |
| 14 August 2026 | **`RECURSIVE`**; `SIZEOF` as `integer`; lean C prelude. |
| 18 August 2026 | Free-call and unknown-type enforcement (0.26.0 / 0.26.1). |
| 24–26 August 2026 | Parser split note; ident ≤ 255; `.mh` field lists and method-type RHS. |
| 27 August 2026 | Width forms; C prelude in generated `.h`. |
| 28 August 2026 | Import-as-bind; `.mh` width tails. **Examples throughout** (Oberon-report pattern; C-facing gloss). |
| 28 August 2026 | **§5.3 / §6.2 / §8.2 pointer depth:** one `^` per type-specifier (named inner type or `^T[]`); postfix `p^^` legal, not preferred (Po10 rule 9); `VAR`/`REF` instead of `^^T`. Field auto-deref landed 0.26.5.176. |
| 28 August 2026 | **§7.5 Design by contract:** `REQUIRE` / `ENSURE` / loop `INVARIANT`; examples; C `assert`; vs `ASSERT`. |
| 28 August 2026 | **§7.3 `DEFER`:** runs on `RETURN` / `BREAK` / `CONTINUE`; not on `exit` / abort; no exceptions. |
| 2 September 2026 | **§5 sets of enumerations *Planned*:** `SET OF` enum (0..63), `{ … }` literals, `IN` `+` `*` `-`. `IS` dropped; `IN` is membership only. |
| 2 September 2026 | **§5.4.0 EXTENDS polish (0.26.5.175):** `p^.field` parent fields; `as` ancestor → `.base`; pointer / `REF` upcast. |
| 3 September 2026 | **§5.3 / §6.2 field auto-deref (0.26.5.176):** `p.field` = `p^.field` when `p` is `^T`; C `(*(p)).field`. `p[i]` / instance on `^T` closed in **178**. |
| 4 September 2026 | **§5.3 / §6.2 / §8.3 `p[i]` and instance on `^T` (0.26.5.178):** pointer-to-array peel (not `^char[]`); `p.method` when `p` is `^T`; caret `(*(expr))` so `p^[i]` is not `*p[i]`. `Type::m(p)` closed in **179**. |
| 4 September 2026 | **§8.3 `Type::m(p)` peel (0.26.5.179):** first actual `^Owner` peels like `p.m()`; do not peel `@x` or `p^`. |
| 4 September 2026 | **§5.4.0 / §8.3 parent-chain methods (0.26.5.180):** `c.m()` / `pc.m()` bind ancestor `Parent::m`; C `.base` × N after peel; `Type::m(p)` peels when pointee extends owner. |
| 7 September 2026 | **§4.2 / §8.2 `LET` write-forbid (0.26.5.181):** three mutability states; `LET` = rebind lock (rule 2); through-writes legal; declaration `CONST` stays compile-time at block head. |
| 7 September 2026 | **§4.2 / §6.2 / §10.1 LET C `const` and `@` (0.26.5.183):** LET/VAR ordinary C locals; `@` of `LET`/`CONST` illegal; unbound `string` = `const ^char`. |
| 8 September 2026 | **§2.3 / §3.2 / §6.2 (0.26.5.186):** `extern type Name = struct [tag]`; char `'\xhh'`; `parse_primary` `'&'` vs `'@'`; array `{ a, b, }` trailing comma. |
| 8 September 2026 | **§7.3 `DEFER` only if executed (0.26.5.187):** cutoff is whether control passed that `DEFER`; nested `if … then return` then later `defer` does not run it. |
| 14 September 2026 | **§3.2 / §4.1.1 / §4.2 / §11 `DEFINE` (0.26.5.188):** `[EXPORT] DEFINE identifier rest-of-line`; bind like untyped `IMPORT`; `#define` pass-through stays unbound; `CONST` stays `static const`. |
| 17 September 2026 | **§5.3 C specifier order:** `^unsigned char` not `unsigned ^char`; `unsigned` is not a typedef modifier. |
| 17 September 2026 | **§8.2 `...` last formal (0.26.7):** emit C `, ...`; extras via `stdarg.h` FFI; not on PROGRAM/MODULE. |
| 18 September 2026 | **§5.3 / §6.2 / §8.3 C-index `p[i]` on `^T` (0.26.7.191):** type `T` (same strip as `p^`); C `p[i]` not `(*p)[i]`; `p[i].method()`; kilo `E.row[at].updateRow()`. Pointer-to-array peel unchanged (**178**). |
| 22 September 2026 | **§3.2 / §5.5 / §10.1 / §10.2 (0.26.8.194):** `.mh` alias RHS; in-tree `lp64`/`ilp32` packs; `LEN(designator)` interim C `sizeof/sizeof[0]`. Build-time defaults deferred. |
| 2 October 2026 | **§6.2 / §8.3 alias name versus written `^` (0.26.8.196):** `type pERow = ^ERow` is its own method owner. `var q: ^ERow` calls `ERow::`; `var row: pERow` calls `pERow::`. `row^`, `row[i]`, and field auto-deref still see `ERow`. |
| 2 October 2026 | **§9.1 / §10.2 `COUNTOF` (0.26.9.198):** replaces interim `LEN`. Outermost bound of a complete fixed array; type or designator; type `integer`; folded `((integer)N)`. `len` is an identifier. Pointers, scalars, `string`, and open arrays are errors. |
| 5 October 2026 | **§5.4 / §10.2 / §11 slice formals (planned, 0.27):** open-array formal `T[]` / `array[] of T` lowers to a pointer plus a hidden `integer` length. `countof` on that formal reads it and is not a constant. Fixed `array[N]` and `^T` stay one C parameter. Flexible array members stay bare. `a[i..j]` is not part of the plan. Not implemented. |
| 6 October 2026 | **§5.1 / §5.2 / §5.3 / §11 `^opaque` type-specifier (0.26.9.200):** `^opaque` and `POINTER TO opaque` are type-specifiers (`void *`; `const ^opaque` is `const void *`). `^opaque[]` / `array[N] of ^opaque` are arrays of `void *`. Bare `opaque` stays a TYPE RHS. Named aliases stay `typedef void *Name`. |
| 10 October 2026 | **§7.1 `ELSE CASE` (planned):** `else case A, B:` shares the else body with those labels. `else` stays first and required. Generated C lists the labels and ends the arm with `default:`. Not parsed yet. |
| 12 October 2026 | **§6.3 ternary (0.26.10.203):** `cond ? a : b` has the type of `a` when both arms share one static type (one alias step, then name, width, pointer, array, and `const`). Brace-list inference remains open. The condition is unchecked. |
| 12 October 2026 | **§10.1 build-time defaults:** `TMODC_ARCH` parked indefinitely until another architecture can prove a compiler-build default. Unbound units stay `cint`. |
| 12 October 2026 | **§6.3 `@` and `as` (0.26.10.206):** `@e as T` is `(@e) as T`. `as` stays tighter than `&` and the arithmetic operators. Other prefixes still wrap the cast. |
| 12 October 2026 | **§6.3 string arms:** a string literal has type `string`. In `? :`, `string`, `^char`, and `const ^char` are three types. Clarifies **0.26.10.203**. No checker change. |
| 13 October 2026 | **§3.1 `HEADER` unit (0.26.11.208):** `header Name` … `end`. No parameters, no return type, no `BEGIN`. Prototypes only. No `.c` file. `-C` still writes `.h` and `.mh`. No unit-entry export. |
| 13 October 2026 | **§3.1.1 package path (lock revised the same day):** a unit qualident's last identifier is the unit name. The flat-then-directory search was dropped before implementation. One directory candidate. A quoted path stays the written file. Shipped in **0.26.12.212**. |
| 14 October 2026 | **§3.1.1 / §3.2 / §8.3 package path and type call (0.26.12.212):** directory-only unquoted import from the package root; output stem is the source filename; `#include` and the guard use the `.h` basename. `Ident(...)` on a declared type is `Ident::Ident(...)`. Prelude names and the keyword `opaque` are not that call. |
| 15 October 2026 | **§4.2 `const-expression`:** compile-time forms match the EBNF comment (integer literal, enumeration constant, character constant, or arithmetic on those). C11 §6.6 examples of what is and is not a constant expression. A `const` object is read-only; naming it is not a constant expression. |
| 15 October 2026 | **§4.1.1 / §11 `DEFINE` with `=` (planned, 0.27):** `define Name = replacement` and `define Name(params) = replacement`. The `=` is TMod-c syntax and is omitted from `#define`. Parameters are C macro names, plus `...`. The replacement list stays C text. The 0.26.5.188 form still parses. `#define` pass-through stays unbound. |
| 15 October 2026 | **§3.2 subdirectory build (0.26.12.213):** `src/` may contain packages. `src/codegen/` is package `codegen`. Mutual `IMPORT` stays later. `IMPORT *` stays deferred. |
| 16 October 2026 | **§4.1.1 / §11 `DEFINE` with `=` (0.27.1.216):** `=` is required and is omitted from `#define`. A `(` with no space after the name selects the function-like arm. A missing space before a non-whitespace replacement is inserted. The 0.26.5.188 rest-of-line form no longer parses. A raw `#define` stays unbound. |
| 16 October 2026 | **§3.2 / §5.4 `.mh` array type-specs (0.27.1.217):** an exported anonymous array round-trips (`Node[]`, `^Node[]`, `integer[4]`, `^array[] of Node`). `@format` stays 1. A line with no array suffix still parses. Slice formals can see the open array. The hidden length is still planned. |
| 19 October 2026 | **§3.1 / §5.3 / §5.4 / §10.2 / §11 slice formals (0.27.1.219):** an open-array formal lowers to a pointer plus a hidden `integer` `{name}_length`. `countof` on that formal reads it and is not a constant. `^char[]` is a slice. Fixed `array[N]`, `^T`, and `^array[] of T` stay one C parameter. Hosted `main` calls `program name(args: ^char[])` as `name(argv, argc)`. A module `main` uses `^pchar`. A function-pointer call does not insert the length yet. |
| 19 October 2026 | **§7.1 / §11 dual `FOR` (0.27.2.221):** `for i :=` assigns a predeclared variable. `for i =` and `for i: integer =` declare a loop-scoped `integer`. `cardinal` is not an index type. The August sole-form sweep was not taken. |
| 26 October 2026 | **§5.4.1 / §3.2 / §11 anonymous nested `UNION` (0.27.4.228):** a field `union` … `end` inside a `struct` or a named `union` has no name. Members are in scope on the enclosing aggregate. C is an unnamed `union { ... };`. `.mh` spells `union (name: Type, …)`. `@format` stays 1. A nested struct stays a named type. |
| 26 October 2026 | **§7.1 / §11 `FOR` index type (0.27.3.227):** an omitted `for i =` type is the type of the start. A numeric literal stays `integer`. The declaring form accepts any type C can step with `++` or `--`, including `char`, `size_t`, `cardinal`, `byte`, an enumeration, and a pointer. `real`, `bool`, `string`, arrays, and structs are rejected. Both bounds use that test. |
| 30 October 2026 | **§7.1 / §7.5 / §11 `BOUND` (0.27.5.232):** optional trip ceiling on `WHILE`, `REPEAT`, and `LOOP`. `0` is legal only on `LOOP`. The largest trusted value is 2,147,483,647. The counter is `cardinal`. `--dbc-off` leaves it. `--assert-off` omits it. |
| 20 October 2026 | **§3.1 / §3.1.1 `.mh` only with `-M` (0.27.2.222):** `-C` writes the `.c` and the companion `.h`. It does not write an `.mh`. `-M` writes the export table. A header unit still writes no `.c` file. |
| 2 November 2026 | **§4.4 struct and union order (0.27.5.234):** a same-file struct or union may omit `type Name FORWARD`. Generated C emits one incomplete tag per aggregate this file owns, then ready pointer aliases, then the rest in source order. The body keeps the tag. `.mh` stays source order. `type Name FORWARD` remains for an incomplete tag with no body. A pointer-alias cycle remains an error. |
| 2 November 2026 | **§2.3 / §4.4 optional procedure `FORWARD` (0.27.6.237):** a later top-level procedure or function may be called without postfix `FORWARD`. The keyword stays. Generated C writes `static` prototypes for non-exported bodies, then the bodies. A doc comment above a moved body, or above the program `begin`, is emitted with that body. `EXTERN`, `RECURSIVE`, and a header prototype are unchanged. |
| 3 November 2026 | **§3.1.1 / §3.2 package root (0.27.6.239):** the directory that contains the compiling file is matched to the declared package path. The filename is not part of that match. `src/tmodc/node.mc.inprogress` declared `module tmodc.node` has the same root as `src/tmodc/node.mc`. An unquoted import still names one file, `<root>/tmodc/arena.mh`, beside a finished `tmodc/arena.mc`. |
| 5 November 2026 | **§2.2 / §7.1 else labels (planned):** `else A, B, default:` shares the else body. `else:` is the residual alone. `else default:` is that same arm. A list that names a constant ends with `default`, and `default` is last. `default` is a keyword in this plan. The lexer does not reserve it yet. Not parsed yet. |
| 6 November 2026 | **§2.2 / §7.1 else labels (0.27.7.242):** the 5 November spelling is parsed. `default` is a keyword. A folded integer appears once in the switch. A character literal matches by token text. A label that does not fold is left to the C compiler. Generated C lists the names and ends the arm with `default:`. |
| 7 November 2026 | **§4.2 folded integer `CONST` (0.27.7.243):** a folded integer emits no C object. An ordinary use emits the integer. A negative value is parenthesized. An exported folded integer is an optional integer after `complete` on the `.mh` line. The `.h` does not declare a C object. A value that does not fold stays `static const`. An enumeration constant stays its C name. A character literal still lowers to an object. `DEFINE` stays the macro. |
| 9 November 2026 | **§10.2 `SIZEOF` of an imported type (0.27.8.250):** an imported type name is a type operand. The parser type list does not include imports. A builtin name used as a designator is still an error. |
| 14 November 2026 | **§3.2 types (0.27.8.252):** `bit` is not a prelude type. Bare `signed` and bare `unsigned` are reserved C spellings. `unsigned` is still not a modifier on `^T` or on a typedef name. |
| 16 November 2026 | **§3.2 / §8.3 / §10.1 `IMPORT … AS` (0.27.8.253):** the alias is one identifier and is the binding in this unit. Generated C keeps the original spelling. `AS` is not the portable bind. `Type::name as Alias` is a free name. `IMPORT *` stays deferred. |
| 16 November 2026 | **§2.2 / §3.2 / §8.3 `IMPORT *` and the C spelling (planned):** `import *` binds the package qualident and no bare name. A selective import is the bare name. `*` is an `.mh` import. `.` and `::` become `__` on an exported C name. A `.h` import, an `EXTERN`, and `DEFINE` keep their spelling. A non-exported procedure stays `static`. The `.mh` line keeps the source name. Not implemented. |
| 17 November 2026 | **§4.2 / §5.4 / §6.3 brace-list inference (21a, 0.27.8.254):** a non-empty `{ … }` whose elements share one static type is `array[N] of T`. Empty, untyped, or mixed lists stay untyped. A written `:` stays the type. A `SET OF` constructor still needs that written target. |
| 17 November 2026 | **§3.2 / §5.3 / §6.2 imported pointer fields (0.27.8.254):** a `.` peels only when this unit can see that the left side is a pointer. An imported field peels when the struct that declares it is imported. A written `^.` peels without that import. A field name on an unseen struct is still accepted and emits no peel. |
| 18 November 2026 | **§6.3 `IS` (0.27.8.255):** the lexer no longer reserves `IS`. `is` is an identifier. `IN` stays reserved for set membership. |
| 19 November 2026 | **§3.2 `IMPORT *` and the C spelling (0.27.9.257):** `import *` binds the package qualident and no bare name. The module entry is that qualident called. A dotted qualident is a type. `.` and `::` become `__` on an exported C name, including an enum constant and both the tag and the typedef. A quoted path, a `.h` import, an `EXTERN`, and `DEFINE` keep their spelling. `import * as Alias` stays later. |
| 20 November 2026 | **§3.2 `import * as Alias` (0.27.9.258):** `import * as st from Module` binds `st` and not the qualident. `st()` is the module entry. An export is `st.name`. Generated C stays the module spelling. `import * as integer` is a duplicate of the prelude name. |
| 20 November 2026 | **§3.2 / §8.3 instance call (0.27.9.259):** `q.getX()` looks up `Point__getX` when `q` is declared `fixtures.starpack.Point`. The call still needs a selective `import Point::getX`. |
| 20 November 2026 | **§10.2 `COUNTOF` of an imported array (0.27.9.260):** an imported fixed array folds. An alias follows its target when that type is in scope, including a star scope. `import Alias` alone stays an error. |
| 20 November 2026 | **§3.2 `export extern type` (0.27.9.261):** `export extern type Name` and `extern export type Name` are the same declaration. A bare foreign type emits no typedef. The `.mh` line is `export type Name opaque`. |
| 24 November 2026 | **§8.1 same-unit `RECURSIVE` (0.27.10.264):** a cycle of named calls in one unit requires `RECURSIVE` on every procedure or function on the cycle. A direct self-call stays a separate diagnostic at the call. A function pointer, a callable field, and a call into another unit are not edges. The module `begin` block is in the graph. The module entry has no tag. |
| 25 November 2026 | **§5.4 method-type slice call (0.27.10.265):** a call through a procedure variable or a callable field inserts the hidden `integer` length from that method type. A slice formal passes its hidden integer. An actual with no element count is an error. A non-slice `VAR` or `REF` formal on a method type does not gain `&`. |
| 25 November 2026 | **§4.2 / §7.1 character `CONST` (0.27.10.267):** a character literal folds to the host int and emits no C object. `'\xff'` is -1. An octal value above 255 is masked to eight bits. `'a' + 1` needs a written `integer` type. A folded `const C = 'a'` is the integer 97 in a `case` label. A character literal still matches another character literal by token text. |
| 25 November 2026 | **§3.2 `.mt` template (planned, not implemented):** a `.mt` is an export table in the same text as an `.mh`. `-T` writes it from a skeleton with no semantic analysis. `--check-mt` compares a body's exports with that file. When the `.mt` is present, `-C`, `-H`, and `-M` write nothing unless the check passes. `--require-mt` makes a missing template a failure. Lookup uses `Unit.mh` when it exists, and `Unit.mt` only when it does not. |
| 26 November 2026 | **§5.4 index range (locked; implemented 0.27.12.270):** `a[i..j]` is an inclusive slice actual. The length is `end - start + 1`, clamped to 0 with `if`. Both ends are required. A const base matches `const char[]`. `return a[i..j]` stays illegal. No runtime bounds check. A free `1..10` and a `case` label stay deferred. |
| 28 November 2026 | **§5.4 index range (0.27.12.270):** the bracket form is a slice actual. The length is `__tmodc_range_len`. The stamp `-3` passes that count, including 0. Base, start, and end are stored once immediately before the call. |
| 28 November 2026 | **§5.3 index of `^Alias`:** when `Alias` is a pointer, `p[i].field` warns that the peel was omitted. The index keeps the name `Alias` and clears the pointer flag. A written `^.` still peels. |
| 26 November 2026 | **§4.2 / §8.2 bare formal (0.27.11.268):** `n: T` is a local copy. `n :=`, `INC(n)`, and `DEC(n)` change that copy and not the caller. Passing stays by value. `const n: T` stays the freeze. `ref` still forbids a bare-name assign. `CONST REF` still forbids a write through the formal. |
| 28 November 2026 | **§5.4 slice value and `[*]` (planned, not implemented):** `[]` is a pointer plus a count. A formal stays two C parameters. A variable, a field, or a result is one struct. `countof(s)` is the count. `s[]` is the stored pointer, type `^T`, including when the count is 0. `array[*] of T` is an incomplete array with no count: a flexible member, or an `extern` array. `^T` stays one C pointer. `return a[i..j]` waits on the slice result type. |
| 1 December 2026 | **§3.2 mutual import (0.27.12.271):** a `.mt` file is the temporary export table. `-T` writes it from a skeleton with no semantic analysis. `--check-mt` compares the exports and writes nothing. When `Unit.mt` is present, `-C`, `-H`, and `-M` write nothing if that check fails. Lookup uses `Unit.mh`, then `Unit.mt`. A quoted `"foo.mh"` does not open `foo.mt`. |
| 3 December 2026 | **§5.4 / §10.2 slice flag (0.28.1.273):** `[]` and `array of T` are a slice. A written `0` is a zero-length array. `countof` of that array folds to 0. The `.mh` text is `[]` or `[0]`. A formal follows the flag. |
| 3 December 2026 | **§5.4 slice variable (0.28.1.274):** a `VAR`, `LET`, or `CONST` with no initializer is `__tmc_slice_<element> { ptr, length }`, zeroed with `{0}`. A brace list stays a C array. A field stays a flexible member. A formal stays two parameters. |
| 4 December 2026 | **§5.4 / §10.2 slice length and pointer (0.28.1.275):** `countof(s)` on a bare slice variable reads `.length` and is not a constant. `s[]` reads `.ptr`, type `^T`, including count 0. A formal uses `{name}_length` and the pointer parameter. A brace list and a fixed array reject `s[]`. |
| 4 December 2026 | **§5.4 slice copy (0.28.1.276):** `s := t` and `return s` copy the two words. A function result is `__tmc_slice_<element>`. |
| 4 December 2026 | **§7.3 return temporary (0.28.1.277):** a valued `return` uses `__ret_l` plus the source line only when a reached `DEFER` will run. A valued `return` with no reached `DEFER` is `return` of the expression. |
| 4 December 2026 | **§5.4 slice call (0.28.1.278):** a slice variable passed to a `T[]` formal passes `.ptr` and `.length`. A matching formal packs into `(__tmc_slice_<element>){ ptr, length }`. A call result must be stored before that pass. |
| 5 December 2026 | **§5.4 slice range (0.28.1.279):** `s := a[i..j]` and `return a[i..j]` copy the view. The length is `__tmodc_range_len`. A const base matches `array[] of const char`. `countof(a[i..j])` and `a[i..j][k]` stay errors. |
| 5 December 2026 | **§5.4 slice index (0.28.1.280):** `s[i]` on a slice variable is `s.ptr[i]`. `@s[0]` equals `s[]`. There is no count check. A formal stays `buf[i]`. |
| 5 December 2026 | **§5.4 slice const (0.28.1.281):** `const array[] of T` freezes the pointer and the count. `array[] of const T` freezes the elements. `s[] :=` is not a separate assignment. A by-value `const` result is ignored by C. |
| 5 December 2026 | **§5.4 incomplete array and slice call (0.28.1.282):** `array[*] of T` has no count. A field is `T name[]`. An `extern` is `extern T name[]`. A local, a formal, and a result are rejected. `show(pick())` stores the slice once, then passes the pointer and the count. |
| 7 December 2026 | **§5.4 / §10.2 slice field (0.28.1.283):** a field `array[]` is `__tmc_slice_<element>`. `countof(r.buf)`, `r.buf[]`, and `r.buf[i]` use that struct. `array[*]` stays the flexible member. A slice of an array stays the old C array. |
| 7 December 2026 | **§5.4 one nested level (0.28.1.284):** `array[] of array[N]` and `array[] of array[]` are the slice struct. A third level is rejected. Nested fixed-array bounds are written outermost first. |
| 11 December 2026 | **§5.4 array initializer (0.29.1.287):** a fixed array rejects a longer brace list or a longer string. A shorter brace list stays a C initializer. A shorter string in `array[N] of char` copies the characters, the null when there is room, and zeros the rest. |
| 11 December 2026 | **§5.4 string initializer:** a string literal in a fixed `array[N] of char` must leave room for the trailing null. An exact fit that would drop the null is an error. The check is semantic. A brace list of character values is not a string. A slice is not required to end in a null. |
| 9 December 2026 | **§5 `SET` (0.29.1.285):** `SET` is a keyword in either case. |
| 9 December 2026 | **§5 `SET OF` (0.29.1.286):** `SET OF E` is one `uint64_t`. `E` is an enum in this unit. Members are distinct and in 0..63. An array of a set and `^set of E` are rejected. |
| 12 December 2026 | **§5 / §6.3 / §11 set constructor (0.29.1.289):** a brace list whose written type is the set is the constructor. `{}` is 0. A repeated enumerator is legal. The C object keeps the enumerator names in the shifts. `IN`, `+`, `*`, `-`, `==`, and `!=` stay planned. | |
| 12 December 2026 | **§5 / §6.3 / §11 set equality (0.29.1.290):** `==` and `!=` on a set yield `bool`. Both sides are the same set. A brace takes the other operand's set type. `:=`, a declaration initializer, `return`, and a set formal use that check. A compound assignment on a set is an error. |
| 12 December 2026 | **§5 / §6.3 / §11 set algebra (0.29.1.291):** `IN` is membership. `+` is union, `*` is intersection, and `-` is difference. `|`, `&`, and the relational operators are errors on a set. `for k in s` stays a parse error. A sum of two braces takes the set from `:=` or `==`. |
| 14 December 2026 | **§3.2 / §4.2 / §5 / §11 set export (0.29.1.292):** an exported set, field, formal, and const are `set of Name`. The const line has the type and no mask integer. An imported set does not walk the enum again. A non-empty constructor in an importing unit still needs the enum body. |
| 14 December 2026 | **§3.2 / §5 / §11 imported enum (0.29.1.293):** an exported enumerator is `complete Name N`. `{ NODE_FOR }` in another unit is legal when that enum and that member are imported. `set of` an imported enum uses that body. A line with no owner and no integer adds no member. |
| 19 December 2026 | **§3.2 / §4.2 / §5 / §11 enumerator name (0.29.1.293):** importing the enumerator and the enum keeps the C name. Importing only the enumerator emits the ordinal from `complete Name N`. The `0..63` check uses that ordinal either way. A set constructor that imports the enum still lowers to `(1ULL << NAME)`. |
| 18 December 2026 | **§3.2 / §6.3 / §8.1 / §8.3 `INFIX` (0.29.1.295):** `p add q` is `p.add(q)` when the completing declaration is an instance method tagged `INFIX`, with one formal after the receiver. The rung is below the shifts and above the comparisons. The `.mh` word is `infix`. A dotted call does not need the tag. |
| 19 December 2026 | **§5.4 whole array (0.29.2.296):** `s := nums` and `return nums`, when `nums` is a name of `array[N] of T`, build `{ name, N }`. `array[0]` passes count 0. A const array matches `array[] of const T`. A field, an index, `^T`, `string`, and `array[*]` stay rejected. |
| 21 December 2026 | **§5.4 slice of a slice (0.29.2.298):** `s[i..j]` on a slice value copies that view. The length is `__tmodc_range_len` and is not checked against `countof(s)`. The address is the slice pointer. `const` on the slice does not freeze the elements. A call used as the base runs once. |
| 23 December 2026 | **§5.4 local slice (0.29.2.299):** a returned slice must not point at an automatic array of this function. `s := buf[i..j]` inside the function is kept. A later safe copy clears the mark. A call fails when the receiver or any argument points into this frame. A field is not followed. |
| 23 December 2026 | **§5.4 longer slice lifetime (0.29.2.300):** a copy into a variable outside the storing block is rejected. `keep(buf)` is rejected when that procedure stores a slice formal outside its body. `keep(file_word)` stays legal. A field is not followed. |
| 24 December 2026 | **§5.4 half-open range and omitted end (0.29.2.301):** `a[i..<j]` is half-open. `a[i..]` and `a[..]` take the last element as the inclusive end. `a[..j]` and `a[i..<]` are parse errors. `a[]` stays the stored pointer. |
| 31 December 2026 | **§5.3 / §8.3 `^Owner` formal (0.29.2.307):** one written `^Owner` is instance. `p.add(…)` passes the pointer. A value of the owner type is an error. A child reaches `Parent::m(self: ^Parent)` through `.base`. `Parent::m(pc)` is the pointer upcast, once. `VAR` on that formal does not walk. `INFIX` accepts the formal. |

---

*End of TMod-c Language Report (draft).*
