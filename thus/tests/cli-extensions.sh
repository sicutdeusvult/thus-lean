#!/usr/bin/env bash
# Shell-level regression tests. Mock executables only; real Lean tests remain mandatory.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/tool/bin" "$work/tool/src/lean" "$work/tool/share/thus" "$work/mock"
cp "$here/bin/thus" "$work/tool/bin/thus"
chmod +x "$work/tool/bin/thus"
cat >"$work/tool/bin/lean" <<'MOCK'
#!/bin/sh
case "$1" in
 --version) echo 'Lean (version 4.36.0-thus.2, x86_64-unknown-linux-gnu, commit sample, Release)' ;;
 -o) [ -z "${LEAN_PATH:-}" ] || exit 9; touch "$2"; echo compiled >>"$MOCK_LOG" ;;
 --run) echo 'ok: mock audit' ;;
 Explain.lean) cat "$1" ;;
 *) exit 9 ;;
esac
MOCK
cat >"$work/tool/bin/thus-kernel" <<'MOCK'
#!/bin/sh
printf '%s\n' '{"name":"thus-kernel","version":"0.2.0","lean":"4.36.0-thus.2"}'
MOCK
cat >"$work/mock/gh" <<'MOCK'
#!/bin/sh
printf '%s\n' "$@"
MOCK
chmod +x "$work/tool/bin/lean" "$work/tool/bin/thus-kernel" "$work/mock/gh"
export PATH="$work/mock:$PATH" MOCK_LOG="$work/mock-log"
touch "$work/tool/share/thus/audit.lean" "$work/tool/share/thus/IDENTITY.txt" "$work/tool/share/thus/CHECKS.txt"
printf 'def x := 1\n' >"$work/tool/src/lean/Thus.lean"
(cd "$work/tool/src/lean" && sha256sum Thus.lean) >"$work/tool/share/thus/Thus.sha256"
printf 'theorem trivialTrue : True := trivial\n' >"$work/cert.lean"
t="$work/tool/bin/thus"
expected=$(sha256sum <"$work/cert.lean" | cut -d ' ' -f1)
[ "$("$t" digest "$work/cert.lean")" = "$expected" ]
"$t" verify "$work/cert.lean" "$expected" | grep -q 'mock audit'
[ "$(wc -l <"$MOCK_LOG")" -eq 1 ]
if "$t" verify "$work/cert.lean" "$(printf '%064d' 0)" >/dev/null 2>&1; then exit 1; fi
[ "$(wc -l <"$MOCK_LOG")" -eq 1 ]
"$t" explain Thus.thus | grep -q '#print axioms Thus.thus'
if "$t" explain $'Thus.thus\n#eval 1' >/dev/null 2>&1; then exit 1; fi
doctor_out=$("$t" doctor)
printf '%s\n' "$doctor_out" | grep -q 'installed library source hashes match'
printf 'changed\n' >>"$work/tool/src/lean/Thus.lean"
if "$t" doctor >/dev/null 2>&1; then exit 1; fi
touch "$work/archive.tar.zst" "$work/bundle.json"
args=$("$t" attest "$work/archive.tar.zst" "$work/bundle.json")
printf '%s\n' "$args" | grep -qx 'refs/tags/v4.36.0-thus.2'
printf '%s\n' "$args" | grep -qx -- '--deny-self-hosted-runners'
printf '%s\n' "$args" | grep -qx -- '--bundle'
printf '8 shell regression scenarios passed (mock Lean and gh).\n'
