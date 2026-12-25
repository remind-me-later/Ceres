import Sketch.DmgWy
import Sketch.DmgCpu
import Ceres.Bisim.EdgeQuiet
import Ceres.Bisim.LastEdge

/-!
# What the CPU reads does not depend on its next access

The line's M-cycle takes the next access (`Ahead`), whose address is on the bus
from its third dot on. The closed machine finds that access by a probe
(`Ceres/Bisim/Close.lean`'s `closeAhead`), so the probe's step and the real one
must give the CPU the same. The netlist's line does (`netSVF_ahead`), so its
bus does (`bus_ahead`), and its CPU then makes the access the probe found
(`ahead_next`). Ceres's gives its CPU what the netlist's does wherever no known
difference excuses the M-cycle, so both CPUs do (`probe_is_next`).
-/

open Aeneas Aeneas.Std Result
namespace ceres_core.sketch.dmg.line
open ceres_core.bisim ceres_core.linedot

/-- The line's accesses alike but for the address and the byte on the bus from
the third dot on, the strobe low there: what the next access changes of them. -/
structure AccQuiet (u v : LineAcc) : Prop where
  dma : v.dma = u.dma
  write : v.write = u.write
  read : v.read = u.read
  regRead : v.regRead = u.regRead
  first : v.free 0 = u.free 0
  second : v.free 1 = u.free 1
  third : FreeQuiet (u.free 2).1 (v.free 2).1 ∧ FreeQuiet (u.free 2).2 (v.free 2).2

theorem netLcdDotR_quiet_end {l m m' : NetLcdLine} {on : Bool} {i j : LineIn} {r o o' : Bool}
    (h1 : FreeQuiet i.2.1.1 j.2.1.1) (h2 : FreeQuiet i.2.1.2 j.2.1.2)
    (ha : netLcdDotR l (on, i) r = ok (o, m)) (hb : netLcdDotR l (on, j) r = ok (o', m')) :
    o = o' := by
  unfold netLcdDotR at ha hb
  split at ha
  · rw [ite_eq_left (by assumption)] at hb
    obtain ⟨⟨_, _⟩, ha1, e⟩ := bind_eq_ok ha
    obtain ⟨⟨_, _⟩, hb1, f⟩ := bind_eq_ok hb
    cases Result.ok_injective e; cases Result.ok_injective f
    exact lineDotDL_quiet_end h1 h2 ha1 hb1
  · rw [ite_eq_right (by assumption)] at hb
    obtain ⟨_, -, e⟩ := bind_eq_ok ha
    obtain ⟨_, -, f⟩ := bind_eq_ok hb
    cases Result.ok_injective e; cases Result.ok_injective f; rfl

theorem netDDotR_quiet_end {l m m' : NetLcdLine} {d} {on : Bool} {i j : LineIn} {o o' : Bool}
    (h1 : FreeQuiet i.2.1.1 j.2.1.1) (h2 : FreeQuiet i.2.1.2 j.2.1.2)
    (ha : netDDotR l (d, (none, (on, i))) = ok (o, m))
    (hb : netDDotR l (d, (none, (on, j))) = ok (o', m')) : o = o' := by
  cases d with
  | some w => exact netLcdDotR_quiet_end h1 h2 ha hb
  | none =>
    obtain ⟨_, ha, e⟩ := bind_eq_ok ha
    obtain ⟨_, hb, f⟩ := bind_eq_ok hb
    cases Result.ok_injective e; cases Result.ok_injective f
    exact netLcdDotR_quiet_end (r := false) h1 h2 ha hb

/-- With the LCD off in the dot, mode 3 does not end, and the LCD stays off. -/
theorem netDDotR_off_end {l m : NetLcdLine} {d w} {i : LineIn} {o : Bool}
    (h : netDDotR l (d, (w, (false, i))) = ok (o, m)) : o = false := by
  have hl : ∀ {l m : NetLcdLine} {r o}, netLcdDotR l (false, i) r = ok (o, m) → o = false := by
    intro l m r o h
    unfold netLcdDotR at h
    simp only [Bool.false_and, Bool.false_eq_true, ↓reduceIte] at h
    obtain ⟨_, -, e⟩ := bind_eq_ok h
    cases Result.ok_injective e; rfl
  cases d with
  | some _ => exact hl h
  | none =>
    obtain ⟨⟨_, _⟩, h1, h⟩ := bind_eq_ok h
    cases w with
    | none => cases Result.ok_injective h; exact hl (r := false) h1
    | some _ =>
      obtain ⟨_, -, h⟩ := bind_eq_ok h
      split at h
      · exact hl (r := false) h
      · cases Result.ok_injective h; exact hl (r := false) h1

/-- The M-cycle's first three dots end mode 3 alike, whatever the next access. -/
theorem netM_ends {l m n n' : NetLcdLine} {x y : LineAcc} {a b : Ahead} {s : U8} {os os'}
    (hq : AccQuiet x y) (hl : m = l ∨ l.on = false ∧ m.on = false)
    (ha : netM l (mcN x a s) = ok (os, n)) (hb : netM m (mcN y b s) = ok (os', n')) :
    os.take 3 = os'.take 3 := by
  obtain ⟨h1, h2, h3, -, h4, h5, h6⟩ := hq
  unfold netM mDotsN mcN at ha hb
  simp only [h1, h2, h3, h4, h5, iterate] at ha hb
  obtain ⟨⟨o1, l1⟩, e1, ha⟩ := bind_eq_ok ha
  obtain ⟨⟨_, _⟩, ha, e⟩ := bind_eq_ok ha
  cases Result.ok_injective e
  obtain ⟨⟨o2, l2⟩, e2, ha⟩ := bind_eq_ok ha
  obtain ⟨⟨_, _⟩, ha, e⟩ := bind_eq_ok ha
  cases Result.ok_injective e
  obtain ⟨⟨o3, l3⟩, e3, ha⟩ := bind_eq_ok ha
  obtain ⟨⟨_, _⟩, ha, e⟩ := bind_eq_ok ha
  cases Result.ok_injective e
  obtain ⟨⟨p1, m1⟩, f1, hb⟩ := bind_eq_ok hb
  obtain ⟨⟨_, _⟩, hb, e⟩ := bind_eq_ok hb
  cases Result.ok_injective e
  obtain ⟨⟨p2, m2⟩, f2, hb⟩ := bind_eq_ok hb
  obtain ⟨⟨_, _⟩, hb, e⟩ := bind_eq_ok hb
  cases Result.ok_injective e
  obtain ⟨⟨p3, m3⟩, f3, hb⟩ := bind_eq_ok hb
  obtain ⟨⟨_, _⟩, hb, e⟩ := bind_eq_ok hb
  cases Result.ok_injective e
  simp only [List.take_succ_cons, List.take_zero]
  rcases hl with rfl | ⟨hl, hm⟩
  · obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective (e1.symm.trans f1))
    obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective (e2.symm.trans f2))
    rw [netDDotR_quiet_end h6.1 h6.2 e3 f3]
  · rw [hl] at e1 e2 e3
    rw [hm] at f1 f2 f3
    rw [netDDotR_off_end e1, netDDotR_off_end e2, netDDotR_off_end e3, netDDotR_off_end f1,
      netDDotR_off_end f2, netDDotR_off_end f3]

