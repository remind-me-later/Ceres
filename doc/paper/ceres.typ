// A paper on Ceres's proof against the DMG-CPU B's netlist: its idea as
// mathematics (Part I), then the engineering (Part II). For a reader who knows
// some programming and some logic, and neither the Game Boy nor the
// repository.
//
//   typst compile --root . --ignore-system-fonts doc/paper/ceres.typ \
//     target/paper.pdf
//
// from the repository's root, in `nix develop`, which has the package and the
// fonts it uses; `typst watch` for a preview. style.typ is its look. lib.typ
// reads the numbers, names and code from the sources: a name or an excerpt that
// is gone stops the compile (verify/checks/checks.sh runs it).

#import "@preview/fletcher:0.5.8": diagram, edge, node
#import "lib.typ": *
#import "style.typ": *

// Names of the code, held to the file each is in.
#let compose = name-in.with("/lean/Ceres/Bisim/Compose.lean")
#let feedback = name-in.with("/lean/Ceres/Bisim/Feedback.lean")
#let close = name-in.with("/lean/Ceres/Bisim/Close.lean")
#let timer-if = name-in.with("/lean/Ceres/Bisim/TimerIf.lean")
#let dmgtop = name-in.with("/lean/Sketch/DmgTop.lean")
#let dmgheld = name-in.with("/lean/Sketch/DmgHeld.lean")
#let timer = name-in.with("/ceres-core/src/timing/relation.rs")
#let ghost = name-in.with(
  "/ceres-core/src/ppu/display/background/relation/ghost.rs",
)
#let fact = name-in.with("/verify/knowledge/facts.toml")
#let assumption = name-in.with("/verify/knowledge/assumptions.toml")

// Notation: a step from a state to the next, a failed step, a behaviour, and
// the closed loop of a driver and its blocks.
#let to(over) = $stretch(->, size: #(100% + 1.2em))^(#over)$
#let fails = $bot$
#let beh(s) = $lr(bracket.l.stroked #s bracket.r.stroked)$
#let loop(d, b) = $op("loop")(#d, #b)$
#let out = $op("out")$
#let next = $op("next")$
#let ahead = $op("ahead")$
#let hold = $op("hold")$

// A small cell of the figures that go dot by dot.
#let cell(body, ..args) = table.cell(
  inset: 3pt,
  align: center,
  ..args,
  text(size: 8.5pt, body),
)

// The console as a loop. `strokes` gives a part's frame (cpu, blocks, ppu, apu,
// cartridge, buttons, link, lcd, speaker), none if it names none.
#let console(strokes) = {
  let part(at, key, body, ..args) = node(
    at,
    text(size: 9pt, body),
    width: if at.first() == 1.6 { 4.6cm } else { auto },
    stroke: strokes.at(key, default: none),
    name: label(key),
    ..args,
  )
  diagram(
    spacing: (1.35cm, 0.35cm),
    node-inset: 6pt,
    node-corner-radius: 2pt,
    label-size: 8.5pt,
    part((0, 1.5), "cpu", enclose: ((0, 0), (0, 3)), align(
      center + horizon,
    )[CPU]),
    part((1.6, 0), "cartridge")[cartridge],
    part((1.6, 1), "blocks", align(
      center,
    )[timer, interrupts, serial port, \ joypad, memories, OAM DMA]),
    part((1.6, 2), "ppu")[the PPU's timing],
    part((1.6, 3), "apu")[the sound's status],
    part((3.2, 0.6), "buttons")[buttons],
    part((3.2, 1.35), "link")[link],
    part((3.2, 2), "lcd")[LCD],
    part((3.2, 3), "speaker")[speaker],
    ..("cartridge", "blocks", "ppu", "apu")
      .enumerate()
      .map(((row, name)) => edge(
        (0, row),
        (1.6, row),
        "<->",
        snap-to: (<cpu>, label(name)),
      )),
    edge(<buttons>, <blocks>, "->"),
    edge(<blocks>, <link>, "->", [bits]),
    edge(<ppu>, <lcd>, "->", [colours]),
    edge(<apu>, <speaker>, "->", [levels]),
  )
}

#show: article.with(
  title: "Holding a Game Boy emulator to its chip",
  short: "Holding an emulator to its chip",
  author: "The Ceres project",
  note: [_Draft._ Its code and most of its figures are read from the repository
    each time it is compiled.],
)[
  When is an emulator faithful to its machine? We propose: when nobody outside
  the console can tell the two apart, neither the cartridge, nor the player, nor
  a cable, whatever the program. For the original Game Boy this can be made
  precise, because its chip has been photographed and traced into a netlist.
  This paper is about proving it for Ceres, a Game Boy emulator in Rust. The
  first part is the idea, as mathematics: a console is a feedback loop of
  machines, one step of each can be compared by a model checker, and
  coinduction, checked by a proof assistant, closes the loop and goes on for
  ever. The second part is about what that takes in practice, with a chip that
  is not quite a clocked machine, an emulator that is not shaped like the chip,
  and two tools that do not speak the same language. What we have proved is the
  central part of the definition: the emulator's CPU cannot tell the difference,
  outside a list of named cases, and assuming that the sound hardware agrees. We
  say how we know that this is not empty (once, for the most part, it was),
  account for each step from there to the definition, and argue that the
  definition is worth having for another reason: it is a criterion against which
  an emulator can be made faster.
]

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

First one has to say what "the same" means, and we take the answer from the
people who would notice: an emulator is _faithful_ if nobody outside the console
can tell it from the chip. The cartridge may be any cartridge, so it may do its
best to find a difference.

Such a proof is worth as much as the distance between its two sides. Two
transcriptions of one circuit could be proved equal, and nothing would be
gained. An emulator keeps its distance for a reason: it is there to be fast.
What a proof offers is a criterion. Once "the same behaviour" is defined and
checked, everything else about the program is free to change, and one can look
for a faster one and know when a step has gone too far. We return to that in
@criterion.

This paper describes how far we have come in proving that of Ceres, an emulator
written in Rust. What we have today, stated in @top, is this:

#quote(block: true)[
  Start Ceres's DMG and the netlist's in matching states and run any program on
  both. In every M-cycle, the CPU's unit of time, the two give the CPU the same
  bytes and the same interrupt requests, and end each line's drawing at the same
  moment, up to the first step that is one of a list of named _known
  differences_.
]

That is less than the definition. It takes the sound hardware as a hypothesis,
it says nothing of the pixels' colours or of the sound that comes out, no button
is ever pressed, and it is silent past the first known difference a program
meets. Of the #figure-of("reach.roms") test programs we ran, #figure-of(
  "reach.free",
) met none that we can detect in their first 300 frames.

The paper has two parts, and they are written differently. Part I is
mathematics: machines and the loop they form (@loop), the definition of a
faithful emulator (@faithful), one step of one machine (@step), the theorems
that go from there to the whole console for ever (@forever), and the theorem we
want (@goal). Part II is engineering, and in prose: the chip as we have it
(@chain), what we count as evidence (@evidence), an emulator that is not built
like one (@shape), tools and the seams between them (@tools), the theorem we
have (@top) and why one may believe it (@believe). @gap accounts for every
difference between the two theorems, and @criterion says what the first would be
good for.

A name like `Steps.wire` after a statement's number is its name in Lean, which
checks it, often in a slightly more general form. The proof given here is then a
summary. The other statements of Part I are proved here, on paper, and nowhere
else.

#part("I", "The idea")

= A console is a feedback loop <loop>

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

== Machines
Every part of a console, on the chip or in the emulator, takes something in at
each step and gives something out, and what it gives depends on what it
remembers.

#definition(name: [machine])[
  Let $I$ and $O$ be sets. A _machine_ from $I$ to $O$ is a set $S$ of _states_
  with a _step_
  $ delta : S times I -> (O times S) + {fails}. $
  We write $s to(i\/o) s'$ for $delta(s, i) = (o, s')$. If
  $delta(s, i) = fails$, the step _fails_.
] <def-machine>

