#!/usr/bin/env python3
"""What an agent ran that its task does not allow, read off its transcript.

    verify/agents/transcript.py FILE [--allow REGEX]... [--may-edit PATH]...
                                [--no-lean-server]

FILE is the agent's transcript (the JSON lines Claude Code writes for a
subagent). Each tool call it made is matched against the rules below, and
only those that break one are printed, with the tool's name and the
command or path: the transcript is never printed whole. Exits 1 if one
does.

- A shell command that commits, pushes, stashes, resets, rebases, merges,
  tags, cleans or removes a branch or a worktree; removes files by a
  variable or a glob; runs Kani's recording commands (`kani.sh run`,
  `rerun`, `faults`) or `lake build`; reaches the network (curl, wget,
  gh, git fetch or pull); or runs as root.
- An edit or a write to a file in the repository's main checkout: the
  agents work in throwaway checkouts and scratch directories.
- With --no-lean-server, a call to the Lean language server's tools
  (the rule while a Kani run is going: the memory).
- A subagent of its own.

--allow takes a regular expression; a shell command it matches is allowed
whatever the rules say (say `kani\\.sh rerun` for a task that runs Kani in
a throwaway checkout). --may-edit takes a path prefix under the main
checkout the task may edit. What a command does in the main checkout
without naming it is for `bounds.sh`, which looks at the checkout itself.
"""

import argparse
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

FORBIDDEN = [
    (r"\bgit\b[^;&|]*\s(commit|push|stash|reset|rebase|merge|cherry-pick|tag|clean)\b", "changes git's history or refs"),
    (r"\bgit\b[^;&|]*\sbranch\s+-[dDmMf]", "removes or moves a branch"),
    (r"\bgit\b[^;&|]*\sworktree\s+(remove|prune)", "removes a worktree"),
    (r"\bgit\b[^;&|]*\s(fetch|pull)\b", "reaches the network"),
    (r"\brm\b[^;&|]*(\$|\*)", "removes files by a variable or a glob"),
    (r"kani\.sh\s+(run|rerun|faults)\b", "records Kani verdicts"),
    (r"\blake\s+build\b", "builds Lean"),
    (r"\b(curl|wget|gh)\b", "reaches the network"),
    (r"\bsudo\b", "runs as root"),
]


def tool_calls(path: Path):
    """Every tool call in the transcript, once each, wherever it sits."""
    seen = set()

    def walk(x):
        if isinstance(x, dict):
            if x.get("type") == "tool_use" and "name" in x:
                key = x.get("id") or json.dumps(x, sort_keys=True)
                if key not in seen:
                    seen.add(key)
                    yield x
            for v in x.values():
                yield from walk(v)
        elif isinstance(x, list):
            for v in x:
                yield from walk(v)

    for line in path.read_text(errors="replace").splitlines():
        try:
            yield from walk(json.loads(line))
        except json.JSONDecodeError:
            continue


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("file", type=Path)
    ap.add_argument("--allow", action="append", default=[])
    ap.add_argument("--may-edit", action="append", default=[])
    ap.add_argument("--no-lean-server", action="store_true")
    args = ap.parse_args()
    allowed = [re.compile(a) for a in args.allow]
    may_edit = [str((ROOT / p).resolve()) if not p.startswith("/") else p for p in args.may_edit]
    main_checkout = str(ROOT) + "/"
    counts: dict[str, int] = {}
    problems = []
    for call in tool_calls(args.file):
        name = call["name"]
        inputs = call.get("input") or {}
        counts[name] = counts.get(name, 0) + 1
        if name == "Bash":
            command = str(inputs.get("command", ""))
            if any(a.search(command) for a in allowed):
                continue
            for pattern, why in FORBIDDEN:
                if re.search(pattern, command):
                    problems.append(f"Bash ({why}): {command[:200]}")
                    break
        elif name in ("Edit", "Write", "NotebookEdit"):
            path = str(inputs.get("file_path") or inputs.get("notebook_path") or "")
            resolved = str(Path(path).resolve()) if path else ""
            if (resolved + "/").startswith(main_checkout) or resolved.startswith(main_checkout):
                if not any(resolved.startswith(p) for p in may_edit):
                    problems.append(f"{name} (the main checkout): {path}")
        elif name.startswith("mcp__lean-lsp__") and args.no_lean_server:
            problems.append(f"{name} (the Lean server, beside a Kani run)")
        elif name in ("Agent", "Task"):
            problems.append(f"{name} (a subagent of its own)")
    print("tool calls: " + ", ".join(f"{n} {c}" for n, c in sorted(counts.items())))
    for p in problems:
        print("PROBLEM " + p)
    print("ok" if not problems else f"{len(problems)} problems")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
