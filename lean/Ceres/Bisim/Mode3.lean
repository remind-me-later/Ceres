import Ceres.Bisim.Feedback
import Ceres.Bisim.ObjectsAt
import Ceres.Gen.Funs
open Aeneas Aeneas.Std Result ceres_core.bisim

/-!
# Mode 3, a dot at a time

Kani proves ceres's mode 3 loop against the netlist's pixel pipeline a dot
at a time (`ceres-core/src/ppu/display/background/relation/mod.rs`,
`step_agrees`; the dot harnesses of `background/bisim.rs`): from every
pair `related` matches, with a ghost `g` of the objects' history, a dot
with any SCX in the mixer, any tiles the PPU's reads leave in the fetcher
(`Reads`) and any edges the guard lets through (quiet inputs, the CPU's
writes as `writes` has them, WX held, the lead-in's match) leaves the pair related, mode 3 going on in both; or, once ceres
has drawn the line, the netlist's mode 3 stops at the dot's second edge.
`Mode3Dot` is that claim. The harnesses make it with the objects at one
X, any, for those at every X (`KaniMode3DotAt`, `step_agrees_at`), from
which it follows (`mode3_dot_of_at`). They make it in parts, one per
sleep of ceres's loop and where the window is; `netlist_mode3_dot_split`
checks that the parts take every such pair, with every input the guard
lets through (each state the harnesses build free but for what `related`
pins, and the shapes it requires, `relation::shaped`).

`mode3_dot` takes the claim apart into the two sides' steps, the netlist's two
edges (`netDot`) and ceres's dot (`cerDot`), as a block's step would be.
The guard reads ceres's state as well as the netlist's (the loop's enables
and mixer SCX); the framework's known differences (`Steps`'s `K`) read
both, so the dot as a block (`mode3_dot_steps`) has the guard failing on
the pair itself as its known difference (`DotK`). Ceres's dot takes the
reads beside the dot's input (`CerIn`), and the netlist's does not: the
block relates a netlist input to ceres's with any reads (`SameDot`), so the
line can give ceres's dot the reads its PPU makes from its own state.
-/

namespace ceres_core.mode3

open ceres_core.ppu.display.background.relation
open ceres_netlist.render_edge

/-- What Kani's dot harnesses prove, together (`netlist_mode3_dot_split`:
they take every pair related near any X): a dot keeps the objects at `x` as
many on both sides, and all else of the relation, if they are at `x` and where
the dot looks for one. -/
-- @kani ppu::display::background::bisim::netlist_mode3_dot_*
-- @kani ppu::display::background::bisim::netlist_mode3_armed_*
-- @kani ppu::display::background::bisim::netlist_mode3_inside_*
-- @kani ppu::display::background::bisim::netlist_mode3_window_*
def KaniMode3DotAt : Prop :=
  ∀ l net g mixer reads rising falling x, related_near l net g x = ok true →
    ∃ l' net', step_agrees_at l net g mixer reads rising falling x = ok (true, l', net')

/-- What Kani proves of the CPU's write of LCDC's object bit between two of
mode 3's dots: a related pair with no object at hand (`clear_of_objects`)
stays related, the bit turned. -/
-- @kani ppu::display::background::bisim::netlist_mode3_objects_turned
def KaniObjectsTurned : Prop :=
  ∀ l net g, ∃ l', turning_objects_agrees l net g = ok (true, l')

/-- What Kani proves of the CPU's write of WX between two of mode 3's dots: a
related pair with the window clear of the move (`clear_of_wx`) stays related,
the netlist's latch at the old one. -/
-- @kani ppu::display::background::bisim::netlist_mode3_wx_moved
def KaniWxMoved : Prop :=
  ∀ l net g x, ∃ l', moving_wx_agrees l net g x = ok (true, l')

/-- What Kani proves of a write that clears LCDC's object bit in an object's
fetch, between two of mode 3's dots (`land_clear`): ceres's loop aborts the
fetch, and the pair stays related, the ghost lagging, where the netlist is done
with the fetch in time (`abort_ok`). -/
-- @kani ppu::display::background::bisim::netlist_mode3_fetch_aborted
def KaniFetchAborted : Prop :=
  ∀ l net g early, ∃ l', clearing_agrees l net g early = ok (true, l')

/-- A dot from every related pair keeps it related: the harnesses' claim at
every X (`mode3_dot_of_at`). -/
def Mode3Dot : Prop :=
  ∀ l net g mixer reads rising falling, related l net g = ok true →
    ∃ l' net', step_agrees l net g mixer reads rising falling = ok (true, l', net')

/-- A related pair is related near every X. -/
theorem near_of_related {l net g} (h : related l net g = ok true) (x : U8) :
    related_near l net g x = ok true := by
  unfold related at h
  obtain ⟨b, hb, h⟩ := bind_eq_ok h
  cases b
  · simp at h
  unfold related_but_pipeline at hb
  obtain ⟨c, hc, hb⟩ := bind_eq_ok hb
  cases c
  · simp at hb
  simp only [↓reduceIte] at h hb
  have ha := (objects_at.objects_agree_iff l net g).1 hb
  simp only [related_near, related_near_but_pipeline, hc, ha, lift, bind_ok, ↓reduceIte, h]

