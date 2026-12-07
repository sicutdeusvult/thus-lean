/-
THUS Lean: what a proof rests on.

Lean's kernel accepts a theorem relative to the axioms its proof uses. Lean itself brings three, and mathematics done in Lean
rests on them every day. Anything else a proof rests on is something nobody proved:

  `sorry`              the proof is not finished: Lean wrote the axiom `sorryAx` in its place
  an axiom of its own  a statement taken for granted, in this project or in something it imports
  compiled code        `native_decide` and its kin: the kernel did not check the proof, it took a compiled program's answer,
                       and Lean wrote an axiom of its own for it

This file answers one question for any declaration: which axioms does it rest on? It follows everything the declaration's
statement and its proof use, and everything those use, down to the axioms, in the environment the kernel accepted. It is the
question `#print axioms` asks, answered here for many declarations at once, and from the declarations themselves: it does not
read the list of axioms a compiled file carries for its own declarations.

`ThusLean.Strict` uses it to refuse unfinished proofs in a file as it is compiled. `ThusLean.Audit` uses it on whole compiled
libraries, behind `thus audit`.
-/
import Lean
open Lean

namespace ThusLean

/-- The three axioms Lean itself brings. A proof may rest on these, and here on nothing else. -/
def leanAxioms : Array Name := #[``propext, ``Classical.choice, ``Quot.sound]

/-- Does this axiom stand for "a compiled program said so"? Lean names the axiom `native_decide` writes
`<declaration>._native.native_decide.ax_<n>`, and the ones of its kin the same way. Older Leans used three fixed names. -/
def isCompiled (a : Name) : Bool :=
  a.components.contains (Name.mkSimple "_native")
    || a == Name.mkStr2 "Lean" "ofReduceBool" || a == Name.mkStr2 "Lean" "ofReduceNat" || a == Name.mkStr2 "Lean" "trustCompiler"

/-! ## Which axioms -/

/--
The declaration a name is counted under. Almost always itself. The types and constructors of one `inductive` block are counted
together, under the block's first type, because they are declared together and use each other; so are the definitions of one
`unsafe` or `partial` block, the only other declarations that may use themselves.
-/
def keyOf (env : Kernel.Environment) (c : Name) : Name :=
  match env.find? c with
  | some (.inductInfo v) => v.all.head?.getD c
  | some (.ctorInfo v) =>
    match env.find? v.induct with
    | some (.inductInfo t) => t.all.head?.getD v.induct
    | _ => v.induct
  | some (.defnInfo v) => if v.safety == .safe then c else v.all.head?.getD c
  | _ => c

/-- The declarations counted under a key: the key itself, or its whole block. -/
def membersOf (env : Kernel.Environment) (key : Name) : List Name :=
  match env.find? key with
  | some (.inductInfo v) =>
    v.all ++ v.all.flatMap fun t =>
      match env.find? t with
      | some (.inductInfo i) => i.ctors
      | _ => []
  | some (.defnInfo v) => if v.safety == .safe then [key] else v.all
  | _ => [key]

/-- What one declaration uses directly, in its statement and in its proof or value. -/
def usesOf (env : Kernel.Environment) (c : Name) : Array Name :=
  match env.find? c with
  | some (.axiomInfo v) => v.type.getUsedConstants
  | some (.defnInfo v) => v.type.getUsedConstants ++ v.value.getUsedConstants
  | some (.thmInfo v) => v.type.getUsedConstants ++ v.value.getUsedConstants
  | some (.opaqueInfo v) => v.type.getUsedConstants ++ v.value.getUsedConstants
  | some (.ctorInfo v) => v.type.getUsedConstants
  | some (.recInfo v) => v.type.getUsedConstants
  | some (.inductInfo v) => v.type.getUsedConstants
  | some (.quotInfo _) => #[]
  | none => #[]

/-- A key being worked on: what it uses, how far through that the work is, and the axioms found for it so far. -/
structure Frame where
  key : Name
  uses : Array Name
  next : Nat := 0
  found : NameSet := {}
  deriving Inhabited

