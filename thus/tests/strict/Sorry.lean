import ThusLean.Strict

theorem two : 1 + 1 = 2 := rfl

theorem hope : 2 + 2 = 5 := sorry

theorem built_on_hope : 2 + 2 = 5 := hope

def answer : Nat := sorry

private theorem hidden : 3 = 4 := by sorry
