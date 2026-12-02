#!/usr/bin/env python3
"""diff-coverage.py: how many of the CHANGED lines are run by tests?

SOURCE OF TRUTH: shared/diff-coverage.py (scripts/sync-lib.sh copies it into each plugin's hooks/lib/).

Usage:
  diff-coverage.py --report <file> [--base <git ref>] [--min <percent>]

  --report  coverage report: lcov (lcov.info), Cobertura XML (coverage.py, Istanbul),
            JaCoCo / Kover XML, or a Go cover profile (coverage.out)
  --base    git ref to compare with (default HEAD = uncommitted changes; use the
            merge-base with main for a whole branch). Untracked files count as all-new.
  --min     minimum % of changed, coverable lines that must be covered (default 0 = report only)

Only lines the coverage tool knows are executable count ("coverable"); blank lines, comments
and declarations are ignored automatically. Test files and generated files are skipped.
Exit 1 when below --min, 0 otherwise. Standard library only.
"""
import argparse
import os
import re
import subprocess
import sys
import xml.etree.ElementTree as ET

SKIP = re.compile(
    r"(^|/)(test|tests|__tests__|androidTest|testFixtures|integration_test|e2e|spec)/"
    r"|(_test|\.test|\.spec|Test|Tests)\.[A-Za-z]+$"
    r"|\.(g|freezed|gr|mocks|pb|pbgrpc)\.dart$|\.d\.ts$|(^|/)(generated|build|dist|node_modules|\.dart_tool)/"
)


def git(*args):
    return subprocess.run(["git", *args], capture_output=True, text=True, check=False).stdout


def changed_lines(base):
    """{path relative to cwd: set(line numbers)} for added/modified lines."""
    out, cur = {}, None
    for line in git("diff", "--relative", "--no-color", "--no-ext-diff", "-U0", base, "--").splitlines():
        if line.startswith("+++ "):
            p = line[4:]
            cur = None if p == "/dev/null" else re.sub(r"^b/", "", p)
        elif line.startswith("@@") and cur:
            m = re.search(r"\+(\d+)(?:,(\d+))?", line)
            start, n = int(m.group(1)), int(m.group(2) or 1)
            out.setdefault(cur, set()).update(range(start, start + n))
    for p in git("ls-files", "--others", "--exclude-standard").splitlines():
        try:
            with open(p, encoding="utf-8", errors="ignore") as f:
                out[p] = set(range(1, sum(1 for _ in f) + 1))
        except OSError:
            pass
    return {p: ls for p, ls in out.items() if ls and not SKIP.search(p)}


def norm(p):
    return re.sub(r"^(\./)+", "", p.strip().replace("\\", "/"))


def parse_lcov(path):
    data, cur = {}, None
    for line in open(path, encoding="utf-8", errors="ignore"):
        line = line.strip()
        if line.startswith("SF:"):
            cur = data.setdefault(norm(line[3:]), {})
        elif line.startswith("DA:") and cur is not None:
            n, hits = line[3:].split(",")[:2]
            cur[int(n)] = cur.get(int(n), 0) + int(float(hits))
        elif line == "end_of_record":
            cur = None
    return data


def parse_xml(path):
    root = ET.parse(path).getroot()
    data = {}
    if root.tag == "report":  # JaCoCo / Kover
        for pkg in root.iter("package"):
            for sf in pkg.iter("sourcefile"):
                d = data.setdefault(norm(f"{pkg.get('name', '')}/{sf.get('name')}".lstrip("/")), {})
                for ln in sf.iter("line"):
                    d[int(ln.get("nr"))] = int(ln.get("ci", "0"))
    else:  # Cobertura (coverage.py, Istanbul, ...)
        sources = [s.text.strip() for s in root.iter("source") if s.text]
        for cls in root.iter("class"):
            fn = cls.get("filename", "")
            for s in sources:  # make absolute source paths relative to cwd when possible
                full = os.path.join(s, fn)
                if os.path.exists(full):
                    fn = os.path.relpath(full)
                    break
            d = data.setdefault(norm(fn), {})
            for ln in cls.iter("line"):
                n = int(ln.get("number"))
                d[n] = max(d.get(n, 0), int(float(ln.get("hits", "0"))))
    return data


def parse_go(path):
    data = {}
    for line in open(path, encoding="utf-8", errors="ignore"):
        m = re.match(r"(.+?):(\d+)\.\d+,(\d+)\.\d+ \d+ (\d+)$", line.strip())
        if m:
            d = data.setdefault(norm(m.group(1)), {})
            for n in range(int(m.group(2)), int(m.group(3)) + 1):
                d[n] = max(d.get(n, 0), int(m.group(4)))
    return data


def load(path):
    with open(path, encoding="utf-8", errors="ignore") as f:
        head = f.read(512).lstrip()
    if head.startswith("<"):
        return parse_xml(path)
    if head.startswith("mode:"):
        return parse_go(path)
    return parse_lcov(path)


def find(data, changed_path):
    """Match a changed file to a report entry by the longest common path suffix."""
    cwd = os.getcwd().replace("\\", "/")
    best, best_len = None, 0
    for rp in data:
        rel = rp[len(cwd) + 1:] if rp.startswith(cwd + "/") else rp
        if rel == changed_path:
            return data[rp]
        if changed_path.endswith("/" + rel) or rel.endswith("/" + changed_path):
            if len(rel) > best_len:
                best, best_len = data[rp], len(rel)
    return best


def ranges(nums):
    out, nums = [], sorted(nums)
    for n in nums:
        if out and n == out[-1][1] + 1:
            out[-1][1] = n
        else:
            out.append([n, n])
    return ", ".join(f"{a}" if a == b else f"{a}-{b}" for a, b in out)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--report", required=True)
    ap.add_argument("--base", default="HEAD")
    ap.add_argument("--min", type=float, default=0)
    a = ap.parse_args()

    if not os.path.isfile(a.report):
        print(f"Diff coverage: report not found: {a.report}")
        return 0
    data = load(a.report)
    total = covered = 0
    missing_lines, no_data = {}, []
    for path, lines in sorted(changed_lines(a.base).items()):
        cov = find(data, path)
        if cov is None:
            if re.search(r"\.(dart|kt|java|ts|tsx|js|jsx|mjs|py|go|rs)$", path):
                no_data.append(path)
            continue
        for n in lines:
            if n in cov:
                total += 1
                if cov[n] > 0:
                    covered += 1
                else:
                    missing_lines.setdefault(path, []).append(n)

    if total == 0:
        print("Diff coverage: no changed lines that tests can cover.")
        if no_data:
            print("Changed files with no coverage data (no test loads them): " + ", ".join(no_data))
        return 0
    pct = 100.0 * covered / total
    status = f"Diff coverage: {pct:.0f}% of changed lines run by tests ({covered}/{total})"
    status += f", minimum {a.min:.0f}%." if a.min else "."
    print(status)
    if missing_lines:
        print("Not covered (add or extend tests for these lines):")
        for p, ls in missing_lines.items():
            print(f"  {p}: lines {ranges(ls)}")
    if no_data:
        print("Changed files with no coverage data (no test loads them): " + ", ".join(no_data))
    return 1 if a.min and pct + 1e-9 < a.min else 0


if __name__ == "__main__":
    sys.exit(main())
