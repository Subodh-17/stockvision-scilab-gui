# StockVision: Independent Review of the BUG-09 Statistical Robustness Follow-Up

**Reviewer:** Claude (read-only, adversarial; no code changed)
**Date:** 2026-12-03
**Subject:** `reports/audit/BUG09_STATISTICAL_ROBUSTNESS_FOLLOWUP.md` and the working-tree changes behind it
**Runtime:** Windows 11, Scilab 2026.1.0, `WScilex-cli.exe -nb -f`

**Isolation.** Every run used copies in a session scratch directory, made without `.git` and without `config/market_data_config.json`:

- `cur`: current tree
- `prev`: the df ≥ 1 tree I reviewed in `CLAUDE_INDEPENDENT_REVIEW_BUG09.md`
- `base`: `42b12b6` sources with current tests
- seven single-change mutation copies (§6.2)

GUI probes shadow `host`, `http_get` and `http_post`. No network request was possible.

---

## 1. Verdicts

**Overall: PASS WITH LIMITATIONS. BUG-09 can safely close.** There are no P0 or P1 findings.

The two-tier policy is mathematically exact. The df = 1 fold-1 collapse that drove N-1 is gone:

| Configuration | AR walk-forward RMSE, before → after |
|---|---|
| RW120, AR(29) | 5.77 → 0.61 |
| RW300, AR(120) | 10.81 → 0.90 |
| BLUE, AR(60) | 4.34 → 3.75 |

**What did not change.** Interval calibration is the same as before, rank orders barely moved, and the earliest fold is still the largest single error contributor in some datasets. Eight P3 items remain (§9).

| Area | Verdict | Basis |
|---|---|---|
| Tier 1: df ≥ 1 ⇔ split_cal ≥ 2p+2 | **PASS** | Unchanged and exact (previous review: 7,375-configuration sweep) |
| Tier 2: df ≥ max(10, ⌈(p+1)/4⌉) and its conversion to rows | **PASS** | Identities hold for p = 2..200. Compare boundary is exact at split = msr−1 / msr for 7 configurations (§2). |
| Every walk-forward fold meets Tier 2 | **PASS** | 364 configurations, 1,398 folds: 0 feasibility mismatches, 0 invalid folds |
| Reported maximum feasible lookback | **PASS** | Hint correct in every rejected configuration (for example 48 at n=120, 128 at n=300). No bogus hint for n < 50. |
| t quantiles and residual variance | **PASS** | t(1, 10, 16, 31, 1000) = 12.706, 2.228, 2.120, 2.040, 1.962. PI width matches a QR reference to 9.15e-11. |
| Statistical quality (§3) | **PASS WITH LIMITATIONS** | Fold-1 blow-ups are removed. Calibration is unchanged. Fold 1 is still the worst fold. RW300 AR(60) got worse. |
| Interval coverage / calibration | **PASS WITH LIMITATIONS** | 95 % nominal gives 0.923 → 0.921 pooled, so the follow-up did not change calibration. Intervals are mildly under-covering at the centre. |
| Model-ranking impact | **PASS WITH LIMITATIONS** | Few rank changes. 10 high-p configurations are now refused instead of ranked last. Fold-1 sensitivity of rankings is unchanged in count. |
| Selection bias | **PASS WITH LIMITATIONS** | No evidence of easier windows. The evaluation sample shrinks to 1–2 folds at high p and is still labelled VALIDATED. |
| N-2 degenerate-series handling | **PASS WITH LIMITATIONS** | No false positives across 21 series. Compare still VALIDATES rank-deficient AR. The displayed rank number is unstable near tolerance. |
| N-3 caller-scope leak | **PASS** | |
| N-4 stale fold count | **PASS** | |
| N-8 `n_folds` validation | **PASS** | |
| N-6 messages | **PASS WITH LIMITATIONS** | Advice is still two-step, and one error masks another (R-3) |
| F-10 | **PASS WITH LIMITATIONS** | Compare is unblocked, but the signal silently uses fallback thresholds and discards a valid box (R-2) |
| Test suites and non-hanging exits | **PASS WITH LIMITATIONS** | All counts reproduce. Mutations are caught. Uncaught runtime errors still hang (R-4). |
| Permanent harness | **PASS** | Portable, logs isolated, every failure classified (§7) |

---

## 2. Mathematical derivation

The derivation uses the actual code: `ar_training_requirements` (model_engine.sce:726), `fit_ar_at` (756), `run_model` (1182), `compare_models` (1406), `walk_forward_all` (1473) and `walk_forward_validate` (1569).

