//! What the runs took, to find where Kani's time goes: `kani.sh times`
//! adds up `results.tsv` by group, `kani.sh log` sums up a harness's log.
//! Both only read; neither says anything of a verdict's sources.

use {
    crate::records::{self, SECONDS, Table, field},
    std::{collections::BTreeMap, fmt::Write as _},
};

/// The loops `log` lists for each harness.
const LOOPS: usize = 6;
/// The characters it gives of a loop's place (generics make them long).
const PLACE: usize = 130;

/// A group's sums.
#[derive(Default)]
struct Sum {
    harnesses: usize,
    seconds: u64,
    /// MiB times seconds, what a run under a memory cap is limited by.
    memory: u64,
    peak: u64,
    longest: (u64, String),
}

impl Sum {
    fn add(&mut self, row: &[String]) {
        let seconds = field(row, SECONDS).parse().unwrap_or(0);
        let peak = records::peak_of(row).unwrap_or(0);
        self.harnesses += 1;
        self.seconds += seconds;
        self.memory += seconds * peak;
        self.peak = self.peak.max(peak);
        if seconds >= self.longest.0 {
            self.longest = (seconds, short(field(row, 0)).to_owned());
        }
    }
}

fn short(name: &str) -> &str {
    name.rsplit("::").next().unwrap_or(name)
}

/// `part` of `whole`, in tenths of a percent, as a percentage.
fn share(part: u64, whole: u64) -> String {
    let tenths = (part * 1000 + whole / 2).checked_div(whole).unwrap_or(0);
    format!("{}.{}%", tenths / 10, tenths % 10)
}

/// The harnesses' last runs, added up: a line for each of `wanted`, of the
/// harnesses whose names contain it, or for each module without any. The
/// planted faults are left out; a harness two of `wanted` match counts in
/// both.
pub fn times(results: &Table, wanted: &[String]) -> String {
    let mut total = Sum::default();
    let mut groups: BTreeMap<String, Sum> = BTreeMap::new();
    for want in wanted {
        groups.entry(want.clone()).or_default();
    }
    for row in results.rows() {
        let name = field(row, 0);
        if name.starts_with("fault/") {
            continue;
        }
        total.add(row);
        if wanted.is_empty() {
            let module = name.rsplit_once("::").map_or("", |(module, _)| module);
            groups.entry(module.to_owned()).or_default().add(row);
        }
        for want in wanted.iter().filter(|want| name.contains(want.as_str())) {
            groups.entry(want.clone()).or_default().add(row);
        }
    }
    let mut groups: Vec<_> = groups.into_iter().collect();
    groups.sort_by_key(|(_, sum)| std::cmp::Reverse(sum.seconds));
    groups.push(("all".to_owned(), total));
    let (seconds, memory) = groups
        .last()
        .map_or((0, 0), |(_, all)| (all.seconds, all.memory));
    let mut out =
        "harnesses  seconds   share  mem*time  peak MiB  group (its longest)\n".to_owned();
    for (group, sum) in &groups {
        let _ = writeln!(
            out,
            "{:9}  {:7}  {:>6}  {:>8}  {:8}  {group} ({} {})",
            sum.harnesses,
            sum.seconds,
            share(sum.seconds, seconds),
            share(sum.memory, memory),
            sum.peak,
            sum.longest.1,
            sum.longest.0,
        );
    }
    out
}

/// A loop CBMC unrolled, over all its calls.
#[derive(Default)]
struct Loop {
    passes: u64,
    /// The most passes one call took.
    most: u64,
    /// The passes of other loops unrolled between its own: how much is in
    /// its body, which its own passes do not say.
    inside: u64,
    /// The line of its last pass.
    last: u64,
}

