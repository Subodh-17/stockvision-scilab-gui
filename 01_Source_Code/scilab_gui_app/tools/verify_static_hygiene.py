"""
Static security, configuration, Scilab structure, and documentation hygiene validator
for StockVision. Safe to execute in any Python 3 environment without Scilab.
"""

import json
import re
import subprocess
import sys
from pathlib import Path
from urllib.parse import unquote

REPO_ROOT = Path(__file__).resolve().parents[3]
APP_DIR = REPO_ROOT / "01_Source_Code" / "scilab_gui_app"


def _git_is_ignored(rel_posix: str) -> bool:
    if not (REPO_ROOT / ".git").exists():
        return False
    res = subprocess.run(
        ["git", "-C", str(REPO_ROOT), "check-ignore", "-q", rel_posix],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    return res.returncode == 0


def _git_is_tracked(rel_posix: str) -> bool:
    res = subprocess.run(
        ["git", "-C", str(REPO_ROOT), "ls-files", "--error-unmatch", rel_posix],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    return res.returncode == 0


def check_example_configs() -> list[str]:
    errors = []
    expected = {
        REPO_ROOT / "config" / "market_data_config.json.example": "YOUR_TWELVE_DATA_API_KEY_HERE",
        REPO_ROOT / "config" / "ai_config.json.example": "YOUR_GEMINI_API_KEY_HERE",
    }
    for path, placeholder in expected.items():
        if not path.is_file():
            errors.append(f"Missing config template: {path.relative_to(REPO_ROOT)}")
            continue
        data = json.loads(path.read_text(encoding="utf-8"))
        if data.get("api_key") != placeholder:
            errors.append(
                f"Unexpected api_key in {path.relative_to(REPO_ROOT)}: expected {placeholder!r}"
            )
    in_git = (REPO_ROOT / ".git").exists()
    for forbidden in ("market_data_config.json", "ai_config.json", ".env"):
        for rel in (f"config/{forbidden}", forbidden):
            if (REPO_ROOT / rel).exists():
                if in_git:
                    if _git_is_tracked(rel):
                        errors.append(f"Live credential file MUST NOT be tracked in git: {rel}")
                    elif not _git_is_ignored(rel):
                        errors.append(f"Untracked live credential file is not gitignored: {rel}")
                else:
                    errors.append(f"Live credential file must never be present in clean release/copy: {rel}")
    return errors


def check_header_auth_and_no_live_secrets() -> list[str]:
    errors = []
    mda = (APP_DIR / "market_data_adapter.sce").read_text(encoding="utf-8")
    if 'headers_vec = ["Authorization: apikey " + cfg.api_key]' not in mda:
        errors.append("market_data_adapter.sce missing Authorization: apikey header construction")
    if "function [base_u, ok_url, url_err, is_loopback] = mda_validate_base_url(raw_url, allow_loopback)" not in mda:
        errors.append("market_data_adapter.sce missing hardened mda_validate_base_url(raw_url, allow_loopback) HTTPS allowlist")

    ee = (APP_DIR / "explanation_engine.sce").read_text(encoding="utf-8")
    if '"x-goog-api-key: " + api_key_str' not in ee:
        errors.append("explanation_engine.sce missing x-goog-api-key header construction")
    if "function [base_u, ok_url, url_err, is_loopback] = ee_validate_base_url(raw_url, allow_loopback)" not in ee:
        errors.append("explanation_engine.sce missing hardened ee_validate_base_url(raw_url, allow_loopback) HTTPS allowlist")

    # Detect URL query-string credential construction across non-test Scilab scripts (case-insensitive).
    url_cred_re = re.compile(
        r'[' + "'" + r'"][^' + "'" + r'"\r\n]*?[?&](?:apikey|api_key|key)=',
        re.I,
    )
    test_excludes = {
        "verify_e2e_release.sce",
        "test_benchmark_nocache.sce",
    }
    for sce in sorted(APP_DIR.rglob("*.sce")):
        if sce.name in test_excludes or sce.name.startswith("test_"):
            continue
        for idx, raw_ln in enumerate(sce.read_text(encoding="utf-8", errors="replace").splitlines(), 1):
            # Strip // comments only when outside double-quoted Scilab string literals
            code_part = raw_ln
            in_dq = False
            ci = 0
            while ci < len(raw_ln):
                ch = raw_ln[ci]
                if ch == '"':
                    in_dq = not in_dq
                elif not in_dq and raw_ln[ci : ci + 2] == "//":
                    code_part = raw_ln[:ci]
                    break
                ci += 1
            if url_cred_re.search(code_part):
                errors.append(
                    f"Potential URL query-string API credential in {sce.relative_to(REPO_ROOT)}:{idx}"
                )

    live_secret_res = [
        ("Google API key", re.compile(r"AIza[0-9A-Za-z_-]{35}")),
        ("GitHub token", re.compile(r"\b(?:gh[pousr]_[0-9A-Za-z]{20,}|github_pat_[0-9A-Za-z_]{20,})\b")),
        ("Secret key prefix sk-", re.compile(r"\bsk-[0-9A-Za-z_-]{24,}\b")),
        ("JSON hex api_key literal", re.compile(r'"api_key"\s*:\s*"[0-9a-fA-F]{24,}"')),
    ]
    output_url_re = re.compile(
        r"(apikey=|api_key=|api\.twelvedata\.com|generativelanguage\.googleapis\.com|authorization\s*:)",
        re.I,
    )
    scan_exts = {".sce", ".sci", ".py", ".yml", ".yaml", ".md", ".csv", ".txt", ".json", ".example", ".sh", ".ps1"}
    skip_dirs = {".git", "cache", "ci_logs", "__pycache__"}
    scan_files: list[Path] = [
        f
        for f in sorted(REPO_ROOT.rglob("*"))
        if f.is_file()
        and not (skip_dirs & set(f.relative_to(REPO_ROOT).parts))
        and f.suffix.lower() in scan_exts
    ]

    for f in scan_files:
        rel_posix = f.relative_to(REPO_ROOT).as_posix()
        # Skip gitignored local secret configs (checked for tracking/ignore status above)
        if f.name in {"market_data_config.json", "ai_config.json", ".env"} and _git_is_ignored(rel_posix):
            continue
        txt = f.read_text(encoding="utf-8", errors="replace")
        for label, pat in live_secret_res:
            if pat.search(txt):
                errors.append(f"Potential live credential ({label}) in {f.relative_to(REPO_ROOT)}")
        if f.is_relative_to(REPO_ROOT / "06_Sample_Outputs") or f.is_relative_to(APP_DIR / "outputs"):
            if output_url_re.search(txt):
                errors.append(f"Request URL or credential marker in sample output: {f.relative_to(REPO_ROOT)}")
    return errors


def _strip_scilab_strings_and_comments(line: str) -> str:
    """Strip Scilab double-quoted literals and // line comments while avoiding single-quote transpose ambiguity."""
    no_q = re.sub(r'"(?:""|[^"])*"', '""', line)
    return no_q.split("//", 1)[0]


def check_scilab_function_balance() -> list[str]:
    errors = []
    fn_open_re = re.compile(r"\bfunction\b")
    fn_close_re = re.compile(r"\bendfunction\b")
    for sce in sorted(APP_DIR.rglob("*.sce")):
        opens = 0
        closes = 0
        for raw_ln in sce.read_text(encoding="utf-8", errors="replace").splitlines():
            code_ln = _strip_scilab_strings_and_comments(raw_ln)
            opens += len(fn_open_re.findall(code_ln))
            closes += len(fn_close_re.findall(code_ln))
        if opens != closes:
            errors.append(
                f"Unbalanced function/endfunction in {sce.relative_to(REPO_ROOT)}: {opens} vs {closes}"
            )
    return errors


def check_doc_links_and_paths() -> list[str]:
    errors = []
    link_re = re.compile(r"!?\[[^\]]*\]\(([^)]+)\)")
    machine_path_re = re.compile(r"(?i)(?:file:///|[A-Za-z]:[/\\](?:Projects|Users|soc|work|repos?)(?:[/\\]|$))")
    untracked_known = {
        "reports/audit/FINAL_PRE_PUBLICATION_INDEPENDENT_REVIEW.md",
        "reports/audit/GITHUB_PUBLICATION_REPORT.md",
        "reports/audit/PUBLICATION_MANIFEST_RECONCILIATION.md",
    }
    strict_machine_docs = {"README.md", "CURRENT_STATUS.md"}
    doc_targets = [REPO_ROOT / "README.md", REPO_ROOT / "CURRENT_STATUS.md"]
    for p in sorted(REPO_ROOT.glob("PHASE*.md")):
        doc_targets.append(p)
    reports_dir = REPO_ROOT / "reports" / "audit"
    if reports_dir.is_dir():
        tracked_reports: set[str] | None = None
        if (REPO_ROOT / ".git").exists():
            try:
                import subprocess
                out = subprocess.check_output(
                    ["git", "-C", str(REPO_ROOT), "ls-files", "reports/audit/*.md"],
                    stderr=subprocess.DEVNULL,
                    text=True,
                )
                tracked_reports = {ln.strip().replace("\\", "/") for ln in out.splitlines() if ln.strip()}
            except Exception:
                tracked_reports = None
        for p in sorted(reports_dir.glob("*.md")):
            rel_p = p.relative_to(REPO_ROOT).as_posix()
            if tracked_reports is not None:
                if rel_p in tracked_reports:
                    doc_targets.append(p)
            elif rel_p not in untracked_known:
                doc_targets.append(p)

    for doc in doc_targets:
        doc_name = doc.relative_to(REPO_ROOT).as_posix()
        if not doc.is_file():
            errors.append(f"Missing documentation file: {doc_name}")
            continue
        in_fence = False
        for idx, line in enumerate(doc.read_text(encoding="utf-8").splitlines(), 1):
            if line.strip().startswith("```"):
                in_fence = not in_fence
                continue
            if in_fence:
                continue
            if doc_name in strict_machine_docs and machine_path_re.search(line):
                errors.append(f"Machine-specific local path or file:// URI in {doc_name}:{idx}")
            elif re.search(r"(?i)file:///", line):
                errors.append(f"Non-portable file:// URI in {doc_name}:{idx}")
            for m in link_re.finditer(line):
                target = m.group(1).strip().split()[0]
                if target.startswith(("http://", "https://", "mailto:", "#")):
                    continue
                if target.lower().startswith("file:"):
                    errors.append(f"Non-portable file:// link in {doc_name}:{idx}: {target}")
                    continue
                rel = unquote(target.split("#", 1)[0])
                if rel and not (doc.parent / rel).resolve().exists():
                    errors.append(f"Broken {doc_name} link at line {idx}: {target}")
    return errors


def main() -> int:
    checks = [
        ("Example configs", check_example_configs),
        ("Header auth & secret scan", check_header_auth_and_no_live_secrets),
        ("Scilab function balance", check_scilab_function_balance),
        ("Docs links & local path scan", check_doc_links_and_paths),
    ]
    all_errors: list[str] = []
    for label, fn in checks:
        errs = fn()
        status = "PASS" if not errs else f"FAIL ({len(errs)})"
        print(f"[{status}] {label}")
        for err in errs:
            print(f"  - {err}")
        all_errors.extend(errs)
    return 1 if all_errors else 0


if __name__ == "__main__":
    sys.exit(main())
