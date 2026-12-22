//! The verdicts and the covers, as `results.tsv` and `covers.tsv` keep them:
//! tab-separated rows under a header of comments, sorted as bytes.
//!
//! `results.tsv`: the harness (or the planted fault, `fault/NAME`), the hash
//! of the sources it ran on, the verdict, the seconds, the solver, the
//! hash of the harness's program (a fault's: its harness's, `+` and its
//! patch's, `-` before it had one) and the most memory the
//! harness took, in MiB (`-`, or no field, where it was not measured). `covers.tsv`: the
//! harness, the hash of its program, a cover's function and description,
//! and its status in the harness.

use {
    anyhow::{Context, Result},
    std::{
        collections::{BTreeMap, BTreeSet},
        path::{Path, PathBuf},
    },
};

pub const RESULTS_HEADER: &str = "\
# Kani's verdicts, written by verify/kani/kani.sh: the harness (or the planted
# fault), the hash of the sources it ran on, the verdict, the seconds,
# the solver, the hash of the harness's program (a fault's: and of its
# patch) and the most memory it took, in MiB (see kani.sh).
";

pub const COVERS_HEADER: &str = "\
# Kani's covers, written by verify/kani/kani.sh: the harness, the hash of its
# program (as results.tsv has it), the cover's function and description, and
# its status in the harness (see kani.sh).
";

/// A file of rows keyed by their first field.
pub struct Table {
    path: PathBuf,
    header: &'static str,
    rows: Vec<Vec<String>>,
}

impl Table {
    /// The table at `path`, empty if there is none.
    pub fn load(path: &Path, header: &'static str) -> Result<Self> {
        let rows = match std::fs::read_to_string(path) {
            Ok(text) => parse(&text),
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => Vec::new(),
            Err(e) => return Err(e).with_context(|| format!("reading {}", path.display())),
        };
        Ok(Self {
            path: path.to_owned(),
            header,
            rows,
        })
    }

    /// An empty table, for the tests.
    #[cfg(test)]
    pub const fn empty(header: &'static str) -> Self {
        Self {
            path: PathBuf::new(),
            header,
            rows: Vec::new(),
        }
    }

    /// The rows of `name`.
    pub fn rows_of<'a>(&'a self, name: &'a str) -> impl Iterator<Item = &'a [String]> {
        self.rows
            .iter()
            .filter(move |row| row[0] == name)
            .map(Vec::as_slice)
    }

    /// The first row of `name`, if any.
    pub fn row_of(&self, name: &str) -> Option<&[String]> {
        self.rows
            .iter()
            .find(|row| row[0] == name)
            .map(Vec::as_slice)
    }

    /// The rows, but comments.
    pub fn rows(&self) -> impl Iterator<Item = &[String]> {
        self.rows.iter().map(Vec::as_slice)
    }

    /// `name`'s rows replaced by `rows` (each starting with `name`).
    pub fn replace(&mut self, name: &str, rows: Vec<Vec<String>>) {
        self.rows.retain(|row| row[0] != name);
        self.rows.extend(rows);
    }

    /// Keeps the rows of `names` alone; how many it dropped.
    pub fn retain(&mut self, names: &BTreeSet<String>) -> usize {
        let before = self.rows.len();
        self.rows.retain(|row| names.contains(&row[0]));
        before - self.rows.len()
    }

    /// The table's text: the header, then the rows as lines sorted as
    /// bytes (`LC_ALL=C sort`).
    pub fn text(&self) -> String {
        let mut lines: Vec<String> = self.rows.iter().map(|row| row.join("\t")).collect();
        lines.sort_unstable();
        let mut text = String::from(self.header);
        for line in lines {
            text.push_str(&line);
            text.push('\n');
        }
        text
    }

    /// Writes the table back, through a file beside it.
    pub fn save(&self) -> Result<()> {
        let new = self.path.with_extension("tsv.new");
        std::fs::write(&new, self.text()).with_context(|| format!("writing {}", new.display()))?;
        std::fs::rename(&new, &self.path)
            .with_context(|| format!("writing {}", self.path.display()))
    }
}

/// The rows of a table's text, but comments.
fn parse(text: &str) -> Vec<Vec<String>> {
    text.lines()
        .filter(|line| !line.starts_with('#'))
        .map(|line| line.split('\t').map(str::to_owned).collect())
        .collect()
}

/// A row's field, empty if it has none there.
pub fn field(row: &[String], i: usize) -> &str {
    row.get(i).map_or("", String::as_str)
}

