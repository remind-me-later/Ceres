//! The glue's claims on sampled states, before Kani proves them on every one:
//! states real frames reach, at each of a dot's three points, with a few of the
//! fields `wy_follows` reads changed at random. Those a claim still starts from
//! must leave it holding. Kani starts from every state a claim's `_from` takes,
//! which a real frame's need not show too weak; this shows most such in
//! seconds. It is no proof: a rare state may be missed.
//!
//! Run without `--release`, whose arithmetic wraps where Kani's fails.

use {
    super::{
        super::{State, objects::relation::CeresSide, wy::WyMatch},
        Any,
        dma::seen_dma,
        hblank::{LINE_H, hblank_agrees, hblank_from},
        lcd::{first_agrees, first_from, lcd_off_agrees, lcd_off_from, lcd_on_agrees, lcd_on_from},
        line_clock, machine_agrees, machine_from, mode3_of,
        scan::{
            scan_machine_agrees, scan_machine_from, scan_rest_agrees, scan_rest_from,
            scan_start_agrees, scan_start_from,
        },
        unit_rest_agrees, unit_rest_from, unit_start_agrees, unit_start_from,
        vblank::{vblank_agrees, vblank_from},
        wy::{Began, Place, next_begins, wy_follows},
    },
    crate::{
        Model,
        interrupts::Interrupts,
        ppu::{Ppu, vram::Vram},
    },
    std::{
        collections::BTreeMap,
        panic::{AssertUnwindSafe, catch_unwind},
        string::String,
    },
};

/// The walks through a frame, and the dots each one samples.
const WALKS: u32 = 60;
const DOTS: u32 = 90;
/// The changed states tried at each point of a dot.
const CHANGED: u32 = 60;

/// A sequence of random words (xorshift).
pub(in crate::ppu::display) struct Random(pub u32);

impl Random {
    pub(in crate::ppu::display) const fn next(&mut self) -> u32 {
        self.0 ^= self.0 << 13;
        self.0 ^= self.0 >> 17;
        self.0 ^= self.0 << 5;
        self.0
    }

    pub(in crate::ppu::display) const fn below(&mut self, n: u32) -> u32 {
        (self.next() >> 8) % n
    }

    pub(in crate::ppu::display) const fn byte(&mut self) -> u8 {
        self.next().to_le_bytes()[1]
    }

    pub(in crate::ppu::display) const fn bit(&mut self) -> bool {
        self.next() & 0x100 != 0
    }
}

/// The search's model of the PPU's scan, and its half dot, as the scan's claims
/// take them.
fn scan_of(ppu: &Ppu, mid_dot: bool) -> (CeresSide, i32) {
    let objs = &mode3_of(ppu).run.objs;
    let mut found: Vec<u8> = objs.entries[..objs.count.min(10)]
        .iter()
        .map(|e| e.index)
        .collect();
    found.sort_unstable();
    let mut first = [None; 10];
    for (slot, index) in first.iter_mut().zip(&found) {
        *slot = Some(*index);
    }
    let h = ppu.d.timing.position().half_dot + 1 - i32::from(mid_dot);
    (
        CeresSide {
            latches: ppu.d.oam_latches,
            read: ppu.pace.scan_index,
            first,
            found: objs.count,
        },
        if h > 456 { h - 912 } else { h },
    )
}

/// One of the fields the WY match's predicate reads, changed.
fn change(ppu: &mut Ppu, r: &mut Random) {
    match r.below(12) {
        0 => ppu.d.wy_match.triggered = !ppu.d.wy_match.triggered,
        1 => ppu.d.wy_match.scheduled = !ppu.d.wy_match.scheduled,
        2 => ppu.d.wy_match.phase = r.byte() & 7,
        3 => ppu.d.wy_match.line0_countdown = r.byte() & 7,
        4 => ppu.d.ly_for_comparison = r.below(4).cast_signed() - 1,
        5 => ppu.pace.wait = ppu.pace.wait.wrapping_add(r.below(5).cast_signed() - 2),
        6 => ppu.pace.wait = [i32::MIN, i32::MAX, 0, 1][r.below(4) as usize],
        7 => {
            ppu.wy = ppu
                .d
                .current_line
                .wrapping_add(r.byte() % 3)
                .wrapping_sub(1);
        }
        8 => ppu.lcdc ^= 0x20,
        9 => ppu.d.wy_match.line0_countdown = r.byte(),
        // All of the match's at once: some states take several fields' change.
        _ => {
            ppu.d.wy_match = WyMatch {
                triggered: r.bit(),
                scheduled: r.bit(),
                phase: r.byte() & 7,
                line0_countdown: r.byte() & r.byte() & 7,
            };
        }
    }
}

