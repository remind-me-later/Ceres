import Ceres.Bisim.Dma
open Aeneas Aeneas.Std Result ceres_core ceres_core.bisim

/-!
# The bus side: HRAM, the boot ROM's mapping, FF50 and the undecoded I/O

Kani proves the bus side's M-cycle for every pair of states and every boot
ROM (`netlist_bus_side` asserts `memory::relation::step_agrees`), the
hypothesis `KaniBusSide`: from a pair `related` matches (the same HRAM and
mapping, the netlist's last phase writing neither FF50 nor the pins, the
rest of its flip-flops free), an M-cycle with an access to HRAM, FF50, the
mapped boot ROM or the undecoded I/O reads the same on both sides and
leaves the pair related. Any other access is the block's known difference:
the chip sends it elsewhere (`memory::tests::dmg_map_is_the_netlists`).
-/

namespace ceres_core.bus_side

abbrev NetBus := ceres_netlist.bus.NetBus
abbrev CeresBus := memory.relation.CeresBus
abbrev Access := memory.relation.Access
abbrev Image := Array Std.U8 256#usize

/-- The netlist's M-cycle, from E to D, with the boot ROM's `image`: what
a read reads, as H has it. -/
def netBus (image : Image) (n : NetBus) (a : Access) : Result (Option Std.U8 × NetBus) :=
  memory.relation.net_m_cycle n a image

/-- Ceres's M-cycle: the access as `Gb::read_mem` and `write_mem` route it. -/
def ceresBus (image : Image) (c : CeresBus) (a : Access) : Result (Option Std.U8 × CeresBus) :=
  memory.relation.ceres_m_cycle c a image

/-- The access is not one of the bus side's. -/
def BusK (_ : NetBus) (c : CeresBus) (a : Access) (_ : Access) : Prop :=
  memory.relation.in_scope a c.mapped ≠ ok true

/-- The states match, at the start of the netlist's E. -/
def BusRelated (n : NetBus) (c : CeresBus) : Prop :=
  memory.relation.related n c = ok true

/-- What Kani proves. -/
def KaniBusSide : Prop :=
  ∀ net ceres image access, memory.relation.step_agrees net ceres image access = ok true

theorem same_read_true {a b : Option Std.U8}
    (h : memory.relation.same_read a b = ok true) : a = b := by
  unfold memory.relation.same_read at h
  rcases a with _ | x <;> rcases b with _ | y <;> simp_all

/-- The bus side's M-cycle, from every related pair, with any boot ROM
(Kani's step). -/
-- @assumes bus-side-step-agrees
theorem bus_side_steps (kani : KaniBusSide) (image : Image) :
    Steps (netBus image) (ceresBus image) (fun a b => a = b) (fun o p => o = p) BusK
      BusRelated := by
  intro n c h a b hab
  subst hab
  by_cases hs : memory.relation.in_scope a c.mapped = ok true
  · right
    have k := kani n c image a
    unfold memory.relation.step_agrees at k
    obtain ⟨b1, hb1, k⟩ := bind_eq_ok k
    rw [h, Result.ok.injEq] at hb1
    subst hb1
    obtain ⟨b2, hb2, k⟩ := bind_eq_ok k
    rw [hs, Result.ok.injEq] at hb2
    subst hb2
    simp only [Bool.and_self, ↓reduceIte] at k
    obtain ⟨⟨nr, n'⟩, hn, k⟩ := bind_eq_ok k
    obtain ⟨⟨cr, c'⟩, hc, k⟩ := bind_eq_ok k
    obtain ⟨s, hs', k⟩ := bind_eq_ok k
    obtain ⟨r, hr, k⟩ := bind_eq_ok k
    simp only [Result.ok.injEq, Bool.and_eq_true] at k
    obtain ⟨e1, e2⟩ := k
    subst e1 e2
    exact ⟨nr, n', cr, c', hn, hc, same_read_true hs', hr⟩
  · left
    exact hs

/-- From related states, the bus side agrees for ever, with any boot ROM,
while the CPU's accesses are its own. -/
-- @assumes bus-side-step-agrees
theorem bus_side_agrees (kani : KaniBusSide) (image : Image) (n : NetBus) (c : CeresBus)
    (h : BusRelated n c) :
    Agree (netBus image) (ceresBus image) (fun a b => a = b) (fun o p => o = p) BusK n c :=
  (bus_side_steps kani image).agree h

end ceres_core.bus_side