/// The fields of `results.tsv`.
pub const SOURCES: usize = 1;
pub const VERDICT: usize = 2;
pub const SECONDS: usize = 3;
pub const SOLVER: usize = 4;
pub const PROGRAM: usize = 5;
pub const PEAK: usize = 6;

/// A verdict to record: what Kani said of a harness, and what it took.
pub struct Recorded<'a> {
    pub sources: &'a str,
    pub verdict: &'a str,
    pub seconds: &'a str,
    pub solver: &'a str,
    pub program: &'a str,
    /// The most memory it took, in MiB (empty: not measured).
    pub peak: &'a str,
}

/// The most memory a harness took, as its row has it, in MiB.
pub fn peak_of(row: &[String]) -> Option<u64> {
    field(row, PEAK).parse().ok()
}

/// The peak to record of a run that took `new` MiB, where `old` was
/// recorded: a run that passed is measured whole, one that failed or was
/// stopped may have ended early, and keeps the larger. A harness's
/// recorded peak is what the batch schedules it by (`budget::estimate`):
/// glue harnesses that failed in a second once recorded a tenth of their
/// size, and eight then started at once were killed for their memory.
pub fn peak_to_record(old: Option<u64>, new: u64, passed: bool) -> u64 {
    match old {
        Some(old) if !passed => old.max(new),
        _ => new,
    }
}

/// Records a verdict: replaces the name's row.
pub fn record(results: &mut Table, name: &str, v: &Recorded) {
    let dash = |s: &'_ str| {
        if s.is_empty() {
            "-".to_owned()
        } else {
            s.to_owned()
        }
    };
    let row = vec![
        name.to_owned(),
        v.sources.to_owned(),
        v.verdict.to_owned(),
        v.seconds.to_owned(),
        v.solver.to_owned(),
        dash(v.program),
        dash(v.peak),
    ];
    results.replace(name, vec![row]);
}

/// Records the covers of harness `name` with program `program`: replaces
/// its rows. Each cover is its function, description and status.
pub fn record_covers(covers: &mut Table, name: &str, program: &str, found: &[[String; 3]]) {
    let rows = found
        .iter()
        .map(|[function, description, status]| {
            vec![
                name.to_owned(),
                program.to_owned(),
                function.clone(),
                description.clone(),
                status.clone(),
            ]
        })
        .collect();
    covers.replace(name, rows);
}

/// Where a harness is on the sources of `hash`.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum State {
    /// Passed on these sources.
    Verified,
    /// Run on others, or failed.
    Stale,
    /// Never run.
    New,
}

impl State {
    pub const fn word(self) -> &'static str {
        match self {
            Self::Verified => "verified",
            Self::Stale => "stale",
            Self::New => "new",
        }
    }
}

/// The state of harness `name` on the sources of `hash`.
pub fn state(results: &Table, name: &str, hash: &str) -> State {
    match results.row_of(name) {
        None => State::New,
        Some(row) if field(row, SOURCES) == hash && field(row, VERDICT) == "pass" => {
            State::Verified
        }
        Some(_) => State::Stale,
    }
}

