# Contributing to Ceres

*How-to guide: how to change Ceres and show that the change is done. It also
holds reference (the commit convention, the practices), to be split out.*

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
create. The contributor submitting the change remains responsible for it and
should review the result as they would their own code.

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
- Ensure tests pass (see below)

The settings of tombi and rumdl are in `tombi.toml` and `.rumdl.toml`. CI
runs them with tombi 1.11.3 and rumdl 0.3.7.

## Practices

[MANIFESTO.md](MANIFESTO.md) states the principles. These practices are
how we meet them today, and each names the principle it serves. We take
principles from the texts below, not their processes. We claim conformance
to none of them. Several of the standards are sold, so check the text
itself before you change what this section says it draws from.

- **Terms** (terms are exact). [doc/glossary.md](doc/glossary.md) defines
  each term the project uses: what kind of thing it is, and what sets it
  apart. It lists the words not to use for it, and the names the code uses
  for it today. It should also say which names of the netlist (dmg-sim's
  gates), of the hardware documentation (Pan Docs) and of ceres refer to
  the same thing; so far it gives only the rule for gate names. A new term
  goes into the glossary with the change that first uses it. Drawn from
  ISO 704 and ISO 1087; general software engineering terms are used as
  ISO/IEC/IEEE 24765 defines them.
- **Facts and assumptions** (terms are exact; we are honest).
  - Each entry of `verify/knowledge/facts.toml` is singular, unambiguous
    and verifiable, and says what would settle it (ISO/IEC/IEEE 29148, on
    single requirements).
  - `verify/knowledge/assumptions.toml` gives each assumption its kind of
    evidence; an open one is an argument not yet made (ISO/IEC/IEEE
    15026-2).
  - Code names what it implements and rests on with `@fact`, `@assumes`
    and `@discharges` (see [Testing](#testing)).
- **Interfaces** (parts compose; interfaces carry little).
  - Each block is held to the netlist by a relation and its proofs.
  - A proof names what it assumes and what it discharges.
  - Lean composes the blocks' proofs into the whole machine's
    ([doc/verification.md](doc/verification.md)).
- **Checks** (we are honest). A check is sound: it never says a property
  holds when it does not (RTCA DO-333). A check that passes at once is
  shown to fail on a planted fault. Examples are `verify/kani/faults`, and
  the planted rows of the knowledge base's tests.
- **Records and figures** (everything is auditable).
  - A record names the hashes of the sources and tools it was made from.
    It is superseded, never edited.
  - A figure in a document is tagged, `@figure`, and computed by
    `verify/knowledge/knowledge.sh figures`.
  - A record must be authentic, reliable, whole and usable (ISO 15489-1).
- **Decisions** (everything is auditable). A decision that changes what
  the project takes as given is recorded with its context, the options
  weighed, and its consequences: Nygard's decision records, and
  ISO/IEC/IEEE 42010 on decisions and their rationale. No decision records
  exist yet.
- **Documents** (terms are exact; everything is auditable).
  - Each document is one Diátaxis type and says which in its first line:
    tutorial, how-to guide, reference or explanation. A document that
    still mixes types says so in that line, and is to be split.
  - Documents are written in plain language (ISO 24495-1): readers get what
    they need, can find it, can understand it and can use it.
  - Where plain language and exact terms pull apart, exact terms win. A
    term is repeated, never varied. A term that is also an everyday word is
    defined in the glossary or replaced.
- **Commits** (everything is auditable): Conventional Commits, above.

Not taken:

- ISO/IEC/IEEE 15289's set of information items;
- ISO 15489-1's retention schedules and roles;
- graphical assurance notations;
- controlled languages.

Sources:

- ISO 704:2022, *Terminology work — Principles and methods*.
- ISO 1087:2019, *Terminology work and terminology science — Vocabulary*.
- ISO/IEC/IEEE 24765:2017, *Systems and software engineering — Vocabulary*.
- ISO/IEC/IEEE 29148:2018, *Systems and software engineering — Life cycle
  processes — Requirements engineering*.
- ISO/IEC/IEEE 15026-2:2022, *Systems and software engineering — Systems
  and software assurance — Part 2: Assurance case*,
  <https://www.iso.org/standard/80625.html>.
- RTCA DO-333 (2011), *Formal Methods Supplement to DO-178C and DO-278A*.
- ISO 15489-1:2016, *Information and documentation — Records management —
  Part 1: Concepts and principles*.
- ISO/IEC/IEEE 42010:2022, *Software, systems and enterprise —
  Architecture description*, <https://www.iso.org/standard/74393.html>.
- Michael Nygard, "Documenting Architecture Decisions" (2011),
  <https://cognitect.com/blog/2011/11/15/documenting-architecture-decisions>.
- Daniele Procida, *Diátaxis*, <https://diataxis.fr/>.
- ISO 24495-1:2023, *Plain language — Part 1: Governing principles and
  guidelines*, <https://www.iso.org/standard/78907.html>.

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

`verify/changed.sh [BASE]` picks the checks below from the files a change
touches (since `BASE`, `HEAD` by default: the uncommitted work), runs them,
and says what is left by hand because it is long (Kani, the reach probe,
the A/V hash). A Markdown file counts only the issues it did not have at
`BASE`. Its header lists what each kind of file asks.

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

#### The proofs

ceres-core is held to the netlist's transcriptions by Kani proofs, and Lean
proves on them that the blocks agree for ever and wired together
([doc/verification.md](doc/verification.md)). A change to ceres-core or
ceres-netlist that reaches a proof's program makes its verdict stale; a
change to the code Aeneas translates makes the Lean translation stale:

```sh
verify/kani/kani.sh status        # which verdicts the change made stale
verify/kani/kani.sh run           # rerun those (kani.sh budget: what it takes)
lean/translate.sh check           # whether lean/Ceres/Gen is the sources'
lean/translate.sh                 # retranslate
(cd lean && lake build && lake build Sketch)
verify/knowledge/knowledge.sh check   # the assumptions and facts hold together (builds Lean,
                                      # reads kani.sh status: a stale harness fails it)
cargo test --package ceres-knowledge  # each check finds a planted row (needs souffle)
verify/probe/probe.sh run             # after a change to ceres: the docs' reach figures
                                      # (six minutes; knowledge.sh check wants it fresh)
verify/knowledge/knowledge.sh figures # write the docs' tagged counts as they are now
verify/lockstep/calibrate.sh          # after a change to the lockstep run (13 minutes)
```

Edits to comments and docs leave the verdicts verified
([verify/kani/README.md](verify/kani/README.md)). A proof's claims are
written for Aeneas: [lean/README.md](lean/README.md#translating-the-rust)
says what it takes. A Kani run takes its memory budget from what the
machine has free as it starts ([verify/kani/README.md](verify/kani/README.md#memory)):
start a Lean build before it, not beside it, or set its counts lower.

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
on), each held to its expected row.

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
[hdl/README.md](hdl/README.md)). It needs Icarus Verilog and GNU make:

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
