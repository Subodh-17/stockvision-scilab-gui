"""Measures how many lines of the program the test suites run, with Scilab's own line counters.

    python tools/measure_coverage.py --out DIR --scilab "xvfb-run -a scilab-adv-cli" test_gui_workflow.sce ...
    python tools/measure_coverage.py --out DIR --report

Every suite runs in its own temporary copy of the project. In the copy, the counters are switched on after each load of
a program file and saved before the next load (which would reset them) and before the suite ends. Only lines inside
functions are counted. The normal test runs do not use this file.
"""
import argparse
import os
import re
import shlex
import shutil
import subprocess
import sys
import tempfile
from collections import defaultdict
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

APP = Path(__file__).resolve().parent.parent
REPO = APP.parent.parent
FILES = sorted(
    p.name for p in APP.glob("*.sce")
    if not p.name.startswith(("test_", "run_", "generate_")) and re.search(r"^function\b", p.read_text(encoding="utf-8"), re.MULTILINE)
)
SUCCESS = re.compile(r"^(ALL .*(PASSED|RELEASE READY)|REGRESSION TEST PASSED|GUI VERIFICATION: 0 failure)", re.MULTILINE)
ON = """
svcov_w = who_user(%f);
for svcov_i = 1:size(svcov_w, "*")
    if exists(svcov_w(svcov_i)) then
        if type(evstr(svcov_w(svcov_i))) == 13 then execstr("profileEnable(" + svcov_w(svcov_i) + ");"); end
    end
end
"""
SAVE = """
if exists("svcov_w") then  // nothing to save before the first load
    svcov_s = profileGetInfo(); svcov_t = svcov_s.FunctionTable;
    svcov_f = mopen(getenv("SV_COV_OUT"), "at");
    for svcov_i = 1:size(svcov_t.FunctionName, "*")
        svcov_c = svcov_s.LineCoverage(svcov_i);
        mfprintf(svcov_f, "%s|%d|%s\\n", svcov_t.FileName(svcov_i), svcov_t.FirstLine(svcov_i), strcat(string(svcov_c(:, 1)), ","));
    end
    mclose(svcov_f);
end
"""


def run_suite(suite: str, scilab: list[str], out: Path) -> bool:
    counts = out / (Path(suite).stem + ".txt")
    counts.unlink(missing_ok=True)
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as tmp:
        copy = Path(tmp) / "project"
        shutil.copytree(REPO, copy, ignore=shutil.ignore_patterns(".git", "ci_logs"))
        app = copy / APP.relative_to(REPO)
        for name, code in (("on.sce", ON), ("save.sce", SAVE)):
            (Path(tmp) / name).write_text(code, encoding="utf-8")
        on, save = (f'exec("{(Path(tmp) / n).as_posix()}", -1);' for n in ("on.sce", "save.sce"))
        text = (app / suite).read_text(encoding="utf-8")
        text = re.sub(r"^(\s*)(exec\(.*?-1\);)", rf"\1{save} \2 {on}", text, flags=re.MULTILINE)
        text = re.sub(r"^(\s*)(exit\()", rf"\1{save} \2", text, flags=re.MULTILINE)
        (app / suite).write_text(text, encoding="utf-8")
        env = {**os.environ, "SV_COV_OUT": str(counts.resolve()), "STOCKVISION_NO_CACHE": "1"}
        done = subprocess.run([*scilab, "-nb", "-quit", "-f", suite], cwd=app, env=env, capture_output=True, timeout=600)
    log = done.stdout.decode("utf-8", "replace").replace("\r", "")
    ok = bool(SUCCESS.search(log)) and counts.exists()
    print(f"{'passed' if ok else 'FAILED'}: {suite}", flush=True)
    if not ok:
        print(log[-3000:])
    return ok


def report(out: Path) -> int:
    hits: dict[str, dict[int, int]] = defaultdict(dict)
    for path in out.glob("*.txt"):
        for row in path.read_text(encoding="utf-8").splitlines():
            source, first, counts = row.split("|")
            name = re.split(r"[\\/]", source)[-1]
            if name in FILES:  # stand-ins that a suite defines for itself are not the program
                for line, count in enumerate(counts.split(","), int(first)):
                    if int(count) >= 0:  # -1 marks a comment or blank line
                        hits[name][line] = max(int(count), hits[name].get(line, 0))
    missing = [n for n in FILES if not hits[n]]
    if missing:
        print("No counts for: " + ", ".join(missing))
        return 1
    print("| File | Lines | Run by tests | Coverage |\n|---|---|---|---|")
    total = ran = 0
    for name in FILES:
        n, r = len(hits[name]), sum(c > 0 for c in hits[name].values())
        total, ran = total + n, ran + r
        print(f"| {name} | {n} | {r} | {100 * r / n:.1f}% |")
    print(f"| **Total** | {total} | {ran} | **{100 * ran / total:.1f}%** |")
    return 0


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", type=Path, required=True)
    ap.add_argument("--scilab", default="scilab-cli")
    ap.add_argument("--report", action="store_true")
    ap.add_argument("suites", nargs="*")
    a = ap.parse_args()
    a.out.mkdir(parents=True, exist_ok=True)
    if a.report:
        sys.exit(report(a.out))
    with ThreadPoolExecutor(4) as pool:
        sys.exit(0 if all(list(pool.map(lambda s: run_suite(s, shlex.split(a.scilab), a.out), a.suites))) else 1)
