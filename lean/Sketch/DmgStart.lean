import Sketch.DmgLatchDma
import Sketch.DmgWy
import Sketch.DmgLatchRegs
open Aeneas Aeneas.Std Result ControlFlow

/-!
# Mode 3's start

Mode 3's start is a known difference where the guard on its latches does not hold
(`FedStartK`). What the guard asks follows from what the line holds as the M-cycle
starts (`StartHeld`): the latches of SCX, WY and WX and the match of WY at the
registers' bytes, the bus the access's, WX where a window can be, and ceres's
mixer at the line's SCX. What it leaves is `StartLeft`: the window at WX 0 beside
an object left of the screen, and a write of WX or WY in the start's dot.

- `start_left`: the start's dot, from what its edges and latches are.
- `dot_left`: a dot that is no known difference leaves the mixer's SCX what it
  was or the dot's, and past mode 3's first dot comes no start.
- `StartInv`: the M-cycle up to the start, dot by dot; a start is at the line's
  half dot `163` or `167`, so in the M-cycle from `161`, before mode 3.
- `km_smaller` to `ksvf_smaller`: so the known differences of the line's M-cycle,
  and of each layer over it, are the smaller ones.
-/

namespace ceres_core.sketch.dmg.line
open ceres_core.bisim ceres_core.glue ceres_core.linedot ceres_core.mode3
open ceres_netlist.render_edge (NetPipeline EdgeInputs)
open ceres_core.ppu.display.background.relation
open ceres_core.ppu.display.background.relation.rest (Free scan_inputs)
open ceres_netlist.oam_scan (NetScan)
open ceres_core.ppu.display.objects.relation (Line scan_ended ended_agrees scan_edge_at)
open ceres_core.rest (outInputs KaniScanEnded ScanIdle)
open ceres_core.ppu.display.glue.scan (line_of)
open ceres_core.ppu.display.glue.hblank (hblank_at)
open ceres_core.ppu.display.glue.vblank (vblank_at)
open ceres_core.ppu.display.glue.dma (DmaSeen)
open ceres_core.ppu.display.glue.wy (wy_follows)
set_option autoImplicit false


