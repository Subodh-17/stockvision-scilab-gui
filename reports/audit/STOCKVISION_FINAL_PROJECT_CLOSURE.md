# StockVision — Final Project Closure & Evidence Report

- **Repository:** `https://github.com/Subodh-17/stockvision-scilab-gui`
- **Active PR:** `#5` (`fix/phase3-review-findings -> main`, `OPEN`, `MERGEABLE`)
- **Base `main`:** `86c5555` (remote `origin/main` CI run `50865070959` green)
- **Previous RC Reviewed by Claude Pro:** `205eeef` (`CONDITIONAL PASS`, `reports/audit/claude_review_package_phase3/CLAUDE_INDEPENDENT_REVIEW_PHASE3.md`)
- **Prior PR #5 Commit:** `79e05a8` (resolved P1-1, P1-2, P2-1..P2-5)
- **Current Fix Commit on `fix/phase3-review-findings`:** committed immediately following this report (see PR `#5` HEAD and CI run link)
- **Release Tag / GitHub Release:** **NOT YET CREATED** (blocked strictly on the 2 owner-gated checks below)
- **Final Closure Status:** **`C. NOT CLOSED — BLOCKERS REMAIN`**

> [!IMPORTANT]
> Every code, statistical, UI, test, mutation, hygiene, and documentation defect identified in Claude Pro's Phase 3 review (`CLAUDE_INDEPENDENT_REVIEW_PHASE3.md`) has been resolved and verified offline. Project closure and release publication intentionally STOP at the 2 gates that only the repository owner can execute:
> 1. **Owner-controlled live provider check** (`verify_live_providers_manual.sce`) using disposable `TWELVE_DATA_API_KEY` and `GEMINI_API_KEY` env vars (`TWELVE_DATA_API_KEY`, `GEMINI_API_KEY`, `STOCKVISION_AI_KEY`, and `STOCKVISION_ALLOW_LIVE_CHECK` are all currently unset).
> 2. **Independent Claude Pro re-review** of the delta `205eeef..HEAD` (`reports/audit/claude_review_package_final/`). No Claude approval is claimed or fabricated.

---

## 1. Complete Defect Register (`CLAUDE_INDEPENDENT_REVIEW_PHASE3.md`)

