#!/usr/bin/env bash
# THUS Lean: put THUS's additions into a built Lean.
#
#   thus/script/bundle.sh <toolchain directory> [<identity record>]
#
# The toolchain directory is a Lean as its release unpacks: bin/lean, lib/lean, src/lean. This script
#   1. builds THUS's libraries and its kernel program with that very Lean, in a directory of its own,
#   2. copies the compiled libraries and their sources to where `import` finds them without a project,
#   3. adds the `thus` tool and the kernel program to bin/, and the identity record to share/thus/.
# It changes no file that Lean put there. Run it again on the same directory and it gives the same result.
#
# With no identity record it writes one that says so: such a bundle is for trying things out, not for release.
set -euo pipefail

fail() { echo "bundle: $*" >&2; exit 1; }

[ $# -ge 1 ] || { echo "usage: bundle.sh <toolchain directory> [<identity record>]" >&2; exit 2; }
[ -d "$1" ] || fail "no such directory: $1"
toolchain=$(cd "$1" && pwd)
identity=${2:-}
[ -z "$identity" ] || [ -f "$identity" ] || fail "no such file: $identity"
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)

for tool in lean lake leanc; do
  [ -x "$toolchain/bin/$tool" ] || fail "$toolchain is not a Lean toolchain: bin/$tool is missing"
done
[ -d "$toolchain/lib/lean" ] && [ -d "$toolchain/src/lean" ] || fail "$toolchain is not a Lean toolchain: lib/lean or src/lean is missing"

# this Lean and nothing else: no project's search path, no other toolchain
export PATH="$toolchain/bin:$PATH"
unset LEAN_PATH LEAN_SRC_PATH LEAN_SYSROOT LEAN_AR LEAN_CC LAKE LAKE_HOME ELAN_TOOLCHAIN

work=$(mktemp -d "${TMPDIR:-/tmp}/thus-bundle.XXXXXX")
trap 'rm -rf "$work"' EXIT

echo "bundle: building THUS's libraries with $(lean --version)"
(cd "$here" && tar -cf - lakefile.toml Thus.lean Thus ThusLean.lean ThusLean Main.lean) | tar -xf - -C "$work"
(cd "$work" && lake build Thus ThusLean thus-kernel)

# the compiled libraries, and nothing of the build's own bookkeeping
lib=$toolchain/lib/lean
(cd "$work/.lake/build/lib/lean" \
  && find . -type f \( -name '*.olean' -o -name '*.olean.*' -o -name '*.ilean' -o -name '*.ir' -o -name '*.ir.*' \) \
       ! -name '*.hash' ! -name '*.trace' -print0 \
  | tar --null -cf - -T -) | tar -xf - -C "$lib"
[ -f "$lib/Thus.olean" ] && [ -f "$lib/ThusLean/Strict.olean" ] && [ -f "$lib/ThusLean/Audit.olean" ] \
  || fail "the build did not make the libraries"

# their sources, so that an editor can show a theorem where it is stated
(cd "$here" && tar -cf - Thus.lean Thus ThusLean.lean ThusLean) | tar -xf - -C "$toolchain/src/lean"

install -m 755 "$work/.lake/build/bin/thus-kernel" "$toolchain/bin/thus-kernel"
install -m 755 "$here/bin/thus" "$toolchain/bin/thus"
mkdir -p "$toolchain/share/thus"
install -m 644 "$here/share/audit.lean" "$toolchain/share/thus/audit.lean"
install -m 644 "$here/Thus.sha256" "$toolchain/share/thus/Thus.sha256"
if [ -n "$identity" ]; then
  install -m 644 "$identity" "$toolchain/share/thus/IDENTITY.txt"
else
  cat > "$toolchain/share/thus/IDENTITY.txt" <<EOF
THUS Lean: no identity record

This is a Lean that someone unpacked, with THUS's additions copied into it by thus/script/bundle.sh on $(date -u +%Y-%m-%d).
It was not built from the THUS Lean repository by its release build, so nothing here compares its source with the official one.
It is: $(lean --version)
EOF
fi

echo "bundle: THUS's additions are in $toolchain"
