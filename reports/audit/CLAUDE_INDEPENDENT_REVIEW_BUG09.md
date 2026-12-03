# StockVision: Independent Review of the BUG-09 AR(p) Remediation

**Reviewer:** Claude (independent audit; no code was changed)
**Date:** 2026-12-03
**Subject:** Antigravity's `reports/audit/BUG09_AR_WALK_FORWARD_REMEDIATION.md` and the working-tree changes behind it
**Runtime:** Windows 11, Scilab 2026.1.0 (`WScilex-cli.exe -nb -f`), with a try/catch driver (`reports/audit/harness/drive.sce`)
**Isolation:** All runs used copies in a scratch directory, made without `.git` and without `config/market_data_config.json`. No network call was possible: the GUI probes shadow `host`, `http_get` and `http_post`, and the copies contain no key.

---

## 1. Executive verdict

**BUG-09 can be closed: PASS WITH LIMITATIONS.** No P0 or P1 defect was found. The earlier regression F-1 (Compare and Walk Forward hard-failing for p ≥ 29 at n = 120 and for p = 60 at n = 300) is fixed. The mathematics is exact. Two sweeps (§4.5, §5.3) confirm the feasibility rules and the fold construction with no mismatches.

| Claim | Verdict | Evidence |
|---|---|---|
| k = p + 1 parameters | **PASS** | Design `[1, close(t−p..t−1)]`. The independent raw-price OLS matches to ≤ 1e-10 (§4.2). |
| df = ar_train − (p+1) ≥ 1 is sufficient | **PASS WITH LIMITATIONS** | Enough to exclude under-determination. It is **not** enough for full rank (constant, linear or quadratic series give zero-width PIs) and **not** enough for adequacy (df = 1 gives t = 12.71 and PI widths of 50 to 3,795 on prices near 110). See N-1 and N-2. |
| Calendar conversion split_cal ≥ 2p + 2 | **PASS** | Exact. Exhaustive sweep (§4.5): 7,375 (n, p) configurations, 0 mismatches. At split_cal = 2p+2, df is exactly 1 every time; at 2p+1 it is always rejected. |
| MIN_TEST = 5 and n − p ≥ 20 | **PASS** | Read directly from `run_model` and `fit_ar_at`. Both boundaries were exercised. |
| Standalone minimum n ≥ max(2p+7, p+20) | **PASS (necessary and sufficient)** | §4.5. Boundary runs at n_min − 1, n_min and n_min + 1 for p = 2, 10, 13, 14, 20, 30, 56. |
| Same requirements at every entry point | **PASS WITH LIMITATIONS** | All five AR entry points call `ar_training_requirements`. Legacy `walk_forward_validate` reads a caller-scope variable (N-3) and accepts `n_folds` = 0, 2.5 or NaN (N-8, pre-existing). |
| Walk-forward: every fold valid | **PASS** | 305 configurations, 1,205 folds inspected. Each matrix fold was refit independently and its RMSE matched to ≤ 1e-12 (§5). |
| Walk-forward: no unnecessary rejection | **PASS WITH LIMITATIONS** | The 2p+2 term is tight. The pre-existing 40-row floor and the p+30 margin still reject some datasets that would work mathematically (§5.4). |
| Reproduction matrix (8 configurations) | **PASS** | §6. |
| GUI state management | **PASS WITH LIMITATIONS** | The stale-VALIDATED-after-failure bug is fixed. A stale fold count is not (N-4). |
| F-10 resolved | **PARTIAL (genuine fix of the defect, coupling retained)** | Hidden `cmp` state is gone. With no analysis loaded, Compare is still blocked by invalid strategy fields (§7.3). |
| New regression tests | **PASS WITH LIMITATIONS** | They catch F-1 and the off-by-one at 2p+2. 26 of 47 Test 23 assertions also pass on both older trees, and GUI checks 4 and 5 crash instead of failing on a regression (§8). |
| Permanent harness | **PASS WITH LIMITATIONS** | Reproduces Antigravity's counts exactly. Default log location and skip reporting are weak (§9). |
| Full suites | **PASS** | 762 / 762 core, 95, 91, 54, and 52 + 2 skipped. All exit 0 (§10). |

---

## 2. Repository state

| Item | Observed |
|---|---|
| Branch | `main` |
| HEAD | `42b12b6` (`42b12b63b39685b8e2264e6712652d279697d874`) |
| Staged | nothing |
| Modified (tracked) | `01_Source_Code/scilab_gui_app/{explanation_engine, gui_app, market_data_adapter, model_engine, test_explanation_engine, test_gui_workflow, test_market_data_adapter, test_model_engine}.sce`, and `06_Sample_Outputs/benchmarks/benchmark_report.txt` |
| Untracked | `ANTIGRAVITY_STOCKVISION_{FIX_REPORT, FULL_AUDIT, STABILITY_ASSESSMENT}.md`, `CLAUDE_STOCKVISION_NEXT_BACKLOG.md`, `CURRENT_STATUS.md`, `NEXT_TASK.md`, `reports/audit/{BUG09_AR_WALK_FORWARD_REMEDIATION.md, CLAUDE_INDEPENDENT_REVIEW_BUG01_BUG11.md}`, and `reports/audit/harness/*` (7 files) |

**What changed since my BUG-01..11 review.** I compared SHA-1 hashes against the manifest I saved at the end of that review. Only these files differ:

