/-
THUS Lean: the audit behind `thus audit`. What every theorem of a compiled library rests on.

  thus audit Thus                   the theorems THUS Lean brings
  thus audit --list Thus            the same, with every theorem and its axioms
  thus audit MyCoin                 a library of your own, from the folder of its package, once it is built

It reads the compiled library the way an import does, but runs none of its code and loads none of its extensions: it reads
declarations, the ones the kernel accepted when the library was built. Then it asks what every one of them rests on
(`ThusLean.Rests`), the ones Lean wrote itself too, and answers with the count, the axioms, and every declaration that rests on
more than Lean's own three. Its exit code is 0 only when there is none.

The audit trusts a compiled file to be what Lean's kernel accepted when it was built. To have the kernel check a library
again, from the compiled files alone, run `leanchecker`, which ships with Lean, on the same library.
-/
import ThusLean.Rests
open Lean

namespace ThusLean.Audit

structure Report where
  roots : Array Name
  /-- What to call them in the report, when that is not their names: the file `thus check` compiled. -/
  title : Option String := none
  modules : Array Name := #[]
  survey : Survey := {}
  /-- Where each finding was declared. -/
  home : Std.HashMap Name Name := {}

/-- Is `m` one of the libraries asked about, or a module of one? -/
def under (roots : Array Name) (m : Name) : Bool := roots.any (·.isPrefixOf m)

