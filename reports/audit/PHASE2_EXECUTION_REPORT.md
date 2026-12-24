# StockVision Phase 2 Execution Report

- **Repository:** `Subodh-17/stockvision-scilab-gui`
- **Date:** 2026-12-24
- **Base Divergence:** Local `main` `ade0db5` (1 ahead) vs `origin/main` `86c5555` (2 behind, merge base `0f549a8`)
- **Reconciliation Commit:** `823ac51` (`merge(security,ci): reconcile local ade0db5 with origin/main 86c5555`)
- **Policy:** Local implementation and verification only; no push, no PR merge/close, no release publication, no live API calls, and all 8 pre-existing untracked Markdown files preserved.

---

## 1. Git Reconciliation

- Recovery branches created prior to merge (retained locally):
  - `backup/local-main-ade0db5` -> `ade0db5`
  - `backup/origin-main-86c5555` -> `86c5555`
- Reconciled histories with `git merge --no-commit --no-ff origin/main` and resolved conflicts in `market_data_adapter.sce`, `test_gui_workflow.sce`, and harmonized auto-merged `test_market_data_adapter.sce`:
  - Retained local strict `mda_validate_base_url(raw_url, allow_loopback)`, pre-cache origin validation, fail-closed `_cache_meta.source_origin` cache checking, `origin_<hash>` isolation, `mda_sanitize_timeout`, extended `mda_sanitize_error`, strict `meta.symbol`/`meta.exchange` identity checks, transport vs network error separation, and repaired `td_probe.sce`/`td_gui.sce`.
  - Retained remote `.github/workflows/ci.yml`, `tools/verify_static_hygiene.py`, `&&` short-circuit guards, `mda_normalize_http_code`, `mda_extract_struct_error_msg`, `mda_extract_http_error_detail`, `mda_raise_provider_http_error`, type-safe empty-body check, and all 16 remote HTTP/struct regression tests (harmonizing `http_200_wrong_status_and_meta` to enforce fail-closed rejection of non-struct `meta`).
- Open PRs (`#2` `chore/github-repo-hygiene` and `#4` `docs/status-sync-2026-12-13`) were not modified, merged, or closed.

```text
*   823ac51 merge(security,ci): reconcile local ade0db5 with origin/main 86c5555
|\
| * 86c5555 fix(security,ci): use Authorization header for Twelve Data and add Scilab 2026.1.0 CI (#3)
| * cba73ab docs: clarify clean-room vs cached test counts, external archive note, and files/contributing tree (#1)
* | ade0db5 fix(stockvision): secure market data API authentication
|/
* 0f549a8 Harden StockVision data adapters, explanations, and release verification
```

---

## 2. Defect Remediation