def frameOf (env : Kernel.Environment) (key : Name) : Frame := Id.run do
  let members := membersOf env key
  let mut uses : Array Name := #[]
  let mut found : NameSet := {}
  for m in members do
    if let some (.axiomInfo _) := env.find? m then found := found.insert m
    for u in usesOf env m do
      unless members.contains u do uses := uses.push u
  return { key, uses, found }

/-- What has been worked out so far: for each key, the axioms it rests on. Kept between questions, so nothing is followed twice. -/
abbrev Known := Std.HashMap Name (Array Name)

/--
The axioms `c` rests on, by name order, and what is known after working it out.

It walks down from `c` without recursion, so a long chain of lemmas is no deeper than a short one. Should it meet a key it is
already working on, which the kernel does not allow outside the blocks counted together above, it does not follow it again:
what that key rests on is counted where its own work ends.
-/
def axiomsOf (env : Kernel.Environment) (known : Known) (c : Name) : Array Name × Known := Id.run do
  let root := keyOf env c
  if let some r := known[root]? then return (r, known)
  let mut known := known
  let mut stack : Array Frame := #[frameOf env root]
  let mut working : NameSet := NameSet.empty.insert root
  let mut answer : Array Name := #[]
  while !stack.isEmpty do
    let top := stack.back!
    if h : top.next < top.uses.size then
      let u := keyOf env top.uses[top.next]
      stack := stack.set! (stack.size - 1) { top with next := top.next + 1 }
      if let some r := known[u]? then
        stack := stack.modify (stack.size - 1) fun f => { f with found := r.foldl (·.insert ·) f.found }
      else if !working.contains u then
        stack := stack.push (frameOf env u)
        working := working.insert u
    else
      stack := stack.pop
      let r := top.found.toArray.qsort (fun a b => a.toString < b.toString)
      known := known.insert top.key r
      working := working.erase top.key
      if stack.isEmpty then answer := r
      else stack := stack.modify (stack.size - 1) fun f => { f with found := r.foldl (·.insert ·) f.found }
  return (answer, known)

/-! ## What is wrong with them -/

/-- What one declaration rests on that is not one of Lean's three. -/
structure Rests where
  /-- The proof is unfinished: it uses `sorry`. -/
  unfinished : Bool := false
  /-- Axioms Lean wrote because compiled code gave the answer, which the kernel did not check. -/
  compiled : Array Name := #[]
  /-- Axioms that are nobody's but this project's, or of something it imports. -/
  own : Array Name := #[]
  deriving Inhabited

/-- Sort a declaration's axioms into what is wrong with them. Lean's three are not mentioned. -/
def Rests.ofAxioms (axioms : Array Name) : Rests := Id.run do
  let mut r : Rests := {}
  for a in axioms do
    if a == ``sorryAx then r := { r with unfinished := true }
    else if isCompiled a then r := { r with compiled := r.compiled.push a }
    else if !leanAxioms.contains a then r := { r with own := r.own.push a }
  return r

/-- Nothing but Lean's three. -/
def Rests.clean (r : Rests) : Bool := !r.unfinished && r.compiled.isEmpty && r.own.isEmpty

/-! ## What a person wrote, and what Lean wrote beside it -/

/-- The name as a person wrote it: a private declaration's, without the prefix Lean gives it. -/
def plain (c : Name) : Name := privateToUserName c

def shown (c : Name) : String := "`" ++ (plain c).toString ++ "`"

/-- Names in a sentence: `a`, `a and b`, `a, b and c`. -/
def listed (names : Array Name) : String :=
  match names.toList.map shown with
  | [] => ""
  | [a] => a
  | xs => ", ".intercalate xs.dropLast ++ " and " ++ xs.getLast!

/-- The names a function type binds, in order. -/
def binders (type : Expr) : Array Name := Id.run do
  let mut out := #[]
  let mut e := type
  while e.isForall do
    out := out.push e.bindingName!
    e := e.bindingBody!
  return out

