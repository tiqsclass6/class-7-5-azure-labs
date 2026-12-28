#!/usr/bin/env python3
"""Run the project's offline tests and print one FINAL SCOREBOARD.

No cloud calls and no credentials. Suites 2 to 4 need the one-time setup in docs/RUNBOOK.md, section 13.9.

    python python/offline_tests.py               # all four suites, at the same time
    python python/offline_tests.py --suites 1    # some suites

Standard library only. Exit code: 0 when every selected suite passed, 2 otherwise.
"""
from __future__ import annotations

import argparse
import re
import shutil
import subprocess
import sys
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

sys.path.insert(0, str(Path(__file__).resolve().parent))
from gate_checker import BOLD, CYAN, ERROR, FAIL, GREEN, PASS, RED, RESET, STATUS_COLORS, use_color  # noqa: E402

ROOT = Path(__file__).resolve().parents[1]
MCP = ROOT / "openvas" / "mcp_server"
WIDTH = 96
SETUP = "run the setup in docs/RUNBOOK.md, section 13.9"
SUITES = {
    1: "Gate checker and runner (unittest)",
    2: "OpenVAS Terraform plans",
    3: "OpenVAS MCP server lint (ruff)",
    4: "OpenVAS MCP server (pytest)",
}


def command(suite: int) -> Tuple[Optional[List[str]], Path]:
    """The suite's command and folder; no command when its tool is not set up."""
    if suite == 1:
        return [sys.executable, "-m", "unittest", "discover", "-s", "python/tests"], ROOT
    if suite == 2:
        folder = ROOT / "openvas" / "terraform"
        terraform = shutil.which("terraform")
        ready = terraform and (folder / ".terraform" / "providers").is_dir()
        return ([terraform, "test", "-no-color"] if ready else None), folder
    venv = next((p for p in (MCP / ".venv/Scripts/python.exe", MCP / ".venv/bin/python") if p.exists()), None)
    tool = ["ruff", "check", "."] if suite == 3 else ["pytest", "-q", "--color=no"]
    return ([str(venv), "-m", *tool] if venv else None), MCP


def count(suite: int, output: str, code: int) -> Dict[str, int]:
    """PASS, FAIL, and ERROR counts from a suite's own summary. A suite that ran nothing is an ERROR."""
    def number(pattern: str) -> int:
        found = re.findall(pattern, output)
        return int(found[-1]) if found else 0

    if suite == 1:
        failed, errors = number(r"failures=(\d+)"), number(r"errors=(\d+)")
        # An import or setUp error can add an error without a finished test, so never go below 0.
        passed = max(number(r"Ran (\d+) tests?") - failed - errors - number(r"skipped=(\d+)"), 0)
    elif suite == 3:
        passed, failed, errors = int(code == 0), number(r"Found (\d+) errors?"), 0
    else:
        passed, failed, errors = number(r"(\d+) passed"), number(r"(\d+) failed"), number(r"(\d+) errors?\b")
    if not failed and not errors and (code or not passed):
        errors = 1
    return {PASS: passed, FAIL: failed, ERROR: errors}


def run(suite: int, timeout: int) -> Dict[str, Any]:
    cmd, folder = command(suite)
    start = time.monotonic()
    if cmd is None:
        output, counts = f"Not set up: {SETUP}.", {PASS: 0, FAIL: 0, ERROR: 1}
    else:
        try:
            done = subprocess.run(cmd, cwd=folder, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                  stdin=subprocess.DEVNULL, timeout=timeout, encoding="utf-8", errors="replace")
            output, counts = done.stdout, count(suite, done.stdout, done.returncode)
        except (OSError, subprocess.TimeoutExpired) as exc:
            output, counts = f"Could not finish: {exc}", {PASS: 0, FAIL: 0, ERROR: 1}
    return {"suite": suite, "counts": counts, "seconds": time.monotonic() - start, "output": output.strip()}


def status(counts: Dict[str, int]) -> str:
    return next((s for s in (ERROR, FAIL) if counts[s]), PASS)


def scoreboard(results: List[Dict[str, Any]]) -> Tuple[List[str], int]:
    """FINAL SCOREBOARD lines and the exit code."""
    lines = ["", "=" * WIDTH, "FINAL SCOREBOARD - OFFLINE TESTS", "=" * WIDTH]
    for r in results:
        c = r["counts"]
        lines.append(f"Suite {r['suite']}: {SUITES[r['suite']]:<34} PASS={c[PASS]:02d}  FAIL={c[FAIL]:02d}  "
                     f"ERROR={c[ERROR]:02d}  TIME={r['seconds']:>3.0f}s  -> {status(c)}")
    lines.append("-" * WIDTH)
    for s in (PASS, FAIL, ERROR):
        lines.append(f"{s:<7}: {sum(r['counts'][s] for r in results)}")
    passed = sum(status(r["counts"]) == PASS for r in results)
    lines += [f"Suites fully passed: {passed} of {len(results)}", ""]
    if passed < len(results):
        return lines + ["RESULT: NOT READY - fix the FAIL/ERROR suites above."], 2
    every = len(results) == len(SUITES)
    return lines + [f"RESULT: {f'ALL {len(SUITES)}' if every else 'SELECTED'} SUITES PASSED."], 0


def paint(line: str) -> str:
    """The gate checker's colors: headings cyan, statuses and nonzero counts in their status color."""
    if line.startswith(("===", "---", "FINAL SCOREBOARD")):
        return f"{CYAN}{BOLD}{line}{RESET}"
    if line.startswith("RESULT:"):
        return f"{RED if 'NOT READY' in line else GREEN}{BOLD}{line}{RESET}"
    if re.match(r"Suite \d: .* -> ", line):
        line = re.sub(r"\b(PASS|FAIL|ERROR)=(\d+)",
                      lambda m: f"{STATUS_COLORS[m[1]]}{m[0]}{RESET}" if int(m[2]) else m[0], line)
        return re.sub(r"-> (\w+)$", lambda m: f"-> {STATUS_COLORS[m[1]]}{BOLD}{m[1]}{RESET}", line)
    total = re.match(r"(PASS|FAIL|ERROR) *: (\d+)$", line)
    if total and int(total[2]):
        return f"{STATUS_COLORS[total[1]]}{line}{RESET}"
    return line


def main(argv: Optional[List[str]] = None) -> int:
    p = argparse.ArgumentParser(description="Run the offline tests and print one scoreboard.")
    p.add_argument("--suites", type=int, nargs="+", choices=sorted(SUITES), default=sorted(SUITES),
                   metavar="N", help="Suites to run: " + "; ".join(f"{n} = {name}" for n, name in SUITES.items()))
    p.add_argument("--color", choices=("auto", "always", "never"), default="auto", help="Terminal colors (default auto)")
    p.add_argument("--timeout", type=int, default=300, help="Seconds per suite (default 300)")
    args = p.parse_args(argv)
    suites = sorted(set(args.suites))
    print(f"Running {len(suites)} offline test suite{'s' if len(suites) > 1 else ''}; no cloud calls ...", flush=True)
    with ThreadPoolExecutor(len(suites)) as pool:
        results = list(pool.map(lambda s: run(s, args.timeout), suites))
    for r in results:
        if status(r["counts"]) != PASS:
            print(f"\n--- Suite {r['suite']}: {SUITES[r['suite']]}, last lines ---")
            print("\n".join(r["output"].splitlines()[-40:]))
    lines, code = scoreboard(results)
    color = use_color(args.color)
    print("\n".join(paint(line) if color else line for line in lines))
    return code


if __name__ == "__main__":
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    sys.exit(main())
