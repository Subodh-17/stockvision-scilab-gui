# Claude Change Audit (`7fab087..7b60895`)

**Audited Commits:**
1. `be4c6a6` — `fix(backtest): trade the day the forecast is for; no signal from a model that loses to naive` (55 files, +382/-579)
2. `fa99d7a` — `docs: match the screenshot checklist and README to the current screenshots` (3 files, +9/-9)
3. `debaa63` — `docs: add the engineering quality reports` (7 files, +274/-0)
4. `7b60895` — `fix(samples): write the sample files without trailing spaces` (5 files, +52/-52)

## 1. Per-Commit & File Classification

| Commit / Area | Files | Classification | Verdict |
|---|---|---|---|
| `be4c6a6` backtest loop | `model_engine.sce` (`run_backtest`, `format_assumptions`, `format_analytical_interpretation`), `gui_app.sce` (`draw_equity_chart`) | **Valid Fix** | Mathematically sound, zero lookahead bias, zero off-by-one error. Removed `bt.exec_lag_days` cleanly (no remaining code references). |
| `be4c6a6` losing-model suppression | `model_engine.sce` (`generate_signal`, `format_model_results`, `build_report_struct`), `gui_app.sce` (`make_signal`), `explanation_engine.sce` (`ee_build_snapshot`) | **Partial Fix (bug missed)** | Correct for finite `theil_u2 >= 1`, but fails open to `BUY`/`SELL` when `theil_u2` is `%nan` (flat-series losing model or explicit 5-arg `%nan`). Fixed on `audit/antigravity-excellence`. |
| `be4c6a6` Explanation tab rename | `gui_app.sce`, `explanation_engine.sce`, `test_explanation_engine.sce` | **Valid Fix (incomplete copy)** | Tab renamed to `Explanation`; offline text still failed to explain `NO SIGNAL`, retained `"defensive positioning or HOLD/SELL"`, and `gui_app.sce:1338` `on_about()` kept `"lagged backtest"` and `"Mode A/B"`. Fixed. |
| `be4c6a6` tests | `test_model_engine.sce`, `test_statistical_integrity_phase5.sce`, `test_explanation_engine.sce` | **Valid Tests** | Strong hand-calculated & perfect-forecast regression tests. Missing flat-series losing-model and explicit `%nan` skill tests (added). |
| `be4c6a6` sample outputs & screenshots | `06_Sample_Outputs/*`, `01_Source_Code/scilab_gui_app/outputs/*`, `05_GUI_Screenshots/*.png` | **Valid Regen** | Verified visually (`01`, `03`, `04`, `05`, `09`). Content matches across both output dirs (CSV line endings differ: CRLF vs LF). Minor text: `sample_outputs.txt:75` still says `"frictionless execution"`. |
| `be4c6a6` PDFs & doc sources | `02_Documentation/*.pdf`, `02_Documentation/source/*.md`, `04_Problem_Statement/*.pdf`, `03_Demo_Video/DEMO_VIDEO_SCRIPT_V2.md` | **Valid Regen** | Rebuilt 2026-12-25 18:22 UTC with Chromium Skia/PDF m159; 0 branding hits, 0 LaTeX leaks, calibrated ranges reflected. |
| `be4c6a6` README & history quarantine | `README.md`, `reports/history/*`, `reports/audit/*`, `tools/verify_static_hygiene.py`, `CHANGELOG.md` | **Valid Cleanup** | `README.md` rewritten clearly; 10 phase reports + 5 old screenshots moved to `reports/history/` with blunt warning banner; `CURRENT_STATUS.md` dropped from `strict_machine_docs`. |
| `fa99d7a` checklist & README | `MANUAL_TEST_CHECKLIST.md`, `tools/capture_screens.sce`, `README.md` | **Defective Doc Change** | **Checklist contradicted `capture_screens.sce` on 6 of 9 shots** (Shot 03 wrongly claimed `messy_demo_data_quality.csv`; Shots 01, 06, 07, 08, 09 inaccurate) and kept `Scilab 2024.0.0, Linux`. Also updated `README.md:90` without regenerating `StockVision_README.pdf`. Checklist fixed; PDF drift documented. |
| `debaa63` engineering quality reports | `docs/engineering-quality/*.md` (7 files) | **Minor Accuracy Gaps** | Honest tone, mostly accurate numbers; however pinned at `fa99d7a` (missed `7b60895`), omitted exact assertion counts, misreported `test_model_engine.sce` exit code `16` (exited `0` in our run), and missed the bugs listed above. |
| `7b60895` trailing spaces | `generate_sample_outputs.sce`, `sample_outputs.txt`, `sample_comparison.txt` (both copies) | **Valid Hygiene Fix** | `stripblanks(..., %f, 1)` eliminates trailing spaces so `git diff --check` passes CI cleanly. Verified zero numeric changes and zero trailing spaces across `06_Sample_Outputs/`. |

## 2. Deep Mathematical Audit — Backtest Timing (`be4c6a6`)

