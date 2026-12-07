/- `thus audit`: the program `lean --run` runs. All of it is in `ThusLean.Audit`. -/
import ThusLean.Audit

def main (args : List String) : IO UInt32 := ThusLean.Audit.main args
