# StockVision: Independent Engineering Audit of BUG-01 to BUG-11

**Auditor:** Claude (independent verification of the Antigravity remediation)
**Date:** 2026-12-02
**Runtime:** Windows 11, Scilab 2026.1.0 (`C:\Program Files\scilab-2026.1.0\bin\WScilex-cli.exe`)
**Scope:** This is an audit only. No source, test, data, cache, config or output file in the repository was modified, and no Git write operation was performed (see §11).

---

## 1. Executive verdict

**Overall, the remediation is substantially correct, but the report overstates it.** Of the 11 bug groups, 4 are **PASS** and 7 are **PASS WITH LIMITATIONS**. None is a FAIL. The headline test numbers reproduce exactly: 708 core checks, 95 cached and 91 no-cache benchmark checks, 54 cached E2E checks, and 52 passed plus 2 skipped in the clean-room E2E. All runs exited with code 0.

I ran every bug group against both the unfixed baseline (`42b12b6`) and the current working tree, using my own harnesses. Ten of the eleven groups had defects that reproduce on baseline and disappear on the current tree. The exceptions are the following:

* **The BUG-01 "Invalid index" crash does not reproduce on baseline.** `on_walk_forward()` always calls `ensure_comparison()`, which re-runs `compare_models` with the current model's `include_ridge`, before `adopt_selected_model_from_comparison()` runs. Ridge is therefore always present when it is looked up. The second half of BUG-01 (the false `VALIDATED` label) is real and is fixed. The new regression test for the crash **passes on unfixed code**.
* **The BUG-05 UTF-8 BOM defect does not reproduce.** In Scilab 2026.1.0, `mgetl` already strips a byte-level BOM (`EF BB BF`). A real BOM CSV, with LF or CRLF line endings, loads on baseline. The new stripping code never runs on a real BOM, and test 22d passes on baseline.
* **The BUG-09 guard introduced a regression.** Compare Models and Walk Forward now fail outright for AR lookback ≥ 29 on 120-bar data (the default live `outputsize`) and for lookback = 60 on the 300-bar bundled datasets. The cause is that walk-forward's `min_train = max(0.4n, 40, lb+30)` was not aligned with the new `ar_train ≥ lb+2` rule. The error message also suggests the wrong remedy.
* **About a third of the new regression assertions do not discriminate.** They pass on the unfixed `42b12b6` code: the BUG-01 GUI test, 22d (BOM), 22e (zero naive RMSE), and both 11c assertions (BUG-10, by source inspection).
* **The Gemini API key is still placed in the `curl.exe` command line and the URL query string.** I confirmed this at runtime with an intercepted `host()`. The report already lists this risk; I rate it P2.
* **Several statements in the fix report do not match the code.** Function names are wrong (`jdn_from_ymd`, `mda_sanitize_token` and `mda_date_serial` do not exist; the real names are `iso_to_days` and `mda_safe_filename_token`). The report says `refresh_all()` changed, but `refresh_ai_insights(allow_ai)` is what changed. It claims a `naive_rmse` guard in `ee_generate_offline_explanation` that does not exist, and the explanation engine has no such division to guard. It also says the fetch path "blocks slashes", but `/` is accepted.

There are no P0 or P1 findings. The release is reasonable for an educational and research desktop tool. The test suite gives more confidence than it has earned, though, and the walk-forward/AR alignment regression should be fixed before the next release.

---

## 2. Verified repository state

Command: `git branch --show-current; git rev-parse HEAD; git status --porcelain; git diff --stat` (all read-only)

| Item | Observed |
|---|---|
| Branch | `main` |
| HEAD | `42b12b63b39685b8e2264e6712652d279697d874` (`42b12b6`, as the report states) |
| Modified (unstaged) | `explanation_engine.sce`, `gui_app.sce`, `market_data_adapter.sce`, `model_engine.sce`, `test_explanation_engine.sce`, `test_gui_workflow.sce`, `test_market_data_adapter.sce`, `test_model_engine.sce`, `06_Sample_Outputs/benchmarks/benchmark_report.txt` |
| Diff size | 9 files, +373 / −55 |
| Untracked | `ANTIGRAVITY_STOCKVISION_{FIX_REPORT,FULL_AUDIT,STABILITY_ASSESSMENT}.md`, `CLAUDE_STOCKVISION_NEXT_BACKLOG.md`, `CURRENT_STATUS.md`, `NEXT_TASK.md` |
| Stashes | none |
| `git diff --check` | exit 0. Git warns that the 8 modified `.sce` files are LF in the working copy and "will be replaced by CRLF" (the agent rewrote them with LF; hygiene only) |
| `benchmark_report.txt` diff | Only the `Generated:` date line changed (25-Oct → 26-Nov). It comes from running the benchmark in place (see §7, F-8) |

