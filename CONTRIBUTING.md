# Contributing to Ceres

*How-to guide: how to change Ceres and show that the change is done.*

Thank you for your interest in contributing to Ceres!

## Commit Message Convention

This project uses
[Conventional Commits](https://www.conventionalcommits.org/en/v1.0.0/) for
commit messages.

### Format

```text
<type>[optional scope]: <description>

[optional body]

[optional footer(s)]
```

### Types and Scopes

Refer to the
[Conventional Commits specification](https://www.conventionalcommits.org/en/v1.0.0/#summary)
for the full list of commit types (e.g., `feat`, `fix`, `docs`, `style`,
`refactor`, `perf`, `test`, `build`, `ci`, `chore`, `revert`).

Common scopes include: `core`, `ppu`, `cpu`, `apu`, `memory`, `cartridge`,
`gtk`, `egui`, `winit`, `std`, `tests`, `bootrom`.

### Breaking Changes

Indicate breaking changes by appending `!` after the type/scope (e.g.,
`feat(api)!: change memory access API`) or by adding a `BREAKING CHANGE:` footer
in the commit body.

### AI-Assisted Contributions

Commits written with the help of an AI agent (Claude Code, Copilot, Cursor and
the like) must say so with an `Assisted-by:` footer naming the tool and, where
known, the model:

```text
fix(ppu): correct the mode 3 length with a window

Assisted-by: Claude Code (Claude Opus 5.5)
```

AI agents working on this repository must add this footer to every commit they
create, naming the model as people call it, not by its identifier. `cargo run
--package ceres-knowledge -- commits main` checks a branch's commits for the
subject and the footer. The contributor submitting the change remains
responsible for it and should review the result as they would their own code.

An agent that delegates to subagents checks their work with the scripts of
[verify/agents/](verify/agents/README.md): a Lean lemma's statement and
axioms, what changed in the repository, and the tool calls the subagent
made.

### Examples

```text
feat(ppu): add sprite rendering support
fix(cpu): correct timing for HALT instruction
docs: update README with build instructions
test(cpu): add Blargg CPU instruction tests
refactor(memory)!: change memory access API
perf(ppu): optimize tile rendering loop
chore(deps): update winit to 0.29
```

## Code Style

- Format Rust code with `cargo fmt --all`
- Lint Rust code with `cargo clippy --workspace --all-targets`, and, for a
  change to ceres-core's proofs, `cargo clippy -p ceres-core --features
  verify` too (it compiles the glue). A change leaves no new warning: fix
  it, or `#[expect]` it with the reason (the lints are set in
  `Cargo.toml`'s `[workspace.lints]` and `clippy.toml`)
- Format TOML with `tombi format`, and check it with `tombi lint`
- Format Markdown with `rumdl fmt .`, and check it with `rumdl check .`
- Check shell scripts with `shellcheck -x` (the reason goes with each
  `# shellcheck disable=`)
- Format Python scripts with `ruff format`, and check them with `ruff
  check` and `ty check` (the reason goes with each `# noqa:` or `# ty:
  ignore`)
- Ensure tests pass (see below)

The settings of tombi, rumdl, ruff and ty are in `tombi.toml`, `.rumdl.toml`,
`ruff.toml` and `ty.toml`. CI
runs them with tombi 1.11.3 and rumdl 0.3.7.

## Practices

The practices that meet [MANIFESTO.md](MANIFESTO.md)'s principles, with
the texts they draw from, are in [doc/practices.md](doc/practices.md).

## Testing

Ceres includes a comprehensive integration test suite `ceres-test-runner` that
validates emulator accuracy using actual Game Boy test ROMs and pixel-perfect
screenshot comparisons. These tests serve as the primary specification for the
emulator's behavior, validating its accuracy against actual Game Boy hardware.

The test runner uses multiple mechanisms to detect completion, as required by
each test suite:

- **Breakpoint detection**: Uses `ld b, b` (opcode 0x40) as a debug breakpoint
  for immediate completion (e.g., in Acid2 tests).
- **Screenshot comparison**: Tests pass when output matches reference images.
- **Timeout safety**: Prevents infinite loops.

### Setup

Test ROMs are **automatically downloaded** when you build or test. The build
script downloads the test ROM collection from
[c-sp/gameboy-test-roms](https://github.com/c-sp/gameboy-test-roms) into the
`test-roms/` directory.

### Running Tests

#### The checks a change needs

```bash
verify/checks/checks.sh                # which checks these files have not passed
verify/checks/checks.sh go             # run those, cheapest first, until one fails
verify/checks/checks.sh commit FILE    # that, then commit with FILE's message
```

Each check is recorded with the files it read, so a change runs only those
that read what it touches: a document's edit, a minute; one of ceres-core's
proofs, half an hour, Kani's part in it. What each runs and reads is in
`verify/checks/checks.toml`, and how they are ordered and left out in
[verify/checks/README.md](verify/checks/README.md).

#### Run All Tests

```bash
cargo test --package ceres-test-runner
```

#### Run Specific Tests

```bash
# Run a specific test case
cargo test --package ceres-test-runner test_blargg_cpu_instrs

# Run all dmg-acid2 tests
cargo test --package ceres-test-runner test_dmg_acid2

# Run ignored tests (known failures)
cargo test --package ceres-test-runner -- --ignored

# Run only the Gambatte hardware tests (4674 ROMs, split into shards)
cargo test --release --package ceres-test-runner --test gambatte

# Run a family of them on both models and print one line per ROM, to compare
# with the Gambatte oracle (see ceres-test-runner/tools/gambatte-oracle)
cargo run --release --package ceres-test-runner --example gambatte_runner -- both window
```

#### The facts list

`verify/knowledge/facts.toml` lists the behaviours of the hardware whose
evidence is missing or contradictory, where ceres departs from the DMG-CPU B's
netlist, or whose outcome hangs on a race, with the test ROMs and the open
questions of `doc/hardware-tests.md` that each rests on; its header says what
each field means. Code that implements a fact says so in a comment, `@fact
<id>`. The test `facts` checks that the list holds together: that a departure
from the netlist rests on a hardware test or an open question, that the ROMs,
the open questions and the tagged facts exist, and that every open question is a
fact's. When a change departs from the netlist, settles a question or adds one,
change the list with it.

```bash
cargo test --package ceres-knowledge --test facts
# The open questions and what settling them takes, the departures from the
# netlist, the races, and where the code tags each fact
cargo run --package ceres-knowledge
```

#### The A/V hash

A refactor that should not change what ceres does is checked with the A/V
hash: 171 test ROMs, a sample of each suite, run for 600 frames on the DMG and
on the CGB, each run hashed by its sound, its picture and its final save
state. The script runs it on a revision (`HEAD` by default) and on the working
tree and diffs the two (about four minutes on 12 cores):

```sh
CARGO_BUILD_JOBS=4 ceres-test-runner/avhash.sh [REV] -- --jobs 12
```

The same runs time a change: `bench.sh` builds the A/V hash at each revision
(`.` for the working tree) and runs them in turn, five times each by default,
on an idle machine. With `--perf` it builds them with symbols and prints
where each spends its time, from `perf` (in the dev shell):

```sh
ceres-test-runner/bench.sh [-n RUNS] [-j JOBS] [--perf] REV...
```

**To do:** a benchmark against the reference emulators, SameBoy and Gambatte:
`bench.sh` compares ceres only with itself. The same ROMs and frames on each,
with the picture and the sound made on all of them, and the paper
([doc/paper/ceres.typ](doc/paper/ceres.typ)) takes its figures from the
result.

#### The proofs

ceres-core is held to the netlist's transcriptions by Kani proofs, and Lean
proves on them that the blocks agree for ever and wired together
([doc/verification.md](doc/verification.md)). A change to ceres-core or
ceres-netlist that reaches a proof's program makes its verdict stale; a
change to the code Aeneas translates makes the Lean translation stale:

```sh
cargo test -p ceres-core --features verify sampled   # the glue's claims on random states (seconds)
verify/kani/kani.sh status        # which verdicts the change made stale
verify/kani/kani.sh run           # rerun those (kani.sh budget: what it takes)
lean/translate.sh check           # whether lean/Ceres/Gen is the sources'
lean/translate.sh                 # retranslate
lean/build.sh && lean/build.sh Sketch
verify/knowledge/knowledge.sh check   # the assumptions and facts hold together (builds Lean,
                                      # reads kani.sh status: a stale harness fails it, but
                                      # those plan.toml's `wait` sets aside)
cargo test --package ceres-knowledge  # each check finds a planted row (needs souffle)
verify/probe/probe.sh run             # after a change to ceres: the docs' reach figures
                                      # (six minutes; knowledge.sh check wants it fresh)
verify/knowledge/knowledge.sh figures # write the docs' tagged counts as they are now
verify/lockstep/calibrate.sh          # after a change to the lockstep run (13 minutes)
```

Edits to comments and docs leave the verdicts verified
([verify/kani/reference.md](verify/kani/reference.md#the-sources-hash)). A
proof's claims are
written for Aeneas: [lean/how-to.md](lean/how-to.md#translating-the-rust)
says what it takes. A Kani run takes its memory budget from what the
machine has free as it starts ([verify/kani/reference.md](verify/kani/reference.md#memory)):
build Lean with `lean/build.sh`, which takes turns with it.

A check that passes the first time it runs has shown nothing yet: a Kani
harness, a replay, a measuring test or a ceres test over every address can
pass because it compares too little. Before its result is recorded (in
`verify/knowledge`, in a commit message), plant a fault it is there to
catch and see it fail: Kani's are kept in `verify/kani/faults/`, and a
test's can be a temporary patch, named in the commit that records the
result.

The other way round too: a comparer that reports a difference may be wrong
itself, and its first parting is evidence about it before it is evidence
about ceres. The lockstep run of both machines (`ceres-core/src/lockstep.rs`)
has its own check, `verify/lockstep/calibrate.sh`: ROMs on which the two
are known to agree, or to part in a known way, beside what a comparer can
trip on (HALT's dropped read, a sprite at X 167, line 0 after the LCD comes
on), each held to its expected row. Before writing a comparer, read what
`verify/knowledge` says of the events it pairs (what can come twice, be
dropped, or pulse within an edge). When one reports a difference, print
the raw events of both sides with their times before forming a theory,
one ROM at a time or each to its own file (`LOCKSTEP_TRACE`), never
interleaved: offsets that are whole lines, every pair apart after one
point, or two events at one time on one side are the comparer's own
pairing.

### CI/CD Pipeline

GitHub Actions runs the tests on pushes and pull requests to `main`. It
installs the RGBDS toolchain, caches dependencies and test ROMs, runs the
tests for `ceres-core` and `ceres-test-runner` with coverage, and uploads the
coverage to [Codecov](https://codecov.io/gh/remind-me-later/Ceres). The
Gambatte hardware tests run there too: they are split into 16 tests so that
nextest spreads them over the cores, and a ROM stops as soon as its result has
been on screen for two frames.

A second workflow, `Lint`, runs on the same events. It lints the Markdown with
[rumdl](https://github.com/rvben/rumdl) and the TOML with
[tombi](https://github.com/tombi-toml/tombi), and fails if the files are not
formatted as `rumdl fmt .` and `tombi format` would leave them.

A third one, `Deny`, runs [cargo-deny](https://github.com/EmbarkStudios/cargo-deny)
on the same events and once a week (`cargo deny --all-features check`, with the
settings of `deny.toml`). It checks the dependencies for security advisories and
yanked versions, licenses, bans and sources. The advisory database changes every
day, so a new advisory can fail it without a change of ours: update the crate,
or, if there is no fix, add the advisory to `ignore` in `deny.toml` with the
reason. Unmaintained crates only count when the workspace depends on them
directly.

The actions that the workflows use are pinned to commits in
`.github/workflows/actions.lock`, which the
[gh-actions-lock](https://github.com/github/gh-actions-lock) extension of the
GitHub CLI writes (`gh extension install github/gh-actions-lock`). When a
workflow adds, removes or changes an action, run `gh actions-lock` and commit
the lockfile and the workflow changes it makes. `gh actions-lock --verify`
checks the lockfile without writing anything.

[Dependabot](https://docs.github.com/en/code-security/dependabot) proposes the
updates of the Cargo dependencies and of the actions once a week
(`.github/dependabot.yml`), in pull requests that run the three workflows. For
the actions it also updates `actions.lock`. The crates of the graphical
frontends (`eframe`, `egui*`, `winit`, `wgpu*`, `naga`) move together, so all
their updates share a pull request. The minor and patch updates of the other
crates come in one pull request, and each major update in its own.

### Code Coverage

To analyze test coverage locally with `cargo-llvm-cov` and `cargo-nextest`:

```bash
# Install cargo-llvm-cov and nextest (Rust's llvm-tools must match rustc's
# LLVM: `rustup component add llvm-tools-preview`, or the system LLVM on
# distributions whose rustc uses it)
cargo install cargo-llvm-cov cargo-nextest

# Generate HTML report
cargo llvm-cov nextest --release --package ceres-core \
    --package ceres-test-runner --html

# Open report
xdg-open target/llvm-cov/html/index.html
```

Run it in release with nextest, as above. A debug build makes the ROM tests
very slow, and test threads sharing one process fight over the coverage
counters: nextest runs each test in its own process.

## HDL Oracle

`hdl/` runs test ROMs on dmg-sim, the gate-level simulation of the netlist
traced from the die, as the reference for how the hardware behaves (see
[hdl/README.md](hdl/README.md), and [hdl/how-to.md](hdl/how-to.md) for
running it). It needs Icarus Verilog and GNU make:

```bash
cd hdl
make                      # build dmg-sim from its submodule, with our probes
make smoke                # 33 ms from power-on: the pin trace must not change
./run-tests.sh mooneye    # run the Mooneye tests of tests.txt
```

The test ROMs take hours, so they are not part of CI. After updating the
dmg-sim submodule or Icarus, run `make smoke` and the test ROMs again.

`hdl/rtl/` is the readable model of the hardware, in VHDL. After changing
it, check it against dmg-sim with [nvc](https://github.com/nickg/nvc):

```bash
BOOT=fast PHASES=1 TESTS=probes/roms.txt ./run-tests.sh   # record, once
make check                                               # check the model
```
