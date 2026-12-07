import ThusLean.Strict

theorem fast : 2 ^ 10 = 1024 := by native_decide

theorem slow : 2 ^ 10 = 1024 := by decide