**Quantities.**

- Calendar rows used for training: `split_cal`
- AR regression samples: ar_train = split_cal − p
- Fitted parameters: k = p + 1 (intercept plus p lags)
- Residual degrees of freedom: df = ar_train − k = split_cal − 2p − 1

**Tier 1 (unchanged).** df ≥ 1 ⇔ ar_train ≥ p+2 ⇔ split_cal ≥ 2p+2. Standalone feasibility is still n ≥ max(2p+7, p+20).

**Tier 2.** Let md(p) = max(10, ⌈0.25(p+1)⌉). It switches from 10 to 11 at p = 40. Then:

- min_ar_reliable = k + md
- min_split_cal_reliable = p + k + md = **2p + 1 + md**

I verified these identities for every p from 2 to 200. Example values: 31 (p=10), 69 (29), 89 (39), 92 (40), 137 (60), 227 (100), 272 (120).

**Walk-forward.** min_train = max(round(0.4n), 40, 2p+1+md). Because folds expand (`train_end` increases), fold 1 is the binding case, so every fold has df ≥ md. A fold needs n − min_train ≥ 10, and n ≥ 50 overall.

The legacy `walk_forward_validate` counts **samples**: min_train = max(20, ⌈0.3(n−p)⌋, k+md). Its fold df equals md exactly at the boundary:

| Configuration | Fold df |
|---|---|
| p=25, n=120 | 10 |
| p=60, n=140 | 16 |
| p=100, n=300 | 26 |

**Report's statistical basis, checked:**

- df ≥ 10 ⇒ t₀.₉₇₅ ≤ 2.228
- RSD(σ̂²) = √(2/df): 44.7 % at df = 10, 25.4 % at df = 31
- md ≥ ⌈k/4⌉ ⇒ n_ar/k ≥ 1.25 ⇒ mean leverage ≤ 0.8

All correct.

**Off-by-one check.** Compare at split = msr − 1 is rejected and at msr is accepted, with outer df exactly md, for (n, p) = (120, 10), (120, 29), (120, 40), (120, 42), (300, 60), (300, 100), (300, 120). The walk-forward sweep over n ∈ {45, 49, 50, 60, 70, 80, 81, 90, 100, 120, 150, 200, 300} matched the formula in all 364 configurations. Each of the 1,398 folds had df ≥ md, test ≥ 10, and its last fold ending at n.

**Maximum lookbacks.**

- **Walk-forward:** 14 (n=50), 19 (60), 29 (80), 30 (81), 39 (100), **48 (120)**, 61 (150), 83 (200), **128 (300)**.
- **GUI-reachable:** with bundled 300-row data and the lookback capped at 60, Compare at the default 0.80 share always passes Tier 2 (AR(60) needs 137 ≤ 240 rows). On a custom 120-row CSV:
  - At 0.80, lookbacks 43–47 are now refused (they were accepted before).
  - Lookbacks 49–54 are refused at any share (before, the maximum was 54).

---

## 3. Independent before/after measurements

**Method (`stat_probe.sce`).** The same code ran on the `prev` and `cur` engines. For every walk-forward fold I refitted AR on the truncated slice. I then computed the 50, 80 and 95 % t-interval for **each** test observation from the fold's own model:

- ŷ from the fitted β
- h = x′(XᵀX)⁻¹x
- se = s·√(1+h)
- t from `student_t_crit` / `cdft`

This gives empirical coverage, widths, RMSE, MAE and the naive-relative error (AR/naive). The naive ratio normalises for how hard each evaluated window is.

**Series:** 12 series in 63 configurations.

- n = 120: RW120 (LCG seed 12345), cached AAPL and INFY (real), p ∈ {10, 20, 28, 29, 35, 45}.
- n = 300, p ∈ {10, 30, 60, 100, 120}:
  - RW300 (seed 777)
  - trend + noise
  - stationary AR(1) with φ = 0.9
  - seasonal (period 25) + noise
  - volatility regime shift (σ 0.3 → 2.0)
  - level break (+15 at t = 180)
  - bundled TECH, BLUE and VOL

### 3.1 The three required configurations (5 folds, 4 models)

**RW120, AR(29), share 0.80**

