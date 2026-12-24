// How the paper looks: an article of the American Mathematical Society
// (amsart), on the page that LMCS, a journal built on it, asks for: text of 6
// by 8.5 inches at 11pt. The words are in ceres.typ, and what ties them to the
// repository in lib.typ.

// The kinds of statement whose text is upright; the others' is in italics.
#let upright = ("Definition", "Example", "Remark")

// A number under its section's: 5.2. `loc` is where the numbered thing is.
#let by-section(..n) = numbering(
  "1.1",
  counter(heading).get().first(),
  ..n,
)

// A statement (Definition, Theorem, ...). All kinds share one count, by
// section. `name` goes in brackets after the number, and with it `lean`, the
// name in Lean of what is stated.
#let statement(kind, name: none, lean: none, body) = figure(
  kind: "statement",
  supplement: kind,
  numbering: by-section,
  {
    set align(left)
    set par(first-line-indent: 0pt)
    strong[#kind #context counter(figure.where(kind: "statement")).display(
        by-section,
      )]
    let names = (name, lean).filter(n => n != none)
    if names.len() > 0 [ (#names.join[; ])]
    strong[.]
    h(0.5em)
    if kind in upright { body } else { emph(body) }
  },
)
#let definition = statement.with("Definition")
#let theorem = statement.with("Theorem")
#let proposition = statement.with("Proposition")
#let corollary = statement.with("Corollary")
#let goal = statement.with("Goal")
#let example = statement.with("Example")
#let remark = statement.with("Remark")

#let proof(body) = block(above: 0.9em, below: 1.1em, {
  set par(first-line-indent: 0pt)
  emph[Proof.]
  h(0.5em)
  body
  [#h(1fr)#sym.wj#box(inset: (left: 0.8em), $square$)]
})

// A pyramid of levels, each a name and what limits it, the first at the top.
// The levels' lines go on to the right, where the words are.
#let pyramid(..levels) = {
  let levels = levels.pos()
  let (base, height, gap, words) = (4.6cm, 1.05cm, 0.5cm, 8.4cm)
  let n = levels.len()
  // Its edges at the height of line i.
  let left-edge = i => base / 2 * (1 - i / n)
  let right-edge = i => base / 2 * (1 + i / n)
  let end = base + gap + words
  box(width: end, height: height * n, {
    place(polygon(
      stroke: 0.6pt,
      (base / 2, 0pt),
      (base, height * n),
      (0pt, height * n),
    ))
    for (i, (name, limit)) in levels.enumerate() {
      let y = height * i
      if i > 0 {
        place(line(
          start: (left-edge(i), y),
          end: (right-edge(i), y),
          stroke: 0.6pt,
        ))
        place(line(
          start: (right-edge(i), y),
          end: (end, y),
          stroke: (thickness: 0.4pt, dash: "dotted"),
        ))
      }
      place(dx: base + gap, dy: y, box(
        height: height,
        width: words,
        align(left + horizon, {
          set par(justify: false, first-line-indent: 0pt, leading: 0.45em)
          text(size: 10pt, name)
          linebreak()
          text(size: 9pt, limit)
        }),
      ))
    }
  })
}

// A part of the paper: a line of its own, outside the headings' numbers.
#let part(number, title) = block(
  above: 2.6em,
  below: 1.4em,
  sticky: true,
  width: 100%,
  align(center, text(size: 12pt, weight: "bold")[Part #number. #title]),
)

// The page, the headings and the rest, for `#show: article.with(...)`.
#let article(title: "", short: "", author: "", note: none, abstract, body) = {
  set document(title: title, author: author)
  set page(
    paper: "a4",
    margin: (x: 2.88cm, top: 3.6cm, bottom: 3.8cm),
    numbering: "1",
    header: context {
      let page = counter(page).get().first()
      if page > 1 {
        set text(size: 8pt)
        let number = str(page)
        let running = upper(if calc.odd(page) { short } else { author })
        if calc.odd(page) [#h(1fr)#running#h(1fr)#number] else [
          #number#h(1fr)#running#h(1fr)
        ]
      }
    },
    footer: context if counter(page).get().first() == 1 {
      align(center, text(size: 8pt)[1])
    },
  )
  set text(font: "New Computer Modern", size: 11pt, lang: "en")
  set par(
    justify: true,
    leading: 0.58em,
    spacing: 0.58em,
    first-line-indent: 1.2em,
  )

  // Sections centred in small capitals; subsections run into their text, so
  // no blank line may follow them.
  set heading(numbering: "1.1")
  show heading.where(level: 1): it => block(
    above: 1.9em,
    below: 1em,
    width: 100%,
    align(center, text(size: 11pt, weight: "regular", smallcaps({
      if it.numbering != none [#counter(heading).display().]
      h(0.5em)
      it.body
    }))),
  )
  show heading.where(level: 2): it => {
    // A paragraph after a block is not indented.
    block(above: 1.1em, below: 0pt)
    text(size: 11pt, strong[#counter(heading).display(). #it.body.])
    h(0.5em)
  }

  // Statements are counted by section.
  show heading.where(level: 1): it => {
    counter(figure.where(kind: "statement")).update(0)
    it
  }
  show figure.where(kind: "statement"): it => block(
    above: 1.1em,
    below: 1.1em,
    width: 100%,
    breakable: false,
    it.body,
  )

  show figure
    .where(kind: image)
    .or(figure.where(kind: table))
    .or(
      figure.where(kind: raw),
    ): set block(above: 1.5em, below: 1.5em)
  show figure: set place(clearance: 2em)
  show figure.caption: it => {
    set text(size: 9.5pt)
    set par(first-line-indent: 0pt)
    smallcaps[#it.supplement #context it.counter.display(it.numbering).]
    h(0.4em)
    it.body
  }
  set table(stroke: none, inset: (x: 6pt, y: 3.5pt))
  show table: set text(size: 9.5pt)
  show table: set par(justify: false, first-line-indent: 0pt)

  set raw(theme: none)
  show raw: set text(font: ("New Computer Modern Mono", "DejaVu Sans Mono"))
  show raw.where(block: false): set text(size: 1.2em)
  show raw.where(block: true): set text(size: 8.8pt)
  show raw.where(block: true): set par(justify: false, leading: 0.5em)
  show raw.where(block: true): it => block(
    above: 1em,
    below: 1em,
    inset: (left: 1.2em),
    align(left, it),
  )

  set list(indent: 1.2em, body-indent: 0.5em, spacing: 0.7em)
  set enum(indent: 1.2em, body-indent: 0.5em, spacing: 0.7em)
  show list: set block(above: 0.9em, below: 0.9em)
  show enum: set block(above: 0.9em, below: 0.9em)
  show math.equation.where(block: true): set block(above: 1em, below: 1em)

  set bibliography(title: "References", style: "alpha.csl")
  show bibliography: set text(size: 9.5pt)
  show bibliography: set par(first-line-indent: 0pt)

  align(center, {
    set par(justify: false, first-line-indent: 0pt)
    v(1.2em)
    text(size: 13pt, weight: "bold", upper(title))
    v(1.1em)
    text(size: 10pt, upper(author))
    v(1.2em)
  })
  pad(x: 1.2cm, {
    set text(size: 9.5pt)
    set par(first-line-indent: 0pt)
    [#smallcaps[Abstract.] #abstract]
    if note != none {
      v(0.6em)
      note
    }
  })
  body
}