/-! ### The byte -/

/-- Alike in what the CPU reads of the line, both LCDs off. -/
structure OffAlike (l m : NetLcdLine) : Prop where
  off : l.on = false
  off' : m.on = false
  oam : m.blocks.oamY = l.blocks.oamY ∧ m.blocks.oamX = l.blocks.oamX ∧
    m.blocks.oamT = l.blocks.oamT ∧ m.blocks.oamA = l.blocks.oamA
  vram : m.blocks.vram = l.blocks.vram

theorem OffAlike.write {l m : NetLcdLine} (h : OffAlike l m) (w : OamWr) :
    OffAlike (netWrite l w) (netWrite m w) := by
  obtain ⟨h1, h2, ⟨a0, a1, a2, a3⟩, h4⟩ := h
  have key : ∀ (p q r : Prop) [Decidable p] [Decidable q] [Decidable r]
      (k : ℕ) (v : U8), OffAlike
      { l with blocks := if p then { l.blocks with oamY := setAt l.blocks.oamY k v }
          else if q then { l.blocks with oamX := setAt l.blocks.oamX k v }
          else if r then { l.blocks with oamT := setAt l.blocks.oamT k v }
          else { l.blocks with oamA := setAt l.blocks.oamA k v } }
      { m with blocks := if p then { m.blocks with oamY := setAt m.blocks.oamY k v }
          else if q then { m.blocks with oamX := setAt m.blocks.oamX k v }
          else if r then { m.blocks with oamT := setAt m.blocks.oamT k v }
          else { m.blocks with oamA := setAt m.blocks.oamA k v } } := by
    intro p q r _ _ _ k v
    refine ⟨h1, h2, ?_, ?_⟩ <;> dsimp only
    · split_ifs <;> simp only [a0, a1, a2, a3, and_self]
    · split_ifs <;> exact h4
  exact key _ _ _ _ _

