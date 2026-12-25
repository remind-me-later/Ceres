"""The errors of a `lake build`'s output (stdin), cut to what is read.

errors.py LINES CHARS: each error's first LINES lines and its goal's, at most
CHARS characters in all, then the declarations left with a `sorry`.
"""

import itertools
import re
import sys

NEXT = re.compile(r"^(?:error|warning|info|trace|✔|⚠|✖|\u2139|Some required|Build completed)", re.M)
# Of no use to read: a hypothesis with no name, an arm of the state's match.
NOISE = re.compile(r"✝|ppu\.display\.state\.State\.\w+ =>")
WIDTH = 200
GOAL = 14


def errors(text):
    """Each error's lines."""
    starts = [m.start() for m in NEXT.finditer(text)] + [len(text)]
    for start, end in itertools.pairwise(starts):
        block = text[start:end]
        if block.startswith("error: ") and "build failed" not in block:
            yield [
                line[:WIDTH]
                for line in block.splitlines()
                if line.strip() and not NOISE.search(line)
            ]


def cut(lines, most):
    """An error's first lines, and its goal if they leave it out."""
    if len(lines) <= most:
        return lines
    goal = next((i for i, line in enumerate(lines) if line.startswith("⊢")), None)
    rest = [] if goal is None else lines[max(goal, most) :][:GOAL]
    return [*lines[:most], "   ...", *rest]


def main(most, chars):
    """Prints them."""
    text = sys.stdin.read()
    shown = "\n".join(line for e in errors(text) for line in cut(e, most))
    print(shown[:chars])
    if len(shown) > chars:
        print(f"   ... {len(shown) - chars} characters more")
    for line in sorted({x for x in text.splitlines() if "declaration uses" in x and "sorry" in x}):
        print(line[:WIDTH])


if __name__ == "__main__":
    main(int(sys.argv[1]), int(sys.argv[2]))
