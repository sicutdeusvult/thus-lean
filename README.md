# THUS Lean

Lean 4.36.0 with THUS's theorems built in. The proof checker is the official one, and every build shows it.

[THUS](https://solanathus.fun) is a launchpad on Solana where every rule of a coin is a theorem, proven in Lean before
anything launches. This repository is the Lean it is proven in: a fork of [Lean 4](https://github.com/leanprover/lean4) at
its release `v4.36.0` in which not one file of Lean's own source is changed. Everything THUS adds sits in one folder,
[`thus/`](thus), and is put into the finished Lean after it is built:

| What | What it gives you |
| --- | --- |
| `import Thus` | THUS's theorems in any file, with no project to set up: the 113 THUS lists by name and two helper lemmas, 115 in all |
| `import ThusLean.Strict` | Strict mode. The file does not compile while a proof in it is unfinished |
| `thus audit <library>` | What every theorem of a compiled library rests on, and a plain yes or no |
| `thus check <file.lean>` | The same for one file: a launch's certificate, or a proof of your own |
| `thus identity` | The record that this Lean was built from the official source, and what was checked on it |

Lean's own README is [README.lean4.md](README.lean4.md).

## Install

A release is named `v4.36.0-thus.N` and is on the [releases page](../../releases). With
[elan](https://lean-lang.org/install/manual), Lean's own installer:

```
elan toolchain install sicutdeusvult/thus-lean:v4.36.0-thus.2
elan run sicutdeusvult/thus-lean:v4.36.0-thus.2 thus version
```

In a project, put that name in the `lean-toolchain` file and Lake and your editor use it. Releases are built for
Linux on x86-64, which is also what WSL on Windows runs. There is no macOS or native Windows build yet.

## What you can do with it

A launch on THUS comes with a certificate: one Lean file that states the coin and proves every promise for it. With
THUS Lean anyone can check one, with one command and nothing else installed:

```
$ thus check Certificate.lean
'proven' depends on axioms: [propext, Classical.choice, Quot.sound]
'proven_onchain' depends on axioms: [propext, Classical.choice, Quot.sound]
THUS Lean audit of Certificate.lean, by Lean 4.36.0-thus.2
  1 module, 5 declarations with the ones Lean writes itself
  4 theorems
    resting on no axiom at all: 1
    resting on propext: 3, on Quot.sound: 3, on Classical.choice: 3
  not proven (sorry): 0
  resting on an axiom that is not one of Lean's three: 0
  accepted because compiled code gave the answer: 0
ok: every proof is finished and rests on nothing but Lean's own three axioms
```

The first two lines are Lean's own answer, asked for by the certificate. The rest is the audit.

Strict mode is for your own proofs. Lean alone accepts a file with `sorry` in it and prints a warning. A file that
imports `ThusLean.Strict` is refused:

```lean
import ThusLean.Strict

theorem hope : 2 + 2 = 5 := sorry
theorem built_on_hope : 2 + 2 = 5 := hope
axiom trust_me : 2 + 2 = 5
theorem fast : 2 ^ 10 = 1024 := by native_decide
```

```
error: strict mode: `hope` is not proven: it uses `sorry`.
error: strict mode: `built_on_hope` is not proven: it rests on `hope`, which is not finished.
error: strict mode: `trust_me` is stated as an axiom: it is taken for granted, not proven.
error: strict mode: `fast` was accepted because compiled code gave the answer, as `native_decide` does. The kernel did not check it.
```

A proof may rest on Lean's own three axioms, `propext`, `Classical.choice` and `Quot.sound`, and on nothing else.
`set_option thus.strict false` at the top of a file turns strict mode off for that file, in plain sight. The audit
does not look at that switch: it reads what was compiled.

`thus theorems` lists THUS's own theorems, each with the axioms it rests on. `thus audit --json` gives the same for
a program to read. Run from the folder of a Lake package, `thus audit` and `thus check` find that package's
libraries as well, once it is built.

## The same proof checker, and how every build shows it

A proof is only worth the program that checked it. Lean's checker, its kernel, is 35 files in `src/kernel`: C++ sources,
their headers and their build list. THUS Lean does not touch them, or any other file of Lean. That is not a promise, it is the first step of every build:
[`thus/script/identity.sh`](thus/script/identity.sh)

1. fetches the tag `v4.36.0` from Lean's own repository and requires it to be the commit
   `611c117bfaf7b7ae1cfcf246ce6fba31e8f509e9`,
2. compares this repository with it, file by file, and
3. stops the build if any file differs that is not THUS's own: under `thus/` or `.github/`, or one of the two READMEs.

Then Lean is built by Lean's own release recipe, [`build-template.yml`](.github/workflows/build-template.yml), unchanged. The
name `4.36.0-thus.N` goes in through the option Lean's own release candidates use for theirs. The record of the
comparison goes into the release, and into the Lean itself: `thus identity` prints it.

After the build, the finished Lean has to pass [`thus/tests/run.sh`](thus/tests/run.sh) before it is released:

- `import Thus` works in a file on its own, and Lean's own `#print axioms` says `thus` and `thus_onchain` rest on its three axioms.
- `thus audit Thus` finds 115 theorems, the number the sources state, none unfinished, none on any other axiom.
- Strict mode accepts finished work and refuses `sorry`, an axiom, `native_decide`, and a theorem that rests on an unfinished lemma of another file.
- `thus check` accepts the certificate THUS's kernel program writes for a launch, and refuses an unfinished file.
- `leanchecker`, Lean's own tool for it, replays the compiled theorems through the kernel again.
- [nanoda](https://github.com/ammkrn/nanoda_lib), a proof checker written in Rust apart from Lean and shipped with it, accepts the theorems and
  everything they rest on with Lean's three axioms permitted and no other, and refuses a library with a `sorry` in it.

What was checked, on which build, is in the release as `CHECKS.txt` and in the Lean: `thus identity` prints that too.

### A signed build record

From `v4.36.0-thus.2` on, GitHub signs a statement about every release: that the Lean in it, `IDENTITY.txt` and `CHECKS.txt`
are the very files that came out of that run of [`thus-lean.yml`](.github/workflows/thus-lean.yml), on GitHub's own
machines, at the commit the tag names. The key that signs is made for that one run and thrown away, and the statement
goes into [Sigstore](https://www.sigstore.dev/)'s public log. A statement that names this workflow at a tag can only come
from a run of the workflow as it is at that tag, which anyone can read. With GitHub's command line tool, next to the
file you downloaded:

```
gh attestation verify lean-4.36.0-thus.2-linux.tar.zst --repo sicutdeusvult/thus-lean \
  --signer-workflow sicutdeusvult/thus-lean/.github/workflows/thus-lean.yml \
  --source-ref refs/tags/v4.36.0-thus.2 --deny-self-hosted-runners
```

It answers only when the file you hold is the file that was built. The statement is in the release too, as
`ATTESTATION.sigstore.json`: with `--bundle ATTESTATION.sigstore.json` the check uses that copy. `v4.36.0-thus.1` was
released before this and has no such record: its files are named by the SHA-256 in its `SHA256SUMS.txt`.

## What `v4.36.0-thus.2` corrects

`v4.36.0-thus.1` said that at graduation the pool gets the raise, less the platform's stated part. THUS's own tests
against Meteora's program found that this is not all of it: of the pool's part the program keeps 20 of every 10,000 for
itself, rounded down, and the pool locks the rest.

[`Thus/Graduation.lean`](thus/Thus/Graduation.lean) now states both numbers, `meteoraPart` and `locked`, with three
theorems about them, and the promise `raise_fee_is_capped` in [`Thus/Launch.lean`](thus/Thus/Launch.lean) says what the
pool really locks. That makes 115 theorems. The 112 of `thus.1` are stated as they were, and a certificate written for
`thus.1` checks with `thus.2` as it is.

The 0.2% is Meteora's number and not THUS's. The theorems say what follows from it. That the program on chain keeps
exactly that much is tested, not proven.

## What this does not say

- The record says the source is the official source. It does not say the program is the official program bit for bit:
  it is built from that source on GitHub's machines, in a run anyone can read, and nobody has compared the two programs.
  The signed build record says which run made the file you hold. It does not compare that file with the official one.
- A theorem proves what it states. THUS's theorems are about THUS's own rules and numbers. The programs on Solana that a
  coin then lives in are Meteora's, and they are tested against, not proven. THUS's own documents say where that line is.
- Like every proof in Lean, these rest on Lean's kernel being right and on its three axioms.
- The theorems are built in for checking and for scripts. A program that is compiled to a binary and imports `Thus`
  still needs the library as a package of its own, as THUS's own kernel program has it.
- Inside, this Lean takes itself for an official release named `4.36.0-thus.N`, because that is the only way to name
  it without changing its source. Two things follow. Links to the reference manual in hovers and error messages lead to
  a page for that name, which does not exist: the manual of 4.36.0 is the right one, and setting
  `LEAN_MANUAL_ROOT=https://lean-lang.org/doc/reference/4.36.0/` in the environment makes the links lead there. And
  `lake new`, run outside elan, writes `leanprover/lean4:v4.36.0-thus.N` as a new project's toolchain: change it
  to this repository's name.

## Making a release

Make a tag named `v4.36.0-thus.N` on the `thus` branch: push it, or publish a release with a new tag of that name on
GitHub's Releases page. [`thus-lean.yml`](.github/workflows/thus-lean.yml) compares the source, builds Lean, adds THUS,
runs the checks, signs the build record and puts the Lean, both records and the signed one into the release. A build takes a few hours on GitHub's
machines. Every push to the `thus` branch runs the short version in minutes, [`thus-check.yml`](.github/workflows/thus-check.yml):
the comparison, and THUS's additions on the official Lean 4.36.0 release.

Lean is released under the Apache 2.0 license, in [LICENSE](LICENSE); what is in `thus/` is under the same license.
