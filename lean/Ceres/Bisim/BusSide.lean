import Ceres.Bisim.Dma
open Aeneas Aeneas.Std Result ceres_core ceres_core.bisim

/-!
# The bus side: HRAM, the boot ROM's mapping, FF50, the undecoded I/O, and the board on the pins

Kani proves the bus side's M-cycle for every pair of states and every boot
ROM (`netlist_bus_side` asserts `memory::relation::step_agrees`), the
hypothesis `KaniBusSide`: from a pair `related` matches (the same HRAM and
mapping, the netlist's last phase writing neither FF50 nor the pins, the
rest of its flip-flops free), an M-cycle with any CPU access and any OAM DMA
on the external bus leaves the pair related, an access to HRAM, FF50, the
mapped boot ROM or the undecoded I/O (`in_scope`) reads the same on both
sides, and, but for a CPU access of the board beside the DMA's read of it
(`dma_conflict`, the known difference `KDma`), the board gets the same
operation from both: the CPU's access where the address map names the
cartridge or work RAM (`board_op`) and the DMA's read (`ceres_op`), which the
netlist's chip shows on its pins (`net_m_cycle`), and nothing else. A read of
the board, the CPU's or the DMA's, takes what the board drives, whatever it
is.

The board's devices (the cartridge, work RAM) are not the DMG-CPU's: they are
the same on both sides, any device `board` that takes an operation and
answers a read (`Board`). So the bus side's block is the chip's bus side with
the board on its pins (`netBus`, `ceresBus`), and gives out its own read, the
boot ROM's mapping as the M-cycle starts, which the address map takes, and
the board's answer. Another access's read is another block's.
-/

namespace ceres_core.bus_side

abbrev NetBus := ceres_netlist.bus.NetBus
abbrev CeresBus := memory.relation.CeresBus
abbrev Access := memory.relation.Access
abbrev Image := Array Std.U8 256#usize
abbrev BoardOp := memory.relation.BoardOp