| Area | Fix Applied | Files |
|---|---|---|
| **Gemini Endpoint Allowlist** | Added `allow_loopback_base_url = %f` default (never loaded from JSON) and strict `ee_validate_base_url(raw_url, allow_loopback)` allowing only HTTPS `generativelanguage.googleapis.com` (default or `:443`, `/v1beta/models` or `/v1/models`). Rejected arbitrary external hosts, `http://`, custom ports, trailing dots, `@`, `?`, `#`, `\`, `..`, non-ASCII homoglyphs, and model path traversal. Added tests `14g[01..15]`, `14g_ok`, `14h`, `14i`. | `explanation_engine.sce`, `test_explanation_engine.sce` |
| **`repro_engine.sce` `isfield` Failures** | Guarded `typeof(res.values)` (`list` or `st` only) before iterating and guarded `typeof(bar) == "st"` inside the bar loop. Fixed both `values = "abc"` and `values = 7` failures (`132 pass, 0 fail`). | `market_data_adapter.sce` |
| **Static Hygiene Validator** | Updated signature checks to match hardened `mda_validate_base_url(raw_url, allow_loopback)` and added `ee_validate_base_url(raw_url, allow_loopback)` check. Extended tracked-doc scan to prohibit local file-scheme URIs across tracked `PHASE*.md` and tracked `reports/audit/*.md` while checking machine paths and relative links on `README.md` and `CURRENT_STATUS.md`. | `tools/verify_static_hygiene.py` |
| **Non-Portable Local Links** | Converted local file-scheme URIs across 11 tracked Markdown files to portable relative links; converted two stale external/transient links (`StockVision_Release_Package_V3.zip`, `outputs/sample_comparison.txt`) to inline code. Tracked docs now contain zero local file-scheme links (only negative test strings and the validator regex remain). | 11 tracked `.md` files |
| **5-Model Comparison Consistency** | Updated `ensure_comparison()` and `build_report_struct()` to always evaluate all 5 models (`Naive`, `LR`, `AR`, `ES`, `Ridge`). Updated `on_model_changed()` to preserve `app_state.cmp` and adopt valid selected-model analysis from the existing 5-model comparison rather than wiping it. Updated About dialog, comparison placeholder, and tooltips. Updated `test_gui_workflow.sce` and `repro_gui.sce` expectations from 4-model to 5-model. | `gui_app.sce`, `model_engine.sce`, `test_gui_workflow.sce`, `reports/audit/harness/repro_gui.sce` |
| **CSV Prediction Interval Hygiene** | Removed duplicate/conflicting PI rows in `export_results_csv`. Added explicit `Interval_Type` row; emits `Prediction_Interval_95_Low/High` only for `LR`, `AR`, `RIDGE`, and `Rough_Band_Low/High_NOT_a_true_prediction_interval` only for `ES`, `NAIVE`. Added schema + value-level tests (`21f`) across all 5 models. | `model_engine.sce`, `test_model_engine.sce` |
| **GUI Screenshots & Sample Outputs** | Replaced bare-axes `xs2png` captures with full-window Win32 capture (`tools/capture_window.ps1`, keeping `xs2png` fallback for non-Windows) and captured 9 distinct `1460x860` PNGs (`9/9` unique SHA256 hashes, 252–385 KB each). Regenerated `01_Source_Code/scilab_gui_app/outputs/` and `06_Sample_Outputs/` cleanly with trailing whitespace stripped for CI `git diff --check`. Updated `README.md` and `CURRENT_STATUS.md`. | `tools/capture_window.ps1`, `tools/capture_screens.sce`, `05_GUI_Screenshots/*.png`, `06_Sample_Outputs/*`, `outputs/*`, `README.md`, `CURRENT_STATUS.md` |

*Minor visual observation from screenshot inspection:* at `1460x860` on Windows, the rightmost `Ridge` column in the text `MODEL COMPARISON & RANKING` and `WALK-FORWARD VALIDATION` listboxes requires slight horizontal scrolling, while the adjacent `MODEL COMPARISON CHART` displays all 5 bars (`Naive`, `LR`, `AR`, `ES`, `Ridge`) completely without clipping.

---

## 3. Clean-Room Verification Results

Executed inside an isolated scratch copy excluding `.git`, `config/market_data_config.json`, `config/ai_config.json`, and `.env`, with `STOCKVISION_NO_CACHE=1` and API key environment variables cleared:

| Check | Result | Notes |
|---|---|---|
| `tools/verify_static_hygiene.py` | **4/4 PASS** (exit `0`) | Configs, header auth + secret scan, function balance, docs links/paths |
| `test_model_engine.sce` | **401 passed, 0 failed** | Includes `21f` CSV PI schema & value tests across all 5 models |
| `test_market_data_adapter.sce` | **185 passed, 0 failed** | Combined local + remote Group 9 suites |
| `test_forecasting_phase2.sce` | **93 passed, 0 failed** | Ridge & 5-model forecasting checks |
| `test_explanation_engine.sce` | **119 passed, 0 failed** | Includes `14g`/`14h`/`14i` Gemini allowlist & loopback boundary |
| `test_gui_workflow.sce` | **84 OK, 0 failure(s)** | Exit `0`; includes 5-model comparison & model-switch preservation |
| `test_statistical_integrity_phase5.sce` | **54 passed, 0 failed** | Statistical integrity & leakage prevention |
| `tools/test_benchmark_nocache.sce` | **91 passed, 0 failed** | Offline 5-dataset no-cache benchmark |
| `tools/verify_e2e_release.sce` | **52 passed, 0 failed, 2 skipped** | Clean-room no-cache skips match expected design |
| `reports/audit/harness/repro_engine.sce` | **132 pass, 0 fail** | Both `values=string` and `values=number` `isfield` issues fixed |
| `reports/audit/harness/repro_gui.sce` | **85 pass, 0 fail** | Exit `0`; updated 2 assertions for consistent 5-model GUI behavior |
| `reports/audit/harness/td_probe.sce` | **0 leaks** | All redaction probes including `key lowercased` masked |
| `reports/audit/harness/td_gui.sce` | **16 rows, `LEAK_YES=0`** | Zero credential exposure across status bar and Info panel |
| Dual Real Loopback TCP Probe | **5/5 PASS (`WIRE_COUNT=3`)** | Default loopback rejected (0 connects) for both TD & Gemini; real `Authorization: apikey`, `x-goog-api-key`, and HTTP `302` rejection verified |
| Screenshot Hash Uniqueness | **9/9 unique SHA256** | All 9 PNGs in `05_GUI_Screenshots/` are `1460x860` real full-window captures |

*Note on Scilab CLI exit codes on Windows:* `Start-Process` output redirection captured exact `Passed`/`Failed`/`OK`/`FAIL` summaries cleanly; the standalone `test_gui_workflow.sce` and `repro_gui.sce` runs returned exit code `0`.

---

## 4. Independent Claude Pro Review Status

- Attempted to invoke `claude.ps1` (`C:\Users\Subodh\AppData\Roaming\npm\claude.ps1 --version`), which failed because `node_modules/@anthropic-ai/claude-code/bin/claude.exe` is missing in this environment.
- Therefore, an external **Claude Pro** review was **not executed** and is recorded transparently as a remaining external action (never fabricated).

---

## 5. Remaining Blockers

1. **External Claude Pro Review:** Reinstall/provide working `claude` CLI (or run Claude Pro externally on the local `main` diff against `0f549a8`).
2. **Live Provider Compatibility (Owner Action):** Confirm once with disposable keys that live `https://api.twelvedata.com/time_series` accepts `Authorization: apikey` and live `https://generativelanguage.googleapis.com` accepts `x-goog-api-key`.
3. **Git Publication:** Local commits on `main` have **not** been pushed; PRs `#2` and `#4` remain open and untouched.
4. **Minor UI Polish (Non-Blocking):** Consider slightly widening the comparison/walk-forward listboxes or shortening column spacing so `Ridge` fits without horizontal scrolling at `1460px` width.