- `model_engine.sce`: `5e46d5ee` → `920bc86f`
- `gui_app.sce`: `2d112258` → `70886a89`
- `test_model_engine.sce`: `b6f21ec2` → `422a056a`
- `test_gui_workflow.sce`: `c28df82c` → `dba72d91`
- `CURRENT_STATUS.md`: rewritten
- `reports/audit/BUG09_AR_WALK_FORWARD_REMEDIATION.md`: new

These are unchanged: `explanation_engine.sce`, `market_data_adapter.sce`, their two test files, `benchmark_report.txt`, all six `cache/market_data/*.json`, both `outputs/exports/*` files, `config/market_data_config.json` (hash only, content not read), and all 7 harness files.

**BUG-09 diff.** Against the saved pre-remediation tree (`git diff --no-index --numstat`):

- `model_engine.sce`: +77/−9 (one new function and 7 hunks)
- `gui_app.sce`: +27/−2 (4 hunks)
- `test_model_engine.sce`: +141/−0
- `test_gui_workflow.sce`: +47/−0

Every hunk is BUG-09-related. Nothing else in either source file changed. The engine and GUI harness checks for the earlier fixes give identical PASS/FAIL results to my previous run; the only differences are the six longer BUG-09 rejection messages. **The BUG-01 to BUG-11 changes are intact.**

The implementation report's file and function table matches the diff. Its technical inaccuracies are listed in §11, item N-10.

---

## 3. Files and functions reviewed

`01_Source_Code/scilab_gui_app/model_engine.sce`:

- `student_t_crit` (678)
- `ar_training_requirements` (726)
- `fit_ar_at` (745–820): guards at 751–769; `df_ar` at 808; `rcond`/`inv`/`pinv` at 814
- `fit_ar_model` (822)
- `evaluate_ar_model` (828)
- `predict_next_ar` (843)
- `run_model` (1162): AR pre-check at 1170–1187; split and MIN_TEST checks; AR branch at 1223–1236
- `compare_models` (1374)
- `walk_forward_all` (1418): `min_train` at 1438; fold loop 1458–1472
- `walk_forward_validate` (1500): `exists()` fallback at 1529; `min_train` at 1531
- `walk_forward_validate_es`
- `wf_pack`
- `load_dataset_impl`: header check, for duplicate columns

`gui_app.sce`:

- `read_params` (185)
- `read_model_params` (210)
- `refresh_results` (611)
- `refresh_comparison`
- `invalidate` (721)
- `on_model_changed`
- `on_slider_moved`
- `on_model_params_changed` (912)
- `on_run_analysis` (954)
- `ensure_comparison` (991)
- `adopt_selected_model_from_comparison` (1008)
- `on_compare` (1027)
- `on_walk_forward` (1054)
- split slider definition (1428, range 0.50–0.95)

Other files:

- **Tests:** `test_model_engine.sce` Test 23 (lines 1275–1414); `test_gui_workflow.sce` checks 4–6 (183–229)
- **Explanation engine:** `explanation_engine.sce` line 949 (Gemini URL)
- **Harness:** all 7 files in `reports/audit/harness/`

---

## 4. Mathematical derivation and conclusion

### 4.1 Derivation from the code

**Indexing.** Sample i (i = 1..n−p) has regressors `close(i..i+p−1)` and target `close(i+p)`. In `run_model` the training targets are the calendar rows p+1..split_cal. That gives **ar_train = split_cal − p** samples. The first test target is `close(split_cal+1)`, so the AR test window equals the common window `split_cal+1..n`. The code checks this length explicitly.

**Parameters.** `X_train_aug = [ones, X_train]` has p+1 columns, so **k = p + 1**. Min–max scaling (training range only) is an affine map of every column plus the target. OLS with an intercept is equivariant under such maps, so fitted values, residuals, df and leverage are unchanged. I confirmed this numerically: raw-price OLS vs the model gives RMSE differences ≤ 7e-11 and next-price differences ≤ 1e-10.

**Residual df.** df = ar_train − (p+1). Requiring df ≥ 1 gives ar_train ≥ p+2 and therefore split_cal ≥ 2p+2.

**Other constraints:**

- n − split_cal ≥ MIN_TEST = 5 (`run_model`)
- n − p ≥ 20 (`fit_ar_at`)
- split_idx < n − p, which is implied by split_cal < n

**Feasibility.** Some split exists exactly when 2p+2 ≤ n−5 and n−p ≥ 20, that is **n ≥ max(2p+7, p+20)**. The largest feasible lookback is min(⌊(n−7)/2⌋, n−20), which equals ⌊(n−7)/2⌋ for n ≥ 33. This matches the code's hint.

### 4.2 Prediction interval

- s² = SSR/df
- h = x₀ᵀ(XᵀX)⁻¹x₀ on the scaled design (`inv`, or `pinv` when rcond ≤ 1e-12)
- PI = ŷ ± t₀.₉₇₅,df · s·√(1+h)

For each matrix configuration I compared this against a QR-based reference (`h = ‖R⁻ᵀx₀‖²`) at df = 1, 2 and 119. The relative width error was ≤ 9e-11, even at rcond(XᵀX) = 1.5e-9 for AR(120). Scilab prints a "matrix is close to singular" warning in that case, but the result is still accurate. The interval is correctly computed.

> My first reference used `pinv` on raw-price normal equations and disagreed at df ≤ 2. That error was in my reference, not the code; the QR reference settles it.

### 4.3 Is df ≥ 1 sufficient?