| | Before (df ≥ 1) | After (two-tier) |
|---|---|---|
| min_train / folds / evaluated obs | 60 / 5 / 60 | 69 / 5 / 51 |
| Fold df | 1, 13, 25, 37, 49 | 10, 20, 30, 40, 50 |
| Fold RMSE | **26.00**, 0.98, 0.63, 0.57, 0.65 | 0.69, 0.58, 0.57, 0.54, 0.67 |
| Walk-forward RMSE / MAE | 5.767 / 5.458 | **0.611 / 0.500** |
| AR/naive | 13.01 | 1.39 |
| Fold-1 share of summed RMSE; fold 1 ÷ mean of others | 90.2 %; 36.7× | 22.6 %; 1.17× |
| Coverage 95 / 80 / 50 % (pooled) | 0.967 / 0.600 / 0.300 | 0.980 / 0.784 / 0.529 |
| Median per-observation PI width, fold 1 vs later folds | 60.2 vs 2.3–3.9 | 4.9 vs 2.2–3.0 |
| Compare rank of AR | 4th (mean 3.50) | 4th (mean 3.50) |

**RW300, AR(120)**

| | Before (df ≥ 1) | After (two-tier) |
|---|---|---|
| Lowest share Compare accepts | 0.85 | **0.91** (0.85 is refused, df 14 < 31) |
| min_train / folds / evaluated obs | 242 / 5 / 58 | 272 / **2** / **28** |
| Fold df | 1, 12, 23, 34, 45 | 31, 45 |
| Fold RMSE | **48.79**, 1.36, 1.87, 1.21, 0.82 | 0.98, 0.82 |
| Walk-forward RMSE / MAE | 10.81 / 9.87 | **0.904 / 0.723** |
| AR/naive | 24.2 | 2.05 |
| Fold-1 share; ratio | 90.3 %; 37.0× | 54.4 %; 1.19× |
| Coverage 95 / 80 / 50 % | 1.000 / 0.810 / 0.466 | 1.000 / 0.929 / 0.571 |
| Fold-1 next-step PI width | 676.3 | 5.26 |
| Compare rank of AR | 4th (3.50 at 0.85; 3.67 at 0.91) | 4th (3.50 at 0.91) |

**BLUE, AR(60), share 0.80**

| | Before (df ≥ 1) | After (two-tier) |
|---|---|---|
| min_train / folds / evaluated obs | 122 / 5 / 178 | 137 / 5 / 163 |
| Fold df | 1, 36, 71, 106, 141 | 16, 48, 80, 112, 144 |
| Fold RMSE | **9.71**, 3.58, 3.74, 2.54, 2.11 | **7.72**, 2.60, 3.56, 2.71, 2.18 |
| Walk-forward RMSE / MAE | 4.336 / 3.464 | 3.754 / 3.206 |
| AR/naive | 2.33 | 2.01 |
| Fold-1 share; ratio | 44.8 %; 3.24× | **41.1 %; 2.79×** |
| Coverage 95 / 80 / 50 % | 0.972 / 0.860 / 0.612 | 0.926 / 0.755 / 0.399 |
| Fold-1 next-step PI width | **9,586.9** | 18.2 |
| Fold-1 coverage 95 / 80 % | 1.000 / 1.000 | 0.844 / 0.406 |
| Compare rank of AR | 4th (3.33) | 4th (3.33) |

All three match the follow-up report's numbers. Every value in the report's §2/§4 tables that I re-measured reproduces exactly.

**My reading:**

- **RW120 and RW300:** the explosion was entirely a df = 1 artefact. With df ≥ 10 the first fold behaves like the others.
- **BLUE:** fold 1 is still nearly 3× the other folds and covers only 41 % at the 80 % level. This is a genuinely harder, earlier stretch of that series, not an adequacy artefact. The policy removed the absurd interval, not the dominance.
- **Ranking:** none of the three rankings changed.

### 3.2 All 63 configurations

| Tree | Evaluated obs | Pooled coverage 95 / 80 / 50 % |
|---|---|---|
| Before | 7,266 | **0.923 / 0.775 / 0.475** |
| After | 6,519 | **0.921 / 0.771 / 0.471** |

**Coverage by fold df** (pooled; AR/naive is the mean of per-fold ratios):

| Before: fold df | Folds | Obs | 95 % | 80 % | 50 % | Mean median width | Mean AR/naive |
|---|---|---|---|---|---|---|---|
| 1 | 39 | 735 | 0.929 | 0.825 | 0.497 | **1,336.9** | **26.2** |
| 2–9 | 3 | 42 | 0.905 | 0.738 | 0.453 | 112.6 | 2.11 |
| 10–19 | 21 | 249 | 0.912 | 0.775 | 0.498 | 56.0 | 3.68 |
| 20–49 | 90 | 1,443 | 0.962 | 0.806 | 0.513 | 33.2 | 2.96 |
| ≥ 50 | 150 | 4,797 | 0.912 | 0.759 | 0.458 | 11.1 | 1.32 |

