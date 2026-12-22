//! What the machine can give a run: the memory cap the harnesses share and
//! how many run at a time, from the memory available as the run starts.
//!
//! The cap is the memory Linux says it can give without swapping
//! (`MemAvailable`) less a reserve for the rest of the machine (the
//! desktop, an editor, Claude Code), which grows beside the run: a fifth of
//! the memory, at least 2 GiB. A cap of 12 GiB of 15, four harnesses
//! filling it, once had the whole session reaped for low memory; two at a
//! time under it left 8 to 11 GB free throughout.
//!
//! A harness starts only if what it is likely to take fits the cap beside
//! those running (`estimate`): the most it took when last measured, with a
//! margin, or the most a harness of its kind has taken, 4.5 GiB for the
//! others (mode 3's glue harnesses beside an OAM DMA took 8.5 GB two at a
//! time; HBlank's, three at a time, were killed under an 8.6 GB cap), 7
//! GiB for the CPU's against the netlist's core (`SOLO`; taken for 3.5,
//! unmeasured, three at a time filled an 11 GiB cap and were killed). Two of the glue's
//! harnesses, unmeasured, were once started together under a 9.1 GiB cap
//! and killed, and the kill stopped every harness still queued. The most at
//! a time is half the cores, at least one, so that the rest of the machine
//! keeps the other half: each harness takes a core (CBMC, then its solver).
//! `KANI_MEMORY`, `KANI_JOBS` and `KANI_SOLO_JOBS` override each.

use anyhow::{Context, Result};

const GIB: u64 = 1 << 30;
/// The least left to the rest of the machine.
const RESERVE: u64 = 2 * GIB;
/// The most a harness has taken, but the CPU's against the netlist's core.
pub const HARNESS: u64 = 9 * GIB / 2;
/// The most one of the CPU's harnesses against the netlist's core has taken.
pub const SOLO_HARNESS: u64 = 7 * GIB;

/// What a run may take.
#[derive(Debug, PartialEq, Eq)]
pub struct Budget {
    /// The memory the machine has, and what it can give now.
    pub total: u64,
    pub available: u64,
    /// The cap the harnesses share.
    pub cap: u64,
    /// The harnesses at a time, the others' and the CPU's.
    pub jobs: usize,
    pub solo_jobs: usize,
}

/// A field of `/proc/meminfo`, in bytes.
fn field(meminfo: &str, name: &str) -> Option<u64> {
    let line = meminfo.lines().find(|l| l.starts_with(name))?;
    let rest = line.strip_prefix(name)?.strip_prefix(':')?;
    let kib: u64 = rest.trim().strip_suffix("kB")?.trim().parse().ok()?;
    kib.checked_mul(1024)
}

/// The budget from `/proc/meminfo`'s text and the cores the runs may take.
pub fn from_meminfo(meminfo: &str, cores: usize) -> Option<Budget> {
    let total = field(meminfo, "MemTotal")?;
    let available = field(meminfo, "MemAvailable")?;
    let reserve = RESERVE.max(total / 5);
    let cap = available.saturating_sub(reserve);
    let half = (cores / 2).max(1);
    Some(Budget {
        total,
        available,
        cap,
        jobs: half,
        solo_jobs: half,
    })
}

/// This machine's budget, with the cores it has (or `KANI_CORES`'s count).
pub fn machine(cores: Option<usize>) -> Result<Budget> {
    let meminfo = std::fs::read_to_string("/proc/meminfo")
        .context("reading /proc/meminfo (set KANI_MEMORY, KANI_JOBS and KANI_SOLO_JOBS)")?;
    let cores =
        cores.unwrap_or_else(|| std::thread::available_parallelism().map_or(1, usize::from));
    from_meminfo(&meminfo, cores).context("no MemTotal or MemAvailable in /proc/meminfo")
}

/// What a harness is likely to take, in MiB: the most it took when last
/// measured (`peak`), with a margin for a program that grew since and for
/// what the samples, twice a second, miss; unmeasured, the most a harness
/// of its kind has taken.
pub fn estimate(peak: Option<u64>, solo: bool) -> u64 {
    peak.map_or_else(
        || if solo { SOLO_HARNESS } else { HARNESS } / MIB,
        |mib| mib + mib / 4 + 256,
    )
}