- **For being well-defined: yes.** It rules out the baseline failure mode, where a square or under-determined system gave zero residuals and a PI of width about 1e-9.
- **For rank: no.** The guard counts samples, not rank. Probe results:

  | Series | p | Design rank / columns | Reported df | PI width |
  |---|---|---|---|---|
  | Constant 50 | 10 | 1 / 11 | 75 | 0 |
  | Exact linear | 10 | 2 / 11 | 75 | 5.7e-14 |
  | Exact quadratic | 10 | 3 / 11 | 75 | 5.7e-14 |
  | 1e-12-slope near-constant | 10 | 1 / 11 | 75 | 0 |

  The report says df ≥ 1 means "non-constant series cannot force zero residuals or zero-width PI". The linear and quadratic rows contradict that. This is pre-existing and does not occur with real market data (N-2).
- **For statistical adequacy: no.** At df = 1, t = 12.706. Standalone PI widths at split_cal = 2p+2 were 129.7 (AR10, n=120), 115.4 (AR28), 50.7 (AR29), 329 (AR30), 379 (AR30, n=300), 3,795 (AR60), 1,544 (AR100) and 796 (AR120), on prices near 100–115. Several lower bounds are negative. These intervals are mathematically valid and practically useless (N-1).

### 4.4 Consistency across entry points

| Entry point | Uses `ar_training_requirements` | Finite-price check | Sample guard |
|---|---|---|---|
| `fit_ar_at` | yes | yes | split_idx ≥ p+2; n−p ≥ 20 |
| `fit_ar_model` | via `fit_ar_at` | via `fit_ar_at` | via `fit_ar_at` |
| `run_model` (AR) | yes | yes | n ≥ max(2p+7, p+20); ar_train ≥ p+2 |
| `compare_models` | yes (up front) | via `run_model` | via `run_model` and `walk_forward_all` |
| `walk_forward_all` | yes | via `run_model` | min_train ≥ 2p+2 |
| `walk_forward_validate` (AR) | yes | yes | n−p ≥ p+2+n_folds; min_train ≥ p+2 (samples) |

Results for 16 invalid lookbacks (0, 1, −5, 2.5, 10+1e-9, NaN, ±Inf, `[]`, `[10 20]`, `"10"`, `%t`, `10+0i`, `10+1i`, `int8(10)`, 1e6):

- **All five AR entry points reject every one.** The rejection is clean, except that complex lookbacks produce raw Scilab errors (`max: Wrong type…`, `Complex comparison not supported`), and 10+1e-9 is reported as "(got 10)".
- **Baseline and pre-remediation trees:** `walk_forward_validate` accepted 0, 1, 2.5, 10+1e-9 and NaN, and `fit_ar_at` accepted 2.5, 10+1e-9 and NaN. Those are the genuinely new guards.
- **NaN/±Inf** in close at rows 1, 50 or 120 is rejected by all four AR functions in every tree, but now with an explicit message.

### 4.5 Exhaustive standalone sweep

For n = 22..140 and p = 2..min(75, n), on a deterministic LCG random walk, I ran `run_model` at split_cal = n−5, at 2p+2 and at 2p+1.

**Result:** 7,375 configurations, **0 mismatches** with n ≥ max(2p+7, p+20), and df = 1 at split_cal = 2p+2 in every case. The formula is **necessary and sufficient**.

---

## 5. Walk-forward fold-by-fold evidence

### 5.1 Construction

```
min_train  = max(round(0.4n), 40, p+30, 2p+2)
max_folds  = floor((n − min_train)/10)
fold_size  = floor((n − min_train)/n_used)          (>= 10)
train_end(f) = min_train + (f−1)·fold_size
test_end(f)  = train_end(f) + fold_size   (last fold = n)
```

Each fold runs `run_model(slice_data(data, test_end(f)), …, train_end(f), …)`. Inside a fold:

- n_fold = test_end ≥ min_train + 10 ≥ max(2p+12, p+40), so the standalone check holds.
- ar_train = train_end − p ≥ p+2, so df ≥ 1.
- The test window is ≥ 10 rows, which exceeds MIN_TEST.
- n_fold − p ≥ 40 > 20.

`train_end` increases strictly with f, so if fold 1 is valid, every later fold is too. The 2p+2 term is not merely an outer-split condition: it is the floor of `train_end(1)`, which the probe confirmed fold by fold.

### 5.2 Folds for the reproduction matrix (5 folds requested, current tree)

Notation: fold = calendar train rows 1..T, test rows T+1..E. ar_train = T − p, k = p+1, df = ar_train − k. The horizon is 1-step-ahead.

- **AR RMSE** is from `walk_forward_all`.
- **"Indep"** is my own raw-price OLS on rows 1..E only. It matched every fold to ≤ 1e-12, which confirms no leakage.
- **All PIs were finite**, with ci_lo < ŷ < ci_hi.

