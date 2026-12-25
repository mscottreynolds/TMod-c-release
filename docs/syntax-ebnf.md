# TMod-c — Complete Syntax (EBNF)

**Status:** Living formal grammar (single source of truth for syntax productions).  
**Last updated:** 20 November 2026.  
**Companion:** Language definition prose is in [`language-report.md`](language-report.md).  
**Not here:** Implementation status, changelogs, design essays — see `CURRENT.md` and `language-report.md`.

Notation is EBNF as used in the productions below. Keywords are case-insensitive; identifiers are case-sensitive (see productions and the Language Report). An identifier is at most 255 characters (Language Report §2.2).

```ebnf
(**
 * TMod-c — complete formal EBNF (single source of truth for productions)
 *
 * Builtin types (lowercase reserved type-identifiers):
 *  	 	bool, byte, char, integer, cardinal, real, string
 *)

tmodc-unit = program-unit | module-unit | header-unit ;

(**** Top-level units **********************************************)

program-unit = "PROGRAM" module-name formal-parameters EOS
    { import-stmt }
    declaration-sequence 
    block ;

module-unit = "MODULE" module-name formal-parameters EOS
    { import-stmt }
    declaration-sequence 
    block ;

header-unit = "HEADER" module-name EOS
    { import-stmt }
    declaration-sequence
    "END" [ end-tag ] ;

(* Parsed (0.26.12.212).
   The last identifier is the unit name. A prefix is the package path.
   The end tag repeats that unit name, not the whole qualident.
   Unquoted import search: Language Report §3.1.1. *)
   
module-name = qualident ;

(**** Imports ******************************************************)

import-stmt   = "IMPORT" ( "*" [ "AS" identifier ] | [ import-item { "," import-item } ] ) "FROM" import-source EOS ;
import-source = string-literal | qualident ;

(* "*" (0.27.9.257). An .mh source. Binds the package qualident.
   No bare names. A quoted C header is an error.
   "*" "AS" identifier (0.27.9.258) binds that one name instead.
   st() is the module entry. C stays the module spelling.
   Language Report §3.2. *)

(* AS (0.27.8.253). The alias is one identifier.
   The unit's name is the alias. C keeps the original spelling.
   Type::name as Alias is a free name. *)

import-item = [ type-identifier "::" ] identifier [ "AS" identifier ] ;

(**** Top Level Declarations *************************************************)

declaration-sequence = {  type-decl 
                        | const-decl 
                        | let-decl 
                        | var-decl 
                        | define-decl
                        | method-decl
                        | extern-type-decl
                        | extern-var-decl
                        | extern-proc-decl
                        | extern-func-decl } ;

type-decl   = [ "EXPORT" ] type-def ;
const-decl  = [ "EXPORT" ] const-def ;
let-decl    = [ "EXPORT" ] let-def ;
var-decl    = [ "EXPORT" ] [ "EXTERN" ] var-def     (* top level. *)
            | [ "STATIC" ] var-def ;                (* block level *)

(* DEFINE requires '='. It is TMod-c punctuation and is not emitted. *)

define-decl     = [ "EXPORT" ] "DEFINE" identifier [ "(" define-params ")" ] "=" [ replacement-list ] ;
define-params   = "..."
                | identifier { "," identifier } [ "," "..." ] ;

(* replacement-list: C text after '=' through the newline, including '\'
   continuations. May be empty. Not TMod-c tokens. The '=' is not emitted.
   '(' with no space after the identifier selects the function-like arm. *)

(* Multi-item definitions *)

type-def    = "TYPE" type-item { "," type-item } EOS ;
const-def   = "CONST" const-item { "," const-item } EOS ;
let-def     = "LET" let-item { "," let-item } EOS ;         (* may be used anywhere *)
var-def     = "VAR" var-item { "," var-item } EOS ;

type-item   = identifier "=" type-expression 
			| identifier "FORWARD" ;
			
    (* "FORWARD" (0.24.17.135) is an incomplete struct or union tag.
       As of 0.27.5.234 a same-file body may omit it. The marker stays legal.
       Generated C order: Language Report §4.4. *)
       
const-item  = identifier [ ":" type-specifier ] "=" const-expression ;
let-item    = identifier [ ":" type-specifier ] "=" ( initializer | expression ) ;
var-item    = identifier [ ":" type-specifier ] [ "=" ( initializer | expression ) ] ;

initializer = "{" [ expression { "," expression } ] "}" ;

(**** Types ********************************************************)

(* Full type expressions used on right-hand side of TYPE declarations *)
type-expression = type-specifier
    | type-name
    | struct-type
    | union-type
    | enum-type
    | set-type                  (* SET OF enum in this unit. 0.29.1.286. §5. *)
    | method-type
    | opaque-type-expression
    | qualident "<" type-specifier { "," type-specifier } ">" ; (* future generics *)

opaque-type-expression = "OPAQUE"
                       | "^" "OPAQUE"
                       | "POINTER" "TO" "OPAQUE" ;

(* Used for VAR / LET / CONST / formals / fields / casts / sizeof.
   Bare OPAQUE is opaque-type-expression (TYPE RHS) only.
   ^OPAQUE and POINTER TO OPAQUE are type-specifiers (C void *; 0.26.9.200).
   At most one pointer constructor (^ or POINTER TO) per specifier.
   Further levels: name the inner type, or ^T[]  — not ^^T.
   ARRAY OF may nest; the element type may itself include one ^.
   Language Report §5.1–§5.3. *)
   
type-specifier = [ "CONST" ] type-name [ array-suffix ]
			   | [ "CONST" ] ( "^" | "POINTER" "TO" ) type-name [ array-suffix ]
			   | [ "CONST" ] ( "^" | "POINTER" "TO" ) "OPAQUE" [ array-suffix ]
			   | [ "CONST" ] ( "^" | "POINTER" "TO" ) "ARRAY" [ array-suffix ] "OF" type-specifier
			   | [ "CONST" ] "ARRAY" [ array-suffix ] "OF" type-specifier
			   | [ "CONST" ] set-type ;   (* SET OF enum. No ^set and no array of a set. 0.29.1.286. *)

array-suffix = "[" [ const-expression ] "]"     (* fixed size. A written 0 is a
                                                   zero-length array, not a slice.
                                                   .mh writes [0]. 0.28.1.273. *)
             | "[" "]"                          (* slice T[]. Formal: pointer plus hidden length.
                                                   Variable with no initializer: one struct
                                                   (0.28.1.274). A result is that struct
                                                   (0.28.1.276). A variable actual passes
                                                   the pointer and the count (0.28.1.278).
                                                   A field is that struct (0.28.1.283).
                                                   One nested level is that struct (0.28.1.284).
                                                   A third level is rejected. §5.4. *)
             | "[" "*" "]" ;                    (* Incomplete array T[*]. No count (0.28.1.282).
                                                   A field is a flexible member.
                                                   An extern variable is T name[].
                                                   .mh writes [*]. §5.4. *)
    (* .mh type-spec (0.27.1.217, @format 1) writes this suffix on a named
       or opaque leaf: Node[], ^Node[], integer 32[4]. A pointer on the
       array, a nested array, or a const mismatch uses the keyword form
       array[] of … / ^array[] of …. A line with no suffix still parses.
       An older compiler rejects a new array line. *)

type-name = type-identifier { type-identifier }   (* "int", "long long", etc. *)
          | width-type ;

width-type = ( "integer" | "cardinal" | "real" ) decimal-integer ;

    (* Exact width. Closed N: integer/cardinal 8|16|32|64; real 32|64.
       Decimal digits only (no 0x, no '_', no leading zeros).
       Not a rebindable name; typical use is TYPE RHS or a type-specifier.
       Same production in .mh type-spec (fields, formals, results); mutually
       exclusive with extra C words ("long long"). *)

type-identifier = identifier ;

    (* lowercase builtins: bool, byte, char, integer, cardinal, real, string. *)

(* Planned? `type Foo = struct Bar`. `type Foo = struct of`... *)

struct-type = [ "PACKED" ] "STRUCT" [ type-identifier ] [ "EXTENDS" type-identifier ] [ "OF" ] [ EOS ] 
			{ field-decl EOS } 
			"END" ;

union-type = "UNION" [ "OF" ] [ EOS ] 
           { field-decl EOS } 
           "END" ;

enum-type = "ENUM" [ "OF" ] [ EOS ] 
          enum-decl { "," enum-decl } [ "," ] [ EOS ] 
          "END" ;

enum-decl  = identifier [ "=" const-expression ] ;

(* E is an enum whose members are distinct and in 0 .. 63. 0.29.1.286.
   The body is in this unit, or it is imported from a .mh whose member
   lines carry the owner and the value (0.29.1.293).
   The .mh spelling of the set is "set of" Name (0.29.1.292). *)
set-type = "SET" "OF" type-identifier ;

method-type = ( "PROCEDURE" | "FUNCTION" ) formal-parameters ;

(* Field of STRUCT or UNION.
   Named field: type-specifier (name a nested struct first).
   Anonymous UNION (0.27.4.228): members promote into the enclosing
   struct or named union. Anonymous STRUCT is not a field. *)
   
field-decl  = identifier ":" type-specifier [ "=" const-expression ]
            | anon-union ;

anon-union  = "UNION" [ EOS ] { field-decl EOS } "END" ;

return-type = [ "CONST" ] [ "^" | "POINTER" "TO" ] type-identifier ;

(* Placeholder for full template/generic definition support *)

template-decl = "TEMPLATE" "<" template-parameter { "," template-parameter } ">"
                ( type-decl | struct-decl | method-prototype ) ;

template-parameter = type-identifier [ ":" type-specifier ] ;   (* T: Type or just T *)

(**** Methods ******************************************************)

method-decl = [ "EXPORT" ] [ "EXTERN" ] method-prototype ;

(* Foreign symbols — see "Modules, imports, exports, and foreign symbols" *)

(* EXPORT may lead or follow EXTERN (0.27.9.261).
   export extern type Name and extern export type Name are one declaration.
   A bare foreign type emits no typedef. The .mh line is
   export type Name opaque. Language Report §3.2. *)

extern-prefix    = "EXTERN" [ "EXPORT" ]
                 | "EXPORT" "EXTERN" ;
extern-type-decl = extern-prefix "TYPE" identifier [ "=" extern-type-rhs ] EOS ;
extern-type-rhs  = type-expression
                 | "STRUCT" [ type-identifier ] ;   (* C tag alias; no fields, no END *)
extern-var-decl  = extern-prefix "VAR" var-item { "," var-item } EOS ;
extern-proc-decl = extern-prefix "PROCEDURE" identifier formal-parameters EOS ;
extern-func-decl = extern-prefix "FUNCTION" identifier formal-parameters EOS ;

method-prototype = ( [ "INFIX" ] [ "RECURSIVE" ] | [ "RECURSIVE" ] [ "INFIX" ] )
    ( "PROCEDURE" | "FUNCTION" )
    method-name formal-parameters [ "FORWARD" ] EOS ;

    (* INFIX and RECURSIVE may appear in either order. Each keyword once.
       INFIX (0.29.1.295) is an instance method with one formal after the
       receiver. The infix spelling p name q requires that tag.
       [ "FORWARD" ] stays optional in the grammar.
       As of 0.27.6.237 a later top-level procedure or function may be
       called without it. EXTERN, and a forward with no body, stay prototypes.
       Language Report §4.4 and §8.3. *)

(* A declaration writes one type name before "::". *)
method-name = [ type-identifier "::" ] identifier ;

(* A call may use a package qualident before "::" (Planned).
   Point::print and tmodc.arena.Point::print are both this form.
   Language Report §3.2. Not implemented. *)
qualified-method-name = [ qualident "::" ] identifier ;

method-def = method-prototype
    block;

formal-parameters = "(" [ parameter-def { "," parameter-def } [ "," "..." ] ] ")" [ ":" return-type ] ;

    (* C varargs pass-through (0.26.7). At least one named formal; "..." last.
       Emit ", ..." in C. No TMod-c va_list. Not on PROGRAM/MODULE. *)

parameter-def = [ "VAR" | "REF" | "CONST" ] identifier ":" type-specifier ;

(**** Blocks & Statements ******************************************)

block = 
    "BEGIN"
        { require-clause }
        statement-sequence
        [ return-statement ]
        { ensure-clause }
    "END" [ end-tag ] ;

end-tag = identifier [ "::" identifier ] ;

(* Design by Contract clauses *)

require-clause      = "REQUIRE" expression EOS ;
ensure-clause       = "ENSURE" expression EOS ;
invariant-clause    = "INVARIANT" expression EOS ; (* allowed only in loop bodies *)

statement-sequence = definition-sequence { statement EOS } [ return-statement ] ;

definition-sequence = { const-def | let-def | var-def } ;

(****** Statements ****************************************************)

statement = 
    block
    | if-then-statement
    | switch-statement
    | while-statement
    | repeat-statement
    | for-statement
    | loop-statement
    | assignment-stmt
    | call-stmt
    | break-statement
    | continue-statement
    | expr-statement
    | defer-stmt
    | debug-stmt
    | assert-stmt
    | let-stmt
    | inc-dec-stmt ;

let-stmt = let-def ;

if-then-statement =
    "IF" expression "THEN" statement-sequence
    { "ELSIF" expression "THEN" statement-sequence }
    [ "ELSE" statement-sequence ]
    "END" ;

(* No fallthrough between arms. ELSE is required and is the last arm.
   Else labels are parsed (0.27.7.242). Bare "ELSE" ":" is the
   residual alone. "ELSE" "DEFAULT" ":" is the same arm. A list that
   names a constant ends with "DEFAULT". "DEFAULT" is last.
   "DEFAULT" is a lexer keyword. *)

switch-statement =
    "SWITCH" expression "OF"
        { "CASE" case-labels ":" statement-sequence }
        "ELSE" [ else-labels ] ":" statement-sequence
    "END" ;

case-labels = const-expression { "," const-expression } ;

else-labels = "DEFAULT"
            | const-expression { "," const-expression } "," "DEFAULT" ;

while-statement =
    "WHILE" expression "DO" 
        [ "BOUND" const-expression ]
        { invariant-clause } 
        statement-sequence 
    "END" ;

repeat-statement =
    "REPEAT"
        [ "BOUND" const-expression ]
        { invariant-clause }
        statement-sequence 
    "UNTIL" expression ;

for-statement =
    "FOR" identifier ( ":=" | [ ":" type-specifier ] "=" ) expression
        ( "TO" | "DOWNTO" ) expression [ "BY" const-expression ] "DO"
        { invariant-clause }
        statement-sequence 
    "END" ; 

loop-statement =
    "LOOP" 
        [ "BOUND" const-expression ]
        { invariant-clause } 
        statement-sequence 
    "END" ;

(* BOUND is implemented (0.27.5.232) on WHILE, REPEAT, and LOOP.
   One const-expression, then end of statement. FOR has no BOUND.
   LOOP BOUND 0 is the idle loop. WHILE and REPEAT reject 0.
   The largest trusted value is 2147483647. *)

assignment-stmt = designator ( ":=" | compound-assignment ) expression ;
    (* A slice variable's := copies the two-word struct (0.28.1.276).
       Compound assignment on that variable is an error. §5.4. *)

compound-assignment
    = "*=" | "/=" | "%=" | "+=" | "-=" | "<<=" | ">>=" | "&=" | "|=" ;

call-stmt = ( qualified-method-name | designator ) "(" [ argument-list ] ")" 
		  { "." identifier "(" [ argument-list ] ")" } ;
expr-statement = "(" expression ")" ;        		(* explicit discard of results *)
return-statement = "RETURN" [ expression ] ;    	(* expression required in FUNCTION.
                                                   A slice result returns the struct (0.28.1.276).
                                                   A valued return uses __ret_l only when a
                                                   reached DEFER will run (0.28.1.277). §5.4, §7.3. *)
break-statement    = "BREAK" ;
continue-statement = "CONTINUE" ;
inc-dec-stmt = "INC" "(" designator [ "," expression ] ")" 
             | "DEC" "(" designator [ "," expression ] ")" ;
defer-stmt = "DEFER" statement ;
debug-stmt = "DEBUG" statement ;
assert-stmt = "ASSERT" expression [ "," assert-msg ]
assert-msg = const-expression ;

(************** Designators ****************************)

designator = qualident { selector } ;

selector = "." identifier       (* field access; call => instance method sugar *)
    | "[" expression "]"        (* array element; pointer-to-array peel (0.26.5.178);
                                 * also C-index of ^T when T is not an array (0.26.7.191);
                                 * written ^Named first: ^sds[i] is sds (0.26.8.196) *)
    | "^" ;                     (* Pascal-style dereference *)
    
    (* C-index p[i] on ^T has type T (same strip as p^); C is p[i], not (*p)[i].
     * Written ^ is stripped before alias chase (^sds[i] is sds, not char).
     * Pointer-to-array p[i] peels: C (*(p))[i]. argv: ^char[] is not a peel. *)

(*** INC / DEC - both statement and expression forms ***)

inc-dec-expr = "INC" "(" designator [ "," expression ] ")"
             | "DEC" "(" designator [ "," expression ] ")" ;

qualident = identifier { "." identifier } ;
identifier = (letter | "_") , { letter | digit | "_" } ;

    (* Length: at most 255 characters (Language Report §2.2). Not encoded in the production. *)

(************** Expressions ****************************)

(* Expression precedence chain - right-associative where appropriate *)

expression = conditional-expression;

conditional-expression = logical-or-expression
    | logical-or-expression "?" expression ":" conditional-expression ;

logical-or-expression = logical-and-expression { "OR" logical-and-expression } ;

logical-and-expression = equality-expression { "AND" equality-expression } ;

equality-expression = relational-expression { equality-op relational-expression } ;
equality-op = "==" | "!=" | "<>" ;          (* "<>" is the same as "!=". On a set, both sides are that set (0.29.1.290). A brace takes the other operand's set type. *)

relational-expression = infix-expression { relational-op infix-expression } ;
relational-op = "<" | ">" | "<=" | ">=" | "IN" ;  (* IN: SET OF membership (0.29.1.291). Not a type guard. FOR does not read IN. *)

infix-expression = shift-expression { identifier shift-expression } ;
    (* One argument besides the receiver. Left-associative.
       Looser than the shifts. Tighter than the comparisons, IN, AND, and OR.
       The identifier is an INFIX instance method (0.29.1.295).
       p.add(q) does not use this production. *)

shift-expression = additive-expression { shift-op additive-expression } ;
shift-op = "<<" | ">>" ;

additive-expression = multiplicative-expression { additive-op multiplicative-expression } ;
additive-op = "+" | "-" | "|"  | "XOR";
    (* On a set, "+" is union and "-" is difference (0.29.1.291). "|" is not a set operator. *)

multiplicative-expression = power-expression { mult-op power-expression } ;
mult-op = "*" | "/" | "%" | "&" | "DIV" | "MOD" ;
    (* On a set, "*" is intersection (0.29.1.291). "&" is not a set operator. *)

power-expression = unary-expression 
    | unary-expression "**" power-expression; (* right-associative *)

unary-expression = inc-dec-expr
    | "@" postfix-expression [ "AS" type-specifier ]     (* (@e) as T *)
    | cast-expression
    | prefix-op unary-expression ;

cast-expression = "CAST" "(" type-specifier "," expression ")"
    | postfix-expression "AS" type-specifier  (* postfix cast *)
    | postfix-expression ;

prefix-op = "NOT" | "!" | "~" | "+" | "-" | "^";

postfix-expression = primary-expression
    { "[" expression "]"
        (* Also "[" expression ".." expression "]" and
           "[" expression "..<" expression "]".
           Inclusive length is end - start + 1. Half-open length is end - start.
           "[" [ expression ] ".." "]" is a[i..] and a[..] (0.29.2.301).
           a[..j] is not a form. "..<" requires both ends.
           "[" "]" is the stored pointer and is not a[..] (0.28.1.275).
           On := and return the range is a slice value (0.28.1.279).
           "[" expression "]" on a slice variable is s.ptr[i] (0.28.1.280).
           const array[] of T freezes the pointer and the count (0.28.1.281).
           A field array[] uses the same spellings (0.28.1.283).
           One nested level uses .ptr (0.28.1.284).
           Language Report §5.4. *)
    | "(" [ argument-list ] ")"		(* free call, or field+call => instance method *)
    | "." identifier                (* field; next "(" may form instance call *)
    | "^"
    } ;

instance-method-call = "." identifier "(" [ argument-list ] ")" ;

type-qualified-call = qualident "::" identifier "(" [ argument-list ] ")" ;
    (* Planned when the qualident has a dot. Point::print is the
       implemented call. Language Report §3.2. *)

argument-list = expression { "," expression } ;

primary-expression = identifier
    | literal
    | "(" expression ")"
    | array-literal         (* { expr {, expr} } *)
    | designator 
    | range-expression
    | countof-expression
    | type-qualified-call ;

range-expression = additive-expression ".." additive-expression ; (* inclusive. Free form and case labels stay unparsed. The bracket slice is implemented, §5.4. Half-open "..<" and an omitted end are bracket forms only. *)

array-literal = "{" [ expression { "," expression } ] [","] "}" ;

    (* No target and one element type: array[N] of T. Language Report §6.3.
       A written target stays that type. A written set type makes this the
       set constructor (0.29.1.289). A brace beside ==, !=, +, *, or - takes
       the other operand's set type (0.29.1.290, 0.29.1.291). A brace with no
       set type stays the array. *)

literal = integer-literal | real-literal | char-literal | string-literal
    | "TRUE" | "FALSE" | "NIL" ;

integer-literal = decimal-integer | hexadecimal-integer | octal-integer | binary-integer ;
decimal-integer     = digit { [ seperator ] digit } ;*)
hexadecimal-integer = "0x" hex-digit { [ seperator ] hex-digit } ;
octal-integer       = "0o" octal-digit { [ seperator ] octal-digit } ;
binary-integer      = "0b" binary-digit { [ seperator ] binary-digit } ;

hex-digit    = digit | "A".."F" | "a".."f" ;
octal-digit  = "0".."7" ;
binary-digit = "0" | "1" ;
seperator    = "_" ;        (* optional thousands/grouping seperator *)

real-literal = decimal-part [ "." decimal-part ] [ exponent-part ] ;
decimal-part = digit { [ seperator ] digit } ;
exponent-part = ("E" | "e") [ "+" | "-" ] digit { [ seperator ] digit } ;

char-literal   = "'" ( character | escape-sequence ) "'" ;
(* string-literal type is builtin string; see "Builtin type: string" *)
string-literal = '"' { character except '"' | escape-sequence } '"' ;

letter = "a".."z" | "A".."Z" ;
digit  = "0".."9" ;

escape-sequence = "\\" | "\'" | "\"" | "\?" | "\a" | "\b" | "\f" | "\n" 
	| "\r" | "\t" | "\v" | "\x" hex-digit hex-digit
    | "\" octal-digit [ octal-digit [ octal-digit ] ] ;

character = (* any printable char except " or \ or control chars *) ;

const-expression = expression ; (* Expressions that can be computed at compile time; *)
                                (* an integer literal, an enumeration constant, a character constant, *)
                                (* or arithmetic on those. *)

sizeof-expession = "SIZEOF" "(" ( type-specifier | designator ) ")" ;

countof-expression = "COUNTOF" "(" type-specifier | designator ")" ;
    (* Outermost element count of a complete fixed array. Type integer. *)

(******* Keywords *******************************************************************)

(* Keywords are case-insensitive: "IF", "if", "If", "iF" are recognized as the same *)
(* Identifiers are case-sensitive: "MyVar", "myvar", "MYVAR" are distinct. *)

(* "DEFAULT" marks the residual on an else arm (0.27.7.242). *)
keyword = "AND" | "ARRAY" | "AS" | "ASSERT" | "BEGIN" | "BOUND" | "BREAK" | "BY" |
        "CASE" | "CAST" | "CONST" | "CONTINUE" | "COUNTOF" | "DEBUG" | "DEC" |
        "DEFAULT" | "DEFINE" | "DEFER" | "DIV" | "DO" | "DOWNTO" | "ELSE" |
        "ELSIF" | "END" |
        "ENSURE" | "ENUM" | "EXPORT" | "EXTENDS" | "EXTERN"| "FALSE" | "FOR" |
        "FORWARD" | "FROM" | "FUNCTION" | "HEADER" | "IF" | "IMPORT" | "IN" | "INC" |
        "INFIX" |
        "INVARIANT" | "LET" | "LOOP" | "MOD" | "MODULE" | "NIL" | "NOT" | "OF" |
        "OPAQUE" | "OR" | "PACKED" | "POINTER" | "PROCEDURE" | "PROGRAM" |
        "RECURSIVE" | "REF" | "REPEAT" | "REQUIRE" | "RETURN" | "SET" | "SIZEOF" |
        "STATIC" | "STRUCT" | "SWITCH" | "THEN" | "TO" | "TRUE" | "TYPE" | "UNION" |
        "UNTIL" | "VAR" | "WHILE" | "XOR" | "TEMPLATE" ;

(**** End-of-Statement ****************************)

(* Layout convention (for authors):
   - Prefer one statement per line.
   - Multiple statements on one line require ';'.
   - Indentation is NOT significant.
*)

EOS = ";" | newline-when-eos ;

newline-when-eos = NEWLINE (* unless any of:

  (1) Explicit continuation: '\' is the last non-whitespace before NEWLINE
      (lexer suppresses the line break).

  (2) Bracketed expression: inside (), [], {} delimiter pairs in expressions.

  (3) Trailing continuator: the last non-comment token on the line cannot
      complete the current phrase. Includes:
        :=  ,  .  ::  +  -  *  /  ^  @  (  [  {
        and  or  xor  =  <>  <=  >=  <  >
        keywords that grammatically require a following phrase
        (if, elsif, while, repeat, for, return, require, ensure, then, else, …).

  (4) Anchor-not-yet-closed: statement forms with a fixed closing marker
      before EOS — notably import-stmt before FROM import-source.
      Comma-separated declaration lists (VAR, CONST, LET, TYPE) also continue
      on the next line when the previous line ended with ','.

';' always ends a statement (except inside strings and comments).

import-stmt EOS placement: IMPORT … FROM import-source EOS
  (EOS is after the import-source operand, not after each import-item). *)

(******* Comments *****************************************************)

comment = { single-line-comment | c-style-comment | pascal-style-comment } ;

single-line-comment = "//" ... newline
c-style-comment = "/*" ... "*/"
pascal-style-comment = "(*" ... { pascal-style-comment } ... "*)"    

(***************************************************************************)
```

---

*End of formal syntax. For informal rules and semantics, see the [TMod-c Language Report](language-report.md).*
