import ThusLean.Strict
import Thus

theorem two : 1 + 1 = 2 := rfl

theorem comm (a b : Nat) : a + b = b + a := Nat.add_comm a b

structure Pair where
  left : Nat
  right : Nat
  deriving DecidableEq, Repr

def Pair.sum (p : Pair) : Nat := p.left + p.right

theorem Pair.sum_comm (p : Pair) : p.sum = p.right + p.left := by
  simp [Pair.sum, Nat.add_comm]

example : 2 + 2 = 5 := sorry

theorem uses_thus (l : Thus.Launch) (h : l.Valid) : Thus.Promises l := Thus.thus l h