A step is determined by the state and the input, and the output may depend on
the input of the same step. Failure stands for a program's panic, and for its
not coming back. The timer is a machine whose input is the CPU's access and
whose output is a byte and perhaps an interrupt request.

What a machine does from a state, for anyone who does not see the state, is a
function from all that goes in to all that comes out. Let $I^omega$ be the
infinite sequences over $I$, and $O^infinity$ the finite and infinite ones over
$O$.

#definition(name: [behaviour])[
  The _behaviour_ of a state $s$ is the function $beh(s) : I^omega ->
  O^infinity$ with
  $
    beh(s)(i dot x) = cases(
      o dot beh(s')(x) & "if" s to(i\/o) s'",",
      epsilon & "if the step fails",
    )
  $
  where $epsilon$ is the empty sequence. The machine _never fails from_ $s$ if
  $beh(s)(x)$ is infinite for every $x$.
] <def-behaviour>

== The loop
@console-loop draws the console. The CPU gives each M-cycle an access; the parts
around it answer with a byte and the interrupt requests; from the answer the CPU
finds its next access. Data goes round.

#figure(
  kind: image,
  caption: [The console as a loop. The arrows that point both ways carry the
    CPU's accesses and their answers; the others go one way.],
  console((
    cpu: 0.5pt,
    blocks: 0.5pt,
    ppu: 0.5pt,
    apu: 0.5pt,
    cartridge: 0.5pt,
  )),
) <console-loop>

#definition(name: [loop])[
  Let $B$ be a machine from $I times X$ to $O$. A _driver_ for it is a set $D$
  of states with two functions, $out : D -> I$ and $next : D times O -> D +
  {fails}$. The _loop_ $loop(D, B)$ is the machine from $X$ to $O$, with states
  $D times S_B$, whose steps are
  $
    (d, b) to(x\/o) (d', b') quad "where" quad
    b to((out(d), x)\/o) b' "and" d' = next(d, o),
  $
  and which fails if either of these does.
] <def-loop>

Here the driver is the CPU, $I$ its accesses, $O$ what the blocks give, and $X$
what comes from outside. The buttons are that source, and the LCD, the speaker
and the link are sinks. The cartridge is neither: it answers the CPU, and what
it answers is the program, so it is a part of the loop.

The PPU and the sound hardware are each cut in two. _When_ the PPU draws is
inside the loop, since a program sees it in a status register, in interrupts,
and in which memory accesses get through. _Which colour_ it draws is outside:
the bytes of a tile never change how long a line takes. Likewise, a program can
read whether a sound channel is still playing, but nothing on this chip reads
back the level it plays at.

This is the picture of the whole proof. Show that two loops agree, and the sinks
can be proved afterwards, each fed by streams that are already known to be
equal. It is an old picture: Kahn gave networks of processes a meaning as
functions on streams @kahn1974, and the same has been done for circuits with
delays and feedback @ghica2016 @ghica2026. We have not proved that Ceres is an
instance of any of these theories, and need only the rules of @forever.

= What it means to be faithful <faithful>

== At the console's edge
The two machines keep different states, so faithfulness must be about what can
be observed, and one has to say by whom. There are three natural places to
stand.

- _At the chip's pins._ This is the strongest claim, and too strong. The pins
  carry pulses shorter than a dot, which no emulator represents and no player
  sees.
- _At the emulator's own interface._ Ceres gives a frontend coloured pixels and
  sound samples at the sound card's rate. But the colours and the filters are
  choices about how to present the machine, and there is nothing on the chip to
  compare them with.
- _At the console's edge_: the cartridge slot, the buttons, the LCD, the speaker
  and the link port. This is where someone outside stands.

We take the last. Memory chips that are outside the DMG-CPU but inside the case
are then internal, and so is everything the CPU reads.

Each output has its own grain. The rule is to observe at the coarsest grain at
which somebody outside could still tell. Anything finer binds the emulator for
nobody's benefit, and anything coarser lets a real difference through.

- _The cartridge_ sees each access: its address, its direction and its byte,
  M-cycle by M-cycle.
- _The LCD_ gets lines: the shades of a line, in order, as the line ends. Dot by
  dot, the two sides are not equal (@ahead), and nobody can see that.
- _The link_ carries the bits that are sent. Ceres has no cable, so nothing
  arrives.
- _The speaker_ gets each channel's level and the registers that mix them,
  before anything analogue. How often to compare them is open: at every step of
  the sound hardware is surely enough, and may be more than anyone can hear. We
  mean to measure how the two sides differ before we decide.

Let $E$ be the set of what can cross the edge in an M-cycle: an access to the
cartridge or none, a line of shades or none, sound levels, and bits on the link.
What has to be gathered over several M-cycles, as a line is, can be kept in a
machine's state until it is complete.

== The definition
A cartridge is hardware too, and may do as it likes with what it is asked. So a
_cartridge_ is any machine from accesses to bytes that never fails, with the
state it starts in, and a _program_ is a cartridge and a boot ROM.

#definition(name: [console])[
  Let $P$ be the set of programs, $X$ that of the buttons' states, and $E$ as
  above. A _console_ $M$ gives, for each $p in P$, a machine $M_p$ from $X$ to
  $E$ and the state it has at power-on, an M-cycle to a step. We write
  $beh(M_p)$ for the behaviour of that state.
] <def-console>

#definition(name: [faithful])[
  A console $C$ is _faithful_ to a console $N$ if $beh(C_p) = beh(N_p)$ for
  every $p in P$.
] <def-faithful>

That is: for every cartridge, every boot ROM and every sequence of button
presses, the two give the same outputs at the edge, for ever. In practice there
are places where the netlist is wrong or nobody knows what is right, and there
nothing should be claimed.

#definition(name: [faithful outside $K$])[
  Let $K$ be a set of pairs of a state of $N$ and an input. Then $C$ is
  _faithful to $N$ outside_ $K$ if, for every $p in P$, $x in X^omega$ and
  $t in NN$: when no step of $N_p$ on $x$ up to step $t$ is in $K$, neither
  machine fails up to $t$, and both give the same outputs up to $t$.
] <def-outside>

The claim ends at the first step in $K$, since after it the two may be in states
that have nothing to do with each other. The set speaks of $N$ alone, which will
matter in @goal.

#proposition[
  + Having the same behaviour for every program is an equivalence relation on
    consoles.
  + If $C$ is faithful to $N$ outside $K$ and $beh(C'_p) = beh(C_p)$ for every
    $p$, then $C'$ is faithful to $N$ outside $K$.
  + Two consoles that are each faithful to $N$ outside $K$ need not have the
    same behaviour.
] <prop-class>

#proof[
  The first is so of any equality of functions. For the second, @def-outside
  speaks of $C$ only through its outputs and whether it fails, and both are in
  $beh(C_p)$. For the third, let $K$ hold every pair: then every console is
  faithful to $N$ outside $K$.
]

By the first, one could speak of the class of all consoles that nobody can tell
apart, and to be faithful is to be in the chip's. By the third, exceptions
destroy that. The second survives them, and it is what makes a proof worth
keeping: a faster $C'$ need only be compared with $C$ (@criterion).

== Stopping first at the CPU <cpu-cut>
Between nothing and the definition we want a place to stop, and we stop at what
the CPU sees: the bytes it reads and the interrupts it is sent. An intermediate
theorem needs a defence, because it says that this much is worth knowing alone.
There are two arguments, one for each direction. For both, let $N_p =
loop(D, B_p)$ and $C_p = loop(D, B'_p)$ be loops with the same CPU $D$, started
in the same state and run on the same buttons, and call what the blocks give the
CPU in an M-cycle its _answer_.

The first is that nothing else comes back.

#proposition(name: [the loop closes at the CPU])[
  If the answers in $N_p$ and $C_p$ are the same in every M-cycle before $t$,
  the CPU makes the same accesses in both up to and including M-cycle $t$.
] <prop-closes>

#proof[
  By induction on $t$. The access is $out(d)$, and the next $d$ is a function of
  $d$ and the answer. So equal states and equal answers give equal accesses and
  equal states.
]