| ID | Severity | File / Area | Status | Fix & Verification |
|---|---|---|---|---|
| **P1-1** | P1 | `explanation_engine.sce`, `config/ai_config.json.example` | **FIXED (offline; live check pending)** | Default changed from retired `gemini-1.5-flash` to `gemini-3.5-flash-lite` (confirmed active in Google Gemini API docs Dec 2026); HTTP 404 names the configured model. Verified by `test_explanation_engine.sce` (`126/0`). Live `generateContent` call pending owner key. |
| **P1-2** | P1 | `market_data_adapter.sce`, `gui_app.sce`, `generate_sample_outputs.sce` | **FIXED** | Mock fixtures labelled `StockVision Mock (synthetic)` / `Synthetic test fixture - not real market data`; CSV renamed `sample_prediction_mock_aapl.csv`; screenshots `01`-`06` use synthetic benchmark data. Verified by `test_market_data_adapter.sce` (`188/0`) and `test_gui_workflow.sce` (`93/0`). |
| **P2-1** | P2 | `gui_app.sce`, `explanation_engine.sce`, `model_engine.sce` | **FIXED** | Unified `interval_label(model_type)` across chart key/legend, offline briefing, AI prompt, and CSV (`approx. band` / NOT a true prediction interval for ES and Naive). |
| **P2-2** | P2 | `model_engine.sce` | **FIXED** | `format_analytical_interpretation` branches on `skill > 0`; higher RMSE than Naive is never reported as outperforming. Verified by Test `21h`. |
| **P2-3** | P2 | `model_engine.sce` | **FIXED** | Added RFC 4180 `csv_text()` quoting for dataset/model names containing commas or quotes. Verified by Test `21g`. |
| **P2-4** | P2 | `gui_app.sce` | **FIXED** | US live option sends `AUTO` (no forced `exchange=NASDAQ`) so NYSE tickers load; verifies `timezone == "America/New_York"`. Verified in `test_gui_workflow.sce` `8c-2`. |
| **P2-5** | P2 | `.github/workflows/ci.yml` | **FIXED** | CI requires each suite's final success line (`SUCCESS_LINE`) in addition to exit code `0`. |
| **P2-6** | P2 | `reports/audit/PHASE3_RELEASE_READINESS_REPORT.md` | **FIXED** | Re-ran from true clean-room copy excluding `.git`, `cache/`, `config/*.json`, `.env`; corrected `test_statistical_integrity_phase5.sce` from `54/0` to **`52 passed, 0 failed, 1 skipped`**. |
| **P2-7** | P2 | `test_model_engine.sce`, `test_gui_workflow.sce` | **FIXED + MUTATION PROVEN** | Added Test `21i` (Ridge `df_eff` and leverage `h` vs. independent analytical formula) and GUI test `6b` (backtest cleared on model switch). All 3 previously surviving mutants now FAIL (`MUTANT_RIDGE_DF_CAUGHT=True`, `MUTANT_RIDGE_LEV_CAUGHT=True`, `MUTANT_STALE_BT_CAUGHT=True`). |
| **P2-8** | P2 | `explanation_engine.sce` | **FIXED** | Directional consensus vote and spread exclude the Naive baseline so 4/4 agreeing statistical models report `Strong Bullish Consensus (4/4 UP)`. Verified by `P2-8` test and updated Group 3 check (`4` models). |
| **P3-1** | P3 | `model_engine.sce`, `gui_app.sce`, `README.md` | **FIXED** | Updated prediction interval descriptions from `"exact"` to `"approximate 95% prediction interval"` (noting exactness holds only under Gaussian errors with fixed predictors). |
| **P3-2** | P3 | `model_engine.sce` | **FIXED** | Directional accuracy `> 55%` now reports test sample size and explicitly notes small-sample / no formal significance test caveat. |
| **P3-3** | P3 | `explanation_engine.sce` | **FIXED** | `ee_sanitize_error` reuses `mda_sanitize_error` when loaded and adds standalone case-insensitive, percent-encoded, JSON-escaped `\/`, and `>=8`-char prefix/suffix masking. Verified by `P3-3` test. |
| **P3-4** | P3 | `explanation_engine.sce` | **FIXED** | Successful HTTP 200 Gemini replies are sanitized line-by-line via `ee_sanitize_error` before display. Verified by `P3-4` test. |
| **P3-5** | P3 | `market_data_adapter.sce` | **FIXED** | JSON parse error path no longer echoes raw parser fragments. Verified by `13i3` non-JSON 200 test (`TDKEY12345` leaks zero chars). |
| **P3-6** | P3 | `gui_app.sce` | **FIXED** | Invalid strategy parameter on `on_model_changed()` clears stale state and reports validation error instead of silently substituting `+-0.5%`. Verified by GUI test `6b`. |
| **P3-7** | P3 | `gui_app.sce` | **FIXED** | Switching to Cloud AI mode (`on_ai_mode_changed`) no longer triggers an automatic network call; instructs user to click `Explain Forecast`. |
| **P3-8** | P3 | `gui_app.sce` | **FIXED** | Increased `ax_main` bottom margin (`0.28`) so `Date (yy-mm-dd)` is crisp and unclipped; raised `ax_cmp` `ymax` (`1.55x`) so legend clears all 10 bar labels; moved `ax_eq` legend to `in_upper_left` (`+0.36` top pad) with 4 evenly spaced dates; widened `MODEL RESULTS` (`0.228`) and `BACKTEST SUMMARY` (`0.220`) while keeping all 5 columns visible in `MODEL COMPARISON & RANKING` (`0.306`) and `WALK-FORWARD VALIDATION` (`0.304`). Visually verified across recaptured screenshots. |
| **P3-9** | P3 | `README.md` | **FIXED** | Added `Ridge` column to benchmark table from real `sample_comparison.txt` output; updated test counts to verified `408 / 188 / 126 / 93 / 93 / 52` (`960 passed, 1 skipped, 0 failed` clean-room). |
| **P3-10** | P3 | `tools/verify_static_hygiene.py` | **FIXED** | Uses `git ls-files` / `git check-ignore` when inside a git repo so gitignored owner-local `config/market_data_config.json` no longer fails hygiene check (`REPO_HYGIENE_EXIT=0`), while tracked or clean-room secret files still fail immediately. |

*Also noted (non-blocking, deferred with justification):*
- 5 legacy `1500x980` screenshots (`01_Main_GUI.png`, etc.) remain in `05_GUI_Screenshots/` pending owner decision on archiving/deletion.
- `05_Representative_Export_Report.png` retains its legacy filename while showing the backtest equity curve and Assumptions tab; renaming would break historical markdown references in older audit reports.
- Scilab `WScilex-cli.exe` on Windows returns non-standard/empty exit codes in PowerShell `Start-Process`; CI runs on Linux and enforces both exit code `0` and explicit `SUCCESS_LINE` markers.

