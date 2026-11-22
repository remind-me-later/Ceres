#!/bin/sh
# Compares ceres with the readable model of the chip: the CPU's memory
# accesses, M-cycle by M-cycle, from power-on.
#
#   compare-ceres.sh <ROM> [SECS]
#
# runs the ROM (a path relative to the repository) for SECS seconds after
# the chip's reset (0.1 by default) on the model (board/gameboy_tb.vhd,
# BUS_TRACE) and on ceres (its example bus_trace), writes both traces to
# build/compare/<ROM>/model.txt and ceres.txt, and prints where they first
# differ. A line is an access: the M-cycle, counted from the CPU's first
# access, R or W, the address and the byte.
#
# The boot ROM is build/fastboot.bin, which turns the LCD on and jumps to
# the cartridge right after the reset: both start from the same state,
# which is all the comparison needs, without the 150 ms of the real boot.
# (VRAM and OAM then keep what they power up with: arbitrary bytes on the
# model's board, FF in the model's OAM, zeros in ceres. A ROM that reads
# them before it writes them differs there.)
# BOOT=quick runs dmg-sim's quickboot instead, which leaves the machine as
# the real boot ROM does (for the tests of that state, such as gbmicrotest's
# poweron_* and Mooneye's boot_*). TEST=gbmicrotest (or mooneye, blargg)
# ends the run when the test reports its result, usually within a frame.
# BOOT=tiny runs build/tinyboot.bin, which leaves the machine as quickboot does
# (the same accesses, in the 513 gbmicrotest and the 1575 Gambatte ROMs
# compared) in a ninth of the time: 17.8 thousand M-cycles, not 158 thousand.
# It is not for sound tests; APU=0 leaves out the four sound channels (15 %
# faster, nothing sounds, their registers read as unconnected).
# BOOT=real runs the real DMG boot ROM (external/gb-bootroms), for the ROMs
# that need the state it leaves and do nothing after quickboot: Mealybug's
# m3_lcdc_obj_en_change, m3_obp0_change and m3_scx_low_3_bits, which draw
# after about 1.1 s of its logo.
#
# CHIP=cgb-e or cgb-c runs the CGB's chip (cgb.md) on the model and on
# ceres. Its boot ROM is build/tinyboot_cgb.bin, which leaves the machine as
# the CGB-E's boot ROM does (the same accesses afterwards, on a cartridge
# for the CGB's mode and one for the DMG's) in a hundredth of its time: 35
# thousand M-cycles, not 3.26 million. Its VRAM is zeroed by the board. It
# is not for sound tests nor for the boot ROM's state (the logo, the
# palettes of a known DMG game): BOOT=real runs the real boot ROM
# (external/gb-bootroms, cgbE.bin or cgb.bin), about ten minutes of the
# model more. Double speed has M-cycles of half the length, numbered N.5
# for the second half of the normal speed's N.
#
# PIXELS=1 also compares the pixel pipeline's timeline (model-pixels.txt and
# ceres-pixels.txt, compare-pixels.sh).
#
# CUTS=1 also compares what the blocks show each other (model-cuts.txt and
# ceres-cuts.txt, compare-cuts.sh): IF, TIMA, the OAM DMA, LY, STAT's mode,
# the OAM's and VRAM's being busy for the CPU (OAMB, VRAMB) and the
# divider's jumps, change by change.
#
# The screen is compared too: every whole frame on the LCD, as the model's
# LCD pins draw it (FRAMES) and as ceres presents it (bus_trace --frames),
# in model-frames.txt and ceres-frames.txt (a line of 160 digits per row, 0
# white to 3 black, or on the CGB of 160 colours, four hexadecimal digits
# each, the palettes' 15 bits; the first frame after the LCD is turned on is
# left out),
# compared by compare-frames.sh: the first picture that
# differs and how many differ. NOFRAMES=1 skips this. Without TEST, give SECS
# enough for the ROM to draw. Use BOOT=quick for pictures: fastboot leaves
# VRAM as the model's board powers up (arbitrary bytes), quickboot zeroes it
# and sets the palette as the real boot ROM does.
#
# A run that hangs or writes without end stops: the model after 600 s plus
# 1200 s per simulated second, ceres after 120 s, and any file passing
# 1 GiB. The script then prints "timed out:" or "too large:" and the side,
# and exits with 124 or 153.

set -eu

HDL=$(cd -- "$(dirname -- "$0")" && pwd)
ROOT=$(cd -- "$HDL/.." && pwd)
case ${CHIP:=dmg-b} in
dmg-b) revision=DMG_B ;;
cgb-c) revision=CGB_C real=cgb.bin ;;
cgb-e) revision=CGB_E real=cgbE.bin ;;
*) echo "CHIP is dmg-b, cgb-c or cgb-e" >&2; exit 2 ;;
esac
vram_zero=
if [ $revision != DMG_B ]; then
	BOOTROM=$HDL/build/tinyboot_cgb.bin
	vram_zero=true
	if [ "${BOOT:-tiny}" = real ]; then
		BOOTROM=$ROOT/external/gb-bootroms/bin/$real
		vram_zero=
	fi