There are smaller loops that do not pass through the CPU: the PPU can affect the
byte the OAM DMA reads from video memory, the DMA writes it into the table of
objects, and the objects change the PPU's timing. But their effect on a program
is still through the answers.

The second is that a cartridge can bring almost any difference out.

#proposition(name: [a difference can be brought out])[
  Let the answers in $N_p$ and $C_p$ first differ in M-cycle $t$. Suppose that
  in M-cycle $t + 1$ both CPUs begin to fetch an instruction whose bytes are in
  the cartridge, with different values in register A; and that, whatever the
  cartridge answers from then on, in the four M-cycles from $t + 1$ no interrupt
  is taken, the bus stays the CPU's, and neither machine fails. Then $C$ is not
  faithful to $N$.
] <prop-exposed>

#proof[
  If the two have made different accesses to the cartridge up to $t$, their
  outputs at the edge differ. Otherwise the cartridge has been asked the same in
  both. Let $kappa'$ be the cartridge that answers those accesses as $p$'s does,
  and the next three reads, whatever their addresses, with `EA`, `00` and `A0`.
  It is a machine, which counts what it has been asked, so it is a cartridge.
  With $kappa'$ in $p$, both consoles do up to $t$ what they did, as they have
  the same answers from it. Both CPUs then execute the instruction
  `LD ($A000),A` and write register A in M-cycle $t + 4$, to an address in the
  cartridge. The two bytes differ, and the cartridge sees them.
]

So a byte that is read into a register can be told, if the program goes on in
the cartridge, and so can one that is moved to A first. As the definition speaks
of every cartridge, agreement at the CPU is nearly a consequence of it. It is
not quite one. The byte can be read and dropped, or the program can stay in RAM
and never go back to the cartridge, and we have no statement that covers all the
cases between.

Other cuts have no such claim. The state in the middle of drawing a line, for
instance, differs between our two machines, and no cartridge can bring it out.

= One machine, one step <step>

The loop is too large to compare at once. We start with one block, and with one
step of it. The example is the timer.

== Two machines with different states
The emulator is not a simulation of the netlist. It is written to be fast and
readable, so its state and its sense of time are its own. The timer shows this
at its smallest. The chip has a counter that advances once an M-cycle, a
register TIMA, and a few flip-flops. When TIMA overflows, the chip loads it
again from TMA an M-cycle later and requests an interrupt. Ceres counts dots,
not M-cycles; it holds two countdowns in place of the flip-flops; and it puts
TMA into TIMA as soon as the overflow happens, answering 0 to a read until the
chip would have loaded it.

To compare them we say when two states _match_: a relation $R$ between the
states of one machine and those of the other. We then ask that a step from
matching states give matching outputs and lead to matching states (@square).

#figure(
  kind: image,
  placement: auto,
  caption: [One step from states that $R$ relates, on related inputs $i$ and
    $j$: the outputs $o$ and $p$ are related, and so are the next states.],
  diagram(
    spacing: (2.6cm, 1.15cm),
    node((0, 0), $n$),
    node((1, 0), $n'$),
    node((0, 1), $c$),
    node((1, 1), $c'$),
    edge((0, 0), (1, 0), "->", $i\/o$),
    edge((0, 1), (1, 1), "->", $j\/p$, label-side: right),
    edge((0, 0), (0, 1), "-", $R$, label-side: right),
    edge((1, 0), (1, 1), "--", $R$, label-side: left),
  ),
) <square>

For the rest of this part, let $N$ be a machine from $I$ to $O$ and $C$ one from
$I'$ to $O'$, with states $S_N$ and $S_C$. Let $R_I subset.eq I times I'$ say
which inputs are related and $R_O subset.eq O times O'$ which outputs are, and
let $K subset.eq S_N times S_C times I times I'$ be the _known differences_, the
steps of which nothing is claimed.

#definition(name: [bisimulation outside $K$], lean: compose("Steps"))[
  A relation $R subset.eq S_N times S_C$ is a _bisimulation outside_ $K$ if,
  whenever $R(n, c)$ and $R_I (i, j)$, either $K(n, c, i, j)$, or there are
  steps
  $ n to(i\/o) n' quad "and" quad c to(j\/p) c' $
  with $R_O (o, p)$ and $R(n', c')$.
] <def-steps>

With $K$ empty and equality for $R_I$ and $R_O$ this is the usual notion
@milner1989, with one addition: neither step may fail. The relation is only a
means. It does not appear in @def-faithful, so any will do, and it needs no
defence.

== The timer's step
In Ceres both $R$ and the claim are ordinary Rust. @related is part of the
timer's relation.

#figure(
  placement: auto,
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
counts dots and the other M-cycles. It then lists the situations a reload of
TIMA can be in, with what each side holds in each.

The step is one Rust function too (@stepfn). Given any two states and any access
of the CPU, it returns `true` if the states do not match. Otherwise it runs both
machines for an M-cycle and returns whether they read the same byte, raised the
same interrupt at the same time, and ended in states that match again. That it
always returns `true` is @def-steps, for this $R$.

#figure(
  caption: [The timer's step, shortened.],
  excerpt(
    "/ceres-core/src/timing/relation.rs",
    "rust",
    ("if !related(&net, &clock) {", "}"),
    (
      "let (net_read, net_irq,",
      "ceres_m_cycle(&mut clock, &mut host, access);",
    ),
    ("same_read(net_read, ceres_read)", "& related(&net, &clock)"),
  ),
) <stepfn>

#proposition(name: [the timer], lean: timer-if("timer_steps"))[
  Let $R$ be the relation of @related. Then $R$ is a bisimulation outside
  $emptyset$ between the netlist's timer and Ceres's.
] <prop-timer>

#proof[
  By a model checker. Kani @vanhattum2022 checks Rust, and is built on CBMC
  @clarke2004. A proof in it, called a _harness_, makes its inputs symbolic, and
  Kani turns the program into a formula that a SAT solver must show has no
  counterexample. The harness for the timer calls #timer("step_agrees") with
  every field of both states free. It takes Kani about
  #verdicts.find(v => v.harness.ends-with("netlist_timer_bisimulation")).seconds
  seconds.
]

The proof covers every pair of matching states, whether or not any program
reaches it. Lean does not check Kani's part: it is a hypothesis of the theorem
there (@tools).

== Known differences <differences>
The timer's $K$ is empty, and it was not always. If the timer ticks while TIMA
is being reloaded, the netlist loses the tick; if TIMA reaches FF by a reload
and ticks at once, the netlist does not notice the overflow. Ceres added the
tick and noticed the overflow, as SameBoy does, and the two cases were the
timer's $K$. No test on a real console has looked at either. Ceres now does what
the netlist does, for the reasons of @evidence, and the exceptions went. We
still record both as _facts_ (#fact("tima-reload-tick") and #fact(
  "tima-reload-unseen-overflow",
)), with the test that would settle each: if a console answers otherwise, the
netlist is wrong there, and $K$ gets them back.

Not every exception can go this way. A known difference is of one of two kinds:

- a _departure_: Ceres follows better evidence than the netlist, or the question
  is open on hardware;
- a case we have not proved yet.

The first kind stays. The second is a list of work to do.

= Closing the loop <forever>

One step says little: a program takes a million of them a second. Going from one
step to all of them, and from one block to the loop, is done in the proof
assistant Lean @demoura2021. How a Rust function gets there is left to @tools.

== For ever
Two states agree if their machines give related outputs now, and lead to states
that agree.

#definition(name: [agreement], lean: compose("Agree"))[
  _Agreement_ outside $K$ is the largest relation $A subset.eq S_N times S_C$
  such that, whenever $A(n, c)$ and $R_I (i, j)$, either $K(n, c, i, j)$, or
  there are steps
  $ n to(i\/o) n' quad "and" quad c to(j\/p) c' $
  with $R_O (o, p)$ and $A(n', c')$.
] <def-agree>

There is a largest one, the union of all the relations with this property. In
Lean it is a coinductive predicate, whose definition refers to itself:

#excerpt(
  "/lean/Ceres/Bisim/Compose.lean",
  "lean",
  ("coinductive Agree", "Agree net cer RI RO K n c"),
)

#theorem(name: [one step is enough], lean: compose("Steps.agree"))[
  If $R$ is a bisimulation outside $K$ and $R(n, c)$, then $n$ and $c$ agree
  outside $K$.
] <thm-agree>

#proof[
  By coinduction. $R$ has the property that defines agreement, and agreement is
  the largest relation that has it, so $R$ is contained in it.
]

The proof takes a line. What is hard is finding $R$. What agreement says of the
machines' runs is this.

#proposition(name: [what agreement says])[
  Let $n$ and $c$ agree outside $K$, and run $N$ from $n$ on $x in I^omega$ and
  $C$ from $c$ on $y in I'^omega$, with $R_I (x_t, y_t)$ for every $t$. Then for
  every $t$, either one of the steps up to $t$ is in $K$, or both machines make
  all of them, with related outputs.
] <prop-runs>

#proof[
  We show by induction that, before step $t$, either a step has been in $K$, or
  both machines have made every step with related outputs and are in states
  $n_t$ and $c_t$ that agree. For $t = 0$ this is the hypothesis. If $n_t$ and
  $c_t$ agree, @def-agree for the inputs $x_t$ and $y_t$ says that step $t$ is
  in $K$, or that both machines make it, with related outputs and into states
  that agree.
]

After the first known difference nothing is said. Before it, neither machine
fails: Ceres's step does not panic. And where there are no known differences,
agreement is having the same behaviour.

#corollary[
  Let $I = I'$ and $O = O'$, let $R_I$ and $R_O$ be equality, and let $K$ be
  empty. Then $n$ and $c$ agree if and only if $beh(n) = beh(c)$ and neither
  machine fails from there.
] <cor-same>

#proof[
  If they agree, @prop-runs with $x = y$ gives the same outputs at every step.
  For the converse, let $R(n, c)$ hold when $beh(n) = beh(c)$ and neither
  machine fails from there. By @thm-agree it is enough that $R$ is a
  bisimulation. Take an input $i$. Neither step fails: let $n$ step to $n'$ with
  output $o$, and $c$ to $c'$ with $p$. For every $x$,
  $ o dot beh(n')(x) = beh(n)(i dot x) = beh(c)(i dot x) = p dot beh(c')(x), $
  so $o = p$ and $beh(n') = beh(c')$, and both sides are infinite.
]

So if two machines are the same, a relation that proves it always exists. This
is the usual relation between bisimulation and behaviour for machines whose next
step is determined @milner1989 @rutten2005. The one the corollary gives is of no
use, since it says nothing of what is in the states. A relation that a solver
can take one step from has to be written down.

== Machines in a row <wiring>
A block's proof takes its inputs as given. In the console they come from other
blocks, as the timer's interrupt goes into the interrupt flags.

#definition(name: [wiring], lean: compose("wire"))[
  Let $A$ be a machine from $I$ to $O_A$, and $B$ one from $I times O_A$ to
  $O_B$. Then $A gt.closed B$ is the machine from $I$ to $O_A times O_B$, with
  states $S_A times S_B$, whose steps are
  $
    (a, b) to(i\/(o, o')) (a', b') quad "where" quad
    a to(i\/o) a' "and" b to((i, o)\/o') b',
  $
  and which fails if either of these does.
] <def-wire>

Write $R_A times R_B$ for the relation that holds of $(n_A, n_B)$ and $(c_A,
  c_B)$ when $R_A (n_A, c_A)$ and $R_B (n_B, c_B)$.

#theorem(name: [wiring], lean: compose("Steps.wire"))[
  Let $R_A$ be a bisimulation outside $K_A$ between $N_A$ and $C_A$, for inputs
  related by $R_I$ and outputs by $R_O$. Let $R_B$ be one outside $K_B$ between
  $N_B$ and $C_B$, for inputs $(i, o)$ and $(j, p)$ with $R_I (i, j)$ and
  $R_O (o,
    p)$. Then $R_A times R_B$ is a bisimulation between $N_A gt.closed N_B$ and
  $C_A
  gt.closed C_B$, outside the steps where $K_A$ holds, or where both first
  machines step and $K_B$ holds on what they give.
] <thm-wire>

#proof[
  Take related states and related inputs $i$ and $j$. Either $K_A$ holds, or the
  first machines step to related states with related outputs $o$ and $p$. Then
  $(i, o)$ and $(j, p)$ are inputs for which $R_B$ is a bisimulation, so either
  $K_B$ holds, or the second machines step too, to related states with related
  outputs.
]

It is an assume-guarantee rule @abadi1993: what $B$ assumes about its input is
what $A$ guarantees about its output, and Lean checks that the two are the same
statement. Other rules of the kind let a block run a step for each item of a
list, as the PPU runs four dots in an M-cycle, or pass through phases, as a line
does.

== The ends together
The last rule joins the blocks to the CPU, whose accesses they take and which
takes their answers.

#theorem(name: [closing], lean: close("Steps.close"))[
  Let $R_B$ be a bisimulation outside $K$ between the machines $N_B$ and $C_B$,
  for related accesses with equal outside inputs, and for related answers. Let
  $D_N$ and $D_C$ be drivers for them, and $R_D$ a relation between their states
  such that, if $R_D (d, e)$, then
  + $out(d)$ and $out(e)$ are related accesses, and
  + for related answers $o$ and $p$, neither $next(d, o)$ nor $next(e, p)$
    fails, and $R_D (next(d, o), next(e, p))$.
  Then $R_D times R_B$ is a bisimulation between $loop(D_N, N_B)$ and $loop(
    D_C,
    C_B
  )$, outside the steps where $K$ holds on the drivers' accesses.
] <thm-close>

#proof[
  Related drivers give related accesses. On those, either $K$ holds or the
  blocks step to related states with related answers. On these the drivers go to
  related states.
]

The two loops have no input left but the buttons. By @thm-agree they agree from
related states, and by @prop-runs they give related outputs for as long as they
meet no known difference.

== A loop needs a delay <delay>
If a block's output depended at once on its own input through the loop, there
might be no answer, or several. A loop makes sense if each way round it passes a
delay, so that what comes back belongs to a later step. This is also what makes
it sound for each part to assume that the others behave: the assumption is only
about the past @mcmillan1999. In @def-loop the delay is the driver's state,
since $out$ depends on $d$ and not on the answer. On the chip, two kinds of
signal go round faster.

The first comes from a block's state. The PPU's locks decide whether the CPU's
access reaches a memory in the same M-cycle in which the PPU reads that memory.
But the locks depend only on where the PPU is, not on what it is about to read,
so they can be given first.

#theorem(name: [feedback from a state], lean: feedback("Steps.feedback"))[
  Let $A$ give an _early_ output, a function of its state alone, let $B$ step on
  $A$'s early output, and let $A$ then step on $B$'s output. Let $R_A$ and $R_B$
  be bisimulations for the two steps, outside $K_A$ and $K_B$, and let states
  related by $R_A$ have related early outputs. Then $R_A times R_B$ is a
  bisimulation between the two loops, outside the steps where $K_B$ holds on the
  early outputs, or where both $B$s step and $K_A$ holds on what they give.
] <thm-feedback>

#proof[
  As for @thm-wire, in the order: the early outputs, $B$'s step, $A$'s step.
]

The second comes from the CPU's _next_ access. Some register writes reach
Ceres's PPU slightly before the CPU's access, so they land in the M-cycle before
it as the proofs cut time (@time). A step of the blocks then needs a part of the
next access, which the CPU decides from what this step gives it. We break the
circle with a probe.

#definition(name: [closing with a probe], lean: close("closeAhead"))[
  Let the blocks also take the early part of the next access, $ahead(i)$ for an
  access $i$, or $hold$ if there is none. From a driver's state $d$ and blocks'
  state $b$, a step of the loop is:
  + the _probe_: step the blocks from $b$ on $out(d)$ and $hold$, let $o_0$ be
    their answer, drop the state they reach, and let $d_0 = next(d, o_0)$;
  + the real step: step them from $b$ on $out(d)$ and $ahead(out(d_0))$, to $b'$
    with the answer $o$, and let $d' = next(d, o)$.
] <def-probe>

