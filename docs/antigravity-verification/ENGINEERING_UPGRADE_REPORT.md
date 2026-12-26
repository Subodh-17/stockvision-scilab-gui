# Engineering Upgrade Report (`audit/antigravity-excellence`)

**Date:** 2026-12-26  
**Branch:** `audit/antigravity-excellence` (branched off `7b60895`; `fix/engineering-excellence` preserved untouched at `7b60895`)  
**Policy:** Minimal, surgical fixes only for confirmed defects; zero refactoring bloat; no push/merge.

## 1. Changes Applied

| File | Change | Reason |
|---|---|---|
| `01_Source_Code/scilab_gui_app/model_engine.sce` | In `compute_metrics`: set `m.theil_u2 = %inf` when `rmse_naive <= 1e-12` and `m.rmse >= 1e-12` (and `~isnan(m.rmse)`). | Fixes AG-1 (flat-series losing model left `theil_u2 = %nan`). |
| `01_Source_Code/scilab_gui_app/model_engine.sce` | In `generate_signal`: track `has_u2 = (argn(2) >= 5)` and suppress to `"NO SIGNAL"` when `has_u2 & (isnan(theil_u2) | theil_u2 >= 1)`. Preserves 4-arg threshold-only mode. | Fixes AG-2 (explicit `%nan` skill failed open to `BUY`/`SELL`). |
| `01_Source_Code/scilab_gui_app/explanation_engine.sce` | Show suppression reason when `snap.active_signal == "NO SIGNAL"`; replace prescriptive `"defensive positioning or HOLD/SELL"` and `"adopt a conservative HOLD strategy"` with neutral `NO SIGNAL` / walk-forward comparison guidance. | Fixes AG-4 (truthful, consistent offline explanation). |
| `01_Source_Code/scilab_gui_app/gui_app.sce` | Match `"NO SIGNAL"` explicitly in `Signal:` colour parser (amber bold `#b45309`). Update `on_about()` to drop stale `"lagged backtest"` and `"Mode A/B"` wording. | Fixes AG-5 and AG-6. |
| `01_Source_Code/scilab_gui_app/MANUAL_TEST_CHECKLIST.md` | Sync Shots 01–09 to exact steps in `tools/capture_screens.sce` and update platform note from `Scilab 2024.0.0, Linux` to `Scilab 2026.1.0, Windows`. | Fixes AG-3. |
| `01_Source_Code/scilab_gui_app/test_model_engine.sce` | Added 5 regression assertions: explicit `%nan` -> `NO SIGNAL`, `%inf` -> `NO SIGNAL`, `0` -> `BUY`, flat-series losing `theil_u2 == +Inf`, and flat-series losing signal -> `NO SIGNAL`. | Regression coverage for AG-1 & AG-2. |
| `01_Source_Code/scilab_gui_app/test_explanation_engine.sce` | Added 3 regression assertions checking `NO SIGNAL` suppression text and absence of prescriptive `HOLD/SELL` / `HOLD strategy` advice. | Regression coverage for AG-4. |

## 2. Post-Fix Verification Matrix (`STOCKVISION_NO_CACHE=1`)

| Suite / Check | Exit | Time | Result | Delta vs `7b60895` |
|---|---|---|---|---|
| `tools/verify_static_hygiene.py` | `0` | ~2s | 4/4 PASS | Same |
| `git diff --check` | `0` | <1s | PASS | Same |
| `test_model_engine.sce` | `0` | `19.15s` | **435 passed, 0 failed** | **+5 assertions** |
| `test_statistical_integrity_phase5.sce` | `0` | `27.18s` | **68 passed, 0 failed** | Same |
| `tools/verify_e2e_release.sce` | `0` | `7.08s` | **52 passed, 0 failed, 2 skipped** | Same |
| `test_explanation_engine.sce` | `0` | `13.16s` | **135 passed, 0 failed** | **+3 assertions** |
| `test_gui_workflow.sce` | `0` | `32.33s` | **101 OK, 0 failed** | Same |

*(Unchanged suites verified at `7b60895`: `test_market_data_adapter.sce` 188/0, `tools/test_benchmark_nocache.sce` 91/0, `test_forecasting_phase2.sce` 93/0, `repro_engine.sce` 132/0, `repro_gui.sce` 85/0.)*

**Total post-fix checks:** `1,163` CI assertions passed (`+8`, `0` failed, `2` skipped) + `217` harness checks passed (`0` failed) = **`1,380` passing checks**.

## 3. Intentionally Not Changed

- **`02_Documentation/StockVision_README.pdf`:** Regenerating requires the original Chromium HTML/CSS template to preserve visual fidelity; documented as AG-7 for the next release PDF rebuild.
- **File decomposition (`model_engine.sce`, `gui_app.sce`, `explanation_engine.sce`):** No functional defect stems from file length; refactoring would create unnecessary merge risk.
- **Same-close fill in `run_backtest`:** Changing to next-open fill requires adding `open` prices into `run_model` result structs and regenerating all outputs/benchmarks; currently disclosed honestly across README, `Assumptions` tab, and `on_about()`.
- **`06_Sample_Outputs/benchmarks/` & `03_Demo_Video/`:** Depend on live market data / manual recording; already disclosed in `README.md`.