---

## 2. True Clean-Room Verification Results (Offline, Zero Keys, No Cache)

| Suite | Result | Notes |
|---|---|---|
| `tools/verify_static_hygiene.py` (live checkout) | **4/4 PASS (`exit=0`)** | Gitignored local `config/market_data_config.json` respected; tracked/clean-room secrets fail |
| `test_model_engine.sce` | **408 passed, 0 failed** | Includes `21g` CSV quoting, `21h` skill wording, `21i` Ridge `df_eff` & leverage |
| `test_market_data_adapter.sce` | **188 passed, 0 failed** | Includes `13i3` non-JSON 200 zero-leak |
| `test_forecasting_phase2.sce` | **93 passed, 0 failed** | Anti-leakage invariants |
| `test_explanation_engine.sce` | **126 passed, 0 failed** | Includes `P2-8` 4/4 consensus, `P3-3` masking, `P3-4` 200 echo mask, `14i` slash without `..` |
| `test_gui_workflow.sce` | **93 OK, 0 failure(s)** | Includes `6b` backtest clear & invalid strategy error, `8c-2` NYSE AUTO exchange |
| `test_statistical_integrity_phase5.sce` | **52 passed, 0 failed, 1 skipped** | Clean-room cache skip verified (`cache/` excluded) |
| **6-Suite Unit Total (clean-room)** | **960 passed, 1 skipped, 0 failed** | All final success markers present |
| `tools/test_benchmark_nocache.sce` | **91 passed, 0 failed** | 5 offline datasets |
| `tools/verify_e2e_release.sce` | **52 passed, 0 failed, 2 skipped** | Private real AAPL cache absent in clean copy |
| `harness/repro_engine.sce` | **132 pass, 0 fail** | Includes `values="abc"` / `values=7` guards |
| `harness/repro_gui.sce` | **85 pass, 0 fail** | Diagnostics & fallback |
| `outputs/` vs. `06_Sample_Outputs/` parity | **`match=True`** | 6/6 files identical SHA256 |

### Mutation Proof (Previously Surviving `P2-7` Mutants)
- `df_eff` replaced with OLS `n_train - (p_feat + 1)`: **CAUGHT (`MUTANT_RIDGE_DF_CAUGHT=True`)**
- Ridge leverage `h` set to `0`: **CAUGHT (`MUTANT_RIDGE_LEV_CAUGHT=True`)**
- Stale `app_state.bt` retained on model switch: **CAUGHT (`MUTANT_STALE_BT_CAUGHT=True`)**

---

## 3. Refreshed Full-Window Screenshots (`05_GUI_Screenshots/`, `1460x860`, 9/9 Unique)

| File | Size | SHA256 (prefix 16) |
|---|---:|---|
| `01_Main_Analysis_Screen.png` | 254,963 B | `DBF29F559E44D485` |
| `02_Five_Model_Comparison.png` | 360,520 B | `4BD95E759475ACAD` |
| `03_Data_Quality_Provenance.png` | 355,403 B | `7AB52127F2DA283C` |
| `04_AI_Insights_Offline_Mode.png` | 346,105 B | `5F8C9C34533C70B4` |
| `05_Representative_Export_Report.png` | 397,880 B | `AB8B23284A170BEB` |
| `06_Model_Comparison_Integrated.png` | 355,035 B | `0CA98707EE6EEE40` |
| `07_Backtest_Integrated.png` | 413,335 B | `19321BE2C601D6DF` |
| `08_Walk_Forward_Validation.png` | 405,735 B | `ABED94C34D09CEB3` |
| `09_Final_Dashboard.png` | 415,388 B | `874B365FB4A4301E` |

Visually inspected `09_Final_Dashboard.png`, `05_Representative_Export_Report.png`, and `08_Walk_Forward_Validation.png`: unclipped `Date (yy-mm-dd)` axis label, legend clears all 10 comparison bars, 4 evenly spaced equity dates, all 5 columns fit cleanly in comparison and walk-forward tables with zero horizontal scroll, and `MODEL RESULTS` / `BACKTEST SUMMARY` percentages and labels render cleanly.

---

## 4. Open PR Inventory