| n, p | min_train | Fold: train / test / ar_train / df / t / AR RMSE |
|---|---|---|
| 120, 10 | 48 | 1..48 / 49–62 / 38 / 27 / 2.05 / 0.534 · …62 / 63–76 / 52 / 41 · …76 / 77–90 / 66 / 55 · …90 / 91–104 / 80 / 69 · …104 / 105–120 / 94 / 83 / 0.532 |
| 120, 28 | 58 | **1..58 / 59–70 / 30 / 1 / 12.71 / 12.33** · …70 / 71–82 / 42 / 13 / 0.73 · …82 / 54 / 25 · …94 / 66 / 37 · …106 / 107–120 / 78 / 49 / 0.64 |
| 120, 29 | 60 | **1..60 / 61–72 / 31 / 1 / 12.71 / 26.00** · …72 / 43 / 13 / 0.98 · …84 / 55 / 25 · …96 / 67 / 37 · …108 / 109–120 / 79 / 49 / 0.65 |
| 120, 30 | 62 | **1..62 / 63–73 / 32 / 1 / 12.71 / 1.21** · …73 / 43 / 12 · …84 / 54 / 23 · …95 / 65 / 34 · …106 / 107–120 / 76 / 45 / 0.66 |
| 300, 30 | 120 | 1..120 / 121–156 / 90 / 59 / 2.00 / 0.65 · … · …264 / 265–300 / 234 / 203 / 0.46 |
| 300, 60 | 122 | **1..122 / 123–157 / 62 / 1 / 12.71 / 1.49** · …157 / 97 / 36 · …192 / 132 / 71 · …227 / 167 / 106 · …262 / 263–300 / 202 / 141 / 0.57 |
| 300, 100 | 202 | **1..202 / 203–221 / 102 / 1 / 12.71 / 20.15** · …221 / 121 / 20 · …240 / 140 / 39 · …259 / 159 / 58 · …278 / 279–300 / 178 / 77 / 0.69 |
| 300, 120 | 242 | **1..242 / 243–253 / 122 / 1 / 12.71 / 48.79** · …253 / 133 / 12 · …264 / 144 / 23 · …275 / 155 / 34 · …286 / 287–300 / 166 / 45 / 0.82 |

With 10 folds requested, the same invariants held (for example, AR30 at n=120 used 5 folds and AR60 at n=300 used 10).

**What this means.** For every p ≥ 28, fold 1 is fitted with exactly one residual degree of freedom. At p = 28 this comes from the p+30 term; at p ≥ 29 it comes from the new 2p+2 term. That fold's out-of-sample RMSE is 10–80× the other folds and dominates the AR walk-forward mean that feeds the ranking:

| Configuration | Mean AR walk-forward RMSE | Mean without fold 1 |
|---|---|---|
| AR29, n=120 | 5.77 | 0.71 |
| AR100, n=300 | 4.83 | 1.01 |
| AR120, n=300 | 10.81 | 1.32 |

This is not an off-by-one error and not under-determination. It is a design consequence of choosing df ≥ 1 as the only adequacy margin (N-1).

### 5.3 Exhaustive walk-forward sweep

Configurations: n ∈ {50, 60, 71, 72, 90, 120, 150, 200, 300}, every p from 2 to max_wf_lb+3 for n ≤ 150, and a stride with the full boundary band for larger n. 10 folds were requested each time.

**Result:** 305 configurations, 1,205 folds. **0 feasibility mismatches** with n − min_train ≥ 10. **0 invalid folds**: in every fold df ≥ 1, test ≥ 10, test_end − p ≥ 20, train_end strictly increases, the last fold ends at n, and the RMSE is finite. There is no off-by-one: the expected `min_train` values (48, 58, 60, 62, 120, 122, 202, 242) match exactly, so 2p+1 or 2p+3 would both be detected.

### 5.4 Unnecessary rejection

The 2p+2 term binds only when p ≥ 29, and there it is exact. The binding constraint becomes n ≥ 2p+12, and max_wf_lb = min(n−40, ⌊(n−12)/2⌋) is correct for n ≥ 50.

The 40-row floor and the p+30 margin are pre-existing heuristics that are stricter than the mathematics:

- At n = 55, p = 20, a 42-row first fold with 13 test rows would work, but it is rejected.
- **For n < 50, walk-forward is impossible for every lookback.** The message is then misleading. At n = 45, p = 3, it says "requires ≥ 8 initial training rows … max lookback for walk-forward on 45 rows is 5", even though lb = 3 is already ≤ 5. A 45-row CSV passes the loader's 30-row minimum, so this is reachable (N-6a).

### 5.5 Legacy `walk_forward_validate`

Here `min_train = max(20, round(0.3(n−p)), p+2)` counts **samples**, not calendar rows, and folds split the sample index. Results for 5 folds on the matrix:

| Configuration | min_train (samples) | Minimum fold df | Test sizes |
|---|---|---|---|
| AR10, n=120 | 33 | 22 | 15/15/15/15/17 |
| AR28, n=120 | 30 | 1 | 12/12/12/12/14 |
| AR30, n=120 | 32 | 1 | 11/11/11/11/14 |
| AR100, n=300 | 102 | 1 | 19/19/19/19/22 |
| AR120, n=300 | 122 | 1 | 11/11/11/11/14 |

Every fold has df ≥ 1, matching the reported formula. Remaining gaps:

- The initial row-count guard (n_data ≥ 2p+2+n_folds) only guarantees one test sample per fold.
- `n_folds` = 0, 2.5 and NaN are accepted and return empty or NaN results (N-8, pre-existing).
- The `exists()` fallback is a scope leak (N-3).

---

## 6. Reproduction matrix

Data was deterministic: an LCG random walk with drift (seed 12345 for n=120, 777 for n=300), independent of the repo's sinusoid generator.

- **SA:** `run_model` on its own.
- **CMP:** `compare_models`, run with both 4 and 5 models.
- **WF:** `walk_forward_all`.