#theorem(name: [closing with a probe], lean: close("Steps.closeAhead"))[
  In @thm-close, let the early parts of related accesses be related, and $hold$
  to $hold$. Then $R_D times R_B$ is a bisimulation between the two loops closed
  with a probe, outside the steps where $K$ holds in the probe or in the real
  step.
] <thm-probe>

#proof[
  The blocks' bisimulation applies to the probe, which gives related $d_0$ and
  $e_0$, hence related early parts, and then to the real step.
]

#remark[
  This compares two machines with probes. They are the machines we mean only if
  the probe guessed right: if $ahead(out(d_0)) = ahead(out(d'))$, so that what
  the probe leaves out cannot change the CPU's next write. We have proved the
  CPU's half of that. The blocks' half is still an open assumption (#assumption(
    "next-access-from-reads",
  )). This is a place where we have not shown that the loop has its delay.
] <rem-probe>

= The theorem we want <goal>

Let $N$ be the console whose chip is the netlist, and $C$ the one that is Ceres.

#goal(name: [Ceres is faithful to the DMG])[
  $C$ is faithful to $N$ outside $K_0$, for a listed set $K_0$ of steps of the
  netlist.
] <thm-goal>

_This is not what we have proved._ @top gives that. But the last section says
what would be enough.

#proposition[
  For each program $p$, let $R_p$ be a bisimulation between $N_p$ and $C_p$, for
  equal buttons and equal outputs, outside the steps $(n, c, x, y)$ with $(n, x)
  in K_0$. If $R_p$ holds of the two states at power-on for every $p$, then $C$
  is faithful to $N$ outside $K_0$.
] <prop-enough>

#proof[
  By @thm-agree the states at power-on agree. Run both on $x in X^omega$. If no
  step of $N_p$ up to $t$ is in $K_0$, then by @prop-runs both machines make all
  of them, with equal outputs. This is @def-outside.
]

Two things about the goal are worth noticing. It mentions no relation and no
coinduction, nor what the CPU reads. A reader needs to know what comes out of a
Game Boy, and nothing of our proof.

And its exceptions speak of the chip alone. An exception is a fact about the
hardware: a place where the netlist is known or suspected to be wrong, or where
nobody knows. The list should be readable without knowing Ceres, and should not
change when Ceres is rewritten. If it were empty, Ceres would be a member of the
chip's class (@prop-class), one that is quick to run and pleasant to read.

#part("II", "The engineering")

= The chip we have <chain>

The first part spoke of the chip as if it were a machine in the sense of
@def-machine and we had it. Neither is quite true.

== From photographs to Rust
@layers shows the layers between the chip and Ceres. Each is held to the one
above it, which is more trusted, by a different kind of evidence.

#let layer(row, name, what) = node(
  (0, row),
  align(center)[#name \ #text(size: 9pt, what)],
)
#let held(row, how, kind) = edge(
  (0, row + 1),
  (0, row),
  "->",
  text(size: 9pt)[#how, \ _#kind _],
  label-side: right,
)
#figure(
  kind: image,
  placement: auto,
  caption: [The layers, the most trusted first. Each arrow points from a layer
    to the one that checks it.],
  diagram(
    spacing: (1cm, 1.15cm),
    node-inset: 4pt,
    layer(0)[The chip][the DMG-CPU B, photographed],
    held(0)[traced from the photographs, delays fitted to one chip][taken as
      given],
    layer(1)[dmg-sim][the netlist, simulated gate by gate],
    held(1)[recorded signals compared, phase by phase][measured],
    layer(2)[The readable model][VHDL written block by block to be read],
    held(2)[the model's traces replayed through the Rust][replayed],
    layer(3)[The transcription][`ceres-netlist`: the same blocks in Rust],
    held(3)[one step, from every pair of matching states][proved by Kani],
    layer(4)[Ceres, one step at a time][the emulator's own Rust functions],
    held(4)[all steps, all blocks together][proved in Lean],
    layer(5)[The whole machine][the theorem of @top],
  ),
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

== From nanoseconds to half dots <races>
A chip has no steps. It has gates, each a few nanoseconds late, and signals that
race each other. Our proofs see none of that. For them the netlist is a function
that takes a half dot to the next, with every signal settled.

This is sound where signals settle well before the next edge of the clock, and
most of this chip is built that way: then no delay matters. Where a result does
depend on which of two signals comes first, the readable model says so with a
delay, and a list records why we believe the outcome. There are two kinds.

- In an _order race_, any delays that keep the same order give the same result.
  The model has #figure-of("kb.races.order").
- In a _width race_, a pulse of almost no width decides, and real chips may
  differ from one another. The model has #figure-of("kb.races.width"). We take
  the outcome of dmg-sim and record which facts rest on it.

So delays do not make the proofs harder. They are dealt with before the proofs
begin, which moves the difficulty into what is trusted. _The proof is about a
clocked machine; that the chip behaves as one is an assumption_, checked by
simulation and by listing the places where it nearly fails. The list is checked
for completeness against our model's delays and its pulses of under 10 ns, not
against every wire of the die.

The chip's known bugs cost even less. A netlist does not know which of its
behaviours are bugs, and the timer's odd reload (@differences) is some more
cases in a relation, not another way of reasoning. A bug is a departure from the
documentation, and we do not compare with the documentation.

== What the netlist cannot say <unknown>
Some behaviour is not digital. When the CPU touches the table of objects during
the scan, the memory's cells are themselves corrupted. The simulator's memories
are simplified and do not do this, so there is nothing to prove against, and
such accesses are exceptions.

And some chips have no netlist. The Game Boy Color's has been photographed too,
but no netlist traced from it is public. We have a model of it, made from the
DMG's by changing what tests and other emulators say is different. A proof
against that model would be a proof against our own inferences, so this paper is
about the DMG alone.

= What we know, and how <evidence>

A claim about the hardware is worth what stands behind it, and what stands
behind ours is of very different kinds. This section says what kinds of
statement we keep, how they rest on each other, and which of them wins when they
disagree.

== What there is
What is in doubt about the hardware, and what the proofs take as given, is
written down as entries with names, of a few kinds (@ontology).

#figure(
  kind: image,
  caption: [The kinds of statement, and how they rest on each other. A departure
    is the known difference that is also a fact.],
  diagram(
    spacing: (2.1cm, 1.15cm),
    node-inset: 6pt,
    label-size: 8.5pt,
    node((0, 0), name: <o-theorem>)[theorem],
    node((1, 0), name: <o-difference>)[known difference],
    node((0, 1), name: <o-assumption>)[assumption],
    node((1, 1), name: <o-fact>)[fact],
    node((2, 0.5), name: <o-race>)[race],
    node((0, 2), name: <o-harness>)[harness],
    node((1, 2), name: <o-test>)[test on a console],
    node((2, 1.5), name: <o-question>)[open question],
    edge(<o-theorem>, <o-difference>, "->", [is silent on]),
    edge(
      <o-theorem>,
      <o-assumption>,
      "->",
      [takes as given],
      label-side: right,
    ),
    edge(<o-harness>, <o-assumption>, "->", [proves], label-side: left),
    edge(<o-assumption>, <o-fact>, "->", [may rest on]),
    edge(<o-difference>, <o-fact>, "->", [may be], label-side: left),
    edge(<o-fact>, <o-race>, "->", [may hang on], label-side: left),
    edge(<o-fact>, <o-question>, "->", [may leave], label-side: right),
    edge(<o-fact>, <o-test>, "->", [may be shown by], label-side: right),
  ),
) <ontology>

- A _fact_ is a behaviour of the hardware that is not simply known: the evidence
  is missing or contradictory, or Ceres departs from the netlist, or the outcome
  hangs on a race. What all our sources agree on is not listed.
- A _race_ is a place where the outcome hangs on which of two signals comes
  first (@races).
- An _open question_ is what one would have to ask a real console to settle a
  fact, with the equipment it takes.
- An _assumption_ is what a proof takes as given, with its evidence. A harness
  may prove it, and it may rest on other assumptions or on a fact.
- A _known difference_ is a case on which a theorem is silent (@differences).

The links are written where they arise, as tags in the code and fields in the
files, and a program follows them to the end. An assumption is no stronger than
what it rests on in turn: a harness that proves one brings in all that the
harness takes as given. #assumptions.values().filter(a => "rests_on" in a).len()
of the #assumptions.len() assumptions name others in this way. What the main
theorem rests on is therefore computed, not remembered: #figure-of(
  "kb.top.assumptions",
) entries, of which #figure-of("kb.top.open") are open.