else
	BOOTROM=$HDL/build/fastboot.bin
	[ "${BOOT:-fast}" = quick ] && BOOTROM=$ROOT/external/reference-implementations/dmg-sim/boot/quickboot.bin
	[ "${BOOT:-fast}" = real ] && BOOTROM=$ROOT/external/gb-bootroms/bin/dmg.bin
	# BOOT=tiny: quickboot's machine in a ninth of its time, the VRAM zeroed
	# by the board (boot/tinyboot.asm); for the model, which simulates the
	# boot slowly.
	if [ "${BOOT:-fast}" = tiny ]; then
		BOOTROM=$HDL/build/tinyboot.bin
		vram_zero=true
	fi
fi

[ $# -ge 1 ] || { echo "usage: $0 <ROM> [SECS]" >&2; exit 2; }
rom=$1
secs=${2:-0.1}
dir=$HDL/build/compare/${rom%.gb*}
mkdir -p "$dir"

make -C "$HDL" -s model build/fastboot.bin build/tinyboot.bin build/tinyboot_cgb.bin
cargo build -q --release --manifest-path "$ROOT/Cargo.toml" -p ceres-test-runner --example bus_trace

frames_model='' frames_ceres=''
if [ -z "${NOFRAMES:-}" ]; then
	frames_model=$dir/model-frames.txt
	frames_ceres=$dir/ceres-frames.txt
fi

pixels_model='' pixels_ceres=''
if [ -n "${PIXELS:-}" ]; then
	pixels_model=$dir/model-pixels.txt
	pixels_ceres=$dir/ceres-pixels.txt
fi

cuts_model='' cuts_ceres=''
if [ -n "${CUTS:-}" ]; then
	cuts_model=$dir/model-cuts.txt
	cuts_ceres=$dir/ceres-cuts.txt
fi

# Stops a side that runs too long or writes too much (1 GiB, in the 512-byte
# blocks of a POSIX shell's ulimit).
ulimit -f 2097152
stopped() {
	case $1 in
	124) echo "timed out: $2 after $3 s" ;;
	153) echo "too large: a file of $2 passed 1 GiB" ;;
	*) echo "failed: $2, exit status $1" ;;
	esac
	exit "$1"
}

limit=$(awk -v s="$secs" 'BEGIN { print int(600 + 1200 * s) }')
rc=0
(cd "$dir" && timeout "$limit" nvc --std=2008 -H 64m --work="$HDL/build/model/work" -e --jit gameboy_tb \
	-gBOOTROM="$BOOTROM" -gREVISION="$revision" ${vram_zero:+"-gVRAM_ZERO=$vram_zero"} ${APU:+"-gWITH_CHANNELS=false"} -gROM="$ROOT/$rom" -gSECS="$secs" -gBUS_TRACE="$dir/model.txt" \
	${TEST:+"-gTEST=$TEST"} ${frames_model:+"-gFRAMES=$frames_model"} \
	${pixels_model:+"-gPIXELS=$pixels_model"} ${cuts_model:+"-gCUTS=$cuts_model"} -r >model.log 2>&1) || rc=$?
[ $rc -eq 0 ] || stopped $rc model "$limit"

# The same M-cycles from ceres: up to the model's last, which may be cut.
mcycles=$(tail -n 1 "$dir/model.txt" | cut -d ' ' -f 1)
sed -i "/^$mcycles /,\$d" "$dir/model.txt"
timeout 120 "$ROOT/target/release/examples/bus_trace" "$ROOT/$rom" --bootrom "$BOOTROM" --model "$CHIP" \
	--mcycles "$mcycles" --out "$dir/ceres.txt" ${frames_ceres:+--frames "$frames_ceres"} \
	${pixels_ceres:+--pixels "$pixels_ceres"} ${cuts_ceres:+--cuts "$cuts_ceres"} || rc=$?
[ $rc -eq 0 ] || stopped $rc ceres 120

status=0
echo "$rom: $(wc -l <"$dir/model.txt") accesses in $mcycles M-cycles"
if cmp -s "$dir/ceres.txt" "$dir/model.txt"; then
	echo "same"
else
	# The first difference, with the accesses before it.
	diff -U 8 "$dir/ceres.txt" "$dir/model.txt" | awk '/^@@/ { n++ } n == 1' | head -n 40
	status=1
fi

# What the pixel pipeline did, a line at a time (compare-pixels.sh), with
# PIXELS=1.
if [ -n "$pixels_model" ]; then
	"$HDL/compare-pixels.sh" "$pixels_model" "$pixels_ceres" || status=1
fi

# What the blocks show each other (compare-cuts.sh), with CUTS=1, up to the
# model's last M-cycle.
if [ -n "$cuts_model" ]; then
	awk -v last="$mcycles" '$1 < last' "$cuts_model" >"$cuts_model.cut"
	mv "$cuts_model.cut" "$cuts_model"
	"$HDL/compare-cuts.sh" "$cuts_model" "$cuts_ceres" "$dir/model.txt" || status=1
fi

# The frames (compare-frames.sh).
if [ -n "$frames_model" ]; then
	"$HDL/compare-frames.sh" "$frames_model" "$frames_ceres" || status=1
fi
exit $status