const MIB: u64 = 1 << 20;

/// A cap as systemd's `MemoryMax` takes it (bytes, or with K, M, G or T),
/// in MiB; none for another form (`none`, a percentage).
pub fn mib_of(max: &str) -> Option<u64> {
    let (digits, unit) = match max.char_indices().find(|&(_, c)| !c.is_ascii_digit()) {
        Some((at, _)) => max.split_at(at),
        None => (max, ""),
    };
    let n: u64 = digits.parse().ok()?;
    let shift = match unit {
        "" => 0,
        "K" => 10,
        "M" => 20,
        "G" => 30,
        "T" => 40,
        _ => return None,
    };
    n.checked_mul(1 << shift).map(|bytes| bytes / MIB)
}

/// The cap as systemd's `MemoryMax` takes it, in MiB.
pub fn max(bytes: u64) -> String {
    format!("{}M", bytes / (1 << 20))
}

/// Bytes in GiB, for the run's report.
#[expect(clippy::cast_precision_loss, reason = "a report, to a tenth of a GiB")]
pub fn gib(bytes: u64) -> String {
    format!("{:.1} GiB", bytes as f64 / GIB as f64)
}

/// How many cores `KANI_CORES` (taskset's list: `0-3,8`) names.
pub fn count_cores(list: &str) -> Option<usize> {
    cpu_list(list).map(|cpus| cpus.len())
}

/// The CPUs a list names, as taskset and `/proc`'s `Cpus_allowed_list`
/// write them (`0-3,8`), in its order.
pub fn cpu_list(list: &str) -> Option<Vec<u32>> {
    let mut cpus = Vec::new();
    for part in list.split(',') {
        if let Some((a, b)) = part.split_once('-') {
            let (a, b): (u32, u32) = (a.trim().parse().ok()?, b.trim().parse().ok()?);
            if b < a {
                return None;
            }
            cpus.extend(a..=b);
        } else {
            cpus.push(part.trim().parse().ok()?);
        }
    }
    Some(cpus)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn meminfo(total_gib: u64, available_gib: u64) -> String {
        format!(
            "MemTotal:       {} kB\nMemFree:          100 kB\nMemAvailable:   {} kB\n",
            total_gib * (1 << 20),
            available_gib * (1 << 20)
        )
    }

    #[test]
    fn a_15_gib_machine_with_12_free() {
        let b = from_meminfo(&meminfo(15, 12), 16).unwrap();
        // A reserve of a fifth, 3 GiB; half the cores.
        assert_eq!(b.cap, 9 * GIB);
        assert_eq!((b.jobs, b.solo_jobs), (8, 8));
    }

    #[test]
    fn a_busy_machine_keeps_its_reserve() {
        let b = from_meminfo(&meminfo(8, 3), 8).unwrap();
        assert_eq!(b.cap, GIB);
    }

    #[test]
    fn one_core_runs_one() {
        let b = from_meminfo(&meminfo(128, 120), 1).unwrap();
        assert_eq!((b.jobs, b.solo_jobs), (1, 1));
    }

    #[test]
    fn cores_lists() {
        assert_eq!(count_cores("0-3,8"), Some(5));
        assert_eq!(count_cores("2"), Some(1));
        assert_eq!(count_cores("x"), None);
        assert_eq!(count_cores("3-1"), None);
        assert_eq!(cpu_list("0-2,8"), Some(vec![0, 1, 2, 8]));
    }

    #[test]
    fn caps_in_mib() {
        assert_eq!(max(12 * GIB), "12288M");
        assert_eq!(mib_of("9442M"), Some(9442));
        assert_eq!(mib_of("9G"), Some(9216));
        assert_eq!(mib_of("1048576"), Some(1));
        assert_eq!(mib_of("none"), None);
        assert_eq!(mib_of("50%"), None);
    }

    #[test]
    fn estimates() {
        assert_eq!(estimate(None, false), 4608);
        assert_eq!(estimate(None, true), 7168);
        // 3 GiB measured: a quarter more, and 256 MiB.
        assert_eq!(estimate(Some(3072), false), 4096);
    }
}