/-- Related at every X, a pair is related. -/
theorem related_of_at {l net g} (h : ∀ x, related_at l net g x = ok true) :
    related l net g = ok true := by
  have parts : ∀ x, related_but_objects l net g = ok true ∧
      objects.objects_agree_at l net g x = ok true ∧
      (do let np ← pipeline.expected l net g
          NetPipeline.Insts.CoreCmpPartialEqNetPipeline.eq net np) = ok true := by
    intro x
    have := h x
    unfold related_at at this
    obtain ⟨b, hb, this⟩ := bind_eq_ok this
    cases b
    · simp at this
    obtain ⟨c, hc, this⟩ := bind_eq_ok this
    cases c
    · simp at this
    exact ⟨hb, hc, this⟩
  have ha := (objects_at.objects_agree_iff l net g).2 fun x => (parts x).2.1
  obtain ⟨hb, -, he⟩ := parts 0#u8
  simp only [related, related_but_pipeline, hb, ha, bind_ok, ↓reduceIte]
  exact he

/-- The dot's claim, from the harnesses' at each X: the dot is the same
whatever the X. -/
theorem mode3_dot_of_at (kani : KaniMode3DotAt) : Mode3Dot := by
  intro l net g mixer reads rising falling hr
  have k := fun x => kani l net g mixer reads rising falling x (near_of_related hr x)
  unfold step_agrees_at step_in at k
  unfold step_agrees step_in
  obtain ⟨l', net', k0⟩ := k 0#u8
  obtain ⟨b, hb, k0⟩ := bind_eq_ok k0
  obtain ⟨b1, hb1, k0⟩ := bind_eq_ok k0
  obtain ⟨b2, hb2, k0⟩ := bind_eq_ok k0
  obtain ⟨b3, hb3, k0⟩ := bind_eq_ok k0
  obtain ⟨b4, hb4, k0⟩ := bind_eq_ok k0
  obtain ⟨b5, hb5, k0⟩ := bind_eq_ok k0
  obtain ⟨b7, hb7, k0⟩ := bind_eq_ok k0
  obtain ⟨b8, hb8, k0⟩ := bind_eq_ok k0
  simp only [hb, hb1, hb2, hb3, hb4, hb5, hb7, hb8, bind_ok] at k ⊢
  split at k0
  swap
  · next hg => rw [if_neg hg]; exact ⟨_, _, rfl⟩
  next hg =>
  simp only [hg, ↓reduceIte] at k ⊢
  obtain ⟨p, hp, k0⟩ := bind_eq_ok k0
  obtain ⟨d, hd, k0⟩ := bind_eq_ok k0
  obtain ⟨before, hbf, k0⟩ := bind_eq_ok k0
  obtain ⟨l1, hl1, k0⟩ := bind_eq_ok k0
  obtain ⟨net1, hn1, k0⟩ := bind_eq_ok k0
  obtain ⟨s, hs, k0⟩ := bind_eq_ok k0
  obtain ⟨net2, hn2, k0⟩ := bind_eq_ok k0
  simp only [hp, hd, hbf, hl1, hn1, hs, hn2, bind_ok] at k ⊢
  cases d
  · simp only [Bool.false_eq_true, ↓reduceIte] at k k0 ⊢
    obtain ⟨b6, hb6, k0⟩ := bind_eq_ok k0
    obtain ⟨p1, hp1, k0⟩ := bind_eq_ok k0
    obtain ⟨g1, hg1, k0⟩ := bind_eq_ok k0
    simp only [hb6, hp1, hg1, bind_ok, related_in] at k ⊢
    have all : ∀ x, related_at l1 net2 g1 x = ok true := by
      intro x
      obtain ⟨_, _, kx⟩ := k x
      obtain ⟨b7, hb7, kx⟩ := bind_eq_ok kx
      simp only [Result.ok.injEq, Prod.mk.injEq, Bool.and_eq_true] at kx
      rw [hb7, kx.1.2]
    obtain ⟨b7, -, k0⟩ := bind_eq_ok k0
    simp only [Result.ok.injEq, Prod.mk.injEq, Bool.and_eq_true] at k0
    refine ⟨l1, net2, ?_⟩
    rw [related_of_at all, bind_ok]
    simp only [Result.ok.injEq, Prod.mk.injEq, Bool.and_eq_true, and_self, and_true]
    exact k0.1.1
  · exact k 0#u8

/-- The inputs `step_agrees` takes a dot from (the others it passes over). -/
def guard (l : Mode3Loop) (net : NetPipeline) (g : ghost.Ghost) (mixer : U8) (rising falling : EdgeInputs) :
    Result Bool := do
  let b ← writes.quiet_but_objects rising l
  let b1 ← writes.quiet_but_objects falling l
  let b2 ← writes.objects_lag rising l g
  let b3 ← writes.objects_lag falling l g
  let b4 ← writes.writes net rising falling l.mixer_scx
  let b5 ← window.window_holds l net rising falling
  let b6 ← window.lead_in_matches l mixer
  let b7 ← writes.scx_holds l g mixer rising
  ok (((((((((rising.clk && (¬ falling.clk)) && b) && b1) && b2) && b3) && b4)
    && b5) && b6) && b7)

