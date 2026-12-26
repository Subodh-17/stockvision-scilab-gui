# Regression and Security Report

**Date:** 2026-12-26  
**Scope:** `7fab087..7b60895` plus Antigravity fixes on `audit/antigravity-excellence`

## 1. Security Posture (Re-verified)

| Check | Status | Evidence |
|---|---|---|
| Static security & secret hygiene (`verify_static_hygiene.py`) | **PASS** | Example configs, header auth & secret scan, Scilab function balance, docs/path scan all passed (`EXIT=0`) before and after fixes |
| Header-only API auth (Twelve Data & Google Gemini) | **PASS** | `test_market_data_adapter.sce` (188/0), `test_explanation_engine.sce` (135/0), `test_gui_workflow.sce` (101 OK / 0 fail) |
| Redirect blocking & HTTPS host allowlist | **PASS** | 302 redirect blocked in GUI & unit suites; loopback rejected unless explicit test flag |
| Zero unintended network calls in harness | **PASS** | `repro_gui.sce` confirmed `0` `http_get`/`http_post` calls |
| Key masking | **PASS** | Single-pass masking verified across 401 and HTTP 200 paths in `test_gui_workflow.sce` and `test_explanation_engine.sce` |
| No secrets tracked / exposed | **PASS** | Verified via `verify_static_hygiene.py` |
| Competition branding scan | **PASS** | 0 hits in active code/docs/PDFs; 5 historical hits quarantined in `reports/history/` |

## 2. Regressions & Defects Found

| ID | Severity | Introduced/Missed By | Location | Description | Status |
|---|---|---|---|---|---|
| AG-1 | **P2** | Missed (`be4c6a6`) | `model_engine.sce:524-533` | On a flat series (`rmse_naive <= 1e-12`) with `m.rmse >= 1e-12`, `compute_metrics` left `m.theil_u2 = %nan` instead of `%inf`, allowing a losing model to emit `BUY`/`SELL`. | **FIXED** + regression test |
| AG-2 | **P2** | Missed (`be4c6a6`) | `model_engine.sce:1740-1755` | Calling 5-arg `generate_signal(..., %nan)` evaluated `%nan >= 1` as `%f` and emitted `BUY`/`SELL` instead of failing closed to `"NO SIGNAL"`. | **FIXED** + regression test |
| AG-3 | **P2** | Introduced (`fa99d7a`) | `MANUAL_TEST_CHECKLIST.md:101-112` | Screenshot checklist contradicted `capture_screens.sce` on Shots 01, 03 (`messy_demo_data_quality.csv` vs `Volatile`), 06, 07, 08, and 09, and still listed `Scilab 2024.0.0, Linux`. | **FIXED** |
| AG-4 | **P2** | Missed (`be4c6a6`) | `explanation_engine.sce:727,756-758,945-946` | Offline briefing displayed raw BUY/SELL thresholds on `NO SIGNAL`, retained `"Risk mitigation suggests defensive positioning or HOLD/SELL."`, and advised `"adopt a conservative HOLD strategy"`. | **FIXED** + regression test |
| AG-5 | **P2** | Missed (`be4c6a6`) | `gui_app.sce:1338-1341` | `on_about()` still said `"lagged backtest vs buy & hold"` and `"Mode A / Mode B"`. | **FIXED** |
| AG-6 | **P3** | Missed (`be4c6a6`) | `gui_app.sce:150-156` | `Signal:` colour parser matched `words(2) == "NO"` via fallback `else` instead of explicitly matching `"NO SIGNAL"`. | **FIXED** |
| AG-7 | **P2** | Introduced (`fa99d7a`) | `02_Documentation/StockVision_README.pdf` | Regenerated before `fa99d7a` edited `README.md:90`; PDF still says screenshots are older than the current version. | **OPEN** (avoided overwriting formatted Chromium PDF without source HTML template) |
| AG-8 | **P3** | Pre-existing / `be4c6a6` | `06_Sample_Outputs/sample_outputs.txt:75`, `outputs/*.csv` | Line 75 says `"frictionless execution at the daily close"` despite applied fees/slippage; `outputs/*.csv` use CRLF while `06_Sample_Outputs/*.csv` use LF (identical content after newline normalization). | **OPEN** (cosmetic) |
| AG-9 | **P3** | Timing (`debaa63` vs `7b60895`) | `docs/engineering-quality/*.md` | Claude's reports reference `fa99d7a`, omit `7b60895`, omit assertion counts, and report exit code 16 for `test_model_engine.sce` (exited 0 here). | **OPEN** (historical snapshot preserved untouched) |

## 3. Sample File & Whitespace Integrity (`7b60895`)

- `06_Sample_Outputs/*.{csv,txt}`: **0 lines with trailing whitespace**.
- Parity with `01_Source_Code/scilab_gui_app/outputs/`:
  - `sample_outputs.txt` & `sample_comparison.txt`: **byte-for-byte identical**.
  - All 4 CSVs (`sample_backtest.csv`, `sample_prediction.csv`, `sample_prediction_exponential_smoothing.csv`, `sample_prediction_mock_aapl.csv`): **identical after CRLF→LF normalization** (CRLF in `outputs/`, LF in `06_Sample_Outputs/`).
- `git diff --check 7fab087..7b60895`: **exit 0**.

## 4. Residual Risks

1. Live authenticated calls to Twelve Data and Google Gemini remain untested (mock/loopback only).
2. `06_Sample_Outputs/benchmarks/` and `03_Demo_Video/` predate the latest engine (disclosed in `README.md`).
3. Same-close execution assumption in `run_backtest` is optimistic (disclosed in `README.md`, `Assumptions` tab, `on_about()`, and `// shortcut:` comment).
4. `test_forecasting_phase2.sce` exits with Windows `WScilex.exe` shutdown code `10000` despite printing `93 passed, 0 failed`.
5. No formal hypothesis test (e.g., Diebold-Mariano) is run on the ~60-day test window.
