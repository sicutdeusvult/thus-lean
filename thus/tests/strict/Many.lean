import ThusLean.Strict
set_option autoImplicit false

namespace Many

inductive Tree (α : Type) where
  | leaf : Tree α
  | node : Tree α → α → Tree α → Tree α
  deriving Repr, Inhabited

mutual
  inductive Even : Nat → Prop where
    | zero : Even 0
    | succ {n : Nat} : Odd n → Even (n + 1)
  inductive Odd : Nat → Prop where
    | succ {n : Nat} : Even n → Odd (n + 1)
end

def Tree.size {α : Type} : Tree α → Nat
  | .leaf => 0
  | .node l _ r => l.size + 1 + r.size

theorem Tree.size_leaf {α : Type} : (Tree.leaf : Tree α).size = 0 := rfl

mutual
  def isEven : Nat → Bool
    | 0 => true
    | n + 1 => isOdd n
  def isOdd : Nat → Bool
    | 0 => false
    | n + 1 => isEven n
end

def gcd' (a b : Nat) : Nat :=
  if h : b = 0 then a else gcd' b (a % b)
termination_by b
decreasing_by exact Nat.mod_lt _ (Nat.pos_of_ne_zero h)

theorem gcd'_zero (a : Nat) : gcd' a 0 = a := by
  unfold gcd'; simp

partial def collatz (n : Nat) (steps : Nat := 0) : Nat :=
  if n ≤ 1 then steps else if n % 2 == 0 then collatz (n / 2) (steps + 1) else collatz (3 * n + 1) (steps + 1)

unsafe def cheat (n : Nat) : Nat := cheat (n + 1)

opaque hiddenValue : Nat

class Shape (α : Type) where
  area : α → Nat

structure Rect where
  w : Nat
  h : Nat
  deriving DecidableEq, BEq, Hashable, Ord

instance : Shape Rect := ⟨fun r => r.w * r.h⟩

structure Bounded (n : Nat) : Prop where
  low : 0 ≤ n
  high : n ≤ n + 1

theorem bounded (n : Nat) : Bounded n := ⟨Nat.zero_le n, Nat.le_succ n⟩

theorem em_example (p : Prop) : p ∨ ¬p := Classical.em p

theorem by_omega (a b : Nat) (h : a < b) : a + 1 ≤ b := by omega

theorem by_decide : 2 ^ 10 = 1024 := by decide

theorem by_simp (xs : List Nat) : (xs ++ []).length = xs.length := by simp

theorem by_grind (a b c : Nat) (h₁ : a ≤ b) (h₂ : b ≤ c) : a ≤ c := by grind

theorem by_cases_split (n : Nat) : n = 0 ∨ n > 0 := by
  cases n with
  | zero => exact Or.inl rfl
  | succ k => exact Or.inr (Nat.succ_pos k)

notation "‖" r "‖" => Shape.area r

macro "trivial_fact" : term => `(rfl)

theorem with_macro : ‖(⟨2, 3⟩ : Rect)‖ = 6 := trivial_fact

syntax "my_tac" : tactic
macro_rules | `(tactic| my_tac) => `(tactic| rfl)

theorem with_tactic : 1 + 1 = 2 := by my_tac

abbrev Id' := Nat

private def secret : Nat := 7

private theorem secret_is : secret = 7 := rfl

instance : Inhabited Rect := ⟨⟨0, 0⟩⟩

def useWhere (n : Nat) : Nat := helper n + 1
where helper (m : Nat) : Nat := m * 2

theorem useWhere_eq (n : Nat) : useWhere n = n * 2 + 1 := rfl

def matchy : Nat → Nat → Nat
  | 0, m => m
  | n + 1, 0 => n
  | n + 1, m + 1 => matchy n m

theorem matchy_zero (m : Nat) : matchy 0 m = m := by simp [matchy]

example : False := sorry

end Many
