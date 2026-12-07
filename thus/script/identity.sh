#!/usr/bin/env bash
# THUS Lean: is the Lean in this repository the official one?
#
#   thus/script/identity.sh [--out FILE]
#
# It fetches the tag of the official release from Lean's own repository, and compares the commit it is run on with it,
# file by file. The comparison is git's: two trees with the same hash hold the same files with the same contents.
#
# It passes only if
#   1. the official tag is the commit this script names, and
#   2. every file that differs is one of THUS's own: under thus/ or .github/, or one of the two READMEs.
# So Lean's own source, the proof checker in src/kernel with it, the compiler it is built with in stage0, and the build
# files are the official ones, or this fails and nothing is built.
#
# It writes the record of what it found to FILE (and to standard output). Every THUS Lean carries that record: thus identity.
set -euo pipefail

upstream_repo=leanprover/lean4
upstream_url=https://github.com/$upstream_repo.git
upstream_tag=v4.36.0
upstream_commit=611c117bfaf7b7ae1cfcf246ce6fba31e8f509e9
# what this branch may differ in: THUS's own folder, what GitHub is told to run, and the repository's front page
allowed='^(thus/|\.github/|README\.md$|README\.lean4\.md$)'

out=
while [ $# -gt 0 ]; do
  case $1 in
    --out) out=$2; shift 2 ;;
    *) echo "usage: identity.sh [--out FILE]" >&2; exit 2 ;;
  esac
done

fail() { echo "identity: $*" >&2; exit 1; }

cd "$(git rev-parse --show-toplevel)"
here=$(git rev-parse HEAD)

# the official tag, from Lean's own repository: commits and trees are enough to compare, so file contents are not fetched
git fetch --quiet --no-tags --depth=1 --filter=blob:none "$upstream_url" "refs/tags/$upstream_tag" 2>/dev/null \
  || git fetch --quiet --no-tags --depth=1 "$upstream_url" "refs/tags/$upstream_tag" \
  || fail "could not fetch $upstream_tag from $upstream_url"
official=$(git rev-parse "FETCH_HEAD^{commit}")
[ "$official" = "$upstream_commit" ] \
  || fail "$upstream_tag in $upstream_repo is commit $official, and this script expects $upstream_commit"

# every file that differs
changed=$(git diff --no-renames --name-status "$official" "$here")
foreign=$(printf '%s\n' "$changed" | awk -F'\t' 'NF { print $2 }' | grep -Ev "$allowed" || true)
if [ -n "$foreign" ]; then
  echo "identity: these files differ from Lean $upstream_tag and are not THUS's own:" >&2
  printf '%s\n' "$foreign" | sed 's/^/  /' >&2
  exit 1
fi

same() {
  local path=$1 a b
  a=$(git rev-parse "$official:$path")
  b=$(git rev-parse "$here:$path")
  [ "$a" = "$b" ] || fail "$path differs from Lean $upstream_tag: $b here, $a there"
  printf '%s' "$a"
}
kernel=$(same src/kernel)
source=$(same src)
stage0=$(same stage0)
for path in CMakeLists.txt CMakePresets.json flake.nix flake.lock script LICENSE LICENSES; do same "$path" > /dev/null; done
kernel_files=$(git ls-tree -r --name-only "$here" src/kernel | wc -l | tr -d ' ')

recipe=.github/workflows/build-template.yml
if [ "$(git rev-parse "$official:$recipe")" = "$(git rev-parse "$here:$recipe" 2>/dev/null || true)" ]; then
  recipe_line="The build recipe, $recipe, is Lean's own, unchanged."
else
  recipe_line="The build recipe, $recipe, is not Lean's own: it was changed here."
fi

count=$(printf '%s\n' "$changed" | awk 'NF' | wc -l | tr -d ' ')
where=${GITHUB_REPOSITORY:-a local copy}
ref=${GITHUB_REF_NAME:-$(git rev-parse --abbrev-ref HEAD)}
run=
if [ -n "${GITHUB_RUN_ID:-}" ]; then
  run="${GITHUB_SERVER_URL:-https://github.com}/$GITHUB_REPOSITORY/actions/runs/$GITHUB_RUN_ID"
fi

record() {
  cat <<EOF
THUS Lean: the record that this Lean is the official one

Official Lean   $upstream_repo, tag $upstream_tag, commit $upstream_commit
This Lean       $where, $ref, commit $here
Compared        $(date -u +%Y-%m-%dT%H:%M:%SZ), by thus/script/identity.sh${run:+
Run             $run}

The tag $upstream_tag was fetched from $upstream_url and is the commit above.
This commit differs from it in $count files, and every one of them is THUS's own: under thus/ or .github/,
or one of the two READMEs. Everything else is the same, file for file. Among it, by git tree hash
(the same hash means the same files with the same contents):

  src/kernel  $kernel  the proof checker, $kernel_files files
  src         $source  all of Lean's own source
  stage0      $stage0  the compiler Lean is built with

$recipe_line

What this record says: the source this Lean was built from is the official source. What it does not say: that the
program is the official program bit for bit. It is built from that source by GitHub's machines, and it differs from the
official program at least in its name, 4.36.0-thus.N, which the build is given through Lean's own option for that.

The files that differ:
$(printf '%s\n' "$changed" | awk -F'\t' 'NF { printf "  %s %s\n", $1, $2 }')
EOF
}

if [ -n "$out" ]; then
  record > "$out"
  cat "$out"
else
  record
fi