/-- Is `c` the projection to a field of the structure it is named in? Told from the kernel's own records: the type has one
constructor, the constructor has a field of that name, and `c` takes the structure after its parameters. -/
def isFieldOf (env : Kernel.Environment) (type : InductiveVal) (field : String) (c : ConstantInfo) : Bool :=
  match type.ctors with
  | [ctor] =>
    match env.find? ctor with
    | some (.ctorInfo k) =>
      let fields := (binders k.type).extract k.numParams (k.numParams + k.numFields)
      fields.contains (Name.mkSimple field) && (binders c.type).size > k.numParams
    | _ => false
  | _ => false

/-- What Lean writes beside a constructor. -/
def besideConstructor : List String := ["injEq", "inj", "sizeOf_spec", "elim", "noConfusion"]

/-- What Lean writes beside an inductive type or a structure. -/
def besideType : List String :=
  ["rec", "recOn", "casesOn", "brecOn", "binductionOn", "below", "ibelow", "ndrec", "ndrecOn", "noConfusion", "noConfusionType",
   "ofNat", "toCtorIdx", "ctorIdx", "ofNat_ctorIdx", "ctorIdx_ofNat", "ctorElim", "ctorElimType"]

/-- What Lean writes beside a definition, when something asks for it. -/
def besideDefinition : List String :=
  ["eq_def", "eq_unfold", "induct", "induct_unfolding", "fun_cases", "fun_cases_unfolding", "mutual_induct", "congr_simp"]

/--
Did Lean write `c` itself, beside something a person wrote? Told from the name and the kernel's own records only, so that a
compiled library and a file being compiled are judged the same way.

It is used for two things: counting the theorems a person wrote, and saying what is wrong under the name the person knows.
It is never used to leave a declaration unlooked at.
-/
def generated (env : Kernel.Environment) (c : Name) : Bool :=
  let p := plain c
  if p.isInternalDetail || p.hasMacroScopes then true else
  match c with
  | .str parent last =>
    match env.find? parent with
    | some (.ctorInfo _) => besideConstructor.contains last
    | some (.inductInfo t) =>
      besideType.contains last || last.startsWith "brecOn_" || last.startsWith "below_"
        || (match env.find? c with
            | some info => isFieldOf env t last info
            | none => false)
    | some (.defnInfo _) | some (.thmInfo _) | some (.opaqueInfo _) => besideDefinition.contains last
    | _ => false
  | _ => false

/-! ## A whole set of declarations -/

/-- One declaration that rests on more than Lean's three, or is an axiom itself. -/
structure Finding where
  name : Name
  isAxiom : Bool
  isTheorem : Bool
  rests : Rests
  /-- Lean wrote this declaration itself. -/
  generated : Bool
  /-- Its own statement or proof uses `sorry`. -/
  sorryHere : Bool := false
  /-- The declarations it uses that are themselves not proven. -/
  sorryIn : Array Name := #[]
  /-- Its own proof took a compiled program's answer. -/
  compiledHere : Bool := false
  /-- The declarations it uses that did. -/
  compiledIn : Array Name := #[]
  deriving Inhabited

/-- What was found in a set of declarations. -/
structure Survey where
  /-- Every declaration looked at, with the ones Lean writes itself. -/
  declarations : Nat := 0
  /-- The theorems a person wrote, each with the axioms it rests on, by name. -/
  theorems : Array (Name × Array Name) := #[]
  /-- Every declaration that rests on more than Lean's three, by name. -/
  findings : Array Finding := #[]

/-- What `c` uses directly, counting as its own what Lean wrote under its name: `c._proof_1` is part of `c`. -/
def reach (env : Kernel.Environment) (c : Name) : Array Name := Id.run do
  let mine (u : Name) : Bool := u != c && (plain c).isPrefixOf (plain u) && generated env u
  let mut out : Array Name := #[]
  let mut seen : NameSet := NameSet.empty.insert c
  let mut todo : Array Name := #[c]
  while !todo.isEmpty do
    let d := todo.back!
    todo := todo.pop
    for u in usesOf env d do
      unless seen.contains u do
        seen := seen.insert u
        if mine u then todo := todo.push u else out := out.push u
  return out

