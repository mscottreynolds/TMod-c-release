# TMod-c Parameter Passing Rules

**Version:** 26 November 2026 (0.25.0 / item 20; `...` last formal 0.26.7; bare copy assign 0.27.11.268)  
**Status:** Implemented — matches Language Report §8.2 and the current compiler  
**SSOT for prose:** [`language-report.md`](language-report.md) §8.2  
**Formal syntax:** [`syntax-ebnf.md`](syntax-ebnf.md) — `parameter-def`, `formal-parameters`

> **Note:** Parameter **`CONST`** is a *passing-mode / deep read-only* qualifier.  
> It is **not** a compile-time `CONST` declaration (Pascal/Oberon named constant).

---

## Philosophy

Keep **body discipline** and **how the actual is passed** separate:

| Layer | Bare `p: T` | Explicit `REF p: T` / `VAR p: T` |
|--------|-------------|----------------------------------|
| **In-callee use** | Bare-name `:=` / `INC` / `DEC` change the **copy** (**0.27.11.268**) | `REF`: no bare-name assign; through-designator writes OK. `VAR`: bare-name assign writes the caller |
| **Passing (ABI)** | **By value** — expression actuals allowed | Non-pointer `T`: **by reference** (`T*` + address of an **lvalue**) |

- A **bare** formal may use the name as the LHS of `:=` / `INC` / `DEC`. The write changes the copy (**0.27.11.268**).
- **`VAR`** uses that same name to write the **caller**.
- **`REF`** is a **view** of the caller’s object: through-designator writes (`p.x`, `a[i]`, …) are allowed; bare-name assign is **not**.
- **`CONST`** freezes the formal **root**: no write through name, fields, or indices. This is the Extended Pascal `protected` value parameter.
- **Bare** formals **must remain pass-by-value**. They are **not** full `REF` and will **not** be unified with `REF` at the call site (see [Locked: bare is not full REF](#locked-bare-is-not-full-ref)).
- **Locals** use three **body** states: `VAR` = 1, `LET` = 2 (same name-lock as `REF`), declaration `CONST` = compile-time (not mid-block like `LET`). `LET` is not a `CONST` formal: `let pc: ^T` may write through a **`VAR` object**. `@` of a `LET` or declaration `CONST` is illegal (0.26.5.183) — no mutable alias. Language Report §4.2.
- Call sites for by-ref **value** formals (`VAR`/`REF` on non-pointer `T`) get auto-`&` when needed (`Swap(x, y)`). Explicit `@x` is still allowed and is not double-addressed.

---

## Locked: bare is not full REF

Older notes sometimes said bare “defaults to REF.” That was true for the old name-lock. It is **not** true for **passing**:

- Full `REF`/`VAR` on non-pointer `T` needs a pointer into the caller’s storage → the actual must be **addressable** (variable, field, element, …). The compiler takes its address (`f(x)` → `f(&x)`).
- An **expression** (`a + b`, `len * 2`, `g()`, `Point::new(1, 2)`, …) is not an addressable object in the source language. Taking its address is rejected (or would require hidden temporaries with different lifetime rules).
- Therefore **bare** (and pointer-value formals such as bare / `REF` `^T` where the pointer **value** is passed) are what allow **expression actuals**. Making bare lower like full `REF` would break ordinary calls such as `f(a + b)`.

**Locked design:** bare = by-value. The copy is a local variable (**0.27.11.268**). Explicit `REF`/`VAR` on `T` = opt-in aliasing when the actual is an lvalue. Do **not** plan “bare-as-full-REF” as a future unification. `const` keeps the copy read-only. `const ref` keeps the view read-only.

---

## Rules at a glance

### Value or record type `T` (not a pointer)

| Form | Bare name `n := …` / `INC(n)` | Through `n.x` / `n[i]` / … | Typical C formal (v1) |
|------|-------------------------------|----------------------------|------------------------|
| `VAR p: T` | **Yes** | Yes | `T *p` |
| `REF p: T` | **No** | Yes | `T *p` |
| `CONST p: T` | **No** | **No** | `const` qualification (scalar often by value) |
| `p: T` (bare) | **Yes** (the copy; **0.27.11.268**) | Selectors if used; writes hit the copy | ordinary `T` (by value) |

**Scalar `REF n: integer`:** no fields, so bare assign is illegal → effectively **read-only** for updates. Use **`VAR`** to change the caller’s integer.

### Pointer type `^T`

| Form | Bare `p := …` (rebind pointer) | Mutate through pointer | Typical C formal (v1) |
|------|--------------------------------|------------------------|------------------------|
| `VAR p: ^T` | **Yes** | Yes | `T **p` |
| `REF p: ^T` | **No** | Yes (e.g. `p[i]`) | `T *p` (one level) |
| `CONST p: ^T` | **No** | **No** | e.g. `const T *p` |
| `p: ^T` (bare) | **Yes** (the pointer copy; **0.27.11.268**) | Yes (as for bare pointer-by-value) | `T *p` |

---

## Quick decision guide

| Goal | Use |
|------|-----|
| Change caller’s scalar / replace whole value via formal name | `VAR p: T` |
| Mutate struct fields / array elements; **not** bare `p :=` | `REF p: T` |
| Fully read-only through the formal | `CONST p: T` |
| Rebind a pointer variable in the caller (`p := nil`) | `VAR p: ^T` |
| Pass a pointer; mutate target; do not rebind the pointer | `REF p: ^T` |
| Pass a pointer; mutate target; reseat the local pointer copy | bare `p: ^T` |
| Pass an **expression** (not an lvalue) | Bare `p: T` (or pass a pointer **value** into `^T` formals) — **not** `REF`/`VAR` on non-pointer `T` |
| Mutate caller’s record via formal | `REF p: T` or `VAR p: T` with an **lvalue** actual |

---

## Call site

### What actuals are legal

| Formal (non-pointer `T`) | Lvalue actual (`x`, `s.f`, `a[i]`, …) | Expression actual (`a+b`, `g()`, …) |
|--------------------------|----------------------------------------|-------------------------------------|
| Bare `p: T` | Yes (copy) | **Yes** (copy of result) |
| `REF p: T` / `VAR p: T` | Yes (auto-`&` / `@`) | **No** — cannot take address of expression |
| `CONST p: T` | Yes (read-only view / copy as lowered) | Depends on lowering; prefer bare for pure expression inputs |

| Formal (pointer `^T`) | Typical actual |
|-----------------------|----------------|
| Bare / `REF` / `CONST` `p: ^T` | Expression or variable that yields a pointer **value** (no auto-`&` of the pointer object for `REF`) |
| `VAR p: ^T` | Lvalue of type `^T` (auto-`&` of that pointer variable so the callee can rebind it) |

### Behaviour table

| Situation | Behaviour |
|-----------|-----------|
| Actual for `VAR`/`REF` on non-pointer `T` | Compiler inserts `&` on an **lvalue** when needed (`f(x)` → `f(&x)`); expression actuals error |
| Actual already `@x` | Single address; no `&&` |
| Actual for bare `p: T` | Pass by value; expressions OK |
| Actual for `REF p: ^T` / bare `^T` | Pass pointer value; no auto-`&` of the pointer object |
| Callee unknown (e.g. bare C import) | No auto-`&` (formals not known) |
| Callee from **`.mh` with signature** (0.25.3) | Same auto-`&` rules as same-unit (synthetic formals on import) |
| Callee from **`.mh` without signature** (legacy) | No auto-`&`; use `@actual` or update the exporting unit |

Explicit call-site spellings `VAR x` / `REF x` as actuals are **not** required in v1.

---

## Examples

```mod-c
(* Whole-value alias — only VAR may assign the bare name *)
procedure Swap(VAR a: integer, VAR b: integer)
begin
	var temp: integer = a
	a := b
	b := temp
end

(* REF: members OK; bare name assign illegal *)
procedure bump_hour(REF dt: DateTime)
begin
	dt.hour := dt.hour + 1
	(* dt := other;  -- error: non-VAR bare name *)
end

(* CONST: no writes through the formal *)
procedure print_time(CONST dt: DateTime)
begin
	printf("%d:%d\n", dt.hour, dt.minute)
	(* dt.hour := 0;  -- error: CONST *)
end

(* Pointer rebind — only VAR *)
procedure clear(VAR p: ^char)
begin
	p := nil
end

(* Pass pointer; mutate chars; do not rebind p *)
procedure fill(REF p: ^char, n: integer)
begin
	(* p[i] := ... OK under REF; p := nil would error *)
end

(* Expression actuals need bare (by-value) formals *)
function twice(n: integer): integer
begin
	return n * 2
end
```

Call examples:

```mod-c
Swap(x, y)           (* auto-& → Swap(&x, &y) *)
Swap(@x, @y)         (* still single & *)
(* Swap(a + 1, b);   -- error: need addressable actuals for VAR *)
clear(ptr)           (* VAR ^T → auto-& of ptr → clear(&ptr) *)
ReadOnly(msg, 11)    (* CONST ^char: pass char* value *)
r := twice(a + b)    (* bare formal: expression OK, by value *)
r := twice(x)        (* also fine — copy of x *)
bump_hour(dt)        (* REF: lvalue; mutates caller’s dt *)
(* bump_hour(make_dt()); -- error if make_dt() is not an lvalue *)
```

---

## C `...` last formal (0.26.7)

Not a fourth passing mode. After at least one named formal, `, ...` lowers to C `, ...`. Extra actuals are untyped in TMod-c; consume them with imported `va_list` / `va_start` / `va_end` and `vprintf` / `vsnprintf`. Illegal on `PROGRAM` / `MODULE` and as the only formal.

See Language Report §8.2.

---

## Open-array formals (0.27.1.219)

An open-array formal (`T[]`, `array[] of T`, `^char[]`, or a one-step alias of those) is a slice. C is the element pointer plus a hidden `integer` `{name}_length` immediately after it. `countof` on that formal reads the length and is not a constant. The source call does not write the count. A fixed array passes its bound. A slice formal passes its length. A `VAR` or `REF` actual written `@array` counts the operand.

`^T` (including `^pchar`), a fixed `T[N]`, and `^array[] of T` stay one C parameter. A written `array[0]` is a zero-length array, not a slice (**0.28.1.273**). A flexible array member has no hidden length. A slice variable with no initializer is one struct of a pointer and a count (**0.28.1.274**, §5.4). A brace-initialized `array of T` stays a C array. On a bare slice variable, `countof(s)` reads the count and `s[]` reads the stored pointer (**0.28.1.275**). A formal's `s[]` is that parameter. `s := t` and `return s` copy the struct (**0.28.1.276**). A function result is that struct. A slice variable passed to a `T[]` formal passes the pointer and the count, and a matching formal packs into the struct (**0.28.1.278**). A call that returns a slice is stored once in `__tmc_svN`, then split into the pointer and the count (**0.28.1.282**). `s := a[i..j]` and `return a[i..j]` copy that view into the struct (**0.28.1.279**). A range passed to a `T[]` formal stays the split actual. `s[i]` on a slice variable is `s.ptr[i]`, and `@s[0]` equals `s[]` (**0.28.1.280**). A formal index stays `buf[i]`. `const array[] of T` freezes the pointer and the count, and `array[] of const T` freezes the elements (**0.28.1.281**). `s[] :=` is not a separate assignment. `array[*] of T` is an incomplete array and has no count (**0.28.1.282**). That field is `T name[]`. An `extern` variable is `extern T name[]`. A field `array[]` is the slice struct (**0.28.1.283**). `countof(r.buf)`, `r.buf[]`, and `r.buf[i]` use the field. A call in the field base is evaluated once for the pointer and again for the count. One nested level is the slice struct (**0.28.1.284**). `array[] of array[N] of T` has `T (*ptr)[N]`. `array[] of array[] of T` has `__tmc_slice_<element> *ptr`. A third level is rejected. Nested fixed-array bounds are written outermost first. A module `function main` should take `argv: ^pchar`. A program takes `args: ^char[]`, and hosted `main` passes `argc` as the length. A call through a procedure variable or a callable field uses that method type's formals and inserts the same count (**0.27.10.265**).

See Language Report §5.4.

---

## Implementation notes (0.25.0)

- Semantic: `semantic_forbid_param_mode_write` on ASSIGN / INC / DEC (after resolve).
- Codegen: `codegen_common.c` — formal `*`, pointee load `(*p)`, call-site auto-`&` for by-ref value formals.
- **Bare copy assign (0.27.11.268):** the non-`VAR` name check applies to `REF` only. `CONST` and `CONST REF` stay rejected. Codegen of a bare formal was already the C local.
- Named open-array alias as `REF` / `VAR` decays like a written open array (**0.26.10.204**). The slice length is **0.27.1.219**. The method owner stays the written name.
- **Not planned:** lowering bare formals as full `REF` (would forbid or rewrite expression actuals).

---

## Related documents

| Document | Role |
|----------|------|
| [language-report.md](language-report.md) §8.2 | Normative language prose |
| [syntax-ebnf.md](syntax-ebnf.md) | `parameter-def` / `formal-parameters` |
| [../CURRENT.md](../CURRENT.md) | Compiler status / version |
| [parameter-passing.md](parameter-passing.md) (this file) | Practical tables and examples |

---

*End of parameter-passing notes.*