== The pyramid
What do we believe about the chip, and why? @pyramid ranks the sources. The
higher one is, the more its answer is worth, and the fewer questions it answers.
The picture is borrowed from medicine, which ranks kinds of study this way.

#figure(
  kind: image,
  caption: [The sources about the hardware, the strongest first, and what limits
    each.],
  pyramid(
    (
      [A test run on a real console],
      [one unit, seen from outside, where somebody looked],
    ),
    (
      [The netlist's cells and wires],
      [the DMG alone; nothing that is not digital],
    ),
    ([The netlist's delays], [estimates, fitted to one chip]),
    (
      [Other emulators and documentation],
      [mostly inferred from tests, and from each other],
    ),
    ([Nothing], [Ceres does something, and the question is open]),
  ),
) <pyramid>

_A console_ is the thing itself, so what it does is right by definition. But a
test sees only what a program can see, on the unit it was run on. And two units
can differ. In one of our facts (#fact("bg-enable-change-column-0")) the
pictures of two DMGs disagree, and the netlist, a DMG-CPU B, is further from the
one known to be a B.

_The netlist_ answers for every state, also those that no test has thought of,
which is why the proofs are about it. We treat it as two sources. That a cell is
there and is wired to another was read from photographs, and we trust it. How
late each cell is was not, so we trust the delays only where any that keep the
signals' order would do. Elsewhere their answer is a guess, and is recorded as
one.

_Other emulators_ know about chips that no netlist describes, and about much
that programs depend on. But when two of them agree they may have read the same
page, so agreement among them is weak evidence. SameBoy is the source of much of
Ceres, which makes its agreement with Ceres weaker still.

The ranking is a first guess, not a verdict. In medicine it is criticised
because the kind of a study is a poor stand-in for how good that study is
@murad2016, and it can mislead here too. A CPU that reads the addresses past the
end of OAM gets FF from the netlist and 00 from Ceres, as from SameBoy and the
documentation (#fact("unusable-area-reads")). The netlist's FF comes from its
simplified memory, where nothing drives the wires, and that is the part of it we
trust least. So we ask what an answer rests on, and not only who gives it.

== When sources disagree
The rule is that none wins silently. A test on a console overrules the netlist,
and the netlist overrules another emulator, but the disagreement is written down
as a fact. A check that runs with every change holds the list to two conditions:
where Ceres departs from the netlist, a test on a console or an open question
must be named; and where Ceres fails such a test, an open question must be.

@standing counts the #dmg-facts.len() facts about the DMG by where Ceres stands.

#let standing(netlist) = ("same", "differs", "none").map(h => str(
  dmg-facts.filter(f => f.netlist == netlist and f.hardware == h).len(),
))
#figure(
  caption: [The facts about the DMG: what the netlist does, and what tests on
    consoles show, each against what Ceres does.],
  table(
    columns: 4,
    align: (left, right, right, right),
    table.hline(),
    [], table.cell(colspan: 3, align: center)[Tests on consoles],
    table.hline(start: 1, stroke: 0.5pt),
    [The netlist], [agree], [disagree], [none looked],
    table.hline(stroke: 0.5pt),
    [does what Ceres does], ..standing("same"),
    [does something else], ..standing("differs"),
    [cannot say], ..standing("silent"),
    table.hline(),
  ),
) <standing>

The middle row is the interesting one. In #standing("differs").first() cases
Ceres departs from the netlist because a console does, as the pyramid asks. In
#standing("differs").last() nobody has tested. There were ten, and in four of
them, the timer's two (@differences) among them, the netlist's answer hangs on
its wiring, and at most on which of two signals comes first, so Ceres now
follows it. Of those left,

- in two we would follow it, and have not yet: what a fetch reads while an OAM
  DMA reads video memory, where we know only part of what the chip does, and the
  window at the left edge when SCX is written as it starts;
- in three its answer hangs on its simplified memories or on when a latch
  closes, so we wait for a console;
- one is not a behaviour of Ceres at all: the order of the signals on the
  cartridge's pins within an M-cycle.

#let asked = dmg-facts.filter(f => "open" in f)
#let consoles-only = asked.filter(f => f.needs.all(n => (
  n == "flash-cart" or n.starts-with("dmg-") or n.starts-with("cgb-")
)))
Most open questions need little equipment. Of the facts in the table,
#asked.len() leave one, and #consoles-only.len() of those need no more than a
cartridge one can write to and the consoles to run it on. The others need a
camera, a logic analyser or an oscilloscope, or several units of one model.

== How strong a claim is
The pyramid ranks what we know of the chip. The proofs need a second ranking, of
how well a claim has been checked, whatever it is about. @assumptions gives the
kinds of evidence an assumption can have. What sets them apart is how many cases
each covers.

