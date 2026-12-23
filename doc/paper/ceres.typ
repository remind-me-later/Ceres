// A paper on Ceres's proof against the DMG-CPU B's netlist, for a reader who
// knows some programming and some logic, and neither the Game Boy nor the
// repository.
//
//   typst compile --root . --ignore-system-fonts doc/paper/ceres.typ \
//     target/paper.pdf
//
// from the repository's root, in `nix develop`; `typst watch` for a preview.
// lib.typ reads the numbers, names and code from the sources: a name or an
// excerpt that is gone stops the compile (verify/changed.sh runs it).

#import "lib.typ": *

#let title = "Holding a Game Boy emulator to its chip"
#set document(title: title)
#set page(paper: "a4", margin: (x: 2.5cm, y: 2.6cm), numbering: "1")
#set text(font: "New Computer Modern", size: 10.5pt, lang: "en")
#set par(justify: true, leading: 0.62em, spacing: 0.95em)
#set heading(numbering: "1.1")
#show heading: set block(above: 1.5em, below: 0.8em)
#show heading.where(level: 1): set text(size: 13pt)
#show heading.where(level: 2): set text(size: 11pt)
#show raw: set text(font: "DejaVu Sans Mono", size: 8pt)
#show raw.where(block: true): set text(size: 7.2pt)
#show raw.where(block: true): set par(justify: false, leading: 0.55em)
#show raw.where(block: true): block.with(
  width: 100%,
  fill: luma(247),
  inset: 8pt,
  radius: 2pt,
)
#show raw.where(block: true): set align(left)
#show figure.where(kind: "statement"): it => it.body
#show figure.where(kind: "statement"): set block(breakable: true)
#show bibliography: set text(size: 9pt)
#show bibliography: set par(spacing: 0.7em, leading: 0.5em)
#show figure.caption: set text(size: 9pt)
#show figure: set block(above: 1.4em, below: 1.4em)
#show link: set text(fill: rgb("#1f4e8c"))
#set table(stroke: none, inset: (x: 6pt, y: 4pt))

// Names of the code, held to the file each is in.
#let compose = name-in.with("/lean/Ceres/Bisim/Compose.lean")
#let close = name-in.with("/lean/Ceres/Bisim/Close.lean")
#let dmgcpu = name-in.with("/lean/Sketch/DmgCpu.lean")
#let timer = name-in.with("/ceres-core/src/timing/relation.rs")
#let ghost = name-in.with(
  "/ceres-core/src/ppu/display/background/relation/ghost.rs",
)
#let fact = name-in.with("/verify/knowledge/facts.toml")
#let assumption = name-in.with("/verify/knowledge/assumptions.toml")

#align(center)[
  #text(size: 18pt, weight: "bold", title)

  #v(0.2em)
  The Ceres project

  #text(size: 9pt, fill: luma(90))[Draft. Its code and most of its figures are
    read from the repository each time it is compiled.]
]

#v(0.8em)

#block(inset: (x: 1.2cm))[
  #set text(size: 9.5pt)
  *Abstract.* Emulators are tested against programs. We ask for more: a proof
  that Ceres, a Game Boy emulator in Rust, does what the console's chip does,
  taking as the chip the netlist traced from photographs of its die. The proof
  has two halves. A model checker, Kani, proves that one step of each block of
  the emulator agrees with one step of the same block of the netlist, from every
  pair of matching states. A proof assistant, Lean, then proves that the blocks
  agree for ever, and that they still do when they are wired together and closed
  with the CPU. The result is a theorem about the whole machine as the CPU sees
  it, except for the sound hardware and a list of named cases. We describe how
  the proof is built, what it takes on trust, how we check that it is not empty
  (once, for the most part, it was), and what is left: the sound, the colours of
  the pixels and some register writes with the screen on.
]

#v(0.5em)

= Introduction

An emulator is a program that claims to be a machine. The claim is usually
tested: people write small programs that probe a corner of the hardware, run
them on a real console, and compare. The Game Boy has more than a thousand such
test programs, and a good emulator passes nearly all of them. But a test looks
at one run and at the points where its author thought to look. Two emulators can
pass every test and still disagree with each other, and with the console, on a
program nobody has written.

The original Game Boy, the DMG, offers a rare way to do better. Its chip, the
DMG-CPU B, has been photographed, and its logic cells and wires have been traced
into a netlist @dmgschematics, which a simulator can run @dmgsim. The chip's
logic is therefore a mathematical object. So is a program. One can ask for a
proof that the two do the same.

