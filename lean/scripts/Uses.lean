import Lean
open Lean

/-!
# What the proofs use

`lake env lean --run scripts/Uses.lean OUT ROOT...`: writes, for the
knowledge base (`verify/knowledge`), the declarations of `lean/Ceres` (but
its translation, `Gen`) and `lean/Sketch` that Lean knows (`lean_decl.tsv`:
the name, the module, the kind), the proofs' declarations each theorem's
statement names (`lean_states.tsv`: the theorem, the name), and those each
root uses, through types, values and proofs, transitively (`lean_uses.tsv`:
the root, the name), and the axioms each declaration rests on beyond Lean's
three (`propext`, `Classical.choice`, `Quot.sound`), `sorryAx` among them
(`lean_axiom.tsv`: the name, the axiom).
Names are as the source writes them: a private name without Lean's prefix,
the compiler's auxiliaries (`match_1`, `proof_1`, ...) left out but followed.
-/

/-- Whether a module is the proofs' own: `Ceres` or `Sketch`, not `Gen`. -/
def ours (m : Name) : Bool :=
  (m.getRoot == `Ceres || m.getRoot == `Sketch) &&
    !(m.components.any (· == `Gen))

/-- The name as written in the source. -/
def userName (n : Name) : Name := (privateToUserName? n).getD n

def kindOf : ConstantInfo → String
  | .thmInfo _ => "theorem"
  | .defnInfo _ => "def"
  | .axiomInfo _ => "axiom"
  | .opaqueInfo _ => "opaque"
  | .inductInfo _ => "inductive"
  | .ctorInfo _ => "constructor"
  | .recInfo _ => "recursor"
  | .quotInfo _ => "quot"

/-- Lean's own axioms: a proof may rest on these. -/
def standard : List Name := [``propext, ``Classical.choice, ``Quot.sound]

/-- The axioms a constant rests on, with every constant's kept: one cache for
all, where `collectAxioms` starts afresh for each. -/
partial def axiomsOf (env : Environment) (c : Name) : StateM (NameMap NameSet) NameSet := do
  if let some axs := (← get).find? c then return axs
  modify (·.insert c {})
  let mut axs : NameSet := {}
  let consts : Array Name := match env.find? c with
    | some (.axiomInfo _) => #[]
    | some (.defnInfo v) => v.type.getUsedConstants ++ v.value.getUsedConstants
    | some (.thmInfo v) => v.type.getUsedConstants ++ v.value.getUsedConstants
    | some (.opaqueInfo v) => v.type.getUsedConstants ++ v.value.getUsedConstants
    | some (.ctorInfo v) => v.type.getUsedConstants
    | some (.recInfo v) => v.type.getUsedConstants
    | some (.inductInfo v) => v.type.getUsedConstants ++ v.ctors.toArray
    | _ => #[]
  if let some (.axiomInfo _) := env.find? c then axs := axs.insert c
  for d in consts do
    for a in (← axiomsOf env d) do axs := axs.insert a
  modify (·.insert c axs)
  return axs

def main (args : List String) : IO Unit := do
  let out :: roots := args | throw <| IO.userError "usage: Uses.lean OUT ROOT..."
  initSearchPath (← findSysroot)
  let env ← importModules #[{ module := `Ceres }, { module := `Sketch }] {} (trustLevel := 1024)
  let modOf (n : Name) : Option Name :=
    (env.getModuleIdxFor? n).map fun i => env.header.moduleNames[i.toNat]!
  let isOurs (n : Name) : Bool := (modOf n).any ours
  let mut decls := ""
  let mut states := ""
  for (n, c) in env.constants.map₁.toList do
    if isOurs n && !n.isInternalDetail then
      decls := decls ++ s!"{userName n}\t{(modOf n).get!}\t{kindOf c}\n"
      if let .thmInfo t := c then
        for m in t.type.getUsedConstants do
          if isOurs m && !m.isInternalDetail then
            states := states ++ s!"{userName n}\t{userName m}\n"
  IO.FS.writeFile (System.FilePath.mk out / "lean_decl.tsv") decls
  let mut axioms := ""
  let mut cache : NameMap NameSet := {}
  for (n, _) in env.constants.map₁.toList do
    if isOurs n && !n.isInternalDetail then
      let (axs, cache') := (axiomsOf env n).run cache
      cache := cache'
      for a in axs do
        unless standard.contains a do
          axioms := axioms ++ s!"{userName n}\t{a}\n"
  IO.FS.writeFile (System.FilePath.mk out / "lean_axiom.tsv") axioms
  IO.FS.writeFile (System.FilePath.mk out / "lean_states.tsv") states
  let mut uses := ""
  for r in roots do
    let root := r.toName
    unless env.contains root do throw <| IO.userError s!"no declaration {r}"
    let mut seen : NameSet := {}
    let mut todo := #[root]
    while h : todo.size > 0 do
      let n := todo.back
      todo := todo.pop
      if seen.contains n then continue
      seen := seen.insert n
      let some c := env.find? n | continue
      for m in c.getUsedConstantsAsSet do
        if !seen.contains m && isOurs m then todo := todo.push m
    for n in seen do
      if n != root && !n.isInternalDetail then
        uses := uses ++ s!"{root}\t{userName n}\n"
  IO.FS.writeFile (System.FilePath.mk out / "lean_uses.tsv") uses
