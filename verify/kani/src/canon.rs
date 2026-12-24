//! The canonical form of the sources Kani's verdicts are about, which a
//! verdict's hash is of: what the compiler reads of them, so that a change
//! it does not read (a comment, a doc, the layout, a manifest's formatting)
//! leaves the hash, and the verdicts, as they were.
//!
//! Each path is printed, with the length of its canonical form, then that
//! form:
//!
//! - Rust: the tokens rustc lexes (`proc_macro2`'s lexer), without the
//!   comments, which are no tokens, and the docs (`///` and `//!` lex to
//!   `#[doc = "..."]` and `#![doc = "..."]`), printed with one layout. Every
//!   other token is kept as written, string literals' text among them, and
//!   so is whether a punctuation mark is joined to the next (`&&` is not
//!   `& &`). A macro's input and a `macro_rules!` body keep their docs: a
//!   macro can take a doc as a value.
//! - `Cargo.lock`: the packages the CRATEs depend on, theirs among them, as
//!   TOML below; the other crates' dependencies are not the harnesses'.
//! - TOML: the values Cargo reads, tables' keys sorted; comments, quoting,
//!   layout and the order of keys and tables dropped. Arrays keep their
//!   order. The workspace's own list of its crates is dropped too.
//! - Anything else: its bytes.
//!
//! Only rustdoc reads a doc but a macro, which can read the item it is
//! given, docs and all: of ceres-core's and ceres-netlist's, only Kani's and
//! the compiler's own, none of which does, as long as the CRATEs depend on
//! nothing (Cargo.lock): else this fails, until the dependency is known not
//! to read docs ([`KNOWN_DEPENDENCIES`]).
//!
//! A path git lists that is not there (deleted, not yet staged) is left
//! out. A file that does not lex or parse fails the whole form, so that a
//! hash is never of what was not read.

use {
    anyhow::{Context, Result, anyhow, bail},
    proc_macro2::{Delimiter, Group, TokenStream, TokenTree},
    std::{collections::BTreeSet, ffi::OsStr, fmt::Write as _, io, path::Path},
};

/// The packages the CRATEs may depend on: none of their macros reads a doc.
const KNOWN_DEPENDENCIES: &[&str] = &[];

/// The canonical form of the files at `paths` (relative to `tree`, as git
/// lists them), of `Cargo.lock` the packages `crates` depend on.
pub fn form(tree: &Path, paths: &[String], crates: &[String]) -> Result<Vec<u8>> {
    let mut out = Vec::new();
    for path in paths {
        let bytes = match std::fs::read(tree.join(path)) {
            Ok(bytes) => bytes,
            Err(e) if e.kind() == io::ErrorKind::NotFound => continue,
            Err(e) => return Err(e).with_context(|| format!("reading {path}")),
        };
        let form = canonical(path, &bytes, crates)
            .with_context(|| format!("the canonical form of {path}"))?;
        out.extend_from_slice(format!("{path} {}\n", form.len()).as_bytes());
        out.extend_from_slice(&form);
        out.push(b'\n');
    }
    Ok(out)
}

/// The canonical form of the file at `path`, of contents `bytes`.
fn canonical(path: &str, bytes: &[u8], crates: &[String]) -> Result<Vec<u8>> {
    // Exactly: rustc takes a module from `.rs` alone.
    let path = Path::new(path);
    let extension = path.extension().and_then(OsStr::to_str);
    let form = if extension == Some("rs") {
        rust_form(std::str::from_utf8(bytes)?)?
    } else if path.file_name() == Some(OsStr::new("Cargo.lock")) {
        lock_form(std::str::from_utf8(bytes)?, crates)?
    } else if extension == Some("toml") {
        let mut value = toml::from_str(std::str::from_utf8(bytes)?)?;
        if path == Path::new("Cargo.toml") {
            without_members(&mut value);
        }
        toml_form(&value)
    } else {
        return Ok(bytes.to_vec());
    };
    Ok(form.into_bytes())
}

/// The workspace's manifest without the list of its crates, which changes
/// nothing of how the CRATEs compile: another crate leaves the verdicts.
fn without_members(manifest: &mut toml::Table) {
    if let Some(toml::Value::Table(workspace)) = manifest.get_mut("workspace") {
        workspace.remove("members");
        workspace.remove("default-members");
    }
}