/// How many states each claim was run on.
#[derive(Default)]
struct Tally(BTreeMap<&'static str, u32>);

impl Tally {
    /// Runs the claim `name` from `ppu`, which it starts from.
    fn hold(&mut self, name: &'static str, ppu: &Ppu, claim: impl FnOnce(Ppu) -> bool) {
        *self.0.entry(name).or_default() += 1;
        let held = catch_unwind(AssertUnwindSafe(|| claim(ppu.clone())));
        assert!(
            matches!(held, Ok(true)),
            "{name} {}: {}",
            if held.is_ok() {
                "does not hold"
            } else {
                "panics"
            },
            state(ppu)
        );
    }
}

/// The fields a failure is read from.
fn state(ppu: &Ppu) -> String {
    let m = &ppu.d.wy_match;
    std::format!(
        "line {}, state {} in {}, half dot {} (second unit: {}), WY {}, LCDC {:02X}, matched {}, \
         scheduled {}, phase {}, countdown {}, compared {}, follows {:?}",
        ppu.d.current_line,
        ppu.pace.state as u8,
        ppu.pace.wait,
        ppu.d.timing.position().half_dot,
        ppu.d.half_dot,
        ppu.wy,
        ppu.lcdc,
        m.triggered,
        m.scheduled,
        m.phase,
        m.line0_countdown,
        ppu.d.ly_for_comparison,
        [false, true]
            .map(|matched| { [0, 2, 4, 6, 8].map(|run| wy_follows(ppu, Began { matched, run })) }),
    )
}

/// Every claim that starts from `ppu`, at a dot's start.
fn at_start(ppu: &Ppu, vram: &Vram, k: Any, t: &mut Tally) {
    for place in [
        Place::Scan,
        Place::Mode3,
        Place::HBlank,
        Place::VBlank,
        Place::First,
    ] {
        t.hold("next_begins", ppu, |p| {
            let clock = line_clock(&p);
            let h = if clock == LINE_H - 8 { -7 } else { clock + 1 };
            next_begins(&p, h, place, k.began.matched)
        });
    }
    let ints = Interrupts::default;
    let dma = seen_dma(ppu);
    if lcd_off_from(ppu) {
        t.hold("lcd_off", ppu, |p| lcd_off_agrees(p, ints(), k).0);
    }
    if lcd_on_from(ppu) {
        t.hold("lcd_on", ppu, |p| lcd_on_agrees(p, vram, ints(), k).0);
    }
    if first_from(ppu) {
        t.hold("first", ppu, |p| first_agrees(p, vram, ints(), k).0);
    }
    if hblank_from(ppu) {
        t.hold("hblank", ppu, |p| hblank_agrees(p, vram, ints(), k, dma).0);
    }
    if vblank_from(ppu) {
        t.hold("vblank", ppu, |p| vblank_agrees(p, vram, ints(), k, dma).0);
    }
    if unit_start_from(ppu) {
        t.hold("unit_start", ppu, |p| {
            unit_start_agrees(p, ints(), k, dma).0
        });
    }
    let (c, h) = scan_of(ppu, false);
    if matches!(ppu.pace.state, State::OamScanObject) && scan_start_from(ppu, &c, h) {
        t.hold("scan_start", ppu, |p| {
            scan_start_agrees(p, &c, h, ints(), k, dma, &[0; 40]).0
        });
    }
}

/// Between the dot's first unit and the state machine's step.
fn at_machine(ppu: &Ppu, vram: &Vram, k: Any, t: &mut Tally) {
    let ints = Interrupts::default;
    let dma = seen_dma(ppu);
    if machine_from(ppu) {
        t.hold("machine", ppu, |p| {
            machine_agrees(p, vram, ints(), k, dma).0
        });
    }
    let (c, h) = scan_of(ppu, true);
    if matches!(ppu.pace.state, State::OamScanObject) && scan_machine_from(ppu, &c, h) {
        t.hold("scan_machine", ppu, |p| {
            scan_machine_agrees(p, vram, c, h, ints(), k, dma, [0; 40]).0
        });
    }
}

/// After the state machine's step.
fn at_rest(ppu: &Ppu, k: Any, t: &mut Tally) {
    let ints = Interrupts::default;
    let dma = seen_dma(ppu);
    if unit_rest_from(ppu) {
        t.hold("unit_rest", ppu, |p| unit_rest_agrees(p, ints(), k, dma).0);
    }
    let (c, h) = scan_of(ppu, true);
    if matches!(ppu.pace.state, State::OamScanObject) && scan_rest_from(ppu, &c, h + 2) {
        t.hold("scan_rest", ppu, |p| {
            scan_rest_agrees(p, &c, h + 2, ints(), k, dma, &[0; 40]).0
        });
    }
}

/// A PPU turned on with registers at random, WY often on a line soon reached.
fn turned_on(r: &mut Random) -> Ppu {
    let mut ints = Interrupts::default();
    let mut ppu = Ppu::new(Model::DmgB);
    ppu.write_lcdc(0, &mut ints);
    let wy = r.byte();
    ppu.write_wy([0, wy % 8, 140 + wy % 16, wy][r.below(4) as usize]);
    ppu.write_wx(r.byte() % 166);
    ppu.write_lcdc(r.byte() | 0x80, &mut ints);
    ppu
}

/// Runs `dots` dots.
fn run(ppu: &mut Ppu, vram: &Vram, ints: &mut Interrupts, dots: u32) {
    for _ in 0..2 * dots {
        ppu.run_display(vram, ints);
    }
}

/// Any byte, and an M-cycle's begin the PPU's WY grid allows.
fn any_of(ppu: &Ppu, r: &mut Random) -> Any {
    let run = ppu.d.wy_match.phase.wrapping_sub(2) & 7;
    Any {
        byte: r.byte(),
        began: Began {
            matched: r.bit(),
            run: if run == 0 && r.bit() { 8 } else { run },
        },
    }
}

/// Runs `claims` on `ppu`, and on it with up to four of its fields changed,
/// where the match still follows the line: a claim that keeps `wy_follows` asks
/// nothing of the others.
fn changed(ppu: &mut Ppu, r: &mut Random, mut claims: impl FnMut(&Ppu, Any)) {
    let k = any_of(ppu, r);
    claims(ppu, k);
    let kept = (
        ppu.pace,
        ppu.d.wy_match.clone(),
        ppu.d.ly_for_comparison,
        ppu.wy,
        ppu.lcdc,
    );
    for _ in 0..CHANGED {
        for _ in 0..=r.below(4) {
            change(ppu, r);
        }
        let k = any_of(ppu, r);
        // A panic is the claims' to meet, if one starts from here.
        if !matches!(
            catch_unwind(AssertUnwindSafe(|| wy_follows(ppu, k.began))),
            Ok(false)
        ) {
            claims(ppu, k);
        }
        ppu.pace = kept.0;
        ppu.d.wy_match = kept.1.clone();
        ppu.d.ly_for_comparison = kept.2;
        ppu.wy = kept.3;
        ppu.lcdc = kept.4;
    }
}

#[test]
fn the_claims_hold_on_sampled_states() {
    let vram = Vram::default();
    let mut r = Random(0x5EED_1234);
    let mut tally = Tally::default();
    let mut ints = Interrupts::default();
    for walk in 0..WALKS {
        let mut ppu = turned_on(&mut r);
        // Each dot from where the match is decided, the LCD's turning on and the
        // frame's start; or dots apart, from anywhere in the frame.
        let (to, apart) = match walk % 4 {
            0 => (0, 1),
            1 => (456 * 154 - 20 + r.below(10), 1),
            _ => (r.below(456 * 160), 40),
        };
        run(&mut ppu, &vram, &mut ints, to);
        for _ in 0..DOTS {
            changed(&mut ppu, &mut r, |p, k| at_start(p, &vram, k, &mut tally));
            if r.below(20) == 0 {
                let mut off = ppu.clone();
                off.write_lcdc(ppu.lcdc & 0x7F, &mut ints);
                let k = any_of(&off, &mut r);
                at_start(&off, &vram, k, &mut tally);
            }
            // The dot, taken apart at the state machine's step.
            if ppu.unit_start(&mut ints) {
                changed(&mut ppu, &mut r, |p, k| at_machine(p, &vram, k, &mut tally));
                ppu.step_state_machine(&vram, &mut ints);
            }
            changed(&mut ppu, &mut r, |p, k| at_rest(p, k, &mut tally));
            ppu.unit_end();
            ppu.run_display(&vram, &mut ints);
            run(&mut ppu, &vram, &mut ints, r.below(apart));
        }
    }
    for claim in [
        "lcd_off",
        "lcd_on",
        "first",
        "hblank",
        "vblank",
        "unit_start",
        "machine",
        "unit_rest",
        "scan_start",
        "scan_machine",
        "scan_rest",
    ] {
        assert!(tally.0.contains_key(claim), "no state {claim} starts from");
    }
}