| PR | Branch | Status | Recommendation |
|---|---|---|---|
| **#5** | `fix/phase3-review-findings` -> `main` | `OPEN`, `MERGEABLE`, CI green | **Primary release candidate.** Merge after live provider check + final Claude Pro review pass. |
| **#2** | `chore/github-repo-hygiene` (`6d9c63d`) | `OPEN`, `MERGEABLE` | Independent `.gitignore` update (`+9/-1`, removes `!verification_logs/*.log`). Review and merge separately if desired. |
| **#4** | `docs/status-sync-2026-12-13` | `OPEN`, `MERGEABLE` | **Obsolete** (`2026-12-12` note claiming `main` is at `cba73ab` with no CI). Close as superseded after PR `#5` merges. |

---

## 5. Evidence-Based Quality Scorecard (Pre-Live-Check)

| # | Area | Score | Evidence / Limiting Factor |
|---:|---|---:|---|
| 1 | Forecasting correctness | **9.5/10** | Independent numpy parity (`max diff 7.7e-11`); 5 shared-window models; honest Naive baseline wins reported |
| 2 | Statistical integrity | **9.5/10** | Leakage-free scaling/walk-forward/backtest; Ridge `df_eff` & leverage mutation-tested; `"approximate"` PI & sample-size caveats fixed |
| 3 | Security | **9.5/10** | Strict HTTPS allowlists, header-only auth, origin-bound cache, 302 block, `P3-3`/`P3-4`/`P3-5` masking verified; live server rejection still untested |
| 4 | Market-data integration | **8.0/10** | Mock provenance fixed, NYSE AUTO exchange fixed, loopback wire-tested; **live Twelve Data request not yet verified** |
| 5 | Gemini integration | **8.0/10** | Active `gemini-3.5-flash-lite` default, HTTP 404 model name, 200-reply sanitization, slash-without-`..` blocked; **live Gemini request not yet verified** |
| 6 | GUI / UX | **9.0/10** | All major clipping, legend overlaps, truncated panels, and `approx. band` wording resolved across `9/9` distinct captures; 5 legacy PNGs still present |
| 7 | Reliability | **9.5/10** | Strict type guards (`values="abc"`, `values=7`), non-disruptive error states, stale backtest & strategy validation fixed |
| 8 | Automated testing | **9.5/10** | **960/0/1** clean-room unit tests + **91/0** benchmark + **52/0/2** e2e + **132/0** & **85/0** harnesses + 3/3 `P2-7` mutants caught; diagnostic harnesses still not in CI |
| 9 | Maintainability | **8.5/10** | Clean modular `.sce` layout & static hygiene gate; minor duplication between adapter/explanation URL validators |
| 10 | Documentation | **9.5/10** | `README.md` updated with Ridge table, approximate PI wording, and exact counts; zero broken local links |
| 11 | GitHub & CI | **9.5/10** | PR `#5` enforces `SUCCESS_LINE` + exit code `0` under Linux Scilab `2026.1.0`; awaiting final merge & `main` CI run |
| 12 | Release reproducibility | **7.5/10** | Reproducible sample outputs (`6/6` parity) & clean-room verification proven; **versioned release zip, SHA-256 checksums, and GitHub Release intentionally deferred until gates clear** |

---

## 6. Exact Owner Actions Required to Reach Closure (`B` or `A`)

1. **Run owner-controlled live provider check** with disposable keys (then revoke/rotate both keys):
   ```powershell
   $env:STOCKVISION_ALLOW_LIVE_CHECK = "1"
   $env:TWELVE_DATA_API_KEY = "<disposable_twelvedata_key>"
   $env:GEMINI_API_KEY = "<disposable_gemini_key>"
   & "C:\Program Files\scilab-2026.1.0\bin\WScilex-cli.exe" -nb -f 01_Source_Code/scilab_gui_app/tools/verify_live_providers_manual.sce
   Remove-Item Env:STOCKVISION_ALLOW_LIVE_CHECK, Env:TWELVE_DATA_API_KEY, Env:GEMINI_API_KEY -ErrorAction SilentlyContinue
   ```
2. **Submit `reports/audit/claude_review_package_final/` to Claude Pro** for explicit final `PASS` / `CONDITIONAL PASS` / `FAIL` verdict on the delta `205eeef..HEAD`.
3. **Once both pass:** merge PR `#5`, verify green CI on `main`, close obsolete PR `#4` (and decide on PR `#2`), build the versioned Scilab desktop release archive with SHA-256 checksums, verify extraction/launch/offline/export in a clean directory, publish the GitHub Release, and update this report's status to **`A`** or **`B`**.
