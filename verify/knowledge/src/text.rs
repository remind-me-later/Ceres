//! Markdown written from data: lines wrapped as the documents wrap them, and
//! a written document compared with the one in the repository.

/// The documents' width.
pub const WIDTH: usize = 78;

/// Stands for a space inside a figure's tag while a paragraph is wrapped.
const KEEP: char = '\u{1}';

/// `text` (one paragraph: its line breaks are spaces) as lines of at most
/// `WIDTH`.
///
/// The first line goes after `first`, the rest after `rest`. A word longer
/// than a line stands alone on its line; a figure's tag
/// (`<!-- @figure NAME -->`, which `knowledge.sh` reads a line at a time) is
/// one word.
#[must_use]
pub fn wrap(text: &str, first: &str, rest: &str) -> Vec<String> {
    let mut parts = text.split("<!-- ");
    let mut kept = parts.next().unwrap_or("").to_owned();
    for part in parts {
        let (tag, after) = part.split_once(" -->").unwrap_or((part, ""));
        kept.push_str("<!--");
        kept.push(KEEP);
        kept.push_str(&tag.replace(' ', &KEEP.to_string()));
        kept.push(KEEP);
        kept.push_str("-->");
        kept.push_str(after);
    }
    wrap_words(&kept, first, rest)
        .into_iter()
        .map(|l| l.replace(KEEP, " "))
        .collect()
}

fn wrap_words(text: &str, first: &str, rest: &str) -> Vec<String> {
    let mut lines = Vec::new();
    let mut line = first.to_owned();
    let mut empty = true;
    for word in text.split_whitespace() {
        if !empty && line.chars().count() + 1 + word.chars().count() > WIDTH {
            lines.push(std::mem::replace(&mut line, rest.to_owned()));
            empty = true;
        }
        if !empty {
            line.push(' ');
        }
        line.push_str(word);
        empty = false;
    }
    lines.push(line);
    lines
}

/// Each paragraph of `text` (paragraphs part at a blank line) wrapped, with
/// a blank line between them.
#[must_use]
pub fn paragraphs(text: &str) -> Vec<String> {
    let mut out = Vec::new();
    for paragraph in text.trim().split("\n\n") {
        if !out.is_empty() {
            out.push(String::new());
        }
        out.extend(wrap(paragraph, "", ""));
    }
    out
}

/// `text` with the value of each figure (`NUMBER<!-- @figure ... -->`) left
/// out: what a written document and the repository's must agree on, since
/// `knowledge.sh figures` keeps the values.
#[must_use]
pub fn without_figures(text: &str) -> String {
    const TAG: &str = "<!-- @figure ";
    let mut out = String::with_capacity(text.len());
    let mut rest = text;
    while let Some(at) = rest.find(TAG) {
        let before = rest[..at].trim_end_matches(|c: char| c.is_ascii_digit() || c == ',');
        out.push_str(before);
        out.push_str(TAG);
        rest = &rest[at + TAG.len()..];
    }
    out.push_str(rest);
    out
}

/// The lines that open and close a region of a document written from a
/// source: `<!-- @generated NAME: ... -->` (or `NAME -->`) and
/// `<!-- @end NAME -->`, each a line of its own.
fn region_bounds(text: &str, name: &str) -> Option<(usize, usize)> {
    let open = format!("<!-- @generated {name}");
    let close = format!("<!-- @end {name} -->");
    let start = text
        .match_indices(&open)
        .map(|(at, _)| at)
        .find(|&at| text[at + open.len()..].starts_with([':', ' ']))?;
    let body = start + text[start..].find('\n')? + 1;
    let end = body + text[body..].find(&close)?;
    Some((body, end))
}

/// The region NAME of `text`: the lines between its two tags.
#[must_use]
pub fn region<'a>(text: &'a str, name: &str) -> Option<&'a str> {
    region_bounds(text, name).map(|(a, b)| &text[a..b])
}

/// `text` with the region NAME's lines replaced by `lines` (which end in a
/// line break), or `None` if it has no such region.
#[must_use]
pub fn with_region(text: &str, name: &str, lines: &str) -> Option<String> {
    let (a, b) = region_bounds(text, name)?;
    Some(format!("{}{lines}{}", &text[..a], &text[b..]))
}

#[cfg(test)]
mod tests {
    use super::{region, with_region, without_figures, wrap};

    #[test]
    fn regions_are_found_and_replaced() {
        let text = "a\n<!-- @generated x: from y -->\nold\n<!-- @end x -->\nb\n";
        assert_eq!(region(text, "x"), Some("old\n"));
        assert_eq!(region(text, "x."), None);
        assert_eq!(region(text, "z"), None);
        assert_eq!(
            with_region(text, "x", "new\nlines\n").as_deref(),
            Some("a\n<!-- @generated x: from y -->\nnew\nlines\n<!-- @end x -->\nb\n")
        );
    }

    #[test]
    fn wraps_at_the_width() {
        let text = "word ".repeat(40);
        let lines = wrap(&text, "- ", "  ");
        assert!(lines.iter().all(|l| l.chars().count() <= super::WIDTH));
        assert!(lines[0].starts_with("- word") && lines[1].starts_with("  word"));
    }

    #[test]
    fn a_figure_is_one_word() {
        let text = format!(
            "{}12<!-- @figure kb.retire.half_dot --> end",
            "word ".repeat(13)
        );
        let lines = wrap(&text, "", "");
        assert!(
            lines
                .iter()
                .any(|l| l.contains("12<!-- @figure kb.retire.half_dot -->"))
        );
    }

    #[test]
    fn figures_values_are_left_out() {
        assert_eq!(
            without_figures("a 1,234<!-- @figure kb.x --> b"),
            without_figures("a 7<!-- @figure kb.x --> b")
        );
        assert_ne!(
            without_figures("a 1<!-- @figure kb.x --> b"),
            without_figures("a 1<!-- @figure kb.y --> b")
        );
    }
}
