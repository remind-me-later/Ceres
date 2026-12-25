import Ceres.Bisim.Mode3
import Ceres.Bisim.LineRest
open Aeneas Aeneas.Std Result

/-!
# Mode 3, the pipeline fed by the scan

`mode3_dot_steps` takes the pipeline's two edges as the dot's input, any
the guard lets through. On the netlist the pipeline's inputs come from the
scan, ended in mode 3, and the rest of the line (`outInputs`: the scan's
outputs, the clock, and the inputs it does not drive, `Free`), as they do
in HBlank (`lineIdle`) and the scan (`lineStore`). Here mode 3's block is
that (`netFed`): the scan's edges, idle, feed the pipeline's. Ceres's dot
reads only the mixer's SCX of the dot's input (and the PPU's reads), so the
dot inputs are related by it alone (`FedRel`), and the block holds from
`mode3_dot_steps`, the edges the scan feeds being some the guard takes or
turns away (`FedK`).
-/

namespace ceres_core.mode3
open ceres_core.bisim ceres_core.rest
open ceres_core.ppu.display.background.relation
open ceres_netlist.render_edge ceres_netlist.oam_scan
open ceres_core.ppu.display.objects.relation (Line scan_edge_at)
open ceres_core.ppu.display.background.relation.rest (Free)

/-- The netlist's dot's input in the line: the mixer's SCX (ceres's), the
inputs to render the scan does not drive at the two edges, and the Ys OAM
gives the scan. -/
abbrev FedIn := U8 × ((Free × Free) × (U8 × U8))

/-- The edges the idle scan feeds the pipeline in a dot, and the scan
after it. -/
def fedEdges (s : Line × (NetScan × I32)) (i : FedIn) :
    Result ((EdgeInputs × EdgeInputs) × (NetScan × I32)) := do
  let n1 ← scan_edge_at s.2.1 s.2.2 s.1 i.2.2.1
  let e1 ← outInputs n1 s.2.2 i.2.1.1
  let a ← s.2.2 + 1#i32
  let n2 ← scan_edge_at n1 a s.1 i.2.2.2
  let e2 ← outInputs n2 a i.2.1.2
  let b ← s.2.2 + 2#i32
  ok ((e1, e2), (n2, b))

/-- The netlist's dot in mode 3: the scan's two edges, idle, feeding the
pipeline's. -/
def netFed (x : NetPipeline × (Line × (NetScan × I32))) (i : FedIn) :
    Result ((Bool × Bool) × (NetPipeline × (Line × (NetScan × I32)))) := do
  let (e, s') ← fedEdges x.2 i
  let (o, p') ← netStep x.1 (i.1, e.1, e.2)
  ok (o, (p', (x.2.1, s')))

/-- Related inputs: the same mixer's SCX. -/
def FedRel (i : FedIn) (j : CerIn) : Prop := i.1 = j.1.1

/-- The known differences: the guard turns away the edges the scan feeds. -/
-- @composes
def FedK (k : ℕ) (x : NetPipeline × (Line × (NetScan × I32))) (l : Mode3Loop) (i : FedIn)
    (j : CerIn) : Prop :=
  ∃ e s', fedEdges x.2 i = ok (e, s') ∧ DotK k x.1 l (i.1, e.1, e.2) j