| After: fold df | Folds | Obs | 95 % | 80 % | 50 % | Mean median width | Mean AR/naive |
|---|---|---|---|---|---|---|---|
| 10–19 | 24 | 477 | 0.946 | 0.813 | 0.503 | 59.8 | 2.25 |
| 20–49 | 84 | 1,251 | 0.955 | 0.809 | 0.512 | 34.2 | 2.18 |
| ≥ 50 | 162 | 4,791 | 0.910 | 0.757 | 0.458 | 11.8 | 1.36 |

**Per-fold 95 % coverage distribution:**

- **After:** min 0.389, 10th percentile 0.833, median 0.972, 90th percentile 1.000. 21 of 270 folds are below 0.80.
- **Before:** min 0.000, and 24 of 303 folds are below 0.80.

**Fold 1 against later folds:**

| | Before | After |
|---|---|---|
| Mean AR/naive, fold 1 vs later | 16.7 vs 2.15 | **2.21 vs 1.54** |
| Mean median width, fold 1 vs later | 837 vs 23 | **34 vs 20** |

**Conclusions:**

1. **The df = 1 intervals were not miscalibrated.** They covered 92.9 %, but were 1,337 units wide on prices of about 100 and came from models 26× worse than naive. The follow-up removes useless measurements. It does not fix a calibration error, and it does not create one.
2. **Calibration is the same before and after.** It shows mild under-coverage at every level: about 92 % at 95 %, 77 % at 80 %, and 47 % at 50 %. Per-fold coverage swings with non-stationarity: the VOLREG regime shift gives 0.67 at 95 %, which is pre-existing and appears under both policies. Fixed-parameter OLS intervals cannot adapt to volatility changes. This should be documented, not attributed to BUG-09.
3. **Configurations the policy doesn't touch are bit-identical.** That covers every p = 10 run, every n = 300 run at p ≤ 30, and the whole p = 10 benchmark path.
4. **Not uniformly better.** RW300 AR(60) got worse: walk-forward RMSE 0.960 → 1.253 and 95 % coverage 0.955 → 0.877. Its df = 16 first fold (2.20) scored worse than the old df = 1 fold (1.49) on a different window. The report's own table shows this, but the narrative says the bias was "eliminated across … RW". The thresholds are a reasonable heuristic, not an optimum.

### 3.3 Model-ranking impact

**Full Compare ranking at share 0.80** (or the lowest accepted share at p = 120). Configurations whose AR rank changed:

| Configuration | AR rank before → after |
|---|---|
| SEAS AR(60) | 2nd → **1st (best)** |
| INFY AR(29) | 4th → 3rd |
| TREND AR(60) | Mean rank 3.33 → 3.00 |
| SEAS AR(120) at 0.91 | Mean rank 3.17 → 2.83 |

All other configurations kept their AR position.

**Newly refused** (they were ranked before, almost always with AR last):

- p = 45 on all three 120-row series at 0.80
- p = 120 at 0.85 on all nine 300-row series

The policy therefore mostly turns "AR ranked last on a degenerate fold" into "no ranking" rather than reordering models.

**Does fold 1 still drive the ranking?** I sorted the four models by walk-forward RMSE with and without fold 1. AR's position changes in **9 of 63 configurations before and 9 of 60 multi-fold configurations after**. The affected configurations differ:

- **After:** RW120 p20, AAPL p10, INFY p28, RW300 p120, AR1 p60, SEAS p120, VOL p60/100/120
- **Before:** included INFY p29/p45 and SEAS p60

AAPL p=10 is in this set under both trees, so part of this is simply five short folds and is independent of BUG-09. The magnitude of fold-1 influence fell sharply; its frequency did not.

### 3.4 Selection bias

- **Window difficulty.** Naive RMSE on the evaluated windows barely moves (RW300 AR(120) 0.447 → 0.441; RW120 AR(29) 0.443 → 0.440; BLUE AR(60) 1.86 → 1.87). The AR improvements are therefore not explained by evaluating easier periods. AR/naive, which is difficulty-normalised, falls by the same factor as raw RMSE.
- **Excluded configurations.** These are refused, not silently dropped. No per-run output is biased. Any aggregate claim across configurations, for example "AR ranks accurately", would exclude the hardest cases and should say so.
- **Evaluation sample size shrinks:**

  | Configuration | Before | After |
  |---|---|---|
  | AR(120) on 300 rows | 5 folds / 58 obs | **2 folds / 28 obs** |
  | AR(45) on 120 rows | 2 folds / 28 obs | **1 fold / 17 obs** |
  | AR(48) on 120 rows at 0.92 share (GUI-reachable) | – | 1 fold of 10 rows |

  These are still labelled **VALIDATED**. Per-fold adequacy is now enforced, but the adequacy of the evaluation sample is not (R-5).