This paper describes such a proof, for Ceres, an emulator written in Rust. Its
main result, stated precisely in @top, says:

#quote(block: true)[
  Start Ceres's DMG and the netlist's in matching states and run any program on
  both. In every M-cycle, the CPU's unit of time, the two give the CPU the same
  bytes and the same interrupt requests, and end each line's drawing at the same
  moment, up to the first step that is one of a list of named _known
  differences_.
]

The proof is not finished, and we try to be exact about where it stops. It takes
the sound hardware as a hypothesis, it does not speak of the pixels' colours,
and it says nothing past the first known difference a program meets. Of the
#figure-of("reach.roms") test programs we ran, #figure-of("reach.free") met none
that we can detect in their first 300 frames.

Three ideas carry the work, and the paper follows them.

- *One step is a model checker's job, and for ever is a proof assistant's*
  (@step and @forever). Checking a step means looking at every bit of two
  states, which a SAT solver does well and a person does badly. Going from one
  step to all steps, and from the parts to the whole, needs induction and
  abstraction, which is the opposite.
- *A difference must have a name* (@differences). The emulator departs from the
  netlist on purpose in places, and in others we have not finished. Each such
  case is a predicate in the theorem's statement, so a reader sees what is left
  out.
- *A proof is evidence only if it can fail* (@believe). We break the emulator on
  purpose to see that the checks notice, and we measure how far into real
  programs the theorem reaches.

= The machine and its netlist <machine>

== The Game Boy in a page

The DMG has a CPU, the SM83, and around it on the same chip a timer, a serial
port, a joypad, sound channels, a unit that copies memory to the object table
(the _OAM DMA_), and the _PPU_, which draws the picture.

Time has three scales. The clock ticks 4,194,304 times a second; a tick is a
_dot_. The CPU makes at most one memory access every four dots, an _M-cycle_.
The PPU spends 456 dots on each of 154 _lines_, 144 of them visible. We also
need the _half dot_: the chip acts on both edges of its clock, and the netlist
calls the eight half dots of an M-cycle A to H.

In a visible line the PPU goes through three _modes_. It first scans the table
of objects, OAM, for the ten it will draw (mode 2). It then draws, fetching
tiles from video memory and pushing pixels to the screen (mode 3), and rests
until the line ends (mode 0). While it uses a memory, the CPU is locked out of
it. Mode 3 has no fixed length: it depends on scrolling, on the window and on
each object in the line. A program can observe that length, because it decides
when a status register changes, when an interrupt comes, and whether a memory
access gets through. Most of what makes a Game Boy hard to emulate, and most of
our proof, is in the length of mode 3.

== From photographs to Rust <chain>

@layers shows the layers between the chip and Ceres. Each is held to the one
above it, which is more trusted, by a different kind of evidence.

#let layer(name, what) = box(
  width: 100%,
  stroke: 0.6pt + luma(120),
  radius: 3pt,
  inset: 6pt,
  fill: white,
)[#set par(justify: false); *#name* \ #text(size: 8.5pt, what)]
#let link-down(how, kind) = grid(
  columns: (1.2cm, 1fr),
  align: (center + horizon, left + horizon),
  text(size: 13pt)[#sym.arrow.t], text(size: 8.5pt)[#how #h(0.3em) _#kind _],
)

#figure(
  kind: image,
  caption: [The layers, the most trusted first. Each arrow points from a layer
    to the one that checks it.],
  block(width: 82%, stack(
    spacing: 5pt,
    layer[The chip][the DMG-CPU B, photographed],
    link-down[traced from the photographs; delays fitted to one chip][(taken as
      given)],
    layer[dmg-sim][the netlist, simulated gate by gate],
    link-down[recorded signals compared, phase by phase][(measured)],
    layer[The readable model][VHDL written block by block to be read],
    link-down[the model's traces replayed through the Rust][(replayed)],
    layer[The transcription][`ceres-netlist`: the same blocks in Rust],
    link-down[one step, from every pair of matching states][(proved by Kani)],
    layer[Ceres, one step at a time][the emulator's own Rust functions],
    link-down[all steps, all blocks together][(proved in Lean)],
    layer[The whole machine][the theorem of @top],
  )),
) <layers>

The simulated netlist, dmg-sim, is our oracle: when it and another layer
disagree, the other layer is wrong unless a test on real hardware says
otherwise. It is slow and unreadable, so we describe the same circuit again in
VHDL, by what each block does rather than by its gates, and compare the two
signal by signal. Kani works on Rust, so we then write each block of that model
a third time, in Rust. This transcription is checked by replaying recordings of
the model through it. The chip's blocks wired together have replayed #stated(
  "1.73 billion phases",
  "/ceres-netlist/README.md",
) of recorded runs without a difference.

These links are evidence, not proof. A recording shows only what the recorded
program did. We come back to what this costs in @trust.

= One step, proved by Kani <step>

== The two machines keep different states

The emulator is not a simulation of the netlist. It is written to be fast and
readable, so its state and its sense of time are its own. The timer shows this
at its smallest. The chip has a counter that advances once an M-cycle, a
register TIMA, and a few flip-flops. When TIMA overflows, the chip loads it
again from TMA an M-cycle later and requests an interrupt. Ceres counts dots,
not M-cycles; it holds two countdowns in place of the flip-flops; and it puts
TMA into TIMA as soon as the overflow happens, answering 0 to a read until the
chip would have loaded it.

To compare them we say when two states _match_. This predicate is the block's
_relation_, and it is ordinary Rust. @related is part of the timer's.

#figure(
  caption: [Part of the timer's relation: the registers, and the states of a
    reload. (`ceres-core/src/timing/relation.rs`)],
  excerpt(
    "/ceres-core/src/timing/relation.rs",
    "rust",
    ("let same_regs = (clock.div", "(clock.div_cycles == 0)"),
    ("let timer = if net.int_timer {", "(clock.tima == net.tima)\n    };"),
  ),
) <related>

