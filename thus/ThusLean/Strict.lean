/-
THUS Lean: strict mode. A file that imports this refuses unfinished proofs.

  import ThusLean.Strict

  theorem two : 1 + 1 = 2 := rfl                       -- fine
  theorem hope : 2 + 2 = 5 := sorry                    -- an error, where Lean alone only warns
  axiom trust_me : 2 + 2 = 5                           -- an error: nothing is taken for granted
  theorem fast : 2 ^ 10 = 1024 := by native_decide     -- an error: the kernel did not check it

When Lean reaches the end of the file, strict mode looks at every declaration the file made, the ones Lean wrote itself too,
and asks what each rests on (`ThusLean.Rests`). If that is anything but Lean's own three axioms, it is an error at that
declaration: the file does not compile, and a build that includes it fails. A theorem that uses an unfinished lemma from
another file is refused as well, because it rests on that lemma's `sorry`.

It is a mode, on for a whole file or off for it: `set_option thus.strict false` at the top level of a file turns it off for
that file, visibly, in the source. `thus audit` does not look at that option. It reads the compiled library, so what a file
switched off still shows there.
-/
import ThusLean.Rests
open Lean Elab Command

register_option thus.strict : Bool := {
  defValue := true
  descr := "THUS Lean strict mode: refuse `sorry`, axioms that are not Lean's own three, and proofs accepted by compiled code"
}

namespace ThusLean

/-- Where a declaration is in the file: its name where it is declared, or failing that the nearest thing it is named in. -/
partial def whereIs (c : Name) : CommandElabM (Option DeclarationRange) := do
  match (← findDeclarationRanges? c) with
  | some r => return some r.selectionRange
  | none =>
    match c with
    | .str p _ => if p.isAnonymous then return none else whereIs p
    | .num p _ => if p.isAnonymous then return none else whereIs p
    | .anonymous => return none

/-- At the end of a file: an error for every declaration of the file that rests on more than Lean's three axioms. -/
def strictLinter : ModuleLinter where
  run _ := do
    unless thus.strict.get (← getOptions) do return
    let env := (← getEnv).toKernelEnv
    let names := env.constants.foldStage2 (fun acc c _ => acc.push c) #[]
    let map ← getFileMap
    let mut placed : Array (Position × Option Syntax × Finding) := #[]
    for f in (survey env names).told do
      match (← whereIs f.name) with
      | some r => placed := placed.push (r.pos, some (Syntax.ofRange ⟨map.ofPosition r.pos, map.ofPosition r.endPos⟩), f)
      | none => placed := placed.push (⟨0, 0⟩, none, f)
    -- in the order of the file
    for (_, ref?, f) in placed.qsort (fun a b => a.1.line < b.1.line || (a.1.line == b.1.line && a.1.column < b.1.column)) do
      for line in f.words do
        match ref? with
        | some ref => logErrorAt ref m!"strict mode: {line}"
        | none => logError m!"strict mode: {line}"

initialize addModuleLinter strictLinter

end ThusLean