---

## 4. Degenerate-series handling (N-2)

**The check.** `fit_ar_at` computes `design_rank = rank(X_train_aug)` on the scaled design. Scilab's default tolerance is max(m, n)·σ₁·eps. The fit is flagged:

- **rank-deficient** when design_rank < p+1
- **degenerate PI** when rank-deficient or s ≤ 1e-10·max(1, |y|)
- **statistically reliable** when not rank-deficient and df ≥ md

**Where it was tested.** 21 series × up to 4 lookbacks (`tier2_probe.sce`, section E). The table reports the smallest singular value divided by the tolerance.

| Series | Rank / k | s_min ÷ tol | Flags and label |
|---|---|---|---|
| Constant | 1 / k | 0 | rank-deficient, degenerate: "DEGENERATE – rank-deficient" |
| Linear, quadratic | 2 or 3 / k | 1e-4 to 3e-3 | rank-deficient, degenerate |
| 1e-12 slope | 2–4 / k | ≤ 0.14 | rank-deficient, degenerate. **The rank number varies with p (2 or 4)**, which is floating-point noise. |
| Old Test 23 sinusoid-sum generator | 6 / k for p ≥ 6; 6/6 at p = 5 | 0.0005–0.012 | Rank-deficient for p ≥ 6, which is mathematically correct: the series satisfies an order-6 recurrence. At p = 5 it is full rank but residual ≈ 0, so it is labelled "zero training residual variance" yet `is_statistically_reliable` = T. |
| Same + 1e-3 or 1e-6 noise | full | 7e4 to 1e10 | No flags. Correct. |
| Same + 1e-9 noise | full | 72–565 | "Zero residual variance" (s ≈ 8e-10 on prices near 100, about 1e-11 relative). Defensible. |
| Same + 1e-12 noise | 6/11, 12/31, 17/46 | 0.07–0.57 | Rank-deficient. **The rank number sits on the tolerance and is unstable**, but the classification is robust because the residual is about 1e-13 anyway. |
| Noisy RW; ×1e-4; +1e6; +1e9 level; quantised to 0.05; stale (each close repeated 3×) | full | 1e11–1e12 | No flags. Scaling to [0, 1] makes the test scale-invariant. |
| RW300 at p=120 (rcond 2.6e-7); TECH/BLUE/VOL at p up to 120 (rcond to 4.7e-8); cached AAPL/INFY | full | 1e10–1e12 | **No false positives** |

**Assessment.**

- **The tolerance is well justified.** Every valid series, including the poorest-conditioned real ones, sits 10–12 orders of magnitude above it. Every degenerate one sits below it. The 1e-10 relative residual threshold only triggers when residual noise is about 1e-11 of price, far below any real tick size.
- **Limitation 1.** The rank **number** shown in the label (for example "17/46") is not stable near the threshold. The label also hard-codes "0-variance deterministic series" even for rank-deficient fits.
- **Limitation 2.** df is still n−k rather than n−rank for rank-deficient fits. This is harmless because those PIs are reported as degenerate.
- **Limitation 3 (R-1).** Tier 2 is described as including the rank condition (`is_statistically_reliable` requires full rank), but `compare_models` and `walk_forward_all` only check df counts. A rank-deficient AR is still ranked and shown as **VALIDATED**: exact-linear and sinusoid-sum series both gave AR 2nd of 4. The "DEGENERATE" line does appear next to it, so the user is warned, but the two statuses contradict each other.

---

## 5. GUI and validation fixes

Probed with `gui3.sce` on a 120-row CSV, using the real callbacks.