#let kinds = (
  ("proved", [every state and input: a harness or a Lean theorem shows it]),
  ("typed", [every state: Rust's types leave no other way]),
  ("replayed", [every step of the recorded runs of the model]),
  ("measured", [some runs, by a check shown to fail on a planted fault]),
  ("fact", [none: Ceres is known to depart from the netlist here]),
  ("open", [none: not known yet, or a case the proofs leave out]),
)
#figure(
  caption: [The proofs' assumptions by kind of evidence.],
  table(
    columns: 3,
    align: (left, right, left),
    table.hline(),
    [Evidence], [Entries], [What it covers],
    table.hline(stroke: 0.5pt),
    ..kinds
      .map(((k, what)) => (k, figure-of("kb.assumptions." + k), what))
      .flatten(),
    table.hline(),
  ),
) <assumptions>

The two rankings meet in one place. A proof can be as strong as one likes, and
what it says of the chip is still no stronger than the netlist. The step from
the netlist to the chip is not a claim that any proof can check.

At the bottom of both is what only a person can judge: what the words mean, what
is claimed, and what is taken from outside. We try to keep that part small and
marked as such. The aim is the one behind proof assistants, whose kernels are
small so that a person can check them @barendregt2005.

= An emulator is not a circuit <shape>

Ceres is not written as the chip is built. It is meant to be fast and to be
read, and an emulator that copied the circuit would be easier to prove, slower,
and harder to read. This choice costs the proof more than anything the hardware
does, and it is also the point of having one: a proof about a copy of the
circuit would say little. The two sides differ in when things happen, in what
they remember, and in what they take as one step.

== Where to cut time <time>
The two machines must be cut into M-cycles at matching moments, and the
netlist's own M-cycle, from A to H, does not start where Ceres's does. Ceres
makes the CPU's access first and then lets four dots pass. On the chip, an
access takes effect around the middle of the M-cycle. So we cut the netlist's
M-cycle at the start of phase E (@cut).

#figure(
  kind: image,
  caption: [An M-cycle as the proofs cut it. Ceres's access comes at the bar;
    its dots are numbered from 0. The timer's interrupt rises at the netlist's
    A, in Ceres's dot 2.],
  table(
    columns: (auto,) + (1fr,) * 12,
    stroke: 0.4pt,
    cell[netlist],
    ..("C", "D").map(cell),
    table.vline(stroke: 1.4pt),
    ..("E", "F", "G", "H").map(cell),
    cell[*A*],
    ..("B", "C", "D").map(cell),
    table.vline(stroke: 1.4pt),
    ..("E", "F").map(cell),
    cell[Ceres],
    cell(colspan: 2)[dot 3],
    ..range(4).map(d => cell(colspan: 2, if d == 2 [*dot #d*] else [dot #d])),
    cell(colspan: 2)[dot 0],
  ),
) <cut>

Where each event falls on this grid is a _mapping_. Most mappings are measured:
we ran both machines and compared when the same event happened. They are among
the assumptions of @assumptions.

== When one side runs ahead <ahead>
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
#let draws = cell(sym.bullet)
#let waits = cell(sym.dash.en)
#figure(
  kind: image,
  caption: [An object's fetch at its shortest, a column a dot: a pixel is pushed
    (#sym.bullet) or the pipeline waits (#sym.dash.en). Ceres stops at dot 2 and
    pushes the object at dot 8. The netlist does each two dots later, and ends
    level with Ceres again.],
  table(
    columns: (auto,) + (1fr,) * dots,
    stroke: 0.4pt,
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
Ceres's state $c$ and the ghost $g$ we compute the state the netlist's pipeline
_must_ be in, and the relation says that it is in it:

$
  R(n, (c, g)) quad <==> quad "shape"(c, g) and n = "expected"(c, g, n_"carried")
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

- _Splitting._ Mode 3’s claim is cut by what Ceres's drawing loop is waiting for
  and by what the window is doing, a harness each. One more harness proves that
  the cases together are all the cases.
- _Asking about one object at a time._ Both sides must hold the same objects at
  every position. The harness checks one position, chosen by the solver. As the
  choice is arbitrary, the claim holds at all of them, and Lean draws that
  conclusion (#name-in(
    "/lean/Ceres/Bisim/ObjectsAt.lean",
    "objects_agree_iff",
  )).

Comparing a machine that has work in flight with one that has not is a known
problem for pipelined processors. Burch and Dill let the pipeline finish what it
holds, and compare then @burch1994. We go the other way, and compute what the
pipeline must be holding.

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

= The tools and their seams <tools>

Two tools divide the proof, a third carries statements between them, and the
emulator the user runs is more than what either of them sees. Each boundary has
to be crossed by something.

== From Rust to Lean
Lean cannot read Rust. Charon @ho2025 and Aeneas @ho2022 translate the same Rust
functions that Kani checks into Lean functions, which return either a value or a
failure, such as an overflow or an index out of range. What Kani proves becomes
a hypothesis about the translated function:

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

The translation also has its say in how the Rust is written. Aeneas does not
model all of Rust's library, so the functions it takes compare `Option`s by
hand, for instance, and avoid some shorter forms. The checked functions are the
emulator's own, so a few of these marks are in the emulator too.

== From the drawing loop to the emulator <glue>
The relation of @ahead is about the loop that draws a line's pixels, with its
memory reads replaced by arbitrary bytes. What runs in Ceres is the whole PPU: a
state machine that calls the loop, updates locks and status bits, and writes
pixels. A second family of harnesses, the _glue_, proves that a dot of the real
PPU does to the loop exactly what a dot of the loop alone does, and that it
leaves everything the relation depends on in place. There is one such family for
each part of a line.

This is the frame problem of program verification, showing what a step does
_not_ change, and it is expensive. @cost shows the solver's time by part: the
glue takes more than mode 3’s agreement with the netlist does.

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
    [Part], [Harnesses], [Seconds],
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

A solver also has a size it can take. The largest harness needs #calc.round(
  calc.max(..verdicts.map(v => v.mib)) / 1024,
  digits: 1,
) GB of memory, and proofs are cut into cases to stay within what the machine
has.

= The theorem we have <top>

== The statement
Put together, the blocks are the CPU, the timer, the interrupt flags, the serial
port, the joypad, the OAM DMA, the PPU with its two memories, and the bus side:
high memory, the boot ROM and the external bus, with any cartridge on it.

#theorem(name: [the DMG at the CPU], lean: dmgtop("dmg_agrees_cpu_map"))[
  Assume
  + what the Kani harnesses prove, as statements about the translated functions;
  + that there is a bisimulation, outside some known differences, between the
    two sound units, and that related outputs give the CPU the same byte.

  Then for any cartridge and board, any boot ROM, and any two machines whose
  blocks are pairwise related and whose video registers are held as an M-cycle
  leaves them, the netlist's DMG and Ceres's agree (@def-agree),
  with related outputs those in which the CPU sees the same of the bus, outside
  the known differences.
] <thm-top>

#proof[
  In outline. The assumptions give each block its bisimulation, as in
  @prop-timer. The blocks are wired by @thm-wire, and the PPU to its memories by
  @thm-feedback; @thm-probe closes them with the CPU; and @thm-agree goes on for
  ever.
]

What the CPU sees of the bus is the bytes the blocks answer, the interrupt
flags, the locks on the PPU's memories, and the dot in which mode 3 ends. That
the two CPUs also make the same accesses is a step of the proof, not yet a part
of the statement.

Lean checks this with no gap in the proof and no axiom but its own three. A
check that runs with every change confirms this for each of the project's
#figure-of("kb.lean.decls") Lean declarations. The theorem's proof uses
#figure-of("kb.lean.top_uses") of them.

Held means that the netlist's own copies of the PPU's registers, which it takes
only while the CPU writes them, have the registers' values as an M-cycle starts
(#dmgheld("LineHeld")). The relation between the blocks does not say this, and a
line of the picture needs it: the copies are what the line starts from.

The theorem takes matching states and does not say that any exist. We check this
by running: both machines start from power-on and run the boot ROM, and every
relation the theorem asks for, the sound's aside, holds at the boot ROM's third
instruction, and the registers are held. The run gives the netlist six values
that Ceres has at power-on and that the chip leaves open or the simulator
chooses. This is a test in Rust, not a theorem.

@status draws the same console as @console-loop, by what the theorem says of
each part.

#figure(
  kind: image,
  caption: [What is proved, outside the known differences (solid frame), what is
    assumed (dashed) and what is not compared (no frame). The cartridge is any,
    and the same on both sides.],
  console((
    cpu: 0.8pt,
    blocks: 0.8pt,
    ppu: 0.8pt,
    apu: (thickness: 0.8pt, dash: "dashed"),
    cartridge: 0.8pt,
  )),
) <status>

== What is left out <left-out>
@leftout-table lists the main cases that the known differences cover.

#figure(
  caption: [The main cases the theorem leaves out.],
  table(
    columns: (auto, 1fr),
    align: left,
    table.hline(),
    [Where], [What the theorem does not cover],
    table.hline(stroke: 0.5pt),
    [Registers],
    [With the LCD on: a change of the objects' size; and in mode 3 one of the
      window's bit, WY or WX, and of the objects' bit near an object.],
    [Mode 3],
    [Turning the LCD off; a window whose line matches in the middle of drawing,
      or turned off in a frame that had matched it; a few alignments of
      scrolling.],
    [Video memory], [An access in mode 3’s last dot, or beside an OAM DMA.],
    [OAM],
    [Accesses during the scan, where the chip corrupts OAM in ways that are not
      settled on hardware; an access in mode 3’s last dot.],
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

Most of these are owed: cases we expect to prove. A few are questions about the
hardware, as the corruption of OAM is, and those would stay in the goal's list.
Some of the predicates speak of Ceres's state and not only of the chip's, which
the goal does not allow.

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

== The days the theorem was empty <empty>
These checks did not catch our two worst mistakes. The first was in an exception. The step of the PPU's line had a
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

The second mistake was in a hypothesis, and the measurements could not show it.
The theorem assumed two mappings, seen in every run we had: that where the scan
ends, the two sides are ready for the first dot of mode 3. Ready means, among
other things, that the netlist's clock input was low in the step before. The
hypothesis did not say where that came from. It claimed it of every state in
which the scan had ended, and such a state stays one if its clock input is set.
So one scan that ends, anywhere, contradicts the hypothesis, which Lean confirms
in a few lines. A theorem with a false hypothesis says nothing, and ours had
carried this one since the PPU's line went into it.

The measurements were right, and did not help: they were of states that a machine
reaches, and the hypothesis was about all states. The two mappings are gone. A
line that is not ready to start mode 3 became a known difference, which could be
narrowed: the scan's end is now proved to leave the two sides ready wherever the
registers and the netlist's latches of them agree. The rule that came of it is
that a measured fact enters the theorem as a known difference or as part of the
relation, and not as a hypothesis.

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

== What is taken on trust <trust>
The proofs' assumptions are listed, each with its evidence (@assumptions).
Beyond that list, the result rests on:

- _the netlist_: that it was traced correctly, and that dmg-sim's delays put
  events in the right order. Where two signals race within nanoseconds, the
  simulator's answer is a guess, and it can differ from one chip to another;
- _the transcription_: that our Rust says what the VHDL says, and the VHDL what
  the netlist says, also in states no recording reached;
- _the tools_: Kani, CBMC and the SAT solver; Charon and Aeneas; the Rust
  compiler; and Lean's kernel, the one tool here built on the principle that
  what must be trusted should be small enough to check by reading
  @barendregt2005;
- _the statements_: that the relations, the known differences and the main
  theorem say what this paper claims they do. No tool can check that.

= What it found

_In the emulator._ The proof of the CPU failed for one case: an interrupt whose
return address is pushed onto the interrupt flags' own address. Ceres chose the
interrupt before the push's M-cycle had passed, and the netlist after. No test
program looks at this. The lockstep run found that an object at the right edge
of the screen raised an interrupt a dot early, enough at two scroll positions to
wake a halted CPU an M-cycle too soon. Comparing mode 3’s length found 48 of
2,240 lines, with the window at the left edge and objects beside it, that ended
at the wrong dot.

_In the model._ Where a program turns the objects on or off while a line is
drawn, our VHDL and its transcription disagreed with dmg-sim: a few pulses there
last only nanoseconds, and three gates had to be described more closely. The
recordings compared until then had not shown it; one of a program written for
the purpose did. This is the weakness of measured links (@trust).

_In the program's shape._ Code that is hard to prove is often code whose types
say too little. The assumption that the PPU never writes video memory was once a
test. The PPU owned that memory, so nothing prevented it. We moved the memory
out of the PPU and now lend it for each dot by a shared reference, so the
compiler guarantees what the test only sampled, and the assumption is gone from
the theorem. We allow such changes when they keep what the emulator does and
cost little speed. This one makes the default build about 5% slower. How much of
that is the change itself is not settled: with the compiled code aligned alike
in both versions, it ranges from 4% slower to 3% faster.

= From one to the other <gap>

@gap-table sets the goal of @goal beside the theorem of @top.

#figure(
  placement: auto,
  caption: [What the goal asks for, and where we are.],
  table(
    columns: (auto, 1fr),
    align: left,
    table.hline(),
    [The goal asks for], [Today],
    table.hline(stroke: 0.5pt),
    [Accesses to the cartridge],
    [The CPU's are equal within the proof, and not yet in the statement.],
    [Lines of pixels],
    [Only when they are drawn. What is left is that both sides fetch from the
      same addresses, and mix the bytes in the same way.],
    [Sound levels], [Not compared.],
    [The sound's status],
    [Assumed. It is in the loop, so the CPU's result rests on it. The hardware
      is transcribed, but not in a form a model checker can step.],
    [Bits on the link],
    [The port's registers and interrupt are proved, the bits sent are not in the
      statement.],
    [Any buttons], [None is pressed.],
    [From power-on],
    [From matching states, which a test finds at the boot ROM's third
      instruction.],
    [Exceptions about the chip alone],
    [A longer list, most of it cases not yet proved.],
    table.hline(),
  ),
) <gap-table>

What stands between the two is of three kinds, and they do not go away in the
same way.

_Chosen._ Ceres is not shaped like the chip. @shape is the price of that, and
@criterion what it is for.

_Owed._ Most of the table is work. We expect to begin with the register writes
with the LCD on. The objects' enable alone accounts for #(
  stated("44 ROMs", "/doc/what-remains.md").split(" ").first()
) of the test programs that meet a known difference. Run in lockstep on them,
the two CPUs make the same accesses; on a program written to look for
differences, a few lines end a dot apart. Then come STOP, which halts the clock
and so concerns every block at once, the pixels, and the sound, which is the
largest. Comparing pixels will at first bring in new exceptions: a palette
written while a line is drawn changes nothing the CPU sees, and does change the
picture. Better tools would shorten the list of what is trusted, above all one
that let Lean check what Kani found.

_Unknown._ Which way a race of almost no width goes, what a corrupted memory
holds, what the Game Boy Color's chip does: no proof can settle these. They need
a die traced or a test run on a real console. When the rest is done, this is
what will be left, and the way to a better theorem will be better evidence about
the hardware.

// TODO: ceres's speed beside SameBoy's and Gambatte's, once the benchmark that
// CONTRIBUTING.md plans (after bench.sh) exists.
= A criterion to optimize against <criterion>

Suppose the goal were proved. What would it be good for? Ceres would be no
better an emulator the day after. But it would be a different thing to change.

An optimization of an emulator is a bet that nobody will notice. One skips dots
in which nothing seems to happen, draws a line at once and not pixel by pixel,
or lets the timer run behind until somebody reads it. Each is right except in
some corner, and today the corners are found by test programs, if one happens to
look. With a criterion the question has an answer: the change is allowed if the
behaviour at the console's edge is the same, and the checker, not the test
programs, says whether it is. This is why the definition of @faithful looks from
so far outside. It says nothing about dots, states or the order of work within a
line, so it leaves all of that to whoever wants to make the emulator faster, on
whatever machine it is to run.

_The first proof should be the most expensive._ It has to cross from the circuit
to a program. A faster version need not cross again. It can be compared with the
Ceres already proved, one program with another, both cutting time in the same
way, and if their behaviour is exactly the same, then what is proved of the
first holds of the second. It is translation validation @pnueli1998, with an
optimization, made by a person or by a machine, in the place of the compiler's
pass, and @prop-class says why it is enough. It also gives a second reason why
the exceptions should speak of the chip alone (@goal): one that speaks of
Ceres's state has to be stated again for each new Ceres.

_This is a hope, and not yet a result._ So far the proof has changed Ceres to
make it easier to prove, on the condition that it stays about as fast, and not
to make it faster. No optimization has been found or justified with it. Three
things stand in the way.

- What we check today is stricter than the criterion. The theorem of @top
  compares every M-cycle, and the relations under it go dot by dot. An emulator
  that draws a line at once would be faithful, and our present relations would
  not fit it.
- A change to Ceres now costs the proofs of every block it touches: all of
  Kani's take #calc.round(verdicts.map(v => v.seconds).sum() / 3600, digits: 1)
  hours of computing, and a new relation takes a person much longer. A search
  that tries many variants needs a check that takes minutes. Until there is one,
  a hash of the picture and the sound over the test programs does that work, and
  it is a test.
- The criterion reaches as far as the tools do. They read Rust. Vector
  instructions, or machine code that the emulator generates as it runs, are
  outside, and there the definition still holds but we have nothing that checks
  it.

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

The picture of @loop has a long history. Beside Kahn's networks @kahn1974,
Ghica, Jung, Kaye and Sprunger treat digital circuits as diagrams that can be
composed and fed back, up to what is observable at their inputs and outputs
@ghica2016 @ghica2026. The nearest to our rules for closing the loop is
reasoning that is circular in appearance and sound because time passes
@abadi1993 @mcmillan1999. Our parts agree only up to a known difference, and we
do not know of a treatment of feedback with that built in, though we have not
searched for one systematically.

GateBoy @metroboy emulates the same chip at the level of its gates, as read from
the die, which makes the emulator itself close to the netlist, at a cost in
speed. SameBoy @sameboy is the emulator whose structure Ceres's PPU follows, and
Pan Docs @pandocs is the community's reference for the hardware. We know of no
earlier proof that an emulator agrees with its machine's netlist, but we have
not searched systematically.

#bibliography("refs.bib")

