import Sketch.DmgVramM3
open Aeneas Aeneas.Std Result

/-!
# Where the line is no known difference

A known difference that holds everywhere makes `Agree` say nothing, and the
proofs do not notice: they only use that it does not hold. Twice a clause on
the line's copy of mode 3's loop did that, the copy being the PPU's only in the
scan and in mode 3: `KDot`'s guards held at every dot but mode 3's first, and
`WriteM`'s and `CerKV`'s through HBlank and VBlank.

So this states what is left in: with the LCD left on or off, no CPU write to
OAM and no OAM DMA, no dot of HBlank, of VBlank or of the LCD off is a known
difference (`rest_not_kddot`), nor is what ceres does there one for the CPU's
accesses of VRAM (`rest_not_cerKV`), nor a write turning the objects on or
off (`rest_not_kObj`), nor its landing where it aborts no fetch
(`idle_not_kLand`), nor a write of WX (`rest_not_kWin`). Mode 3's own dots are in
`Sketch/DmgScx.lean` (`mode3_not_kdot`). Each theorem here says which known
differences it shows false (`@not-here`), and `verify/knowledge/knowledge.sh
differences` lists those no theorem does yet.
-/

namespace ceres_core.sketch.dmg.line
open ceres_core.bisim ceres_core.glue ceres_core.linedot

/-- The phases in which neither the scan nor mode 3 runs, from line 0's first
frame on. -/
def AtRest (k : Phase) : Prop := k = .hblank ∨ k = .vblank ∨ k = .off

/-- There ceres's PPU is in none of mode 3's states, nor in line 0's first. -/
theorem rest_states {k : Phase} (hk : AtRest k) {n : NetLcdLine} {c : CerFull}
    (hr : RLcd k n c) : k = .off ∨ (m3State c.ppu.pace.state = false ∧
      c.ppu.pace.state ≠ .FirstLineMode3 ∧ c.ppu.pace.state ≠ .FirstLinePalettesLock) := by
  rcases hk with rfl | rfl | rfl
  · right
    obtain ⟨-, -, -, -, hh, -⟩ := hr
    obtain ⟨-, -, -, -, -, hst, -⟩ := hblank_facts hh
    rcases hst with h | h | h | h | h | h | h | h <;> simp [m3State, h]
  · right
    obtain ⟨-, -, -, -, hh, -⟩ := hr
    rcases hh with hh | ⟨-, -, hh⟩
    · obtain ⟨-, -, -, -, hst, -⟩ := vblank_facts hh
      rcases hst with h | h | h | h | h | h | h | h | h | h | h | h | h | h <;> simp [m3State, h]
    · obtain ⟨-, -, -, -, -, hst, -⟩ := hblank_facts hh
      rcases hst with h | h | h | h | h | h | h | h <;> simp [m3State, h]
  · exact Or.inl rfl

/-- Where ceres is not in mode 3 the line's dot is no known difference. -/
-- @not-here KDot
theorem not_kdot {n : NetLine} {c : CerFull} {i : LineIn} {j : U8}
    (h : m3State c.ppu.pace.state = false) : ¬ KDot n c i j := by
  have hm : ¬ cerMode3.M3 c := fun hm => by
    have := hm.2
    rw [h] at this
    cases this
  rintro (k | k | k)
  · exact hm (m3_of k.1.2.2)
  all_goals exact hm k.1

/-- At rest, the LCD's bit as it is, no CPU write to OAM and no DMA, the dot is
no known difference. -/
-- @not-here KDDot
theorem rest_not_kddot {k : Phase} (hk : AtRest k) {n : NetLcdLine} {c : CerFull} {x : DIn}
    {y : CerDIn} (hr : RLcd k n c) (hon : x.2.2.1 = n.on) (hx : x.1 = none) (hy : y.1 = none)
    (hw : x.2.1 = none) : ¬ KDDot n c x y := by
  intro h
  rcases h.1 ⟨k, hr⟩ with ⟨h | h, -⟩ | ⟨-, (h | ⟨h1, h2, h3⟩) | ⟨w, h, -⟩⟩
  · exact h hx
  · exact h hy
  · rcases rest_states hk hr with rfl | ⟨hm, -, -⟩
    · have hoff : n.on = false := hr.1
      rcases h with ⟨-, h, -⟩ | ⟨-, h, -⟩ <;> rw [hoff] at h <;> cases h
    · rcases h with ⟨-, -, h⟩ | ⟨h1, h2, -⟩
      · exact not_kdot hm h
      · rw [hon, h2] at h1; cases h1
  · obtain ⟨hly, -, hhi, -⟩ := h3
    rcases hk with rfl | rfl | rfl
    · have hlo := hr.2.2.1.2.2.1
      simp only [idleOf] at hlo
      omega
    · have hlo := hr.2.2.1.2
      simp only [idleOf] at hlo
      have hly' : n.blocks.line.ly.val < 144 := by simpa using hly
      omega
    · rw [hr.1] at h2; cases h2
  · rw [hw] at h; cases h

/-- At rest, the LCD on, ceres does nothing that leaves the CPU's access of VRAM
out. -/
-- @not-here CerKV
theorem rest_not_cerKV {k : Phase} (hk : AtRest k) (hoff : k ≠ .off) {n : NetLcdLine}
    {c : CerFull} (hr : RLcd k n c) : ¬ CerKV c := by
  rcases rest_states hk hr with h | ⟨hm, h1, h2⟩
  · exact absurd h hoff
  · rintro (h | h | h | h)
    · rw [h] at hm; cases hm
    · exact h1 h
    · exact h2 h
    · rw [h] at hm; cases hm

