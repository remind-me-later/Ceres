import Ceres.Bisim.Dma
open Aeneas Aeneas.Std Result ceres_core ceres_core.bisim

/-!
# The bus side: HRAM, the boot ROM's mapping, FF50 and the undecoded I/O

Kani proves the bus side's M-cycle for every pair of states and every boot
ROM (`netlist_bus_side` asserts `memory::relation::step_agrees`), the
hypothesis `KaniBusSide`: from a pair `related` matches (the same HRAM and
mapping, the netlist's last phase writing neither FF50 nor the pins, the
rest of its flip-flops free), an M-cycle with any CPU access leaves the pair
related, and an access to HRAM, FF50, the mapped boot ROM or the undecoded
I/O (`in_scope`) reads the same on both sides. Another access's read is
another block's (`memory::tests::dmg_map_is_the_netlists`): the block gives
none of it, and has no known difference.
-/

namespace ceres_core.bus_side

abbrev NetBus := ceres_netlist.bus.NetBus
abbrev CeresBus := memory.relation.CeresBus
abbrev Access := memory.relation.Access
abbrev Image := Array Std.U8 256#usize

/-- The netlist's M-cycle, from E to D, with the boot ROM's `image`: what
a read of the bus side's reads, as H has it, by the mapping the netlist
holds, none of another's; and that mapping, as the M-cycle starts, which
the address map takes (`memory.region.region`). -/
def netBus (image : Image) (n : NetBus) (a : Access) :
    Result ((Option Std.U8 × Bool) × NetBus) := do
  let ours ← memory.relation.in_scope a (!n.unmapped)
  let (r, n') ← memory.relation.net_m_cycle n a image
  ok ((if ours then r else none, !n.unmapped), n')

/-- Ceres's M-cycle: the access as `Gb::read_mem` and `write_mem` route it,
by the mapping ceres holds, and that mapping. -/
def ceresBus (image : Image) (c : CeresBus) (a : Access) :
    Result ((Option Std.U8 × Bool) × CeresBus) := do
  let ours ← memory.relation.in_scope a c.mapped
  let (r, c') ← memory.relation.ceres_m_cycle c a image
  ok ((if ours then r else none, c.mapped), c')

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

/-- Related states map the boot ROM alike. -/
theorem related_mapped {n : NetBus} {c : CeresBus} (h : BusRelated n c) :
    (!n.unmapped) = c.mapped := by
  unfold BusRelated memory.relation.related at h
  obtain ⟨b, hb, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq, Bool.and_eq_true] at h
  have hm : (n.unmapped != c.mapped) = true := by tauto
  revert hm
  cases n.unmapped <;> cases c.mapped <;> simp

/-- The bus side's M-cycle, from every related pair, with any CPU access and
any boot ROM (Kani's step). -/
-- @assumes bus-side-step-agrees
theorem bus_side_steps (kani : KaniBusSide) (image : Image) :
    Steps (netBus image) (ceresBus image) (fun a b => a = b) (fun o p => o = p)
      (fun _ _ _ _ => False) BusRelated := by
  intro n c h a b hab
  subst hab
  right
  have k := kani n c image a
  unfold memory.relation.step_agrees at k
  obtain ⟨b1, hb1, k⟩ := bind_eq_ok k
  rw [h, Result.ok.injEq] at hb1
  subst hb1
  simp only [↓reduceIte] at k
  obtain ⟨ours, ho, k⟩ := bind_eq_ok k
  obtain ⟨⟨nr, n'⟩, hn, k⟩ := bind_eq_ok k
  obtain ⟨⟨cr, c'⟩, hc, k⟩ := bind_eq_ok k
  obtain ⟨s, hs, k⟩ := bind_eq_ok k
  obtain ⟨r, hr, k⟩ := bind_eq_ok k
  refine ⟨(if ours then nr else none, c.mapped), n', (if ours then cr else none, c.mapped), c',
    ?_, ?_, ?_, ?_⟩
  · simp [netBus, related_mapped h, ho, hn]
  · simp [ceresBus, ho, hc]
  · cases ours
    · rfl
    · simp only [Result.ok.injEq, Bool.and_eq_true] at k
      have hst : s = true := by simpa using k.1
      subst hst
      simp [same_read_true hs]
  · simp only [Result.ok.injEq, Bool.and_eq_true] at k
    have hrt : r = true := k.2
    subst hrt
    exact hr

/-- From related states, the bus side agrees for ever, with any boot ROM and
any CPU accesses. -/
-- @assumes bus-side-step-agrees
theorem bus_side_agrees (kani : KaniBusSide) (image : Image) (n : NetBus) (c : CeresBus)
    (h : BusRelated n c) :
    Agree (netBus image) (ceresBus image) (fun a b => a = b) (fun o p => o = p)
      (fun _ _ _ _ => False) n c :=
  (bus_side_steps kani image).agree h

end ceres_core.bus_side