| Item | Result |
|---|---|
| **N-3: caller variable isolation** | **Fixed.** `min_req_samples = 1000` in the caller no longer changes LR legacy min_train (33). `exists()` is gone. |
| **N-4: fold count changed without Enter** | **Fixed.** Run Analysis drops the 5-fold comparison, so VALIDATED is cleared. The next Compare uses 3 folds. Walk Forward picks up the uncommitted 5. |
| **N-8: invalid fold counts** | **Fixed.** Fold box values "abc", "0", "11", "2.5", "−1", "" and "1e1" are all rejected with "Walk-forward folds must be a whole number from 1 to 10". The legacy API rejects 0, −1, 2.5, NaN and Inf. |
| **Invalid lookbacks** | "abc", "1", "61", "2.5", "" and "%nan" are all rejected. |
| **F-10: no-analysis Compare** | Compare now runs with an invalid Buy box. **However** (R-2): the displayed signal silently uses 0.50 / −0.50, and the status says nothing. With Buy = "2" (valid) and Sell = "abc", the signal still uses Buy ≥ 0.50 %, discarding the user's valid 2 %. The signal line does print the thresholds it used. Run Backtest and Export still refuse invalid fields. |
| **Tier-1-only analysis** | AR(45) on 120 rows: Run Analysis succeeds, shows "LOW df", and is not VALIDATED. Compare refuses with a clear Tier-2 message ("df=5 … requires df >= 12 (103 rows, >= 86% share)") and keeps the exploratory analysis READY. |
| **Recovery after failures** | AR(48) and AR(49) failures followed by AR(10): VALIDATED is restored. Repeated runs are stable, there is one window, and 0 network calls. |
| **Messages (R-3)** | AR(48) at 0.80 says "≥ 82 % train share" (Tier 1), but ranking actually needs 92 % (Tier 2). Below the Tier-1 split, Compare cites the Tier-1 share only (300 rows, AR(60), 0.40 share: says 41 %, needs 46 %). For AR(49) on 120 rows, Walk Forward reports the outer-split Tier-1 error "Raise the train share … ≥ 84 %", although walk-forward is impossible at **any** share (maximum 48). This happens because `compare_models` runs `run_model` before `walk_forward_all`. |

---

## 6. Test quality

### 6.1 Suites (current copy; `run_suite.sh` wrapping `WScilex-cli -nb -f`)

| Suite | Passed | Failed | Skipped | Exit |
|---|---|---|---|---|
| `test_model_engine.sce` | **390** | 0 | – | 0 |
| `test_market_data_adapter.sce` | **96** | 0 | – | 0 |
| `test_gui_workflow.sce` | **70** | 0 | – | 0 |
| `test_forecasting_phase2.sce` | **93** | 0 | – | 0 |
| `test_explanation_engine.sce` | **87** | 0 | – | 0 |
| `test_statistical_integrity_phase5.sce` | **54** | 0 | – | 0 |
| **Core total** | **790** | 0 | – | – |
| `run_reproducible_benchmark.sce` (cached) | **95** | 0 | – | 0 |
| `tools/test_benchmark_nocache.sce` | **91** | 0 | – | 0 |
| `tools/verify_e2e_release.sce` (cached) | **54** | 0 | 0 | 0 |
| `tools/verify_e2e_release.sce` with `STOCKVISION_NO_CACHE=1` | **52** | 0 | **2** | 0 |

Every reported count reproduces.

### 6.2 Test 23 against other implementations, plus mutation testing

| Engine | Result |
|---|---|
| Current | 73 / 0 within 390 / 0 |
| **Actual previous df ≥ 1 tree** | Aborts at Test 23a: `Unknown field : is_statistically_reliable` (exit 3 via `drive.sce`) after 317 passes |
| **Baseline `42b12b6`** | Same abort after 313 passes and 4 failures, as reported |

The report's "previous implementation: 53 passed, 20 failed" can only come from a **mutation** of the current code, because the real previous tree cannot run Test 23. My m1 mutation reproduces those numbers exactly. The report's label overstates what was run.

| Mutation (one change) | Suite | Result |
|---|---|---|
| m1: `min_df_reliable = 1` (old policy) | model engine | **370 / 20**, exit 1 |
| m2: `min_split_cal_reliable` off by one (−1) | model engine | **375 / 15**, exit 1 |
| m3: rank check disabled | model engine | **389 / 1**, exit 1 (only the bundled 23i check catches it) |
| m4: N-4 `invalidate("cmp")` removed | GUI | **1 failure**, exit 1 |
| m5: F-10 fallback reverted to `error()` | GUI | **2 failures**, exit 1 |
| m7: `student_t_crit` forced to 1.96 | all 6 suites | Model engine **385 / 5**, exit 1. **The other five suites pass**, including `test_statistical_integrity_phase5`. |
| m6: runtime `error()` injected into `walk_forward_validate` | model engine | **Hangs at the `-->` prompt** after 130 passes. Killed by `timeout 120` (rc 124). |

Strengths:

