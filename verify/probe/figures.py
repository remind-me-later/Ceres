"""The reach probe's figures, from its record (verify/probe/probe.sh figures).

Prints NAME<tab>VALUE: the ROMs run (roms), those that meet no case the top
theorem leaves out (free), and for each case the ROMs that meet it
(case.NAME). The cases group the record's columns as the Lean proofs'
known differences do: a PPU register write no block takes (kreg), the
objects turned on or off in mode 3 (obj_m3, `KObj`), the window's bit or WY
changed in it, or WX with the window not clear of the move (win_near_m3,
`KWin`), mode 3's guards, the three starts of mode 3 left out among them
(`StartLeft`), and ceres's CerK (guard), the VRAM access at mode 3's edge and
in line 0 (vram_edge, vram_line0), and the rest one column each.

The record's other starts whose registers are not alike (start_on_wy, start_wx)
are no case of their own: the line holds its registers but after a write no
block takes (`LineHeld`), which is kreg's, or one of the window's in mode 3.
main stops if a ROM meets one without either.
"""

import csv
import sys

GUARD = [
    "win_m3",
    "wx_m3_winon",
    "g_wx_same",
    "g_wy_match",
    "g_lead_in",
    "g_restarts",
    "g_strobe_start",
    "start_off_matched",
    "start_wx0_object",
    "start_window_write",
]
ONE_EACH = [
    "lcd_off_mode3",
    "oam_in_scan",
    "oam_line0",
    "unusable_free_read",
    "dma_line0_scan",
    "dma_in_scan",
    "dma_vram_mode3",
    "vram_beside_dma",
    "board_beside_dma",
    "oam_write_in_dma",
    "stop",
]
AFTER_KREG = ["start_on_wy", "start_wx"]
COUNTED = ["obj_m3", "win_near_m3", "vram_edge", "vram_line0"]


def cases(row):
    """The cases a ROM's row meets."""
    met = {c for c in ONE_EACH if row[c] != "-"}
    if row["kreg"] != "-":
        met.add("kreg")
    if any(int(row[c + "#"]) for c in GUARD):
        met.add("guard")
    met.update(c for c in COUNTED if int(row[c + "#"]))
    return met


def main(path):
    with open(path, encoding="utf-8") as f:
        rows = list(
            csv.DictReader((line for line in f if not line.startswith("#")), delimiter="\t")
        )
    for r in rows:
        left_out = r["kreg"] != "-" or int(r["win_near_m3#"])
        if not left_out and any(int(r[c + "#"]) for c in AFTER_KREG):
            sys.exit(f"{r['rom']}: a start with registers not alike, and no write left out")
    met = [cases(r) for r in rows]
    print(f"roms\t{len(rows)}")
    print(f"free\t{sum(not m for m in met)}")
    for case in ["kreg", "guard", *ONE_EACH, *COUNTED]:
        print(f"case.{case}\t{sum(case in m for m in met)}")


if __name__ == "__main__":
    main(sys.argv[1])
