# StockVision — BUG-09 Statistical Robustness Follow-Up Report

**Repository:** `E:\Projects\StockVision`  
**Branch / Base Commit:** `main` @ `42b12b6`  
**Runtime:** Windows 11 64-bit, Scilab `2026.1.0` (`WScilex-cli.exe`)  
**Follow-Up Date:** 2026-12-03  
**Prerequisite Audit:** [`reports/audit/CLAUDE_INDEPENDENT_REVIEW_BUG09.md`](file:///E:/Projects/StockVision/reports/audit/CLAUDE_INDEPENDENT_REVIEW_BUG09.md)  

---

## 1. Executive Summary

Following Claude's independent review of the initial BUG-09 fix (`CLAUDE_INDEPENDENT_REVIEW_BUG09.md`), this follow-up resolves **N-1** (statistical adequacy margin & Fold-1 RMSE distortion) along with secondary defects **N-2** (rank-deficiency detection/reporting), **N-3** (`min_req_samples` caller-scope leak), **N-4** (stale `VALIDATED` badge on uncommitted `ed_folds` edit), **F-10** (`Compare` / `Walk Forward` blocked by unused strategy boxes), **N-6a..d** (error wording & complex/fractional `p`), **N-8** (`n_folds` validation), **N-7** (unbundled assertions & regression-safe GUI checks), and fatal test-suite `WScilex-cli` prompt hangs (`error()` before `exit(1)`).

A **two-tier AR($p$) adequacy model** now separates **mathematical feasibility** ($\text{df} \ge 1$) for exploratory standalone `run_model` / `fit_ar_at` fits from **statistical reliability** ($\text{df} \ge \max(10, \lceil 0.25(p+1) \rceil)$) enforced before `walk_forward_all`, `compare_models`, or `VALIDATED` ranking.

---

## 2. Phase 1 — Quantitative Diagnosis of N-1 (Before Follow-Up)

Using the identical deterministic random-walk generators (`RW120` seed `12345`, `RW300` seed `777`) and all three 300-bar sample CSVs (`tech_growth_stock.csv`, `blue_chip_stock.csv`, `volatile_stock.csv`), we measured every walk-forward fold under the prior `df >= 1` rule (`min_train = max(0.4n, 40, p+30, 2p+2)`):

| Series ($n, p, \text{split}$) | Fold 1 (`ar_tr / k / df`) | Fold 1 RMSE (`sum_share%`) | Fold 1 95% PI Width | Folds 2..5 Mean RMSE | AR Mean WF RMSE | AR Rank (`pos/4`) |
|---|---|---:|---:|---:|---:|---|
| `RW120` ($120, 28, 0.80$) | `30 / 29 / 1` ($t=12.71$) | `12.3251` (**82.8%**) | `124.70` | `0.6420` | `2.9786` | `3.50` (`4/4`) |
| `RW120` ($120, 29, 0.80$) | `31 / 30 / 1` ($t=12.71$) | `26.0017` (**90.2%**) | `62.15` | `0.7077` | `5.7665` | `3.50` (`4/4`) |
| `RW120` ($120, 30, 0.80$) | `32 / 31 / 1` ($t=12.71$) | `1.2127` (`29.3%`) | `500.21` | `0.7322` | `0.8283` | `3.50` (`4/4`) |
| `RW120` ($120, 35, 0.80$) | `37 / 36 / 1` ($t=12.71$) | `6.9995` (**75.9%**) | `159.44` | `0.7411` | `2.3057` | `3.50` (`4/4`) |
| `RW300` ($300, 60, 0.80$) | `62 / 61 / 1` ($t=12.71$) | `1.4850` (`30.9%`) | `106.85` | `0.8292` | `0.9604` | `3.17` (`3/4`) |
| `RW300` ($300, 100, 0.80$) | `102 / 101 / 1` ($t=12.71$) | `20.1506` (**83.4%**) | `819.62` | `1.0049` | `4.8340` | `3.50` (`4/4`) |
| `RW300` ($300, 120, 0.85$) | `122 / 121 / 1` ($t=12.71$) | `48.7892` (**90.3%**) | `676.30` | `1.3172` | `10.8116` | `3.50` (`4/4`) |
| `TECH` ($300, 60, 0.80$) | `62 / 61 / 1` ($t=12.71$) | `8.4452` (`35.3%`) | `668.35` | `3.8637` | `4.7800` | `3.83` (`4/4`) |
| `BLUE` ($300, 60, 0.80$) | `62 / 61 / 1` ($t=12.71$) | `9.7094` (`44.8%`) | **`9,586.91`** | `2.9932` | `4.3364` | `3.33` (`4/4`) |
| `VOL` ($300, 60, 0.80$) | `62 / 61 / 1` ($t=12.71$) | `24.6468` (`53.2%`) | `386.81` | `5.4274` | `9.2713` | `3.00` (`3/4`) |

### Policy Comparison Evaluated Across All Benchmark Series

We compared five residual-df constraints inside `walk_forward_all`:
1. **`df >= 1` (Previous):** Leaves Fold 1 at $t_{0.975,1} = 12.706$ ($+548\%$ vs Gaussian $1.96$) and relative SD of $s^2$ equal to $\sqrt{2/\text{df}} = 141\%$; Fold 1 contributes up to **90.3%** of total WF RMSE and produces `PI_w = 9,586.91` on `BLUE`.
2. **`df >= 10` (Flat floor only):** Stabilizes low-$p$ series (`RW120 p=28..35`: `PI_w` drops from `62..500` to `4.1..4.9`), but at large $p = 60$ the sample-to-parameter ratio is still only $71/61 = 1.16$, yielding **higher Fold-1 instability** on `RW300 p=60` (`f1_RMSE = 4.218`, $4.57\times$ Folds 2–5 vs $1.79\times$ earlier) and `BLUE p=60` (`f1_RMSE = 11.452`, `4.18x`).
3. **`df >= max(10, ceil(0.25 * (p + 1)))` (Selected Tier-2 Policy):**
   - **Statistical basis:**
     - **Tail control:** $\text{df} \ge 10 \implies t_{0.975,\text{df}} \le 2.228$ ($+13.7\%$ over $1.96$).
     - **Scale stability:** $\text{RSD}(\hat{\sigma}^2) = \sqrt{2/\text{df}} \le 44.7\%$ ($\le 25.4\%$ at $p=120$).
     - **Overfitting & average leverage bound:** Ensures $n_{\text{ar}} / k \ge 1.25$ so mean hat-matrix leverage $\bar{h} = k / n_{\text{ar}} \le 0.80$ even at $p = 60\text{–}120$.
   - Eliminates the ad-hoc `p + 30` WF heuristic cleanly (retaining only the 40-row minimum initial window `MIN_INIT_FLOOR = 40`).
   - Preserves bit-for-bit parity on all existing $p \le 14$ benchmarks (`min_split_cal_reliable <= 39 <= 40`).
4. **`df >= max(15, ceil(0.50*(p+1)))` or `df >= p + 1`:** Excessively conservative on `n = 300`; rejects `AR(100)` (`k=101`) or `AR(120)` (`k=121`) outright (`min_train + 10 = 312..372 > 300`).

---

## 3. Phase 2 — Two-Tier Statistical Adequacy Policy

Inside [`ar_training_requirements`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/model_engine.sce#L726-L756):
- **Tier 1 (Mathematical Feasibility — `fit_ar_at` & exploratory `run_model`):**
  $$\text{df} \ge 1 \iff \text{ar\_train} \ge p + 2 \iff \text{split\_cal} \ge 2p + 2.$$
  Preserves standalone feasibility boundaries (`n=30, p=10 -> df=3/5`) and adds `r.is_statistically_reliable` + `LOW df` warning metadata whenever $1 \le \text{df} < \text{min\_df\_reliable}$.
- **Tier 2 (Statistical Reliability — `walk_forward_all`, `compare_models`, `walk_forward_validate("AR")`, and `VALIDATED` status):**
  $$\text{min\_df}_{\text{reliable}}(p) = \max\big(10,\; \lceil 0.25 \cdot (p + 1) \rceil\big),$$
  $$\text{min\_split\_cal}_{\text{reliable}}(p) = 2p + 1 + \text{min\_df}_{\text{reliable}}(p),$$
  $$\text{min\_train}_{\text{WF}} = \max\big([\text{round}(0.4 n),\; 40,\; \text{min\_split\_cal}_{\text{reliable}}(p)]\big).$$
  - `compare_models` checks the AR outer split against `min_split_cal_reliable`, refusing to manufacture a `VALIDATED` ranking on `df < min_df_reliable` (explicitly guiding users to standalone **Run Analysis** for exploratory `df >= 1` fits when feasible, or raising share / lowering lookback / loading more rows).
  - Expanding folds guarantee `train_end(f) >= min_train_WF`, `test >= 10`, and monotonically increasing `df(f) >= min_df_reliable` with zero test leakage.

---

## 4. Before / After Fold-1 & Interval Behavior (Observed)

| Configuration | Before `min_train / nu / f1_df` | After `min_train / nu / f1_df` | Before `f1_RMSE (share)` | After `f1_RMSE (share)` | Before `PI_w` | After `PI_w` | Mean WF RMSE (Before $\to$ After) |
|---|---|---|---|---|---|---|---|
| `RW120` (`120, 28, 0.80`) | `58 / 5 / 1` | `67 / 5 / 10` | `12.325` (`82.8%`) | `0.671` (`22.3%`) | `124.70` | `4.95` | `2.9786` $\to$ `0.6012` |
| `RW120` (`120, 29, 0.80`) | `60 / 5 / 1` | `69 / 5 / 10` | `26.002` (`90.2%`) | `0.690` (`22.6%`) | `62.15` | `4.94` | `5.7665` $\to$ `0.6109` |
| `RW120` (`120, 30, 0.80`) | `62 / 5 / 1` | `71 / 4 / 10` | `1.213` (`29.3%`) | `1.084` (`36.3%`) | `500.21` | `4.86` | `0.8283` $\to$ `0.7471` |
| `RW120` (`120, 35, 0.80`) | `72 / 4 / 1` | `81 / 3 / 10` | `7.000` (`75.9%`) | `0.632` (`29.3%`) | `159.44` | `4.12` | `2.3057` $\to$ `0.7197` |
| `RW300` (`300, 60, 0.80`) | `122 / 5 / 1` | `137 / 5 / 16` | `1.485` (`30.9%`) | `2.196` (`35.1%`) | `106.85` | `13.33` | `0.9604` $\to$ `1.2531` |
| `RW300` (`300, 100, 0.80`) | `202 / 5 / 1` | `227 / 5 / 26` | `20.151` (`83.4%`) | `1.449` (`33.1%`) | `819.62` | `6.02` | `4.8340` $\to$ `0.8753` |
| `RW300` (`300, 120, 0.91*`) | `242 / 5 / 1` | `272 / 2 / 31` | `48.789` (`90.3%`) | `0.983` (`54.4%`) | `676.30` | `5.26` | `10.8116` $\to$ `0.9037` |
| `TECH` (`300, 60, 0.80`) | `122 / 5 / 1` | `137 / 5 / 16` | `8.445` (`35.3%`) | `4.100` (`21.0%`) | `668.35` | `21.53` | `4.7800` $\to$ `3.9084` |
| `BLUE` (`300, 60, 0.80`) | `122 / 5 / 1` | `137 / 5 / 16` | `9.709` (`44.8%`) | `7.718` (`41.1%`) | **`9,586.91`** | **`18.22`** | `4.3364` $\to$ `3.7538` |
| `VOL` (`300, 60, 0.80`) | `122 / 5 / 1` | `137 / 5 / 16` | `24.647` (`53.2%`) | `3.518` (`13.2%`) | `386.81` | `23.83` | `9.2713` $\to$ `5.3382` |

\*Note on `RW300 (300, 120)`: At `sr = 0.85` (`split_cal = 255`, `df = 14`), standalone `run_model` still succeeds (`is_statistically_reliable = %f`, `LOW df` warning), whereas `compare_models` enforces `min_df_reliable = 31` (`split >= 0.91`, `split_cal = 273`, `test = 27 >= 5`). Rank impact: removing Fold-1 collapse eliminated the `3–37x` RMSE bias across `TECH`, `BLUE`, `VOL`, and `RW`; on `RW300 p=100` & `VOL p=60`, AR still ranks accurately (`4/4` and `3/4`) without extreme Fold-1 distortion.

---

## 5. Exact Secondary Fixes & Changed Files

- **[`model_engine.sce`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/model_engine.sce):**
  - `ar_training_requirements` (lines 726–756): Two-tier policy, explicit complex guard (**N-6d**), full-precision float print on fractional `p` (**N-6c**).
  - `fit_ar_at` (lines 816–825): Rank detection `rank(X_train_aug)` + `is_rank_deficient`, `is_degenerate_pi`, `is_statistically_reliable` (**N-2**).
  - `run_model` (lines 1242–1320): Notes `>95% slider cap` when `min_pct > 95` (**N-6b**); attaches rank/adequacy flags.
  - `compare_models` (lines 1380–1424) & `walk_forward_all` (lines 1427–1470): Enforces Tier 2 (`min_df_reliable`), fixes `n < 50` 40-row floor hint (**N-6a**).
  - `walk_forward_validate` (lines 1559–1596): Explicit `min_req_samples = 20` on LR eliminating caller-scope leak (**N-3**), validates `n_folds` integer $\ge 1$ (**N-8**), enforces Tier 2 `min_ar_reliable` for AR.
  - `format_model_results` (lines 2058–2074): Surfaces explicit `DEGENERATE -- rank-deficient design` (**N-2**) and `LOW df` adequacy notes.
- **[`gui_app.sce`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/gui_app.sce):**
  - `on_run_analysis` & `ensure_comparison` (lines 954–1012): Invalidates `cmp` on uncommitted `ed_folds` edits (**N-4**).
  - `adopt_selected_model_from_comparison`, `on_compare`, `on_walk_forward` (lines 1015–1077): Decouples `Compare` / `Walk Forward` from unused strategy boxes via display fallback `{buy: 0.5, sell: -0.5}` (**F-10**).
- **All 6 Core Test Suites (Non-Hanging Exit Fix & N-7 Strengthening):**
  - Replaced `error(...)` before/without `exit(1)` with `mprintf` + `exit(1)` in [`test_model_engine.sce`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/test_model_engine.sce), [`test_gui_workflow.sce`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/test_gui_workflow.sce), [`test_market_data_adapter.sce`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/test_market_data_adapter.sce), [`test_forecasting_phase2.sce`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/test_forecasting_phase2.sce), [`test_explanation_engine.sce`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/test_explanation_engine.sce), [`test_statistical_integrity_phase5.sce`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/test_statistical_integrity_phase5.sce).
  - Verified forced assertion failure inside `test_model_engine.sce` exits directly with exit code `1` (`390 passed, 1 failed`) without hanging at the `WScilex-cli` prompt.
  - Replaced `Test 23` low-order sinusoid generator (which our new `N-2` check flagged as rank-deficient for $p \ge 6$!) with deterministic full-rank LCG random walks, unbundled assertions (`23a–23i`, **73 checks**), added fold-level df/test/PI + independent OLS RMSE checks (`< 1e-8`), N-2/N-3/N-6/N-8 assertions, and regression-safe `if has(...)` GUI guards (**N-4**, **F-10**, +2 checks $\to$ **70 checks** in `test_gui_workflow.sce`).

---

## 6. Verification, Mutation & Permanent Harness Results (Isolated Copies)

### 6.1 Suite & Benchmark Totals (All Direct `WScilex-cli.exe -nb -f`, Exit Code `0`)

| Suite / Gate | Passed | Failed | Skipped | Exit Code |
|---|---:|---:|---:|---:|
| `test_model_engine.sce` | **390** | 0 | — | **0** |
| `test_market_data_adapter.sce` | **96** | 0 | — | **0** |
| `test_gui_workflow.sce` | **70** | 0 | — | **0** |
| `test_forecasting_phase2.sce` | **93** | 0 | — | **0** |
| `test_explanation_engine.sce` | **87** | 0 | — | **0** |
| `test_statistical_integrity_phase5.sce` | **54** | 0 | — | **0** |
| **Core Unit Total** | **790** | **0** | — | **All 0** |
| `run_reproducible_benchmark.sce` (cached) | **95** | 0 | 0 | **0** |
| `tools/test_benchmark_nocache.sce` | **91** | 0 | 0 | **0** |
| `tools/verify_e2e_release.sce` (cached) | **54** | 0 | 0 | **0** |
| `tools/verify_e2e_release.sce` (`STOCKVISION_NO_CACHE=1`) | **52** | 0 | **2** | **0** |

### 6.2 Mutation Discrimination (`Test 23` Standalone)
- **Current tree:** **73 passed, 0 failed** (exit `0`)
- **Baseline `42b12b6`:** **Exit `3`** via `drive.sce` (`Unknown field : is_statistically_reliable` + fails N-1/N-2/N-3/N-6/N-8 checks)
- **Previous `df >= 1` implementation (`prev_df1`):** **53 passed, 20 failed** (exit `1`) — caught every Tier-2 boundary, low-df warning, WF `n=80/81`, `p=60@120` `147`-row floor, and `walk_forward_validate(AR)` `min_train` requirement.

### 6.3 Permanent Harness Results (`reports/audit/harness/` Unmodified, External Logs)
- `repro_engine.sce`: `128 passed / 4 failed` (exit `0`; same pre-existing F-6 BUG-04 residue, 2 BOM skipped cleanly without `SV_REAL_BOM`).
- `repro_gui.sce`: `82 passed / 1 failed` (exit `0`; only pre-existing F-2 Gemini key in curl argv).
- `b09_lev.sce`: Relative PI width error $\le 9.15 \times 10^{-11}$ across all 8 cases.
- `dupcol.sce`: 4 / 4 duplicate CSV headers rejected cleanly.
- `b09_gui.sce`: `22 passed / 3 failed` (exit `0`) — **N-4 (`S2`) now PASSES**; the 3 differences reflect intentional policy changes (`S5a`, `S5b` now pass Compare/WF cleanly because F-10 is fixed; `S6` expects old `min_train=122` vs new `137`).
- `b09_probe.sce`: `243 passed / 24 failed` (exit `0`) — **N-3 (`legacy WFV`) now PASSES**; the 24 failures in the frozen probe are the expected policy assertions that hardcoded old `df=1` `min_train` values (`58, 60, 62, 122, 202, 242`) and `max_wf_lb = 54` (`min_split_cal_reliable` shifts reliable WF cutoffs to `67, 69, 71, 137, 227, 272` and `max_wf_lb = 48`).

---

## 7. Unresolved Risks & Git Status

- **Unresolved Risks (Intentional Scope Boundaries):**
  1. **F-2 (P2):** Gemini API key in `curl.exe` command line & URL query string inside [`explanation_engine.sce`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/explanation_engine.sce) (deferred to Milestone #1: native `http_post` migration).
  2. **F-6 (P3):** Raw Scilab errors in `market_data_adapter.sce` when JSON `values`/`status`/`message` arrive with non-object/non-string scalar types.
  3. **N-5 (P3):** `compare_models` remains all-or-nothing across all models so shared-window rankings cannot compare mixed sample populations.
  4. **F-3/F-4 / F-14 / N-9:** Non-hermetic repo benchmark output paths and near-zero variance Ridge z-score blow-up remain tracked separately.
- **Git Confirmation:** Branch `main` @ `42b12b6`; **nothing staged (`git diff --cached --name-only` is empty), nothing committed, nothing pushed, nothing deployed.**