| n, p | Theory: n_min / min split (share) / WF min_train | SA at 0.80: n_train, df, PI width | SA at 2p+1 / 2p+2 / n−5 / n−4 | CMP at 0.50 / 0.80 / 0.95 | WF 5 / 10 folds |
|---|---|---|---|---|---|
| 120, 10 | 30 / 22 (18.3 %) / 48 | 86, 75, 2.03 | reject / df=1, w=129.7 / df=94 / reject | OK / OK / OK | 5 / 7 folds OK |
| 120, 28 | 63 / 58 (48.3 %) / 58 | 68, 39, 2.73 | reject / df=1, w=115.4 / OK / reject | OK / OK / OK | OK / OK |
| 120, 29 | 65 / 60 (50.0 %) / 60 | 67, 37, 2.75 | reject / df=1, w=50.7 / OK / reject | OK (AR RMSE 16.06 at df=1) / OK / OK | OK / OK |
| 120, 30 | 67 / 62 (51.7 %) / 62 | 66, 35, 2.81 | reject / df=1, w=329 / OK / reject | **reject** (split 60 < 62, "≥ 52 % train share") / OK / OK | OK / 5 folds |
| 300, 30 | 67 / 62 (20.7 %) / 120 | 210, 179, 2.01 | reject / df=1, w=379 / OK / reject | OK / OK / OK | OK / 10 folds |
| 300, 60 | 127 / 122 (40.7 %) / 122 | 180, 119, 2.41 | reject / df=1, w=3,795 / OK / reject | OK / OK / OK | OK / 10 folds |
| 300, 100 | 207 / 202 (67.3 %) / 202 | 140, 39, 5.13 | reject / df=1, w=1,544 / OK / reject | **reject** (≥ 68 %) / OK / OK | OK / 9 folds |
| 300, 120 | 247 / 242 (80.7 %) / 242 | **reject** (ar_train 120 < 122, "≥ 81 %") | reject / df=1, w=796 / OK / reject | **reject** / **reject** / OK | OK / 5 folds |

All 16 outcome-vs-theory checks for CMP and all WF checks pass. Each rejection is a clean error that names the binding constraint; none crashed or produced a "VALIDATED" result. Every accepted run matches the independent OLS for RMSE, next price and PI width.

Cases outside the matrix:

| Case | Result |
|---|---|
| n_min − 1 / n_min / n_min + 1, for p = 2, 10, 13, 14, 20, 30, 56 | Infeasible / feasible / feasible in every case. The "impossible" message gives the correct maximum lookback (for example "max lookback for 118 rows is 55"). |
| AR(60) at n=120 | `run_model`: "impossible on 120 row(s) … needs at least 127 … max lookback for 120 rows is 56", with no train-share advice. `walk_forward_all`: "needs at least 132 rows". |
| Horizon / MIN_TEST | split_cal = n−5 is accepted and n−4 is rejected ("test window has only 4 rows"). The forecast is always 1-step-ahead from the last p closes. |
| Train shares 0.50 and 0.95 | See the CMP columns above. |
| Other models with an infeasible AR lookback (lb = 60 or 200 at n=120) | `run_model` for NAIVE, LR, ES and RIDGE all succeed. `compare_models` fails entirely (N-5). |
| Constant, near-constant, linear, quadratic series | Standalone and walk-forward run without NaN. PIs are degenerate (§4.3). |
| NaN / ±Inf in close | Rejected by every AR entry point. |

---

## 7. GUI and state management

`b09_gui.sce` drives the real callbacks with the network stubbed. Results: **current 24 passed / 1 failed; pre-remediation 9 failed, then crashed at S6; baseline 12 passed / 13 failed.** There were 0 `host()` or `http_*` calls.

| Scenario | Current | Pre-remediation | Baseline |
|---|---|---|---|
| S1: lookback edited without Enter (10 → 20), then Run Analysis after an AR(10) Compare | The comparison is dropped and AR(20) shows READY | Old AR(10) comparison stays **VALIDATED** next to the AR(20) analysis | Same as pre-remediation |
| S2: fold count edited without Enter (5 → 3), then Run Analysis | **Comparison built with 5 folds stays VALIDATED**, `app_state.n_folds = 3` (N-4) | Same | Same |
| S3: AR(60) on 120 rows via Run Analysis, Compare and Walk Forward | Each clears its state and shows "…failed: AR(60): impossible…" | Stale `cmp` and VALIDATED survive | Underdetermined results are accepted |
| S4: LR, ES or Ridge with lb = 60 on 120 rows | Single-model Run Analysis works. Compare fails and the analysis stays READY, not VALIDATED. | Failed Compare leaves `cmp` = T and **VALIDATED = T** (stale) | Fails |
| S5a/b: no analysis and an invalid Buy box, then Compare or Walk Forward | Fails before `compare_models`. `cmp` empty, panel says "No comparison yet." | Hidden `cmp` (F-10) | Fails |
| S5c: analysis present and an invalid Buy box, then Compare | Runs. Panel and state agree. | Same | Same |
| S6: AR(60) on a 300-row CSV | n_train 180 and df 119. Walk Forward: min_train 122, 5 folds, VALIDATED. Model switching LR/ES/AR/LR/AR keeps the model-independent comparison. Repeated runs are deterministic with one window. Ridge switch drops the 4-model `cmp`; 5-model Compare succeeds. | Walk Forward fails, then the probe crashed | Fails |
| S7: lookback "abc", "2.5" or "61" | Rejected by `read_model_params` (range 2–60). `cmp` cleared on Compare. | Not reached (the probe crashed at S6) | Rejected, but the failed Compare leaves the old AR(60) `cmp` **VALIDATED** |

### 7.1 `ed_lookback` synchronisation

This is **fixed** for lookback in `on_run_analysis` and `ensure_comparison`. A changed lookback triggers `invalidate("all")` before any run. The same sync assigns `n_folds` **without** invalidating the comparison (N-4, pre-existing; the report claims only lookback sync).

### 7.2 Clearing state after a failure