/-- An M-cycle that starts and ends at rest takes any write of LCDC's objects'
bit. -/
-- @not-here KObj
theorem rest_not_kObj {k k' : Phase} (hk : AtRest k) (hk' : AtRest k') (hoff : k ≠ .off)
    {n n' : NetLcdLine} {c c' : CerFull} (hr : RLcd k n c) (hr' : RLcd k' n' c')
    (w : Option (U16 × U8)) : ¬ KObj n' c c' w := by
  rintro ⟨-, -, ⟨h, -⟩ | ⟨h, -⟩⟩
  · rcases rest_states hk' hr' with rfl | ⟨hm, -, -⟩
    · rw [(off_at_parts hr'.2.2.1).1] at h; cases h
    · rw [hm] at h; cases h
  · rcases rest_states hk hr with h' | ⟨hm, -, -⟩
    · exact hoff h'
    · rw [hm] at h; cases h

/-- In mode 3 one that ends with no object at hand takes any, whatever the
M-cycle started from. -/
-- @not-here KObj
theorem clear_not_kObj {n' : NetLcdLine} {c c' : CerFull} (h : Clear n' c')
    (w : Option (U16 × U8)) : ¬ KObj n' c c' w := by
  have hm : m3State c'.ppu.pace.state = true := h.1.2.2.2.2.1
  rintro ⟨-, -, ⟨-, hn⟩ | ⟨-, hn⟩⟩
  · exact hn h
  · rw [hm] at hn; cases hn

/-- And one that leaves the bit as it is is taken anywhere. -/
-- @not-here KObj
theorem same_not_kObj {n' : NetLcdLine} {c c' : CerFull} {v : U8}
    (h : v &&& 2#u8 = c'.ppu.core.lcdc &&& 2#u8) : ¬ KObj n' c c' (some (65344#u16, v)) := by
  rintro ⟨-, ⟨v', hv, hne⟩, -⟩
  cases hv
  exact hne h

/-- An M-cycle that starts and ends at rest takes any write of the
window's registers. -/
-- @not-here KWin
theorem rest_not_kWin {k k' : Phase} (hk : AtRest k) (hk' : AtRest k') (hoff : k ≠ .off)
    {n n' : NetLcdLine} {c c' : CerFull} (hr : RLcd k n c) (hr' : RLcd k' n' c')
    (w : Option (U16 × U8)) : ¬ KWin n' c c' w := by
  rintro ⟨-, -, ⟨h, -⟩ | ⟨h, -⟩⟩
  · rcases rest_states hk' hr' with rfl | ⟨hm, -, -⟩
    · rw [(off_at_parts hr'.2.2.1).1] at h; cases h
    · rw [hm] at h; cases h
  · rcases rest_states hk hr with h' | ⟨hm, -, -⟩
    · exact hoff h'
    · rw [hm] at h; cases h

/-- And one that leaves them as they are is taken anywhere. -/
-- @not-here KWin
theorem same_not_kWin {n' : NetLcdLine} {c c' : CerFull} {w : Option (U16 × U8)}
    (h : ¬ WinW c'.ppu.core w) : ¬ KWin n' c c' w := fun hk => h hk.2.1

/-- In mode 3 one that moves WX with the window clear of the move is taken,
whatever the M-cycle started from. -/
-- @not-here KWin
theorem clear_not_kWin {n' : NetLcdLine} {c c' : CerFull} {v : U8} (h : ClearWx n' c' v) :
    ¬ KWin n' c c' (some (65355#u16, v)) := by
  have hm : m3State c'.ppu.pace.state = true := h.1.2.2.2.2.1
  rintro ⟨-, -, ⟨-, hn⟩ | ⟨-, hn⟩⟩
  · exact hn ⟨v, Or.inl ⟨rfl, h⟩⟩
  · rw [hm] at hn; cases hn

/-- So is one that writes WY where nothing reads it. -/
-- @not-here KWin
theorem unread_not_kWin {n' : NetLcdLine} {c c' : CerFull} {v : U8} (h : UnreadWy n' c') :
    ¬ KWin n' c c' (some (65354#u16, v)) := by
  have hm : m3State c'.ppu.pace.state = true := h.1.2.2.2.2.1
  rintro ⟨-, -, ⟨-, hn⟩ | ⟨-, hn⟩⟩
  · exact hn ⟨v, Or.inr ⟨rfl, h⟩⟩
  · rw [hm] at hn; cases hn

/-- With no object's fetch under way in ceres's loop nothing lands before the
M-cycle's end. -/
-- @not-here KLand
theorem idle_not_kLand {n : NetLcdLine} {c : CerFull}
    (h : c.ppu.mode3.run.fetching_object = false) (y : LandIn) : ¬ KLand n c y := by
  rintro ⟨early, v, -, hl, -⟩
  rw [hl.2.2.1] at h
  cases h

/-- And one that aborts a fetch is taken where the netlist's ends in time. -/
-- @not-here KLand
theorem settled_not_kLand {n : NetLcdLine} {c : CerFull} {early : Bool} (h : LandOk n c early)
    (v : U8) : ¬ KLand n c (some (early, v)) := by
  rintro ⟨_, _, he, -, hn⟩
  cases he
  exact hn h

end ceres_core.sketch.dmg.line