/-- The netlist's dot: its two edges, and whether mode 3 stopped after
each. -/
def netDot (net : NetPipeline) (rising falling : EdgeInputs) :
    Result ((Bool × Bool) × NetPipeline) := do
  let net1 ← NetPipeline.edge net rising
  let s1 ← NetPipeline.stop_mode3 net1
  let net2 ← NetPipeline.edge net1 falling
  let s2 ← NetPipeline.stop_mode3 net2
  ok ((s1, s2), net2)

/-- The loop's sleep, mode 3's own counted in: what `Mode3Loop.sleep` gives. In
the PPU's `Mode3` state the loop is at mode 3's own state (`resume`), and
sleeps its own dots besides the PPU's. -/
def slept (l : Mode3Loop) : ppu.display.Pace :=
  match l.pace.state with
  | .Mode3 =>
    let left := core.num.I32.wrapping_sub (core.num.I32.wrapping_add l.mode3.wait l.pace.wait) 1#i32
    { l.pace with
      state := l.mode3.resume
      wait := left
      cfl := core.num.I32.wrapping_add (core.num.I32.wrapping_sub l.pace.cfl l.pace.wait) left }
  | _ => l.pace

theorem sleep_eq (l : Mode3Loop) : Mode3Loop.sleep l = ok (slept l) := by
  obtain ⟨⟨st, wait, cfl, si, sc⟩, m, x, oe, we, wx, wy, w⟩ := l
  cases st <;> simp [Mode3Loop.sleep, slept, lift]

/-- Outside mode 3 the loop sleeps as its pace does. -/
theorem slept_pace {l : Mode3Loop} (h : l.pace.state ≠ .Mode3) : slept l = l.pace := by
  unfold slept
  split
  · contradiction
  · rfl

/-- Ceres's dot, the mixer's SCX `mixer`, the PPU's reads `reads`: its loop, unless the line is
drawn (its `HBlankStart` runs then, outside the loop); and whether it was. -/
def cerDot (l : Mode3Loop) (mixer : U8) (reads : Reads) : Result (Bool × Mode3Loop) := do
  let d ← drawn (slept l)
  if d then ok (true, { l with mixer_scx := mixer })
  else
    let l1 ← ceres_dot { l with mixer_scx := mixer } reads
    ok (false, l1)

