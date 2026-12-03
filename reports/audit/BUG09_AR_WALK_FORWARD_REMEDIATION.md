# StockVision — BUG-09 Remediation: AR(p) / Walk-Forward Training-Size Alignment

**Repository:** `E:\Projects\StockVision`  
**Branch / Base Commit:** `main` @ `42b12b6`  
**Runtime:** Windows 11 64-bit, Scilab `2026.1.0` (`WScilex-cli.exe`)  
**Date:** 2026-12-02  
**Status:** Remediated & Verified (uncommitted working tree for independent Claude review)

---

## 1. Root Cause

The prior BUG-09 fix added `ar_train >= ar_lookback + 2` inside [`run_model`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/model_engine.sce#L1163) to block underdetermined OLS fits in `AR(p)`. However:

1. **Walk-forward mismatch:** [`walk_forward_all`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/model_engine.sce#L1406) computed its initial training cutoff using `min_train = max([round(0.4 * n), 40, ar_lookback + 30])`. Because `ar_lookback + 30 < 2 * ar_lookback + 2` for every lookback $p \ge 29$, Fold 1 passed `train_end(1) = min_train` to `run_model`, yielding `ar_train = min_train - p < p + 2`. Every `walk_forward_all` and `compare_models` call hard-failed at `p >= 29` on 120-bar datasets and at `p = 60` (`min_train = 120 < 122`) on 300-bar datasets.
2. **Legacy & direct callers bypassed:** [`fit_ar_at`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/model_engine.sce#L747) and legacy [`walk_forward_validate`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/model_engine.sce#L1498) did not enforce `ar_train >= p + 2` or validate invalid/NaN lookbacks or non-finite prices.
3. **Misleading error remedy:** On short series where $2p + 2 + \text{MIN\_TEST} > n$ (e.g., $n = 120, p = 60$) or inside train-share-independent `walk_forward_all`, the rejection message told users `"Raise the train share"`, which could never resolve the failure.
4. **GUI stale-validation hazard:** Inside [`gui_app.sce`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/gui_app.sce#L954-L1093), editing AR lookback without pressing Enter and running `Compare` / `Walk Forward` / `Run Analysis` could catch a failure while leaving a stale earlier `app_state.cmp` (`VALIDATED` label) intact, and clicking `Compare` with malformed strategy fields computed `app_state.cmp` before `adopt_selected_model_from_comparison()` raised (audit F-10).

---

## 2. Mathematical Derivation of Minimum Training Size

Let a chronological close series have length $n$ rows and autoregressive order $p \ge 2$ (`p = ar_lookback`, integer).

1. **AR($p$) Lag Windows & Fitted Parameters:**
   - Sample $i$ uses the $p$ preceding close prices $[\text{close}(i), \dots, \text{close}(i + p - 1)]$ to predict $\text{close}(i + p)$, giving $n - p$ total lag windows across rows $1 \dots n$.
   - `fit_ar_at` fits ordinary least squares on augmented matrix `X_train_aug = [ones(ar_train, 1), X_train]` of dimension:
     $$\text{ar\_train} \times k, \qquad k = p + 1 \text{ parameters (}p\text{ lag weights + }1\text{ intercept)}.$$
2. **Residual Degrees of Freedom & Non-Degenerate Prediction Intervals:**
   - Training residual degrees of freedom is $\text{df}_{\text{AR}} = \text{ar\_train} - (p + 1)$.
   - Requiring an overdetermined OLS system with $\text{df}_{\text{AR}} \ge 1$ (so non-constant series cannot force zero residuals or zero-width Student-$t$ prediction intervals):
     $$\text{ar\_train}_{\min} = (p + 1) + 1 = p + 2.$$
3. **Alignment to Calendar Training Cutoff (`split_cal`):**
   - In the common-window protocol (`1..split_cal` train, `split_cal+1..n` test), the first test target is `close(split_cal + 1)` (sample $i = \text{split\_cal} - p + 1$). Therefore all training targets falling inside `1..split_cal` number:
     $$\text{ar\_train} = \text{split\_cal} - p.$$
   - Note the exact initialization cost: $p$ initial rows form the first predictor vector and contribute 0 targets, while $p + 2$ subsequent rows provide training targets $\implies$ minimum calendar training rows:
     $$\text{split\_cal}_{\min,\text{AR}}(p) = p + (p + 2) = 2p + 2.$$
4. **Interaction with Test Horizon & Expanding Walk-Forward Folds:**
   - **Standalone `run_model` / `compare_models` single split:** Requires `n - split_cal >= MIN_TEST` (`MIN_TEST = 5`) and `fit_ar_at`'s sample pool `n - p >= 20`:
     $$n_{\min,\text{standalone}}(p) = \max(2p + 2 + 5,\; p + 20) = \max(2p + 7,\; p + 20),$$
     with valid split bounds $2p + 2 \le \text{split\_cal} \le n - 5$, yielding maximum feasible lookback $\lfloor (n - 7)/2 \rfloor$ for $n \ge 33$.
   - **Expanding Walk-Forward (`walk_forward_all`, `MIN_FOLD = 10`):**
     $$\text{min\_train} = \max\big(\text{round}(0.4 n),\; 40,\; p + 30,\; 2p + 2\big).$$
     For every fold $f \in \{1, \dots, n_{\text{used}}\}$:
     - `train_end(f) = min_train + (f - 1)*fold_size >= min_train >= 2p + 2` $\implies$ $\text{ar\_train}(f) \ge p + 2$ ($\text{df}_{\text{AR}}(f) \ge 1$).
     - `test_end(f) - train_end(f) >= MIN_FOLD = 10 >= MIN_TEST = 5`.
     - Truncated dataset length satisfies `test_end(f) - p >= min_train + 10 - p >= 31 > 20` for all $p \ge 2$.
     - Feasibility requires at least 1 fold: $n \ge \text{min\_train} + 10$ (maximum WF lookback $\min(n - 40,\; \lfloor(n - 12)/2\rfloor)$).

---

## 3. Exact Functions and Files Changed

| File | Function / Section | Exact Change |
| :--- | :--- | :--- |
| [`model_engine.sce`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/model_engine.sce#L726-L742) | `ar_training_requirements(p)` | New single-source helper validating whole-number finite $p \ge 2$ and returning $k = p+1$, $\text{min\_ar\_samples} = p+2$, $\text{min\_split\_cal} = 2p+2$. |
| [`model_engine.sce`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/model_engine.sce#L745-L772) | `fit_ar_at` | Enforces `ar_training_requirements(p)`, non-NaN/Inf price validation, and `split_idx >= p + 2` for direct callers. |
| [`model_engine.sce`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/model_engine.sce#L1163-L1232) | `run_model` | Validates impossible dataset length (`n < max(2p+7, p+20)`) with max feasible lookback & **zero** `"Raise the train share"` text; computes exact min train share (`ceil(100*(2p+2)/n)%`) when higher split is feasible. |
| [`model_engine.sce`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/model_engine.sce#L1372-L1379) | `compare_models` | Validates `ar_training_requirements(ar_lookback)` consistently upfront before model runs. |
| [`model_engine.sce`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/model_engine.sce#L1406-L1439) | `walk_forward_all` | Aligns `min_train = max([round(0.4 * n), 40, ar_lookback + 30, ar_req.min_split_cal])` and reports exact minimum rows + max WF lookback on `max_folds < 1` without advising train-share changes. |
| [`model_engine.sce`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/model_engine.sce#L1498-L1526) | `walk_forward_validate` | Legacy `AR` path enforces `ar_training_requirements(p)`, finite prices, and `min_train = max([20, round(n * 0.3), p + 2])`. |
| [`gui_app.sce`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/gui_app.sce#L954-L1093) | `on_run_analysis`, `ensure_comparison`, `on_compare`, `on_walk_forward` | Syncs un-committed `ed_lookback` edits before running, checks `read_params()` before `compare_models` when adopting analysis (resolving F-10), and clears stale `app_state.cmp`/`analysis` in `catch` so failed runs never leave stale `VALIDATED` status. |
| [`test_model_engine.sce`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/test_model_engine.sce#L1275-L1414) | `Test 23 (23a–23h)` | Added 47 independent deterministic assertions covering the full `(n, lb)` matrix, boundaries, independent brute-force OLS RMSE check, impossible-setup errors, extremes, constant/near-constant, and invalid lookback / NaN / Inf inputs. |
| [`test_gui_workflow.sce`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/test_gui_workflow.sce#L183-L231) | `Checks 4–6` | Added 7 GUI regression checks covering `n=300 AR(60)` Walk Forward, `n=120 AR(60)` rejection without stale `VALIDATED` or LR contamination, and F-10 upfront parameter check. |

---

## 4. Before vs. After Behavior

| Scenario | Baseline `42b12b6` | Pre-Remediation Tree | Remediated Tree |
| :--- | :--- | :--- | :--- |
| Underdetermined `run_model` (`split_cal = 2p+1`) | Accepted silently; `df` clamped to `1`, zero residuals, PI width $\approx 10^{-9}$ | Rejected (`ar_train < p+2`), but always blamed train share | Rejected (`df < 1` blocked); advises train share **only** if feasible, else max lookback / min rows |
| `walk_forward_all` / `compare_models` (`n=120, p=29..30` & `n=300, p=60..100`) | Ran underdetermined OLS in Fold 1 (`ar_train < p+2`) | Hard-failed inside Fold 1 blaming `"Raise the train share"` | **Succeeds cleanly**: `min_train = max(..., 2p+2)` ensures all 5 folds satisfy `ar_train >= p+2` |
| `n=120, p=60` (impossible AR) | `run_model` / `WF` ran underdetermined matrix | Hard-failed telling user to raise train share | Rejected cleanly with `"impossible on 120 row(s) ... max lookback 56"` (no train-share advice) |
| GUI invalid `AR(60)` on 120 bars after prior `AR(10)` `VALIDATED` | Old `VALIDATED` banner remained if `ed_lookback` edited without Enter | Same stale `VALIDATED` risk on error | Old `cmp` / `VALIDATED` cleared; LR single-model stays independent (`READY`) |

---

## 5. Regression Matrix Results (Deterministic Synthetic Series)

Executed in an isolated copy (`Scilab 2026.1.0`, zero network calls, zero repo pollution) inside [`Test 23`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/test_model_engine.sce#L1294-L1339):

| Dataset $n$ | AR $p$ | Split | Standalone `run_model` | `walk_forward_all` | `compare_models` | 95% PI (`ci_lo < np < ci_hi`) |
|---:|---:|---:|---|---|---|---|
| `120` | `10` | `0.80` (`96`) | **PASS** (`n_train=86`, `df=75`) | **PASS** (`min_train=48`, 5 folds) | **PASS** | **Valid, finite** |
| `120` | `28` | `0.80` (`96`) | **PASS** (`n_train=68`, `df=39`) | **PASS** (`min_train=58`, 5 folds) | **PASS** | **Valid, finite** |
| `120` | `29` | `0.80` (`96`) | **PASS** (`n_train=67`, `df=37`) | **PASS** (`min_train=60`, 5 folds) | **PASS** | **Valid, finite** |
| `120` | `30` | `0.80` (`96`) | **PASS** (`n_train=66`, `df=35`) | **PASS** (`min_train=62`, 5 folds) | **PASS** | **Valid, finite** |
| `300` | `30` | `0.80` (`240`) | **PASS** (`n_train=210`, `df=179`) | **PASS** (`min_train=120`, 5 folds) | **PASS** | **Valid, finite** |
| `300` | `60` | `0.80` (`240`) | **PASS** (`n_train=180`, `df=119`) | **PASS** (`min_train=122`, 5 folds) | **PASS** | **Valid, finite** |
| `300` | `100` | `0.80` (`240`) | **PASS** (`n_train=140`, `df=39`) | **PASS** (`min_train=202`, 5 folds) | **PASS** | **Valid, finite** |
| `300` | `120` | `0.85` (`255`) | **PASS** (`n_train=135`, `df=14`) | **PASS** (`min_train=242`, 5 folds) | **PASS** | **Valid, finite** |
| `300` | `120` | `0.80` (`240`) | **REJECT** (`ar_train=120 < 122`) | `n/a` (feasible independently) | **REJECT** (consistent) | Rejected cleanly |
| `120` | `60` | `0.80` (`96`) | **REJECT** (`min_rows=127`, no train-share advice) | **REJECT** (`min_rows=132`, no train-share advice) | **REJECT** (consistent) | Rejected cleanly |

Additional boundary & robustness checks verified in `Test 23b–23h`:
- Independent `[ones, X_tr] \ y_tr` RMSE match on exact minimum `n=120, p=20, split_cal=42` (`ar_train=22`, `df=1`): `< 1e-10` diff, non-degenerate PI.
- 1 observation below minimum rejected across `run_model` (`41`), `fit_ar_at` (`21`), and `walk_forward_validate` (`54` rows / `p=25` / 3 folds); 1 above (`43`, `df=2`) and minimum WF (`55` rows, `min_train=27`) pass.
- Walk-forward exact length boundary (`p=30`): `n=72` passes (`min_train=62`, 1 fold), `n=71` rejected cleanly without train-share advice.
- Horizon/split extremes: `MIN_TEST=5` (`split_cal=115` passes, `117` rejects), `p=56` standalone passes while `p=56` WF and `p=57` standalone reject cleanly.
- Invalid lookbacks (`0, 1, -5, 2.5, %nan, %inf`), `NaN`/`Inf` prices, and near-constant series (`1e-10` amplitude) all behave safely.

---

## 6. Baseline & Mutation Failure Comparison

- **Against Baseline `42b12b6` (`Test 23` run directly in isolated copy):** `32 passed, 15 failed` (baseline failed `(120, 29)`, `(120, 30)`, `(300, 60)`, `(300, 100)`, `(300, 120)` WF checks, rejected none of the underdetermined / `AR(120) @ 0.8` / `AR(60) @ 120` / `n=71` boundary cases properly, and emitted `empty matrix` warnings on `p=%nan`). Full `test_model_engine.sce` on `42b12b6` aborted at `22a`.
- **Against Pre-Remediation Tree (probe + mutation run in isolated copy):** `run_model` / `compare_models` / `walk_forward_all` immediately failed `(120, 29)`, `(120, 30)`, `(300, 60)`, `(300, 100)`, and `(300, 120)` (`UNCAUGHT[prebug09]: AR(29): only 30 training sample(s) for 30 parameters...`).
- **Against Remediated Tree:** `Test 23` passes **47 / 47** (`364 / 364` in `test_model_engine.sce`), `test_gui_workflow.sce` passes **68 / 68**.

---

## 7. Full Verification Results (Isolated Working Copy, Scilab `2026.1.0`)

Every suite ran after the final edit inside `$env:TEMP\sv_verify_final\fixed` (byte-identical working copy excluding `.git` and private `config/market_data_config.json`):

| Suite / Gate | Exact Command (`CWD = .../01_Source_Code/scilab_gui_app`) | Passed | Failed | Skipped | Exit Code |
| :--- | :--- | :---: | :---: | :---: | :---: |
| Core Engine | `WScilex-cli.exe -nb -f test_model_engine.sce` | 364 | 0 | — | 0 |
| Market Data Adapter | `WScilex-cli.exe -nb -f test_market_data_adapter.sce` | 96 | 0 | — | 0 |
| GUI Workflow | `WScilex-cli.exe -nb -f test_gui_workflow.sce` | 68 | 0 | — | 0 |
| Phase 2 Ridge | `WScilex-cli.exe -nb -f test_forecasting_phase2.sce` | 93 | 0 | — | 0 |
| Explanation Engine | `WScilex-cli.exe -nb -f test_explanation_engine.sce` | 87 | 0 | — | 0 |
| Phase 5 Stat Integrity | `WScilex-cli.exe -nb -f test_statistical_integrity_phase5.sce` | 54 | 0 | — | 0 |
| **CORE UNIT TOTAL** | **6 core suites** | **762** | **0** | **—** | **0** |
| Reproducible Benchmark | `WScilex-cli.exe -nb -f run_reproducible_benchmark.sce` | 95 | 0 | 0 | 0 |
| No-Cache Benchmark | `WScilex-cli.exe -nb -f tools/test_benchmark_nocache.sce` | 91 | 0 | 0 | 0 |
| E2E Gate (Cached) | `WScilex-cli.exe -nb -f tools/verify_e2e_release.sce` | 54 | 0 | 0 | 0 |
| E2E Gate (Clean-Room) | `STOCKVISION_NO_CACHE=1; WScilex-cli.exe -nb -f tools/verify_e2e_release.sce` | 52 | 0 | 2 | 0 |
| Claude Audit `repro_engine` | `WScilex-cli.exe -nb -f .../harness/drive.sce` (`SV_SCRIPT=repro_engine.sce`) | 128 | 4 *(F-6 BUG-04)* | 2 *(no `SV_REAL_BOM`)* | 0 |
| Claude Audit `repro_gui` | `WScilex-cli.exe -nb -f .../harness/drive.sce` (`SV_SCRIPT=repro_gui.sce`) | 82 | 1 *(F-2 curl key)* | — | 0 |

---

## 8. Remaining Limitations

1. **Strict collinearity in `AR(p)` (`matrix is close to singular` warning):** On near-linear or smooth synthetic series with large lag orders (e.g., `tech_growth_stock.csv` at `p = 60`), OLS can exhibit high condition numbers (`rcond ~ 1e-8`) even when $\text{df}_{\text{AR}} \ge 1$; `Ridge` remains recommended for strongly collinear high-dimensional lag sets.
2. **Comparison all-or-nothing coupling:** Consistent with StockVision's shared-window ranking contract (`Rank_Models`), `compare_models` still requires all models in the comparison (including `AR(p)`) to be feasible at `split_cal` and `min_train`, rejecting cleanly rather than silently omitting AR.
3. **Other non-BUG-09 audit items intentionally out of scope:** Claude audit F-2 (Gemini `curl.exe` `?key=`), F-3/F-4 (hermetic default paths & earlier tests), F-6 (raw errors on scalar `values`/`status` JSON shapes), F-11/F-12/F-13 remain deferred per stop-condition rules.

---

## 9. Final Git Status & Confirmations

- **Branch / HEAD:** `main` @ `42b12b6`
- **Modified tracked files:** `01_Source_Code/scilab_gui_app/{explanation_engine.sce,gui_app.sce,market_data_adapter.sce,model_engine.sce,test_explanation_engine.sce,test_gui_workflow.sce,test_market_data_adapter.sce,test_model_engine.sce}`, `06_Sample_Outputs/benchmarks/benchmark_report.txt`
- **Untracked files:** `ANTIGRAVITY_STOCKVISION_*.md`, `CLAUDE_STOCKVISION_NEXT_BACKLOG.md`, `CURRENT_STATUS.md`, `NEXT_TASK.md`, `reports/`
- **Staged (`git diff --cached --name-only`):** **Empty (nothing staged)**
- **Confirmed:** Nothing was staged, committed, pushed, or deployed; historical commit `42b12b6` and all unrelated files/caches/configs were preserved untouched.