All expected changes are present. The private `config/market_data_config.json` holds a **real 32-character Twelve Data key**. I checked its length and type without displaying it. Because of that key, I ran all suites in an isolated copy (§5.1).

---

## 3. Bug-by-bug verdicts

| Bug | Verdict | One-line basis |
|---|---|---|
| BUG-01 Ridge walk-forward / validated label | **PASS WITH LIMITATIONS** | The false `VALIDATED` label reproduces on baseline and is fixed. The claimed crash does **not** reproduce on baseline, and its regression test passes on unfixed code. Toggling Ridge now discards the whole comparison. |
| BUG-02 Snapshot metric mismatches | **PASS** | Theil U2 and WF std match independent calculations exactly (12 model×dataset, 3 WF). On baseline they were NaN and zeros. The 1-row and penny-stock guards work. No NaN/Inf in narratives on 5 datasets plus edge data. |
| BUG-03 Live / synthetic state leakage | **PASS** | On baseline, the synthetic analysis was **exported** under the Live label for US, NSE and BSE. Now data, analysis, cmp, bt, all 3 charts, the KPI strip and Export are reset or disabled. A minor misleading message remains (F-12). |
| BUG-04 JSON adapter robustness | **PASS WITH LIMITATIONS** | Numeric fields, `list` values, null bars and null/odd API keys are fixed. A few malformed shapes still raise raw Scilab errors, which the GUI catches. |
| BUG-05 Dates, gaps, CSV | **PASS WITH LIMITATIONS** | Calendar is exact (4,384 dates vs `datenum`), 11/11 gap boundaries correct, sorted rows aligned, ISO parsing strict. The BOM "defect" was never reproducible, and the added code and test 22d do nothing in practice. |
| BUG-06 Export parameter validation | **PASS** | 7 malformed inputs × 3 formats (.txt/.csv/.pdf) are all refused with clear messages and **no file written**. Side effect: Compare is now blocked by invalid strategy fields (F-10). |
| BUG-07 Numerical boundaries | **PASS** | On baseline, `-Inf%` appeared in the results panel and interpretation. Now it does not. The chart y-bounds floor works. Test 22e does not discriminate. A pre-existing Ridge near-zero-variance blow-up exists (F-14). |
| BUG-08 Gemini calls / temp files | **PASS WITH LIMITATIONS** | Baseline made one `curl` call per ordinary action. Now there are 0 across 12 ordinary actions. Temp files are deleted and CR is stripped. The **key is still in the process args and URL**, and the repo has no regression test for network isolation. |
| BUG-09 Underdetermined AR(p) | **PASS WITH LIMITATIONS** | The guard sits at the correct boundary (`ar_train ≥ p+2`). Baseline produced CI width ≈ 1e-9. **Regression:** Compare and Walk Forward hard-fail for lb ≥ 29 at n=120 (F-1). |
| BUG-10 Cache / URL token sanitization | **PASS WITH LIMITATIONS** | Path traversal is eliminated (baseline produced `../../ETC/PASSWD_…`). `& ? = #`, space, tab and `..` are rejected. Remaining issues: a deny-list instead of encoding, CR/LF and quotes accepted, cache-name collisions. |
| BUG-11 Provenance / labels | **PASS WITH LIMITATIONS** | Live and mock disclaimers, the mean-rank header and the subtitle are fixed. Still wrong: the About dialog omits Ridge, custom CSVs are labelled "Synthetic (Offline)", and the mock footers are inconsistent. |

---

## 4. Source files and functions inspected

All in `01_Source_Code/scilab_gui_app/`. Inspected means the source was read; executed means a harness or suite ran it.

