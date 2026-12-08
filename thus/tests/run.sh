#!/usr/bin/env bash
# THUS Lean: what a bundled toolchain has to pass before it is released.
#
#   thus/tests/run.sh <toolchain directory> [<the version it should call itself>]
#
# It uses that toolchain and nothing else, from an empty directory: no project, no search path. Every line it prints is one
# thing that was checked; it stops at the first that does not hold. The release build keeps what it printed: thus identity.
set -euo pipefail

[ $# -ge 1 ] || { echo "usage: run.sh <toolchain directory> [<version>]" >&2; exit 2; }
toolchain=$(cd "$1" && pwd)
want=${2:-}
tests=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

export PATH="$toolchain/bin:$PATH"
unset LEAN_PATH LEAN_SRC_PATH LEAN_SYSROOT LEAN_AR LEAN_CC LAKE LAKE_HOME ELAN_TOOLCHAIN

work=$(mktemp -d "${TMPDIR:-/tmp}/thus-tests.XXXXXX")
trap 'rm -rf "$work"' EXIT
cp -R "$tests/strict" "$work/strict"
cd "$work"

passed=0
out=
code=0
ok() { passed=$((passed + 1)); printf 'ok   %s\n' "$1"; }
die() {
  printf 'FAIL %s\n' "$1" >&2
  shift
  [ $# -eq 0 ] || printf '%s\n' "$@" >&2
  exit 1
}
# run a command and keep what it printed and how it ended
run() {
  set +e
  out=$("$@" 2>&1)
  code=$?
  set -e
}
ends() { [ "$code" -eq "$1" ] || die "$2" "it ended with exit code $code, and $1 was expected" "$out"; }
says() { case $out in *"$1"*) ;; *) die "$2" "it did not say: $1" "$out" ;; esac; }
errors() { printf '%s\n' "$out" | grep ': error: ' || true; }

# --- which Lean this is

run lean --version
ends 0 "lean runs"
[ -z "$want" ] || says "(version $want," "Lean calls itself $want"
run thus version
ends 0 "thus version"
[ -z "$want" ] || says "THUS Lean $want" "thus version names $want"
ok "this is $(lean --version)"

# --- the theorems are built in

printf 'import Thus\n#print axioms Thus.thus\n#print axioms Thus.thus_onchain\n' > Anywhere.lean
run lean Anywhere.lean
ends 0 "import Thus, in a file on its own"
says "'Thus.thus' depends on axioms: [propext, Classical.choice, Quot.sound]" "Lean's own answer for Thus.thus"
says "'Thus.thus_onchain' depends on axioms: [propext, Classical.choice, Quot.sound]" "Lean's own answer for Thus.thus_onchain"
ok "import Thus works in a file on its own, with no project, and Lean says thus and thus_onchain rest on its three axioms"

(cd "$toolchain/src/lean" && grep -v ' Main.lean$' "$toolchain/share/thus/Thus.sha256" | sha256sum --quiet -c -) \
  || die "the theorem sources in this Lean are not the ones the record names"
ok "the theorem sources in this Lean are the ones thus/Thus.sha256 names"