/-- The board's devices: an operation's answer (a read's byte) and the
devices after it. -/
abbrev Board (Bd : Type) := Bd → BoardOp → Std.U8 × Bd

/-- What the bus side gives out: the read of its own addresses, the boot
ROM's mapping as the M-cycle starts, and the board's answer, the CPU's read
of it or the DMA's. -/
abbrev SideOut := (Option Std.U8 × Bool) × Std.U8

/-- What it takes: the CPU's access, and the OAM DMA's read of the board in
the M-cycle, its source, where it copies from outside VRAM. -/
abbrev BusIn := Access × Option Std.U16

section
variable {Bd : Type}

/-- The netlist's M-cycle, from E to D, with the boot ROM's `image`, the
DMA's address on the pins where it reads the board, and the board on them:
what a read of the bus side's reads, as H has it, by the mapping the netlist
holds, none of another's; that mapping; and what the board answers to what
the pins showed it. The DMA's address after the A edge is its next copy's,
which the M-cycle does not name: it takes this one's, the claim holding for
any. -/
def netBus (board : Board Bd) (image : Image) (n : NetBus × Bd) (a : BusIn) :
    Result (SideOut × (NetBus × Bd)) := do
  let ours ← memory.relation.in_scope a.1 (!n.1.unmapped)
  let ((r, op), n') ← memory.relation.net_bus n.1 a.1 a.2 a.2 image
  ok (((if ours then r else none, !n.1.unmapped), (board n.2 op).1), (n', (board n.2 op).2))

/-- Ceres's M-cycle: the access as `Gb::read_mem` and `write_mem` route it,
by the mapping ceres holds; that mapping; and the board's answer to the
access where it is the board's, or to the DMA's read (`Gb::dma_read`). -/
def ceresBus (board : Board Bd) (image : Image) (c : CeresBus × Bd) (a : BusIn) :
    Result (SideOut × (CeresBus × Bd)) := do
  let ours ← memory.relation.in_scope a.1 c.1.mapped
  let op ← memory.relation.ceres_op a.1 c.1.mapped a.2
  let (r, c') ← memory.relation.ceres_m_cycle c.1 a.1 image
  ok (((if ours then r else none, c.1.mapped), (board c.2 op).1), (c', (board c.2 op).2))

end

/-- The chip's bus sides match, at the start of the netlist's E. -/
def BusRelated (n : NetBus) (c : CeresBus) : Prop :=
  memory.relation.related n c = ok true

/-- With the board: the same devices. -/
def SideRelated {Bd : Type} (n : NetBus × Bd) (c : CeresBus × Bd) : Prop :=
  BusRelated n.1 c.1 ∧ n.2 = c.2

/-- The known difference: a CPU access of the board in an M-cycle where the
DMA reads it, by the mapping ceres holds (`dma_conflict`). -/
-- @difference-unshown
def KDma {Bd : Type} (_ : NetBus × Bd) (c : CeresBus × Bd) (_ b : BusIn) : Prop :=
  memory.relation.dma_conflict b.1 c.1.mapped b.2 = ok true

/-- What Kani proves. -/
-- @kani memory::bisim::netlist_bus_side
def KaniBusSide : Prop :=
  ∀ net ceres image access dma_before dma_after byte,
    memory.relation.step_agrees net ceres image access dma_before dma_after byte = ok true

theorem same_read_true {a b : Option Std.U8}
    (h : memory.relation.same_read a b = ok true) : a = b := by
  unfold memory.relation.same_read at h
  rcases a with _ | x <;> rcases b with _ | y <;> simp_all

theorem same_op_true {a b : BoardOp} (h : memory.relation.same_op a b = ok true) : a = b := by
  unfold memory.relation.same_op at h
  rcases a with _ | x | ⟨x, v⟩ | _ <;> rcases b with _ | y | ⟨y, w⟩ | _ <;> simp_all

/-- Related states map the boot ROM alike. -/
theorem related_mapped {n : NetBus} {c : CeresBus} (h : BusRelated n c) :
    (!n.unmapped) = c.mapped := by
  unfold BusRelated memory.relation.related at h
  obtain ⟨b, hb, h⟩ := bind_eq_ok h
  simp only [Result.ok.injEq, Bool.and_eq_true] at h
  have hm : (n.unmapped != c.mapped) = true := by tauto
  revert hm
  cases n.unmapped <;> cases c.mapped <;> simp

/-- The bus side's M-cycle with the board, from every related pair, with any
CPU access, any DMA read of the board, any boot ROM and any board (Kani's
step), but for a CPU access of the board beside the DMA's read. -/
-- @assumes bus-side-step-agrees
-- @assumes ceres-routes-by-region
-- @assumes cpu-board-access-beside-dma
theorem bus_side_steps {Bd : Type} (kani : KaniBusSide) (board : Board Bd) (image : Image) :
    Steps (netBus board image) (ceresBus board image) (fun a b => a = b) (fun o p => o = p)
      KDma SideRelated := by
  intro n c h a b hab
  subst hab
  obtain ⟨h, hd⟩ := h
  have k := kani n.1 c.1 image a.1 a.2 a.2 255#u8
  unfold memory.relation.step_agrees at k
  obtain ⟨b1, hb1, k⟩ := bind_eq_ok k
  rw [h, Result.ok.injEq] at hb1
  subst hb1
  simp only [↓reduceIte] at k
  obtain ⟨ours, ho, k⟩ := bind_eq_ok k
  obtain ⟨cf, hcf, k⟩ := bind_eq_ok k
  by_cases hk : cf = true
  · left
    subst hk
    exact hcf
  right
  have hf : cf = false := by simpa using hk
  subst hf
  obtain ⟨cop, hcop, k⟩ := bind_eq_ok k
  obtain ⟨bo, -, k⟩ := bind_eq_ok k
  obtain ⟨cbr, -, k⟩ := bind_eq_ok k
  obtain ⟨bd, hbd, k⟩ := bind_eq_ok k
  obtain ⟨⟨⟨nr, nop, cp⟩, n', bd'⟩, hn, k⟩ := bind_eq_ok k
  obtain ⟨⟨cr, c'⟩, hc, k⟩ := bind_eq_ok k
  obtain ⟨s1, hs1, k⟩ := bind_eq_ok k
  obtain ⟨s2, hs2, k⟩ := bind_eq_ok k
  obtain ⟨s3, -, k⟩ := bind_eq_ok k
  obtain ⟨s4, hs4, k⟩ := bind_eq_ok k
  simp only [Result.ok.injEq, Bool.and_eq_true, Bool.false_or] at k
  obtain ⟨⟨⟨⟨k1, k2⟩, -⟩, -⟩, k4⟩ := k
  subst k2 k4
  have hop : nop = cop := same_op_true hs2
  subst hop
  refine ⟨((if ours then nr else none, c.1.mapped), (board c.2 nop).1), (n', (board c.2 nop).2),
    ((if ours then cr else none, c.1.mapped), (board c.2 nop).1), (c', (board c.2 nop).2),
    ?_, ?_, ?_, ⟨hs4, rfl⟩⟩
  · simp [netBus, memory.relation.net_bus, related_mapped h, ho, hbd, hn, hd]
  · simp [ceresBus, ho, hcop, hc]
  · cases ours
    · rfl
    · have hs1t : s1 = true := by simpa using k1
      subst hs1t
      simp [same_read_true hs1]

/-- From related states, the bus side agrees for ever, with any boot ROM, any
board, any CPU accesses and DMA reads, but for their conflicts. -/
-- @assumes bus-side-step-agrees
-- @assumes cpu-board-access-beside-dma
theorem bus_side_agrees {Bd : Type} (kani : KaniBusSide) (board : Board Bd) (image : Image)
    (n : NetBus × Bd) (c : CeresBus × Bd) (h : SideRelated n c) :
    Agree (netBus board image) (ceresBus board image) (fun a b => a = b) (fun o p => o = p)
      KDma n c :=
  (bus_side_steps kani board image).agree h

end ceres_core.bus_side