`on_run_analysis` clears analysis, naive, signal, bt and AI state. `on_compare` and `on_walk_forward` clear `cmp` and AI state. A failure can no longer leave an old VALIDATED label: S3 and S4 pass now and fail on the older trees.

Invalid AR settings cannot contaminate valid LR or Ridge results, but they do **block** comparison and validation of those models (N-5). The implementation report acknowledges this as all-or-nothing coupling.

### 7.3 F-10

**Genuine fix of the defect, partial on behaviour.** The hidden-state bug is gone: `cmp` is no longer computed and then hidden behind a failure message. When no analysis exists, Compare and Walk Forward still refuse to run while an unrelated strategy field is invalid, whereas baseline Compare succeeded. That coupling is now explicit and consistent, so I classify F-10 as **resolved for correctness, with the UX coupling retained**.

---

## 8. Regression test quality and baseline mutation evidence

### 8.1 Counts

- Test 23 has 8 matrix rows × 5 checks + 7 = **47 assertions**, as claimed.
- GUI checks 4–6 add **7 assertions**, as claimed.
- Totals: model engine 317 + 47 = 364; GUI 61 + 7 = 68.

### 8.2 Mutation runs

I ported Test 23 faithfully with non-fatal checks (`t23_port.sce`) and ran it on the same engines:

| Engine | Test 23 result |
|---|---|
| Current | **47 / 0** |
| Baseline `42b12b6` | **32 / 15**, matching the report exactly |
| Pre-remediation tree | **28 / 19** |

On the pre-remediation tree, `walk_forward_all` and `compare_models` abort with "AR(29): only 30 training sample(s) for 30 parameters…", and similarly for p = 30, 60, 100 and 120. This reproduces the report's claim that "AR(29) through AR(120) abort inside `walk_forward_all`". Running the unmodified current suite against the pre-remediation engine also stops at line 1322 (Test 23a, n=120, lb=29).

Discrimination of the 47 assertions:

- **13** fail on both older trees (WF `min_train` and fold checks for p ≥ 29, 23c, 23e, 23f).
- **2** fail on baseline only (23d, 23g).
- **6** fail on the pre-remediation tree only (five compare-equality checks, plus 23h because of the near-constant walk-forward at p = 30).
- **26 pass on both older trees.** These are positive controls: all 16 standalone n_train/df/PI checks, the p = 10, 28 and 300/30 walk-forward rows, and 23b.

### 8.3 Strengths

- Expected `min_train` values are written out by hand, not computed by the helper, so 2p+1 or 2p+3 mutations are caught.
- The df formula `sc − 2lb − 1` is independent of the code.
- 23b is an independent OLS check at the exact minimum.
- 23a inspects real fold `train_end` values, and compare equality ties `M(3,6)` to the walk-forward mean.
- Boundaries are tested at 41/42/43, 71/72, 115/117 and 56/57.

### 8.4 Weaknesses (N-7)

1. Folds are checked only through `train_end − lb ≥ lb + 2`. Fold df, test sizes, PIs and fold RMSE against an independent fit are not asserted.
2. 23c bundles 5 conditions, 23g bundles 6, and 23h bundles 9 into single assertions, so a failure doesn't say which part broke.
3. 23h's invalid-lookback and NaN/Inf parts pass on baseline. They exercise only `run_model`, `walk_forward_all` and `compare_models`, which already rejected those inputs. The genuinely new guards (invalid lookbacks in `fit_ar_at` and `walk_forward_validate`) are not tested.
4. 23h checks the near-constant series only for "not NaN". It doesn't detect the zero-width PIs from rank deficiency.
5. **GUI checks 4 and 5 are not regression-safe.** They read `app_state.cmp.wf.n_used` and `app_state.analysis.model_type` inside `ck(... & ...)`. Scilab's `&` does not short-circuit outside `if`, so when the feature regresses the check raises "Attempt to reference field of non-structure array" instead of reporting FAIL. The current GUI suite run on the pre-remediation GUI and engine crashed at line 190. On baseline, 4 of the 7 new GUI checks fail (WF 5 folds / min_train 122, invalid AR(60) clears VALIDATED, Compare keeps LR READY, upfront validation). The other 3 pass and are positive controls.
6. Both suites signal failure with `error()`. In `WScilex-cli -f` an uncaught error leaves the process at the `-->` prompt instead of exiting. My three mutation runs sat at the prompt until I stopped them at 774 s. A CI runner would see a hang rather than a failure (pre-existing, related to F-4).

I found no duplicated assertions and no false positives on the current tree.

---

## 9. Permanent harness reproducibility

Integrity: all 7 files in `reports/audit/harness/` are byte-identical to what I created in the previous review. A grep for user, Temp, scratchpad or absolute paths finds nothing, so the harness does not depend on the old scratchpad.

I ran it **from its permanent location** (`cd reports/audit/harness && ./run_suite.sh . drive.sce …`) against the isolated current and baseline copies, with `LOGDIR` pointing outside the repo:

| Run | Result | Classification |
|---|---|---|
| `repro_engine`, current, no BOM env | **128 passed / 4 failed**, exit 0 | The 4 failures are F-6 (BUG-04 residue: malformed `values` / `status` payloads raise raw `isfield` / `convstr` / `%c_a_s` errors). These are real defects, still open, not regressions. |
| `repro_engine`, current, with `SV_REAL_BOM*` | **130 / 4** | The 2 BOM checks run and pass. |
| `repro_gui`, current | **82 / 1** | The failure is F-2, the Gemini key in the curl command line. It is **still present** (`explanation_engine.sce:949`, `…:generateContent?key=` + key in argv) and **not fixed**. |
| `repro_engine`, baseline | 70 / 63 | The harness targets the baseline correctly. |
| `repro_gui`, baseline | 31 / 52 | Same. |
| `sens_engine` | 22d PASS, 22e T, 22f PASS | Same as before. |
| `ridge_rank` | Identical to my previous run | No ranking change. Holt row-2 ratio 0.99789. |

