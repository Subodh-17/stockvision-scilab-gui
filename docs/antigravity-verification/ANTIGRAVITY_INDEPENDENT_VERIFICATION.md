# Antigravity Independent Verification — StockVision (Scilab 2026.1.0)

**Date:** 2026-12-26  
**Worktree:** `E:\Projects_Archive\Historical_Workspaces\StockVision\excellence`  
**Audited Commit (Claude):** `7b60895` on `fix/engineering-excellence` (pre-Claude base: `7fab087`; note PR #9 already merged `7b60895` to `origin/main` as `b516f27`)  
**Fix Branch (Antigravity):** `audit/antigravity-excellence` (branched off `7b60895`; `fix/engineering-excellence` untouched)  
**Verdict:** **PASS WITH MINOR FIXES APPLIED** — Claude's core backtest timing fix (`be4c6a6`) is mathematically sound with zero lookahead bias and zero off-by-one error. Antigravity uncovered and fixed 4 real P2 defects missed or introduced by Claude (`theil_u2` flat-series `%nan` fail-open, explicit 5-arg `%nan` fail-open, inaccurate `MANUAL_TEST_CHECKLIST.md`, stale `on_about()` and `NO SIGNAL` offline briefing text), and documented remaining minor doc drifts.

## 1. Environment & Git Baseline

| Check | Result |
|---|---|
| `fix/engineering-excellence` HEAD | `7b60895` (`fix(samples): write the sample files without trailing spaces`) |
| Pre-Claude base | `7fab087` (`fix(audit): guard bare Signal: line, filter non-finite interval errors, clean active docs`) |
| Initial `git status --short` | Clean |
| Diff scope (`7fab087..7b60895`) | 63 files changed, 618 insertions(+), 541 deletions(-) across 4 commits (`be4c6a6`, `fa99d7a`, `debaa63`, `7b60895`) |
| Primary repo (`E:\Projects\StockVision`) | Untouched (read-only) |
| Temp dir (`sv_pdf_d_final`) | Untouched |
| Scilab binary | `C:\Program Files\scilab-2026.1.0\bin\WScilex-cli.exe` (CLI) / `WScilex.exe` (GUI) |

## 2. Independent Test Execution — Baseline at `7b60895` (`STOCKVISION_NO_CACHE=1`)

| Suite / Check | Binary | Exit | Time | Result | Notes |
|---|---|---|---|---|---|
| `tools/verify_static_hygiene.py` | `python` | `0` | `2.1s` | 4/4 PASS | Configs, header auth/secrets, fn balance, links/paths |
| `git diff --check 7fab087..7b60895` | `git` | `0` | <1s | PASS | Clean after `7b60895` |
| `test_model_engine.sce` | `WScilex-cli.exe -nb -quit -f` | `0` | `25.21s` | **430 passed, 0 failed** | `ERRBYTES=0` (Claude reported exit 16; not reproduced here) |
| `test_market_data_adapter.sce` | `WScilex-cli.exe -nb -quit -f` | `0` | `42.27s` | **188 passed, 0 failed** | `ERRBYTES=0` |
| `test_statistical_integrity_phase5.sce` | `WScilex-cli.exe -nb -quit -f` | `0` | `23.18s` | **68 passed, 0 failed** | `ERRBYTES=0` |
| `tools/test_benchmark_nocache.sce` | `WScilex-cli.exe -nb -quit -f` | `0` | `12.09s` | **91 passed, 0 failed** | `ERRBYTES=0` |
| `tools/verify_e2e_release.sce` | `WScilex-cli.exe -nb -quit -f` | `0` | `11.08s` | **52 passed, 0 failed, 2 skipped** | `ERRBYTES=0` |
| `test_forecasting_phase2.sce` | `WScilex.exe -nb -quit -f` (diary) | `10000` | `15.18s` | **93 passed, 0 failed** | Windows WScilex shutdown exit code quirk |
| `test_explanation_engine.sce` | `WScilex.exe -nb -quit -f` (diary) | `0` | `16.13s` | **132 passed, 0 failed** | Clean exit |
| `test_gui_workflow.sce` | `WScilex.exe -nb -quit -f` (diary) | `0` | `36.27s` | **101 OK, 0 failed** | Clean exit |
| `reports/audit/harness/repro_engine.sce` | `WScilex-cli.exe -nb -quit -f` | `0` | `18.14s` | **132 pass, 0 fail** | `ERRBYTES=0` |
| `reports/audit/harness/repro_gui.sce` | `WScilex.exe -nb -quit -f` (diary) | `0` | `31.28s` | **85 pass, 0 fail** | 0 HTTP calls |

**Total baseline:** `1,155` CI assertions passed (`0` failed, `2` skipped in E2E) + `217` audit harness checks passed (`0` failed) = **`1,372` passing checks**.

*(Note: `Scilex.exe` runs in `-nogui/-nwni` mode on Windows and cannot run Group 12 of `test_forecasting_phase2.sce` due to `Scilab 'get' function disabled in -nogui or -nwni mode`; GUI suites require `WScilex.exe`.)*

## 3. Claude's Claims vs Independent Verification

| Claude Claim (`docs/engineering-quality/`) | Verified? | Evidence |
|---|---|---|
| Backtest traded 1 day late; fixed to trade at close `T` for day `T+1` | **YES** | Hand calculations, perfect-forecast test (`diff = 1.164e-10`, `max_dd = 0.000000`), cost test (`err = 0.000e+00`), lookahead test (`pos(1:50)` invariant) |
| Losing model emits `NO SIGNAL` instead of `BUY`/`SELL` | **PARTIAL** | Works for finite `theil_u2 >= 1`, but **failed open to `BUY`** for flat-series losing model (`theil_u2 = %nan`) and explicit 5-arg `%nan` (fixed on `audit/antigravity-excellence`) |
| `test_model_engine.sce` exits with code 16 | **NOT REPRODUCED** | Exited `0` with `WScilex-cli.exe -nb -quit -f` (`ERRBYTES=0`) |
| Engine load `0.02s`, CSV load `0.3s`, 5 models + 5-fold WF `0.16–0.42s` | **YES** | Measured: engine `0.0185s`, CSV `0.3344s`, 5 models + WF `0.2398s` (`0.2264s` in scaling run) |
| Outputs, PDFs, and screenshots regenerated | **MOSTLY** | PDFs regenerated 2026-12-25 18:22 UTC with 0 branding/LaTeX leaks; **however**, `fa99d7a` edited `README.md:90` without regenerating `StockVision_README.pdf` |
| Screenshot checklist matches current screenshots (`fa99d7a`) | **NO** | 6 of 9 shots mismatched `capture_screens.sce` (e.g., Shot 03 claimed `messy_demo_data_quality.csv` while PNG shows `Volatile` with 0 anomalies) and line 112 still said `Scilab 2024.0.0, Linux` (fixed) |
| Reports pinned at `fa99d7a` | **OUTDATED** | `7b60895` was committed after `debaa63` (reports did not cover it) |
| Quality `73 → 78.5/100`, AI slop `42 → 33` | **SLIGHTLY OPTIMISTIC** | Antigravity independent score at `7b60895`: **`78.0/100`**, AI slop **`36`** (post-fix: **`80.5/100`**, AI slop **`34`**) |

## 4. Performance & Scaling (Measured on Scilab 2026.1.0, Windows)

| Operation | Rows | Time |
|---|---|---|
| `exec("model_engine.sce", -1)` | — | `0.0185 s` |
| `load_dataset("tech_growth_stock.csv")` | 300 | `0.3344 s` |
| `run_model("LR")` + `run_backtest` | 300 | `0.0154 s` |
| `walk_forward_validate("LR", 5 folds)` | 300 | `0.0160 s` |
| `compare_models` (5 models + 5-fold WF) | 300 | `0.2264 s` |
| `compare_models` (5 models + 5-fold WF) | 1,000 | `0.5978 s` |
| `compare_models` (5 models + 5-fold WF) | 2,000 | `1.3221 s` |
| `compare_models` (5 models + 5-fold WF) | 5,000 | `4.2214 s` |

## 5. Competition Branding & PDF Audit

- **Tracked active files (`01_Source_Code/`, `02_Documentation/source/`, `03_Demo_Video/`, `README.md`, `CHANGELOG.md`):** `0` hits for `GUIVerse`, `hackathon`, `competition`, `contest`, `jury`, `prize`, or `finalist`. (Matches for `judge` are ordinary English verb uses.)
- **Tracked PDFs (decoded via ToUnicode CMaps):**
  - `02_Documentation/StockVision_Project_Report.pdf` (6,093 decoded chars, 2026-12-25): 0 branding hits, 0 raw LaTeX leaks, calibrated ranges present (`split conformal`, `rough range`, `90.7%`). Minor wording: retains `Mode A (offline)`.
  - `02_Documentation/StockVision_README.pdf` (6,046 decoded chars, 2026-12-25): 0 branding hits, 0 raw LaTeX leaks, `NO SIGNAL` / `split conformal` / `90.7%` present. **1-sentence stale drift**: predates `fa99d7a`'s edit to `README.md:90` stating screenshots are current.
  - `04_Problem_Statement/StockVision_Problem_Statement.pdf` (5,002 decoded chars, 2026-12-25): 0 branding hits, 0 raw LaTeX leaks, clean.
- **`reports/history/`:** 5 hits for `hackathon`/`competition` remain inside quarantined historical phase reports (with warning banner in `reports/history/README.md`).

## 6. Post-Fix Verification (`audit/antigravity-excellence`)

- `tools/verify_static_hygiene.py`: `4/4 PASS` (`EXIT=0`)
- `git diff --check`: `EXIT=0`
- `test_model_engine.sce`: **`435 passed, 0 failed`** (`+5`, `EXIT=0`, `19.15s`, `ERRBYTES=0`)
- `test_statistical_integrity_phase5.sce`: **`68 passed, 0 failed`** (`EXIT=0`, `27.18s`, `ERRBYTES=0`)
- `tools/verify_e2e_release.sce`: **`52 passed, 0 failed, 2 skipped`** (`EXIT=0`, `7.08s`, `ERRBYTES=0`)
- `test_explanation_engine.sce`: **`135 passed, 0 failed`** (`+3`, `EXIT=0`, `13.16s`)
- `test_gui_workflow.sce`: **`101 OK, 0 failed`** (`EXIT=0`, `32.33s`)