It says that Ceres's divider is four times the netlist's counter, since one
counts dots and the other M-cycles. It then lists the three situations a reload
can be in, with what each side holds in each.

== The claim

The step is one Rust function too (@stepfn). Given any two states and any access
of the CPU, it returns `true` if the states do not match, or if the case is a
known difference. Otherwise it runs both machines for an M-cycle and returns
whether they read the same byte, raised the same interrupt at the same time, and
ended in states that match again.

#figure(
  caption: [The timer's step, shortened.],
  excerpt(
    "/ceres-core/src/timing/relation.rs",
    "rust",
    ("if !related(&net, &clock) | known_difference(&net, access) {", "}"),
    (
      "let (net_read, net_irq,",
      "ceres_m_cycle(&mut clock, &mut host, access);",
    ),
    ("same_read(net_read, ceres_read)", "& related(&net, &clock)"),
  ),
) <stepfn>

Kani @vanhattum2022 is a model checker for Rust, built on CBMC @clarke2004. A
proof, called a _harness_, makes its inputs symbolic, and Kani turns the program
into a formula that a SAT solver must show has no counterexample. Our harness
for the timer calls #timer("step_agrees") with every field of both states free,
so the proof covers every pair of matching states, whether or not any program
reaches it. It takes Kani about
#verdicts.find(v => v.harness.ends-with("netlist_timer_bisimulation")).seconds
seconds.

== Known differences <differences>

The timer's step has two exceptions. If the timer ticks while TIMA is being
reloaded, the netlist loses the tick and Ceres adds it. If TIMA reaches FF by a
reload and ticks at once, the netlist does not notice the overflow and Ceres
does. No test on a real console has looked at either, so we do not know that the
netlist, whose delays are a model, is right. We record the first as a _fact_
(#fact("tima-reload-tick")), with the test that would settle it.

Both are written as a predicate, #timer("known_difference"), on the netlist's
state and the CPU's access. This is the general pattern. A _known difference_ is
a condition under which a theorem makes no claim, and it is of one of two kinds:

- a _departure_: Ceres follows better evidence than the netlist, or the question
  is open on hardware;
- a case we have not proved yet.

The first kind stays. The second is a list of work to do.

== When one side runs ahead <mode3>

The timer's relation compares fields. For drawing, this is not enough, because
the two pipelines are not in step even when they agree on everything a program
can see.

Take an object on the line. Both machines must stop pushing pixels, fetch the
object's tile, and go on. Ceres decides this when its position reaches the
object. The netlist decides two dots later, because its pixel counter reaches
the object only then, and it goes on two dots later as well. In between, the
netlist has drawn one or two pixels more (@stall). A relation on the two states
alone cannot say which of these situations it is looking at.

#let dots = 12
#let cell(body, fill: none) = table.cell(
  fill: fill,
  inset: 3pt,
  align: center,
  text(
    size: 8pt,
    body,
  ),
)
#let draws = cell(fill: rgb("#cfe3f7"))[pixel]
#let waits = cell(fill: rgb("#f7dfc6"))[waits]
#figure(
  kind: image,
  caption: [An object's fetch at its shortest, a column a dot. Ceres stops at
    dot 2 and pushes the object at dot 8. The netlist does each two dots later,
    and ends level with Ceres again.],
  table(
    columns: (auto,) + (1fr,) * dots,
    stroke: 0.4pt + luma(180),
    cell[dot],
    ..range(dots).map(d => cell(str(d))),
    cell[Ceres],
    ..(draws,) * 2,
    ..(waits,) * 6,
    ..(draws,) * 4,
    cell[netlist],
    ..(draws,) * 4,
    ..(waits,) * 6,
    ..(draws,) * 2,
    cell[ahead by],
    ..(0, 0, 1, 2, 2, 2, 2, 2, 1, 0, 0, 0).map(n => cell(str(n))),
  ),
) <stall>