PASS/FAIL lines for the current tree are identical to my previous review, except for six BUG-09 messages that are now longer. **Antigravity's counts reproduce exactly.**

Before and after hashes of the targeted copy (excluding `cache/`, `outputs/exports/` and `06_Sample_Outputs/`) were identical, and no file was added to those folders. The harness modified nothing.

Weaknesses (N-9, my own harness):

1. When `LOGDIR` is unset, logs go to `reports/audit/harness/logs/`, which is **inside the repo**. Logs are only isolated if `LOGDIR` is set.
2. When `SV_REAL_BOM` is unset, the two BOM checks are silently omitted rather than printed as SKIP. "2 skipped" is therefore an inference, not harness output.
3. The harness has no BUG-09 fold checks. F-1 appears only as NOTE lines, which now show OK.

---

## 10. Full suite results

Commands, run in `<copy>/01_Source_Code/scilab_gui_app` with `bash reports/audit/harness/run_suite.sh <dir> <script> <name> [ENV=VAL]`, which wraps `WScilex-cli.exe -nb -f <script>`. Copy: current tree, no `.git`, no private config.

| Suite | Passed | Failed | Skipped | Exit | Time (s) |
|---|---|---|---|---|---|
| `test_model_engine.sce` | **364** | 0 | – | 0 | 9 |
| `test_market_data_adapter.sce` | **96** | 0 | – | 0 | 6 |
| `test_gui_workflow.sce` | **68** | 0 | – | 0 | 51 |
| `test_forecasting_phase2.sce` | **93** | 0 | – | 0 | 15 |
| `test_explanation_engine.sce` | **87** | 0 | – | 0 | 22 |
| `test_statistical_integrity_phase5.sce` | **54** | 0 | – | 0 | 9 |
| **Core total** | **762** | 0 | – | – | – |
| `run_reproducible_benchmark.sce` (cached) | **95** | 0 | – | 0 | 6 |
| `tools/test_benchmark_nocache.sce` | **91** | 0 | – | 0 | 15 |
| `tools/verify_e2e_release.sce` (cached) | **54** | 0 | 0 | 0 | 16 |
| `tools/verify_e2e_release.sce` with `STOCKVISION_NO_CACHE=1` | **52** | 0 | **2** | 0 | 10 |

The two skips are "Real AAPL: AR(10) produces realistic market RMSE > 3.0" and "Real AAPL: Naive random walk baseline beats unregularized AR(10)". Both are skipped because cached private market data is unavailable in clean-room mode. Every reported count is confirmed.

Other risks (no expanded scope):

| Risk | Status |
|---|---|
| Gemini key in curl argv and URL | **Unresolved (P2).** Unchanged. |
| Accidental external requests | None. 0 `host()` / `http_*` calls during the BUG-09 GUI probe (25 checks) and the `repro_gui` harness, whose network-isolation checks all pass. Engine-only probes perform no network I/O. |
| Ridge and ranking | Unchanged, identical to the previous run. F-14 (near-zero sigma) is still open. |
| Holt initialisation | Unchanged (0.21 %). |
| Duplicate CSV columns | `Date,…,Close,Close`, a 7-column header, `Date,Close,…,Close,…` and `Date,Date,…` are all rejected by the strict header check, on both current and baseline. |
| Earlier fixes | Intact (§2). |

---

## 11. New defects and remaining risks, ranked P0–P3

**P0 / P1:** none.