/// A harness's log, summed up: the verdict, the seconds, CBMC's symbolic
/// execution and the solver's calls (one for the checks, one or more for
/// the covers), the program's steps, the checks that failed, and the loops
/// with the most unrolled inside them.
pub fn log(text: &str) -> String {
    let mut head = BTreeMap::new();
    let mut calls = Vec::new();
    let mut failed = Vec::new();
    let mut loops: BTreeMap<&str, Loop> = BTreeMap::new();
    let mut unrolled = 0;
    for line in text.lines() {
        let line = line.trim();
        if let Some((pass, place)) = line
            .strip_prefix("Unwinding loop ")
            .and_then(|rest| rest.split_once(" iteration "))
            .and_then(|(_, rest)| rest.split_once(" file "))
        {
            let pass: u64 = pass.trim().parse().unwrap_or(0);
            unrolled += 1;
            let entry = loops.entry(place).or_default();
            if pass > 1 {
                entry.inside += unrolled - entry.last - 1;
            }
            entry.passes += 1;
            entry.most = entry.most.max(pass);
            entry.last = unrolled;
            continue;
        }
        for (key, prefix) in [
            ("harness", "Checking harness "),
            ("verdict", "VERIFICATION:- "),
            ("time", "Verification Time: "),
            ("symex", "Runtime Symex: "),
            ("steps", "size of program expression: "),
            ("covers", "** "),
        ] {
            if let Some(value) = line.strip_prefix(prefix)
                && (key != "covers" || value.contains("cover properties"))
            {
                head.insert(key, value.trim_end_matches("..."));
            }
        }
        if let Some(call) = line.strip_prefix("Runtime Solver: ") {
            calls.push(call);
        }
        if let Some(check) = line.strip_prefix("Failed Checks: ") {
            failed.push(check);
        }
    }
    let get = |key| head.get(key).copied().unwrap_or("-");
    let mut out = format!(
        "{}: {}, {}\n  symex {}, {}; solver calls: {}\n",
        get("harness"),
        head.get("verdict").unwrap_or(&"no verdict (stopped?)"),
        get("time"),
        get("symex"),
        get("steps"),
        if calls.is_empty() {
            "none".to_owned()
        } else {
            calls.join(" ")
        },
    );
    if let Some(covers) = head.get("covers") {
        let _ = writeln!(out, "  {covers}");
    }
    for check in failed {
        let _ = writeln!(out, "  FAILED {check}");
    }
    let mut loops: Vec<_> = loops.into_iter().collect();
    loops.sort_by_key(|(_, l)| std::cmp::Reverse((l.inside, l.passes)));
    let _ = writeln!(
        out,
        "  {unrolled} passes unrolled; inside / passes / most in a call:"
    );
    for (place, l) in loops.iter().take(LOOPS) {
        let place = place.trim_end_matches(" thread 0");
        let place = place.rsplit_once("/library/").map_or(place, |(_, std)| std);
        let place: String = place.chars().take(PLACE).collect();
        let _ = writeln!(out, "  {:7} {:7} {:4}  {place}", l.inside, l.passes, l.most);
    }
    out
}

#[cfg(test)]
mod tests {
    use {
        super::{log, times},
        crate::records::{RESULTS_HEADER, Table},
    };

    fn row(name: &str, seconds: &str, peak: &str) -> Vec<String> {
        [name, "s", "pass", seconds, "kissat", "p", peak]
            .map(str::to_owned)
            .to_vec()
    }

    #[test]
    fn times_adds_up_the_harnesses_a_name_matches() {
        let mut table = Table::empty(RESULTS_HEADER);
        for r in [
            row("a::x_one", "30", "100"),
            row("a::y", "60", "200"),
            row("fault/x", "9", "1"),
        ] {
            table.replace(&r[0].clone(), vec![r]);
        }
        let out = times(&table, &["x_".to_owned()]);
        let lines: Vec<&str> = out.lines().skip(1).collect();
        assert!(
            lines[0].contains(" 33.3%") && lines[0].ends_with("x_ (x_one 30)"),
            "{out}"
        );
        assert!(
            lines[1].contains("100.0%") && lines[1].ends_with("all (y 60)"),
            "{out}"
        );
        assert_eq!(lines.len(), 2);
        assert!(times(&table, &[]).contains("  a (y 60)"));
    }

    #[test]
    fn log_ranks_a_loop_by_what_is_inside_it() {
        let pass = |f: &str, i: u32| {
            format!("Unwinding loop _R{f}.0 iteration {i} file {f} line 1 thread 0\n")
        };
        let mut text = "Checking harness a::h...\n".to_owned();
        for outer in 1..=3 {
            text += &pass("outer.rs", outer);
            for inner in 1..=4 {
                text += &pass("inner.rs", inner);
            }
        }
        text += "Runtime Solver: 2s\nFailed Checks: \"no\"\nVERIFICATION:- FAILED\nVerification Time: 3s\n";
        let out = log(&text);
        assert!(out.starts_with("a::h: FAILED, 3s\n"), "{out}");
        assert!(
            out.contains("solver calls: 2s") && out.contains("FAILED \"no\""),
            "{out}"
        );
        // Two gaps of the outer loop's passes, four inner passes in each.
        assert!(
            out.contains("      8       3    3  outer.rs line 1\n        0      12    4  inner.rs"),
            "{out}"
        );
    }

    #[test]
    fn log_of_a_stopped_run_has_no_verdict() {
        assert!(log("Checking harness a::h...\n").contains("no verdict"));
    }
}