/-- Ceres's dot reads only the mixer's SCX of the dot's input. -/
theorem cerStep_mixer (l : Mode3Loop) (j j' : CerIn) (h : j.1.1 = j'.1.1) (hr : j.2 = j'.2) :
    cerStep l j = cerStep l j' := by
  simp [cerStep, h, hr]

/-- Mode 3 fed by the scan, from Kani's dot harnesses: from related states,
the scan ended short of the line's end, a dot leaves them related, or the
line ended, the scan still ended. -/
-- @assumes mode3-end-background
-- @assumes mode3-window-armed
-- @assumes mode3-window-start
-- @assumes scan-outputs
theorem mode3_fed_steps (kani : Mode3Dot) (kE : KaniScanEnded) (k : ℕ) :
    StepsInto netFed cerStep FedRel DotOut (FedK k)
      (fun x l => Related k x.1 l ∧ ScanIdle x.2 ∧ x.2.2.2.val ≤ 901)
      (fun x l => (Related (k - 1) x.1 l ∨ Ended x.1 l) ∧ ScanIdle x.2) := by
  rintro ⟨p, line, n, h⟩ l ⟨hr, ⟨he, hodd, hlo, hhi⟩, hcut⟩ i j hij
  simp only at he hodd hlo hhi hcut
  obtain ⟨n1, e1, hn1, he1, ho1, -, -⟩ :=
    ended_edge (line := line) kE i.2.2.1 he (Or.inl hlo) (by omega) i.2.1.1
  obtain ⟨a, ha, hav⟩ := ceres_core.scan.i32_add (x := h) (y := 1#i32) (by scalar_tac)
    (by scalar_tac)
  obtain ⟨n2, e2, hn2, he2, ho2, -, -⟩ := ended_edge (line := line) (h := a) kE i.2.2.2 he1
    (Or.inl (by simp at hav; omega)) (by simp at hav; omega) i.2.1.2
  obtain ⟨b, hb, hbv⟩ := ceres_core.scan.i32_add (x := h) (y := 2#i32) (by scalar_tac)
    (by scalar_tac)
  have hfe : fedEdges (line, (n, h)) i = ok ((e1, e2), (n2, b)) := by
    simp [fedEdges, hn1, ho1, ha, hn2, ho2, hb]
  have hj : cerStep l j = cerStep l ((i.1, e1, e2), j.2) :=
    cerStep_mixer l j _ hij.symm rfl
  rcases mode3_dot_steps kani k p l hr (i.1, e1, e2) ((i.1, e1, e2), j.2) rfl with
    hk | ⟨o, p', q, l', hn, hc, ho, hr'⟩
  · exact Or.inl ⟨(e1, e2), (n2, b), hfe, hk⟩
  · right
    refine ⟨o, (p', (line, (n2, b))), q, l', ?_, ?_, ho, ?_⟩
    · simp [netFed, hfe, hn]
    · rw [hj]
      exact hc
    · refine ⟨hr', he2, ?_, ?_, ?_⟩ <;> simp only [show ((2#i32 : I32).val) = 2 from rfl] at hbv ⊢ <;> omega

/-- Where the guard lets the scan's edges through, the netlist's mode 3 latch
is still set past the dot's second edge, the dot that stops mode 3 included
(`mode3_dot`: VOGA clears it the edge after). -/
-- @assumes mode3-end-background
-- @assumes mode3-window-armed
-- @assumes mode3-window-start
theorem mode3_fed_held (kani : Mode3Dot) {x : NetPipeline × (Line × (NetScan × I32))}
    {l : Mode3Loop} {i : FedIn} {j : CerIn} {g} {k : ℕ}
    (hg : related l x.1 g = ok true) (hl : LagAt k g) (hk : ¬ FedK k x l i j) {o s}
    (hf : netFed x i = ok (o, s)) : s.1.mode3 = true := by
  unfold netFed at hf
  obtain ⟨⟨e, s'⟩, hfe, hf⟩ := bind_eq_ok hf
  obtain ⟨⟨o', p'⟩, hs, hf⟩ := bind_eq_ok hf
  obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective hf)
  have hgb := guard_of_not_dotK kani (j := j) (i := (i.1, e.1, e.2))
    (fun h => hk ⟨e, s', hfe, h⟩) hg hl
  obtain ⟨s1, s2, net2, d, l2, hn, -, -, net1, -, -, h2⟩ := mode3_dot kani (reads := j.2) hg hgb
  unfold netStep at hs
  rw [hs] at hn
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hn)
  exact h2

/-- What a start leaves out: a known difference of mode 3's first dot, by the
pipeline and the scan's blocks, ceres's loop and the dot's inputs. The line's
known differences take one (`FedStartK`, where none is named). -/
abbrev StartDiff : Type :=
  NetPipeline × (Line × (NetScan × I32)) → Mode3Loop → FedIn → CerIn → Prop

/-- The known differences of the first dot: the start's guard turns away
the edges the scan feeds. -/
-- @composes
def FedStartK (x : NetPipeline × (Line × (NetScan × I32))) (l : Mode3Loop) (i : FedIn)
    (j : CerIn) : Prop :=
  ∃ e s', fedEdges x.2 i = ok (e, s') ∧ StartK x.1 l (i.1, e.1, e.2) j

/-- Ceres's first dot reads only the mixer's SCX of the dot's input too. -/
theorem cerStart_mixer (l : Mode3Loop) (j j' : CerIn) (h : j.1.1 = j'.1.1) (hr : j.2 = j'.2) :
    cerStart l j = cerStart l j' := by
  simp [cerStart, h, hr]

/-- Mode 3's first dot fed by the scan, from Kani's start harness: from the
scan's end as `start_before` has it, the scan ended (at `163`, or on line 0
after the LCD is turned on at `167`), the dot leaves the pair related, the
scan still ended. -/
-- @assumes scan-outputs
theorem mode3_start_fed_steps (kStart : KaniMode3Start) (kE : KaniScanEnded) :
    StepsInto netFed cerStart FedRel DotOut FedStartK
      (fun x l => Starting x.1 l ∧ ScanIdle x.2 ∧ x.2.2.2.val ≤ 167)
      (fun x l => Related 0 x.1 l ∧ ScanIdle x.2) := by
  rintro ⟨p, line, n, h⟩ l ⟨hr, ⟨he, hodd, hlo, hhi⟩, h167⟩ i j hij
  simp only at he hodd hlo hhi h167
  obtain ⟨n1, e1, hn1, he1, ho1, -, -⟩ :=
    ended_edge (line := line) kE i.2.2.1 he (Or.inl hlo) (by omega) i.2.1.1
  obtain ⟨a, ha, hav⟩ := ceres_core.scan.i32_add (x := h) (y := 1#i32) (by scalar_tac)
    (by scalar_tac)
  obtain ⟨n2, e2, hn2, he2, ho2, -, -⟩ := ended_edge (line := line) (h := a) kE i.2.2.2 he1
    (Or.inl (by simp at hav; omega)) (by simp at hav; omega) i.2.1.2
  obtain ⟨b, hb, hbv⟩ := ceres_core.scan.i32_add (x := h) (y := 2#i32) (by scalar_tac)
    (by scalar_tac)
  have hfe : fedEdges (line, (n, h)) i = ok ((e1, e2), (n2, b)) := by
    simp [fedEdges, hn1, ho1, ha, hn2, ho2, hb]
  have hj : cerStart l j = cerStart l ((i.1, e1, e2), j.2) :=
    cerStart_mixer l j _ hij.symm rfl
  rcases mode3_start_steps kStart p l hr (i.1, e1, e2) ((i.1, e1, e2), j.2) rfl with
    k | ⟨o, p', q, l', hn, hc, ho, hr'⟩
  · exact Or.inl ⟨(e1, e2), (n2, b), hfe, k⟩
  · right
    refine ⟨o, (p', (line, (n2, b))), q, l', ?_, ?_, ho, ?_⟩
    · simp [netFed, hfe, hn]
    · rw [hj]
      exact hc
    · refine ⟨hr', he2, ?_, ?_, ?_⟩ <;>
        simp only [show ((2#i32 : I32).val) = 2 from rfl] at hbv ⊢ <;> omega

/-- Once the scan ended, a first dot that is no known difference starts from a
ready pair where `start_before` has it. -/
theorem starting_of_not_fedStartK (kE : KaniScanEnded)
    {x : NetPipeline × (Line × (NetScan × I32))} {l : Mode3Loop} {i : FedIn} {j : CerIn}
    (hs : ScanIdle x.2) (h167 : x.2.2.2.val ≤ 167) (hw : Ready x.1 l)
    (hk : ¬ FedStartK x l i j) :
    Starting x.1 l := by
  obtain ⟨p, line, n, h⟩ := x
  obtain ⟨he, hodd, hlo, hhi⟩ := hs
  simp only at he hodd hlo hhi h167
  obtain ⟨n1, e1, hn1, he1, ho1, -, -⟩ :=
    ended_edge (line := line) kE i.2.2.1 he (Or.inl hlo) (by omega) i.2.1.1
  obtain ⟨a, ha, hav⟩ := ceres_core.scan.i32_add (x := h) (y := 1#i32) (by scalar_tac)
    (by scalar_tac)
  obtain ⟨n2, e2, hn2, he2, ho2, -, -⟩ := ended_edge (line := line) (h := a) kE i.2.2.2 he1
    (Or.inl (by simp at hav; omega)) (by simp at hav; omega) i.2.1.2
  obtain ⟨b, hb, hbv⟩ := ceres_core.scan.i32_add (x := h) (y := 2#i32) (by scalar_tac)
    (by scalar_tac)
  have hfe : fedEdges (line, (n, h)) i = ok ((e1, e2), (n2, b)) := by
    simp [fedEdges, hn1, ho1, ha, hn2, ho2, hb]
  exact startGuard_starting (startGuard_of_not_startK (i := (i.1, e1, e2)) (j := j) hw
    fun h => hk ⟨(e1, e2), (n2, b), hfe, h⟩)

/-- The netlist's mode 3 dot's second output is whether its mode 3 stopped
after it. -/
theorem netFed_stop {x i o s} (h : netFed x i = ok (o, s)) :
    NetPipeline.stop_mode3 s.1 = ok o.2 := by
  unfold netFed at h
  obtain ⟨⟨e, s'⟩, -, h⟩ := bind_eq_ok h
  obtain ⟨⟨o', p'⟩, hn, h⟩ := bind_eq_ok h
  obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective h)
  exact netDot_stop hn

end ceres_core.mode3