/-- Read the libraries and look at every declaration of theirs. -/
def run (roots : Array Name) : IO Report := do
  if (← searchPathRef.get).isEmpty then initSearchPath (← findSysroot)
  let env ← importModules (roots.map fun m => { module := m }) {} (loadExts := false)
  let kernel := env.toKernelEnv
  let all := env.header.moduleNames
  let wanted := all.map (under roots)
  -- a compiled file also names what the compiler made for its own use; only what the kernel holds is a declaration
  let names := kernel.const2ModIdx.fold (init := #[]) fun acc c idx =>
    if wanted[idx.toNat]! && (kernel.find? c).isSome then acc.push c else acc
  let survey := survey kernel names
  let home := survey.findings.foldl (init := {}) fun acc f =>
    match kernel.const2ModIdx[f.name]? with
    | some idx => acc.insert f.name all[idx.toNat]!
    | none => acc
  return { roots, modules := all.filter (under roots), survey, home }

def Report.ok (r : Report) : Bool := r.survey.ok

/-- Nothing was there to look at: what was named holds no declaration. -/
def Report.empty (r : Report) : Bool := r.survey.declarations == 0

def count (n : Nat) (one many : String) : String := s!"{n} {if n == 1 then one else many}"

def axiomsText (axioms : Array Name) : String :=
  if axioms.isEmpty then "no axiom" else ", ".intercalate (axioms.toList.map toString)

/-- The report, in lines a person reads. -/
def Report.lines (r : Report) (list : Bool) : Array String := Id.run do
  let s := r.survey
  let resting (a : Name) : Nat := (s.theorems.filter (·.2.contains a)).size
  let bare := (s.theorems.filter (·.2.isEmpty)).size
  let told := s.told
  let unfinished := (s.findings.filter fun f => f.rests.unfinished && !f.generated).size
  let own := (s.findings.filter fun f => (f.isAxiom || !f.rests.own.isEmpty) && !f.generated).size
  let compiled := (s.findings.filter fun f => !f.rests.compiled.isEmpty && !f.generated).size
  let what := r.title.getD (", ".intercalate (r.roots.toList.map toString))
  let mut out := #[s!"THUS Lean audit of {what}, by Lean {Lean.versionString}"]
  out := out.push s!"  {count r.modules.size "module" "modules"}, {count s.declarations "declaration" "declarations"} with the ones Lean writes itself"
  out := out.push s!"  {count s.theorems.size "theorem" "theorems"}"
  out := out.push s!"    resting on no axiom at all: {bare}"
  out := out.push s!"    resting on propext: {resting ``propext}, on Quot.sound: {resting ``Quot.sound}, on Classical.choice: {resting ``Classical.choice}"
  out := out.push s!"  not proven (sorry): {unfinished}"
  out := out.push s!"  resting on an axiom that is not one of Lean's three: {own}"
  out := out.push s!"  accepted because compiled code gave the answer: {compiled}"
  if list then
    out := out.push ""
    for (name, axioms) in s.theorems do
      out := out.push s!"  {plain name}: {axiomsText axioms}"
    out := out.push ""
  for f in told do
    let home := match r.home[f.name]? with
      | some m => s!"{m}: "
      | none => ""
    for line in f.words do
      out := out.push s!"  NO  {home}{line}"
  if r.empty then
    out := out.push "nothing to audit: what was named holds no declaration"
  else if r.ok then
    out := out.push "ok: every proof is finished and rests on nothing but Lean's own three axioms"
  else
    out := out.push s!"NOT ok: {count told.size "declaration rests" "declarations rest"} on more than Lean's own three axioms"
  return out

/-- The report for a program to read. -/
def Report.json (r : Report) : Json :=
  let s := r.survey
  let names (xs : Array Name) : Json := Json.arr (xs.map fun n => Json.str n.toString)
  Json.mkObj [
    ("audit", (1 : Nat)),
    ("lean", Lean.versionString),
    ("roots", names r.roots),
    ("title", match r.title with
      | some t => Json.str t
      | none => Json.null),
    ("modules", names r.modules),
    ("declarations", s.declarations),
    ("theorems", Json.mkObj (s.theorems.toList.map fun (n, axioms) => ((plain n).toString, names axioms))),
    ("findings", Json.arr (s.findings.map fun f => Json.mkObj [
      ("name", (plain f.name).toString),
      ("module", match r.home[f.name]? with
        | some m => Json.str m.toString
        | none => Json.null),
      ("axiom", f.isAxiom),
      ("sorry", f.rests.unfinished),
      ("own", names f.rests.own),
      ("compiled", names f.rests.compiled),
      ("generated", f.generated)])),
    ("ok", r.ok && !r.empty)]

def usage : String := "usage: thus audit [--list] [--json] <library> [<library> ...]

  thus audit Thus              what the theorems of the library Thus rest on
  thus audit --list Thus       the same, with every theorem and its axioms
  thus audit --json Thus       the same, for a program to read

A library is found the way an import is: it has to be built, and on Lean's search path.
Run from the folder of a Lake package, thus audit looks in that package too.

Exit code 0: every proof is finished and rests on nothing but Lean's own three axioms.
Exit code 1: something rests on more. Exit code 2: the library could not be read."

/-- `thus audit`. -/
def main (args : List String) : IO UInt32 := do
  let titled := "--title="
  let title := (args.find? (·.startsWith titled)).map fun a => toString (a.drop titled.length)
  let flags := args.filter fun a => a.startsWith "-" && !a.startsWith titled
  let roots := args.filter (!·.startsWith "-")
  if flags.contains "--help" || flags.contains "-h" then
    IO.println usage
    return 0
  if let some bad := flags.find? (!["--list", "--json"].contains ·) then
    IO.eprintln s!"thus audit: unknown option {bad}\n{usage}"
    return 2
  if roots.isEmpty then
    IO.eprintln usage
    return 2
  try
    let report := { (← run (roots.toArray.map String.toName)) with title }
    if flags.contains "--json" then
      IO.println report.json.compress
    else
      for line in report.lines (flags.contains "--list") do IO.println line
    return if report.empty then 2 else if report.ok then 0 else 1
  catch e =>
    IO.eprintln s!"thus audit: {e}"
    IO.eprintln "A library is found the way an import is: it has to be built, and on Lean's search path. Run from the folder of a Lake package, thus audit looks in that package too."
    return 2

end ThusLean.Audit