/-- The dot counts down the dots in which the netlist's latch lags a write
of LCDC that ceres has taken. -/
theorem after_lag {g g' : ghost.Ghost} {before pace run}
    (h : ghost.Ghost.after g before pace run = ok g') : g'.lag.val = g.lag.val - 1 := by
  have count : ∀ {x y : U8}, (if x > 0#u8 then x - 1#u8 else ok 0#u8) = ok y →
      y.val = x.val - 1 := by
    intro x y k
    split_ifs at k with hx
    · have := UScalar.sub_equiv x 1#u8
      rw [k] at this
      simp at this
      omega
    · obtain rfl := Result.ok_injective k
      simp at hx ⊢
      omega
  unfold ghost.Ghost.after at h
  obtain ⟨⟨g1, w⟩, h1, h2⟩ := bind_eq_ok h
  clear h
  have e : g1 = g := by
    split_ifs at h1
    all_goals first
      | exact (Prod.mk.inj (Result.ok_injective h1)).1.symm
      | (obtain ⟨_, -, h1⟩ := bind_eq_ok h1
         exact (Prod.mk.inj (Result.ok_injective h1)).1.symm)
  subst e
  obtain ⟨_, -, h⟩ := bind_eq_ok h2
  iterate 2 obtain ⟨_, -, h⟩ := bind_eq_ok h
  split at h
  · unfold ghost.Ghost.after_window_starts at h
    obtain ⟨lag, hlag, h⟩ := bind_eq_ok h
    have hc := count hlag
    repeat (obtain ⟨_, -, h⟩ := bind_eq_ok h)
    split at h <;> repeat (obtain ⟨_, -, h⟩ := bind_eq_ok h)
    all_goals
      rw [← Result.ok_injective h]
      exact hc
  · iterate 8 obtain ⟨_, -, h⟩ := bind_eq_ok h
    obtain ⟨lag, hlag, h⟩ := bind_eq_ok h
    have hc := count hlag
    repeat (obtain ⟨_, -, h⟩ := bind_eq_ok h)
    split at h <;> try split at h
    all_goals try split at h
    all_goals repeat (obtain ⟨_, -, h⟩ := bind_eq_ok h)
    all_goals
      rw [← Result.ok_injective h]
      exact hc

/-- A dot from a related pair, on inputs the guard lets through: both
sides step; then either ceres had drawn the line and the netlist's mode 3
stops at the dot's second edge, not before, or neither had and the pair
is related again, with the ghost moved on; either way the netlist's mode 3
latch (XYMU) is still set past the dot's first edge, and past its second (VOGA
clears it the edge after the stop). -/
-- @assumes mode3-end-background
-- @assumes mode3-window-armed
-- @assumes mode3-window-start
theorem mode3_dot (kani : Mode3Dot) {l net g mixer reads rising falling}
    (hr : related l net g = ok true) (hg : guard l net g mixer rising falling = ok true) :
    ∃ s1 s2 net' d l', netDot net rising falling = ok ((s1, s2), net') ∧
      cerDot l mixer reads = ok (d, l') ∧
      ((d = true ∧ s1 = false ∧ s2 = true) ∨
        (d = false ∧ s1 = false ∧ s2 = false ∧
          ∃ g', related l' net' g' = ok true ∧ g'.lag.val = g.lag.val - 1)) ∧
      ∃ net1, NetPipeline.edge net rising = ok net1 ∧ net1.mode3 = true ∧ net'.mode3 = true := by
  obtain ⟨l', net', k⟩ := kani l net g mixer reads rising falling hr
  unfold step_agrees step_in at k
  unfold guard at hg
  obtain ⟨b, hb, hg⟩ := bind_eq_ok hg
  obtain ⟨b1, hb1, hg⟩ := bind_eq_ok hg
  obtain ⟨b2, hb2, hg⟩ := bind_eq_ok hg
  obtain ⟨b3, hb3, hg⟩ := bind_eq_ok hg
  obtain ⟨b4, hb4, hg⟩ := bind_eq_ok hg
  obtain ⟨b5, hb5, hg⟩ := bind_eq_ok hg
  obtain ⟨b7, hb7, hg⟩ := bind_eq_ok hg
  obtain ⟨b8, hb8, hg⟩ := bind_eq_ok hg
  rw [Result.ok.injEq] at hg
  simp only [hb, hb1, hb2, hb3, hb4, hb5, hb7, hb8, bind_ok, hg, ↓reduceIte] at k
  rw [sleep_eq, bind_ok] at k
  obtain ⟨d, hd, k⟩ := bind_eq_ok k
  obtain ⟨before, hbefore, k⟩ := bind_eq_ok k
  obtain ⟨l1, hl1, k⟩ := bind_eq_ok k
  obtain ⟨net1, hnet1, k⟩ := bind_eq_ok k
  obtain ⟨s1, hs1, k⟩ := bind_eq_ok k
  obtain ⟨net2, hnet2, k⟩ := bind_eq_ok k
  cases d with
  | true =>
    simp only [↓reduceIte] at k hl1
    obtain ⟨s2, hs2, k⟩ := bind_eq_ok k
    simp only [Result.ok.injEq, Prod.mk.injEq] at k
    obtain ⟨hk, rfl, rfl⟩ := k
    rw [Result.ok.injEq] at hl1
    subst hl1
    simp only [Bool.and_eq_true, decide_eq_true_eq, Bool.not_eq_true] at hk
    obtain ⟨⟨⟨h0, h1⟩, h2⟩, h3⟩ := hk
    refine ⟨s1, s2, net2, true, { l with mixer_scx := mixer }, ?_, ?_,
      Or.inl ⟨rfl, h1, h2⟩, net1, hnet1, h0, h3⟩
    · simp [netDot, hnet1, hs1, hnet2, hs2]
    · simp [cerDot, hd]
  | false =>
    simp only [Bool.false_eq_true, ↓reduceIte] at k hl1
    obtain ⟨s2, hs2, k⟩ := bind_eq_ok k
    obtain ⟨p1, hp1, k⟩ := bind_eq_ok k
    obtain ⟨g1, hg1, k⟩ := bind_eq_ok k
    obtain ⟨b7, hb7, k⟩ := bind_eq_ok k
    simp only [Result.ok.injEq, Prod.mk.injEq] at k
    obtain ⟨hk, rfl, rfl⟩ := k
    simp only [Bool.and_eq_true, decide_eq_true_eq, Bool.not_eq_true] at hk
    obtain ⟨⟨⟨⟨h0, h1⟩, h2⟩, h3⟩, h7⟩ := hk
    subst h7
    refine ⟨s1, s2, net2, false, l1, ?_, ?_, Or.inr ⟨rfl, h1, h2, g1, hb7, after_lag hg1⟩,
      net1, hnet1, h0, h3⟩
    · simp [netDot, hnet1, hs1, hnet2, hs2]
    · simp [cerDot, hd, hl1]

/-- The guard's value, once `step_agrees` succeeds: it is the step's
first part. -/
theorem guard_ok {l net g mixer reads rising falling v}
    (k : step_agrees l net g mixer reads rising falling = ok v) :
    ∃ b, guard l net g mixer rising falling = ok b := by
  unfold step_agrees step_in at k
  obtain ⟨b, hb, k⟩ := bind_eq_ok k
  obtain ⟨b1, hb1, k⟩ := bind_eq_ok k
  obtain ⟨b2, hb2, k⟩ := bind_eq_ok k
  obtain ⟨b3, hb3, k⟩ := bind_eq_ok k
  obtain ⟨b4, hb4, k⟩ := bind_eq_ok k
  obtain ⟨b5, hb5, k⟩ := bind_eq_ok k
  obtain ⟨b7, hb7, k⟩ := bind_eq_ok k
  obtain ⟨b8, hb8, k⟩ := bind_eq_ok k
  exact ⟨_, by simp only [guard, hb, hb1, hb2, hb3, hb4, hb5, hb7, hb8, bind_ok]; rfl⟩

/-- The netlist's dot's second output is whether its mode 3 stopped after
it. -/
theorem netDot_stop {net rising falling o net'}
    (h : netDot net rising falling = ok (o, net')) : NetPipeline.stop_mode3 net' = ok o.2 := by
  unfold netDot at h
  obtain ⟨n1, -, h⟩ := bind_eq_ok h
  obtain ⟨t1, -, h⟩ := bind_eq_ok h
  obtain ⟨n2, -, h⟩ := bind_eq_ok h
  obtain ⟨t2, ht2, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq, Prod.mk.injEq] at h
  obtain ⟨rfl, rfl⟩ := h
  exact ht2

/-- A dot's input, the same on both sides: the mixer's SCX (ceres's), and
the dot's two edges (the netlist's). -/
abbrev DotIn := U8 × EdgeInputs × EdgeInputs

/-- The netlist's dot as a block's step. -/
def netStep (net : NetPipeline) (i : DotIn) : Result ((Bool × Bool) × NetPipeline) :=
  netDot net i.2.1 i.2.2

/-- Ceres's dot's input: the dot's, and what the PPU's reads in it leave in the
fetcher (`Reads`), which the netlist's dot does not take: Kani's harnesses
take any. -/
abbrev CerIn := DotIn × Reads

/-- Ceres's dot as a block's step. -/
def cerStep (l : Mode3Loop) (i : CerIn) : Result (Bool × Mode3Loop) :=
  cerDot l i.1.1 i.2

/-- The two dots' inputs related: the same dot input, any reads. -/
def SameDot (i : DotIn) (j : CerIn) : Prop := i = j.1

/-- The dot's outputs agree: ceres had drawn the line and the netlist's
mode 3 stops at the dot's second edge, or neither. -/
def DotOut (s : Bool × Bool) (d : Bool) : Prop :=
  (d = true ∧ s.1 = false ∧ s.2 = true) ∨ (d = false ∧ s.1 = false ∧ s.2 = false)

/-- The netlist's latch of LCDC still has the bit ceres has taken off for the
next `k` dots; for `0`, it takes the write with the next dot's first edge, or
has. -/
def LagAt (k : ℕ) (g : ghost.Ghost) : Prop :=
  if k = 0 then g.lag.val ≤ 1 else g.lag.val = k + 1

theorem LagAt.after {k : ℕ} {g g' : ghost.Ghost} (h : LagAt k g)
    (h' : g'.lag.val = g.lag.val - 1) : LagAt (k - 1) g' := by
  unfold LagAt at h ⊢
  split_ifs at h ⊢ <;> omega

/-- At rest no write is under way. -/
theorem rest_lag {bg g} (h : ghost.Ghost.at_rest bg = ok g) : g.lag = 0#u8 := by
  unfold ghost.Ghost.at_rest at h
  repeat (obtain ⟨_, -, h⟩ := bind_eq_ok h)
  rw [← Result.ok_injective h]

/-- The states mode 3's dots relate, the netlist's latch `k` dots short of the
write it takes (`LagAt`): some ghost relates them. -/
def Related (k : ℕ) (net : NetPipeline) (l : Mode3Loop) : Prop :=
  ∃ g, related l net g = ok true ∧ LagAt k g

/-- Whatever the ghost's lag, some `k` has it. -/
theorem related_some {l net g} (h : related l net g = ok true) : ∃ k, Related k net l := by
  by_cases hg : g.lag.val ≤ 1
  · exact ⟨0, g, h, by simpa [LagAt] using hg⟩
  · exact ⟨g.lag.val - 1, g, h, by unfold LagAt; rw [ite_eq_right (by omega)]; omega⟩

/-- The netlist's pipeline after mode 3's last dot: from a pair related
where ceres has drawn the line, the dot's two edges on inputs the guard
lets through (what HBlank's first dot starts from, `Rest.lean`). -/
def Stops (net : NetPipeline) : Prop :=
  ∃ l net0 g mixer rising falling n1, related l net0 g = ok true ∧ drawn (slept l) = ok true ∧
    guard l net0 g mixer rising falling = ok true ∧
    NetPipeline.edge net0 rising = ok n1 ∧ NetPipeline.edge n1 falling = ok net

/-- The line drawn: ceres in `HBlankStart`, the netlist's mode 3 stopped,
after a dot from a related pair. -/
def Ended (net : NetPipeline) (l : Mode3Loop) : Prop :=
  drawn (slept l) = ok true ∧ NetPipeline.stop_mode3 net = ok true ∧ Stops net

/-- The known differences: the guard turns the pair's input away (it reads
ceres's state as well as the netlist's), with a ghost that relates the pair. -/
-- @difference-unshown
def DotK (k : ℕ) (net : NetPipeline) (l : Mode3Loop) (i : DotIn) (_ : CerIn) : Prop :=
  ∃ g, related l net g = ok true ∧ LagAt k g ∧ guard l net g i.1 i.2.1 i.2.2 = ok false

/-- Short of a known difference, the guard lets a related pair's input
through, whatever the ghost. -/
theorem guard_of_not_dotK (kani : Mode3Dot) {k net l i g} {j : CerIn} (h : ¬ DotK k net l i j)
    (hr : related l net g = ok true) (hl : LagAt k g) :
    guard l net g i.1 i.2.1 i.2.2 = ok true := by
  obtain ⟨l', net', kd⟩ := kani l net g i.1 j.2 i.2.1 i.2.2 hr
  obtain ⟨b, hb⟩ := guard_ok kd
  cases b with
  | false => exact absurd ⟨g, hr, hl, hb⟩ h
  | true => exact hb

/-- Mode 3's dot as a block: from related states, a dot leaves them related
or ends the line. -/
-- @assumes mode3-end-background
-- @assumes mode3-window-armed
-- @assumes mode3-window-start
theorem mode3_dot_steps (kani : Mode3Dot) (k : ℕ) :
    StepsInto netStep cerStep SameDot DotOut (DotK k) (Related k)
      (fun n c => Related (k - 1) n c ∨ Ended n c) := by
  rintro net l ⟨g, hr, hlag⟩ i ⟨⟨mixer, rising, falling⟩, reads⟩ hij
  cases hij
  by_cases hK : DotK k net l (mixer, rising, falling) ((mixer, rising, falling), reads)
  · exact Or.inl hK
  · have hb := guard_of_not_dotK kani hK hr hlag
    right
    obtain ⟨s1, s2, net2, d, l2, hn, hc, h, -⟩ := mode3_dot kani (reads := reads) hr hb
    refine ⟨(s1, s2), net2, d, l2, hn, hc, ?_, ?_⟩
    · rcases h with ⟨h1, h2, h3⟩ | ⟨h1, h2, h3, -⟩
      · exact Or.inl ⟨h1, h2, h3⟩
      · exact Or.inr ⟨h1, h2, h3⟩
    · rcases h with ⟨rfl, -, rfl⟩ | ⟨rfl, -, -, g', hr', hlag'⟩
      · right
        have hd : drawn (slept l) = ok true := by
          unfold cerDot at hc
          obtain ⟨d0, hd0, hc⟩ := bind_eq_ok hc
          cases d0 with
          | true => exact hd0
          | false =>
            simp only [Bool.false_eq_true, ↓reduceIte] at hc
            obtain ⟨l1, -, hc⟩ := bind_eq_ok hc
            simp at hc
        have hd2 : drawn (slept l2) = ok true := by
          unfold cerDot at hc
          obtain ⟨d0, hd0, hc⟩ := bind_eq_ok hc
          cases d0 with
          | true =>
            simp only [↓reduceIte, Result.ok.injEq, Prod.mk.injEq] at hc
            obtain ⟨-, rfl⟩ := hc
            exact hd0
          | false =>
            simp only [Bool.false_eq_true, ↓reduceIte] at hc
            obtain ⟨l1, -, hc⟩ := bind_eq_ok hc
            simp at hc
        unfold netDot at hn
        obtain ⟨n1, hn1, hn⟩ := bind_eq_ok hn
        obtain ⟨t1, -, hn⟩ := bind_eq_ok hn
        obtain ⟨n2, hn2, hn⟩ := bind_eq_ok hn
        obtain ⟨t2, ht2, hn⟩ := bind_eq_ok hn
        simp only [Result.ok.injEq, Prod.mk.injEq] at hn
        obtain ⟨⟨-, rfl⟩, rfl⟩ := hn
        exact ⟨hd2, ht2, l, net, g, mixer, rising, falling, n1, hr, hd, hb, hn1, hn2⟩
      · exact Or.inl ⟨g', hr', hlag.after hlag'⟩

/-- What Kani proves of the loop's first dot (`netlist_mode3_start`; its
loop as `start_before` takes it, `netlist_mode3_dot_split`). -/
-- @kani ppu::display::background::bisim::netlist_mode3_start
-- @kani ppu::display::background::bisim::netlist_mode3_dot_split
def KaniMode3Start : Prop :=
  ∀ l net mixer reads rising falling, ∃ l' net',
    start_agrees l net mixer reads rising falling = ok (true, l', net')

/-- The inputs `start_agrees` takes the first dot from (the loop has the
mixer's SCX in the dot before). -/
def startGuard (l : Mode3Loop) (net : NetPipeline) (rising falling : EdgeInputs) :
    Result Bool := do
  let b ← start_before l net
  let b1 ← writes.quiet rising l
  let b2 ← writes.quiet falling l
  let b3 ← writes.writes net rising falling l.mixer_scx
  let b4 ← window.start_holds l net rising falling
  ok ((((((b && rising.clk) && (¬ falling.clk)) && b1) && b2) && b3) && b4)

/-- The loop's first dot, from the netlist's state at the end of the dot
before (`before_start`, `mapping-mode3-start`) and the scan's objects,
with the mixer's SCX `mixer`: both sides step, mode 3 going on in the
netlist, and the pair is related, with some ghost. -/
theorem mode3_start (kani : KaniMode3Start) {l net mixer reads rising falling}
    (hg : startGuard l net rising falling = ok true) :
    ∃ l' net', ceres_first_dot { l with mixer_scx := mixer } reads = ok l' ∧
      netDot net rising falling = ok ((false, false), net') ∧ Related 0 net' l' := by
  obtain ⟨l', net', k⟩ := kani l net mixer reads rising falling
  unfold start_agrees at k
  unfold startGuard at hg
  obtain ⟨b, hb, hg⟩ := bind_eq_ok hg
  obtain ⟨b1, hb1, hg⟩ := bind_eq_ok hg
  obtain ⟨b2, hb2, hg⟩ := bind_eq_ok hg
  obtain ⟨b3, hb3, hg⟩ := bind_eq_ok hg
  obtain ⟨b4, hb4, hg⟩ := bind_eq_ok hg
  rw [Result.ok.injEq] at hg
  simp only [hb, hb1, hb2, hb3, hb4, bind_ok, Bool.and_assoc] at k hg
  simp only [hg, ↓reduceIte] at k
  obtain ⟨snap, -, k⟩ := bind_eq_ok k
  obtain ⟨l1, hl1, k⟩ := bind_eq_ok k
  obtain ⟨n1, hn1, k⟩ := bind_eq_ok k
  obtain ⟨s1, hs1, k⟩ := bind_eq_ok k
  obtain ⟨n2, hn2, k⟩ := bind_eq_ok k
  obtain ⟨g0, hg0, k⟩ := bind_eq_ok k
  obtain ⟨s2, hs2, k⟩ := bind_eq_ok k
  obtain ⟨p1, -, k⟩ := bind_eq_ok k
  obtain ⟨g1, hg1, k⟩ := bind_eq_ok k
  obtain ⟨b7, hb7, k⟩ := bind_eq_ok k
  simp only [Result.ok.injEq, Prod.mk.injEq] at k
  obtain ⟨hk, rfl, rfl⟩ := k
  simp only [Bool.and_eq_true] at hk
  obtain ⟨-, e1, e2, rfl⟩ := hk
  cases s1 <;> cases s2 <;> simp at e1 e2
  refine ⟨l1, n2, hl1, by simp [netDot, hn1, hs1, hn2, hs2], g1, hb7, ?_⟩
  have h1 := after_lag hg1
  simp only [rest_lag hg0] at h1
  simpa [LagAt] using h1.le.trans (by decide)

/-- Ceres's first dot of the loop as a block's step: mode 3 goes on. -/
def cerStart (l : Mode3Loop) (i : CerIn) : Result (Bool × Mode3Loop) := do
  let l1 ← ceres_first_dot { l with mixer_scx := i.1.1 } i.2
  ok (false, l1)

/-- The states the first dot starts from: the scan's end as `start_before`
has it. -/
def Starting (net : NetPipeline) (l : Mode3Loop) : Prop := start_before l net = ok true

/-- A start is one but for the store's objects, which are ceres's. -/
theorem Starting.but_objects {net : NetPipeline} {l : Mode3Loop} (h : Starting net l) :
    start_but_objects l net = ok true := by
  unfold Starting start_before at h
  obtain ⟨b, hb, h⟩ := bind_eq_ok h
  cases b
  · simp at h
  · exact hb

/-- A start at every X is a start. -/
theorem starting_of_at {net : NetPipeline} {l : Mode3Loop}
    (h : ∀ x, start_before_at l net x = ok true) : Starting net l := by
  have parts : ∀ x, start_but_objects l net = ok true ∧
      ∃ g, ghost.Ghost.at_rest l.mode3.run.bg = ok g ∧
        objects.objects_agree_at l net g x = ok true := by
    intro x
    have hx := h x
    unfold start_before_at at hx
    obtain ⟨b, hb, hx⟩ := bind_eq_ok hx
    cases b
    · simp at hx
    obtain ⟨g, hg, hx⟩ := bind_eq_ok hx
    exact ⟨hb, g, hg, hx⟩
  obtain ⟨hb, g, hg, -⟩ := parts 0#u8
  have ha := (objects_at.objects_agree_iff l net g).2 fun x => by
    obtain ⟨-, g', hg', hx⟩ := parts x
    rw [hg] at hg'
    rwa [Result.ok_injective hg']
  simp only [Starting, start_before, hb, hg, ha, bind_ok, ↓reduceIte]

/-- Where the scan's end starts mode 3: ready for it wherever the registers and
the netlist's latches of them are alike (`start_fits`). -/
def Ready (net : NetPipeline) (l : Mode3Loop) : Prop :=
  start_fits l net = ok true → Starting net l

/-- What the first dot takes of the registers: their latches alike as it starts,
and its edges as `startGuard` has them. -/
def startInputs (l : Mode3Loop) (net : NetPipeline) (rising falling : EdgeInputs) :
    Result Bool := do
  let b ← start_fits l net
  let b1 ← writes.quiet rising l
  let b2 ← writes.quiet falling l
  let b3 ← writes.writes net rising falling l.mixer_scx
  let b4 ← window.start_holds l net rising falling
  ok ((((((b && rising.clk) && (¬ falling.clk)) && b1) && b2) && b3) && b4)

/-- The first dot's known differences: the registers, or the netlist's latches
of them, are not alike as it starts, or its edges change them. -/
-- @difference-unshown
def StartK (net : NetPipeline) (l : Mode3Loop) (i : DotIn) (_ : CerIn) : Prop :=
  startInputs l net i.2.1 i.2.2 ≠ ok true

/-- The registers alike, a ready start passes the first dot's guard. -/
theorem startGuard_of_not_startK {net : NetPipeline} {l : Mode3Loop} {i : DotIn} {j : CerIn}
    (hw : Ready net l) (hk : ¬ StartK net l i j) : startGuard l net i.2.1 i.2.2 = ok true := by
  have hg : startInputs l net i.2.1 i.2.2 = ok true := by
    simpa only [StartK, ne_eq, not_not] using hk
  unfold startInputs at hg
  obtain ⟨b, hb, hg⟩ := bind_eq_ok hg
  obtain ⟨b1, hb1, hg⟩ := bind_eq_ok hg
  obtain ⟨b2, hb2, hg⟩ := bind_eq_ok hg
  obtain ⟨b3, hb3, hg⟩ := bind_eq_ok hg
  obtain ⟨b4, hb4, hg⟩ := bind_eq_ok hg
  have e := Result.ok_injective hg
  simp only [Bool.and_eq_true] at e
  have hbt : b = true := e.1.1.1.1.1.1
  subst hbt
  have hs : start_before l net = ok true := hw hb
  simp only [startGuard, hs, hb1, hb2, hb3, hb4, bind_ok]
  exact hg

/-- The first dot's guard is total. -/
theorem startGuard_total (kani : KaniMode3Start) (l : Mode3Loop)
    (net : ceres_netlist.render_edge.NetPipeline) (reads : ppu.display.background.relation.Reads)
    (rising falling : ceres_netlist.render_edge.EdgeInputs) :
    ∃ b, startGuard l net rising falling = ok b := by
  obtain ⟨l', net', k⟩ := kani l net 0#u8 reads rising falling
  unfold ceres_core.ppu.display.background.relation.start_agrees at k
  obtain ⟨b, hb, k⟩ := bind_eq_ok k
  obtain ⟨b1, hb1, k⟩ := bind_eq_ok k
  obtain ⟨b2, hb2, k⟩ := bind_eq_ok k
  obtain ⟨b3, hb3, k⟩ := bind_eq_ok k
  obtain ⟨b4, hb4, k⟩ := bind_eq_ok k
  exact ⟨_, by simp only [startGuard, hb, hb1, hb2, hb3, hb4, bind_ok]; rfl⟩

/-- The start's guard letting the edges through starts from the scan's end
(`start_before`). -/
theorem startGuard_starting {l : Mode3Loop}
    {net : NetPipeline} {rising falling}
    (hg : startGuard l net rising falling = ok true) :
    Starting net l := by
  unfold startGuard at hg
  obtain ⟨b, hb, hg⟩ := bind_eq_ok hg
  obtain ⟨b1, -, hg⟩ := bind_eq_ok hg
  obtain ⟨b2, -, hg⟩ := bind_eq_ok hg
  obtain ⟨b3, -, hg⟩ := bind_eq_ok hg
  obtain ⟨b4, -, hg⟩ := bind_eq_ok hg
  have e := Result.ok_injective hg
  simp only [Bool.and_eq_true] at e
  unfold Starting
  rw [hb, e.1.1.1.1.1.1]

/-- The first dot as a block: from the scan's end, the netlist's dot (the
same as in the rest of mode 3, `netStep`) and ceres's first (`cerStart`)
leave the pair in mode 3's relation, neither side's mode 3 ending. -/
theorem mode3_start_steps (kani : KaniMode3Start) :
    StepsInto netStep cerStart SameDot DotOut StartK Starting (Related 0) := by
  rintro net l hs i ⟨⟨mixer, rising, falling⟩, reads⟩ hij
  cases hij
  by_cases hk : StartK net l (mixer, rising, falling) ((mixer, rising, falling), reads)
  · exact Or.inl hk
  have hb := startGuard_of_not_startK (fun _ => hs) hk
  obtain ⟨l2, net2, hc, hn, hr⟩ := mode3_start kani (mixer := mixer) (reads := reads) hb
  exact Or.inr ⟨(false, false), net2, false, l2, hn, by simp [cerStart, hc],
    Or.inr ⟨rfl, rfl, rfl⟩, hr⟩

end ceres_core.mode3