- Unbundled per-row matrix checks with fold df, test size and independent OLS (< 1e-8).
- Exact boundary tests (n = 80/81; splits 41/42/43; p = 25 and p = 60 legacy).
- The new GUI checks are guarded with `has()` and pass on mutation.
- The generator swap is correct: the old sinusoid data was genuinely rank-deficient for p ≥ 6. My previous review missed this.

Weaknesses:

- **R-4:** non-hanging exits cover only assertion failures. Any uncaught runtime error in a suite still leaves `WScilex-cli` at the prompt indefinitely.
- 23g bundles 5 entry points × 8 lookbacks into one check, and 23i bundles 4 series into one, so a regression reports a single failure.
- The t-quantile is protected by one suite only.
- No test asserts interval **coverage**, only "lo < ŷ < hi".

---

## 7. Permanent harness

Integrity: all 12 files in `reports/audit/harness/` are byte-identical to what I wrote on 2026-12-03 at 01:09. The follow-up did not modify them.

**Runs.** From the permanent location, `LOGDIR` outside the repo, against the isolated `cur` copy:

| Script | Result | Classification |
|---|---|---|
| `repro_engine.sce` | 128 / 4 (130 / 4 with `SV_REAL_BOM*`) | 4 × **F-6** (open, real): raw `isfield` / `convstr` / `%c_a_s` errors on malformed `values` / `status` / `message` payloads. Not a regression. |
| `repro_gui.sce` | 82 / 1 | **F-2** (open, P2): Gemini key in the curl argv and URL. **Not fixed.** |
| `b09_probe.sce` | 243 / 24 | All 24 hard-code df ≥ 1 values: `min_train` 58/60/62/122/202/242, legacy `p+2`, Compare theory at 0.50, maximum walk-forward lookback 54. All are intended policy changes. |
| `b09_gui.sce` | 22 / 3 | S5a/S5b expected F-10 blocking (now intentionally unblocked). S6 expected `min_train` 122 (now 137). All intended. |
| `t23_port.sce` (old Test 23) | 37 / 10 | Old `min_train` values and sinusoid data. Intended. |
| `b09_lev.sce` | Maximum relative PI error 9.15e-11 | Pass |
| `dupcol.sce` | 4 / 4 rejected | Pass |
| `sens_engine.sce`, `ridge_rank.sce` | Identical to the previous review | No ranking, Holt (0.99789) or Ridge change |
| `repro_engine.sce`, baseline copy | 68 / 63 | Targets the baseline correctly. 70 / 63 last time because that run included the BOM files. |

Antigravity's harness counts and classifications are accurate. None of the failures was waived wrongly.

**Portability and logging.** A copy of the harness at a path containing spaces ran `repro_engine` with **default** `LOGDIR` and gave 128 passes. Its logs went into that copy's own `logs/` folder. `git status` of the repo was identical before and after all harness runs, and no tracked file changed. As documented in the README, unset `LOGDIR` writes into the harness folder. In the repo that folder is untracked, so tracked files are never touched, but untracked log files would appear.

---

## 8. Remaining security and numerical items (no scope expansion)

| Item | Status |
|---|---|
| F-2 (P2) Gemini key in `curl.exe` argv and URL query | **Still open.** Not fixed, correctly listed as unresolved in the report. |
| External requests | None (0 `host` / `http` calls in the GUI probes and harness) |
| Ridge, ranking, Holt | Unchanged. F-14 (Ridge near-zero sigma) is still open. |
| Duplicate CSV columns | Still rejected |
| Earlier BUG-01..11 fixes | Harness PASS/FAIL sets for `repro_engine` / `repro_gui` are unchanged from the previous review |

---

## 9. Findings ranked P0–P3

**P0 / P1:** none.

