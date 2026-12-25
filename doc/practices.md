# Practices

*Reference: how Ceres meets the principles of the manifesto today, each
practice with the principle it serves and the texts it draws from.*

[MANIFESTO.md](../MANIFESTO.md) states the principles. These practices are
how we meet them today, and each names the principle it serves. We take
principles from the texts below, not their processes. We claim conformance
to none of them. Several of the standards are sold, so check the text
itself before you change what this page says it draws from.

- **Terms** (terms are exact). [The glossary](glossary.md) defines
  each term the project uses: what kind of thing it is, and what sets it
  apart. It lists the words not to use for it, and the names the code uses
  for it today. Its source is `verify/knowledge/terms.toml`, from which
  ceres-knowledge writes the glossary and counts the uses left of the
  words it retires. It should also say which names of the netlist (dmg-sim's
  gates), of the hardware documentation (Pan Docs) and of ceres refer to
  the same thing; so far it gives only the rule for gate names. A new term
  goes into the glossary with the change that first uses it. Drawn from
  ISO 704 and ISO 1087; general software engineering terms are used as
  ISO/IEC/IEEE 24765 defines them.
- **Facts and assumptions** (terms are exact; we are honest).
  - Each entry of `verify/knowledge/facts.toml` is singular, unambiguous
    and verifiable, and says what would settle it (ISO/IEC/IEEE 29148, on
    single requirements).
  - `verify/knowledge/assumptions.toml` gives each assumption its kind of
    evidence; an open one is an argument not yet made (ISO/IEC/IEEE
    15026-2).
  - Code names what it implements and rests on with `@fact`, `@assumes`
    and `@discharges` (see [Testing](../CONTRIBUTING.md#testing)).
- **Interfaces** (parts compose; interfaces carry little).
  - Each block is held to the netlist by a relation and its proofs.
  - A proof names what it assumes and what it discharges.
  - Lean composes the blocks' proofs into the whole machine's
    ([verification.md](verification.md)).
- **Checks** (we are honest). A check is sound: it never says a property
  holds when it does not (RTCA DO-333). A check that passes at once is
  shown to fail on a planted fault. Examples are `verify/kani/faults`, and
  the planted rows of the knowledge base's tests.
- **Records and figures** (everything is auditable).
  - A record names the hashes of the sources and tools it was made from.
    It is superseded, never edited.
  - A figure in a document is tagged, `@figure`, and computed by
    `verify/knowledge/knowledge.sh figures`.
  - A record must be authentic, reliable, whole and usable (ISO 15489-1).
- **Decisions** (everything is auditable). A decision that changes what
  the project takes as given is recorded with its context, the options
  weighed, and its consequences: Nygard's decision records, and
  ISO/IEC/IEEE 42010 on decisions and their rationale. They are kept in
  `verify/knowledge/decisions.toml`, from which ceres-knowledge writes
  [decisions.md](decisions.md); a check holds each reference to what it
  names. There are 45<!-- @figure kb.decisions --> so far.
- **Documents** (terms are exact; everything is auditable).
  - Each document is one Diátaxis type and says which in its first line:
    tutorial, how-to guide, reference or explanation.
    `verify/knowledge/documents.toml` lists every document with its type,
    and a check holds the two together (`cargo test --package
    ceres-knowledge --test documents`, which also checks the glossary and
    the decisions against their sources). It also marks the documents that
    still hold records typed in rather than computed:
    4<!-- @figure kb.documents.records --> so far.
  - Documents are written in plain language (ISO 24495-1): readers get what
    they need, can find it, can understand it and can use it.
  - Every relative link and anchor resolves, and a check computes it
    (`cargo test --package ceres-knowledge --test links`, which
    `verify/checks/checks.sh` runs on every change and CI on every merge to
    main).
  - Where plain language and exact terms pull apart, exact terms win. A
    term is repeated, never varied. A term that is also an everyday word is
    defined in the glossary or replaced.
- **Commits** (everything is auditable): Conventional Commits
  ([CONTRIBUTING.md](../CONTRIBUTING.md#commit-message-convention)), with
  an `Assisted-by:` footer on every commit an AI agent helped with.
  `cargo run --package ceres-knowledge -- commits BASE` checks the commits
  since BASE, and `verify/checks/checks.sh commit` its message before it
  commits.

Not taken:

- ISO/IEC/IEEE 15289's set of information items;
- ISO 15489-1's retention schedules and roles;
- graphical assurance notations;
- controlled languages.

Sources:

- ISO 704:2022, *Terminology work — Principles and methods*.
- ISO 1087:2019, *Terminology work and terminology science — Vocabulary*.
- ISO/IEC/IEEE 24765:2017, *Systems and software engineering — Vocabulary*.
- ISO/IEC/IEEE 29148:2018, *Systems and software engineering — Life cycle
  processes — Requirements engineering*.
- ISO/IEC/IEEE 15026-2:2022, *Systems and software engineering — Systems
  and software assurance — Part 2: Assurance case*,
  <https://www.iso.org/standard/80625.html>.
- RTCA DO-333 (2011), *Formal Methods Supplement to DO-178C and DO-278A*.
- ISO 15489-1:2016, *Information and documentation — Records management —
  Part 1: Concepts and principles*.
- ISO/IEC/IEEE 42010:2022, *Software, systems and enterprise —
  Architecture description*, <https://www.iso.org/standard/74393.html>.
- Michael Nygard, "Documenting Architecture Decisions" (2011),
  <https://cognitect.com/blog/2011/11/15/documenting-architecture-decisions>.
- Daniele Procida, *Diátaxis*, <https://diataxis.fr/>.
- ISO 24495-1:2023, *Plain language — Part 1: Governing principles and
  guidelines*, <https://www.iso.org/standard/78907.html>.