/// A Rust file's tokens, without comments or docs.
fn rust_form(text: &str) -> Result<String> {
    let tokens: TokenStream = text.parse().map_err(|e| anyhow!("{e}"))?;
    Ok(without_docs(tokens).to_string())
}

/// The trees without their doc attributes (`#[doc ...]`, `#![doc ...]`), at
/// every depth but a macro's input.
fn without_docs(tokens: TokenStream) -> TokenStream {
    let trees: Vec<TokenTree> = tokens.into_iter().collect();
    let mut kept = Vec::with_capacity(trees.len());
    let mut i = 0;
    while i < trees.len() {
        if let Some(width) = doc_attribute(&trees[i..]) {
            i += width;
            continue;
        }
        kept.push(match &trees[i] {
            TokenTree::Group(group) if !macro_input(&trees[..i]) => {
                TokenTree::Group(Group::new(group.delimiter(), without_docs(group.stream())))
            }
            tree => tree.clone(),
        });
        i += 1;
    }
    kept.into_iter().collect()
}

/// How many trees a doc attribute takes at the start of `trees`: `#`, `!`
/// for an inner one, and the brackets, whose first token is `doc`.
fn doc_attribute(trees: &[TokenTree]) -> Option<usize> {
    let TokenTree::Punct(hash) = trees.first()? else {
        return None;
    };
    if hash.as_char() != '#' {
        return None;
    }
    let at = match trees.get(1)? {
        TokenTree::Punct(bang) if bang.as_char() == '!' => 2,
        _ => 1,
    };
    let TokenTree::Group(group) = trees.get(at)? else {
        return None;
    };
    let doc = group.delimiter() == Delimiter::Bracket
        && matches!(group.stream().into_iter().next(), Some(TokenTree::Ident(name)) if name == "doc");
    doc.then_some(at + 1)
}

/// Whether a group after `before` is a macro's input, after `name!`, or a
/// `macro_rules!` body, after `macro_rules! name`. (`if !(...)` is taken
/// for one too: its docs kept, the form is only finer.)
fn macro_input(before: &[TokenTree]) -> bool {
    match before {
        [.., TokenTree::Ident(_), TokenTree::Punct(bang)] => bang.as_char() == '!',
        [
            ..,
            TokenTree::Ident(rules),
            TokenTree::Punct(bang),
            TokenTree::Ident(_),
        ] => rules == "macro_rules" && bang.as_char() == '!',
        _ => false,
    }
}

/// Cargo.lock's packages that `crates` depend on, theirs among them.
fn lock_form(text: &str, crates: &[String]) -> Result<String> {
    if crates.is_empty() {
        bail!("no crates to take the dependencies of");
    }
    let mut lock: toml::Table = toml::from_str(text)?;
    let Some(toml::Value::Array(packages)) = lock.remove("package") else {
        bail!("no packages");
    };
    let field = |package: &toml::Value, key: &str| {
        package
            .get(key)
            .and_then(toml::Value::as_str)
            .unwrap_or_default()
            .to_owned()
    };
    // The packages reached: (name, version).
    let mut reached = BTreeSet::new();
    let mut todo: Vec<(String, Option<String>)> =
        crates.iter().map(|name| (name.clone(), None)).collect();
    while let Some((name, version)) = todo.pop() {
        let mut found = false;
        for package in &packages {
            let at = (field(package, "name"), field(package, "version"));
            if at.0 != name || version.as_ref().is_some_and(|v| *v != at.1) {
                continue;
            }
            found = true;
            if !reached.insert(at) {
                continue;
            }
            // "name", "name version" or "name version (source)".
            let dependencies = package.get("dependencies").and_then(toml::Value::as_array);
            for dependency in dependencies.into_iter().flatten() {
                let mut words = dependency.as_str().unwrap_or_default().split(' ');
                let name = words.next().unwrap_or_default().to_owned();
                todo.push((name, words.next().map(str::to_owned)));
            }
        }
        if !found {
            bail!("no package {name} {}", version.unwrap_or_default());
        }
    }
    for (name, _) in &reached {
        if !crates.contains(name) && !KNOWN_DEPENDENCIES.contains(&name.as_str()) {
            bail!(
                "{} now depend on {name}: whether a macro of it reads docs, which the \
                 canonical form leaves out, is not known (see KNOWN_DEPENDENCIES)",
                crates.join(" and ")
            );
        }
    }
    let kept = packages
        .into_iter()
        .filter(|package| reached.contains(&(field(package, "name"), field(package, "version"))))
        .collect();
    lock.insert("package".to_owned(), toml::Value::Array(kept));
    Ok(toml_form(&lock))
}

