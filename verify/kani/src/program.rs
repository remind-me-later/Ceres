//! A harness's goto program, as `goto-instrument --show-goto-functions`
//! dumps it, in a canonical form, which the program's hash takes: two
//! compilations of the same program give the same text, whatever else
//! changed in the crate.
//!
//! rustc numbers the crate's static allocations and Kani its globals across
//! the whole crate (`AllocId(N, ...)`, `ceres_core::global::N`), so an edit
//! anywhere renumbers them. They are renamed in the order they first appear
//! in the functions' bodies, the functions taken in their names' order
//! (which no number enters), `__CPROVER_initialize` left out of that count:
//! it assigns every global its initial value, in the order of their
//! numbered names, so its lines are sorted once renamed. The source
//! locations (file, line, column) are dropped: they label the results, and
//! do not change what CBMC checks; so are the instructions' numbers, which
//! run on across the functions in their order (a jump names its target by a
//! label of its function's).
//!
//! A function's mangled name (`_R...`, Rust's v0 mangling) numbers the impl
//! it is in among its module's (`Xs<n>_`, `Ms<n>_`), the derived ones after
//! those written, so a new impl renumbers the derives' after it. Each is
//! replaced by its demangled name, which the dump gives in the function's
//! header (`NAME /* MANGLED */`) and in which no such number enters: a trait
//! has one impl for a type, a type one method of a name. A closure's type in
//! it is named by its place in the source: its lines are dropped (a function
//! instantiated with two closures of a file comes out the same twice, and
//! keeps its mangled names). A demangled name two mangled ones share keeps
//! them mangled. Two programs that come out the same here differ at most in
//! those names, consistently renamed, and in their locations.
//!
//! The text is bytes, as the dump's: the patterns are ASCII.

use std::collections::HashMap;

type Line = Vec<u8>;

/// The dump in its canonical form.
pub fn canonical(dump: &[u8]) -> Vec<u8> {
    let mut blocks = read_blocks(dump);
    demangle(&mut blocks);

    let mut names = Names::default();
    // First appearances: the functions in their headers' order, but the
    // initializer; then what only the initializer names, in its sorted
    // order.
    let mut functions: Vec<&Vec<Line>> = blocks.iter().filter(|b| !is_initializer(b)).collect();
    functions.sort_by(|a, b| header(a).cmp(header(b)));
    for block in functions {
        for line in block {
            names.rename(line, true);
        }
    }
    for block in blocks.iter().filter(|b| is_initializer(b)) {
        let mut lines: Vec<&Line> = block.iter().collect();
        lines.sort();
        for line in lines {
            names.rename(line, true);
        }
    }

    let mut out: Vec<Line> = Vec::with_capacity(blocks.len());
    for block in &blocks {
        let mut lines: Vec<Line> = block.iter().map(|l| names.rename(l, false)).collect();
        if is_initializer(block) && !lines.is_empty() {
            // The instruction numbers follow the order: drop them before
            // sorting.
            let head = lines.remove(0);
            let mut rest: Vec<Line> = lines.into_iter().map(|l| without_number(&l)).collect();
            rest.sort();
            lines = std::iter::once(head).chain(rest).collect();
        }
        out.push(lines.concat());
    }
    out.sort();
    out.concat()
}

/// The dump's functions, each its lines (with their newlines), from the line
/// of `^` before its header; blank lines, the instructions' numbers and
/// locations dropped, closures named by their file alone.
fn read_blocks(dump: &[u8]) -> Vec<Vec<Line>> {
    let mut blocks: Vec<Vec<Line>> = Vec::new();
    for line in dump.split_inclusive(|&b| b == b'\n') {
        if line.starts_with(b"Reading GOTO program") {
            continue;
        }
        let body = body(line);
        if !body.is_empty() && body.iter().all(|&b| b == b'^') {
            blocks.push(Vec::new());
            continue;
        }
        let Some(block) = blocks.last_mut() else {
            continue;
        };
        if line.iter().all(|&b| is_space(b)) {
            continue;
        }
        let line = closures(line);
        if is_location(body_of(&line)) {
            continue;
        }
        block.push(line);
    }
    blocks
}

/// A line without its newline.
fn body(line: &[u8]) -> &[u8] {
    line.strip_suffix(b"\n").unwrap_or(line)
}

fn body_of(line: &Line) -> &[u8] {
    body(line)
}

/// Perl's `\s`.
const fn is_space(b: u8) -> bool {
    matches!(b, b' ' | b'\t' | b'\n' | b'\r' | 0x0b | 0x0c)
}

/// Perl's `\w`, on bytes.
const fn is_word(b: u8) -> bool {
    b.is_ascii_alphanumeric() || b == b'_'
}

