// What ties the paper to the repository: its numbers, names and code are read
// from the sources as it compiles, and one that is gone stops the compile.
// Paths are from the repository's root (`--root`).

// The documents whose tagged figures the paper takes. knowledge.sh check
// holds each to its record.
#let documents = (
  "/doc/what-remains.md",
  "/doc/proof-plan.md",
  "/verify/knowledge/README.md",
  "/hdl/results.md",
).map(read)

// The figure `name` (`NUMBER<!-- @figure NAME -->`) as the documents have it.
#let figure-of(name) = {
  let tag = regex(
    "([0-9][0-9,]*)<!-- @figure " + name.replace(".", "\\.") + " -->",
  )
  let found = documents.map(d => d.match(tag)).filter(m => m != none)
  assert(found.len() > 0, message: "no document has the figure " + name)
  found.first().captures.first()
}

// A number typed in a document, not tagged there: `phrase`, which `path` must
// still say (line breaks aside).
#let stated(phrase, path) = {
  let words = s => s.replace(regex("\\s+"), " ")
  assert(
    words(read(path)).contains(phrase),
    message: path + " no longer says: " + phrase,
  )
  phrase
}

// A name of the code, which `path` must still define: after a keyword of Lean's
// or Rust's, as a field, or as a TOML table. A Rust method is looked for by its
// last part, a Lean name whole.
#let name-in(path, name) = {
  let own = name.split("::").last().replace(".", "\\.")
  let defined = regex(
    "(?m)(\\b(def|theorem|coinductive|fn|struct|enum|const) "
      + own
      + "(\\s|[({<:]|$))|(^\\s*(pub(\\([a-z]+\\))? )?"
      + own
      + ": )|(^\\["
      + own
      + "\\])",
  )
  assert(
    read(path).contains(defined),
    message: path + " no longer defines " + name,
  )
  raw(name)
}

// The text of `path` from each `(from, to)`: from the line `from` starts in,
// through the first `to` after it. Several pieces are joined by an ellipsis.
#let excerpt(path, lang, ..pieces) = {
  let source = read(path)
  let cut = ((from, to)) => {
    let start = source.position(from)
    assert(start != none, message: path + " no longer has: " + from)
    let rest = source.slice(start)
    let end = rest.position(to)
    assert(
      end != none,
      message: path + " no longer has, after " + from + ": " + to,
    )
    let indent = source.slice(0, start).split("\n").last()
    (indent + rest.slice(0, end + to.len())).split("\n")
  }
  let blocks = pieces.pos().map(cut)
  let lines = blocks.join(("    …",))
  let margin = calc.min(
    ..blocks
      .flatten()
      .filter(l => l.trim() != "")
      .map(l => l.len() - l.trim(at: start).len()),
  )
  let shown = lines.map(l => if l.trim() == "…" { l } else {
    l.slice(calc.min(margin, l.len()))
  })
  raw(shown.join("\n"), block: true, lang: lang)
}

// Kani's verdicts (verify/kani/results.tsv): each harness's row, the planted
// faults' aside.
#let verdicts = (
  read("/verify/kani/results.tsv")
    .split("\n")
    .filter(l => (
      l != "" and not l.starts-with("#") and not l.starts-with("fault/")
    ))
    .map(l => {
      let f = l.split("\t")
      (
        harness: f.at(0),
        verdict: f.at(2),
        seconds: int(f.at(3)),
        mib: int(f.at(6)),
      )
    })
)

// The reach probe's record (verify/probe/reach.tsv), a dictionary a ROM.
#let reach = {
  let lines = read("/verify/probe/reach.tsv")
    .split("\n")
    .filter(l => l != "" and not l.starts-with("#"))
    .map(l => l.split("\t"))
  let head = lines.first()
  lines.slice(1).map(l => head.zip(l).to-dict())
}
#let roms-meeting(column) = reach.filter(r => r.at(column) != "-").len()

// 12306 as 12,306.
#let grouped(n) = {
  let digits = str(n)
  let out = ""
  for (i, d) in digits.clusters().enumerate() {
    if i > 0 and calc.rem(digits.len() - i, 3) == 0 { out += "," }
    out += d
  }
  out
}

// A statement set apart and numbered.
#let statement(kind, title, body) = figure(
  kind: "statement",
  supplement: kind,
  block(
    width: 100%,
    inset: (x: 10pt, y: 8pt),
    stroke: (left: 1.5pt + luma(120)),
    align(left)[
      *#kind #context counter(figure.where(kind: "statement")).display()*
      (#title). #body
    ],
  ),
)