/// A TOML table's values, its keys sorted.
fn toml_form(table: &toml::Table) -> String {
    let mut out = String::new();
    write_table(table, &mut out);
    out
}

fn write_table(table: &toml::Table, out: &mut String) {
    let mut keys: Vec<&String> = table.keys().collect();
    keys.sort();
    out.push('{');
    for key in keys {
        // Debug quotes and escapes: no key or string runs into the next.
        let _ = write!(out, "{key:?}=");
        write_value(&table[key], out);
        out.push(',');
    }
    out.push('}');
}

fn write_value(value: &toml::Value, out: &mut String) {
    let _ = match value {
        toml::Value::String(text) => write!(out, "{text:?}"),
        toml::Value::Integer(n) => write!(out, "{n}"),
        toml::Value::Float(x) => write!(out, "{x:?}"),
        toml::Value::Boolean(b) => write!(out, "{b}"),
        toml::Value::Datetime(time) => write!(out, "d{time}"),
        toml::Value::Array(items) => {
            out.push('[');
            for item in items {
                write_value(item, out);
                out.push(',');
            }
            out.push(']');
            Ok(())
        }
        toml::Value::Table(table) => {
            write_table(table, out);
            Ok(())
        }
    };
}

#[cfg(test)]
mod tests {
    use super::{lock_form, rust_form, toml_form};

    fn same(a: &str, b: &str) {
        assert_eq!(
            rust_form(a).unwrap(),
            rust_form(b).unwrap(),
            "{a:?} and {b:?}"
        );
    }

    fn differ(a: &str, b: &str) {
        assert_ne!(
            rust_form(a).unwrap(),
            rust_form(b).unwrap(),
            "{a:?} and {b:?}"
        );
    }

    fn toml(text: &str) -> String {
        toml_form(&toml::from_str(text).unwrap())
    }

    #[test]
    fn comments_and_docs_are_not_read() {
        same("fn f() { /* a */ 1 // b\n }", "fn f() { 1 }");
        same("/// a doc\nfn f() {}", "fn f() {}");
        same("/** a doc */ fn f() {}", "fn f() {}");
        same("//! the module\nfn f() {}", "fn f() {}");
        same("/*! the module */ fn f() {}", "fn f() {}");
        same(
            "mod m {\n    /// deep\n    fn f() {}\n}",
            "mod m { fn f() {} }",
        );
        same("/* a /* nested */ comment */ fn f() {}", "fn f() {}");
        same("#[doc = \"x\"] fn f() {}", "fn f() {}");
        same("#[doc(hidden)] fn f() {}", "fn f() {}");
        same("struct S { /// field\n a: u8 }", "struct S { a: u8 }");
        same("m!(a /* in a macro */ b);", "m!(a b);");
    }

    #[test]
    fn a_macro_input_keeps_its_docs() {
        differ("m! { /// a\n x }", "m! { /// b\n x }");
        differ("m!(#[doc = \"a\"] x);", "m!(x);");
        differ(
            "macro_rules! m { () => { /// a\n fn f() {} } }",
            "macro_rules! m { () => { fn f() {} } }",
        );
        same("/// outside\nfn f() { m!(x) }", "fn f() { m!(x) }");
    }

    #[test]
    fn layout_is_not_read() {
        same("fn f(){1}", "fn  f ( )\n{\n    1\n}");
        same("let x = [1, 2];", "let x = [\n    1,\n    2\n];");
    }

    #[test]
    fn code_is_read() {
        differ("fn f() { 1 }", "fn f() { 2 }");
        differ("fn f() {}", "fn g() {}");
        differ("#[inline] fn f() {}", "fn f() {}");
        differ(
            "#[kani::unwind(11)] fn f() {}",
            "#[kani::unwind(12)] fn f() {}",
        );
        differ("#[cfg_attr(kani, doc = \"a\")] fn f() {}", "fn f() {}");
        differ("fn f() { a && b }", "fn f() { a & & b }");
        differ("fn f() { a.b }", "fn f() { a . b . c }");
        differ("let x = [1, 2];", "let x = [1, 2,];");
        differ("let x = 0x10;", "let x = 16;");
    }