| File | Functions (inspected unless noted; ★ = also executed by my harnesses) |
|---|---|
| `model_engine.sce` | `is_valid_number_string`★, `is_valid_calendar_date`★, `is_digits_only`★, `iso_to_days`★, `parse_iso_date`★, `load_dataset_impl`★ (BOM strip, sort, `serial_kept`, gaps), `data_quality_summary`★, `fit_ar_at`★, `predict_next_ar`★, `holt_recursion`★, `fit_es_at`★, `fit_ridge_at`★, `run_model`★ (AR guard), `rank_models`★, `compare_models`★, `walk_forward_all`★ (`min_train`), `format_model_results`★, `format_analytical_interpretation`★, `build_report_lines`★, `export_results_csv` (`Rough_Band_*`) |
| `market_data_adapter.sce` | `mda_load_config`★, `mda_default_config`★, `mda_project_root`, `mda_ensure_cache_dir`★, `mda_safe_filename_token`★, `mda_cache_path`★, `mda_read_cache`, `mda_write_cache`, `mda_sanitize_error`, `mda_to_double`★, `mda_parse_timeseries_response`★, `mda_fetch_market_data`★ (validation and URL build only; network stubbed), `mda_load_mock`★ |
| `explanation_engine.sce` | `ee_load_config`★, `ee_sanitize_error`, `ee_build_snapshot`★, `ee_generate_offline_explanation`★, `ee_build_grounding_prompt`, `ee_generate_ai_explanation`★ (with `host()` intercepted), `ee_explain`★ |
| `gui_app.sce` | `read_params`★, `invalidate`★, `on_dataset_changed`★, `on_fetch_market_data`★, `on_model_changed`★, `ensure_comparison`★, `adopt_selected_model_from_comparison`★, `on_compare`★, `on_walk_forward`★, `on_run_analysis`★, `on_run_backtest`★, `on_strategy_changed`★, `on_ai_mode_changed`★, `on_explain`★, `refresh_ai_insights`★, `refresh_all`★, `show_info_tab`★, `build_rep`★, `export_to`★, `on_export`★, `draw_comparison_chart`★, `use_custom_csv`★, `on_reset`★, `on_about`★ |
| Tests and tools | The diffs of all 4 modified tests; `run_reproducible_benchmark.sce`, `tools/test_benchmark_nocache.sce`, `tools/verify_e2e_release.sce` (output paths, exit logic, cache and config use) |

---

## 5. Reproduction method and evidence

### 5.1 Isolation, and why suites were not run in place

Running the suites in place is unsafe in this repository, for three reasons:
1. `run_reproducible_benchmark.sce` rewrites `06_Sample_Outputs/benchmarks/*`. This is why the date line in the working-tree `benchmark_report.txt` changed.
2. `verify_e2e_release.sce` deletes and rewrites `outputs/exports/e2e_audit_*`.
3. `test_market_data_adapter.sce` writes `MOCK_TEST_SYM_NASDAQ_65.json` into the real `cache/market_data/`, and some fetch-path tests resolve the **real** API key from `config/market_data_config.json`.

All runs therefore used byte-identical copies in the session scratchpad. Those directories are temporary:

```
# isolated copy of the working tree (excludes .git and the private config with the real key)
tar --exclude=./.git --exclude=./config/market_data_config.json -cf - . | (cd <SCRATCH>/iso/StockVision && tar -xpf -)
# SHA-1 manifest compared against the repo: identical apart from the excluded private config
# baseline tree = iso copy with the 8 changed files replaced by `git show 42b12b6:<path>` (read-only git)
# mutation tree = baseline sources + CURRENT test files  (do the new tests catch the old bugs?)
# runner (cwd = <tree>/01_Source_Code/scilab_gui_app):
timeout 900 "C:/Program Files/scilab-2026.1.0/bin/WScilex-cli.exe" -nb -f <script>.sce < /dev/null
# my harnesses run via a driver: try exec(<harness>) catch exit(3) end; exit(0)
```

With no config file in the copies, any accidental live fetch fails at "No Twelve Data API key" before any network I/O. No Gemini key exists anywhere: no `config/ai_config.json`, and no `GEMINI_API_KEY` or `STOCKVISION_AI_KEY` in the environment. In the GUI harness, `host`, `http_get` and `http_post` are replaced with counting stubs, which I verified are active. **No external HTTP request was made.**

### 5.2 Harnesses written for this audit (scratchpad, not added to the repo)