# shellcheck source=/dev/null
. "$tests/expected.env"
run thus audit Thus
ends 0 "thus audit Thus"
says "  $THEOREMS theorems" "the audit counts $THEOREMS theorems"
says "resting on no axiom at all: $NO_AXIOM" "theorems on no axiom"
says "resting on propext: $PROPEXT, on Quot.sound: $QUOT_SOUND, on Classical.choice: $CHOICE" "theorems on each axiom"
says "not proven (sorry): 0" "no sorry"
says "ok: every proof is finished and rests on nothing but Lean's own three axioms" "the audit's verdict"
stated=$(cat "$toolchain/src/lean/Thus.lean" "$toolchain"/src/lean/Thus/*.lean | grep -cE '^(@\[[^]]*\] *)?(private +|protected +)?theorem ')
[ "$stated" -eq "$THEOREMS" ] || die "the sources state $stated theorems and the audit counts $THEOREMS"
ok "thus audit Thus: $THEOREMS theorems, the number the sources state; none unfinished, none on an axiom beyond Lean's three"

run thus audit --json Thus
ends 0 "thus audit --json Thus"
printf '%s' "$out" | THEOREMS=$THEOREMS python3 -c '
import json, os, sys
d = json.load(sys.stdin)
assert d["ok"] is True and d["findings"] == [], d["findings"]
assert len(d["theorems"]) == int(os.environ["THEOREMS"]), len(d["theorems"])
allowed = {"propext", "Classical.choice", "Quot.sound"}
assert all(set(a) <= allowed for a in d["theorems"].values())
assert sorted(d["theorems"]["Thus.thus"]) == sorted(allowed)
' || die "thus audit --json Thus does not say what the text says"
run thus theorems
ends 0 "thus theorems"
says "Thus.thus: Classical.choice, Quot.sound, propext" "the list names thus"
ok "thus theorems and thus audit --json agree with it, theorem by theorem"

# --- strict mode

cd "$work/strict"
for file in Fine Many Off; do
  run lean "$file.lean"
  ends 0 "strict mode and $file.lean"
  [ -z "$(errors)" ] || die "strict mode and $file.lean" "$out"
done
ok "strict mode accepts finished work: theorems, structures, recursion, instances, partial and unsafe definitions"
for file in Sorry Axiom Native; do
  run lean "$file.lean"
  ends 1 "strict mode and $file.lean"
  [ "$(errors)" = "$(cat "$tests/strict/$file.expected")" ] || die "strict mode and $file.lean: not the errors that were expected" "$out"
done
ok "strict mode refuses sorry, an axiom of one's own, and native_decide, each at its declaration"
run lean -o Lemmas.olean Lemmas.lean
ends 0 "Lean alone accepts Lemmas.lean"
run env LEAN_PATH=. lean Through.lean
ends 1 "strict mode and Through.lean"
[ "$(errors)" = "$(cat "$tests/strict/Through.expected")" ] || die "strict mode and Through.lean: not the errors that were expected" "$out"
ok "strict mode refuses a theorem that rests on an unfinished lemma of another file, and names the lemma"

# --- the audit, on work that is not finished

run env LEAN_PATH=. thus audit Lemmas
ends 1 "thus audit of a library with unfinished work"
says "NOT ok: 3 declarations rest on more than Lean's own three axioms" "the audit's verdict"
says "\`Lemmas.unfinished\` is not proven: it uses \`sorry\`." "the audit names the sorry"
says "\`Lemmas.taken\` is stated as an axiom" "the audit names the axiom"
says "\`Lemmas.quick\` was accepted because compiled code gave the answer" "the audit names the native_decide"
run thus audit NoSuchLibrary
ends 2 "thus audit of a library that is not there"
ok "thus audit finds the sorry, the axiom and the native_decide in a library Lean alone accepted, and says no"

# --- a launch's certificate, checked with one command

cd "$work"
run thus kernel check < "$tests/launch.txt"
ends 0 "thus kernel check"
printf '%s' "$out" | python3 -c '
import json, sys
d = json.load(sys.stdin)
assert d["ok"] is True, d["problems"]
open("Certificate.lean", "w").write(d["certificate"])
' || die "the kernel program gave no certificate for the sample launch" "$out"
run thus check Certificate.lean
ends 0 "thus check Certificate.lean"
says "4 theorems" "the certificate's theorems"
says "ok: every proof is finished and rests on nothing but Lean's own three axioms" "the certificate's verdict"
run thus check strict/Unfinished.lean
ends 1 "thus check of an unfinished file"
says "\`unfinished\` is not proven: it uses \`sorry\`." "thus check names the sorry"
run thus check strict/Broken.lean
ends 1 "thus check of a file Lean does not accept"
says "NOT ok: Lean did not accept strict/Broken.lean" "thus check says so"
run thus check no-such-file.lean
ends 2 "thus check of a file that is not there"
ok "thus check accepts the certificate the kernel program writes for a launch, and refuses an unfinished file"

# --- native CLI extensions (mock dispatch and real bundled Lean)
run bash "$tests/cli-extensions.sh"
ends 0 "CLI extension shell regressions"
says "8 shell regression scenarios passed" "mock CLI scenarios"
ok "native CLI shell regression scenarios (mock Lean and gh)"
run thus doctor
ends 0 "thus doctor on the bundled toolchain"
says "installed library source hashes match" "doctor checks sources"
says "ok: every proof is finished" "doctor audits the library"
ok "thus doctor checks source hashes, kernel version and native audit"
expected=$(sha256sum < Certificate.lean | cut -d ' ' -f1)
run thus digest Certificate.lean
ends 0 "thus digest"
[ "$out" = "$expected" ] || die "thus digest differs from sha256sum"
run thus verify Certificate.lean "$expected"
ends 0 "thus verify of genuine certificate"
says "certificate SHA-256 matches" "certificate digest"
says "4 theorems" "native certificate audit"
run thus verify Certificate.lean "$(printf '%064d' 0)"
ends 1 "thus verify rejects mismatched digest"
unfinished=$(sha256sum < strict/Unfinished.lean | cut -d ' ' -f1)
run thus verify strict/Unfinished.lean "$unfinished"
ends 1 "thus verify rejects unfinished proof even with matching digest"
ok "thus digest and verify check exact bytes and native proofs"
run thus explain Thus.thus
ends 0 "thus explain built-in theorem"
says "Thus.thus" "theorem name"
says "depends on axioms" "theorem axiom dependencies"
ok "thus explain prints a real theorem and its axioms"

# --- a library of one's own, from the folder of its package

mkdir -p "$work/mine/Mine"
cd "$work/mine"
printf 'name = "mine"\ndefaultTargets = ["Mine"]\n\n[[lean_lib]]\nname = "Mine"\n' > lakefile.toml
printf 'import Mine.Sums\n' > Mine.lean
printf 'import Thus\n\ntheorem Mine.two_shares (f : Nat → Nat) : Thus.sumTo f 2 = f 0 + f 1 := by\n  simp [Thus.sumTo]\n' > Mine/Sums.lean
printf 'import Mine\n\ntheorem uses_mine : Thus.sumTo id 2 = 1 := by\n  rw [Mine.two_shares]; rfl\n' > Uses.lean
run lake build
ends 0 "lake build of a package that imports Thus"
run thus audit Mine
ends 0 "thus audit of a package's own library, from its folder"
says "  1 theorem" "the package's theorem"
says "ok: every proof is finished" "the package's verdict"
run thus check Uses.lean
ends 0 "thus check of a file that imports the package's library"
says "ok: every proof is finished" "the file's verdict"
cd "$work"
ok "a Lake package can import Thus, and from its folder thus audit and thus check find its own library"

run thus kernel version
ends 0 "thus kernel version"
[ -z "$want" ] || says "\"lean\":\"$want\"" "the kernel program was built by $want"
ok "the kernel program runs: $out"

# --- the library, checked again from the compiled files

[ -x "$toolchain/bin/leanchecker" ] || die "this Lean has no leanchecker"
run leanchecker Thus
ends 0 "leanchecker Thus"
ok "leanchecker, Lean's own tool for it, replayed the compiled library Thus through the kernel"

if [ -x "$toolchain/bin/leanexport" ] && [ -x "$toolchain/bin/nanoda_bin" ]; then
  permit='"permitted_axioms": ["propext", "Classical.choice", "Quot.sound"], "unpermitted_axiom_hard_error": false, "nat_extension": true, "string_extension": true, "print_success_message": true'
  leanexport Thus > thus.ndjson
  printf '{"export_file_path": "thus.ndjson", %s}\n' "$permit" > nanoda.json
  run nanoda_bin nanoda.json
  ends 0 "nanoda on Thus"
  says "with no typechecker errors" "nanoda's verdict"
  checked=$(printf '%s\n' "$out" | sed -n 's/^Checked \([0-9]*\) declarations.*/\1/p')
  # and it does say no: the same question about the library with the sorry and the axiom
  LEAN_PATH=strict leanexport Lemmas > lemmas.ndjson
  printf '{"export_file_path": "lemmas.ndjson", %s}\n' "$permit" > nanoda-no.json
  run nanoda_bin nanoda-no.json
  [ "$code" -ne 0 ] || die "nanoda accepted a library that rests on sorry and on an axiom of its own" "$out"
  ok "nanoda, a checker written apart from Lean, accepts Thus and all it rests on ($checked declarations) with Lean's three axioms and no other, and refuses the library with the sorry"
else
  printf 'note this Lean has no leanexport or no nanoda_bin: the check by a second checker was not run\n'
fi

run thus identity
ends 0 "thus identity"
says "THUS Lean" "the identity record"
ok "thus identity prints the record"

printf 'all %s checks passed\n' "$passed"