So the relation carries a third thing beside the two states: a _ghost_, which
records the history neither machine keeps. It holds how many pixels the netlist
is ahead (#ghost("extra")), how long ago Ceres pushed an object (#ghost(
  "since_push",
)), and how long the netlist's fetcher has been on its tile (#ghost("age")),
among others. The ghost is computed from Ceres's dots alone, by #ghost(
  "Ghost::after",
).

With the ghost, the relation can be stated as a function, in outline. From
Ceres's state and the ghost we compute the state the netlist's pipeline _must_
be in, and the relation says that it is in it:

$
  R(c, g, n) quad <==> quad "shape"(c, g) and n = "expected"(c, g, n_"carried")
$

where $"shape"$ says which of Ceres's states occur in a line, and $n_"carried"$
is the part of the netlist's state that is not the pipeline's own (its latches
and the store of objects). The rules for the ghost were first fitted to
recordings of both machines, #stated(
  "35.5 million dots",
  "/ceres-core/src/ppu/display/background/relation/mod.rs",
) of them, and then proved. A rule that fits every recording can still be wrong,
and Kani finds the state that shows it.

Two devices keep these proofs within a solver's reach.

- *Splitting.* Mode 3's claim is cut by what Ceres's loop is waiting for and by
  what the window is doing, a harness each. One more harness proves that the
  cases together are all the cases.
- *Asking about one object at a time.* Both sides must hold the same objects at
  every position. The harness checks one position, chosen by the solver. As the
  choice is arbitrary, the claim holds at all of them, and Lean draws that
  conclusion (#name-in(
    "/lean/Ceres/Bisim/ObjectsAt.lean",
    "objects_agree_iff",
  )).

== From the loop to the emulator

The relation above is about mode 3's loop with its memory reads replaced by
arbitrary bytes. What runs in Ceres is the whole PPU: a state machine that calls
the loop, updates locks and status bits, and writes pixels. A second family of
harnesses, the _glue_, proves that a dot of the real PPU does to the loop
exactly what a dot of the loop alone does, and that it leaves everything the
relation depends on in place. There is one such family for each part of a line.

This is the frame problem of program verification, showing what a step does
_not_ change, and it is expensive. @cost shows the solver's time by part: the
glue takes more than mode 3's agreement with the netlist does.

#let part(prefix) = {
  let of = verdicts.filter(v => v.harness.starts-with(prefix))
  (of.len(), of.map(v => v.seconds).sum(default: 0))
}
#let parts = (
  ([The PPU's glue], "ppu::display::glue"),
  ([Mode 3 against the netlist], "ppu::display::background"),
  ([The CPU against the netlist], "sm83::bisim"),
  ([The object scan], "ppu::display::objects"),
)
#let listed = parts.map(p => part(p.last()))
#let all = (verdicts.len(), verdicts.map(v => v.seconds).sum())
#figure(
  caption: [Kani's harnesses and the seconds each part's last recorded runs
    took, added up. Runs share the machine, so the seconds are a guide and not a
    benchmark.],
  table(
    columns: 3,
    align: (left, right, right),
    table.hline(),
    [*Part*], [*Harnesses*], [*Seconds*],
    table.hline(stroke: 0.5pt),
    ..parts
      .zip(listed)
      .map(((p, (n, s))) => (p.first(), str(n), grouped(s)))
      .flatten(),
    [Everything else],
    str(all.first() - listed.map(l => l.first()).sum()),
    grouped(all.last() - listed.map(l => l.last()).sum()),
    table.hline(stroke: 0.5pt),
    [All], str(all.first()), grouped(all.last()),
    table.hline(),
  ),
) <cost>

= For ever, proved in Lean <forever>

== Bringing Rust to Lean