| Harness | Checks | Current | Baseline `42b12b6` |
|---|---|---|---|
| `repro_engine.sce` (BUG-02/04/05/07/09/10/11, engine level) | 134 | **130 pass / 4 fail** (the 4 are BUG-04 residue, F-6) | 70 pass / 63 fail |
| `repro_gui.sce` (BUG-01/03/06/07/08/11, live uicontrols, launched from a foreign CWD) | 83 | **82 pass / 1 fail** (key in curl args, F-2) | 31 pass / 52 fail |
| `sens_engine.sce` (do repo tests 22d/22e/22f discriminate?) | 3 | all pass | 22d **pass**, 22e **pass**, 22f fail |
| `ridge_rank.sce` (4- vs 5-model ranking; Holt row 2) | n/a | see §8 | n/a |
| Mutation run (current tests against baseline sources) | n/a | n/a | see §5.4 |

### 5.3 Key reproductions (baseline → current)

| Bug | Probe | Baseline result | Current result |
|---|---|---|---|
| 01 | LR → Compare → Ridge → Run Analysis | Results show **`VALIDATED`**, `build_rep().validated=T`, Ridge **not** in cmp | Not validated; `validated=F` |
| 01 | LR → Compare → Ridge → Walk Forward | **No crash**; status "Walk-forward validation complete: 5 fold(s)" | Same; cmp rows=5, analysis=RIDGE |
| 02 | `ee_build_snapshot` Theil U2, 4 models × 3 datasets | `Nan` (e.g. tech LR: `Nan vs 1.058040`) | Equal to independent `RMSE/RMSE_naive` to <1e-10 |
| 02 | WF dispersion vs `stdev(fold_rmse)` | zeros | Equal to <1e-10, non-zero |
| 02 | 1-row dataset / 2-row penny (1.00→1.15) | `Invalid index` / `0%` | `0` / `+15%` |
| 03 | Tech → Run/Compare/Backtest → Live US, NSE, BSE → Export | **Exported** `StockVision_LR_*.txt` with synthetic numbers under the Live label (all 3) | All state cleared, charts on placeholders, Export disabled ("Run Analysis first.") |
| 04 | Numeric OHLCV / heterogeneous `list` / `api_key:null` | `strtod: Wrong type` / `size: Wrong number…` / `mprintf…` error | Parsed (n=35) / parsed / `""` |
| 05 | 2025-02-20→03-04 (12 d) gap | flagged (proxy = 15) | not flagged |
| 05 | Descending CSV with a 23-day hole | `date_gaps=0` | `1`; date/open/close/volume aligned on all 40 rows |
| 05 | `+202-01-01`, `2025-+1-01`, `20.5-01-01`, `-025-01-01` | accepted | rejected |
| 05 | Real BOM (`EF BB BF`) CSV, LF and CRLF | **loads** (`mgetl` strips the BOM; first char code 68 = `D`) | loads |
| 06 | Buy=`abc` → `export_to(.txt/.csv/.pdf)` | `Unknown field : buy` | "Buy threshold must be a plain number (got [abc])", no file written |
| 07 | Trend-then-flat series (naive RMSE=0, model RMSE>0) | Results: `does NOT beat naive (-Inf%)` ×4 models; interpretation: `outperformed … by -Inf%` | `zero baseline error (flat test prices)`; no NaN/Inf |
| 08 | AI mode + Run / Compare / WF / Backtest / Strategy | **1 `curl` call each**; `sv_ai_req.json` left in TMPDIR | 0 calls; temp files removed after Explain |
| 08 | Mock response with `\r\n` | CR retained | CR stripped |
| 09 | AR(10), `split_cal=20/21` (ar_train 10/11) | Accepted, **CI width 9.8e-10 / 1.1e-9**, resid sd ~1e-14 | Rejected with a clear message; `split_cal=22` accepted (df=1) |
| 10 | `mda_cache_path("../../etc/passwd")` | `../../ETC/PASSWD_NASDAQ_120.json` | `____ETC_PASSWD_NASDAQ_120.json` |
| 11 | Interpretation disclaimer, live/mock | "Bundled datasets are synthetic" | "Market data supplied by Twelve Data…" / "Offline mock market fixture…" |
| 11 | Explanation table header | "Sorted by Test RMSE" (rows actually in mean-rank order) | "Ordered by Mean Benchmark Rank" (rows verified against `rank.order`) |

### 5.4 Do the new regression tests detect the defects? (mutation run)

The current test files were run against the baseline sources:

| Suite | Result on baseline sources | Assessment |
|---|---|---|
| `test_gui_workflow.sce` | 2 FAIL (live dropdown, `build_rep`). **BUG-01 check reports `OK`** | The BUG-01 test does not discriminate |
| `test_model_engine.sce` | Fails at 22a (ISO). Probed separately: 22b, 22c and 22f fail on baseline (good); **22d BOM and 22e zero-RMSE pass on baseline** | 22d and 22e do not discriminate. 22e uses a fully constant series where model RMSE is also 0 (0/0 is already printed as `n/a`), and it greps only for `-Inf` |
| `test_explanation_engine.sce` | 3 FAIL plus `Invalid index` on the 1-row case | Discriminating |
| `test_market_data_adapter.sce` | Crashes at 11a (`size: Wrong number…`) | 11a and 11b discriminate. **11c does not** (source inspection): `basename()` never contains `/`, and any error, including "no API key", satisfies the fetch assertion. On baseline, with the real config present, that call would also go out to the network. |

---

## 6. Test results (actual counts and exit codes)

All runs used the isolated copy with Scilab 2026.1.0 and `-nb -f`, launched from the app directory.

| Suite | Passed | Failed | Skipped | Exit | Time |
|---|---:|---:|---:|---:|---:|
| `test_model_engine.sce` | 317 | 0 | n/a | 0 | 30 s |
| `test_market_data_adapter.sce` | 96 | 0 | n/a | 0 | 5 s |
| `test_gui_workflow.sce` | 61 | 0 | n/a | 0 | 20 s |
| `test_forecasting_phase2.sce` | 93 | 0 | n/a | 0 | 12 s |
| `test_explanation_engine.sce` | 87 | 0 | n/a | 0 | 17 s |
| `test_statistical_integrity_phase5.sce` | 54 | 0 | n/a | 0 | 11 s |
| **Core total** | **708** | **0** | n/a | all 0 | |
| `run_reproducible_benchmark.sce` (cached) | 95 | 0 | 0 | 0 | 9 s |
| `tools/test_benchmark_nocache.sce` | 91 | 0 | 0 | 0 | 14 s |
| `tools/verify_e2e_release.sce` (cached) | 54 | 0 | 0 | 0 | 6 s |
| `tools/verify_e2e_release.sce` (`STOCKVISION_NO_CACHE=1`) | 52 | 0 | 2 | 0 | 8 s |
| GUI stress (Antigravity "8 passed") | **NOT VERIFIED** | n/a | n/a | n/a | That harness is not in the repo. My 83-check GUI harness replaced it: 82/1, with a cross-directory launch, a single window, and a clean `delete(gui.fig)` leaving 0 windows. |

All expected counts match exactly. I also checked determinism: the regenerated `benchmark_summary.csv` and `benchmark_detailed_folds.csv` are **byte-identical** to the committed files, and `benchmark_report.txt` differs only in its date line.

Notes on the harnesses:
* `tools/test_benchmark_nocache.sce` never reaches its own verdict. It `exec`s the benchmark, which calls `exit()`. The strings "Regression Assertion Verification" and "REGRESSION TEST PASSED" occur 0 times in the log, so its `n_bm_pass >= 90` floor is dead code. The exit code is the inner benchmark's.
* An uncaught `error()` in a `-nb -f` script leaves `WScilex-cli` waiting at the prompt, even with stdin at EOF. I saw this with my own first harness, which hung until killed. CI needs a try/catch driver or a timeout.

---

## 7. Regressions and newly discovered defects