Loop inspected in `01_Source_Code/scilab_gui_app/model_engine.sce:1850-1879`:
```scilab
for i = 2:n
    prev_price = y_actual(i-1);
    pct = (y_pred(i) - prev_price) / prev_price * 100;
    if pct >= buy_threshold & ~in_position then
        cost_amt = strategy_value(i-1) * cost_frac;
        strategy_value(i-1) = strategy_value(i-1) - cost_amt;
        ...
        entry_price = prev_price; entry_idx = i - 1;
    elseif pct <= sell_threshold & in_position then
        cost_amt = strategy_value(i-1) * cost_frac;
        strategy_value(i-1) = strategy_value(i-1) - cost_amt;
        ...
        g = (prev_price - entry_price) / entry_price;
        trade_net = [trade_net; (1 + g) * (1 - cost_frac)^2 - 1];
        trade_entry = [trade_entry; entry_idx]; trade_exit = [trade_exit; i - 1];
    end
    day_factor = y_actual(i) / prev_price;
    buyhold_value(i) = buyhold_value(i-1) * day_factor;
    strategy_value(i) = strategy_value(i-1);
    if in_position then
        strategy_value(i) = strategy_value(i) * day_factor;
        position(i) = 1;
    end
end
```

- **Target alignment:** `y_pred(i)` predicts `y_actual(i)` using data through `i-1`. Decision uses only `y_pred(i)` and `y_actual(i-1)`, fills at close `i-1`, and earns `y_actual(i) / y_actual(i-1)`. **Exact — zero off-by-one error.**
- **Lookahead bias:** `y_actual(i)` is never read before the trade decision. Independent perturbation probe (`pv2(50) = pv(50) * 1.5`) confirmed `position(1:50)` is identical. **Zero lookahead bias.**
- **Transaction costs & slippage:** Verified `BT_COSTS_ERR = 0.000e+00`, `COSTS_PAID = 30.68605` (exact match to hand formula), `trade_net = 0.02910500` matching `(105/100) * 0.99^2 - 1`.
- **Perfect forecast invariant:** On `volatile_stock.csv`, `abs(bt_perf.strategy_final - 10000 * prod(max(1, pv(2:$)./pv(1:$-1)))) = 1.164e-10`, `max_drawdown_pct = 0.000000`.
- **Chart marker alignment (`gui_app.sce:456-457`):** `next = [pos(2:$); pos($)]; buys = find(next == 1 & pos == 0); sells = find(next == 0 & pos == 1);` places `^` at `entry_idx = i-1` and `v` at `exit_idx = i-1`. Verified across single round-trip, always-BUY, last-day BUY, and re-entry scenarios.
- **Minor documented nuance (non-blocking):** When a trade executes on day 1 (`i = 2`), cost is deducted from `strategy_value(1)` (matching `buyhold_value(1)`), so day-1 entry cost is included in `annualized_return_pct` and `strategy_return_pct` but excluded from `equity_stats`'s `dr(1)` and `max_drawdown_pct`. For entry on day `k > 1`, entry cost *is* reflected in `dr(k-1)` and `max_drawdown_pct`.
- **Backtest vs live signal:** `run_backtest` intentionally does **not** gate past trades using full-test `theil_u2`, because doing so would introduce lookahead bias (peeking at full test RMSE before trading day 2).

## 3. Losing-Model Signal Suppression Audit (`be4c6a6`)

- At `7b60895`:
  - `theil_u2 = 1.0` -> `NO SIGNAL` (PASS)
  - `theil_u2 = 1.02` -> `NO SIGNAL` (PASS)
  - `theil_u2 = %inf` -> `NO SIGNAL` (PASS)
  - `theil_u2 = 0.9` -> `BUY`/`SELL` (PASS)
  - 4-arg call (no `theil_u2`) -> thresholds decide (PASS, documented behavior)
  - **Flat series where `rmse_naive <= 1e-12` and `m.rmse > 0`:** `compute_metrics` left `m.theil_u2 = %nan` -> `generate_signal` evaluated `%nan >= 1` as `%f` -> **emitted `BUY`** (BUG, fixed!)
  - **Explicit 5-arg `generate_signal(..., %nan)`:** evaluated `%nan >= 1` as `%f` -> **emitted `BUY`** (BUG, fixed!)
- **GUI colours (`01_Main_Analysis_Screen.png`, `09_Final_Dashboard.png`):** `Signal: NO SIGNAL (no better than the naive guess)` renders **amber bold (`#b45309`)**; `Naive RMSE: ... -> does NOT beat naive` renders **red bold (`#c52222`)**. (Pre-fix code matched `words(2) == "NO"` accidentally falling into `else`; fixed to match `"NO SIGNAL"` explicitly.)

## 4. Phase E Minor Doc Drift Check

- **`README.md` test counts:** Claude removed stale hardcoded counts rather than letting them drift (good).
- **`CURRENT_STATUS.md`:** Moved to `reports/history/CURRENT_STATUS.md` with warning banner and removed from `strict_machine_docs` in `verify_static_hygiene.py`.
- **Remaining minor doc drift:** `02_Documentation/StockVision_README.pdf` still predates `fa99d7a`'s 1-sentence edit to `README.md:90`; `06_Sample_Outputs/sample_outputs.txt:75` still says `"frictionless execution at the daily close"`; `docs/engineering-quality/*.md` predates `7b60895`.
