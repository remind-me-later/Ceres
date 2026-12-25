# Working on the Lean proofs

*How-to guide: building the Lean proofs, translating the Rust they are proved
on, and writing proofs on the translation.*

What the proofs prove, and how they rest on Kani's, is in [README.md](README.md).

## Building

With [elan](https://github.com/leanprover/elan) (which installs the Lean of
`lean-toolchain`):

```sh
cd lean
lake exe cache get   # Mathlib's built files, instead of building it
./build.sh           # lake build, when no Kani run has the machine
```

`build.sh` passes its arguments to `lake build` and takes turns with
`verify/kani/kani.sh`: the two together run out of memory. `errors.sh` builds
through it and prints the errors alone, each cut to its goal.

Lake fetches Aeneas's Lean library at the nightly that `lakefile.toml`
names, and downloads its built files when that release has them.

`scripts/` holds two tools on the built proofs:

- `scripts/check.sh FILE...` elaborates files with errors kept short
  (deep terms as `⋯`, proofs elided, five errors): a failed proof on the
  translation prints whole structures otherwise (107 KB for one of
  `settle`'s, 7.3 KB this way). `DEPTH` and `ERRORS` raise the limits.
- `scripts/Uses.lean`, run by `verify/knowledge/knowledge.sh`, writes the
  declarations of `Ceres` and `Sketch`, those the top theorem uses, the
  constants each theorem's statement names, and any axiom a declaration
  rests on beyond Lean's three (five seconds), for the knowledge base
  ([its README](../verify/knowledge/README.md)).

### The language server for Claude Code

`.mcp.json` at the repository's root gives Claude Code the Lean language
server as an MCP server ([lean-lsp-mcp](https://github.com/oOo0oOo/lean-lsp-mcp),
pinned, run by `uvx` in the dev shell): a proof's goal at a line, several
tactics tried at one spot, a file's messages, without rebuilding it. Its
tools that query services outside the machine (LeanSearch, Loogle, Lean
Finder, the premise hammer) are disabled. It reads the built files, so
`build.sh` after a translation first. With one file of the proofs open it
takes about 5 GB (two `lean` processes and `lake`), as a Lean build does:
start it before a Kani run, or set Kani's counts lower.

What it costs against a shell run of `lean`, measured on `GlueNext.lean`
and `DmaSeen.lean` (2026-12-04), in bytes of output: about the same, so
its gain is time (no file elaborated again, five seconds a small file,
minutes a big one) and no scratch files. A goal at a point: about 6 KB
with `column`, twice that without (it prints the goal before and after).
Several tactics tried at once: cheap when they close the goal, about
twice a shell run when they fail leaving many goals (printed twice); a
shell run cut by `grep -m3 -A5 error:` is cheapest then. A file's errors
alone: 70 bytes. A generated definition is found by its declaration's file
and hover, not by grepping the 40,000 lines of `Ceres/Gen`.

## Translating the Rust

`Ceres/Gen` is generated, and committed: building the proofs needs no Rust
tools. After a change to the `relation` modules, or to what they call
(ceres-core's timer, IF, OAM DMA, bus side, line timing, OAM scan and mode 3
loop, ceres-netlist's transcriptions of them), or to ceres's PPU (its unit,
`ppu::Ppu::run_display`, and all it calls, which the line's glue takes,
its CPU write to OAM, `Ppu::cpu_write_oam_area`, and the DMA's,
`PpuCore::write_oam_by_dma`), or to its CPU (`sm83::claim`, and the `exec` and
`begin` it runs), run

```sh
CHARON=.../charon AENEAS=.../aeneas lean/translate.sh
```

and `lean/translate.sh check` to see that `Ceres/Gen` is the translation
of the sources as they are. It needs [Charon](https://github.com/AeneasVerif/charon)
at commit `5376a9cf` and [Aeneas](https://github.com/AeneasVerif/aeneas) at
`nightly-2026.11.26-69280e0` (the Aeneas whose Lean library the lakefile
requires; `charon-pin` in Aeneas names the Charon commit), each built as
its README says (Charon's `crates/minirust` is a submodule; Aeneas's opam
switch needs `ppx_deriving_hash`). Charon builds ceres-core with its own
nightly Rust, through rustup, in `target/charon`. The translation must
leave nothing as an axiom: the script fails if it does.

The Rust that Aeneas takes is written as ceres-netlist's is (its crate
documentation): booleans combine with `&` and `|`, loops are `while` over
indices, `Option`s are taken apart with `match`; a loop that carries an
`Option` is written out, as Aeneas finds no fixed point for it. Aeneas
prints a bool's `!` as Lean's `¬`, a proposition: Lean takes it back as a
bool under `&&` or `||`, but not alone in a tuple (several fields set in one
branch), so write such a value without `!`. The same goes for a lazy `||`
or `&&` whose last operand is a comparison, kept in a variable: Aeneas
makes it a branch whose last arm is the comparison, a proposition, so
write it with `|` or `&`. Aeneas has no `Option::clone`: a struct with
`Option` fields that the steps copy derives `Copy`, and an array of
`Option`s is written out rather than repeated (`[None; N]`).
A comparison as the last expression of an `if`'s arm, or alone in a
tuple, is a proposition too: mode 3's relation wraps it in `bit`
(`relation::pipeline`), whose argument Lean takes as a bool. Nor does Aeneas
take a `return` inside a loop (mode 3's loop runs while `running`),
`i16::from`, `i32::from` or `i64::from` of a byte (`wide`, `crate::widen`),
`trailing_zeros`, a range's `contains`, `mem::take`, `bool::then_some`,
`Option::map_or` or `copied`, iterators, a slice's `copy_within` or
`fill`, floats (the CGB's colour correction mixes green from a table,
`color_palette`), a let chain, a match on an array's element in place
(copy it out first), or a struct holding a `&mut` whose trait methods
change it (mode 3's hooks get the fetcher as a `&mut` parameter
instead). Nor closures or function
pointers (the OAM bug's read glitches pick theirs by an enum,
`ppu::oam_bug`), `Option::and_then`, `unwrap_or_else`, `filter`, `as_ref`
or `default` (`unwrap_or` goes through), or `NonZero`. A parameter named
`core` clashes with the `core` namespace the generated Lean uses: rename it.
A `match` with dozens of literal arms translates, but `split` on it times
out in the proofs: write the Rust as tests of the bits it decides on.

To move to a newer Aeneas: change the `rev` in `lakefile.toml`, run
`lake update aeneas`, build Charon at that Aeneas's `charon-pin` and the
Aeneas itself, rerun `translate.sh`, and update the versions here and in
`translate.sh`.

## Writing proofs on the translation

What has worked on Aeneas's Lean, and what has not:

- Take the Kani claims as a bundle (`LineKani`, `BlocksKani`, `KaniClaims`
  in `Sketch`) where a theorem takes many, and name each by its field
  (`kc.runs`): positional names drifted (`kR` was `KaniRuns`,
  `KaniDrawnRests` or `KaniRestScan`, by the theorem), and threading them by
  hand cost a change to every caller for each claim added.
- A Kani claim is a `Result Bool` function; take its do-block apart with
  `unbind h [defs]` (`Unbind.lean`): one `simp only` turns each bind into
  `∃ x, g = ok x ∧ …` and the final `ok (... && ...)` into its parts,
  which one `obtain` names, with `rfl` for the equations. It took 22 lines
  of `bind_eq_ok` (`Compose.lean`), a bind at a time, in
  `drawn_dot_beside_at`, and keeps no copy of `h` per step in the goal.
  The generated code binds with `Std.bind`, not `>>=`, so a simp lemma
  meant for its binds is stated on `Std.bind`.
  The older proofs still go a bind at a time, ending with
  `simp only [Result.ok.injEq, Bool.and_eq_true]` and then `tauto`. `spec_ok_exists`
  (`Scan.lean`) turns an Aeneas spec lemma (`IScalar.rem_spec` and the
  like) into a value and its equation.
- Literal arithmetic on scalars: `i32_add_eq`, `i32_sub_eq`, `i32_mul_eq`
  and `i32_add_val` (`ScanDots.lean`, `VBlankGlue.lean`, `Length.lean`)
  give the value; `scalar_tac` and `simp` slow down to time-outs in big
  contexts, so `clear * -` what they do not need first.
- A tuple bind, `let (a, b) ← f x`, leaves `let (a, b) := (a, b); …` once
  `f x` is rewritten, and `split` and `simp` do not see the `if` behind
  it: restate the hypothesis without it (`have h' : (if … then … else …) =
  _ := h`, which holds by definition), or apply a lemma whose unification
  reduces it (`if_false_ok`, `VBlankGlue.lean`).
- Each definition's `match` is its own matcher: derive a field's value
  from the state's case (`cases hs : p.pace.state`, 41 cases, after `clear
  - -`) rather than rewrite one `match` with another's.
- `{ l with blocks := … }` on the line's structures (`NetLine`,
  `NetLcdLine`) can recurse without limit under definitional unfolding
  (`rfl`, `show`, `exact` of a projection): state the projections as
  lemmas, proved by `cases l; simp only [def]`, and rewrite with them
  (`DmgOam.lean`'s `netWrite_blocks`, `netWrite_on`). A record rebuilt
  from its own fields does the same: the kernel recursed too deep on
  `netPut ⟨n.blocks, n.on⟩ w` against `netPut n w` (`DmgDma.lean`), so
  take the record apart first (`obtain ⟨blocks, on⟩ := n`).
- To show that a translated predicate ignores a field, unfold it with
  `simp only` over its definitions (`DmgRegs.lean`'s `blind`): `rfl` does
  not see it, as the monadic binds do not reduce. Where several updates of
  the state leave it alone, prove it once, over two states that agree on each
  field it reads (`wy_follows_congr`, `Ceres/Bisim/GlueDot.lean`): each
  update is then that lemma with `rfl`s, the two states given by name.
- A `refine` that times out at `whnf`, whatever the limit, is mostly a
  unification that has unfolded a definition instead of matching its
  arguments. `set_option trace.profiler true` shows which: the innermost
  `Meta.isDefEq` that took the time. `attribute [local irreducible] D in`
  before the theorem keeps it folded (`KReg`, `Sketch/DmgTop.lean`).
- Two sides that do the same thing at different dots do not agree dot by dot,
  and a relation that asks it leaves the writes between them out. Measure
  first where they do agree, and relate them there: WY's match at each
  M-cycle's end, followed through its dots on each side alone
  (`Sketch/DmgWy.lean`, `Sketch/DmgWyCeres.lean`).
- `if_pos` and `if_neg` are deprecated in this Mathlib; `DmgOam.lean`'s
  `ite_t` and `ite_f` rewrite an `if` on a condition that holds or not.
- A structure literal over several lines does not parse in some contexts:
  use an anonymous constructor. `at` and `as` are keywords (Aeneas writes
  `«at»`; name a binder otherwise).
- To use a translated function as a total one in a definition (the state
  after a dot, an address's region), choose its result classically:
  `if h : ∃ r, f x = ok r then h.choose else …` (`lineRest`,
  `DmgCpu.lean`'s `regionOf`), with a lemma that gives the result where the
  function goes through (`lineRest_eq`). Matching on `f x` itself does not
  reduce.
- `bv_tac` closes some `BitVec` goals through compiled code, a native
  axiom that the axiom guards reject: `decide` over `BitVec 8` checks the
  same in the kernel.
- Never state a claim with its known differences as `∃ K`: it holds with
  `K := True`, whatever the machines do. Name each `K` (`dmgK`, `KM`,
  `ReadK`) and say in it what it leaves out.
  Name hypotheses apart rather than shadow them across `subst` and `rfl`
  patterns, which bring a shadowed one back.