| ID | Sev | Finding | Evidence |
|---|---|---|---|
| F-1 | **P2** | **BUG-09 regression: Compare and Walk Forward hard-fail.** `walk_forward_all` uses `min_train = max(round(0.4n), 40, lb+30)`, which gives `ar_train = min_train − lb`. When `min_train < 2·lb+2` the new `run_model` guard throws, and the **whole** comparison fails, non-AR models included. This happens at lb ≥ 29 with n=120 (the default live `outputsize`) and lb=60 with n=300. The GUI accepts lb 2–60. The message ("Raise the train share…") is wrong for walk-forward, where the train share has no effect. On baseline these setups ran silently with degenerate AR fold fits, so the new behaviour is honest but abrupt. | `compare_models` executed: n=120 lb=28 OK; **lb=29 and lb=35 FAILED**; tech n=300 lb=59 OK; **lb=60 FAILED**. All were OK on baseline. |
| F-2 | **P2** | **The Gemini key is in the `curl.exe` command line and the URL query.** It is visible to any local process listing for up to `timeout_seconds` (15 s), and the URL may be logged by proxies. Gemini accepts the key in an `x-goog-api-key` header instead. | Intercepted command: `curl.exe -s --max-time 15 -X POST … "https://generativelanguage.googleapis.com/v1beta/models/gemini-1.5-flash:generateContent?key=<KEY>" > "…sv_ai_resp.txt"` |
| F-3 | **P2** | **Several regression tests do not discriminate** (BUG-01 GUI, 22d, 22e, 11c). They give false confidence for BUG-01, the BOM claim, BUG-07 and BUG-10. | §5.4 |
| F-4 | **P2** | **The suites are not hermetic.** In-place runs rewrite tracked `06_Sample_Outputs/benchmarks/*`, delete and recreate `outputs/exports/e2e_audit_*`, write test files into the real `cache/`, and fall back to the real `config/market_data_config.json`. The repo has no regression test for "no network on ordinary actions" (BUG-08). | §5.1, §6. The `benchmark_report.txt` date-only diff in the working tree comes from this. |
| F-5 | P3 | The BOM fix and test 22d do nothing: Scilab 2026.1.0's `mgetl` strips BOMs. The "BOM CSV fails" claim does not reproduce. | Baseline loads real BOM CSVs, both LF and CRLF |
| F-6 | P3 | **BUG-04 residue.** `values` given as a JSON string or number fails with `isfield: Wrong type…`; a numeric `status` fails in `convstr`; a numeric `message` fails with `%c_a_s` undefined. These are raw Scilab errors, not "Market data …" messages. `on_fetch_market_data` catches them, so the GUI does not crash. | `repro_engine` 4 FAIL lines (present on both versions) |
| F-7 | P3 | **BUG-10 is a deny-list with no URL encoding.** CR, LF, `"`, `'`, `;`, `\|`, `<>`, `%`, `+` and `\` all reach the URL builder. `%26` is decoded inside the value server-side, so it is not parameter injection. Cache names collide: `EUR/USD`, `EUR_USD` and `EUR USD` map to the same file. Path traversal itself is fixed. | 19 tokens × {symbol, exchange} probed with the API key empty and the network stubbed |
| F-8 | P3 | `test_benchmark_nocache.sce`'s own verdict block is unreachable (inner `exit()`). | §6 |
| F-9 | P3 | **BUG-01 fix is conservative.** Any change *to or from* Ridge, for example Ridge → AR after a 5-model compare, discards the whole comparison (`invalidate("all")`). Correct, but it costs a full recompute. | GUI harness: "switch Ridge→AR after 5-model compare: has(cmp)=F" |
| F-10 | P3 | **New side effect of BUG-01/06.** `adopt_selected_model_from_comparison` now calls `error()` on invalid strategy fields, and it runs inside `on_compare`'s try. So an invalid Buy box makes Compare report "Comparison failed…" even though `app_state.cmp` **was** computed. The panels still say "No comparison yet", which leaves hidden state. On baseline, Compare succeeded. | GUI harness note: `has(cmp)=T`, `lb_cmp=[No comparison yet.]`, status "Comparison failed: Buy threshold…" |
| F-11 | P3 | **BUG-11 residue.** The About dialog still says "Linear Regression, AR and Holt…" with no Ridge, and "Bundled data is synthetic". A user's custom CSV gets `dq.provider="Synthetic (Offline)"` and `source_mode=SYNTHETIC`. For mock data, `build_report_lines` says "Bundled datasets are synthetic" while the interpretation says "Offline mock market fixture". | `gui_app.sce:1222-1228`; harness notes |
| F-12 | P3 | Clicking Fetch Live with no key on an empty Live placeholder shows "Active Dataset Preserved… You can continue offline analysis… Click Run Analysis", but no dataset is loaded and Run is disabled. | GUI harness note |
| F-13 | P3 | **BUG-08 UX.** With the AI tab visible, changing the AI-mode dropdown triggers a cloud request (`refresh_ai_insights(%t)`). This was confirmed by source inspection only: in my run the active tab had switched to "asm", so 0 calls were observed. An explicit AI explanation is overwritten by the offline text on the next `refresh_all()`, for example after Run Backtest. `cfg.model`, `base_url` and `timeout_seconds` from `ai_config.json` are not validated before going into the `host()` shell string. That config is local and trusted, but quoting is fragile. | `gui_app.sce:1077-1091`, `explanation_engine.sce:949-958`; harness: "explicit AI output still shown after Run Backtest: F" |
| F-14 | P3 (pre-existing) | **Ridge standardization guards only `sigma == 0` exactly.** A near-zero training variance, for example a constant first difference in a linear trend, inflates out-of-sample z-scores. On a trend-then-flat series, Ridge RMSE is **31,762.8** versus 0.50 for LR. This happens on both versions and is outside the remediation's scope. | `fit_ridge_at` (`sigma(sigma == 0) = 1`); GUI harness BUG-07 lines |
| F-15 | P3 | The fix report's descriptions don't match the code: function names, the `refresh_all` change, the `naive_rmse` guard, "blocks slashes", and the BUG-01 crash and BOM root causes (see §1). The 8 modified files were also saved with LF line endings in a CRLF checkout. | Diff review |
| F-16 | Info | `parse_iso_date("0000-01-01")` is accepted (year 0). Harmless for market data. | Harness note |

---

## 8. Security and numerical-correctness assessment

**Security**
* **Path traversal (BUG-10):** fixed. 14 adversarial tokens, including `../../etc/passwd`, `..\..\Windows`, `C:\Windows`, `....//` and `"`, all stay inside the cache directory.
* **URL parameter injection:** the delimiters `& ? = #`, space, tab and `..` are rejected before the URL is built. Control characters and quotes are not (F-7). The edit box is single-line, so CR and LF are mainly a risk for programmatic callers.
* **Credential exposure:**
  * Twelve Data: the key goes in the URL query of an in-process `http_get`, and error text is masked by `mda_sanitize_error`.
  * Gemini: the key goes in the **process command line** and the URL (F-2).
  * The cache payload holds `_cache_meta` (symbol, exchange, size), not the key.
  * The benchmark's probe prints only "detected" or "unconfigured".
  * No key was displayed or written during this audit.