/-- Look at every one of `names`: all of them, the ones Lean wrote too. -/
def survey (env : Kernel.Environment) (names : Array Name) : Survey := Id.run do
  let mut known : Known := {}
  let mut out : Survey := { declarations := names.size }
  for c in names.qsort (fun a b => (plain a).toString < (plain b).toString) do
    let (axioms, known') := axiomsOf env known c
    known := known'
    let info := env.find? c
    let isAxiom := info matches some (.axiomInfo _)
    let isTheorem := info matches some (.thmInfo _)
    let made := generated env c
    if isTheorem && !made then out := { out with theorems := out.theorems.push (c, axioms) }
    let rests := Rests.ofAxioms axioms
    if isAxiom || !rests.clean then
      -- where it comes from: this declaration's own words, or something it uses
      let mut f : Finding := { name := c, isAxiom, isTheorem, rests, generated := made }
      for u in reach env c do
        if u == ``sorryAx then f := { f with sorryHere := true }
        else if isCompiled u then f := { f with compiledHere := true }
        else if !(env.find? u matches some (.axiomInfo _)) then
          let (below, known') := axiomsOf env known u
          known := known'
          let r := Rests.ofAxioms below
          if r.unfinished then f := { f with sorryIn := f.sorryIn.push u }
          unless r.compiled.isEmpty do f := { f with compiledIn := f.compiledIn.push u }
      out := { out with findings := out.findings.push f }
  return out

/-- Nothing in the set rests on more than Lean's three. -/
def Survey.ok (s : Survey) : Bool := s.findings.isEmpty

/--
The findings worth a line each: every one under a name a person wrote, and of the ones Lean wrote only those that no such
line already speaks for. `foo._proof_1` is spoken for by `foo`, and what Lean wrote beside a type by the type.
-/
def Survey.told (s : Survey) : Array Finding :=
  let written := s.findings.filter (!·.generated)
  let spokenFor (f : Finding) : Bool := written.any fun w => (plain w.name).isPrefixOf (plain f.name)
  written ++ s.findings.filter fun f => f.generated && !spokenFor f

/-- What is wrong with one declaration, in sentences, one for each kind of thing. -/
def Finding.words (f : Finding) : Array String := Id.run do
  let c := shown f.name
  let mut out := #[]
  if f.isAxiom then
    if isCompiled f.name then
      out := out.push s!"{c} is an axiom Lean wrote because compiled code gave the answer. The kernel did not check it."
    else
      out := out.push s!"{c} is stated as an axiom: it is taken for granted, not proven."
  if f.rests.unfinished then
    let what := if f.isTheorem then "is not proven" else "is not finished"
    if f.sorryHere then
      out := out.push s!"{c} {what}: it uses `sorry`."
    else if !f.sorryIn.isEmpty then
      out := out.push s!"{c} {what}: it rests on {listed f.sorryIn}, which {if f.sorryIn.size == 1 then "is" else "are"} not finished."
    else
      out := out.push s!"{c} {what}: it rests on `sorry`."
  let own := f.rests.own.filter (· != f.name)
  unless own.isEmpty do
    out := out.push s!"{c} rests on the {if own.size == 1 then "axiom" else "axioms"} {listed own}, which nobody proved. A proof here may rest on Lean's own three axioms and on nothing else."
  let compiled := f.rests.compiled.filter (· != f.name)
  unless compiled.isEmpty do
    if f.compiledHere || f.compiledIn.isEmpty then
      out := out.push s!"{c} was accepted because compiled code gave the answer, as `native_decide` does. The kernel did not check it."
    else
      out := out.push s!"{c} rests on {listed f.compiledIn}, which the kernel did not check: compiled code gave the answer, as `native_decide` does."
  return out

end ThusLean
