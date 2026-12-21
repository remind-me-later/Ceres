"""Run one harness with the stand-in solver, in the current directory.

one.py LABEL HARNESS LOGDIR: prints label, harness, exit, wall seconds,
the largest child's peak MiB and the commit it ran on, tab-separated.
"""

import os
import resource
import subprocess
import sys
import time


def main() -> None:
    label, harness, logdir = sys.argv[1:4]
    env = dict(os.environ, CNF_HARNESS=harness)
    solver = os.path.join(os.path.dirname(os.path.abspath(__file__)), "cnf-size")
    commit = subprocess.run(
        ["git", "rev-parse", "--short=8", "HEAD"], capture_output=True, text=True, check=True
    ).stdout.strip()
    cmd = [
        "systemd-run", "--user", "--scope", "-q",
        "-p", "MemoryMax=" + os.environ.get("MEM", "5500M"), "-p", "MemorySwapMax=0",
        "cargo", "kani", "-p", "ceres-core", "--harness", harness, "--exact", "-j", "1",
        "-Z", "stubbing", "--no-assertion-reach-checks", "--solver", "bin=" + solver,
    ]  # fmt: skip
    start = time.time()
    with open(os.path.join(logdir, harness.split("::")[-1] + ".log"), "w") as log:
        code = subprocess.call(cmd, stdout=log, stderr=subprocess.STDOUT, env=env)
    wall = time.time() - start
    peak = resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss // 1024
    print(f"{label}\t{harness}\t{code}\t{wall:.0f}\t{peak}\t{commit}", flush=True)


if __name__ == "__main__":
    main()