* **Accidental network activity:** after the fix, 0 `host()` calls across 12 ordinary GUI actions in AI mode. Explain Forecast makes exactly 1 call. Baseline made 1 call per ordinary action.
* **Temp files:** the request and response files are now deleted after each call, and their paths are per-session (`SCI_TMP_*`).

**Numerical correctness**
* **Calendar:** `iso_to_days` agrees with Scilab `datenum` on all 4,384 dates I tested, covering 1600, 1700, 1899, 1900, 1999, 2000, 2001, 2023, 2024, 2025, 2100 and 2400. All 11 `>14`-day gap boundaries are correct, including leap February, the non-leap 1900, the leap 2000, and year boundaries.
* **Sort alignment:** on a 40-row descending CSV with distinct values per row, dates, open, close and volume stay aligned and the gap is detected.
* **Snapshot metrics:** Theil U2 and WF std equal independent recomputations to within 1e-10 across 3 datasets and 4 models.
* **AR rank guard:** the boundary is exact. `ar_train = p+2` is accepted with df=1 and a wide but finite interval; `p+1` and below are rejected. On baseline, `ar_train = p` and `p+1` produced zero-width intervals (≈1e-9).
* **Zero naive RMSE:** no `±Inf` or NaN reaches the results, interpretation or AI panels. The chart floor of 1e-6 works. With NaN entries, `max` ignores the NaN, giving 1.25; with all NaN the floor applies.
* **No look-ahead added.** Walk-forward slicing, train-only scaling and the common test window are unchanged by the diff. The benchmark CSVs are byte-identical, so model numerics are unchanged on the benchmark datasets.
* **Holt row 2** (`T(1)=close(2)-close(1)`, which forces `fcst(2)=close(2)`): this is a one-sample in-sample look-ahead seed. It reduces the residual SD by **0.21 %** on tech (2.7924 vs 2.7983), which is negligible. I agree with the reported "low" severity.
* **Ridge-dependent ranking:** adding Ridge changes the *reported* mean ranks of LR, AR and ES (for example, tech LR 2.83 → 3.50). On all 5 datasets I tested (tech, blue-chip, volatile, cached AAPL, cached INFY) it did **not** change the best model or the relative order of Naive, LR, AR and ES. The rank-based metric is not independent of irrelevant alternatives, so the order could change in principle. I would not rate this as more serious than reported.
* **`Rough_Band_*` columns:** these duplicate the 95 % interval values, but the column names contradict each other: "Prediction_Interval_95" and "NOT_a_true_prediction_interval" label the **same** numbers, including exact t-intervals for LR, AR and Ridge. This is a labelling issue (P3), not a numerical one.