| ID | Severity | Finding | Evidence |
|---|---|---|---|
| F-2 (carried) | P2 | Gemini API key in the `curl.exe` command line and URL query string. **Not fixed.** | `explanation_engine.sce:949–954`; `repro_gui` FAIL |
| **N-1** | P2 (statistical adequacy) | df ≥ 1 is the only margin. For p ≥ 28, walk-forward fold 1 always has df = 1 (t = 12.71), which inflates the AR mean walk-forward RMSE used for ranking 3–8× (AR29 at n=120: 5.77 vs 0.71 without fold 1; AR120 at n=300: 10.81 vs 1.32). At the minimum train share, standalone and Compare accept df = 1 with PI widths up to 3,795 on prices near 110, and AR29 at a 0.50 share gives an AR RMSE of 16.06 in Compare. This applies to GUI-reachable lookbacks (n=120 with p 28–54; n=300 with p = 60). It is not under-determination, so it does not block BUG-09, but rankings labelled VALIDATED are distorted. | §4.3, §5.2 |
| **N-2** | P3 (pre-existing) | Rank deficiency goes undetected. df comes from the row count, not the rank. Constant, linear and quadratic series report df = 75 with design rank 1–3 of 11 and a PI width of about 0. This contradicts the report's statement that df ≥ 1 prevents zero-width PIs for non-constant series. | §4.3 |
| **N-3** | P3 (introduced) | `walk_forward_validate` line 1529, `if ~exists("min_req_samples")`, also sees **caller-scope** variables. The LR path never sets it, so a caller variable named `min_req_samples` (1000 in my probe) replaces the LR `min_train` and the call fails with "not enough data for 3 folds". Only API callers are affected; the GUI uses `walk_forward_all`. | Probe section F |
| **N-4** | P3 (pre-existing) | `on_run_analysis` syncs a fold count that wasn't committed without invalidating `cmp`. A comparison built with 5 folds stays VALIDATED while `n_folds` = 3. | GUI S2 (fails on all three trees) |
| **N-5** | P3 (documented) | `compare_models` is all-or-nothing. An infeasible AR lookback blocks comparison and validation of LR, ES and Ridge, which individually work. | GUI S4; probe C2 |
| **N-6** | P3 | Messages. (a) Walk-forward hint for n < 50 claims a maximum lookback (for example 5 at n=45) although no lookback works, and blames the 2p+2 requirement instead of the 40-row floor. (b) For an odd n between 110 and 128, the advice can be "≥ 96 % train share" although the slider maximum is 0.95 (n=111, p=52). (c) A lookback of 10+1e-9 is reported as "(got 10)". (d) Complex lookbacks give raw Scilab errors. | Probe sections C and E |
| **N-7** | P3 | Test quality. 26 of 47 Test 23 assertions pass on both older trees. Assertions are bundled. The new `fit_ar_at` and `walk_forward_validate` lookback guards are untested. There are no fold-level df, PI or independent-RMSE assertions. GUI checks 4 and 5 crash on regression. A failing suite hangs `WScilex-cli`. | §8 |
| **N-8** | P3 (pre-existing) | Legacy `walk_forward_validate` accepts `n_folds` = 0, 2.5 or NaN and returns empty or NaN fold results. | Probe section F |
| **N-9** | P3 | Harness hygiene: logs land in the repo when `LOGDIR` is unset, and BOM skips are silent. | §9 |
| **N-10** | Info | Report accuracy. The claims "df ≥ 1 ⇒ … cannot force … zero-width Student-t prediction intervals" and "near-constant … behave safely" overstate it: the PI is zero-width. "Clears stale … so failed runs never leave stale VALIDATED" is true for failures but not for the fold-count path. "Resolving F-10" holds for hidden state only. Everything else checked is accurate, including all matrix numbers, `min_train`, df values and the baseline count of 32/15. | – |

Still open from the previous review: F-3/F-4 (non-hermetic suites), F-6, F-7, F-9, F-11, F-12, F-13, F-14, and the Holt row-2 effect (0.21 %).

---

## 12. Can BUG-09 be closed?

**Yes, close BUG-09 with limitations recorded.** The defect as defined is fixed at every entry point and verified exhaustively:

- AR(p) OLS can no longer be fitted with ar_train < p + 2.
- The F-1 regression is gone.

N-1 should be opened as a separate statistical-adequacy item rather than holding BUG-09 open. N-3 is small enough to fix alongside it.

---

## 13. Recommended next engineering task

**AR adequacy margin and fold robustness** (one change set):

1. Replace "df ≥ 1" with a minimum residual df in `ar_training_requirements`, for example `min_df = max(10, ceil(0.25·(p+1)))`, or an explicit `min_ar_samples` the GUI can explain. Derive `min_split_cal` and the walk-forward `min_train` from it, which also removes the ad-hoc `p + 30`. Detect rank deficiency (`rank(X_train_aug) < p+1` or `rcond`) and report it instead of returning a zero-width PI.
2. In `walk_forward_validate`, set `min_req_samples = 20` on the LR path and delete the `exists()` fallback. Validate `n_folds` as a whole number ≥ 1.
3. Invalidate `cmp` when the fold count changes in `on_run_analysis`. Fix the walk-forward hint for n < 50.
4. Tests:
   - Assert fold df, test size and independent fold RMSE.
   - Split the bundled assertions.
   - Add invalid-lookback tests for `fit_ar_at` and `walk_forward_validate`.
   - Guard GUI checks with `if has(...)` so a regression reports FAIL.
   - Make the suites `exit(1)` instead of `error()` so a failure cannot hang.

Separately, and still P2: move the Gemini key out of the curl argv and URL (F-2).

---

## 14. Confirmation that nothing was modified

- **Source, tests and data.** No source, test, data, cache, config, benchmark, screenshot, PDF or existing report file in `E:\Projects\StockVision` was modified, deleted or regenerated. A SHA-1 manifest of all 107 files outside `.git`, taken before testing and again after writing this report, is identical except for this new file (`reports/audit/CLAUDE_INDEPENDENT_REVIEW_BUG09.md`).
- **Git.** Nothing was staged, committed, pushed or deployed. `HEAD` is still `42b12b6`, and the working-tree status is unchanged apart from this new untracked report.
- **Credentials.** The private `config/market_data_config.json` was never read or displayed; only its hash was compared. No credential appears in this report.
- **Network.** No Twelve Data or Gemini request was made.
- **Where testing happened.** All test execution used isolated copies in a session scratch directory:
  - `cur`: current tree
  - `base`: the 8 changed files restored from `42b12b6`
  - `pre`: the pre-remediation tree saved during the BUG-01..11 review
  - `mut_base` and `mut_pre`: current tests on old sources
- **Probe scripts.** After this review was written, they were copied unchanged into `reports/audit/harness/` at the user's request (see the README there): `b09_probe.sce` (matrix, folds, sweeps, adversarial inputs), `b09_gui.sce` (GUI state), `t23_port.sce` (non-fatal Test 23 port), `b09_lev.sce` (QR leverage reference) and `dupcol.sce`.
- **Processes.** Three `WScilex-cli` processes from the mutation runs were left waiting at the Scilab prompt after an uncaught `error()`. I verified their start time and command line, then stopped them. No other process was affected.
