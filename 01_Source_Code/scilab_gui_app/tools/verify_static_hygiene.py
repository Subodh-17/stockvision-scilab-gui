"""
Static security, configuration, Scilab structure, and README link validator
for StockVision. Safe to execute in any Python 3 environment without Scilab.
"""

import json
import re
import sys
from pathlib import Path
from urllib.parse import unquote

REPO_ROOT = Path(__file__).resolve().parents[3]
APP_DIR = REPO_ROOT / "01_Source_Code" / "scilab_gui_app"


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
    for forbidden in ("market_data_config.json", "ai_config.json", ".env"):
        if (REPO_ROOT / "config" / forbidden).exists() or (REPO_ROOT / forbidden).exists():
            errors.append(f"Live credential file must never be tracked/present: {forbidden}")
    return errors


def check_header_auth_and_no_live_secrets() -> list[str]:
    errors = []
    mda = (APP_DIR / "market_data_adapter.sce").read_text(encoding="utf-8")
    if '"&apikey="' in mda or '"?apikey="' in mda:
        errors.append("market_data_adapter.sce still constructs query-parameter apikey URLs")
    if 'headers_vec = ["Authorization: apikey " + cfg.api_key]' not in mda:
        errors.append("market_data_adapter.sce missing Authorization: apikey header construction")
    if "function [base_u, url_err] = mda_validate_base_url" not in mda:
        errors.append("market_data_adapter.sce missing mda_validate_base_url HTTPS allowlist")

    ee = (APP_DIR / "explanation_engine.sce").read_text(encoding="utf-8")
    if '"x-goog-api-key: " + api_key_str' not in ee:
        errors.append("explanation_engine.sce missing x-goog-api-key header construction")

    live_key_re = re.compile(r"AIza[0-9A-Za-z_-]{35}")
    output_url_re = re.compile(
        r"(apikey=|api_key=|api\.twelvedata\.com|generativelanguage\.googleapis\.com|authorization\s*:)",
        re.I,
    )
    for scan_dir in (APP_DIR, REPO_ROOT / "06_Sample_Outputs", REPO_ROOT / "config"):
        for f in sorted(scan_dir.rglob("*")):
            if not f.is_file() or f.suffix.lower() not in {".sce", ".sci", ".csv", ".txt", ".json", ".example"}:
                continue
            txt = f.read_text(encoding="utf-8", errors="replace")
            if live_key_re.search(txt):
                errors.append(f"Potential live Google API key pattern in {f.relative_to(REPO_ROOT)}")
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


def check_readme_links() -> list[str]:
    errors = []
    readme = REPO_ROOT / "README.md"
    link_re = re.compile(r"!?\[[^\]]*\]\(([^)]+)\)")
    in_fence = False
    for idx, line in enumerate(readme.read_text(encoding="utf-8").splitlines(), 1):
        if line.strip().startswith("```"):
            in_fence = not in_fence
            continue
        if in_fence:
            continue
        for m in link_re.finditer(line):
            target = m.group(1).strip().split()[0]
            if target.startswith(("http://", "https://", "mailto:", "#")):
                continue
            rel = unquote(target.split("#", 1)[0])
            if rel and not (readme.parent / rel).resolve().exists():
                errors.append(f"Broken README link at line {idx}: {target}")
    return errors


def main() -> int:
    checks = [
        ("Example configs", check_example_configs),
        ("Header auth & secret scan", check_header_auth_and_no_live_secrets),
        ("Scilab function balance", check_scilab_function_balance),
        ("README relative links", check_readme_links),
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