---

## 9. Remaining risks ranked P0–P3

| Rank | Risk |
|---|---|
| **P0** | None |
| **P1** | None |
| **P2** | F-1 Walk-forward/AR guard misalignment hard-fails Compare and Walk Forward on valid GUI inputs. F-2 Gemini key in process args and URL. F-3 Non-discriminating regression tests. F-4 Non-hermetic suites (they rewrite tracked artifacts, use the real cache and config, and have no network-isolation regression test). |
| **P3** | F-5 BOM no-op. F-6 Malformed-payload raw errors. F-7 URL deny-list and cache collisions. F-8 Dead verdict in the nocache wrapper. F-9 Comparison discarded on Ridge toggle. F-10 Compare blocked by invalid strategy fields, with hidden cmp. F-11 About, custom-CSV and mock provenance labels. F-12 Misleading no-key message. F-13 AI dropdown triggers a request, AI text is overwritten, unvalidated AI config in the shell string. F-14 Ridge near-zero sigma (pre-existing). Holt row 2 (0.21 %). Contradictory `Rough_Band_*` labels. Large monolithic files (`model_engine.sce` 2,618 lines, `gui_app.sce` 1,518 lines). Stale documentation: README still lists 311, 91, 58, 83, 70 and 56 checks, versus 317, 96, 61 and 87 now. Duplicate screenshots: 3 PNGs identical at 51,625 B and 5 identical at 67,369 B. Report inaccuracies (F-15). |

The risks in the original report: (a) the curl and query-string key is confirmed and stays P2. (b) The Ridge-excluded comparison is about as serious as reported (§8). (c) Holt row 2 is negligible, as reported. (d) `Rough_Band_*` is slightly worse than reported, because the labels contradict each other. (e) and (f) are accurate. The two risks the original report missed and that matter more are **F-1** and **F-3/F-4**.

---

## 10. Recommended next engineering task

**Make the verification suite hermetic and discriminating, and fix the walk-forward/AR alignment (F-1) behind a test that fails on the current code.**

Concretely:
1. Route all test and benchmark outputs to `TMPDIR` by default. Make in-place writes to `06_Sample_Outputs/` an explicit opt-in.
2. Force tests to use a stub config with an empty key and a stub cache directory, and stub `http_get`, `http_post` and `host` in every suite.
3. Add a regression test asserting zero network calls on ordinary GUI actions in AI mode.
4. Replace the BUG-01, 22d, 22e and 11c assertions with ones that **fail on `42b12b6`**, and keep a mutation check in CI that runs the current tests against the baseline sources.
5. Fix the nocache wrapper's unreachable verdict.
6. In the same change, align `walk_forward_all`'s `min_train` with `2·lb+2`, or mark AR as N/A per fold instead of failing the whole comparison, and correct the error message.

**Rationale.** Every later fix depends on the test signal, and right now about a third of the new assertions would pass on broken code. The suites can also silently overwrite tracked artifacts or reach a real API key. F-1 is the only user-visible functional regression introduced by this change set, and a discriminating test can pin it immediately. Moving the Gemini key into a header (F-2) should come next.

---

## 11. Confirmation: no modifications and no Git operations

* **No source, test, data, cache, config, PDF, screenshot or output file was modified, created or deleted in the repository**, apart from creating this report and its `reports/audit/` directory. Proof: SHA-1 manifests of all 97 repository files, taken before and after every test run, are **identical**. `git status --porcelain` after the audit shows exactly the same 9 modified and 6 untracked entries as before, plus this new report.
* **No Git write operations were performed:** no `add`, `commit`, `stash`, `checkout`, `reset`, `push` or other write. Only read-only commands were used: `status`, `diff`, `rev-parse`, `branch --show-current`, `show 42b12b6:<path>` (output redirected to the scratchpad) and `stash list`.
* **No external Twelve Data or Gemini API calls were made.** Suites ran in a copy without the private config. No Gemini key exists. Network primitives were stubbed in the GUI harness, which recorded 0 `http_get` or `http_post` attempts.
* **The API key was never displayed.** Only its length and type were checked.
* All test writes went to the isolated scratchpad copies or to Scilab's per-session `TMPDIR`.
