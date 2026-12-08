# thus/

Everything THUS adds to Lean. Nothing outside this folder is Lean's and changed: see [the front page](../README.md).

| Path | What it is |
| --- | --- |
| `Thus.lean`, `Thus/` | THUS's theorems. `Thus.sha256` has their hashes, and a THUS site that names a release of this Lean ships the same files, byte for byte |
| `Main.lean` | THUS's kernel program, `thus-kernel`: is a launch stated well, and what goes on chain for it |
| `ThusLean/Rests.lean` | Which axioms a declaration rests on, and what is wrong when they are not Lean's own three |
| `ThusLean/Strict.lean` | Strict mode: a file that imports it refuses unfinished proofs |
| `ThusLean/Audit.lean` | The audit behind `thus audit` and `thus check` |
| `bin/thus` | The `thus` tool, a shell script that runs the Lean it sits beside |
| `share/audit.lean` | The three lines `lean --run` runs for an audit |
| `script/identity.sh` | Compares this repository with the official Lean, file by file |
| `script/bundle.sh` | Puts all of the above into a built Lean |
| `tests/` | What a bundled Lean has to pass before it is released |

## Working on it

This folder is an ordinary Lake package, and Lean 4.36.0 builds it:

```
cd thus
lake build
lake env lean --run share/audit.lean Thus
```

To try the whole thing without building Lean, unpack the official Lean 4.36.0 release and put THUS into it:

```
thus/script/bundle.sh lean-4.36.0-linux
thus/tests/run.sh lean-4.36.0-linux 4.36.0
lean-4.36.0-linux/bin/thus version
```

That is what runs on every push. A Lean bundled this way says in `thus identity` that it carries no identity record.

## How the audit decides

For every declaration, `ThusLean/Rests.lean` follows what its statement and its proof use, and what those use, down to
the axioms, in the declarations the kernel accepted. It is the question `#print axioms` asks, answered for a whole
library at once and from the declarations themselves: the audit reads a compiled library without running any of its code.
The tests hold it to Lean's own answer for THUS's theorems.

Three things make a declaration fail: `sorry`, an axiom that is not `propext`, `Classical.choice` or `Quot.sound`, and
an axiom Lean wrote because compiled code gave the answer, as `native_decide` does. Every declaration is looked at, the
ones Lean writes itself too. What Lean wrote is only told apart to count the theorems a person wrote, and to name a
problem by the name that person knows.

## Native CLI extensions (development)

- `thus doctor` checks source hashes, kernel version agreement and the installed library audit. Local records are not authenticated provenance.
- `thus digest <file>` prints SHA-256 of exact file bytes.
- `thus verify <certificate.lean> <sha256>` checks the digest and compiles and audits the copied certificate. Only use trusted Lean source: elaboration can execute code, and a clean directory is not a security sandbox. A digest is not evidence that the expected digest is authentic or that a certificate matches deployed code.
- `thus explain Thus.thus_onchain` prints a built-in declaration's type and axiom dependencies.
- `thus attest <archive> [bundle]` uses GitHub CLI to check the release provenance for the installed THUS version, pinned to this repository, workflow, tag and GitHub-hosted runners. For initial installation, verify the original archive using the release notes before running its executables.

The existing check script runs mock CLI regressions and real bundled Lean tests for doctor, digest, verify and explain. Verification of a real signed release archive remains a separate release acceptance check. No upstream Lean source or theorem source is modified by these CLI extensions.
