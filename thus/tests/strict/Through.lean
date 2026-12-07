import ThusLean.Strict
import Lemmas

theorem good (n : Nat) : n + 0 = n := Lemmas.finished n

theorem bad (n : Nat) : n + 0 = n + 1 := Lemmas.unfinished n

theorem worse : 1 = 2 := Lemmas.taken

theorem quick_too : 3 ^ 7 = 2187 := Lemmas.quick

theorem all_of_it : (1 = 2) ∧ 3 ^ 7 = 2187 ∧ (0 + 0 = 0 + 1) := ⟨Lemmas.taken, Lemmas.quick, Lemmas.unfinished 0⟩