fn digits(text: &[u8]) -> usize {
    text.iter().take_while(|b| b.is_ascii_digit()).count()
}

/// A closure's type, `{closure@FILE:L:C: L:C}`, as `{closure@FILE}`.
fn closures(line: &[u8]) -> Line {
    const OPEN: &[u8] = b"{closure@";
    let mut out = Vec::with_capacity(line.len());
    let mut i = 0;
    while i < line.len() {
        if line[i..].starts_with(OPEN)
            && let Some((file, end)) = closure_at(&line[i + OPEN.len()..])
        {
            out.extend_from_slice(OPEN);
            out.extend_from_slice(file);
            out.push(b'}');
            i += OPEN.len() + end;
        } else {
            out.push(line[i]);
            i += 1;
        }
    }
    out
}

/// `FILE:L:C: L:C}` at the start of `text`: the file, and where it ends.
fn closure_at(text: &[u8]) -> Option<(&[u8], usize)> {
    let file = text.iter().take_while(|&&b| b != b':' && b != b'}').count();
    if file == 0 {
        return None;
    }
    let mut at = file;
    for sep in [b":" as &[u8], b":", b": ", b":", b"}"] {
        // Each separator follows a number (but the first, which follows the
        // file).
        if at != file {
            let n = digits(&text[at..]);
            if n == 0 {
                return None;
            }
            at += n;
        }
        if !text[at..].starts_with(sep) {
            return None;
        }
        at += sep.len();
    }
    Some((&text[..file], at))
}

/// An instruction's number and location: `// 12 file F line L column C
/// function G`, or the number alone.
fn is_location(body: &[u8]) -> bool {
    let start = body.iter().take_while(|&&b| is_space(b)).count();
    let Some(rest) = body[start..].strip_prefix(b"// ") else {
        return false;
    };
    let n = digits(rest);
    n > 0 && (rest.len() == n || rest[n] == b' ')
}

/// The line, emptied (but its newline) if it is an instruction's number
/// alone.
fn without_number(line: &[u8]) -> Line {
    let body = body(line);
    let start = body.iter().take_while(|&&b| is_space(b)).count();
    let alone = body[start..]
        .strip_prefix(b"// ")
        .is_some_and(|rest| !rest.is_empty() && digits(rest) == rest.len());
    if alone {
        line[body.len()..].to_vec()
    } else {
        line.to_vec()
    }
}

/// A function's header, its first line (none: empty).
fn header(block: &[Line]) -> &[u8] {
    block.first().map_or(&[], Vec::as_slice)
}

fn is_initializer(block: &[Line]) -> bool {
    header(block).starts_with(b"__CPROVER_initialize ")
}

/// The mangled names (`_R` and word characters), demangled where the
/// demangled name is one's alone, as the functions' headers give them
/// (`NAME /* MANGLED */`).
fn demangle(blocks: &mut [Vec<Line>]) {
    let mut demangled: HashMap<Vec<u8>, Vec<u8>> = HashMap::new();
    let mut uses: HashMap<Vec<u8>, usize> = HashMap::new();
    for block in blocks.iter() {
        if let Some((name, mangled)) = block.first().and_then(|h| header_names(h)) {
            demangled.insert(mangled.to_vec(), name.to_vec());
            *uses.entry(name.to_vec()).or_default() += 1;
        }
    }
    for line in blocks.iter_mut().flatten() {
        *line = replace_mangled(line, |m| {
            demangled
                .get(m)
                .filter(|d| uses.get(*d) == Some(&1))
                .cloned()
        });
    }
}

/// A header's demangled and mangled names.
fn header_names(header: &[u8]) -> Option<(&[u8], &[u8])> {
    let body = body(header).strip_suffix(b" */")?;
    let at = body.windows(4).rposition(|w| w == b" /* ")?;
    let mangled = &body[at + 4..];
    (mangled.len() > 2 && mangled.starts_with(b"_R") && mangled.iter().all(|&b| is_word(b)))
        .then(|| (&body[..at], mangled))
}

/// The line with each `_R\w+` that `with` names replaced.
fn replace_mangled(line: &[u8], with: impl Fn(&[u8]) -> Option<Vec<u8>>) -> Line {
    let mut out = Vec::with_capacity(line.len());
    let mut i = 0;
    while i < line.len() {
        if line[i..].starts_with(b"_R") && line.get(i + 2).is_some_and(|&b| is_word(b)) {
            let end = i + 2 + line[i + 2..].iter().take_while(|&&b| is_word(b)).count();
            let token = &line[i..end];
            match with(token) {
                Some(name) => out.extend_from_slice(&name),
                None => out.extend_from_slice(token),
            }
            i = end;
        } else {
            out.push(line[i]);
            i += 1;
        }
    }
    out
}