| ID | Severity | Finding |
|---|---|---|
| F-2 (carried) | **P2** | API key exposed in the curl command line and URL. Open. |
| **R-1** | P3 | Tier 2 is documented to require full rank, but `compare_models` / `walk_forward_all` enforce only df. A rank-deficient AR is ranked and shown VALIDATED next to a DEGENERATE label. `is_statistically_reliable` is also T for a full-rank, zero-residual fit (sinusoid-sum at p = 5). |
| **R-2** | P3 | F-10 fallback is silent. With no analysis and any invalid strategy box, the displayed BUY/SELL/HOLD uses 0.50 / −0.50 with no notice, and a valid user Buy threshold is discarded when only Sell is invalid. Mitigated: the thresholds are printed on the signal line, and Backtest/Export refuse. |
| **R-3** | P3 | Advice is two-step or masked. A Tier-1 rejection cites the Tier-1 share even when Compare needs the higher Tier-2 share (AR(48) on 120 rows: "≥ 82 %" vs 92 % needed; AR(60) on 300 rows: 41 % vs 46 %). Walk Forward for AR(49–54) on 120 rows says "raise the train share" although no share works. |
| **R-4** | P3 | The suites still hang on any uncaught runtime error. Only assertion failures exit cleanly. |
| **R-5** | P3 | VALIDATED with a very thin evaluation: 1 fold of 10–17 obs (AR(45–48) on 120 rows) or 2 folds of 28 obs (AR(120) on 300 rows). Fold 1 remains the largest error contributor in some data (BLUE AR(60): 41 %, 2.8×). Fold-1 sensitivity of AR's walk-forward rank still affects 9 configurations. |
| **R-6** | P3 (info) | The policy is a heuristic, not uniformly better. RW300 AR(60) got worse: RMSE 0.960 → 1.253, 95 % coverage 0.955 → 0.877. Calibration across all data is unchanged (about 92 / 77 / 47 % at nominal 95 / 80 / 50 %). Fixed-parameter intervals under-cover after volatility shifts (VOLREG 0.67). This is pre-existing. |
| **R-7** | P3 | The rank number in the DEGENERATE label is unstable near tolerance (2 vs 4 for the 1e-12 slope; 6–17 with 1e-12 noise). The label hard-codes "0-variance deterministic series". df is not rank-adjusted. |
| **R-8** | P3 | Test gaps. A t-critical regression is caught by only one suite (5 checks); the statistical-integrity suite passes with t fixed at 1.96. 23g and 23i are bundled. No coverage assertion. |
| **R-9** | Info | Report accuracy. (a) "Bit-for-bit parity on all existing p ≤ 14 benchmarks" holds for the benchmarks and n ≥ ~110, but at n = 80–100 with p = 11–14 `min_train` drops (44 → 40) and results change. (b) "Previous implementation 53 / 20" is a mutation result; the real previous tree aborts. (c) "Eliminated bias across … RW" omits that RW300 AR(60) got worse. Every number I re-measured matches. |

Still open from earlier reviews: F-6, N-5 (all-or-nothing Compare), F-3/F-4 (non-hermetic suites), F-14, N-9 (harness default `LOGDIR`, documented).

---

## 10. Can BUG-09 safely close?

**Yes.**

- The original defect (under-determined AR) is closed at every entry point.
- N-1 (statistical adequacy) is materially resolved: no fold can be fitted with fewer than max(10, ⌈(p+1)/4⌉) residual degrees of freedom, verified exhaustively. The 10–50× fold-1 distortions are gone.
- N-2, N-3, N-4 and N-8 are fixed.
- F-10 and N-6 are fixed with limitations.

The remaining items are P3 polish and honest-labelling issues. None corrupts a number the app presents as validated without also displaying a warning.

---

## 11. Recommended next engineering task

**First, F-2.** It is the only open P2. Move the Gemini key out of the curl argv and URL.

**Then a single small BUG-09 polish change:**

1. Make Compare / walk-forward refuse, or visibly qualify, rank-deficient AR (R-1). Include `is_degenerate_pi` in `is_statistically_reliable`.
2. When F-10's fallback is used, say so in the status bar, and keep any valid threshold (R-2).
3. Compute advice from the strictest applicable tier, and check walk-forward feasibility before the outer-split model runs (R-3).
4. Wrap each suite body in `try … catch` so that a runtime error prints the message and calls `exit(2)` (R-4).
5. Show the fold count and evaluated-observation count next to VALIDATED, or require at least 2 folds (R-5).
6. Add a coverage regression test and a t-quantile test to the statistical-integrity suite, and split 23g and 23i (R-8).

---

## 12. Confirmation that nothing was modified

- **Repository files.** No source, test, dataset, cache, config, report, screenshot or PDF in `E:\Projects\StockVision` was modified. The only new file is this report.
- **Git.** Nothing was staged, committed, pushed or deployed. HEAD is still `42b12b6`. `git status` was identical before and after all harness runs, apart from this new untracked report.
- **Credentials and network.** No credential was read or printed, and no Twelve Data or Gemini request was made.
- **Where testing happened.** All execution, including the mutation copies, ran in a session scratch directory. The probe scripts `stat_probe.sce`, `tier2_probe.sce`, `gui3.sce` and `parity.sce` were written there. After this review, they were copied unchanged into `reports/audit/harness/` at the user's request; see the README there.
- **Processes.** The m6 hang was ended by its own `timeout`, and no Scilab process was left running.