theorem offAlike_regs {l : NetLcdLine} (h : l.on = false) (w w' : Option (U16 × U8)) :
    OffAlike (netRegW l w) (netRegW l w') := by
  have key : ∀ w, OffAlike l (netRegW l w) := by
    intro w
    cases w with
    | none => exact ⟨h, h, ⟨rfl, rfl, rfl, rfl⟩, rfl⟩
    | some w =>
      unfold netRegW
      simp only [h, Bool.false_eq_true, ↓reduceIte]
      split
      · exact ⟨h, h, ⟨rfl, rfl, rfl, rfl⟩, rfl⟩
      · exact ⟨h, h, ⟨rfl, rfl, rfl, rfl⟩, rfl⟩
  obtain ⟨-, a1, ⟨a2, a3, a4, a5⟩, a6⟩ := key w
  obtain ⟨-, b1, ⟨b2, b3, b4, b5⟩, b6⟩ := key w'
  exact ⟨a1, b1, ⟨b2.trans a2.symm, b3.trans a3.symm, b4.trans a4.symm, b5.trans a5.symm⟩,
    b6.trans a6.symm⟩

theorem OffAlike.lcdDot {l m l' m' : NetLcdLine} (h : OffAlike l m) {i j : LineIn} {r o o'}
    (ha : netLcdDotR l (false, i) r = ok (o, l')) (hb : netLcdDotR m (false, j) r = ok (o', m')) :
    OffAlike l' m' := by
  unfold netLcdDotR offDot at ha hb
  simp only [Bool.false_and, Bool.false_eq_true, ↓reduceIte] at ha hb
  obtain ⟨_, a1, e⟩ := bind_eq_ok ha
  cases Result.ok_injective e
  obtain ⟨_, -, e⟩ := bind_eq_ok a1
  cases Result.ok_injective e
  obtain ⟨_, b1, e⟩ := bind_eq_ok hb
  cases Result.ok_injective e
  obtain ⟨_, -, e⟩ := bind_eq_ok b1
  cases Result.ok_injective e
  exact ⟨rfl, rfl, h.oam, h.vram⟩

theorem OffAlike.dot {l m l' m' : NetLcdLine} (h : OffAlike l m) {d w} {i j : LineIn} {o o'}
    (ha : netDDotR l (d, (w, (false, i))) = ok (o, l'))
    (hb : netDDotR m (d, (w, (false, j))) = ok (o', m')) : OffAlike l' m' := by
  cases d with
  | some d =>
    cases d with
    | none => exact h.lcdDot ha hb
    | some v => exact (h.write v).lcdDot ha hb
  | none =>
    obtain ⟨⟨_, _⟩, a1, ha⟩ := bind_eq_ok ha
    obtain ⟨⟨_, _⟩, b1, hb⟩ := bind_eq_ok hb
    cases w with
    | none =>
      cases Result.ok_injective ha; cases Result.ok_injective hb
      exact h.lcdDot (r := false) a1 b1
    | some w =>
      simp only [netFrees, Bool.false_and, Bool.false_eq_true, ↓reduceIte, bind_ok,
        Bool.true_or] at ha hb
      exact (h.write w).lcdDot (r := false) ha hb

/-- OAM's byte the CPU reads does not depend on the next access. -/
theorem netRead_ahead {l m : NetLcdLine} {x y : LineAcc} {a b : Ahead} {s : U8} {r : U16} {u v}
    (hq : AccQuiet x y) (hl : m = l ∨ OffAlike l m)
    (ha : netRead l (mcN x a s) r = ok u) (hb : netRead m (mcN y b s) r = ok v) : u = v := by
  obtain ⟨h1, h2, h3, -, h4, h5, -⟩ := hq
  unfold netRead mcN at ha hb
  simp only [h1, h2, h3, h4, h5] at ha hb
  rcases hl with rfl | hl
  · exact Result.ok_injective (ha.symm.trans hb)
  · rw [hl.off] at ha
    rw [hl.off'] at hb
    obtain ⟨⟨_, l1⟩, a1, ha⟩ := bind_eq_ok ha
    obtain ⟨⟨_, m1⟩, b1, hb⟩ := bind_eq_ok hb
    have h := hl.dot a1 b1
    simp only [netFrees, Bool.false_and, Bool.false_eq_true, ↓reduceIte, bind_ok] at ha hb
    split_ifs at ha hb <;> cases Result.ok_injective ha <;> cases Result.ok_injective hb
    · rfl
    · obtain ⟨h1, h2, h3, h4⟩ := h.oam
      have e : ∀ k, oamOf m1.blocks k = oamOf l1.blocks k := by
        intro k
        rcases k with _ | _ | _ | k
        exacts [h1, h2, h3, h4]
      have e' : ∀ a, netOamByte m1.blocks a = netOamByte l1.blocks a := by
        intro a; unfold netOamByte; rw [e]
      exact (e' _).symm
    · rfl

/-- Nor does VRAM's. -/
theorem netVramRead_ahead {l m : NetLcdLine} {x y : LineAcc} {a b : Ahead} {s : U8} {r : U16}
    {u v} (hq : AccQuiet x y) (hl : m = l ∨ OffAlike l m)
    (ha : netVramRead l (mcN x a s) r = ok u) (hb : netVramRead m (mcN y b s) r = ok v) :
    u = v := by
  obtain ⟨h1, h2, h3, -, h4, h5, -⟩ := hq
  unfold netVramRead mcN at ha hb
  simp only [h1, h2, h3, h4, h5] at ha hb
  rcases hl with rfl | hl
  · exact Result.ok_injective (ha.symm.trans hb)
  · rw [hl.off] at ha
    rw [hl.off'] at hb
    obtain ⟨⟨_, l1⟩, a1, ha⟩ := bind_eq_ok ha
    obtain ⟨⟨_, m1⟩, b1, hb⟩ := bind_eq_ok hb
    have h := hl.dot a1 b1
    simp only [netMode3, Bool.false_and, Bool.false_eq_true, ↓reduceIte, bind_ok] at ha hb
    cases Result.ok_injective ha; cases Result.ok_injective hb
    rw [h.vram]

/-! ### The line's M-cycle -/

theorem netMR_ahead {l m n n' : NetLcdLine} {x y : LineAcc} {a b : Ahead} {s : U8} {os os' u v}
    (hq : AccQuiet x y) (hl : m = l ∨ OffAlike l m)
    (ha : netMR l (mcN x a s, x.read) = ok ((os, u), n))
    (hb : netMR m (mcN y b s, y.read) = ok ((os', v), n')) : os.take 3 = os'.take 3 ∧ u = v := by
  have hl' : m = l ∨ l.on = false ∧ m.on = false := hl.imp_right fun h => ⟨h.off, h.off'⟩
  unfold netMR at ha hb
  obtain ⟨⟨_, _⟩, e, ha⟩ := bind_eq_ok ha
  obtain ⟨⟨_, _⟩, f, hb⟩ := bind_eq_ok hb
  have he := netM_ends hq hl' e f
  simp only [hq.read] at hb
  cases hr : x.read with
  | none =>
    simp only [hr] at ha hb
    cases Result.ok_injective ha; cases Result.ok_injective hb
    exact ⟨he, rfl⟩
  | some r =>
    simp only [hr] at ha hb
    obtain ⟨_, a1, ha⟩ := bind_eq_ok ha
    obtain ⟨_, b1, hb⟩ := bind_eq_ok hb
    cases Result.ok_injective ha; cases Result.ok_injective hb
    exact ⟨he, congrArg some (netRead_ahead hq hl a1 b1)⟩

theorem netPre_alike (l : NetLcdLine) (w w' : Option (U16 × U8)) :
    netPre l w' = netPre l w ∨ OffAlike (netPre l w) (netPre l w') := by
  unfold netPre
  cases h : l.on with
  | true => exact Or.inl rfl
  | false => exact Or.inr (offAlike_regs h w w')

/-- What the netlist's line gives the CPU in an M-cycle does not depend on the
access the CPU makes next: the same byte, and mode 3 ending in the same of the
first three dots or in none of them. -/
theorem netSVF_ahead {l n n' : NetLcdLine × U8} {f : AccF} {a b : Ahead} {os os' u v}
    (hq : AccQuiet (dmaVramN l.1 (f l.1 a)).1 (dmaVramN l.1 (f l.1 b)).1)
    (hv : (dmaVramN l.1 (f l.1 b)).2 = (dmaVramN l.1 (f l.1 a)).2)
    (ha : netSVF l (f, a) = ok ((os, u), n)) (hb : netSVF l (f, b) = ok ((os', v), n')) :
    os.take 3 = os'.take 3 ∧ u = v := by
  unfold netSVF netSVD at ha hb
  simp only at ha hb
  generalize dmaVramN l.1 (f l.1 a) = x at *
  generalize dmaVramN l.1 (f l.1 b) = y at *
  obtain ⟨x, w⟩ := x
  obtain ⟨y, w'⟩ := y
  cases hv
  replace hq : AccQuiet x y := hq
  unfold netSV netS at ha hb
  obtain ⟨l0, a0, ha⟩ := bind_eq_ok ha
  obtain ⟨l0', b0, hb⟩ := bind_eq_ok hb
  have e0 : l0' = l0 := by
    unfold netVW at a0 b0
    cases hw : w.write with
    | none =>
      simp only [hw] at a0 b0
      exact (Result.ok_injective (a0.symm.trans b0)).symm
    | some t =>
      simp only [hw] at a0 b0
      unfold netVramWriteS netLands mcN at a0 b0
      simp only [hq.dma, hq.read, hq.first, hq.second] at a0 b0
      exact (Result.ok_injective (a0.symm.trans b0)).symm
  subst e0
  obtain ⟨⟨⟨_, _⟩, _⟩, a1, ha⟩ := bind_eq_ok ha
  obtain ⟨⟨⟨_, _⟩, _⟩, b1, hb⟩ := bind_eq_ok hb
  obtain ⟨⟨⟨_, _⟩, _⟩, a2, a1⟩ := bind_eq_ok a1
  obtain ⟨⟨⟨_, _⟩, _⟩, b2, b1⟩ := bind_eq_ok b1
  have hm := netMR_ahead hq (netPre_alike _ _ _) a2 b2
  cases Result.ok_injective a1; cases Result.ok_injective b1
  obtain ⟨_, a3, ha⟩ := bind_eq_ok ha
  obtain ⟨_, b3, hb⟩ := bind_eq_ok hb
  cases Result.ok_injective ha; cases Result.ok_injective hb
  refine ⟨hm.1, ?_⟩
  have hv : _ = _ := hm.2
  simp only at hv ⊢
  rw [hv, hq.regRead]
  congr 1
  unfold netVRP at a3 b3
  cases hr : w.read with
  | none =>
    simp only [hr] at a3 b3
    exact Result.ok_injective (a3.symm.trans b3)
  | some r =>
    simp only [hr, netVR] at a3 b3
    obtain ⟨_, a4, a3⟩ := bind_eq_ok a3
    obtain ⟨_, b4, b3⟩ := bind_eq_ok b3
    cases Result.ok_injective a3; cases Result.ok_injective b3
    exact congrArg some (netVramRead_ahead hq (netPre_alike _ _ _) a4 b4)

/-! ### The bus -/

theorem busAt_next (o : Option sm83.relation.Access) (a b : U16) {e : Nat} (h : e < 4) :
    busAt o a e = busAt o b e := by
  unfold busAt; rw [ite_eq_left h, ite_eq_left h]

theorem freeEdge_next (o : Option sm83.relation.Access) (l : NetLcdLine) (a b : Ahead) {e : Nat}
    (h : e < 4) : freeEdge o l a e = freeEdge o l b e := by
  unfold freeEdge; rw [busAt_next o _ (aheadAddr b) h]

theorem freeEdge_later (o : Option sm83.relation.Access) (l : NetLcdLine) (a b : Ahead) {e : Nat}
    (h : 4 ≤ e) : FreeQuiet (freeEdge o l a e) (freeEdge o l b e) := by
  have h1 : ∀ n, busAt o n e = (false, n, 255#u8) := fun n => by
    unfold busAt; rw [ite_eq_right (by omega)]
  unfold freeEdge FreeQuiet
  simp only [h1]
  exact ⟨trivial, trivial⟩

/-- What the closed machine's line takes is alike but for the next access's
address. -/
theorem lineDmaF_quiet {AccN MON : Type} {readN : AccN → Option U16}
    {writeN : AccN × MON → Option OamWr} {vwriteN : AccN × MON → Option (U16 × U8)}
    {byteN : DmaNOut × MON → U8} (acc : AccN → Option sm83.relation.Access)
    (x : AccN × (DmaNOut × MON)) (l : NetLcdLine) (a b : Ahead) :
    let f := lineDmaF readN writeN vwriteN (fun m => freeAt (acc m.1)) byteN x
    AccQuiet (dmaVramN l (f l a)).1 (dmaVramN l (f l b)).1 ∧
      (dmaVramN l (f l b)).2 = (dmaVramN l (f l a)).2 := by
  have h0 : freeAt (acc x.1) l b 0 = freeAt (acc x.1) l a 0 := by
    unfold freeAt
    rw [freeEdge_next _ _ b a (by simp), freeEdge_next _ _ b a (by simp)]
  have h1 : freeAt (acc x.1) l b 1 = freeAt (acc x.1) l a 1 := by
    unfold freeAt
    rw [freeEdge_next _ _ b a (by simp), freeEdge_next _ _ b a (by simp)]
  have h2 : FreeQuiet (freeAt (acc x.1) l a 2).1 (freeAt (acc x.1) l b 2).1 :=
    freeEdge_later _ _ _ _ (by simp)
  have h3 : FreeQuiet (freeAt (acc x.1) l a 2).2 (freeAt (acc x.1) l b 2).2 :=
    freeEdge_later _ _ _ _ (by simp)
  dsimp only
  unfold lineDmaF lineDmaN dmaVramN
  dsimp only
  cases vramSrc x.2.1.2.1 with
  | none => exact ⟨⟨rfl, rfl, rfl, rfl, h0, h1, h2, h3⟩, rfl⟩
  | some v => exact ⟨⟨rfl, rfl, rfl, rfl, h0, h1, h2, h3⟩, rfl⟩

theorem endOf_last {f g : List Bool} (h : f.take 3 = g.take 3) : EndToLast (endOf f) (endOf g) := by
  have hk : ∀ k, k < 3 → f.getD k false = g.getD k false := by
    intro k hk
    rw [List.getD_eq_getElem?_getD, List.getD_eq_getElem?_getD,
      ← List.getElem?_take_of_lt hk, ← List.getElem?_take_of_lt (l := g) hk, h]
  intro k hk7
  unfold endOf
  rw [hk 0 (by omega), hk 1 (by omega), hk 2 (by omega)]
  unfold ppu.display.timing.relation.ends_at
  have h7 : ¬ (7#u8 = k) := by intro e; subst e; simp at hk7
  split_ifs <;> simp [h7]

open ceres_core.cpu in
/-- All the Kani claims the whole DMG takes: the blocks' (`BlocksKani`), the
bus side's, the SM83's (an instruction, the reads ahead, an entry, HALT and
its wake, the bus locks, the write's instruction and its last line), and the WY
match's edges. -/
structure KaniClaims : Prop extends BlocksKani where
  busSide : bus_side.KaniBusSide
  instruction : KaniInstruction
  ahead : KaniAhead
  entry : KaniEntry
  halted : KaniHalted
  wake : KaniWake
  lockBegins : KaniLockBegins
  locked : KaniLocked
  writesLines : KaniWritesLines
  lastLine : KaniLastLine
  wyEdge : KaniWyEdge
  wyReset : KaniWyReset

section
variable {Ls Mn Js An Lk AccN MON JON AON X : Type}

/-- What the bus gives the CPU, but for IF as the M-cycle ends, the STAT
line's rises and mode 3's ends. -/
structure SameSeen (o p : BusOutN Lk MON JON AON) : Prop where
  locks : o.1.1.1.1.1 = p.1.1.1.1.1
  mem : o.1.1.1.1.2.1 = p.1.1.1.1.2.1
  byte : lineRead o.1.1.1.1.2.2 = lineRead p.1.1.1.1.2.2
  lcd : o.1.1.1.2.1.1.1 = p.1.1.1.2.1.1.1
  timer : o.1.1.1.2.1.2.1 = p.1.1.1.2.1.2.1
  ifRead : o.1.1.1.2.1.2.2.1 = p.1.1.1.2.1.2.2.1
  mid : o.1.1.1.2.1.2.2.2.1 = p.1.1.1.2.1.2.2.2.1
  ports : o.1.1.1.2.2 = p.1.1.1.2.2
  apu : o.2 = p.2

/-- The netlist's bus gives the CPU the same whatever it does next. -/
theorem bus_ahead {locksN : NetLcdLine × U8 → Lk} {readN : AccN → Option U16}
    {writeN : AccN × MON → Option OamWr} {vwriteN : AccN × MON → Option (U16 × U8)}
    {byteN : DmaNOut × MON → U8} (acc : AccN → Option sm83.relation.Access)
    {perAccN : AccN → periph.PInN} {memN : Mn → (AccN × Lk) × DmaNOut → Result (MON × Mn)}
    {apuN : An → AccN → Result (AON × An)} {s s1 s2} {i : AccN} {a b : Ahead} {x : X}
    {o p : BusOutN Lk MON Unit AON}
    (ha : busAhead locksN netSVF (lineDmaF readN writeN vwriteN (fun m => freeAt (acc m.1)) byteN)
      (dmaMemN perAccN memN) (per3N perAccN) (noSide (A := AccN)) (noJoy (A := AccN) (X := X)) apuN
      s ((i, a), x) = ok (o, s1))
    (hb : busAhead locksN netSVF (lineDmaF readN writeN vwriteN (fun m => freeAt (acc m.1)) byteN)
      (dmaMemN perAccN memN) (per3N perAccN) (noSide (A := AccN)) (noJoy (A := AccN) (X := X)) apuN
      s ((i, b), x) = ok (p, s2)) : SameSeen o p := by
  unfold busAhead bus ppu video at ha hb
  obtain ⟨⟨⟨⟨_, _⟩, _⟩, _⟩, a1, ha⟩ := bind_eq_ok ha
  obtain ⟨⟨⟨⟨_, _⟩, _⟩, _⟩, b1, hb⟩ := bind_eq_ok hb
  obtain ⟨⟨u, _⟩, a2, ha⟩ := bind_eq_ok ha
  obtain ⟨⟨v, _⟩, b2, hb⟩ := bind_eq_ok hb
  cases Result.ok_injective ha; cases Result.ok_injective hb
  obtain ⟨rfl, -⟩ := Prod.mk.inj (Result.ok_injective (a2.symm.trans b2))
  obtain ⟨⟨⟨_, _⟩, _⟩, a3, a1⟩ := bind_eq_ok a1
  obtain ⟨⟨⟨_, _⟩, _⟩, b3, b1⟩ := bind_eq_ok b1
  obtain ⟨⟨_, _⟩, -, a1⟩ := bind_eq_ok a1
  obtain ⟨⟨_, _⟩, -, b1⟩ := bind_eq_ok b1
  cases Result.ok_injective a1; cases Result.ok_injective b1
  obtain ⟨⟨⟨_, _⟩, _⟩, a4, a3⟩ := bind_eq_ok a3
  obtain ⟨⟨⟨_, _⟩, _⟩, b4, b3⟩ := bind_eq_ok b3
  obtain ⟨⟨_, _⟩, -, a3⟩ := bind_eq_ok a3
  obtain ⟨⟨_, _⟩, -, b3⟩ := bind_eq_ok b3
  cases Result.ok_injective a3; cases Result.ok_injective b3
  obtain ⟨⟨⟨lk, mo, os⟩, _⟩, a5, a4⟩ := bind_eq_ok a4
  obtain ⟨⟨⟨lk', mo', os'⟩, _⟩, b5, b4⟩ := bind_eq_ok b4
  obtain ⟨⟨_, _⟩, a6, a4⟩ := bind_eq_ok a4
  obtain ⟨⟨_, _⟩, b6, b4⟩ := bind_eq_ok b4
  cases Result.ok_injective a4; cases Result.ok_injective b4
  unfold feedback at a5 b5
  obtain ⟨⟨m, _⟩, a7, a5⟩ := bind_eq_ok a5
  obtain ⟨⟨m', _⟩, b7, b5⟩ := bind_eq_ok b5
  have hm := (Prod.mk.inj (Result.ok_injective (a7.symm.trans b7))).1
  obtain ⟨⟨_, _⟩, a8, a5⟩ := bind_eq_ok a5
  obtain ⟨⟨_, _⟩, b8, b5⟩ := bind_eq_ok b5
  have ha5 := Result.ok_injective a5
  have hb5 := Result.ok_injective b5
  simp only [Prod.mk.injEq] at ha5 hb5
  obtain ⟨⟨rfl, rfl, rfl⟩, -⟩ := ha5
  obtain ⟨⟨rfl, rfl, rfl⟩, -⟩ := hb5
  subst hm
  dsimp only [iterate] at a8 b8
  obtain ⟨⟨⟨f, u1⟩, _⟩, a9, a8⟩ := bind_eq_ok a8
  obtain ⟨⟨⟨g, v1⟩, _⟩, b9, b8⟩ := bind_eq_ok b8
  simp only [bind_ok] at a8 b8
  have ha8 := Result.ok_injective a8
  have hb8 := Result.ok_injective b8
  simp only [Prod.mk.injEq] at ha8 hb8
  obtain ⟨rfl, -⟩ := ha8
  obtain ⟨rfl, -⟩ := hb8
  obtain ⟨hq, hv⟩ := lineDmaF_quiet (readN := readN) (writeN := writeN) (vwriteN := vwriteN)
    (byteN := byteN) acc (i, m) s.1.1.1.1.1.1 a b
  obtain ⟨hf, rfl⟩ := netSVF_ahead hq hv a9 b9
  have he : EndToLast (endOf ([f].flatten)) (endOf ([g].flatten)) := endOf_last (by simpa using hf)
  obtain ⟨h1, h2, h3, h4, h5⟩ := perN_last (x := withEndP (perAccN i, [f].flatten)) he a6 b6
  exact ⟨rfl, rfl, rfl, h1, h2, h3, h4, h5, rfl⟩
/-- The byte the CPU takes and IF as H ends are alike. -/
theorem SameSeen.input {regs : Lk → U16 → U8} {apuRead : AON → U8}
    {o p : BusOutN Lk bus_side.SideOut Unit AON} (h : SameSeen o p) (a : CpuOut) :
    (cpuInN (readOfN regs apuRead a) p).byte = (cpuInN (readOfN regs apuRead a) o).byte ∧
      (cpuInN (readOfN regs apuRead a) p).mid = (cpuInN (readOfN regs apuRead a) o).mid := by
  obtain ⟨h1, h2, h3, h4, h5, h6, h7, h8, h9⟩ := h
  refine ⟨?_, h7.symm⟩
  simp only [cpuInN, readOfN, h1, h2, h3, h4, h5, h6, h8, h9]

open cpu in
/-- The netlist's CPU makes the access the probe found, as far as the line's
M-cycle takes it (`aheadOf`), but where a known difference of the CPU's excuses
the M-cycle, on either step's bytes, or the next one, from either's state. -/
theorem ahead_next (kc : KaniClaims)
    {n n0 n1 : Net} {c : CerCpu} (hr : RCpu n c)
    {regs : Lk → U16 → U8} {apuRead : AON → U8} {o p : BusOutN Lk bus_side.SideOut Unit AON}
    (h : SameSeen o p) (x : X) (h0 : cpuNextN (readOfN regs apuRead) n x o = ok n0)
    (h1 : cpuNextN (readOfN regs apuRead) n x p = ok n1) :
    let i := cpuInN (readOfN regs apuRead (cpuOutN n x)) o
    let j := cpuInN (readOfN regs apuRead (cpuOutN n x)) p
    KCpu n c i i ∨ KCpu n c j j ∨
      ∃ d e, (∃ a, cerCpuA c i = ok (a, d)) ∧ (∃ a, cerCpuA c j = ok (a, e)) ∧
        (KCpu n0 d zeroIn zeroIn ∨ KCpu n1 e zeroIn zeroIn ∨
          aheadOf (cpuOutN n0 x) = aheadOf (cpuOutN n1 x)) := by
  obtain ⟨hb, hm⟩ := h.input (regs := regs) (apuRead := apuRead) (cpuOutN n x)
  obtain ⟨⟨_, _⟩, a0, h0⟩ := bind_eq_ok h0
  obtain ⟨⟨_, _⟩, a1, h1⟩ := bind_eq_ok h1
  cases Result.ok_injective h0; cases Result.ok_injective h1
  rcases probe_ahead_cpu kc.instruction kc.ahead kc.entry kc.halted kc.wake kc.lockBegins
    kc.locked kc.writesLines kc.lastLine hr hb hm x with
      k | k | ⟨m0, m1, d, e, ⟨_, b0⟩, hd, ⟨_, b1⟩, he, k⟩
  · exact Or.inl k
  · exact Or.inr (Or.inl k)
  · cases Result.ok_injective (a0.symm.trans b0)
    cases Result.ok_injective (a1.symm.trans b1)
    exact Or.inr (Or.inr ⟨d, e, hd, he, k.imp_right (Or.imp_right And.left)⟩)
end

open ceres_core.cpu ceres_core.dma in
/-- The probe of the closed machines (`closeAhead`) finds the access each CPU
makes next, as far as the line's M-cycle takes it: from related CPUs, on the
bus's outputs in the probe's step (`o0`, `p0`) and in the real one (`o`, `p`),
which are alike on the two sides and on the netlist's do not depend on the next
access (`bus_ahead`). But where a known difference of the CPU's excuses the
M-cycle, or the next. -/
theorem probe_is_next (kc : KaniClaims)
    {Lk MOC JOC AON AOC X : Type} {RMO : bus_side.SideOut → MOC → Prop} {RAO : AON → AOC → Prop}
    {regs : Lk → U16 → U8} {apuRead : AON → U8}
    {readC : CpuOut → BusOutC Lk MOC JOC AOC → U8}
    (hRead : ∀ a (o : BusOutN Lk bus_side.SideOut Unit AON) (p : BusOutC Lk MOC JOC AOC),
      BusOut (fun o p => DmaOut o.1 p.1 ∧ RMO o.2 p.2) periph.PerOut
      (fun _ _ => True) (fun _ _ => True) RAO o p → readOfN regs apuRead a o = readC a p)
    {n n0 n1 : Net} {c c0 c1 : CerCpu} (hr : RCpu n c) (x : X)
    {o0 o : BusOutN Lk bus_side.SideOut Unit AON} {p0 p : BusOutC Lk MOC JOC AOC}
    (h0 : BusOut (fun o p => DmaOut o.1 p.1 ∧ RMO o.2 p.2) periph.PerOut
      (fun _ _ => True) (fun _ _ => True) RAO o0 p0)
    (h1 : BusOut (fun o p => DmaOut o.1 p.1 ∧ RMO o.2 p.2) periph.PerOut
      (fun _ _ => True) (fun _ _ => True) RAO o p)
    (h : SameSeen o0 o)
    (hn0 : cpuNextN (readOfN regs apuRead) n x o0 = ok n0)
    (hn1 : cpuNextN (readOfN regs apuRead) n x o = ok n1)
    (hc0 : cpuNextC readC c x p0 = ok c0) (hc1 : cpuNextC readC c x p = ok c1) :
    KCpuIn (readOfN regs apuRead) readC n c x o0 p0 ∨
      KCpuIn (readOfN regs apuRead) readC n c x o p ∨
      KCpu n0 c0 zeroIn zeroIn ∨ KCpu n1 c1 zeroIn zeroIn ∨
      (aheadOf (cpuOutN n0 x) = aheadOf (cpuOutN n1 x) ∧
        aheadOf (cpuOutC c0 x) = aheadOf (cpuOutC c1 x)) := by
  obtain ⟨hO, -⟩ := cpu_driver kc.instruction kc.ahead kc.entry kc.halted kc.wake kc.lockBegins
    kc.locked (X := X) (RMO := RMO) (RAO := RAO) hRead
  rcases hO n c x hr with k | hout
  · exact Or.inl (Or.inl k)
  have i0 : cpuInC (readC (cpuOutC c x)) p0 = cpuInN (readOfN regs apuRead (cpuOutN n x)) o0 := by
    rw [← hout]; unfold cpuInC cpuInN; rw [← hRead _ _ _ h0, ← if_alike h0]
  have i1 : cpuInC (readC (cpuOutC c x)) p = cpuInN (readOfN regs apuRead (cpuOutN n x)) o := by
    rw [← hout]; unfold cpuInC cpuInN; rw [← hRead _ _ _ h1, ← if_alike h1]
  obtain ⟨hb, hm⟩ := h.input (regs := regs) (apuRead := apuRead) (cpuOutN n x)
  obtain ⟨⟨_, _⟩, a0, hn0⟩ := bind_eq_ok hn0
  obtain ⟨⟨_, _⟩, a1, hn1⟩ := bind_eq_ok hn1
  obtain ⟨⟨_, _⟩, b0, hc0⟩ := bind_eq_ok hc0
  obtain ⟨⟨_, _⟩, b1, hc1⟩ := bind_eq_ok hc1
  cases Result.ok_injective hn0; cases Result.ok_injective hn1
  cases Result.ok_injective hc0; cases Result.ok_injective hc1
  rw [i0] at b0
  rw [i1] at b1
  unfold KCpuIn
  rw [i0, i1]
  rcases probe_ahead_cpu kc.instruction kc.ahead kc.entry kc.halted kc.wake kc.lockBegins
    kc.locked kc.writesLines kc.lastLine hr hb hm x with
      k | k | ⟨m0, m1, d, e, ⟨_, e0⟩, ⟨_, e1⟩, ⟨_, e2⟩, ⟨_, e3⟩, k⟩
  · exact Or.inl (Or.inr k)
  · exact Or.inr (Or.inl (Or.inr k))
  · cases Result.ok_injective (a0.symm.trans e0)
    cases Result.ok_injective (b0.symm.trans e1)
    cases Result.ok_injective (a1.symm.trans e2)
    cases Result.ok_injective (b1.symm.trans e3)
    exact Or.inr (Or.inr k)
end ceres_core.sketch.dmg.line