Lean @demoura2021 cannot read Rust. Charon @ho2025 and Aeneas @ho2022 translate
the same Rust functions that Kani checks into Lean functions, which return
either a value or a failure, such as an overflow or an index out of range. What
Kani proves becomes a hypothesis about the translated function:

#excerpt(
  "/lean/Ceres/Bisim/TimerIf.lean",
  "lean",
  ("def KaniTimer : Prop :=", "= ok true"),
)

This is where the two tools meet, and it is worth being plain about it. Lean
does not check Kani's result. The theorem says: _if_ these statements hold,
_then_ the machines agree. Each such hypothesis names its harnesses in a tag,
and a script checks that every hypothesis the main theorem uses has a tag, and
that each harness it names is verified on the present sources. That the
hypothesis says what the harness asserts is for a person to read. This is why
both are kept to a single call of the same function.

== Agreement

A block is a function from a state and an input to an output and a new state,
and it may fail. Fix a block of the netlist and the same block of Ceres, a
relation on their inputs, one on their outputs, and a predicate $K$ for the
known differences. Two states _agree_ if, for every related pair of inputs,
either $K$ holds, or both steps succeed, the outputs are related, _and the new
states agree_.

The definition refers to itself, and it is meant as the largest relation with
that property. In Lean it is a coinductive predicate:

#excerpt(
  "/lean/Ceres/Bisim/Compose.lean",
  "lean",
  ("coinductive Agree", "Agree net cer RI RO K n c"),
)

Unfolded, $"Agree"(n, c)$ says that the two machines give related outputs in
every step, for any inputs, for as long as no step is a known difference. After
the first one it says nothing. It also follows that neither machine fails before
then: Ceres's step does not panic.

What Kani proves is weaker: one step, from states that $R$ relates, back into
states that $R$ relates. We call that #compose("Steps").

#statement("Theorem", "one step is enough")[
  If $"Steps"(R)$ and $R(n, c)$, then $"Agree"(n, c)$.
] <thm-agree>

The proof is coinduction, the principle behind bisimulation @milner1989: $R$
itself has the property that defines $"Agree"$, and $"Agree"$ is the largest
relation that has it. In Lean it takes a line (#compose("Steps.agree")). What is
hard is finding $R$.

== Wiring blocks together <wiring>

A block's proof takes its inputs as given. In the machine they come from other
blocks, as the timer's interrupt goes into the interrupt flags. The next theorem
composes.

#statement("Theorem", "wiring")[
  Let block $A$ step with relation $R_A$, giving related outputs, and let block
  $B$ step with relation $R_B$ whenever its inputs are related and it is also
  given related outputs of $A$. Then $A$ followed by $B$ steps with the relation
  $R_A (n_A, c_A) and R_B (n_B, c_B)$. A step is a known difference of the pair
  if it is one of $A$'s, or one of $B$'s on the outputs that $A$ gives.
] <thm-wire>

This is #compose("Steps.wire"). It is an assume-guarantee rule @abadi1993: what
$B$ assumes about its input is what $A$ guarantees about its output, and Lean
checks that the two are the same statement. A family of such rules covers the
other ways blocks meet. A block can run one step for each item of a list, as the
PPU runs four dots in an M-cycle. A block can pass through phases, as a line
does. A block's output can feed a block before it, as the PPU's locks decide
what the CPU reads.

The last rule closes the loop. The blocks take the CPU's access and give back a
byte and the interrupt flags; the CPU takes those and gives its next access.

#statement("Theorem", "closing")[
  Let the blocks step with relation $R_B$. Let a driver in related states give
  related accesses, and move to related states on related answers. Then the
  driver and the blocks together, with no input left between them, step with the
  relation $R_"driver" and R_B$.
] <thm-close>

This is #close("Steps.close"). By @thm-agree, the closed machines then agree for
ever.

== Time, and where to cut it <time>

The two machines must be cut into M-cycles at matching moments, and the
netlist's own M-cycle, from A to H, does not start where Ceres's does. Ceres
makes the CPU's access first and then lets four dots pass. On the chip, an
access takes effect around the middle of the M-cycle. So we cut the netlist's
M-cycle at the start of phase E (@cut).

