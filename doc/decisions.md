# Decisions

*Reference: the decisions that changed what the project takes as given, newest
first.*

Written from `verify/knowledge/decisions.toml` by `cargo run -p
ceres-knowledge -- decisions`: edit that file, not this one.

## 2026-12-25: One table lists the checks, and a commit waits on it

**By:** the maintainer.

**Context:** verify/changed.sh, 251 lines of shell, had a list of its own
beside checks.toml, and the two had parted: two of its checks were missing
from the table. It kept no record, so each run took ten minutes for tests and
a translation that had passed. Shell does for a script that runs its steps in
turn; one that decides or keeps state is Rust's, where it is tested.

**Options:**

- Keep it for small changes, beside checks.sh.
- Rewrite it in Rust.
- Delete it: checks.sh is the only gate for commits.

**Decision:** The third ("Please do", 2026-12-25).

**Consequences:** verify/checks/README.md; AGENTS.md; CONTRIBUTING.md. The
lockstep run's calibration, of which it reminded, is a check of the table, at
milestones. The older decisions name verify/changed.sh as it was.

**It changes or rests on:**
[verify/checks/README.md](../verify/checks/README.md),
[AGENTS.md](../AGENTS.md), [CONTRIBUTING.md](../CONTRIBUTING.md), [The stale
checks run cheapest first, to the first
failure](#2026-12-25-the-stale-checks-run-cheapest-first-to-the-first-failure).

## 2026-12-25: The stale checks run cheapest first, to the first failure

**By:** the maintainer.

**Context:** Each commit of the proofs was closed by a script of the session's
own, with the order in its head: on 2026-12-25 the planted faults and the A/V
hash ran for eight minutes before a misnamed lemma in a document failed. Seen
as a Markov decision process (the state the tree and the records, an action a
check), the order that costs least takes checks by their time over their
chance of failing.

**Options:**

- A script of its own, with its own list of the checks.
- A scheduler that learns each check's chance of failing.
- `checks.sh go` and `commit`, on the table there is.

**Decision:** The third ("Please do", 2026-12-25). The chances are guesses
that the table's `after` holds: there are too few runs to learn them from.

**Consequences:** verify/checks/README.md; AGENTS.md.

**It changes or rests on:**
[verify/checks/README.md](../verify/checks/README.md),
[AGENTS.md](../AGENTS.md), [The planted faults and the covers run at
milestones](#2026-12-21-the-planted-faults-and-the-covers-run-at-milestones),
[No orchestrator while the machine is the
bottleneck](#2026-12-21-no-orchestrator-while-the-machine-is-the-bottleneck).

## 2026-12-24: No measured fact is a hypothesis of the top theorem

**By:** the maintainer, on the agent's proposal.

**Context:** The top theorem took three measured mappings as hypotheses, that
the two sides are ready to start mode 3 wherever the scan ends (StartMap,
FirstStartMap, and StartMapD beside a DMA). Each spoke of every state its
premises allow, not of those a machine reaches, and asked for more than the
premises gave (the netlist's clock input low in the dot before). So one state
that meets the premises contradicts it, and the theorem said nothing.

**Options:**

- Drop the hypotheses; a start the two are not ready for is a known
  difference.
- Add the missing premises to each hypothesis, and keep them.

**Decision:** The first ("Please do", 2026-12-24), and the rule for the next:
a measured fact enters as a known difference or as part of the relation. The
guard of mode 3's first dot already asks whether the two are ready, so the
known difference is the one there was (KDot, through FedStartK).

**Consequences:** A state the two are not ready in is left out, and nothing
says yet how often one is met: the window's match, the latches and the last
inputs are to be carried from line to line, so that the difference goes. What
is left of the theorem's hypotheses is Kani's claims, which harnesses show for
every state, and the sound's, which the reader picks. A new hypothesis comes
with a proof that a state meets it.

**It changes or rests on:** the assumption `mapping-mode3-start`,
[lean/README.md](../lean/README.md).

## 2026-12-24: An object's fetch the DMG aborts follows the netlist, not SameBoy

**By:** the maintainer, on the agent's proposal.

**Context:** Fitting mode 3's relation to a write that clears LCDC's object
bit in a fetch showed two places where ceres departed from the netlist. A
second object at the same X was fetched to its end, as in SameBoy; and OAM's
latches took an object the netlist had not begun to fetch, by a rule measured
on the ROMs. No ROM here reaches either, and no console test settles them.

**Options:**

- Follow the netlist in both.
- Keep both as they are, and name them as known differences of the top
  theorem.

**Decision:** The first ("Let's keep both fixes", 2026-12-24). The A/V hash is
the same on all 342 runs.

**Consequences:** The proof has no known difference to name for either. Ceres
departs from SameBoy in the first on the DMG; the CGB, which has no netlist,
keeps SameBoy's. A console that answers otherwise overrules the netlist.

**It changes or rests on:** the fact `object-fetch-aborted-at-same-x`, the
fact `oam-latches-in-aborted-fetch`, [On the DMG, four cases that no console
test settles follow the
netlist](#2026-12-24-on-the-dmg-four-cases-that-no-console-test-settles-follow-the-netlist),
[doc/hardware-tests.md](../doc/hardware-tests.md).

## 2026-12-24: On the DMG, four cases that no console test settles follow the netlist

**By:** the maintainer, on the agent's proposal.

**Context:** Ranking the sources (doc/paper/ceres.typ, "What we know, and
how") showed ten facts where ceres departed from the netlist with no test on a
console behind it, seven of them because SameBoy does. The maintainer asked
what each would change.

**Options:**

- Keep what ceres did, SameBoy's in most, until a console is asked.
- Follow the netlist in all ten.
- Follow it where its answer hangs on neither its simplified memories nor a
  latch.

**Decision:** The third ("Please do", 2026-12-24), for four: a tick of the
timer lost in TIMA's reload, an overflow unseen as the reload ends, an OAM DMA
from the boot ROM's addresses, and a CPU write to the unusable area. The
second still hangs on an order, that TIMA's load ends before the divider's bit
falls. Of the others, two are put off (the fetch beside a DMA from VRAM, of
which only part is known, and the window's lead-in at WX 0), three wait for a
console because the netlist's answer hangs on its simplified memories or on
latches, and one, the cartridge bus's edges, is nothing ceres models.

**Consequences:** The timer's proof has no known difference left. Ceres
departs from SameBoy in the four on the DMG; the CGB, which has no netlist,
keeps SameBoy's. The open questions stay, and a console that answers otherwise
overrules the netlist.

**It changes or rests on:** the fact `tima-reload-tick`, the fact
`tima-reload-unseen-overflow`, the fact `dma-reads-boot-rom`, the fact
`unusable-area-writes`, [doc/hardware-tests.md](../doc/hardware-tests.md).

## 2026-12-22: A lint usually answered with an exception or a worse name goes

**By:** the maintainer.

**Context:** Clippy's findings fail the checks (`clippy_as_policy`), and more
than 200 exceptions answered them: 59 of `struct_excessive_bools`, on hardware
whose state is one-bit flags, and 24 of `needless_bitwise_bool`, where `&` is
meant. `shadow_unrelated` asked for names such as `first_1`.

**Options:**

- Every lint, with an exception wherever the code is right.
- The lints whose findings are worth attention, still failing the checks.

**Decision:** The second ("Please do", 2026-12-22): `struct_excessive_bools`,
`needless_bitwise_bool`, `shadow_unrelated` and `else_if_without_else` are
off, and `too_many_arguments` is excepted once a module in the proofs' code.
The test for another: if it is usually answered with an exception or a worse
name, it goes.

**Consequences:** A finding that is left is worth reading. The lints that
catch mistakes stay (`unwrap_used`, `panic`, the casts'), and so does the rule
that an exception gives its reason. The empty `else` blocks stay where they
are: each has a comment that says what holds.

**It changes or rests on:** [Clippy's findings fail the
checks](#2026-12-14-clippys-findings-fail-the-checks), [Clippy's kept findings
are expected where they are, with a
reason](#2026-12-21-clippys-kept-findings-are-expected-where-they-are-with-a-reason),
[The proof is the main program, and Ceres an artifact to keep
readable](#2026-12-22-the-proof-is-the-main-program-and-ceres-an-artifact-to-keep-readable).

## 2026-12-22: The proof is the main program, and Ceres an artifact to keep readable

**By:** the maintainer.

**Context:** `code_shaped_for_proofs` lets ceres's code change where that
makes a proof cheaper. Structures that cost Kani little can still make the
proofs harder to write and to follow: the line's position kept three times, a
resume point that can hold states mode 3 never resumes at.

**Options:**

- Change ceres's code only where it saves the solver time.
- Change it wherever the proof gets simpler and ceres is as fast.

**Decision:** The second: "anything that simplifies the proof and is just as
fast is also a win", and "the proof is the main program and Ceres is an
"artifact", an artifact I'd like to keep readable" (2026-12-22). In order: the
proof decides the structure, readability can veto a change, and speed stays
about the same.

**Consequences:** A shape that only a tool asks for stays in the proofs' code
where it can, or carries a comment that says why. A change that makes the
proof easier and ceres harder to explain is a sign that the boundary between
them is in the wrong place. A change of what ceres does still goes to the
maintainer. The CGB's paths and the sound, which the proof does not cover, are
held by the tests.

**It changes or rests on:** [Ceres's code may change to make the proofs
cheaper](#2026-12-19-ceress-code-may-change-to-make-the-proofs-cheaper),
[doc/proof-plan.md](../doc/proof-plan.md).

## 2026-12-22: Step 8's glue goes without a contract on mode 3's dot

**By:** the maintainer, on the agent's proposal.

**Context:** The contract was to spare each of the glue's machine harnesses
mode 3's loop, 1,000 s and 5 GB. Without the loop (`mode3` and the state
machine as straight code) the seven in mode 3 take 117 to 195 s each, about
what the contract's `ensures` took alone (209 s), and the contract's own proof
had not fitted in 13.5 GB.

**Options:**

- The contract, measured again on today's `dot`.
- No contract: mend the glue's claims, which run the dot.

**Decision:** The second ("Please do", 2026-12-22). It needs no assumption a
stub would bring, and Lean keeps the form of `KaniGlue`.

**Consequences:** Takes the place of `step_8_by_contract`;
`contract_proof_past_budget` has nothing left to measure.
doc/cheaper-proofs.md section 6 says how the claims are mended. The prototype
stays in its throwaway checkout.

**It changes or rests on:** [doc/proof-plan.md](../doc/proof-plan.md), [Step
8's glue goes through a Kani contract on mode 3's
dot](#2026-12-21-step-8s-glue-goes-through-a-kani-contract-on-mode-3s-dot),
[One contract proof past the budget, another after steps 5 and
6](#2026-12-21-one-contract-proof-past-the-budget-another-after-steps-5-and-6).

## 2026-12-22: Work goes to subagents by how its result is checked

**By:** the maintainer, on the agent's proposal.

**Context:** The rules for subagents went by the kind of task: they kept every
change to a harness or to ceres in the session, though Kani, a planted fault
or the A/V hash checks a mechanical one, and allowed reading, which nothing
checks. The maintainer asked whether they make sense.

**Options:**

- Keep the list of tasks that are delegated and that are not.
- Delegate what a script, Kani, Lean or a planted fault can check, whatever
  its kind.

**Decision:** The second ("Please do", 2026-12-22). A run a script finishes
alone goes in the background; one that needs watching, retrying and recording
stays a subagent's, as `small_models_for_separable_work` has it.

**Consequences:** verify/agents/README.md: mechanical changes are delegated,
in a checkout of their own, and the session reads their diff; the limit of
three subagents at once is gone, but for the one that runs Kani.

**It changes or rests on:**
[verify/agents/README.md](../verify/agents/README.md), [Work that stands alone
goes to subagents of a small
model](#2026-12-04-work-that-stands-alone-goes-to-subagents-of-a-small-model).

## 2026-12-21: The DMG's abort after a cut-off line follows the netlist, not SameBoy

**By:** the maintainer, on the agent's proposal.

**Context:** A DMG line cut off in an object's fetch left the fetch's flag set
into the next line, and a write clearing the objects' enable then cut short
the state machine's sleep, HBlank's or VBlank's: SameBoy's behaviour, which
ceres kept through step 7 (doc/cheaper-proofs.md, section 3). Step 5 makes the
abort an event mode 3 takes. The maintainer asked what the choice traded
("What is the tradeoff? A simpler proof vs a simpler Ceres?"), and whether
SameBoy was kept for the CGB's quirks the netlist cannot give ("The only
reason I see to keep the sameboy behavior is it modelling cgb quirks that we
can't now from the netlist, is that the case?"): it is not, the abort being
the DMG's alone.

**Options:**

- Keep SameBoy's: the state machine's sleep stays a target of the write.
- Drop it: the abort reaches mode 3 alone, as the netlist's line timing is
  taken to.

**Decision:** The second, as an open assumption: "Please do but write it down
as an open assumption" (2026-12-21). The assumption is
dmg-cut-line-fetch-ends; a netlist run of a cut line closes it.

**Consequences:** The write aborts an object's fetch only in mode 3
(Mode3::abort_object_fetch), and no CPU write reaches Pace; ceres departs from
SameBoy on a DMG line cut off, which takes eight or more restarts of the
lead-in.

**It changes or rests on:** the assumption `dmg-cut-line-fetch-ends`, [Ceres's
code may change to make the proofs
cheaper](#2026-12-19-ceress-code-may-change-to-make-the-proofs-cheaper),
[doc/proof-plan.md](../doc/proof-plan.md).

## 2026-12-21: One contract proof past the budget, another after steps 5 and 6

**By:** the maintainer, on the agent's proposal.

**Context:** The prototype of step 8's contract on mode 3's arm
(doc/cheaper-proofs.md, section 3) was killed for memory at the budget's cap,
10.8 GB, three times: the whole contract, its `ensures` empty, and its
`modifies` three whole structs. The arm under its `requires` as a plain
harness took 3.1 GB, so Kani's checking of the frame takes the rest. The
maintainer asked what took the memory ("Please look into what is eating the
memory"), then chose among the options.

**Options:**

- Measure again after steps 5 to 7, within the budget.
- Prove the `ensures` by a plain harness and the frame by Rust's types, the
  machine harnesses taking a stub by hand (an assumption).
- Run the contract's proof once past the budget, at about 13.5 GB.

**Decision:** The third, and the first after steps 5 and 6: "Let's run it past
the budget now and recheck after steps 5-6 when the interface is thinner"
(2026-12-21). At 13.5 GB the proof was killed too, about 2.4 minutes in as at
10.8, before solving.

**Consequences:** The contract's proof is measured again after steps 5 and 6,
within the budget; the second option stays for the maintainer if it still does
not fit. A run past the budget is this decision's only one.

**It changes or rests on:** [Kani under a cap the machine stays usable
beside](#2026-11-16-kani-under-a-cap-the-machine-stays-usable-beside), [Step
8's glue goes through a Kani contract on mode 3's
dot](#2026-12-21-step-8s-glue-goes-through-a-kani-contract-on-mode-3s-dot),
[doc/proof-plan.md](../doc/proof-plan.md).

## 2026-12-21: What is a record is written in TOML, and its page from it

**By:** the maintainer, on the agent's proposal.

**Context:** The maintainer asked whether a better way to link the prose would
help ("do you think a better way to link our prose would help you? What
options do we have?"). The documents' links were checked, but not the names in
code spans: 834 distinct ones, 69 of them found nowhere outside the docs, and
about 51 citations of the plan's sections by number. Then: "What about using
toml instead of mds?".

**Options:**

- Keep Markdown, and check the names in it.
- Write every document in TOML, and its page from it.
- Write in TOML what is a record (open items, steps, rules), each reference
  typed and checked, and keep the argument and the explanations in Markdown.

**Decision:** The third ("Please do", 2026-12-21): doc/what-remains.md first,
written from `verify/knowledge/remains.toml`, whose text names what it cites
as `{kind:name}` (an assumption, a fact, a decision, a term, a Lean or Rust
declaration, a file, a numbered section) and whose items carry an id and a
status; then the plan's steps, and a check on the names left in code spans
elsewhere.

**Consequences:** A renamed declaration, a retitled section or an assumption
that closes fails `what_remains_is_its_source`, which also holds the open
assumptions' list to `assumptions.toml`. The page is edited only through its
source, and its figures are written into both (`knowledge.sh figures`). The
plan's argument stays prose, since a table of fields would lose why its steps
come in their order.

**It changes or rests on:** [Every rule that changed the work is written in
the
repository](#2026-12-21-every-rule-that-changed-the-work-is-written-in-the-repository),
[doc/what-remains.md](../doc/what-remains.md),
[doc/proof-plan.md](../doc/proof-plan.md).

## 2026-12-21: Clippy's kept findings are expected where they are, with a reason

**By:** the maintainer, on the agent's proposal.

**Context:** `keep_sacu_at` left clippy failing on ceres-netlist and on
ceres-core's `verify` build, so `verify/changed.sh` failed on every change to
either, against the rule that a commit waits for its exit status. Behind it
were older findings in ceres-core's `verify` code: five, and five more of
`shadow_unrelated` in `timing/relation.rs` that a listing allowing that lint
had not shown.

**Options:**

- Fix them all, and run again every harness whose program changes.
- Mark each where it is with `#[expect(lint, reason)]`, which changes no
  program Kani proves, until step 8 runs every harness again.

**Decision:** The second ("Please do", 2026-12-21), and the one that is no
change to a program, `absolute_paths` (a `use`), fixed. That the attributes
change no program was checked: `kani.sh programs` gave the same 277 hashes
before and after.

**Consequences:** Clippy passes on every package, and `verify/changed.sh` with
it. An `#[expect]` whose lint stops firing fails in its turn
(`unfulfilled_lint_expectations`), so none outlives its reason. The fixes went
with step 8's run of every harness, 2026-12-22 (doc/cheaper-proofs.md, section
3).

**It changes or rests on:** [NetChip's shadowed `sacu_at` stays until a run of
every
harness](#2026-12-18-netchips-shadowed-sacu_at-stays-until-a-run-of-every-harness),
[Clippy's findings fail the
checks](#2026-12-14-clippys-findings-fail-the-checks), [The written rules
reviewed, and what checks nothing
dropped](#2026-12-21-the-written-rules-reviewed-and-what-checks-nothing-dropped),
[doc/proof-plan.md](../doc/proof-plan.md), [AGENTS.md](../AGENTS.md).

## 2026-12-21: The written rules reviewed, and what checks nothing dropped

**By:** the maintainer, on the agent's proposal.

**Context:** With every rule written down (`no_unwritten_rules`), the
maintainer had each weighed for whether it was better dropped.

**Options:**

- Keep every rule as written.
- Drop or merge the rules that check nothing or repeat another, and replace
  the one that breaks another.

**Decision:** The second ("Please do", 2026-12-21). Dropped: the week's
reminder between two milestones, which nothing would check, and AGENTS.md's
pitfall on Claude Code's refusal of `rm` by a variable, which the refusal says
itself. Merged: the pitfall of a commit gated on `changed.sh`'s output into
the rule that a commit waits for its exit status. Replaced: `keep_sacu_at`,
whose lint broke that rule, by `lints_expected_in_place`. Corrected:
`maintainer_pushes`'s origin, which is the maintainer's ssh credential, not a
rule of theirs.

**Consequences:** The rest stands as written; doc/decisions.md has each.

**It changes or rests on:** [Every rule that changed the work is written in
the
repository](#2026-12-21-every-rule-that-changed-the-work-is-written-in-the-repository),
[The planted faults and the covers run at
milestones](#2026-12-21-the-planted-faults-and-the-covers-run-at-milestones),
[Agents commit; the maintainer pushes and
merges](#2026-11-16-agents-commit-the-maintainer-pushes-and-merges),
[NetChip's shadowed `sacu_at` stays until a run of every
harness](#2026-12-18-netchips-shadowed-sacu_at-stays-until-a-run-of-every-harness),
[AGENTS.md](../AGENTS.md).

## 2026-12-21: Every rule that changed the work is written in the repository

**By:** the maintainer.

**Context:** Agents kept rules and the reasons for them in notes of their own,
outside the repository: a new agent, or the maintainer, could not see or weigh
them.

**Options:**

- Agents keep their own notes.
- Write each rule, decision and lesson in the repository, with where it came
  from.

**Decision:** The second ("I don't want to have any assumptions not listed
there, imagine you started from scratch with no memories, I want everything
that gave rise to a change written down so we can decide later if that
decision is good", 2026-12-21). Where no message of the maintainer's was found
for a rule, its record says so.

**Consequences:** The decisions here, AGENTS.md's rules and pitfalls, and the
documents of each area. An agent's own notes hold only what concerns the
maintainer's machine or the agent's tools, and point here.

**It changes or rests on:** [AGENTS.md](../AGENTS.md),
[doc/decisions.md](../doc/decisions.md).

## 2026-12-21: The X latches stay open until a kept probe measures them

**By:** the maintainer.

**Context:** A note of 2026-12-10 told of a probe beside an OAM DMA comparing
both sides' latches at 28,424 scan starts, and suggested marking
`scan-x-latches-equal-at-start` measured; the probe was not kept.

**Options:**

- Mark it measured on the note's word.
- Keep it open until a probe kept in the tree measures it.

**Decision:** Keep it open ("Yes", 2026-12-21).

**Consequences:** doc/what-remains.md lists the probe among what is left of
the latches.

**It changes or rests on:** the assumption `scan-x-latches-equal-at-start`,
the assumption `scan-latches-equal-at-start`,
[doc/what-remains.md](../doc/what-remains.md).

## 2026-12-21: The planted faults and the covers run at milestones

**By:** the maintainer.

**Context:** Every change to the sources made all 74 faults stale (about an
hour of runs), and each cover is a solve of its own.

**Options:**

- Run them after every change.
- Run them at milestones, and at once where a change touches a harness's
  claim.

**Decision:** At milestones ("Yes please", 2026-12-21); a milestone, the stale
faults keyed by program and the claim edits run at once ("Yes please",
2026-12-21). The budget between two milestones, 8 hours of due runs, and the
week's reminder (dropped the same day, `rules_reviewed`) are the maintainer's
choice, not measured ("let's write down that they are not based on any
measure", 2026-12-21).

**Consequences:** doc/cheaper-proofs.md section 3; doc/proof-plan.md 10.2;
verify/kani/README.md. The covers need a mechanism first, built if a
measurement shows it pays.

**It changes or rests on:** [doc/proof-plan.md](../doc/proof-plan.md),
[verify/kani/README.md](../verify/kani/README.md).

## 2026-12-21: No orchestrator while the machine is the bottleneck

**By:** the maintainer.

**Context:** A loop of agents (`opencode run`, `claude -p`) with locks, a
ledger and the checks as gates was designed.

**Options:**

- Build it.
- Keep the session dispatching agents and the checks as scripts.

**Decision:** Not built ("So it is unneded complexity taking into account that
we are hw bottlenecked?", 2026-12-21): Kani and Lean, not the agents, take the
time, and the machine runs one heavy job at a time.

**Consequences:** To be weighed again with more machines for Kani, or work
that has to run with no session.

**It changes or rests on:** [Work that stands alone goes to subagents of a
small
model](#2026-12-04-work-that-stands-alone-goes-to-subagents-of-a-small-model),
[Kani under a cap the machine stays usable
beside](#2026-11-16-kani-under-a-cap-the-machine-stays-usable-beside).

## 2026-12-21: Lasting tools in the repository, Python with ruff and ty

**By:** the maintainer.

**Context:** The scripts checking agents' work were written in a session's
scratch directory, lost with it.

**Options:**

- Scratch scripts, rewritten when needed.
- In the repository, checked as its other code is.

**Decision:** In the repository ("I want them in the repo"; "can you use ruff
and ty for the python scripts", 2026-12-21).

**Consequences:** verify/agents/; ruff.toml, ty.toml, and
verify/checks/checks.sh running both. An experiment's scripts come into the
tree with its results.

**It changes or rests on:**
[verify/agents/README.md](../verify/agents/README.md),
[CONTRIBUTING.md](../CONTRIBUTING.md), [Any language or tool the work needs,
if the flake provides
it](#2026-11-14-any-language-or-tool-the-work-needs-if-the-flake-provides-it),
[Checks of agents' work only where faster than
reading](#2026-12-21-checks-of-agents-work-only-where-faster-than-reading).

## 2026-12-21: Checks of agents' work only where faster than reading

**By:** the maintainer.

**Context:** Agents' reports are no witness. Checks can be made that need no
trust in them (a proof certificate for each SAT answer, sampled reruns), at a
cost.

**Options:**

- Check everything by a witness, whatever it costs.
- Build a check only where it is faster than the session reading the work by
  hand.

**Decision:** The second ("I wouldn't want anything that makes checking slower
than you manually doing it", 2026-12-21): the solver guard, a log digest for
each verdict, and `kani.sh audit`; no DRAT proofs, no sampled reruns.

**Consequences:** doc/proof-plan.md 10.1; verify/agents/README.md.

**It changes or rests on:** [doc/proof-plan.md](../doc/proof-plan.md),
[verify/agents/README.md](../verify/agents/README.md), [Work that stands alone
goes to subagents of a small
model](#2026-12-04-work-that-stands-alone-goes-to-subagents-of-a-small-model).

## 2026-12-21: Step 8's glue goes through a Kani contract on mode 3's dot

**By:** the maintainer, on the agent's proposal.

**Context:** The glue's harnesses check what a dot leaves alone field by
field. Kani's function contracts can state it once (`modifies`) and replace
the function by its contract where it is called.

**Options:**

- Keep the frame claims in the glue.
- A contract on `dot`, proved once and used through `stub_verified`.

**Decision:** The contract, tried first in a prototype ("Can you look into
adding kani contracts to the harnesses?", "Please do", 2026-12-21).

**Consequences:** doc/cheaper-proofs.md section 3; the prototype's results
decide step 8's form.

**It changes or rests on:** [doc/proof-plan.md](../doc/proof-plan.md), [Part
10's steps 5 to 7 at once, the glue at step
8](#2026-12-21-part-10s-steps-5-to-7-at-once-the-glue-at-step-8).

## 2026-12-21: Part 10's steps 5 to 7 at once, the glue at step 8

**By:** the maintainer.

**Context:** Each step of part 10 meant mending the glue's harnesses and Lean
proofs, for a glue that step 8 rewrites.

**Options:**

- Mend the glue after each step.
- Take steps 5 to 7 together and leave the glue's proofs until step 8.

**Decision:** The second ("Let's pause until step 8!", 2026-12-21).

**Consequences:** doc/cheaper-proofs.md section 3: what each commit keeps
meanwhile, and `hdl` not merged while the glue is set aside.

**It changes or rests on:** [doc/proof-plan.md](../doc/proof-plan.md),
[Ceres's code may change to make the proofs
cheaper](#2026-12-19-ceress-code-may-change-to-make-the-proofs-cheaper).

## 2026-12-20: The verification tools wait for a run of every harness

**By:** the maintainer.

**Context:** Kissat 4.0.5 and a Kani with its pull request #5268 were out or
coming. The solver's version is in every program's hash, so a new one runs
every harness again; updating nixpkgs moves every other tool too.

**Options:**

- Update now.
- Wait for a run of every harness the work needs anyway.

**Decision:** Wait ("Ok, lets skip updating for now", 2026-12-20).

**Consequences:** verify/kani/README.md says what is pending;
doc/cheaper-proofs.md (section 3) takes it into step 8's run, if it is one.

**It changes or rests on:** [verify/kani/README.md](../verify/kani/README.md),
[doc/proof-plan.md](../doc/proof-plan.md).

## 2026-12-20: The emulator and the netlist are optimized in the dev profile

**By:** the maintainer.

**Context:** The test runner and the A/V hash ran ceres and NetChip at
opt-level 1.

**Options:**

- Keep opt-level 1 for every package.
- opt-level 3 for ceres-core and ceres-netlist in the dev profile.

**Decision:** The second ("could we use optimized builds?", 2026-12-20;
f088368a).

**Consequences:** Kani's worktree pins its own profile, so the programs Kani
proves, and their hashes, do not move with it (Cargo.toml says why).

**It changes or rests on:** [verify/kani/README.md](../verify/kani/README.md).

## 2026-12-19: A line aborted in mode 3 locks as any mode 3 does, and VBlank unlocks

**By:** the maintainer.

**Context:** The CPU's locks on OAM, VRAM and the CGB palettes are to become a
function of the state machine's state (doc/cheaper-proofs.md, section 3 step
2). One path breaks that: a line cut off at 456 dots, or one that ends long,
starts the next line straight in mode 3, without the scan that sets the locks,
so that mode 3 runs with whatever locks the line before left, all off after a
long line's HBlank; cut on line 143, mode 3's locks stay on through VBlank.
Ceres follows SameBoy there, whose code says the timing of that path is almost
completely untested; there is no CGB netlist, and on the DMG the lines the
proofs cover are never cut (dmg-lines-not-cut).

**Options:**

- Keep ceres as it is: an aborted line carries its locks, flag by flag, until
  each is set again.
- An aborted line's mode 3 locks as any mode 3 does, and VBlank unlocks: the
  locks become a function of the state on every model.

**Decision:** The second: the aborted line locks as mode 3 does, and VBlank
unlocks.

**Consequences:** Ceres departs from SameBoy on ROMs that hold a line past 456
dots, which SameBoy warns could damage a real LCD. The locks need no state of
their own but a latch of the speed they were set under.

**It changes or rests on:** [doc/proof-plan.md](../doc/proof-plan.md).

## 2026-12-19: Ceres's code may change to make the proofs cheaper

**By:** the maintainer.

**Context:** Kani spends most of its solver time on the PPU's glue and on mode
3's relation to the netlist. Much of the glue's is the frame problem: mode 3's
state is split between `Pace` and `Display`, and code outside the loop writes
it, so each claim shows field by field what a dot leaves alone. A change of
ceres's structure would remove it; the code had been taken as given, and the
proofs built around it.

**Options:**

- Keep ceres's structure, and pay the proofs' cost.
- Change ceres's code where that makes a proof cheaper, keeping its speed.

**Decision:** Change the code where it makes a proof cheaper, as long as
ceres's speed is not degraded much: the proofs' cost is paid on every change,
and speed is to be worked on once the proof is whole.

**Consequences:** Part 10 of doc/proof-plan.md plans the first such change,
mode 3 owning its state. What ceres does is not part of this decision: a
change of behaviour still goes to the maintainer. Ceres has no benchmark yet,
so how much speed is too much is judged when a change is timed.

**It changes or rests on:** [doc/proof-plan.md](../doc/proof-plan.md).

## 2026-12-18: NetChip's shadowed `sacu_at` stays until a run of every harness

**By:** the maintainer.

**Context:** Clippy's `shadow_unrelated` rejects `sacu_at`, bound again in a
loop in `ceres-netlist/src/render_edge.rs`. Renaming it changes the compiled
programs of about 70 Kani harnesses: a rerun of an hour or more.

**Options:**

- Rename it and run the harnesses again.
- Commit without renaming.

**Decision:** Commit without renaming ("Please commit without renaming",
2026-12-18).

**Consequences:** `cargo clippy -D warnings` fails on ceres-netlist, and on
ceres-core's `verify` build, which compiles it: `verify/changed.sh` fails on
any change to either. Agents committed past that known failure from then on,
which was written nowhere until 2026-12-21. Behind it clippy finds five older
errors in ceres-core's `verify` code (`glue/scan.rs`, `objects/relation.rs`,
`sm83/claim.rs`, `timer_if/relation.rs`, `timing/relation.rs`), checked on
2026-12-21. Both go with the next run of every harness (doc/cheaper-proofs.md,
section 3). Replaced on 2026-12-21 by `lints_expected_in_place`.

**It changes or rests on:** [Clippy's findings fail the
checks](#2026-12-14-clippys-findings-fail-the-checks),
[doc/proof-plan.md](../doc/proof-plan.md).

## 2026-12-18: What a check reads is data; what people read whole is prose

**By:** the maintainer.

**Context:** The glossary, the documents' types and the state of the practices
were prose, so no check could count a retired word or notice a status gone
stale.

**Options:**

- Keep them as Markdown, checked by reading its structure.
- Keep them as data, and write the Markdown from it.

**Decision:** Data where a computation reads it and its shape is settled: the
terms, the documents, the decisions. Arguments, explanations, investigations
and the judgment in how-to guides stay prose.

**Consequences:** terms.toml, documents.toml and decisions.toml are sources;
doc/glossary.md and doc/decisions.md are written from them and checked against
them.

**It changes or rests on:** [The project holds itself to two
principles](#2026-12-18-the-project-holds-itself-to-two-principles),
[doc/glossary.md](../doc/glossary.md),
[doc/decisions.md](../doc/decisions.md).

## 2026-12-18: CI checks the documents' links on merges to main only

**By:** the maintainer.

**Context:** A renamed file or heading breaks links in documents a change does
not touch; ceres-knowledge's test `links` finds them.

**Options:**

- Run it on every push and pull request.
- Run it on merges to main, and locally through verify/changed.sh.

**Decision:** On merges to main, and in verify/changed.sh on every change.

**Consequences:** A broken link can reach a pull request, not main.

**It changes or rests on:** [doc/practices.md](../doc/practices.md).

## 2026-12-18: The Assisted-by footer names the model as people call it

**By:** the maintainer.

**Context:** The footer had four spellings over the commits of two months.

**Options:**

- The model's identifier (claude-opus-5-5).
- The model's name, as CONTRIBUTING.md's example has it (Claude Opus 5.5).

**Decision:** The model's name: `Assisted-by: Claude Code (Claude Opus 5.5)`.

**Consequences:** `ceres-knowledge commits` checks the commits of a change for
it, and verify/checks/checks.sh runs it.

**It changes or rests on:** [CONTRIBUTING.md](../CONTRIBUTING.md).

## 2026-12-18: One term for each concept the project's words had split

**By:** Claude, as the maintainer asked.

**Context:** A count of the documents and code found one concept under several
words (sprite and object; half dot and unit), and one word under several
concepts (unit for a half dot, a block and a Game Boy).

**Options:**

- Keep the words in use, and define each.
- Choose one term for each concept, and retire the others.

**Decision:** Object, not sprite (Pan Docs's word, and most of ceres-core's);
half dot, not unit; unit only for a physical Game Boy; agree and disagree for
two machines or runs; a departure as one kind of known difference.

**Consequences:** The retired words are counted (the glossary's "Names still
to change"); a change that touches one may rename it.

**It changes or rests on:** the term `object` ([glossary](glossary.md)), the
term `half_dot` ([glossary](glossary.md)), the term `unit`
([glossary](glossary.md)), the term `agree` ([glossary](glossary.md)), the
term `departure` ([glossary](glossary.md)), the term `known_difference`
([glossary](glossary.md)).

## 2026-12-18: Each document is one Diátaxis type

**By:** the maintainer.

**Context:** The documents mixed instructions, descriptions and explanations.

**Options:**

- ISO/IEC/IEEE 15289's information items.
- Diátaxis: tutorial, how-to guide, reference, explanation.

**Decision:** Diátaxis, as a practice rather than a principle. A document says
its type in its first line, and a document that mixed types was split.

**Consequences:** documents.toml lists every document with its type; three
still hold records typed in, to move into kept records.

**It changes or rests on:** [Take principles from standards, and claim
conformance to
none](#2026-12-18-take-principles-from-standards-and-claim-conformance-to-none),
the term `document` ([glossary](glossary.md)).

## 2026-12-18: Take principles from standards, and claim conformance to none

**By:** the maintainer.

**Context:** Standards on terminology, records, assurance cases and plain
language say much that the project wants, but assume an organisation with
roles and controlled documents.

**Options:**

- Conform to them.
- Draw on their principles, cite them, and claim no conformance.

**Decision:** Draw on them. Several are sold, so the practices cite a
principle and not its clauses.

**Consequences:** doc/practices.md names, for each practice, the principle it
serves and the texts it draws from, and what is not taken.

**It changes or rests on:** [The project holds itself to two
principles](#2026-12-18-the-project-holds-itself-to-two-principles),
[doc/practices.md](../doc/practices.md).

## 2026-12-18: The project holds itself to two principles

**By:** the maintainer.

**Context:** The project cares about exact terms, auditability and honesty,
and needed them stated as principles its practices can be derived from.

**Options:**

- Adopt standards (ISO 704, ISO/IEC/IEEE 15289, ISO 15489-1) whole.
- State a few values, each with its practices.
- State the fewest principles, and derive the rest from them.

**Decision:** Two principles: a small kernel that people judge, everything
else computed from it (the de Bruijn criterion); and a kernel that answers to
evidence. Composability, small interfaces, exact terms, auditability and
honesty follow from them.

**Consequences:** MANIFESTO.md states them; practices change by an ordinary
change, the principles only by a decision here.

**It changes or rests on:** [MANIFESTO.md](../MANIFESTO.md), the term `kernel`
([glossary](glossary.md)).

## 2026-12-18: In mode 3, the model, NetChip and ceres follow dmg-sim

**By:** the maintainer.

**Context:** Writing the objects' enable in mode 3, the readable model,
NetChip and ceres disagreed with dmg-sim, and with each other, on how the
pixel counter moves in the dot of the write.

**Options:**

- Keep ceres's rule and record the difference as a departure.
- Fix the model and NetChip to dmg-sim, and make ceres follow them.

**Decision:** Follow dmg-sim: it is the closest thing the project has to a
source of truth. The model and NetChip take three of its gates, and ceres
counts twice in a dot where the netlist does.

**Consequences:** The objects' enable written at an object at X 166 or 167
still ends mode 3 half a dot from ceres's end: following it needs mode 3 to
end on a dot's second half dot, not done yet.

**It changes or rests on:** the term `dmg_sim` ([glossary](glossary.md)),
[doc/mode3-writes.md](../doc/mode3-writes.md).

## 2026-12-17: Bookkeeping is automated, so the work is on the proofs

**By:** the maintainer.

**Context:** Asked to review its own workflow across sessions (2026-12-17),
the agent found time going to bookkeeping: long Lean error output, lemmas
taken apart by hand that a tactic does, figures and records copied into the
documents by hand.

**Options:**

- Keep doing it by hand.
- Make tools do it, from the flake or written here.

**Decision:** Tools ("Please do all the tooling improvements"; "Please keep
looking for bookkeeping you can automate I want you to be able to focus
completely on the proofs"; after a review of a session's mistakes, "Please
make all the tooling changes", 2026-12-17).

**Consequences:** `lean/scripts/check.sh`, the `unbind` tactic's use, the
knowledge base's checks and figures, verify/checks/checks.sh; lean/how-to.md
says how each is used.

**It changes or rests on:** [lean/how-to.md](../lean/how-to.md),
[verify/knowledge/README.md](../verify/knowledge/README.md), [Any language or
tool the work needs, if the flake provides
it](#2026-11-14-any-language-or-tool-the-work-needs-if-the-flake-provides-it).

## 2026-12-14: The machine stays on its balanced power profile during runs

**By:** the maintainer.

**Context:** Looking for ways to make Kani faster on the machine, the agent
proposed the performance power profile among others.

**Options:**

- The performance profile, for faster runs.
- The balanced profile.

**Decision:** Balanced: "it doesn't generate much fan noise nor temps"; an
experiment with the other later is allowed if fan noise and heat stay low
(2026-12-14).

**Consequences:** Kani's recorded times are on the balanced profile.

**It changes or rests on:** [verify/kani/README.md](../verify/kani/README.md).

## 2026-12-14: Clippy's findings fail the checks

**By:** the maintainer.

**Context:** Clippy ran, and its warnings were read or not.

**Options:**

- Clippy's warnings as advice.
- `cargo clippy -- -D warnings` on each package a change touches, as a check
  that fails.

**Decision:** The second ("Please do all, imcluding adding clippy as policy",
2026-12-14).

**Consequences:** verify/checks/checks.sh runs it, with ceres-core's `verify`
build too. One finding is kept since 2026-12-18 (`keep_sacu_at`).

**It changes or rests on:** [CONTRIBUTING.md](../CONTRIBUTING.md).

## 2026-12-14: What an agent asks first, and what it decides

**By:** the maintainer, on the agent's proposal.

**Context:** The maintainer had the agent's rules checked against a post on
harnesses that hold agents back ("unhobbling agent harnesses"): several made
it ask where it could decide and record.

**Options:**

- Ask before any change of design or code.
- Decide inside an approved plan and record why; ask only where the
  maintainer's judgment is needed.

**Decision:** The second ("Please fix all the identified issues", "Any rules
that we could further weaken?", "Please do", 2026-12-14). Asked first: a
change of what ceres does, a known difference or an open assumption added to
the proofs, more memory than the budget, a push or a merge. Decided and
recorded: a design choice inside an approved plan, a change that keeps what
ceres does (shown by the A/V hash and the test runner), a retry of a run
stopped for low memory.

**Consequences:** AGENTS.md, "What an agent asks first, and what it decides".

**It changes or rests on:** [AGENTS.md](../AGENTS.md), [An agent goes on with
the work as long as it
can](#2026-11-16-an-agent-goes-on-with-the-work-as-long-as-it-can), [Agents
commit; the maintainer pushes and
merges](#2026-11-16-agents-commit-the-maintainer-pushes-and-merges).

## 2026-12-04: Work that stands alone goes to subagents of a small model

**By:** the maintainer.

**Context:** Lemmas with a fixed statement took the session's time while it
could have worked on the design beside them.

**Options:**

- The session does all the work itself.
- It hands work that stands alone to subagents of a small model (Haiku), and
  checks what they return.

**Decision:** The second. Asked for on 2026-12-04 ("could you try to use some
haiku subagents instead and see if what the results are?"), kept after the
trial ("can you remember to use haiku agents for these kind of tasks?") and
after a wave on 2026-12-05 ("I like this haiku worfklow, lets keep it"), in
which statements found false, with a witness, caught two of the session's
mistakes. Widened on 2026-12-21: "use haiku subagents as much as possible to
do the tests and record results".

**Consequences:** verify/agents/README.md: what is worth delegating (at most
three at once, until `delegate_what_is_checked`), what a report gives; checked
as `agents_checked_by_scripts` says.

**It changes or rests on:**
[verify/agents/README.md](../verify/agents/README.md).

## 2026-11-16: Kani under a cap the machine stays usable beside

**By:** the maintainer.

**Context:** The harnesses take up to about 10 GB each and the machine has 16
GB; a run that takes the machine's memory kills the session working beside it.

**Options:**

- Raise the cap for a harness that reaches it, and run as many at once as fit.
- Keep a cap the machine stays usable beside, split a harness that reaches it,
  and run fewer at once.

**Decision:** The second. 2026-11-16: "I would prefer if you can check if we
can split proofs when we get to 9gb also feel free to rerun them, with a 9gb
cao [cap] the system stays responsive even if the process gets to the cap".
2026-11-18: four jobs at once. 2026-11-26: four jobs under 12 GB got the
session killed for low memory, so "run with 2 jobs only". 2026-12-04: the
limits to fit other machines, so `kani.sh` sizes its cap and its counts from
the memory free as a run starts (783ade0f). 2026-12-05: no Lean language
server beside a run ("Can you kill the Lean server for a bit?"; it takes about
5 GB). 2026-12-14 (`agents_ask_first`): a run stopped for low memory is
started again once with lower counts, if they fit.

**Consequences:** verify/kani/README.md ("Memory and the worktree") and
AGENTS.md. Going past what `kani.sh budget` gives is asked first. A harness is
split to fit the cap, not to be faster: merged harnesses solved faster than
apart (doc/cheaper-proofs.md section 6).

**It changes or rests on:** [verify/kani/README.md](../verify/kani/README.md),
[AGENTS.md](../AGENTS.md), [An agent goes on with the work as long as it
can](#2026-11-16-an-agent-goes-on-with-the-work-as-long-as-it-can).

## 2026-11-16: Agents commit; the maintainer pushes and merges

**By:** the maintainer.

**Context:** Agents commit their work as they go. From the first sessions the
maintainer pushed it ("I pushed", 2026-11-16, 2026-11-17, 2026-11-21): an
agent has no way to, "the push rule is about you not knowing my ssh password,
but we can fix that later" (2026-12-21; until then the record said no message
of the maintainer's stated the rule).

**Options:**

- An agent pushes what it has committed and checked.
- An agent commits on the working branch (`hdl`) and the maintainer pushes and
  merges.

**Decision:** The second, as the maintainer has done it, for want of a
credential to push with.

**Consequences:** AGENTS.md lists a push or a merge among what an agent asks
first. Nothing an agent does leaves the machine until the maintainer looks at
it. To be weighed again if an agent is given a way to push.

**It changes or rests on:** [AGENTS.md](../AGENTS.md).

## 2026-11-16: An agent goes on with the work as long as it can

**By:** the maintainer.

**Context:** An agent working on the proofs stopped at the end of each step
for a go-ahead, and long Kani runs made it wait or ask whether to start them.

**Options:**

- Stop at each step and ask before going on.
- Go on until the work needs a decision only the maintainer can make.

**Decision:** Go on: "I trust your criterion to go on as long as you can"
(2026-11-16), said again on most days to 2026-12-10, and of the runs "I don't
care if a kani run takes 3 hours" (2026-12-05).

**Consequences:** What an agent still asks first is `agents_ask_first`. A long
run is no reason to stop; the machine's memory is (`kani_memory_cap`).

**It changes or rests on:** [AGENTS.md](../AGENTS.md).

## 2026-11-14: Any language or tool the work needs, if the flake provides it

**By:** the maintainer.

**Context:** Moving to NixOS, the maintainer asked how to install what the
repository needs "in such a way that we can track the tolls [tools] with git"
(2026-11-14): flake.nix and flake.lock hold every tool since. The scripts were
shell and perl; asked whether that was a choice or a way around having no
Python (2026-11-22), the agent had been avoiding tools the shell did not have.

**Options:**

- Keep to the tools already there (shell, perl).
- Use the right language for each task, every tool accounted for in flake.nix.

**Decision:** The second: "I don't care about python if it's right use it,
every tool must be accounted for in the flake so anything is fine"
(2026-12-04). Lean files are edited with Python or an editor, not perl, whose
delimiters clash with Lean's `#`, `~` and `|` (2026-12-05).

**Consequences:** `verify/pure-shell.sh` checks that the shell without the
user's environment has every program the scripts call. Python is checked as
`tools_in_the_repo` says.

**It changes or rests on:** [README.md](../README.md),
[AGENTS.md](../AGENTS.md).

## 2026-11-14: The work runs on the maintainer's machine, not in cloud sessions

**By:** the maintainer.

**Context:** Having moved the work to NixOS and a flake, the maintainer asked
whether Claude's cloud sessions support Nix (2026-11-14).

**Options:**

- Run sessions in the cloud.
- Run them on the maintainer's machine.

**Decision:** The machine ("I'm not gonna use it for now but it's always good
to have the option", 2026-11-14).

**Consequences:** Kani's memory budget is this machine's (`kani_memory_cap`);
`kani.sh` sizes it for another from the memory free, so the option stays open.

**It changes or rests on:** [verify/kani/README.md](../verify/kani/README.md).