/// The canonical names of the allocations and globals.
#[derive(Default)]
struct Names {
    canonical: HashMap<Vec<u8>, Vec<u8>>,
    next: usize,
}

impl Names {
    /// The line with its allocations and globals renamed; a name not seen
    /// yet takes the next number if `count`.
    fn rename(&mut self, line: &[u8], count: bool) -> Line {
        let mut out = Vec::with_capacity(line.len());
        let mut i = 0;
        while i < line.len() {
            if let Some(n) = numbered_at(&line[i..]) {
                let found = &line[i..i + n];
                if !self.canonical.contains_key(found) {
                    let kind: &[u8] = if found.starts_with(b"AllocId") {
                        b"alloc"
                    } else {
                        b"global"
                    };
                    let name = if count {
                        let name = [kind, b"#", self.next.to_string().as_bytes()].concat();
                        self.next += 1;
                        name
                    } else {
                        [kind, b"?", found].concat()
                    };
                    self.canonical.insert(found.to_vec(), name);
                }
                out.extend_from_slice(&self.canonical[found]);
                i += n;
            } else {
                out.push(line[i]);
                i += 1;
            }
        }
        out
    }
}

/// The length of the allocation (`AllocId(N, WORD)`) or global
/// (`ceres_core::global::N`) at the start of `text`.
fn numbered_at(text: &[u8]) -> Option<usize> {
    if let Some(rest) = text.strip_prefix(b"AllocId(") {
        let n = digits(rest);
        let rest = rest[n..].strip_prefix(b", ").filter(|_| n > 0)?;
        let w = rest.iter().take_while(|&&b| is_word(b)).count();
        return (w > 0 && rest.get(w) == Some(&b')')).then_some(8 + n + 2 + w + 1);
    }
    let rest = text.strip_prefix(b"ceres_core::global::")?;
    let n = digits(rest);
    (n > 0).then_some(20 + n)
}

#[cfg(test)]
mod tests {
    use super::canonical;

    fn text(dump: &str) -> String {
        String::from_utf8(canonical(dump.as_bytes())).unwrap()
    }

    #[test]
    fn locations_numbers_and_order_do_not_count() {
        let a = "Reading GOTO program from 'a.out'\n\
            ^^^^\n\
            b /* _Rb1 */\n\
            \n\
            \x20       // 3 file x.rs line 9 column 1 function b\n\
            \x20       x = AllocId(7, ceres_core);\n\
            ^^^^\n\
            a /* _Ra1 */\n\
            \x20       // 1 file x.rs line 2 column 1 function a\n\
            \x20       y = ceres_core::global::12 + AllocId(7, ceres_core);\n";
        let b = "^^^^\n\
            a /* _Ra2 */\n\
            \x20       // 5 file y.rs line 4 column 3 function a\n\
            \x20       y = ceres_core::global::40 + AllocId(9, ceres_core);\n\
            ^^^^\n\
            b /* _Rb2 */\n\
            \x20       x = AllocId(9, ceres_core);\n";
        assert_eq!(text(a), text(b));
        assert_eq!(
            text(a),
            "a /* a */\n        y = global#0 + alloc#1;\nb /* b */\n        x = alloc#1;\n"
        );
    }

    #[test]
    fn a_shared_demangled_name_keeps_them_mangled() {
        let dump = "^^^^\nf /* _Rx1 */\n  call _Rx1\n^^^^\nf /* _Rx2 */\n  call _Rx2\n";
        assert_eq!(
            text(dump),
            "f /* _Rx1 */\n  call _Rx1\nf /* _Rx2 */\n  call _Rx2\n"
        );
    }

    #[test]
    fn closures_lose_their_lines() {
        let dump = "^^^^\nf /* _Rf */\n  g::<{closure@src/a.rs:3:4: 5:6}>\n";
        assert_eq!(text(dump), "f /* f */\n  g::<{closure@src/a.rs}>\n");
    }

    #[test]
    fn the_initializer_is_sorted_once_renamed() {
        let dump = "^^^^\n__CPROVER_initialize /* _Ri */\n\
            \x20 ceres_core::global::9 = 1;\n\
            \x20 ceres_core::global::3 = 2;\n\
            ^^^^\nf /* _Rf */\n  ceres_core::global::9;\n";
        assert_eq!(
            text(dump),
            "__CPROVER_initialize /* __CPROVER_initialize */\n  \
             global#0 = 1;\n  global#1 = 2;\nf /* f */\n  global#0;\n"
        );
    }
}