#let phase(p, fill: none) = cell(fill: fill, p)
#figure(
  kind: image,
  caption: [An M-cycle as the proofs cut it. Ceres's access comes at the bar;
    its dots are numbered from 0. The timer's interrupt rises at the netlist's
    A, in Ceres's dot 2.],
  table(
    columns: (auto,) + (1fr,) * 12,
    stroke: 0.4pt + luma(180),
    cell[netlist],
    ..("C", "D").map(phase),
    table.vline(stroke: 1.6pt + rgb("#8c2f1f")),
    ..("E", "F", "G", "H").map(phase),
    phase("A", fill: rgb("#cfe3f7")),
    ..("B", "C", "D").map(phase),
    table.vline(stroke: 1.6pt + rgb("#8c2f1f")),
    ..("E", "F").map(phase),
    cell[Ceres],
    table.cell(colspan: 2, inset: 3pt, align: center, text(size: 8pt)[dot 3]),
    ..range(4).map(d => table.cell(
      colspan: 2,
      inset: 3pt,
      align: center,
      fill: if d == 2 { rgb("#cfe3f7") },
      text(size: 8pt)[dot #d],
    )),
    table.cell(colspan: 2, inset: 3pt, align: center, text(size: 8pt)[dot 0]),
  ),
) <cut>

Where each event falls on this grid is a _mapping_. Most mappings are measured:
we ran both machines and compared when the same event happened. They are among
the assumptions of @trust.

One mapping makes trouble for @thm-close. Some register writes reach Ceres's PPU
slightly before the CPU's access, so they land in the M-cycle before it as the
proofs cut time. A step of the blocks then needs to know the CPU's _next_
access, which the CPU decides from what this step gives it. We break the circle
with a probe: the closed machine runs the step once with nothing to come, asks
the CPU for its next access, and runs the real step with that (#close(
  "closeAhead",
)). This is faithful only if what the probe leaves out cannot change the CPU's
next write. We have proved that for the CPU. For the blocks it is still an open
assumption (#assumption("next-access-from-reads")).

== The CPU by replay

The netlist's CPU is a machine that takes one step an M-cycle. Ceres's is not:
it is a function that runs a whole instruction and calls the bus as it goes,
which is the natural way to write one. We did not want to rewrite it for the
proof.

So the proof replays it. Between two M-cycles, the state we give Ceres's CPU is
the state in which the instruction began and the bytes it has read so far. To
find its next access, we run the instruction from its beginning on those bytes,
followed by zeros, and look at which access it asks for. This is right if an
access never depends on a byte that has not been read yet, and that is a harness
of its own. The function being replayed is the emulator's own, as Aeneas
translates it. The replay exists only in the proof.

= The whole machine <top>

== The theorem

Put together, the blocks are the CPU, the timer, the interrupt flags, the serial
port, the joypad, the OAM DMA, the PPU with its two memories, and the bus side:
high memory, the boot ROM and the external bus, with any cartridge on it.

#statement("Theorem", dmgcpu("dmg_agrees_cpu_map"))[
  Assume
  + what the Kani harnesses prove, as statements about the translated functions;
  + two measured mappings, of how each side starts mode 3;
  + that the two sound units step together under some relation, and that related
    outputs give the CPU the same byte.
  Then for any cartridge and board, any boot ROM, and any two machines whose
  blocks are pairwise related, the netlist's DMG and Ceres's agree, in the sense
  of @forever, on what the CPU sees of the bus, except where the step is a known
  difference.
] <thm-top>

What the CPU sees of the bus is the bytes the blocks answer, the interrupt
flags, the locks on the PPU's memories, and the dot in which mode 3 ends. That
the two CPUs also make the same accesses is a step of the proof, not a part of
the statement.

Lean checks this with no gap in the proof and no axiom but its own three. A
check that runs with every change confirms this for each of the project's
#figure-of("kb.lean.decls") Lean declarations. The theorem's proof uses
#figure-of("kb.lean.top_uses") of them.

The theorem takes matching states and does not say that any exist. We check this
by running: both machines start from power-on and run the boot ROM, and every
relation the theorem asks for, the sound's aside, holds at the boot ROM's third
instruction. The run gives the netlist five values that Ceres has at power-on
and that the chip leaves open or the simulator chooses. This is a test in Rust,
not a theorem.

== What is left out <left-out>