    #[test]
    fn strings_and_chars_are_read_as_written() {
        differ("const S: &str = \"// a\";", "const S: &str = \"// b\";");
        differ(
            "const S: &str = r#\"/* a */\"#;",
            "const S: &str = r#\"/* b */\"#;",
        );
        differ(
            "const S: &[u8] = b\"/* a */\";",
            "const S: &[u8] = b\"/* b */\";",
        );
        differ("const C: char = '/';", "const C: char = '*';");
        same(
            "fn f<'a>(x: &'a u8) -> char { 'x' } // c",
            "fn f<'a>(x: &'a u8) -> char { 'x' }",
        );
        same(
            "const S: &str = \"/* not a comment */\"; // one",
            "const S: &str = \"/* not a comment */\";",
        );
    }

    #[test]
    fn toml_values_are_read_and_nothing_else() {
        let a = "[package]\nname = 'x' # the name\nversion = \"1\"\n\n[dependencies]\ny = \"2\"\n";
        let b = "[dependencies]\ny = '2'\n[package]\nversion = '1'\nname = \"x\"\n";
        assert_eq!(toml(a), toml(b));
        let c = "[package]\nname = 'x'\nversion = \"2\"\n\n[dependencies]\ny = \"2\"\n";
        assert_ne!(toml(a), toml(c));
        assert_ne!(toml("f = [1, 2]"), toml("f = [2, 1]"));
        assert_ne!(toml("f = '1'"), toml("f = 1"));
        assert_eq!(
            toml("[target.'cfg(kani)'.dependencies]\nn = { path = '..' }"),
            toml("[target.\"cfg(kani)\".dependencies]\nn = { path = \"..\" }\n# end")
        );
        assert_eq!(toml("a.b = 1"), toml("[a]\nb = 1"));
    }

    #[test]
    fn the_workspaces_crates_are_not_read_but_its_settings_are() {
        let form = |path, text: &str| super::canonical(path, text.as_bytes(), &[]).unwrap();
        let one = "[workspace]\nmembers = ['a']\nresolver = '3'\n[profile.dev]\nopt-level = 1\n";
        let two = one.replace("['a']", "['a', 'b']");
        assert_eq!(form("Cargo.toml", one), form("Cargo.toml", &two));
        assert_ne!(form("a/Cargo.toml", one), form("a/Cargo.toml", &two));
        let other = one.replace("opt-level = 1", "opt-level = 2");
        assert_ne!(form("Cargo.toml", one), form("Cargo.toml", &other));
    }

    const LOCK: &str = "version = 4\n\n[[package]]\nname = \"core\"\nversion = \"0.1.0\"\n\
        dependencies = [\"net\"]\n\n[[package]]\nname = \"gui\"\nversion = \"0.1.0\"\n\
        dependencies = [\"core\", \"lib 1.0.0\"]\n\n[[package]]\nname = \"lib\"\n\
        version = \"1.0.0\"\n\n[[package]]\nname = \"lib\"\nversion = \"2.0.0\"\n\n\
        [[package]]\nname = \"net\"\nversion = \"0.1.0\"\n";

    fn crates() -> Vec<String> {
        vec!["core".to_owned(), "net".to_owned()]
    }

    #[test]
    fn a_lock_keeps_the_crates_packages() {
        let other = LOCK
            .replace("\"1.0.0\"", "\"1.0.1\"")
            .replace("lib 1.0.0", "lib 1.0.1");
        assert_eq!(
            lock_form(LOCK, &crates()).unwrap(),
            lock_form(&other, &crates()).unwrap()
        );
        let changed = LOCK.replace("dependencies = [\"net\"]\n", "");
        assert_ne!(
            lock_form(LOCK, &crates()).unwrap(),
            lock_form(&changed, &crates()).unwrap()
        );
    }

    #[test]
    fn a_dependency_not_known_fails() {
        let gained = LOCK.replace("[\"net\"]", "[\"net\", \"lib 2.0.0\"]");
        let error = lock_form(&gained, &crates()).unwrap_err().to_string();
        assert!(error.contains("depend on lib"), "{error}");
        assert!(lock_form(LOCK, &["none".to_owned()]).is_err());
        assert!(lock_form(LOCK, &[]).is_err());
    }

    #[test]
    fn what_does_not_lex_fails() {
        assert!(rust_form("fn f() { \"unclosed }").is_err());
        assert!(rust_form("fn f() { (] }").is_err());
        assert!(toml::from_str::<toml::Table>("a = ").is_err());
    }
}
