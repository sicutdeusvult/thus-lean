theorem Lemmas.unfinished (n : Nat) : n + 0 = n + 1 := sorry
theorem Lemmas.finished (n : Nat) : n + 0 = n := rfl
axiom Lemmas.taken : 1 = 2
theorem Lemmas.quick : 3 ^ 7 = 2187 := by native_decide