#figure(
  caption: [The main cases the theorem leaves out.],
  table(
    columns: (auto, 1fr),
    align: left,
    table.hline(),
    [*Where*], [*What the theorem does not cover*],
    table.hline(stroke: 0.5pt),
    [Registers],
    [With the LCD on: writes to the bits of LCDC that turn on the objects and
      the window and set the objects' size, and to WY and WX.],
    [Mode 3],
    [Turning the LCD off; a window whose line matches in the middle of drawing;
      a few alignments of scrolling.],
    [Video memory], [An access in mode 3's last dot, or beside an OAM DMA.],
    [OAM],
    [Accesses during the scan, where the chip corrupts OAM in ways that are not
      settled on hardware; an access in mode 3's last dot.],
    [OAM DMA],
    [Beside a line's scan, in part; from video memory in mode 3; a CPU access to
      the bus the DMA is reading.],
    [The CPU],
    [The STOP instruction; a halted CPU whose interrupt request comes and goes
      within an M-cycle, which we believe cannot happen.],
    [Input], [The buttons: the theorem's joypad has none pressed.],
    table.hline(),
  ),
) <leftout-table>

Each of these but the last is a predicate in Lean; the buttons are an input
fixed in the statement. The exact list, with what each needs, is in the
repository's `doc/what-remains.md`.

= Why believe it <believe>

A proof can be correct and worth nothing. Its hypotheses may contradict each
other, its relation may hold of no state, or its exceptions may cover
everything. A model checker reports success in all of these cases. We look for
each.

== Breaking it on purpose

A _planted fault_ is a small patch that puts a plausible bug into Ceres or into
the transcription: a lock that comes a step late (`vram-read-lock-late`), an
interrupt sent to the wrong address (`sm83-stat-vector`), a scan that reads
after the DMA's step instead of before (`scan-read-after-the-dma-step`). Each
names the harness that must fail. There are #figure-of("kb.kani.faults"), and
#figure-of("kb.kani.caught") are caught. A fault is tried again whenever the
patch or the harness's program changes.

Harnesses also carry _covers_, states they must be shown to reach. A harness
that reaches none of its covers is recorded as vacuous, not as verified.

== The day the theorem was empty <empty>

These checks did not catch our worst mistake. The step of the PPU's line had a
known difference for dots of mode 3 whose inputs broke a certain condition, the
_guard_. The condition was written so that it asked only for the guard to be
false. The guard for the first dot of mode 3 is false at every other dot. So
every other dot of drawing, and all the time from there to the next scan,
counted as a known difference whenever the LCD was on. The theorem was true,
every check we had passed, and it said nothing past the first moment a program
drew something. It stayed so for twenty days.

Nothing in the proof can notice this. Each lemma uses only that the known
difference does _not_ hold, and making $K$ larger makes every one of them
easier. We found it by measuring. A probe in the emulator recorded which known
differences each test program met. Its counts did not fit the definitions in
Lean, and reading those showed why. Two smaller mistakes of the same kind came
out with it, and a fourth the next day.

Two rules came of it. A new known difference now comes with a lemma that shows
it _false_ somewhere it should be (`DmgNotK.lean`). And the theorem's reach is
measured, not argued. The first rule is not yet met everywhere: of the known
differences the main theorem uses, #figure-of("kb.differences.unshown_top") have
no such lemma, and the reach probe is what speaks for them.

== How far programs get

The probe runs #figure-of("reach.roms") test programs for 300 frames each.
#figure-of("reach.free") of them (#calc.round(
  100
    * int(figure-of("reach.free"))
    / int(figure-of("reach.roms").replace(",", "")),
)%) meet no known difference it can see. The largest groups of the rest write
one of the registers of @leftout-table with the LCD on (#roms-meeting("kreg")
programs) or execute STOP (#roms-meeting("stop")).

Three cautions. These are test programs, which look for corners; we have not
measured games. The probe watches the emulator alone and does not see every
known difference, so the figure is an upper bound. And every run from power-on
uses the sound hardware, since the boot ROM plays a sound, so for all of them
the theorem rests on its hypothesis about sound.

== Running both

Two more checks run the machines side by side. A _co-simulation_ checks a
block's relation after every step of a concrete run, and is written before the
proof: it shows a wrong relation on a line one can look at, where the solver
gives a state no program may reach. A _lockstep run_ runs Ceres and the whole
transcribed chip on the same program, and compares every access of the CPU. It
is the theorem's claim, tested, and it compares what the CPU does and not
states, so a wrong relation cannot hide a difference from it.

= What it found

*In the emulator.* The proof of the CPU failed for one case: an interrupt whose
return address is pushed onto the interrupt flags' own address. Ceres chose the
interrupt before the push's M-cycle had passed, and the netlist after. No test
program looks at this. The lockstep run found that an object at the right edge
of the screen raised an interrupt a dot early, enough at two scroll positions to
wake a halted CPU an M-cycle too soon. Comparing mode 3's length found 48 of
2,240 lines, with the window at the left edge and objects beside it, that ended
at the wrong dot.

*In the model.* Where a program turns the objects on or off while a line is
drawn, our VHDL and its transcription disagreed with dmg-sim: a few pulses there
last only nanoseconds, and three gates had to be described more closely. The
recordings compared until then had not shown it; one of a program written for
the purpose did. This is the weakness of measured links that @trust returns to.

*In the program's shape.* Code that is hard to prove is often code whose types
say too little. The assumption that the PPU never writes video memory was once a
test. The PPU owned that memory, so nothing prevented it. We moved the memory
out of the PPU and now lend it for each dot by a shared reference, so the
compiler guarantees what the test only sampled, and the assumption is gone from
the theorem. We allow such changes when they keep what the emulator does and
cost little speed. This one makes the default build about 5% slower. How much of
that is the change itself is not settled: with the compiled code aligned alike
in both versions, it ranges from 4% slower to 3% faster.

= What is taken on trust <trust>

Every assumption in the proofs is an entry in a file, with the kind of evidence
behind it (@assumptions). Tags in the code tie each proof to the entries it
uses, so what the main theorem rests on is computed: #figure-of(
  "kb.top.assumptions",
) entries, of which #figure-of("kb.top.open") are open.

#let kinds = (
  ("proved", [a harness or a Lean theorem proves it]),
  ("typed", [Rust's types leave no other way]),
  ("replayed", [a transcription, run against the model's recordings]),
  ("measured", [seen to hold in runs, and shown to fail on a planted fault]),
  ("fact", [a recorded place where Ceres departs from the netlist]),
  ("open", [not known yet, or a case the proofs leave out]),
)
#figure(
  caption: [The proofs' assumptions by kind of evidence.],
  table(
    columns: 3,
    align: (left, right, left),
    table.hline(),
    [*Evidence*], [*Entries*], [*Meaning*],
    table.hline(stroke: 0.5pt),
    ..kinds
      .map(((k, what)) => (k, figure-of("kb.assumptions." + k), what))
      .flatten(),
    table.hline(),
  ),
) <assumptions>

Beyond that list, the result rests on:

- *the netlist*: that it was traced correctly, and that dmg-sim's delays put
  events in the right order. Where two signals race within nanoseconds, the
  simulator's answer is a guess, and it can differ from one chip to another;
- *the transcription*: that our Rust says what the VHDL says, and the VHDL what
  the netlist says, also in states no recording reached;
- *the tools*: Kani, CBMC and the SAT solver; Charon and Aeneas; the Rust
  compiler; and Lean's kernel, the one tool here built on the principle that
  what must be trusted should be small enough to check by reading
  @barendregt2005;
- *the statements*: that the relations, the known differences and the main
  theorem say what this paper claims they do. No tool can check that.

= Related work

Checking the result of a translation, and not the translator, is _translation
validation_ @pnueli1998; our per-block relations are of that kind, between two
programs neither of which was made from the other. Kami @choi2017 proves
hardware designs against specifications by modular refinement in Coq. We share
its aim of composing block proofs, but start from a circuit someone else
designed in the 1980s, and must fit the specification to it. Aeneas @ho2022 is
meant for proving Rust programs in the proof assistant itself. We use it to
carry statements, and leave most reasoning about the Rust to a model checker. A
trial that proved the timer's step in Lean alone succeeded, and showed that
relating hand-written models to the translation costs more work than the proof.

GateBoy @metroboy emulates the same chip at the level of its gates, as read from
the die, which makes the emulator itself close to the netlist, at a cost in
speed. SameBoy @sameboy is the emulator whose structure Ceres's PPU follows, and
Pan Docs @pandocs is the community's reference for the hardware. We know of no
earlier proof that an emulator agrees with its machine's netlist, but we have
not searched systematically.

= What is left

#block(sticky: true)[In the order we expect to do it:]

+ *Register writes with the screen on.* The objects' enable first, which alone
  accounts for #stated("44 ROMs", "/doc/what-remains.md").split(" ").first() of
  the test programs that meet a known difference. Run in lockstep on them, the
  two CPUs make the same accesses; on a program written to look for differences,
  a few lines end a dot apart.
+ *STOP*, which halts the clock itself, and so concerns every block at once.
+ *The pixels.* We prove when a pixel is drawn, not its colour. As the timing is
  proved, what is left is that both sides fetch from the same addresses and mix
  the bytes in the same way.
+ *The sound*, the largest block without a proof. It is transcribed, but not in
  a form a model checker can step.

The theorem we want has no hypothesis but the tools' and the netlist's, and its
known differences are only the questions that a real console has yet to answer.

#bibliography("refs.bib", style: "association-for-computing-machinery")
