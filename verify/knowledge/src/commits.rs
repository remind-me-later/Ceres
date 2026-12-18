//! Commit messages held to CONTRIBUTING.md's convention.
//!
//! A Conventional Commits subject, and an `Assisted-by:` footer that names the tool and the
//! model as people call it (`Claude Code (Claude Opus 5.5)`), present on
//! every commit an AI agent helped with.

use std::process::Command;

use anyhow::{Context, Result, bail};

/// The commit types of Conventional Commits that CONTRIBUTING.md lists.
const TYPES: [&str; 11] = [
    "feat", "fix", "docs", "style", "refactor", "perf", "test", "build", "ci", "chore", "revert",
];

/// Whether `subject` is `type(scope)!: description`, the scope and `!`
/// optional.
fn conventional(subject: &str) -> bool {
    let Some((head, description)) = subject.split_once(": ") else {
        return false;
    };
    let head = head.strip_suffix('!').unwrap_or(head);
    let (kind, scope) = match head.split_once('(') {
        Some((kind, rest)) => match rest.strip_suffix(')') {
            Some(scope) => (kind, Some(scope)),
            None => return false,
        },
        None => (head, None),
    };
    TYPES.contains(&kind)
        && scope.is_none_or(|s| {
            !s.is_empty()
                && s.chars()
                    .all(|c| c.is_ascii_lowercase() || c.is_ascii_digit() || c == '-' || c == '_')
        })
        && !description.trim().is_empty()
}

/// What a commit message breaks of the convention: one line per problem.
#[must_use]
pub fn problems(message: &str) -> Vec<String> {
    let mut problems = Vec::new();
    let subject = message.lines().next().unwrap_or("");
    if !conventional(subject) {
        problems.push(format!(
            "the subject is not type(scope): description: {subject}"
        ));
    }
    let footers: Vec<&str> = message
        .lines()
        .filter(|l| l.starts_with("Assisted-by:"))
        .collect();
    let ai = message.lines().any(|l| {
        l.starts_with("Claude-Session:")
            || (l.starts_with("Co-Authored-By:") && l.contains("Claude"))
    });
    if ai && footers.is_empty() {
        problems.push("an AI agent helped, and there is no Assisted-by: footer".to_owned());
    }
    for footer in footers {
        let value = footer["Assisted-by:".len()..].trim();
        let model = value
            .strip_suffix(')')
            .and_then(|v| v.split_once(" ("))
            .map(|(_, model)| model);
        let ok = model.map_or_else(
            || !value.is_empty() && !value.contains(':'),
            |model| !model.is_empty() && model.chars().any(|c| c.is_uppercase() || c == ' '),
        );
        if !ok {
            problems.push(format!(
                "{footer}: name the tool, and the model as people call it, as in \
                 \"Assisted-by: Claude Code (Claude Opus 5.5)\""
            ));
        }
    }
    problems
}

/// The time (Unix seconds, the committer's) from which commits are held to
/// the convention.
///
/// It is that of 7cf3acd9, the last commit before this check. History is not rewritten, so the commits before it stay as they are (63
/// name the model by its identifier, 16 lack the footer).
pub const CHECKED_FROM: i64 = 1_797_613_397;

/// Each commit from `base` to `tip`, committed after `CHECKED_FROM`, that
/// breaks the convention, with its problems, as "HASH: problem" lines.
pub fn check(base: &str, tip: &str) -> Result<Vec<String>> {
    let out = Command::new("git")
        .args([
            "log",
            "--format=%h %ct%x00%B%x01",
            &format!("{base}..{tip}"),
        ])
        .output()
        .context("git log")?;
    if !out.status.success() {
        bail!("git log: {}", String::from_utf8_lossy(&out.stderr));
    }
    let log = String::from_utf8(out.stdout).context("git log: not UTF-8")?;
    let mut found = Vec::new();
    for entry in log.split('\u{1}') {
        let entry = entry.trim_start_matches('\n');
        let Some((head, message)) = entry.split_once('\0') else {
            continue;
        };
        let (hash, time) = head.split_once(' ').unwrap_or((head, "0"));
        if time.parse::<i64>().context("git log: a commit's time")? <= CHECKED_FROM {
            continue;
        }
        found.extend(
            problems(message)
                .into_iter()
                .map(|p| format!("{hash}: {p}")),
        );
    }
    Ok(found)
}

#[cfg(test)]
mod tests {
    use super::problems;

    const FOOTERS: &str = "\n\nAssisted-by: Claude Code (Claude Opus 5.5)\nCo-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>\n";

    #[test]
    fn a_conventional_commit_passes() {
        assert_eq!(
            problems(&format!("fix(ppu): end mode 3 a dot later{FOOTERS}")),
            Vec::<String>::new()
        );
        assert_eq!(problems("docs: wrap a long line\n"), Vec::<String>::new());
        assert_eq!(
            problems("refactor(memory)!: change the access API\n"),
            Vec::<String>::new()
        );
    }

    #[test]
    fn each_break_is_found() {
        assert_eq!(problems("Fix the PPU\n").len(), 1);
        assert_eq!(problems("feat(PPU): x\n").len(), 1);
        assert_eq!(
            problems("docs: x\n\nCo-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>\n"),
            ["an AI agent helped, and there is no Assisted-by: footer"]
        );
        assert_eq!(
            problems("docs: x\n\nAssisted-by: Claude Code (claude-opus-5-5)\n").len(),
            1
        );
        assert_eq!(
            problems("docs: x\n\nAssisted-by: Claude Code:claude-sonnet-5-5\n").len(),
            1
        );
    }
}