/// The covers that the harnesses run on the sources of `hash` have and none
/// of them satisfies (each harness with its covers for the program it ran),
/// as "function: description"; and each harness with covers recorded, but
/// none for that program, as "NAME: covers not recorded". Sorted as bytes.
pub fn uncovered(results: &Table, covers: &Table, hash: &str) -> Vec<String> {
    let mut program = BTreeMap::new();
    for row in results.rows() {
        if field(row, SOURCES) == hash {
            program.insert(row[0].as_str(), field(row, PROGRAM));
        }
    }
    let (mut with_covers, mut recorded) = (BTreeSet::new(), BTreeSet::new());
    let (mut has, mut satisfied) = (BTreeSet::new(), BTreeSet::new());
    for row in covers.rows() {
        let name = row[0].as_str();
        let Some(&ran) = program.get(name) else {
            continue;
        };
        with_covers.insert(name);
        if field(row, 1) != ran {
            continue;
        }
        recorded.insert(name);
        let key = format!("{}: {}", field(row, 2), field(row, 3));
        if field(row, 4) == "SATISFIED" {
            satisfied.insert(key.clone());
        }
        has.insert(key);
    }
    let mut out: Vec<String> = has.difference(&satisfied).cloned().collect();
    out.extend(
        with_covers
            .difference(&recorded)
            .map(|name| format!("{name}: covers not recorded")),
    );
    out.sort_unstable();
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_run_that_did_not_pass_lowers_no_peak() {
        assert_eq!(peak_to_record(Some(3000), 400, false), 3000);
        assert_eq!(peak_to_record(Some(3000), 5000, false), 5000);
        assert_eq!(peak_to_record(Some(3000), 2700, true), 2700);
        assert_eq!(peak_to_record(None, 400, false), 400);
    }

    fn table(header: &'static str, text: &str) -> Table {
        let mut t = Table::empty(header);
        t.rows = parse(text);
        t
    }

    fn verdict<'a>(
        verdict: &'a str,
        seconds: &'a str,
        program: &'a str,
        peak: &'a str,
    ) -> Recorded<'a> {
        Recorded {
            sources: "h",
            verdict,
            seconds,
            solver: "s",
            program,
            peak,
        }
    }

    #[test]
    fn a_table_writes_its_rows_sorted_under_its_header() {
        let mut t = table(RESULTS_HEADER, "# old header\nb\th\tpass\t3\ts\tp\n");
        record(&mut t, "a", &verdict("fail", "1", "", ""));
        record(&mut t, "a_b", &verdict("pass", "2", "q", "812"));
        assert_eq!(
            t.text(),
            format!(
                "{RESULTS_HEADER}a\th\tfail\t1\ts\t-\t-\na_b\th\tpass\t2\ts\tq\t812\nb\th\tpass\t3\ts\tp\n"
            )
        );
        record(&mut t, "a", &verdict("pass", "1", "r", ""));
        assert_eq!(t.rows_of("a").count(), 1);
        assert_eq!(field(t.row_of("a").unwrap(), PROGRAM), "r");
    }

    #[test]
    fn a_peak_is_read_where_it_was_measured() {
        let t = table(
            RESULTS_HEADER,
            "a\th\tpass\t1\ts\tp\t812\nb\th\tpass\t1\ts\tp\t-\nc\th\tpass\t1\ts\tp\n",
        );
        assert_eq!(peak_of(t.row_of("a").unwrap()), Some(812));
        assert_eq!(peak_of(t.row_of("b").unwrap()), None);
        assert_eq!(peak_of(t.row_of("c").unwrap()), None);
    }

    #[test]
    fn a_row_round_trips_with_its_empty_fields() {
        let t = table(RESULTS_HEADER, "a\t\tpass\t\ts\t\n");
        assert_eq!(t.text(), format!("{RESULTS_HEADER}a\t\tpass\t\ts\t\n"));
    }

    #[test]
    fn states() {
        let t = table(
            RESULTS_HEADER,
            "a\th\tpass\t1\ts\tp\nb\th\tfail\t1\ts\tp\nc\tg\tpass\t1\ts\tp\n",
        );
        assert_eq!(state(&t, "a", "h"), State::Verified);
        assert_eq!(state(&t, "b", "h"), State::Stale);
        assert_eq!(state(&t, "c", "h"), State::Stale);
        assert_eq!(state(&t, "d", "h"), State::New);
    }

    #[test]
    fn uncovered_covers() {
        let results = table(
            RESULTS_HEADER,
            "a\th\tpass\t1\ts\tp\nb\th\tpass\t1\ts\tq\nc\tg\tpass\t1\ts\tr\nd\th\tpass\t1\ts\tz\n",
        );
        let covers = table(
            COVERS_HEADER,
            "a\tp\tf\tx\tSATISFIED\nb\tq\tf\tx\tUNSATISFIABLE\nb\tq\tf\ty\tUNSATISFIABLE\n\
             c\tr\tf\tw\tUNSATISFIABLE\nd\told\tf\tv\tSATISFIED\n",
        );
        // f: x is satisfied by a; f: y by none; c ran on other sources; d's
        // covers are of another program.
        assert_eq!(
            uncovered(&results, &covers, "h"),
            ["d: covers not recorded", "f: y"]
        );
    }

    #[test]
    fn retain_drops_the_rows_of_other_names() {
        let mut t = table(
            RESULTS_HEADER,
            "a\th\tpass\t1\ts\tp\nfault/x\th\tcaught\t0\ts\t-\nz\th\tpass\t1\ts\tp\n",
        );
        let names = ["a".to_owned(), "fault/x".to_owned()].into_iter().collect();
        assert_eq!(t.retain(&names), 1);
        assert!(t.row_of("z").is_none());
    }
}
