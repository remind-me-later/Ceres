//! A harness's covers: a cover's function and the description its
//! `kani::cover!` gives, rather than Kani's number in the function, which
//! changes as covers are added before it.

use std::collections::BTreeMap;

/// The covers a harness's goto program contains, as goto-instrument's
/// `--show-properties` lists them, in their order, each once: a cover's
/// property, its location, then its description, alone (Kani 0.68) or
/// after its check's id (`[KANI_CHECK_ID_...] `, before):
///
/// ```text
/// Property timing::relation::step_agrees.cover.2:
///   file ... function timing::relation::step_agrees
///   ends reloading
///   !(var_4 != FALSE)
/// ```
pub fn of_program(properties: &str) -> Vec<[String; 2]> {
    let mut found = Vec::new();
    // The cover's function, and whether its location was read.
    let mut function: Option<(&str, bool)> = None;
    for line in properties.lines() {
        if let Some(f) = line
            .strip_prefix("Property ")
            .and_then(|rest| rest.strip_suffix(':'))
            .and_then(cover_function)
        {
            function = Some((f, false));
            continue;
        }
        if line.starts_with("Property ") {
            function = None;
            continue;
        }
        let Some((f, located)) = function else {
            continue;
        };
        let text = line.trim_start();
        if !located && text.starts_with("file ") {
            function = Some((f, true));
            continue;
        }
        let description = check_description(line).unwrap_or(text);
        let cover = [f.to_owned(), description.to_owned()];
        if !found.contains(&cover) {
            found.push(cover);
        }
        function = None;
    }
    found
}

/// The covers of a harness's results (cargo kani's `--output-into-files`),
/// with their status (SATISFIED, UNSATISFIABLE or UNREACHABLE), sorted; a
/// description twice in a function is satisfied if either is:
///
/// ```text
/// Check 12: timing::relation::step_agrees.cover.1
///          - Status: SATISFIED
///          - Description: "interrupt"
/// ```
pub fn of_results(results: &str) -> Vec<[String; 3]> {
    let mut seen: BTreeMap<(String, String), String> = BTreeMap::new();
    let mut function: Option<&str> = None;
    let mut status = "";
    for line in results.lines() {
        if let Some(f) = check_function(line) {
            function = Some(f);
            status = "";
        } else if function.is_some()
            && let Some(s) = line.trim_start().strip_prefix("- Status: ")
            && let Some(word) = s
                .split(char::is_whitespace)
                .next()
                .filter(|w| !w.is_empty())
        {
            status = word;
        } else if let Some(f) = function
            && let Some(description) = line
                .trim_start()
                .strip_prefix("- Description: \"")
                .and_then(|rest| rest.strip_suffix('"'))
        {
            let entry = seen
                .entry((f.to_owned(), description.to_owned()))
                .or_default();
            if entry != "SATISFIED" {
                status.clone_into(entry);
            }
            function = None;
        }
    }
    seen.into_iter()
        .map(|((function, description), status)| [function, description, status])
        .collect()
}

/// `FUNCTION.cover.N`'s function.
fn cover_function(name: &str) -> Option<&str> {
    let at = name.rfind(".cover.")?;
    let number = &name[at + ".cover.".len()..];
    (at > 0 && !number.is_empty() && number.bytes().all(|b| b.is_ascii_digit()))
        .then(|| &name[..at])
}

/// `Check N: FUNCTION.cover.M`'s function.
fn check_function(line: &str) -> Option<&str> {
    let rest = line.strip_prefix("Check ")?;
    let digits = rest.bytes().take_while(u8::is_ascii_digit).count();
    let name = rest[digits..].strip_prefix(": ")?;
    (digits > 0).then_some(())?;
    cover_function(name)
}

/// `  [KANI_CHECK_ID_...] DESCRIPTION`'s description.
fn check_description(line: &str) -> Option<&str> {
    let rest = line.trim_start().strip_prefix("[KANI_CHECK_ID_")?;
    let end = rest.find(']')?;
    rest[end + 1..].strip_prefix(' ')
}

#[cfg(test)]
mod tests {
    use super::*;

    fn own<const N: usize>(cover: [&str; N]) -> [String; N] {
        cover.map(str::to_owned)
    }

    #[test]
    fn a_program_lists_each_cover_once() {
        let properties = "\
Property timing::relation::step_agrees.cover.2:
  file a.rs line 3 function timing::relation::step_agrees
  [KANI_CHECK_ID_ceres_core_1] ends reloading
Property timing::relation::step_agrees.assertion.1:
  [KANI_CHECK_ID_ceres_core_2] not a cover
Property a.cover.b.cover.10:
  [KANI_CHECK_ID_x] the last .cover. names it
Property timing::relation::step_agrees.cover.3:
  [KANI_CHECK_ID_ceres_core_3] ends reloading
Property g.cover.1:
  file b.rs line 9 column 5 function g
  VBlank
  !(var_4 != FALSE)
Property g.assertion.1:
  file b.rs line 10 column 5 function g
  not a cover
";
        assert_eq!(
            of_program(properties),
            [
                own(["timing::relation::step_agrees", "ends reloading"]),
                own(["a.cover.b", "the last .cover. names it"]),
                own(["g", "VBlank"]),
            ]
        );
    }

    #[test]
    fn results_take_a_description_satisfied_once() {
        let results = "\
Check 12: f.cover.1
         - Status: UNSATISFIABLE
         - Description: \"x\"
Check 13: f.cover.2
         - Status: SATISFIED
         - Description: \"x\"
Check 14: f.cover.3
         - Status: SATISFIED
         - Description: \"\"y\" quoted\"
Check 15: f.cover.4
         - Status: UNSATISFIABLE
         - Description: \"x\"
Check 16: f.assertion.1
         - Status: SUCCESS
         - Description: \"not a cover\"
";
        assert_eq!(
            of_results(results),
            [
                own(["f", "\"y\" quoted", "SATISFIED"]),
                own(["f", "x", "SATISFIED"]),
            ]
        );
    }
}