/-- What the search holds left of the screen can always be asked. -/
theorem lead_in_total (l : Mode3Loop) : ∃ b, objects.lead_in_objects l = ok b := by
  have key : ∀ (k : Nat) (any : Bool) (i : Usize), i.val + k = 10 →
      ∃ b, objects.lead_in_objects_loop l.mode3.run.objs any i = ok b := by
    intro k
    induction k with
    | zero =>
      intro any i hi
      unfold objects.lead_in_objects_loop
      rw [loop]
      have : ¬ i < MAX_OBJECTS := by simp only [MAX_OBJECTS]; scalar_tac
      simp [objects.lead_in_objects_loop.body, this]
    | succ k ih =>
      intro any i hi
      unfold objects.lead_in_objects_loop
      rw [loop]
      have h1 : i < MAX_OBJECTS := by simp only [MAX_OBJECTS]; scalar_tac
      obtain ⟨e, he, -⟩ := ceres_core.scan.spec_ok_exists
        (Array.index_usize_spec l.mode3.run.objs.entries i (by scalar_tac))
      obtain ⟨i', hi', hv⟩ := ceres_core.scan.spec_ok_exists
        (Usize.add_spec (x := i) (y := 1#usize) (by scalar_tac))
      simp only [objects.lead_in_objects_loop.body, h1, ↓reduceIte, he, bind_ok, hi']
      refine ih _ i' ?_
      have : i'.val = i.val + 1 := by simpa using hv
      omega
  exact key 10 false 0#usize (by simp)

/-- The loop's window registers are the PPU's. -/
theorem loop_of_window {p : ppu.Ppu} {l} (h : ppu.display.glue.loop_of p = ok l) :
    l.wx = p.core.wx ∧ l.wy_triggered = p.core.d.wy_match.triggered := by
  unfold ppu.display.glue.loop_of at h
  simp only [ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3PpuVram.wx,
    ppu.PpuCore.Insts.Ceres_corePpuDisplayMode3Mode3PpuVram.wy_triggered, bind_ok] at h
  repeat (obtain ⟨_, -, h⟩ := bind_eq_ok h)
  rw [Result.ok.injEq] at h
  subst h
  exact ⟨rfl, rfl⟩

/-- A start's registers and their latches alike, from what the line carries: the
window's match the same on both sides, and the line's own in it (`hhit`), the
latches the registers'. Left are an object at X 0 to 7 with the window at WX 0, and
the window off in a frame WY has matched in (`hop`). -/
theorem start_fits_of {l : Mode3Loop} {p : NetPipeline} {ly : U8} {e : Int} {b : Bool}
    (h : WyPipe ly e p) (he : -4 ≤ e) (he' : e < 904) (hly : ly.val < 144)
    (htr : l.wy_triggered = p.wy_latch)
    (hhit : l.window_enabled = true → p.wy = ly → p.wy_latch = true)
    (hop : l.window_enabled = false → l.wy_triggered = false)
    (hlc : (p.inputs.lcdc &&& 32#u8 != 0#u8) = l.window_enabled)
    (hob : (p.inputs.lcdc &&& 2#u8 != 0#u8) = l.objects_enabled)
    (hsx : writes.latch_holds p = ok true) (hwx : p.wx = l.wx)
    (h165 : l.window_enabled = true → l.wx.val ≤ 165)
    (hst : p.inputs.cpu_wr_sync = true → p.inputs.addr ≠ 65355#u16)
    (hb : objects.lead_in_objects l = ok b)
    (h0 : (l.window_enabled && l.wy_triggered) = true → l.wx = 0#u8 → b = false) :
    start_fits l p = ok true := by
  have hm : p.inputs.mode1 = false := by
    rw [h.mode1]; simp [mode1At, show ¬ e < -4 by omega, hly]
  have hl : p.inputs.ly = ly := by
    rw [h.lyIn]; simp [lyAt, show ¬ 904 ≤ e by omega, show ¬ ly.val = 153 by omega]
  have hs : p.wy_latch = false → p.sary = false := by
    intro hr
    have h2 := h.latch.2 (by rw [← h.mode1]; exact hm)
    rw [hr] at h2
    exact Bool.eq_false_iff.mpr fun c => by cases h2 c
  have hx : (p.inputs.cpu_wr_sync && decide (p.inputs.addr = 65355#u16)) = false := by
    cases hc : p.inputs.cpu_wr_sync
    · rfl
    · simp [hst hc]
  unfold start_fits
  simp only [window.window_live, writes.objects_as, lift, bind_ok, hb, hsx, LCDC_WIN_EN,
    LCDC_OBJ_EN, WX, LAST_WX, hlc, hob, htr, hm, hl, hx, hwx]
  rw [htr] at hop h0
  cases hen : l.window_enabled
  · have hr := hop hen
    simp [hr, hs hr]
  · cases hr : p.wy_latch
    · have h1 : ly ≠ p.wy := fun q => by
        have := hhit hen q.symm
        rw [hr] at this; cases this
      simp [h1, hs hr]
    · have h1 : l.wx ≤ 165#u8 := h165 hen
      by_cases c0 : l.wx = 0#u8
      · simp [c0, h0 (by simp [hen, hr]) c0]
      · simp [c0, h1]

/-- Ceres's match as mode 3 starts is the netlist's: the M-cycle's, `b`, or the
line's own (`hit`). Two half dots into it (`Mode3Start`) the line's is still to come,
and `b` has it. -/
theorem wy_match_at_start {p : ppu.Ppu} {b : Bool} {r : U8}
    (h : ppu.display.glue.wy.wy_follows p { matched := b, run := r } = ok true)
    (hon : p.core.lcdc &&& 128#u8 ≠ 0#u8) (hL : p.core.d.current_line.val < 144)
    (hs : p.pace.state = .Mode3Start ∨ p.pace.state = .FirstLineVramLock)
    (hr : r = 2#u8 ∨ r = 4#u8 ∨ r = 6#u8)
    (h2 : r = 2#u8 → lineHit (winOn p.core.lcdc) p.core.wy p.core.d.current_line = true →
      b = true) :
    p.core.d.wy_match.triggered =
      (b || lineHit (winOn p.core.lcdc) p.core.wy p.core.d.current_line) := by
  unfold wy_follows at h
  simp only [lift, bind_ok, ppu.LCDC_ON_B, if_neg hon] at h
  obtain ⟨sd, -, h⟩ := bind_eq_ok h
  split at h
  · simp at h
  obtain ⟨g, -, h⟩ := bind_eq_ok h
  cases g
  · simp at h
  simp only [↓reduceIte] at h
  have hL' : ¬ p.core.d.current_line ≥ ppu.display.LINES := by
    simp only [ppu.display.LINES, ppu.PX_HEIGHT]; scalar_tac
  rw [if_neg hL'] at h
  split at h
  · obtain ⟨b2, hb2, h⟩ := bind_eq_ok h
    obtain ⟨_, -, h⟩ := bind_eq_ok h
    obtain ⟨_, -, h⟩ := bind_eq_ok h
    have : b2 = false := by
      rcases hs with hs | hs <;> simpa [ppu.display.glue.wy.frame_starts, hs] using hb2.symm
    simp [this] at h
  obtain ⟨⟨st, b2⟩, hst, h⟩ := bind_eq_ok h
  have hst' : st = p.pace.state ∧ b2 = false := by
    rcases hs with hs | hs <;> rw [hs] at hst ⊢ <;>
      exact ⟨(congrArg Prod.fst (Result.ok_injective hst)).symm,
        (congrArg Prod.snd (Result.ok_injective hst)).symm⟩
  obtain ⟨rfl, rfl⟩ := hst'
  simp only [Aeneas.Std.uncurry_apply_pair, Bool.false_eq_true, ↓reduceIte] at h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨_, -, h⟩ := bind_eq_ok h
  obtain ⟨b6, h6, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq, Bool.and_eq_true] at h
  rw [h.2] at h6
  clear h
  have hit : ppu.display.glue.wy.hits p r =
      ok (lineHit (winOn p.core.lcdc) p.core.wy p.core.d.current_line) := by
    unfold ppu.display.glue.wy.hits lineHit winOn
    rcases hs with hs | hs <;> simp [hs, ppu.LCDC_WIN_EN_B, lift]
  unfold ppu.display.glue.wy.checked at h6
  obtain ⟨x, hx, h6⟩ := bind_eq_ok h6
  obtain rfl := Result.ok_injective (hit.symm.trans hx)
  obtain ⟨s2, hs2, h6⟩ := bind_eq_ok h6
  have : s2 = false := by
    rcases hs with hs | hs <;> rw [hs] at hs2 <;> exact (Result.ok_injective hs2).symm
  subst this
  rcases hr with rfl | rfl | rfl
  · have h2 := h2 rfl
    revert h2 h6
    generalize lineHit _ _ _ = x
    generalize p.core.d.wy_match.triggered = y
    cases b <;> cases x <;> cases y <;> simp
  all_goals simpa using h6

/-- How far into its line mode 3 starts: a line's, two half dots into the M-cycle;
line 0's after the LCD is turned on, six. -/
theorem start_place {n : NetLine} {c : CerFull} (hf : M3F n c)
    (ha : AtStart (slept c.loop).state) :
    (c.ppu.pace.state = .Mode3Start ∧ n.h.val = 163) ∨
      (c.ppu.pace.state = .FirstLineVramLock ∧ n.h.val = 167) := by
  obtain ⟨-, -, -, -, hh, hS, -⟩ := hf
  obtain ⟨-, hloop, hfd, hst⟩ := hS ha
  simp only [toLine] at hloop hfd hst
  have hw := first_dot_wait hfd
  obtain ⟨hp, -⟩ := loop_of_parts hloop
  have hne : c.loop.pace.state ≠ .Mode3 := by
    rw [hp]; rcases hst with h | h <;> rw [h.2.2] <;> simp
  rw [slept_pace hne] at hh
  rcases hst with ⟨h1, -, h2⟩ | ⟨h1, -, h2⟩
  · refine Or.inl ⟨h2, ?_⟩
    rw [h1, show c.loop.pace.wait = 1#i32 by rw [hp]; exact hw] at hh
    simpa using hh
  · refine Or.inr ⟨h2, ?_⟩
    rw [h1, show c.loop.pace.wait = 1#i32 by rw [hp]; exact hw] at hh
    simpa using hh

/-- What the line does not rule out as mode 3 starts: the window at WX 0 with an
object at X 0 to 7; a write of WX or WY landing in that very dot; or the window off
in a frame WY has matched in, which the netlist's line may still draw a pixel of
(`start_fits`). -/
def StartOpen (l : Mode3Loop) (i : FedIn) : Prop :=
  (l.window_enabled = false ∧ l.wy_triggered = true) ∨
  ((l.window_enabled && l.wy_triggered) = true ∧ l.wx = 0#u8 ∧
      objects.lead_in_objects l = ok true) ∨
    (i.2.1.1.cpu_wr_sync = true ∧ (i.2.1.1.addr = 65355#u16 ∨ i.2.1.1.addr = 65354#u16))

/-- What is left out where mode 3 starts: a start the guard turns away
(`FedStartK`), in one of the three cases the line does not rule out. -/
-- @difference-unshown
def StartLeft : StartDiff := fun x l i j => FedStartK x l i j ∧ StartOpen l i

/-- The bus over the start's dot, the CPU's write in its first edge at most: on
in the edge before only with it, its address held, SCX's byte the latch's. -/
structure StartBus (p : NetPipeline) (s : U8) (f : Free × Free) : Prop where
  before : p.inputs.cpu_wr_sync = true → f.1.cpu_wr_sync = true
  held : f.1.cpu_wr_sync = true → p.inputs.addr = f.1.addr
  over : f.2.cpu_wr_sync = false
  latch : writes.latch_holds p = ok true
  writes : writes.writes p (edgeOf true f.1) (edgeOf false f.2) s = ok true

/-- An equation of bytes holds if it holds of each. -/
theorem of_byte {f g : BitVec 8 → BitVec 8} (h : ∀ z, f z = g z) (z : U8) :
    (⟨f z.bv⟩ : U8) = ⟨g z.bv⟩ := congrArg _ (h z.bv)

/-- Bits 1 and 5 alike are each alike. -/
theorem bits_34 {x y : U8} (h : x &&& 34#u8 = y &&& 34#u8) :
    x &&& 32#u8 = y &&& 32#u8 ∧ x &&& 2#u8 = y &&& 2#u8 := by
  have k : ∀ z : U8, z &&& 32#u8 = (z &&& 34#u8) &&& 32#u8 ∧
      z &&& 2#u8 = (z &&& 34#u8) &&& 2#u8 := by
    intro z
    exact ⟨of_byte (f := fun z => z &&& 32#8) (g := fun z => (z &&& 34#8) &&& 32#8) (by decide) z,
      of_byte (f := fun z => z &&& 2#8) (g := fun z => (z &&& 34#8) &&& 2#8) (by decide) z⟩
  exact ⟨by rw [(k x).1, h, ← (k y).1], by rw [(k x).2, h, ← (k y).2]⟩

/-- A start whose latches are the registers', the WY match the line's: its guard
takes every edge but `StartOpen`'s. -/
-- @assumes scan-outputs
theorem start_left (kE : KaniScanEnded) {n : NetLine} {c : CerFull} {i : LineIn} {j : CerIn}
    (hr : RL .start n c) (htr : c.ppu.core.d.wy_match.triggered = n.pipe.wy_latch)
    (hw : WyPipe n.line.ly (n.h.val - 1) n.pipe)
    (hhit : winOn c.ppu.core.lcdc = true → c.ppu.core.wy = n.line.ly → n.pipe.wy_latch = true)
    (hlc : n.pipe.inputs.lcdc &&& 34#u8 = c.ppu.core.lcdc &&& 34#u8)
    (hf1 : i.2.1.1.lcdc &&& 34#u8 = c.ppu.core.lcdc &&& 34#u8)
    (hf2 : i.2.1.2.lcdc &&& 34#u8 = c.ppu.core.lcdc &&& 34#u8)
    (hm : i.2.1.1.mode1 = false ∧ i.2.1.2.mode1 = false)
    (hly : i.2.1.1.ly = n.line.ly ∧ i.2.1.2.ly = n.line.ly)
    (hwy : n.pipe.wy = c.ppu.core.wy) (hwx : n.pipe.wx = c.ppu.core.wx)
    (h165 : winOn c.ppu.core.lcdc = true → c.ppu.core.wx.val ≤ 165)
    (hb : StartBus n.pipe c.loop.mixer_scx i.2.1)
    (hk : ¬ StartOpen c.loop (fedIn n i)) :
    ¬ FedStartK (fedOf n) c.loop (fedIn n i) j := by
  obtain ⟨hat, ⟨hid, h167⟩, hm3⟩ := hr
  obtain ⟨bo, bw, -⟩ := m3f_bits hm3
  obtain ⟨-, -, hln, hl144, -, hS, -, -, -, h163, -⟩ := hm3
  obtain ⟨-, hloop, -, -⟩ := hS hat.1
  simp only [toLine] at hloop
  simp only [fedOf] at h167
  obtain ⟨lx, lt⟩ := loop_of_window hloop
  have hly' : n.line.ly.val < 144 := by scalar_tac
  rw [← lt] at htr
  obtain ⟨bi, hbi⟩ := lead_in_total c.loop
  simp only [StartOpen, fedIn, not_or, not_and] at hk
  obtain ⟨k0, k1, k2⟩ := hk
  have hwin : c.loop.window_enabled = winOn c.ppu.core.lcdc := bw
  have strobe : i.2.1.1.cpu_wr_sync = true → i.2.1.1.addr ≠ 65355#u16 ∧
      i.2.1.1.addr ≠ 65354#u16 := fun h => ⟨(k2 h).1, (k2 h).2⟩
  have hfit : start_fits c.loop n.pipe = ok true := by
    refine start_fits_of hw (by omega) (by omega) hly' htr (fun a e => hhit (hwin ▸ a) (hwy ▸ e))
      (fun a => Bool.eq_false_iff.mpr (k0 a)) ?_ ?_ hb.latch
      (hwx.trans lx.symm) (by rw [lx, hwin]; exact h165)
      (fun h => by rw [hb.held (hb.before h)]; exact (strobe (hb.before h)).1) hbi ?_
    · rw [hwin]; unfold winOn; rw [(bits_34 hlc).1]
    · rw [bo, (bits_34 hlc).2]
    · intro h1 h2
      cases bi
      · rfl
      · exact absurd hbi (k1 (by simpa using h1) h2)
  have q : ∀ {clk : Bool} {f : Free}, f.lcdc &&& 34#u8 = c.ppu.core.lcdc &&& 34#u8 →
      f.mode1 = false → (f.cpu_wr_sync = true → f.addr ≠ 65355#u16) →
      writes.quiet (edgeOf clk f) c.loop = ok true := fun {clk f} h1 h2 h3 =>
    quiet_of (c := { c with lag := 0 }) ⟨(bits_34 h1).1, by simp [(bits_34 h1).2]⟩ rfl bo bw h2 h3
  have hhold : window.window_holds c.loop n.pipe (edgeOf true i.2.1.1) (edgeOf false i.2.1.2) =
      ok true := by
    simp only [window.window_holds, window.window_live, window.window_waiting, bind_ok,
      window.holds_wx, window.keeps_unmatched, edgeOf, WX, WY, hb.over, hly.1, hly.2, hwy]
    have h1 : (c.loop.window_enabled && !c.loop.wy_triggered) = true →
        n.line.ly ≠ c.ppu.core.wy := by
      intro h e
      simp only [Bool.and_eq_true, Bool.not_eq_true'] at h
      have := hhit (hwin ▸ h.1) e.symm
      rw [← htr, h.2] at this
      cases this
    cases hs : i.2.1.1.cpu_wr_sync
    · cases hz : (c.loop.window_enabled && !c.loop.wy_triggered)
      · revert hz
        cases c.loop.window_enabled <;> cases c.loop.wy_triggered <;> simp
      · simp [h1 hz]
    · obtain ⟨s1, s2⟩ := strobe hs
      have s3 := hb.held hs
      cases hz : (c.loop.window_enabled && !c.loop.wy_triggered)
      · revert hz
        cases c.loop.window_enabled <;> cases c.loop.wy_triggered <;> simp [s1, s3]
      · simp [h1 hz, s1, s2, s3]
  rintro ⟨e, s', he, hg⟩
  obtain rfl := fed_edges_of kE hid (by simp only [fedOf]; omega) _ he
  simp only [fedIn, ceres_core.mode3.StartK, ceres_core.mode3.startInputs, fedOf, hfit,
    q hf1 hm.1 (fun h => (strobe h).1), q hf2 hm.2 (fun h => by simp [hb.over] at h), hb.writes,
    hhold, bind_ok] at hg
  simp [edgeOf] at hg

/-! ### What a dot leaves of the mixer's SCX, and of a start -/


/-- Ceres's line where mode 3 starts, in the state machine's words. -/
def OnStart (c : CerFull) : Prop := cerMode3.M3 c ∧ AtStart (slept c.loop).state

/-- Ceres's match of WY in the frame (`wy_follows`) follows the M-cycle through a
dot, however it began. -/
def Follows (c c' : CerFull) : Prop :=
  ∀ b b' : ppu.display.glue.wy.Began, b.run.val < 8 → ppu.display.glue.wy.dot_on b = ok b' →
    ppu.display.glue.wy.wy_follows c.ppu b = ok true →
      ppu.display.glue.wy.wy_follows c'.ppu b' = ok true

theorem Follows.of_held {c c' : CerFull} (h : OamHeld c.ppu c'.ppu) : Follows c c' :=
  fun _ _ h8 hb hw => h.follows h8 hb hw

open ceres_core.oam_write (setOam) in
/-- An OAM write is none of the match's. -/
theorem setOam_follows (p : ppu.Ppu) (k) (v : U8) (b : ppu.display.glue.wy.Began) :
    wy_follows (setOam p k v) b = wy_follows p b :=
  wy_follows_congr (p := p) (q := setOam p k v) rfl rfl rfl rfl rfl rfl rfl rfl rfl b

theorem cerPut_follows (c : CerFull) (w) (b : ppu.display.glue.wy.Began) :
    wy_follows (cerPut c w).ppu b = wy_follows c.ppu b := by
  cases w
  · rfl
  · exact setOam_follows _ _ _ b

theorem Follows.of_put {c c' : CerFull} {w : Option OamWr} (h : Follows (cerPut c w) c') :
    Follows c c' :=
  fun b b' h8 hb hw => h b b' h8 hb ((cerPut_follows c w b).trans hw)

theorem after_follows {c c' : CerFull} {p t} (h : afterM c p t c') : Follows c c' := by
  obtain ⟨l, rfl, -, -, -, h, -⟩ := h
  refine Follows.of_held ?_
  rw [cerMode3.hGet] at h
  exact h

/-- What a dot of mode 3 leaves is no start of it. -/
theorem after_no_start {c c' : CerFull} {p t} (h : afterM c p t c')
    (ht : p = false → ¬ AtStart (slept t).state) : ¬ OnStart c' := by
  obtain ⟨l, rfl, hlt, -, -, -, -, hend⟩ := h
  rintro ⟨⟨-, h1⟩, h2⟩
  cases p with
  | false => exact ht rfl (by rw [← hlt]; exact h2)
  | true =>
    rcases (hend rfl).1 with ⟨-, h⟩ | ⟨-, h⟩
    · rw [vblank_not_m3 (by rwa [cerMode3.hGet] at h)] at h1; cases h1
    · rw [hblank_not_m3 (by rwa [cerMode3.hGet] at h)] at h1; cases h1

/-- A dot of mode 3 past its first, not left out: what it keeps, and no start
after it. -/
theorem m3_dot_left (kc : LineKani) {n : NetLine} {c c' : CerFull} {i : LineIn} {j : U8} {p}
    (hr : RL .mode3 n c) (hij : RDI i j) (hk : ¬ KDot n c i j)
    (hcf : cerFullDot c j = ok (p, c')) : (c'.ppu.core.mixer_scx = j ∧ Follows c c') ∧ ¬ OnStart c' := by
  have hr0 := hr
  obtain ⟨⟨g, hg, hlg⟩, hsi, hf⟩ := hr
  have h1 := (rl_m3_phase (Or.inr rfl) hr0)
  rcases mode3_fed_steps kc.mode3Dot kc.scanEnded c.lag (fedOf n) c.loop
      ⟨⟨g, hg, hlg⟩, hsi, by simp only [fedOf]; omega⟩ (fedIn n i) (inC c j) hij with
    h | ⟨os, sf, p1, t, hfed, hc, hout⟩
  · exact absurd (kdot_m3 hr0 h) hk
  rcases m3_hC kc.mode3Dot kc.glue kc.drawn kc.length kc.drawnRests j hr0 hc with h | ⟨c2, hc2,
      haft, hmx⟩
  · exact absurd (h i) hk
  obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective (hc2.symm.trans hcf))
  refine ⟨⟨hmx, after_follows haft⟩, after_no_start haft ?_⟩
  rintro rfl
  rcases hout.2.1 with h | h
  · exact related_not_start h
  · have hst := netFed_stop hfed
    rw [h.2.1] at hst
    exact absurd ((dotOut_ended hout.1).symm.trans (Result.ok_injective hst).symm) (by simp)

/-- Mode 3's first dot, not left out, keeps the same, and is no start again. -/
theorem start_dot_left (kc : LineKani) {n : NetLine} {c c' : CerFull} {i : LineIn} {j : U8} {p}
    (hr : RL .start n c) (hij : RDI i j) (hk : ¬ KDot n c i j)
    (hcf : cerFullDot c j = ok (p, c')) : c'.ppu.core.mixer_scx = j ∧ Follows c c' := by
  have hr0 := hr
  obtain ⟨hst, hsi, hf⟩ := hr
  have hst := starting_of_not_fedStartK kc.scanEnded hsi.1 hsi.2 hst.2
    (fun h => hk (kdot_start (i := i) (j := j) hr0 h))
  rcases mode3_start_fed_steps kc.mode3Start kc.scanEnded (fedOf n) c.loop ⟨hst, hsi.1, hsi.2⟩
      (fedIn n i) (inC c j) hij with h | ⟨os, sf, p1, t, hfed, hc, -⟩
  · exact absurd (kdot_start hr0 h) hk
  rcases m3_hCs kc.glue kc.length kc.firstLength j hr0 hst hc with h | ⟨c2, hc2, haft, hmx⟩
  · exact absurd (h i) hk
  obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective (hc2.symm.trans hcf))
  exact ⟨hmx, after_follows haft⟩

/-- The same beside an OAM DMA. -/
theorem m3_beside_left (kc : LineKani) {n : NetLine} {c c' : CerFull} {i : LineIn}
    {jd : U8 × DmaSeen} {p} (hr : RL .mode3 n c) (hij : RDIDm i jd) (hk : ¬ KDotD n c i jd)
    (hcf : cerM3Beside c jd = ok (p, c')) : (c'.ppu.core.mixer_scx = jd.1 ∧ Follows c c') ∧
      ¬ OnStart c' := by
  have hr0 := hr
  obtain ⟨⟨g, hg, hlg⟩, hsi, hf⟩ := hr
  have h1 := (rl_m3_phase (Or.inr rfl) hr0)
  rcases mode3_fed_steps kc.mode3Dot kc.scanEnded c.lag (fedOf n) c.loop
      ⟨⟨g, hg, hlg⟩, hsi, by simp only [fedOf]; omega⟩ (fedIn n i) (inCD c jd) hij with
    h | ⟨os, sf, p1, t, hfed, hc, hout⟩
  · exact absurd (kdotD_m3 hr0 h) hk
  rcases m3_hCD kc.mode3Dot kc.glue kc.drawn kc.length kc.drawnRests jd hr0 hc with
    h | ⟨c2, hc2, haft, hmx⟩
  · exact absurd (h i) hk
  obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective (hc2.symm.trans hcf))
  refine ⟨⟨hmx, after_follows haft⟩, after_no_start haft ?_⟩
  rintro rfl
  rcases hout.2.1 with h | h
  · exact related_not_start h
  · have hst := netFed_stop hfed
    rw [h.2.1] at hst
    exact absurd ((dotOut_ended hout.1).symm.trans (Result.ok_injective hst).symm) (by simp)

theorem start_beside_left (kc : LineKani) {n : NetLine} {c c' : CerFull} {i : LineIn}
    {jd : U8 × DmaSeen} {p} (hr : RL .start n c) (hij : RDIDm i jd) (hk : ¬ KDotD n c i jd)
    (hcf : cerM3Beside c jd = ok (p, c')) : c'.ppu.core.mixer_scx = jd.1 ∧ Follows c c' := by
  have hr0 := hr
  obtain ⟨hst, hsi, hf⟩ := hr
  have hks : ∀ {i}, FedStartK (fedOf n) c.loop (fedIn n i) (inCD c jd) → KDotD n c i jd :=
    fun h => Or.inl ⟨hr0, h⟩
  have hst := starting_of_not_fedStartK kc.scanEnded hsi.1 hsi.2 hst.2 (fun h => hk (hks h))
  rcases mode3_start_fed_steps kc.mode3Start kc.scanEnded (fedOf n) c.loop ⟨hst, hsi.1, hsi.2⟩
      (fedIn n i) (inCD c jd) hij with h | ⟨os, sf, p1, t, hfed, hc, -⟩
  · exact absurd (hks h) hk
  rcases m3_hCsD kc.glue kc.length kc.firstLength jd hr0 hst hc with h | ⟨c2, hc2, haft, hmx⟩
  · exact absurd (h i) hk
  obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Result.ok_injective (hc2.symm.trans hcf))
  exact ⟨hmx, after_follows haft⟩

/-- A dot of HBlank or VBlank keeps the same. -/
theorem rest_dot_left (kc : LineKani) {k : Phase} (hk : k = .hblank ∨ k = .vblank) {n : NetLine}
    {c c' : CerFull} {j : U8} {p} (hr : RL k n c) (hcf : cerFullDot c j = ok (p, c')) :
    OamKept c.ppu c'.ppu := by
  have hblank : hblank_at c.ppu = ok true → inScan c.mh = false → OamKept c.ppu c'.ppu := by
    intro hb hin
    obtain ⟨p', ints', -, hdot, -, -, -, hok, -⟩ := cer_hblank kc.hblank j hin hb
    obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective (hcf.symm.trans hdot))
    exact hok
  rcases hk with rfl | rfl
  · obtain ⟨-, ⟨-, -, hlo, -⟩, hmh, hb, -⟩ := hr
    simp only [idleOf] at hlo
    refine hblank hb ?_
    simp only [inScan, decide_eq_false_iff_not, not_and, not_le, hmh]
    omega
  · obtain ⟨-, hs, hmh, hvi, -, ⟨L, hL, -, hLy⟩, -⟩ := hr
    rcases hvi with hv | ⟨h153, h899, hb⟩
    · obtain ⟨p', ints', -, hdot, -, -, hok, -⟩ :=
        cer_vblank kc.vblank j (vb_guard hs hmh hL hLy) hv
      obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective (hcf.symm.trans hdot))
      exact hok
    · refine hblank hb ?_
      simp only [inScan, decide_eq_false_iff_not, not_and, not_le, hmh]
      omega

/-- Beside an OAM DMA too. -/
theorem rest_beside_left (kc : LineKani) {k : Phase} (hk : k = .hblank ∨ k = .vblank)
    {n : NetLine} {c c' : CerFull} {d : DmaSeen} {p} (hr : RL k n c)
    (hcf : cerBeside c d = ok (p, c')) : OamKept c.ppu c'.ppu := by
  have hblank : hblank_at c.ppu = ok true → OamKept c.ppu c'.ppu := by
    intro hb
    obtain ⟨q, i', hq, -, p', rfl, -, -, -, hok, -⟩ := hblank_beside (vram := c.vram) kc.hblank
      hb noInts d
    unfold cerBeside at hcf
    rw [hq, bind_ok] at hcf
    obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hcf)
    exact hok
  rcases hk with rfl | rfl
  · exact hblank hr.2.2.2.1
  · rcases hr.2.2.2.1 with hv | ⟨-, -, hb⟩
    · obtain ⟨q, i', hq, -, p', rfl, -, -, -, hok, -⟩ := vblank_beside (vram := c.vram) kc.vblank
        hv noInts d
      unfold cerBeside at hcf
      rw [hq, bind_ok] at hcf
      obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hcf)
      exact hok
    · exact hblank hb

/-- A dot of the scan keeps the same. -/
theorem scan_dot_left (kc : LineKani) {c c' : CerFull} {j : U8} {p}
    (hp : ScanPpu c) (h161 : c.mh.val ≤ 161) (hcf : cerFullDot c j = ok (p, c')) :
    OamKept c.ppu c'.ppu := by
  have lead : (c.mh.val = -7 ∨ c.mh.val = -5) → hblank_at c.ppu = ok true →
      OamKept c.ppu c'.ppu := by
    intro hh hb
    obtain ⟨p', ints', -, -, hdot, -, -, -, hok, -⟩ := cer_scan_lead kc.hblank j hh hb
    obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective (hcf.symm.trans hdot))
    exact hok
  rcases hp with h | h | h | h | h
  · exact lead (Or.inl h.1) h.2.1
  · exact lead (Or.inr h.1) h.2.1
  · obtain ⟨m, p', ints', -, -, hdot, -, -, hok, -⟩ := cer_scan_mid kc.scanGlue j ⟨h.1, h.2.1⟩ h.2.2
    obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective (hcf.symm.trans hdot))
    exact hok
  · obtain ⟨m, p', ints', -, -, -, hdot, -, -, hok, -⟩ := cer_scan_tail kc.glueScanTail j
      ⟨h.1, h.2.1⟩ h.2.2
    obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective (hcf.symm.trans hdot))
    exact hok
  · have := h.1; omega

/-- Beside an OAM DMA too. -/
theorem scan_beside_left (kc : LineKani) {c c' : CerFull} {d : DmaSeen} {p}
    (hp : ScanPpu c) (h161 : c.mh.val ≤ 161)
    (hio : ppu.display.glue.dma.in_oam d = ok true)
    (hcf : cerScanBeside c d = ok (p, c')) : OamKept c.ppu c'.ppu := by
  unfold cerScanBeside at hcf
  obtain ⟨m, -, hcf⟩ := bind_eq_ok hcf
  obtain ⟨⟨q, i⟩, hq, hcf⟩ := bind_eq_ok hcf
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hcf)
  have lead : hblank_at c.ppu = ok true → OamKept c.ppu (putDma q (seenDma c.ppu)) := by
    intro hb
    obtain ⟨q', i', hq', -, p', rfl, -, -, -, hok, -⟩ := hblank_beside (vram := c.vram) kc.hblank
      hb noInts d
    obtain ⟨rfl, -⟩ := Prod.mk.inj (Result.ok_injective (hq.symm.trans hq'))
    exact hok
  rcases hp with h | h | h | h | h
  · exact lead h.2.1
  · exact lead h.2.1
  · intro n
    obtain ⟨-, -, -, -, p2, i2, -, -, -, -, -, hd2, -, -, -, -, hk, -⟩ :=
      scan_dot_at_dma (vram := c.vram) kc.scanGlue (scan_next h.2.2 h.2.1) noInts n
        (Std.Array.repeat 40#usize 0#u8) d hio
    obtain ⟨rfl, -⟩ := Prod.mk.inj (Result.ok_injective (hq.symm.trans hd2))
    exact hk
  · intro n
    obtain ⟨-, p2, i2, -, -, -, hd2, -, -, -, hk, -⟩ :=
      tail_dot_at_dma (vram := c.vram) kc.glueScanTail h.2.2 noInts n
        (Std.Array.repeat 40#usize 0#u8) d hio
    obtain ⟨rfl, -⟩ := Prod.mk.inj (Result.ok_injective (hq.symm.trans hd2))
    exact hk
  · have := h.1; omega

/-- The mixer's SCX after a dot: what it was, or the dot's. -/
def MixerFrom (c c' : CerFull) (j : U8) : Prop :=
  c'.ppu.core.mixer_scx = c.ppu.core.mixer_scx ∨ c'.ppu.core.mixer_scx = j

/-- What a dot leaves of both: the mixer's SCX, and WY's match, followed. -/
def Left (c c' : CerFull) (j : U8) : Prop := MixerFrom c c' j ∧ Follows c c'

theorem _root_.ceres_core.glue.OamKept.left {c c' : CerFull} {j : U8} (h : OamKept c.ppu c'.ppu) : Left c c' j :=
  ⟨Or.inl h.mixer, Follows.of_held h.held⟩

/-- A dot with the LCD on leaves the mixer's SCX the dot's, WY's match followed,
and past mode 3's first dot no start. -/
theorem lcd_dot_left (kc : LineKani) {k : Phase} {n : NetLcdLine} {c c' : CerFull}
    {i : LcdIn} {j : CerLcdIn} {p} (hr : RLcd k n c) (hij : RDILcd i j) (hon : n.on = true)
    (hi : i.1 = true) (hk : ¬ KLcd n c i j)
    (hc : cerLcdDot c j = ok (p, c')) :
    Left c c' j.2 ∧ (k = .mode3 → ¬ OnStart c') ∧
      (k = .first → c'.ppu.pace.state ≠ .Mode3Start) := by
  have hK : ¬ KDot n.blocks c i.2 j.2 := fun h => hk (Or.inl (Or.inl ⟨hi, hon, h⟩))
  have hlc : lcdOn c.ppu = true := (rlcd_on hr).trans hon
  have hj : j.1 = true := hij.1.symm.trans hi
  unfold cerLcdDot at hc
  simp only [hlc, hj, ↓reduceIte] at hc
  by_cases hf : ppu.display.glue.lcd.first_from c.ppu = ok true
  · rw [ite_eq_left hf] at hc
    obtain ⟨p', i', hd, -, hdo, hok, -⟩ := first_dot_step (vram := c.vram) kc.first hf
    rw [hd, bind_ok] at hc
    obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective hc)
    refine ⟨hok.left, ?_, ?_⟩
    · rintro rfl
      exact absurd hf (rl_not_first kc.firstExcl hr.2)
    · rintro rfl
      obtain ⟨hlo, -⟩ := hr.2.1
      obtain ⟨-, -, ⟨d, hd1, hd2, -⟩, -⟩ := hr.2.2
      obtain ⟨d', hd3, hd4⟩ := hdo d hd1
      intro e
      rcases first_dot_state hd4 (by omega) with h | h | h | h | h <;> rw [h] at e <;> cases e
  · rw [ite_eq_right hf] at hc
    cases k with
    | off => exact absurd hr.1 (by simp [hon])
    | first =>
      obtain ⟨-, hfa, ⟨d, hdo, -, hd83⟩, -⟩ := hr.2.2
      exact absurd (first_from_of hfa hdo (by omega)) hf
    | scan =>
      obtain ⟨-, hhi, -⟩ := rl_scan_h hr.2
      obtain ⟨-, hsc, -, -, -, -, -, ⟨hp, -⟩, -⟩ := hr
      exact ⟨(scan_dot_left kc hp
        (by rw [← show n.blocks.h = c.mh from hsc.1]; omega) hc).left, by simp, by simp⟩
    | start => exact ⟨(start_dot_left kc hr.2 hij.2 hK hc).imp_left Or.inr, by simp, by simp⟩
    | mode3 =>
      obtain ⟨a, b⟩ := m3_dot_left kc hr.2 hij.2 hK hc
      exact ⟨a.imp_left Or.inr, fun _ => b, by simp⟩
    | hblank => exact ⟨(rest_dot_left kc (Or.inl rfl) hr.2 hc).left, by simp, by simp⟩
    | vblank => exact ⟨(rest_dot_left kc (Or.inr rfl) hr.2 hc).left, by simp, by simp⟩

open ceres_core.oam_write (setOam) in
/-- The same with a CPU's OAM write. -/
theorem write_dot_left (kc : LineKani) {k : Phase} {n : NetLcdLine} {c c' : CerFull}
    {i : WIn} {j : CerWIn} {p} (hr : RLcd k n c) (hij : RDIW i j)
    (hw : ∀ w, i.1 = some w → 65024 ≤ w.1.val ∧ w.1.val < 65184 ∧ n.blocks.h.val % 8 = 1)
    (hon : n.on = true) (hi : i.2.1 = true)
    (hk : ¬ KMDot n c i j) (hc : cerWDot c j = ok (p, c')) :
    Left c c' j.2.2 ∧ (k = .mode3 → ¬ OnStart c') ∧
      (k = .first → c'.ppu.pace.state ≠ .Mode3Start) := by
  obtain ⟨w, i⟩ := i
  obtain ⟨w', j⟩ := j
  obtain ⟨hww, hij⟩ := hij
  simp only at hww hij hi hw
  subst hww
  cases w with
  | none =>
    exact lcd_dot_left kc hr hij hon hi (fun h => hk (Or.inl h))
      (by simpa [cerWDot] using hc)
  | some x =>
    obtain ⟨hlo, hhi, h1⟩ := hw x rfl
    have hWK : ¬ WriteM c := fun h => hk (Or.inr ⟨x, rfl, Or.inl h⟩)
    have hK2 : ¬ KLcd (netWrite n x) { c with ppu := setOam c.ppu (x.1.val - 65024) x.2 } i j :=
      fun h => hk (Or.inr ⟨x, rfl, Or.inr h⟩)
    simp only [WriteM, not_or] at hWK
    obtain ⟨hodd, hscan, hb1, hf1, hf2, hf3⟩ := hWK
    have plain : (k = .off ∨ k = .first ∨ k = .hblank ∨ k = .vblank) →
        c.ppu.core.model = .DmgB → (locksOf c.ppu).oam_write_blocked = false →
        Left c c' j.2 ∧ (k = .mode3 → ¬ OnStart c') ∧
          (k = .first → c'.ppu.pace.state ≠ .Mode3Start) := by
      intro hk' hm hunl
      have hr0 : (rowOf c.ppu) ≠ 0#u8 ∧ (rowOf c.ppu) ≠ 160#u8 :=
        ⟨fun e => hodd (Or.inl ⟨hunl, Or.inl e⟩), fun e => hodd (Or.inl ⟨hunl, Or.inr e⟩)⟩
      have hwr := ceres_core.oam_write.write_plain (v := x.2) hlo hhi hm hunl hr0.1 hr0.2
      have hr1 := rlcd_write hk' hr hlo hhi hwr
      have h := lcd_dot_left kc hr1 hij (by rw [netWrite_on]; exact hon) hi hK2
        (by simpa [cerWDot, hwr] using hc)
      exact ⟨⟨h.1.1, Follows.of_put (w := some x) h.1.2⟩, h.2⟩
    cases k with
    | scan => exact absurd (scan_write_state hr.2 (by omega)) hscan
    | off => exact absurd hr.1 (by simp [hon])
    | start => exact absurd (by omega) (start_not_E hr.2)
    | mode3 =>
      -- Ceres's lock is on: the write does nothing.
      have hm3 := hr.2.2.2
      have hlock := mode3_locked hm3 hb1
      have hrow : (rowOf c.ppu) = 255#u8 ∨ (rowOf c.ppu).val < 8 := by
        by_cases e : (rowOf c.ppu) = 255#u8
        · exact Or.inl e
        · right
          by_contra hc8
          exact hodd (Or.inr ⟨hlock, e, by omega⟩)
      have hwr := ceres_core.oam_write.write_blocked (addr := x.1) (v := x.2)
        (in_frame_model (m3_in_frame hm3)) hlock hrow
      exact lcd_dot_left kc hr hij hon hi (fun h => hk (Or.inl h))
        (by simpa [cerWDot, hwr] using hc)
    | hblank =>
      exact plain (by simp) (frame_model (hblank_at_frame hr.2.2.2.2.1)) (hblank_unlocked hr.2)
    | vblank =>
      refine plain (by simp) ?_ (vblank_unlocked hr.2 (by omega))
      rcases hr.2.2.2.2.1 with hat | ⟨-, -, hat⟩
      · exact frame_model (vblank_at_frame hat)
      · exact frame_model (hblank_at_frame hat)
    | first =>
      exact plain (by simp) (frame_model (first_at_frame hr.2.2.2.1))
        (first_unlocked hr.2.1 hr.2.2 hf1 hf2 hf3)

theorem cerPut_mixer (c : CerFull) (w) :
    (cerPut c w).ppu.core.mixer_scx = c.ppu.core.mixer_scx := by
  cases w <;> rfl

theorem _root_.ceres_core.glue.OamKept.left_put {c c' : CerFull} {w : Option OamWr} {j : U8}
    (h : OamKept (cerPut c w).ppu c'.ppu) : Left c c' j :=
  ⟨Or.inl (h.mixer.trans (cerPut_mixer c w)), (Follows.of_held h.held).of_put⟩

/-- A dot of the line's, whatever is beside it: the mixer's SCX is the dot's, WY's
match is followed, and past mode 3's first dot no start comes. -/
theorem dot_left (kc : LineKani) {n : NetLcdLine} {c c' : CerFull} {x : DIn} {y : CerDIn} {p}
    (hi : RDID x y)
    (hw : ∀ w, x.2.1 = some w → 65024 ≤ w.1.val ∧ w.1.val < 65184 ∧ n.blocks.h.val % 8 = 1)
    (hon : n.on = true) (hx : x.2.2.1 = true)
    (hK : ¬ KDDot n c x y)
    (hc : cerDDot c y = ok (p, c')) :
    Left c c' y.2.2.2 ∧ (RLcd .mode3 n c → ¬ OnStart c') ∧
      (RLcd .first n c → c'.ppu.pace.state ≠ .Mode3Start) := by
  obtain ⟨hdma, hadr, hij⟩ := hi
  have hxy : y.1 = none → x.1 = none := by
    intro h
    rcases hdma with h' | ⟨h', -⟩
    · rw [h', h]; rfl
    · exact h'
  -- In one of the line's phases.
  have phase : ∀ k, RLcd k n c → ¬ KPhaseDot n c x y →
      Left c c' y.2.2.2 ∧ (k = .mode3 → ¬ OnStart c') ∧
        (k = .first → c'.ppu.pace.state ≠ .Mode3Start) := by
    intro k hr hK
    cases hy : y.1 with
    | none =>
      exact write_dot_left kc hr hij hw hon hx (fun h => hK (Or.inr ⟨hxy hy, h⟩))
        (by simpa [cerDDot, hy] using hc)
    | some e =>
      obtain ⟨d, w⟩ := e
      have hD : ¬ KDma n c x y := fun h => hK (Or.inl ⟨Or.inr (by simp [hy]), h⟩)
      have hwa : ∀ v, w = some v → 65024 ≤ v.1.val ∧ v.1.val < 65184 := by
        intro v hv
        rcases hdma with h | ⟨-, e, h⟩
        · exact hadr v (by rw [h, hy, ← hv]; rfl)
        · rw [hy] at h; cases h; cases hv
      have hlc : lcdOn c.ppu = true := (rlcd_on hr).trans hon
      have hjd : RDIDm x.2.2.2 (y.2.2.2, d) := hij.2.2
      simp only [cerDDot, hy, hlc, ↓reduceIte] at hc
      cases k with
      | off => exact absurd hr.1 (by simp [hon])
      | first => exact absurd (Or.inr (Or.inr (Or.inr (Or.inr (Or.inl hr))))) hD
      | scan => exact absurd (Or.inr (Or.inr (Or.inr (Or.inl hr)))) hD
      | mode3 =>
        have hr' : RLcd .mode3 (netPut n w) (cerPut c w) := by
          cases w with
          | none => exact hr
          | some v => exact rl_mode3_set hr (hwa v rfl).1 (hwa v rfl).2
        have hm3 : (!inScan c.mh && m3State c.ppu.pace.state) = true := by
          obtain ⟨h1, h2⟩ := m3_of hr.2.2.2
          simp [h1, h2]
        rw [rl_noscan (Or.inr (Or.inr (Or.inl rfl))) hr.2, hm3] at hc
        obtain ⟨a, b⟩ := m3_beside_left kc hr'.2 hjd (fun h => hD (Or.inr (Or.inr (Or.inr
          (Or.inr (Or.inr ⟨Or.inl hr, d, w, hy, h⟩)))))) (by simpa using hc)
        exact ⟨⟨Or.inr a.1, a.2.of_put⟩, fun _ => b, by simp⟩
      | start =>
        have hr' : RLcd .start (netPut n w) (cerPut c w) := by
          cases w with
          | none => exact hr
          | some v => exact rl_start_set hr (hwa v rfl).1 (hwa v rfl).2
        have hm3 : (!inScan c.mh && m3State c.ppu.pace.state) = true := by
          obtain ⟨h1, h2⟩ := m3_of hr.2.2.2
          simp [h1, h2]
        rw [rl_noscan (Or.inr (Or.inr (Or.inr rfl))) hr.2, hm3] at hc
        have a := start_beside_left kc hr'.2 hjd (fun h => hD (Or.inr (Or.inr (Or.inr
          (Or.inr (Or.inr ⟨Or.inr hr, d, w, hy, h⟩)))))) (by simpa using hc)
        exact ⟨⟨Or.inr a.1, a.2.of_put⟩, by simp, by simp⟩
      | hblank =>
        have hm3 : m3State c.ppu.pace.state = false := hblank_not_m3 hr.2.2.2.2.1
        have hr' : RLcd .hblank (netPut n w) (cerPut c w) := by
          cases w with
          | none => exact hr
          | some v => exact rl_hblank_set hr (hwa v rfl).1 (hwa v rfl).2
        rw [rl_noscan (Or.inl rfl) hr.2, hm3] at hc
        exact ⟨(rest_beside_left kc (Or.inl rfl) hr'.2 (by simpa using hc)).left_put, by simp,
          by simp⟩
      | vblank =>
        have hm3 : m3State c.ppu.pace.state = false := rl_rest_phase (Or.inr rfl) hr.2
        have hr' : RLcd .vblank (netPut n w) (cerPut c w) := by
          cases w with
          | none => exact hr
          | some v =>
            refine dma_write_rel (Or.inl ⟨rfl, ?_⟩) hr (hwa v rfl).1 (hwa v rfl).2
            rcases hr.2.2.2.2.1 with h | ⟨a, b, -⟩
            · exact h
            · exact absurd (Or.inr (Or.inr (Or.inl ⟨hon, a, b⟩))) hD
        rw [rl_noscan (Or.inr (Or.inl rfl)) hr.2, hm3] at hc
        exact ⟨(rest_beside_left kc (Or.inr rfl) hr'.2 (by simpa using hc)).left_put, by simp,
          by simp⟩
  by_cases hA : (∃ k, RLcd k n c) → KPhaseDot n c x y
  · -- In a scan a DMA has run in.
    obtain ⟨hds, hS⟩ : DScanL n c ∧ ¬ KScanDot n c x y := by
      by_contra h
      exact hK ⟨hA, fun h1 => by_contra fun h2 => h ⟨h1, h2⟩⟩
    have hds0 := hds
    obtain ⟨-, ⟨-, hp, hmh, -, hhi, -⟩, hrd⟩ := hds0
    have hmh' : c.mh.val ≤ 161 := by omega
    have hlo : -7 ≤ c.mh.val := by
      rcases hp with h | h | h | h | h <;> have := h.1 <;> omega
    refine ⟨?_, fun h => by have := (rl_m3_phase (Or.inr rfl) h.2).2.1; omega, fun h => by
      obtain ⟨-, hfa, ⟨d, hdo, -, hd83⟩, -⟩ := h.2.2
      exact absurd (first_from_of hfa hdo (by omega)) (scanPpu_first hp hmh')⟩
    have hx0 : x.2.1 = none := by
      by_contra h; exact hS (Or.inr (Or.inl h))
    have hlc : lcdOn c.ppu = true := scanPpu_lcdOn hp (by omega)
    cases hy : y.1 with
    | none =>
      have hy0 : y.2.1 = none := hij.1.symm.trans hx0
      have hyb : y.2.2.1 = true := hij.2.1.symm.trans hx
      have hc' : cerFullDot c y.2.2.2 = ok (p, c') := by
        simpa [cerDDot, hy, cerWDot, hy0, cerLcdDot, hlc, hyb, scanPpu_first hp (by omega)] using hc
      exact (scan_dot_left kc hp hmh' hc').left
    | some e =>
      obtain ⟨d, w⟩ := e
      have hio : ppu.display.glue.dma.in_oam d = ok true := by
        by_contra h
        exact hS (Or.inr (Or.inr (Or.inr (Or.inr (by rw [hy]; exact Or.inl h)))))
      have hwa : ∀ v, w = some v → 65024 ≤ v.1.val ∧ v.1.val < 65184 := by
        intro v hv
        rcases hdma with h | ⟨-, e, h⟩
        · exact hadr v (by rw [h, hy, ← hv]; rfl)
        · rw [hy] at h; cases h; cases hv
      obtain ⟨⟨-, hp', -⟩, -⟩ := dscan_write (n := n.blocks) hds.2 n.on w hwa
      have hmp : (cerPut c w).mh = c.mh := by cases w <;> rfl
      have hin : inScan c.mh = true := by
        simp only [inScan, decide_eq_true_eq]; omega
      have a := scan_beside_left kc (d := d) (c' := c') (p := p) hp' (by rw [hmp]; exact hmh') hio
        (by simpa [cerDDot, hy, hlc, hin, scanPpu_line hp (by omega)] using hc)
      exact a.left_put
  · obtain ⟨⟨k, hrk⟩, hP⟩ := Classical.not_imp.1 hA
    exact ⟨(phase k hrk hP).1, fun h => (phase .mode3 h hP).2.1 rfl,
      fun h => (phase .first h hP).2.2 rfl⟩

/-! ### A dot whose start is one the line follows -/

/-- An OAM write moves nothing the start reads. -/
theorem netPut_fields (n : NetLcdLine) (w : Option OamWr) :
    (netPut n w).blocks.h = n.blocks.h ∧ (netPut n w).blocks.line = n.blocks.line ∧
      (netPut n w).blocks.pipe = n.blocks.pipe ∧ (netPut n w).blocks.regs = n.blocks.regs ∧
      (netPut n w).on = n.on := by
  cases w with
  | none => exact ⟨rfl, rfl, rfl, rfl, rfl⟩
  | some w =>
    obtain ⟨-, hh, hp, -, hl⟩ := netWriteB_fields n.blocks w
    refine ⟨hh, hl, hp, ?_, netWrite_on n w⟩
    show (netWriteB n.blocks w).regs = n.blocks.regs
    unfold netWriteB; split_ifs <;> rfl

theorem cerPut_loop (c : CerFull) (w : Option OamWr) : (cerPut c w).loop = c.loop := by
  cases w <;> rfl

section
variable {S S' : StartDiff}

/-- What it takes for a dot's differences to be the smaller ones: that the start's
are, the dot's OAM write taken. -/
def Smaller (S S' : StartDiff) (n : NetLcdLine) (c : CerFull) (i : LineIn) : Prop :=
  ∀ w j, RLcd .start (netPut n w) (cerPut c w) →
    S (fedOf (netPut n w).blocks) (cerPut c w).loop (fedIn (netPut n w).blocks i) j →
    S' (fedOf (netPut n w).blocks) (cerPut c w).loop (fedIn (netPut n w).blocks i) j

theorem Smaller.klcd {n : NetLcdLine} {c : CerFull} {i : LcdIn} {j : CerLcdIn}
    (h : Smaller S S' n c i.2) (w : Option OamWr) (hk : KLcd (netPut n w) (cerPut c w) i j S) :
    KLcd (netPut n w) (cerPut c w) i j S' := by
  rcases hk with (⟨h1, h2, h3⟩ | h1) | h1
  · refine Or.inl (Or.inl ⟨h1, h2, ?_⟩)
    rcases h3 with ⟨a, b⟩ | h3
    · exact Or.inl ⟨a, h w _ ⟨h2, a⟩ b⟩
    · exact Or.inr h3
  · exact Or.inl (Or.inr h1)
  · exact Or.inr h1

theorem Smaller.kddot {n : NetLcdLine} {c : CerFull} {x : DIn} {y : CerDIn}
    (h : Smaller S S' n c x.2.2.2) (hk : KDDot n c x y S) : KDDot n c x y S' := by
  refine ⟨fun hr => ?_, hk.2⟩
  rcases hk.1 hr with ⟨h1, h2⟩ | ⟨h1, h2⟩
  · refine Or.inl ⟨h1, ?_⟩
    rcases h2 with h2 | h2 | h2 | h2 | h2 | ⟨hs, d, w, hy, h2⟩
    · exact Or.inl h2
    · exact Or.inr (Or.inl h2)
    · exact Or.inr (Or.inr (Or.inl h2))
    · exact Or.inr (Or.inr (Or.inr (Or.inl h2)))
    · exact Or.inr (Or.inr (Or.inr (Or.inr (Or.inl h2))))
    · refine Or.inr (Or.inr (Or.inr (Or.inr (Or.inr ⟨hs, d, w, hy, ?_⟩))))
      rcases h2 with ⟨a, b⟩ | h2
      · have hon : (netPut n w).on = true := by
          rw [(netPut_fields n w).2.2.2.2]
          rcases hs with hs | hs <;> exact hs.1
        exact Or.inl ⟨a, h w _ ⟨hon, a⟩ b⟩
      · exact Or.inr h2
  · refine Or.inr ⟨h1, ?_⟩
    rcases h2 with h2 | ⟨w, hw, h2 | h2⟩
    · exact Or.inl (h.klcd none h2)
    · exact Or.inr ⟨w, hw, Or.inl h2⟩
    · exact Or.inr ⟨w, hw, Or.inr (h.klcd (some w) h2)⟩
end

/-- A landing that is no known difference lands in mode 3 past its start, or not
at all. -/
theorem landed_mode3 (kC : ceres_core.mode3.KaniFetchAborted) (kL : KaniClearLands)
    {n : NetLcdLine} {c c1 : CerFull} {y : LandIn} (hK : ¬ KLand n c y)
    (h : cerLandIn c y = ok c1) : c1 = c ∨ (y ≠ none ∧ RLcd .mode3 (seenBy n c1) c1) := by
  cases y with
  | none => exact Or.inl (Result.ok_injective h).symm
  | some e =>
    obtain ⟨early, w⟩ := e
    by_cases hL : Lands c w
    · have hok : LandOk n c early := by
        by_contra hn
        exact hK ⟨early, w, rfl, hL, hn⟩
      obtain ⟨c', hc, hr, hb, -⟩ := land_steps kC kL hL hok
      obtain rfl := Result.ok_injective (hc.symm.trans h)
      refine Or.inr ⟨by simp, ?_⟩
      unfold seenBy; rw [ite_eq_left hb]; exact hr
    · simp only [cerLandIn, cerLand, ite_eq_right hL] at h
      exact Or.inl (Result.ok_injective h).symm

/-! ### The M-cycle up to mode 3's start -/

/-- The bytes the M-cycle's line holds the registers' latches at. -/
abbrev heldAt (m : NetLcdLine) (s : U8) (q : RegLatch) : U8 := regN (m, s) q

/-- The dot `d` of an M-cycle from the scan's last half dot (`161`), the only one
mode 3 starts in: the netlist's line at its place, its registers the M-cycle's
(`m`), their latches holding them, the bus the access's, WY's match the one the
M-cycle began with (`b`) or the line's; and ceres's related, the mixer's SCX held and
the match followed, or, after a write landed, past the start. In mode 3's states as
the M-cycle begins the line's match is in `b`, and so it is where mode 3 starts a dot
on. -/
structure StartInv (m : NetLcdLine) (o : Option sm83.relation.Access) (nx : U16) (s : U8)
    (b : Bool) (d : Nat)
    (n : NetLcdLine) (c : CerFull) : Prop where
  h : n.blocks.h.val = 161 + 2 * (d : Int)
  ly : n.blocks.line.ly = m.blocks.line.ly
  on : n.on = true
  regs : n.blocks.regs = m.blocks.regs
  wy : WyIn (winOn m.blocks.regs.lcdc) m.blocks.regs.wy b 160 n
  hit0 : d = 0 → m3State c.ppu.pace.state = true →
    lineHit (winOn m.blocks.regs.lcdc) m.blocks.regs.wy m.blocks.line.ly = true → b = true
  hit1 : d = 1 → m.blocks.line.ly.val < 144 → c.ppu.pace.state = .Mode3Start →
    lineHit (winOn m.blocks.regs.lcdc) m.blocks.regs.wy m.blocks.line.ly = true → b = true
  first : d = 0 → ∀ q, Ready q o (heldAt m s q) n.blocks.pipe
  going : 1 ≤ d → ∀ q, Going q o nx (heldAt m s q) (2 * d - 1) n.blocks.pipe
  data : 1 ≤ d → n.blocks.pipe.inputs.data = (busAt o nx (2 * d - 1)).2.2 ∧
    n.blocks.pipe.inputs.lcdc &&& 34#u8 = m.blocks.regs.lcdc &&& 34#u8
  kept : (LineRel n c ∧ c.ppu.core.mixer_scx = s ∧
      ∀ r : U8, r.val = 2 * d → wy_follows c.ppu { matched := b, run := r } = ok true) ∨
    (d = 3 ∧ ¬ OnStart c)

/-- What the dot `d` is given in it. -/
structure StartIn (m : NetLcdLine) (o : Option sm83.relation.Access) (a : Ahead) (s : U8)
    (d : Nat) (x : DIn) (y : LandIn × CerDIn) : Prop where
  le : d ≤ 3
  rel : RDID x y.2
  write : ∀ w, x.2.1 = some w → d = 0 ∧ 65024 ≤ w.1.val ∧ w.1.val < 65184
  lcd : d < 3 → x.2.2.1 = m.on
  free : ∀ f : Fin 4, f.val = d → x.2.2.2.2.1 = freeAt o m a f
  land : y.1 ≠ none → 2 ≤ d
  scx : d < 3 → y.2.2.2.2 = s

/-- The dots past an M-cycle's first keep the mixer's guard (`writes`): SCX's
strobe, up in the dot 1's first edge, holds its byte. -/
theorem going_writes {o : Option sm83.relation.Access} {nx : U16} {f : Free × Free} {d : Nat}
    {p : NetPipeline} {s : U8} (hd : 1 ≤ d) (h : Going .scx o nx s (2 * d - 1) p)
    (hs : ∀ v, o = some (.Write 65347#u16 v) → v = s) (hf : OnBus o nx d f)
    (hdt : p.inputs.data = (busAt o nx (2 * d - 1)).2.2) : StartBus p s f := by
  obtain ⟨f1, f2⟩ := hf
  have b2 : (busAt o nx (2 * d + 1)).1 = false := by
    rw [Bool.eq_false_iff]
    intro hc
    have := ((busAt_strobe o _ _).1 hc).1
    omega
  have g2 : f.2.cpu_wr_sync = false := (congrArg Prod.fst f2).trans b2
  have key : ∀ e, 2 * d - 1 ≤ e → (busAt o nx e).1 = true → d = 1 ∧ ∃ r v,
      o = some (.Write r v) ∧ busAt o nx 1 = (true, r, v) ∧ busAt o nx 2 = (true, r, v) := by
    intro e he hc
    obtain ⟨he', r, v, ho, -⟩ := (busAt_strobe o _ _).1 hc
    exact ⟨by omega, r, v, ho, by rw [ho]; rfl, by rw [ho]; rfl⟩
  have k1 : p.inputs.cpu_wr_sync = true → d = 1 ∧ ∃ r v, o = some (.Write r v) ∧
      busAt o nx 1 = (true, r, v) ∧ busAt o nx 2 = (true, r, v) := by
    intro hc
    rw [h.strobe] at hc
    exact key _ le_rfl hc
  have k2 : f.1.cpu_wr_sync = true → d = 1 ∧ ∃ r v, o = some (.Write r v) ∧
      busAt o nx 1 = (true, r, v) ∧ busAt o nx 2 = (true, r, v) := by
    intro hc
    exact key (2 * d) (by omega) ((congrArg Prod.fst f1).symm.trans hc)
  refine ⟨fun hc => ?_, fun hc => ?_, g2, ?_, ?_⟩
  · obtain ⟨rfl, r, v, -, -, b⟩ := k1 hc
    exact (congrArg Prod.fst f1).trans (congrArg Prod.fst b)
  · obtain ⟨rfl, r, v, -, a, b⟩ := k2 hc
    exact (h.addr.trans (congrArg (·.2.1) a)).trans
      ((congrArg (·.2.1) f1).trans (congrArg (·.2.1) b)).symm
  · unfold writes.latch_holds writes.strobes_scx
    cases hc : p.inputs.cpu_wr_sync
    · simp
    · obtain ⟨rfl, r, v, ho, a, -⟩ := k1 hc
      have e1 : p.inputs.addr = r := h.addr.trans (congrArg (·.2.1) a)
      have e2 : p.inputs.data = v := hdt.trans (congrArg (·.2.2) a)
      have e3 : p.scx = s := h.latch
      by_cases hr : r = 65347#u16
      · subst hr
        simp [e1, e2, e3, SCX, hs v ho]
      · simp [e1, SCX, hr]
  · cases hc : f.1.cpu_wr_sync
    · exact writes_quiet hc g2 h.latch
    · obtain ⟨rfl, r, v, ho, a, b⟩ := k2 hc
      have e0 : p.inputs.cpu_wr_sync = true := h.strobe.trans (congrArg Prod.fst a)
      have e1 : p.inputs.addr = r := h.addr.trans (congrArg (·.2.1) a)
      have e2 : f.1.addr = r := (congrArg (·.2.1) f1).trans (congrArg (·.2.1) b)
      have e3 : f.1.data = v := (congrArg (·.2.2) f1).trans (congrArg (·.2.2) b)
      have e4 : p.scx = s := h.latch
      simp only [writes.writes, writes.strobe_misses_start, writes.strobes_scx,
        writes.keeps_address, lift, edgeOf, SCX, hc, g2, e0, e1, e2, e3, e4, bind_ok]
      by_cases hr : r = 65347#u16
      · subst hr
        simp [hs v ho]
      · simp [hr]

theorem or_on_34 (z : U8) : (z ||| 128#u8) &&& 34#u8 = z &&& 34#u8 :=
  of_byte (f := fun z => (z ||| 128#8) &&& 34#8) (g := fun z => z &&& 34#8) (by decide) z

theorem mask_off_34 (z : U8) : (z &&& ~~~ ppu.LCDC_ON_B) &&& 34#u8 = z &&& 34#u8 := by
  have h : ~~~ ppu.LCDC_ON_B = 127#u8 := by unfold ppu.LCDC_ON_B; decide
  rw [h]
  exact of_byte (f := fun z => (z &&& 127#8) &&& 34#8) (g := fun z => z &&& 34#8) (by decide) z

theorem cerPut_m3 {c : CerFull} {w : Option OamWr} (h : OnStart (cerPut c w)) : OnStart c := by
  cases w <;> exact h

/-- So the start's differences are `StartLeft`'s. -/
-- @assumes scan-outputs
theorem StartInv.smaller (kE : KaniScanEnded) (kC : ceres_core.mode3.KaniFetchAborted)
    (kL : KaniClearLands) {m n : NetLcdLine} {o : Option sm83.relation.Access} {a : Ahead} {s : U8}
    {b : Bool} {d : Nat} {c c1 : CerFull} {x : DIn} {y : LandIn × CerDIn}
    (hI : StartInv m o (aheadAddr a) s b d n c) (hG : StartIn m o a s d x y) (hm : m.on = true)
    (hmh : m.blocks.h.val = 161)
    (hwv : ∀ (q : RegLatch) v, o = some (.Write q.addr v) → v = heldAt m s q)
    (hoff : offOk m.blocks.regs.lcdc m.blocks.regs.wx = true) (hK : ¬ KLand n c y.1)
    (h1 : cerLandIn c y.1 = ok c1) : Smaller FedStartK StartLeft (seenBy n c1) c1 x.2.2.2 := by
  intro w j hr hs
  refine ⟨hs, ?_⟩
  by_contra hk
  have hst : OnStart (cerPut c1 w) := ⟨m3_of hr.2.2.2, hr.2.1.1⟩
  have hst1 := cerPut_m3 hst
  rcases landed_mode3 kC kL hK h1 with rfl | ⟨-, h3⟩
  swap
  · exact related_not_start h3.2.1 hst1.2
  rcases hI.kept with ⟨hrel, hmx, hfo⟩ | ⟨-, h⟩
  swap
  · exact h hst1
  rw [seenBy_rel hrel] at hr hs hk
  obtain ⟨p1, p2, p3, p4, p5⟩ := netPut_fields n w
  have hphase := hr.2.2.2
  have hplace := start_place hphase hr.2.1.1
  obtain ⟨-, -, hln, hl144, -, -, -, -, -, h163, -⟩ := hphase
  have hh := hI.h
  rw [p1] at h163 hplace
  have hd : 1 ≤ d := by omega
  have hly : m.blocks.line.ly.val < 144 := by
    rw [p2, hI.ly] at hl144; scalar_tac
  have hrg := line_regs (Or.inl ⟨_, hr⟩)
  rw [cpu_registers_of_eq, p4, hI.regs] at hrg
  have hrg := Result.ok_injective hrg
  have e1 : (cerPut c1 w).ppu.core.wy = m.blocks.regs.wy := by rw [← hrg]; rfl
  have e2 : (cerPut c1 w).ppu.core.wx = m.blocks.regs.wx := by rw [← hrg]; rfl
  have e3 : m.blocks.regs.lcdc = (cerPut c1 w).ppu.core.lcdc &&& ~~~ ppu.LCDC_ON_B := by
    rw [← hrg]; rfl
  have e34 : m.blocks.regs.lcdc &&& 34#u8 = (cerPut c1 w).ppu.core.lcdc &&& 34#u8 := by
    rw [e3]; exact mask_off_34 _
  have ewin : winOn (cerPut c1 w).ppu.core.lcdc = winOn m.blocks.regs.lcdc := by
    unfold winOn; rw [(bits_34 e34).1]
  have hon : (cerPut c1 w).ppu.core.lcdc &&& 128#u8 ≠ 0#u8 := by
    have := (rlcd_on hr).trans hr.1
    simpa [lcdOn] using this
  have hmix : (cerPut c1 w).loop.mixer_scx = s := by
    rw [(m3f_bits hr.2.2.2).2.2, cerPut_mixer, hmx]
  let f : Fin 4 := ⟨d, by have := hG.le; omega⟩
  have hf : x.2.2.2.2.1 = freeAt o m a f := hG.free f rfl
  have T : ∀ e : Nat, e ≤ 2 * d + 1 → (freeEdge o m a e).lcdc &&& 34#u8 =
        (cerPut c1 w).ppu.core.lcdc &&& 34#u8 ∧ (freeEdge o m a e).mode1 = false ∧
        (freeEdge o m a e).ly = m.blocks.line.ly := by
    intro e he
    have ht := freeEdge_timed o m a e hm
    have := hG.le
    refine ⟨?_, ?_, ?_⟩
    · rw [← e34]; simp only [freeEdge, hm, ↓reduceIte]; exact or_on_34 _
    · rw [ht.mode1]
      simp only [mode1At, hmh]
      rw [ite_eq_right (by omega)]
      simp; omega
    · rw [ht.ly]
      simp only [lyAt, hmh]
      rw [ite_eq_right (by omega), ite_eq_right (by omega)]
  obtain ⟨t1, t2, t3⟩ := T (2 * d) (by omega)
  obtain ⟨u1, u2, u3⟩ := T (2 * d + 1) (by omega)
  have g := hI.going hd
  have hwy := hI.wy
  have hfo' : ∀ r : U8, r.val = 2 * d →
      wy_follows (cerPut c1 w).ppu { matched := b, run := r } = ok true := by
    intro r hr
    have := hfo r hr
    cases w with
    | none => exact this
    | some w => exact (wy_follows_congr (p := c1.ppu) (q := (cerPut c1 (some w)).ppu) rfl rfl rfl
        rfl rfl rfl rfl rfl rfl _).trans this
  have hly2 : (cerPut c1 w).ppu.core.d.current_line = m.blocks.line.ly := by
    rw [← line_of_ly hln, p2, hI.ly]
  -- The match both sides have there: the M-cycle's, or the line's.
  have hmatch : n.blocks.pipe.wy_latch = (b || lineHit (winOn m.blocks.regs.lcdc)
        m.blocks.regs.wy m.blocks.line.ly) ∧
      (cerPut c1 w).ppu.core.d.wy_match.triggered = (b || lineHit (winOn m.blocks.regs.lcdc)
        m.blocks.regs.wy m.blocks.line.ly) := by
    have hcy := hwy.cycle (by simp only [mode1At]; rw [ite_eq_right (by omega), hI.ly]; simp; omega)
    rw [hI.ly] at hcy
    have hlt := hG.le
    rw [← ewin, ← e1, ← hly2]
    have hL : (cerPut c1 w).ppu.core.d.current_line.val < 144 := by rw [hly2]; exact hly
    rcases hplace with ⟨hs3, h3⟩ | ⟨hs3, h3⟩
    · obtain rfl : d = 1 := by omega
      have hb := hI.hit1 rfl hly (by cases w <;> exact hs3)
      rw [← ewin, ← e1, ← hly2] at hb hcy
      refine ⟨?_, wy_match_at_start (hfo' 2#u8 (by simp)) hon hL (Or.inl hs3) (Or.inl rfl)
        fun _ => hb⟩
      rw [hcy, ite_eq_right (by omega)]
      cases b
      · exact (Bool.eq_false_iff.mpr fun h => by cases hb h).symm
      · rfl
    · obtain rfl : d = 3 := by omega
      rw [← ewin, ← e1, ← hly2] at hcy
      refine ⟨?_, wy_match_at_start (hfo' 6#u8 (by simp)) hon hL (Or.inr hs3)
        (Or.inr (Or.inr rfl)) fun h => by simp at h⟩
      rw [hcy, ite_eq_left (by omega)]
  have hbus := going_writes hd (g .scx) (hwv .scx) (f := freeAt o m a f) (freeAt_bus o m a f)
    (hI.data hd).1
  refine start_left kE (n := (netPut n w).blocks) hr.2 (by rw [p3, hmatch.1, hmatch.2])
    ?_ ?_ ?_ ?_ ?_ ?_ ?_ ?_ ?_ ?_ ?_ hk hs
  · rw [p1, p2, p3]; exact hwy.pipe
  · intro h1 h2
    rw [p3, hmatch.1, ← ewin, h1, ← e1, h2, p2, hI.ly]
    simp [lineHit]
  · rw [p3, (hI.data hd).2]; exact e34
  · rw [hf]; exact t1
  · rw [hf]; exact u1
  · rw [hf]; exact ⟨t2, u2⟩
  · rw [hf, p2, hI.ly]; exact ⟨t3, u3⟩
  · rw [p3, e1]; exact (g .wy).latch
  · rw [p3, e2]; exact (g .wx).latch
  · intro hwin
    rw [ewin] at hwin
    rw [e2]
    simp only [offOk, Bool.and_eq_true, bne_iff_ne, ne_eq, Bool.or_eq_true, beq_iff_eq,
      decide_eq_true_eq] at hoff
    simp only [winOn, bne_iff_ne, ne_eq] at hwin
    have := hoff.2.resolve_left hwin
    scalar_tac
  · rw [p3, hf, hmix]; exact hbus

/-- Where a dot on mode 3 starts, ceres is in mode 3's states already: the scan's
last dot sleeps in `Mode3Start`. -/
theorem scan_last_state {c : CerFull} (hp : ScanPpu c) (h161 : c.mh.val = 161) :
    c.ppu.pace.state = .Mode3Start := by
  rcases hp with ⟨h, -⟩ | ⟨h, -⟩ | ⟨-, h, -⟩ | ⟨-, -, h⟩ | ⟨h, -⟩
  any_goals omega
  unfold ppu.display.glue.scan.tail_from at h
  split at h
  · rename_i hc; rw [hc] at h161; simp at h161
  · split at h
    · exact (tail_at_start h).mpr (by omega)
    · simp at h

/-- And a dot of the M-cycle that is not one keeps the place. -/
theorem StartInv.step (kW : KaniWyEdge) (kc : LineKani) (hL : LineDot)
    {m n n' : NetLcdLine} {o : Option sm83.relation.Access} {a : Ahead} {s : U8}
    {b : Bool} {d : Nat} {c c' : CerFull} {x : DIn} {y : LandIn × CerDIn} {b1 p}
    (hI : StartInv m o (aheadAddr a) s b d n c) (hG : StartIn m o a s d x y) (hm : m.on = true)
    (hmh : m.blocks.h.val = 161)
    (hwv : ∀ (q : RegLatch) v, o = some (.Write q.addr v) → v = heldAt m s q) (hd2 : d ≤ 2)
    (hK : ¬ KLDot n c x y) (hn : netDDotR n x = ok (b1, n')) (hc : cerLDot c y = ok (p, c')) :
    StartInv m o (aheadAddr a) s b (d + 1) n' c' := by
  let f : Fin 4 := ⟨d, by omega⟩
  have hf : x.2.2.2.2.1 = freeAt o m a f := hG.free f rfl
  have hx1 : x.2.2.1 = true := (hG.lcd (by omega)).trans hm
  have hmv := netDDotR_moves hn
  have hmv' := hmv
  obtain ⟨hp, hon', hpl⟩ := hmv'
  simp only [hx1, hI.on, Bool.and_self, Bool.not_true, ↓reduceIte] at hp hpl
  have hh := hI.h
  rw [ite_eq_right (by omega)] at hpl
  have hbus : OnBus o (aheadAddr a) d x.2.2.2.2.1 := by rw [hf]; exact freeAt_bus o m a f
  have hgo : ∀ q, Going q o (aheadAddr a) (heldAt m s q) (2 * (d + 1) - 1) n'.blocks.pipe := by
    intro q
    rw [show 2 * (d + 1) - 1 = 2 * d + 1 by omega]
    by_cases h0 : d = 0
    · subst h0
      exact (hI.first rfl q).step hp.step hbus
    · exact Going.step (by omega) (hI.going (by omega) q) (hwv q) hp.step hbus
  have T := fun e : Nat => freeEdge_timed o m a e hm
  refine ⟨by push_cast; omega, hpl.2.trans hI.ly, hon'.trans hx1, (netDDotR_regs hn).trans hI.regs,
    ?_, fun h => absurd h (by omega), ?hit1, by omega, fun _ => hgo, fun _ => ?_, ?_⟩
  case hit1 =>
    intro hd0 hly hs3 hht
    obtain rfl : d = 0 := by omega
    refine hI.hit0 rfl ?_ hht
    have hrel := (hI.kept.resolve_right (by omega)).1
    have hc1 : cerDDot c y.2 = ok (p, c') := by
      have hy : y.1 = none := by
        by_contra h; have := hG.land h; omega
      simpa [cerLDot, cerLandIn, hy] using hc
    have hKD : ¬ KDDot n c x y.2 := fun h => hK (by
      refine Or.inr ⟨c, ?_, by rw [seenBy_rel hrel]; exact h⟩
      have hy : y.1 = none := by
        by_contra h; have := hG.land h; omega
      rw [hy]; rfl)
    have scan : ScanPpu c → c.mh = n.blocks.h → m3State c.ppu.pace.state = true := by
      intro hp hmh
      rw [scan_last_state hp (by rw [hmh, hh]; rfl)]; rfl
    rcases hrel with ⟨k, hr⟩ | ⟨-, ⟨-, hp, hmh, -⟩, -⟩
    · cases k with
      | off => exact absurd hr.1 (by simp [hI.on])
      | first =>
        refine absurd hs3 ((dot_left kc hG.rel (fun w hw => ?_) hI.on hx1 hKD hc1).2.2 hr)
        have := hG.write w hw
        exact ⟨this.2.1, this.2.2, by omega⟩
      | scan => exact scan hr.2.2.2.2.2.2.2.1.1 (scan_mh hr.2).symm
      | start => have := (rl_m3_phase (Or.inl rfl) hr.2).2.1; omega
      | mode3 => have := (rl_m3_phase (Or.inr rfl) hr.2).2.1; omega
      | hblank =>
        obtain ⟨-, ⟨-, -, hlo, -⟩, -⟩ := hr.2
        simp only [idleOf] at hlo
        omega
      | vblank =>
        obtain ⟨-, hs, hmh, -, -, ⟨L, hL, -, hLy⟩, -⟩ := hr.2
        have hg := vb_guard hs hmh hL hLy
        have hin : inScan c.mh = true := by
          simp only [inScan, decide_eq_true_eq, hmh]; omega
        rw [hin, Bool.true_and, decide_eq_false_iff_not, ← line_of_ly hL] at hg
        have := hI.ly
        split_ifs at hLy <;> scalar_tac
    · exact scan hp (IScalar.eq_of_val_eq hmh)
  · have t0 := T (2 * d)
    have t1 := T (2 * d + 1)
    rw [hmh] at t0 t1
    refine hI.wy.dot kW hI.on hx1 hmv (by omega) ?_ ?_ fun h3 => ⟨(hgo .wy).latch, ?_, ?_⟩
    · rw [hf, hI.ly, hh]; exact_mod_cast t0
    · rw [hf, hI.ly, hh, show (161 + 2 * (d : Int) + 1) = 161 + ((2 * d + 1 : Nat) : Int) by
        push_cast; ring]
      exact t1
    · rw [hf]; exact freeEdge_win _ _ _ _ hm
    · rw [hf]
      exact Bool.eq_false_iff.mpr fun hc => by
        have := ((busAt_strobe o (aheadAddr a) _).1
          ((congrArg Prod.fst (freeAt_bus o m a f).2).symm.trans hc)).1
        simp only [f] at this
        omega
  · obtain ⟨e1, e2, q1, q2, xs, xs', -, a2, hq, -, b2⟩ := hp
    have i2 := edge_inputs a2
    rw [hq]
    refine ⟨?_, ?_⟩
    · show q2.inputs.data = _
      rw [i2, b2.data, show 2 * (d + 1) - 1 = 2 * d + 1 by omega]
      exact congrArg (·.2.2) hbus.2
    · show q2.inputs.lcdc &&& _ = _
      rw [i2, b2.lcdc, hf]
      simp only [freeAt, freeEdge, hm, ↓reduceIte]
      exact or_on_34 _
  · obtain ⟨hrel, hmx, hfo⟩ := hI.kept.resolve_right (by omega)
    unfold cerLDot at hc
    obtain ⟨c1, h1, hc1⟩ := bind_eq_ok hc
    have hKL : ¬ KLand n c y.1 := fun h => hK (Or.inl h)
    have hKD : ¬ KDDot (seenBy n c1) c1 x y.2 := fun h => hK (Or.inr ⟨c1, h1, h⟩)
    rcases landed_mode3 kc.fetchAborted kc.clearLands hKL h1 with rfl | ⟨hy, h3⟩
    · rw [seenBy_rel hrel] at hKD
      have hw1 : ∀ w, x.2.1 = some w → 65024 ≤ w.1.val ∧ w.1.val < 65184 ∧ x.2.2.1 = n.on ∧
          (n.on = true → n.blocks.h.val % 8 = 1) := fun w hw => by
        have h7 := hG.write w hw
        exact ⟨h7.2.1, h7.2.2, hx1.trans hI.on.symm, fun _ => by omega⟩
      have hw2 : ∀ w, x.2.1 = some w → 65024 ≤ w.1.val ∧ w.1.val < 65184 ∧
          n.blocks.h.val % 8 = 1 := fun w hw => by
        have h7 := hG.write w hw
        exact ⟨h7.2.1, h7.2.2, by omega⟩
      have hdl := (dot_left kc hG.rel hw2 hI.on hx1 hKD hc1).1
      refine Or.inl ⟨?_, ?_, fun r hr2 => ?_⟩
      · rcases hL n c1 x y.2 hrel hG.rel hw1 with h | ⟨o2, n2, p2, c2, h4, h5, -, h6⟩
        · exact absurd h hKD
        · obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective (h4.symm.trans hn))
          obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective (h5.symm.trans hc1))
          exact h6
      · rcases hdl.1 with h | h
        · exact h.trans hmx
        · exact h.trans (hG.scx (by omega))
      · have hd3 : d < 3 := by omega
        let r0 : U8 := ⟨BitVec.ofNat 8 (2 * d)⟩
        have hr0 : r0.val = 2 * d := by
          show (BitVec.ofNat 8 (2 * d)).toNat = _
          rw [BitVec.toNat_ofNat]; omega
        exact hdl.2 { matched := b, run := r0 } _ (by show r0.val < 8; omega)
          (dot_on_eq (by show r.val = r0.val + 2; omega)) (hfo r0 hr0)
    · have := hG.land hy
      refine Or.inr ⟨by omega, ?_⟩
      refine (dot_left kc hG.rel (fun w hw => ?_) (by rw [seenBy_on]; exact hI.on) hx1
        hKD hc1).2.1 h3
      have := (hG.write w hw).1
      omega

/-- A line's place that is no start's (`163` to `167`), at the M-cycle's dot `d`. -/
def NoStart (d : Nat) (n : NetLcdLine) : Prop :=
  n.on = false ∨ n.blocks.h.val ≤ 153 + 2 * (d : Int) ∨ 169 ≤ n.blocks.h.val

theorem NoStart.smaller {n : NetLcdLine} {c c1 : CerFull} {x : DIn} {d : Nat} (hd : d ≤ 3)
    (h : NoStart d n) : Smaller FedStartK StartLeft (seenBy n c1) c x.2.2.2 := by
  intro w j hr _
  exfalso
  obtain ⟨p1, -, -, -, p5⟩ := netPut_fields (seenBy n c1) w
  have hon := hr.1
  obtain ⟨-, ⟨-, h7⟩, hf⟩ := hr.2
  have h3 := (rl_m3_phase (Or.inl rfl) hr.2).2.1
  simp only [fedOf] at h7
  rw [p5, seenBy_on] at hon
  rw [p1, seenBy_h] at h7 h3
  rcases h with h | h | h
  · rw [hon] at h; cases h
  · omega
  · omega

/-- Where ceres is in mode 3, a line that WY matches has matched in the frame: its
start reads the match (`StartOpen`). -/
def HitHeld (l : NetLcdLine) (c : CerFull) : Prop :=
  m3State c.ppu.pace.state = true →
    lineHit (winOn l.blocks.regs.lcdc) l.blocks.regs.wy l.blocks.line.ly = true →
      l.blocks.pipe.wy_latch = true

/-- What the line holds where mode 3 may start in the M-cycle (its scan's last
half dot, `161`, the LCD on): the registers' latches at their bytes `s`'s and the
line's, WX where a window can be, the WY match on both sides (`wy`, `follow`), the
line's own in it once ceres is in mode 3's states (`hit`), and ceres's mixer at the
line's SCX. -/
structure StartHeld (o : Option sm83.relation.Access) (l : NetLcdLine × U8) (c : CerFull) :
    Prop where
  bus : ∀ q, Ready q o (regN l q) l.1.blocks.pipe
  off : offOk l.1.blocks.regs.lcdc l.1.blocks.regs.wx = true
  wy : WyL l.1
  follow : wy_follows c.ppu { matched := l.1.blocks.pipe.wy_latch, run := 0#u8 } = ok true
  hit : HitHeld l.1 c
  mixer : c.ppu.core.mixer_scx = l.2

/-- The M-cycle may start mode 3. -/
def MayStart (l : NetLcdLine) : Prop := l.on = true ∧ l.blocks.h.val = 161

/-- The M-cycle's known differences where mode 3 starts are `StartLeft`'s, if its
registers' latches hold them, its bus is the access's, and ceres's mixer the
line's SCX. -/
-- @assumes scan-outputs
theorem km_smaller (kW : KaniWyEdge) (kc : LineKani) (hL : LineDot) {m : NetLcdLine} {c : CerFull}
    {x : McIn} {y : CerMcIn} {o : Option sm83.relation.Access} {a : Ahead} {s : U8}
    (hr : RM m c) (hx : RMc x y)
    (hfree : MayStart m → ∀ d, (x.dots d).2.1 = freeAt o m a d)
    (hsc : ∀ d : Fin 4, d.val < 3 → y.dots d = s) (hH : MayStart m → StartHeld o (m, s) c)
    (hK : KM m c x y FedStartK) : KM m c x y StartLeft := by
  obtain ⟨hrel, hal⟩ := hr
  obtain ⟨hw, hadr, hlcd, hd, hdma⟩ := hx
  have hon : lcdOn c.ppu = m.on := rm_on ⟨hrel, hal⟩
  unfold KM at hK ⊢
  rw [hon] at hK ⊢
  -- What the dots are given.
  have hin : ∀ (d : Nat) i j, (mDotsN m.on x)[d]? = some i → (mDotsC m.on y)[d]? = some j →
      (d ≤ 3 ∧ (d < 3 → i.2.2.1 = m.on)) ∧ (MayStart m → StartIn m o a s d i j) := by
    intro d i j hi hj
    match d, hi, hj with
    | 0, hi, hj =>
      cases hi; cases hj
      refine ⟨⟨by omega, fun _ => rfl⟩, fun hs => ?_⟩
      exact ⟨by omega, ⟨(hdma 0).1.alike, (hdma 0).2, hw, rfl, hd 0⟩,
        fun w h => ⟨rfl, hadr w h⟩, fun _ => rfl,
        fun f hf => by rw [show f = 0 from Fin.ext hf]; exact hfree hs 0,
        fun h => absurd rfl h, fun _ => hsc 0 (by decide)⟩
    | 1, hi, hj =>
      cases hi; cases hj
      refine ⟨⟨by omega, fun _ => rfl⟩, fun hs => ?_⟩
      exact ⟨by omega, ⟨(hdma 1).1.alike, (hdma 1).2, rfl, rfl, hd 1⟩,
        fun w h => by (cases h), fun _ => rfl,
        fun f hf => by rw [show f = 1 from Fin.ext hf]; exact hfree hs 1,
        fun h => absurd rfl h, fun _ => hsc 1 (by decide)⟩
    | 2, hi, hj =>
      cases hi; cases hj
      refine ⟨⟨by omega, fun _ => rfl⟩, fun hs => ?_⟩
      exact ⟨by omega, ⟨(hdma 2).1.alike, (hdma 2).2, rfl, rfl, hd 2⟩,
        fun w h => by (cases h), fun _ => rfl,
        fun f hf => by rw [show f = 2 from Fin.ext hf]; exact hfree hs 2,
        fun _ => by omega, fun _ => hsc 2 (by decide)⟩
    | 3, hi, hj =>
      cases hi; cases hj
      refine ⟨⟨by omega, fun h => by omega⟩, fun hs => ?_⟩
      exact ⟨by omega, ⟨(hdma 3).1.alike, (hdma 3).2, rfl, by simp [hlcd], hd 3⟩,
        fun w h => by (cases h), fun h => by omega,
        fun f hf => by rw [show f = 3 from Fin.ext hf]; exact hfree hs 3,
        fun _ => by omega, fun h => by omega⟩
    | (k + 4), hi, hj => simp [mDotsN] at hi
  refine iterateK_mono_inv
    (fun d n e => d ≤ 3 → (m.on = true ∧ m.blocks.h.val = 161 ∧
      StartInv m o (aheadAddr a) s m.blocks.pipe.wy_latch d n e) ∨ ((m.on = true → n.on = true) ∧ NoStart d n))
    (fun d i j => (d ≤ 3 ∧ (d < 3 → i.2.2.1 = m.on)) ∧ (MayStart m → StartIn m o a s d i j))
    ?_ ?_ _ _ 0 m c ?_ (fun d i j h1 h2 => by
      rw [Nat.zero_add]; exact hin d i j h1 h2) hK
  · rintro d n e i j hI ⟨⟨hd3, -⟩, hG⟩ hk
    rcases hk with hk | ⟨e1, h1, hk⟩
    · exact Or.inl hk
    by_cases hkl : KLand n e j.1
    · exact Or.inl hkl
    refine Or.inr ⟨e1, h1, ?_⟩
    rcases hI hd3 with ⟨h2, h3, hI⟩ | ⟨-, hI⟩
    · have H := hH ⟨h2, h3⟩
      exact (hI.smaller kc.scanEnded kc.fetchAborted kc.clearLands (hG ⟨h2, h3⟩) h2 h3
        (fun q => (H.bus q).writes) H.off hkl h1).kddot hk
    · exact (hI.smaller hd3).kddot hk
  · rintro d n e i j b n' p e' hI ⟨⟨-, hb0⟩, hG⟩ hk hn he hd3
    rcases hI (by omega) with ⟨h2, h3, hI⟩ | ⟨h1, hI⟩
    · exact Or.inl ⟨h2, h3, hI.step kW kc hL (hG ⟨h2, h3⟩) h2 h3
        (fun q => ((hH ⟨h2, h3⟩).bus q).writes) (by omega) hk hn he⟩
    · obtain ⟨-, hon', hpl⟩ := netDDotR_moves hn
      have hb := hb0 (by omega)
      refine Or.inr ⟨fun h => hon'.trans (hb.trans h), ?_⟩
      cases hmon : m.on
      · exact Or.inl (hon'.trans (hb.trans hmon))
      · right
        have h1 := h1 hmon
        have hi1 : i.2.2.1 = true := hb.trans hmon
        simp only [hi1, h1, Bool.and_self, ↓reduceIte] at hpl
        rcases hI with h | h
        · rw [h1] at h; cases h
        · split_ifs at hpl <;> rw [hpl.1] <;> push_cast <;> omega
  · intro _
    cases hmon : m.on
    · exact Or.inr ⟨fun h => by (cases h), Or.inl hmon⟩
    by_cases h1 : m.blocks.h.val = 161
    · have H := hH ⟨hmon, h1⟩
      have hw := H.wy.cycle hmon (show m.blocks.h.val % 8 = 1 by omega) (winOn m.blocks.regs.lcdc) m.blocks.regs.wy
      rw [h1] at hw
      exact Or.inl ⟨rfl, h1, ⟨by simpa using h1, rfl, hmon, rfl, hw, fun _ => H.hit,
        fun h => by omega, fun _ => H.bus, fun h => by omega, fun h => by omega,
        Or.inl ⟨hrel, H.mixer, fun r hr => by
          obtain rfl : r = 0#u8 := UScalar.eq_of_val_eq (by simpa using hr)
          exact H.follow⟩⟩⟩
    · have := hal hmon
      exact Or.inr ⟨fun _ => rfl, Or.inr (by push_cast; omega)⟩

/-- With the OAM read. -/
theorem kmr_smaller (kW : KaniWyEdge) (kc : LineKani) (hL : LineDot) {m : NetLcdLine}
    {c : CerFull} {x : McIn × Option U16} {y : CerMcIn × Option U16}
    {o : Option sm83.relation.Access} {a : Ahead} {s : U8}
    (hr : RM m c) (hx : RMcR x y)
    (hfree : MayStart m → ∀ d, (x.1.dots d).2.1 = freeAt o m a d)
    (hsc : ∀ d : Fin 4, d.val < 3 → y.1.dots d = s) (hH : MayStart m → StartHeld o (m, s) c)
    (hK : KMR m c x y FedStartK) : KMR m c x y StartLeft := by
  obtain ⟨hm, hrd, hadr⟩ := hx
  rcases hK with ⟨h0, hK⟩ | ⟨ad, hx, hK⟩
  · exact Or.inl ⟨h0, km_smaller kW kc hL hr hm hfree hsc hH hK⟩
  refine Or.inr ⟨ad, hx, ?_⟩
  by_cases hph : ∃ k, RLcd k m c
  case neg => exact Or.inl hph
  by_cases hR : ReadK c x.1 ad
  · exact Or.inr (Or.inl hR)
  rcases hK with hK | hK | ⟨b, c0, hb, hK⟩
  · exact absurd hph hK
  · exact absurd hK hR
  obtain ⟨hlo, -, -⟩ := hadr ad hx
  have hrk : RMk m c := ⟨hph, hr.2⟩
  obtain ⟨b', c1, hb', hr1, hmx⟩ := cer_read_rel kc.firstExcl kc.firstEdge hrk hm hlo hR
  obtain ⟨-, rfl⟩ := Prod.mk.inj (Result.ok_injective (hb'.symm.trans hb))
  exact Or.inr (Or.inr ⟨b, c1, hb, km_smaller kW kc hL hr1.rm hm hfree hsc
    (fun h => { hH h with
      follow := (hmx.2.1 _).trans (hH h).follow
      hit := fun h3 => (hH h).hit (by rwa [hmx.2.2] at h3)
      mixer := hmx.1.trans (hH h).mixer }) hK⟩)

/-- With the next access. -/
theorem ks_smaller (kW : KaniWyEdge) (kc : LineKani) (hL : LineDot) {l : NetLcdLine × U8}
    {c : CerFull × U8} {x : LineAcc × Ahead} {y : CerLineAcc × Ahead}
    {o : Option sm83.relation.Access} (hr : RS l c) (hx : RSc x y)
    (hfree : MayStart l.1 → ∀ d, x.1.free d = freeAt o l.1 x.2 d)
    (hH : MayStart l.1 → StartHeld o l c.1) (hK : KS l c x y FedStartK) : KS l c x y StartLeft := by
  obtain ⟨l, s⟩ := l
  obtain ⟨c, t⟩ := c
  obtain ⟨x, a⟩ := x
  obtain ⟨y, a'⟩ := y
  obtain ⟨hr, hst⟩ := hr
  obtain ⟨⟨hw, hadr, hrd, hrr, hradr, hdma⟩, ha⟩ := hx
  simp only at hst ha hfree hH
  subst hst ha
  obtain ⟨c0, hc0, hK⟩ := hK
  refine ⟨c0, hc0, hK.imp_left fun hK => ?_⟩
  obtain ⟨c1, hc1, hr0⟩ := rm_pre kc.objectsTurned hr a.regWrite
  obtain rfl := Result.ok_injective (hc1.symm.trans hc0)
  have hsame : MayStart (netPre l a.regWrite) → MayStart l ∧ netPre l a.regWrite = l ∧ c1 = c := by
    rintro ⟨h1, h2⟩
    rw [netPre_on] at h1
    have e : netPre l a.regWrite = l := by simp [netPre, h1]
    rw [e] at h2
    refine ⟨⟨h1, h2⟩, e, ?_⟩
    simp only [cerPre, (rm_on hr).trans h1, ↓reduceIte] at hc0
    exact (Result.ok_injective hc0).symm
  refine kmr_smaller kW kc hL (o := o) (a := a) (s := s) hr0
    ⟨⟨hw, hadr, rfl, fun _ => rfl, hdma⟩, hrd, hradr⟩ (fun h d => ?_) (fun d hd => ?_)
    (fun h => ?_) hK
  · obtain ⟨h1, h2, -⟩ := hsame h
    rw [h2]; exact hfree h1 d
  · show scxAt s a d = s
    unfold scxAt
    rw [ite_eq_right (by rintro rfl; exact absurd hd (by decide))]
  · obtain ⟨h1, h2, h3⟩ := hsame h
    rw [h2, h3]; exact hH h1

/-- With the CPU's VRAM access. -/
theorem ksv_smaller (kW : KaniWyEdge) (kc : LineKani) (hL : LineDot) {l : NetLcdLine × U8}
    {c : CerFull × U8} {x : (LineAcc × VAcc) × Ahead} {y : (CerLineAcc × VAcc) × Ahead}
    {o : Option sm83.relation.Access} (hr : RSV l c) (hx : RSVc x y)
    (hfree : MayStart l.1 → ∀ d, x.1.1.free d = freeAt o l.1 x.2 d)
    (hH : MayStart l.1 → StartHeld o l c.1) (hK : KSV l c x y FedStartK) :
    KSV l c x y StartLeft := by
  have hxs : RSc (x.1.1, x.2) (y.1.1, y.2) := ⟨hx.1.1, hx.2⟩
  rcases hK with hK | hK | ⟨ad, v, hw, hK | hK | ⟨l0, c0, hl0, hc0, hK⟩⟩
  · exact Or.inl (ks_smaller kW kc hL hr.1 hxs hfree hH hK)
  · exact Or.inr (Or.inl hK)
  · exact Or.inr (Or.inr ⟨ad, v, hw, Or.inl hK⟩)
  · exact Or.inr (Or.inr ⟨ad, v, hw, Or.inr (Or.inl hK)⟩)
  refine Or.inr (Or.inr ⟨ad, v, hw, Or.inr (Or.inr ⟨l0, c0, hl0, hc0, ?_⟩)⟩)
  have hvw : netVW l.1 (mcN x.1.1 x.2 l.2) (some (ad, v)) = ok l0 := hl0
  obtain ⟨p1, p2, p3⟩ := netVW_pipe hvw
  obtain ⟨p4, p5⟩ := netVW_place hvw
  have hc : ∃ v2, c0 = { c.1 with vram := v2 } := by
    unfold cerVramWriteS at hc0
    obtain ⟨m, -, hc0⟩ := bind_eq_ok hc0
    exact ⟨m, (Result.ok_injective hc0).symm⟩
  obtain ⟨v2, rfl⟩ := hc
  have hrm : RM l0 { c.1 with vram := v2 } := by
    unfold netVramWriteS at hl0
    obtain ⟨b, -, hl0⟩ := bind_eq_ok hl0
    obtain rfl := Result.ok_injective hl0
    cases b
    · exact rm_withVrams v2 l.1.blocks.vram hr.1.1
    · exact rm_withVrams _ _ hr.1.1
  have hms : MayStart l0 → MayStart l.1 := fun h => ⟨p3 ▸ h.1, p4 ▸ h.2⟩
  refine ks_smaller kW kc hL (l := (l0, l.2)) (c := ({ c.1 with vram := v2 }, c.2))
    (x := (x.1.1, x.2)) (y := (y.1.1, y.2)) (o := o) ⟨hrm, hr.1.2⟩ hxs
    (fun h d => ?_) (fun h => ?_) hK
  · refine (hfree (hms h) d).trans ?_
    simp only [freeAt, freeEdge, p2, p3, p4, p5]
  · have H := hH (hms h)
    refine ⟨fun q => ?_, ?_, ?_, ?_, ?_, H.mixer⟩
    · have := H.bus q
      show Ready q o (regN (l0, l.2) q) l0.blocks.pipe
      rw [p1, show regN (l0, l.2) q = regN l q by cases q <;> simp [regN, p2]]
      exact this
    · show offOk l0.blocks.regs.lcdc l0.blocks.regs.wx = true
      rw [p2]; exact H.off
    · have := H.wy
      simpa only [WyL, p1, p2, p3, p4, p5] using this
    · show wy_follows c.1.ppu { matched := l0.blocks.pipe.wy_latch, run := 0#u8 } = ok true
      rw [p1]; exact H.follow
    · show m3State c.1.ppu.pace.state = true → lineHit (winOn l0.blocks.regs.lcdc)
        l0.blocks.regs.wy l0.blocks.line.ly = true → l0.blocks.pipe.wy_latch = true
      rw [p1, p2, p5]; exact H.hit

/-- And with the DMA's byte from VRAM, the free inputs the line's: the closed
line's. -/
theorem ksvf_smaller (kW : KaniWyEdge) (kc : LineKani) (hL : LineDot) {l : NetLcdLine × U8}
    {c : CerFull × U8} {x : AccF × Ahead} {y : ((CerLineAcc × VAcc) × Option U16) × Ahead}
    {o : Option sm83.relation.Access} (hr : RSV l c) (hx : RSVFc x y)
    (hfree : MayStart l.1 → (x.1 l.1 x.2).1.1.free = freeAt o l.1 x.2)
    (hH : MayStart l.1 → StartHeld o l c.1) (hK : KSVF l c x y FedStartK) :
    KSVF l c x y StartLeft := by
  obtain ⟨y1, hy1, hK⟩ := hK
  refine ⟨y1, hy1, ?_⟩
  obtain ⟨y2, hy2, hr1⟩ := rsvc_dmaVram (x := (x.1 l.1 x.2, x.2)) (y := y) hr.2
    ⟨hx.1 l.1 x.2, hx.2⟩
  obtain rfl := Result.ok_injective (hy2.symm.trans hy1)
  refine ksv_smaller kW kc hL hr hr1 (fun h d => ?_) hH hK
  rw [← hfree h]
  show (dmaVramN l.1 (x.1 l.1 x.2)).1.free d = _
  unfold dmaVramN; split <;> rfl

end ceres_core.sketch.dmg.line
