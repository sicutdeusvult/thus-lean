/-
THUS Lean: what THUS adds to Lean, beside the theorems in `Thus`.

  ThusLean.Rests    which axioms a declaration rests on, and what is wrong when they are not Lean's own three
  ThusLean.Strict   strict mode: a file that imports it refuses unfinished proofs
  ThusLean.Audit    the audit behind `thus audit`: what every theorem of a compiled library rests on

Importing `ThusLean` brings the first and the last. Strict mode is its own import, because importing it is what turns it on.
-/
import ThusLean.Rests
import ThusLean.Audit
