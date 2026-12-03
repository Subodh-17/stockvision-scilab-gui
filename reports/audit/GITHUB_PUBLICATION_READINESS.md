# StockVision — GitHub Publication Readiness & Repository Hygiene Audit

**Repository:** `E:\Projects\StockVision`  
**GitHub Target:** `https://github.com/Subodh-17/stockvision-scilab-gui.git` (branch `main`, baseline `42b12b6`)  
**Audit Date:** 2026-12-03  
**Publication Bundle Audited:** `E:\Projects\StockVision_Publication_Bundle_20261203\`  
**Companion Audit Deliverables:** [`PUBLICATION_FILE_REVIEW.md`](./PUBLICATION_FILE_REVIEW.md) | [`PUBLICATION_TEST_RESULTS.md`](./PUBLICATION_TEST_RESULTS.md)  
**Final Verdict:** **READY WITH LIMITATIONS** *(awaiting explicit user authorization; nothing staged, committed, or pushed)*

---

## 1. Repository State & Scope Since `42b12b6`

- **Current Branch / HEAD:** `main` @ `42b12b63b39685b8e2264e6712652d279697d874` (`origin/main` matched at baseline).
- **Staged Files (`git diff --cached --name-only`):** Empty (`0` files staged).
- **Work Included Since `42b12b6`:**
  1. BUG-01..BUG-11 stabilization and BUG-09 + statistical robustness follow-up (`model_engine.sce`, `gui_app.sce`, `market_data_adapter.sce`, `explanation_engine.sce`, test suites, `BUG09_*`, `CLAUDE_INDEPENDENT_REVIEW_*`).
  2. **F-2 Gemini Credential Security Remediation:** Replaced `host("curl.exe ...")` + `?key=` URL auth + `TMPDIR` temp files with native Scilab `http_post` + `x-goog-api-key` header auth; added non-vacuous `test_explanation_engine.sce` Group 14 (`14a`–`14f` including direct `http_post` named-arg flag guard) and `test_gui_workflow.sce` Check 7; synced [`F2_GEMINI_CREDENTIAL_SECURITY_REMEDIATION.md`](./F2_GEMINI_CREDENTIAL_SECURITY_REMEDIATION.md) with [`INDEPENDENT_REVIEW_F2_GEMINI_CREDENTIAL_SECURITY.md`](./INDEPENDENT_REVIEW_F2_GEMINI_CREDENTIAL_SECURITY.md).
  3. **Twelve Data Live Fetch Configuration Fix:** Fixed `clearglobal`/`isdir([])` crash in `mda_adapter_dir`, explicit `custom_path` fallback leak, documented placeholder rejection, tab/CR/LF trimming, deterministic precedence (`TWELVE_DATA_API_KEY` env > JSON > optional `.env`), and non-misleading GUI diagnostics; synced [`TWELVE_DATA_CONFIGURATION_FIX.md`](./TWELVE_DATA_CONFIGURATION_FIX.md) with [`INDEPENDENT_REVIEW_TWELVE_DATA_CONFIGURATION.md`](./INDEPENDENT_REVIEW_TWELVE_DATA_CONFIGURATION.md).
  4. **Permanent Audit Harnesses (`reports/audit/harness/`):** Preserved all 22 reproducible scripts (`README.md`, `repro_engine.sce`, `repro_gui.sce` updated for F-2 `0` `host()` / `1` `http_post`, `f2_loop.sce`, `gui_f2.sce`, `t14_port.sce`, `loop_server.py`, `td_probe.sce`, `td_gui.sce`, `b09_*`, `stat_probe.sce`, `tier2_probe.sce`, `gui3.sce`, `parity.sce`, `drive.sce`, `run_suite.sh`, etc.).
  5. **Documentation, Audit & Hygiene:** Updated [`README.md`](../../README.md) and [`CURRENT_STATUS.md`](../../CURRENT_STATUS.md); removed confirmed stale pre-Phase-2 `verification_logs/*.log`; added [`PUBLICATION_FILE_REVIEW.md`](./PUBLICATION_FILE_REVIEW.md) and [`PUBLICATION_TEST_RESULTS.md`](./PUBLICATION_TEST_RESULTS.md).

---

## 2. Classification & File Inventory

### 2.1 Approved Publication Set — Tracked Modifications & Deletions (Binary-Safe Patch)

| File | Classification | Summary of Change |
|---|---|---|
| `01_Source_Code/scilab_gui_app/model_engine.sce` | Required source | Exact calendar serials (`iso_to_days`), strict ISO checks, two-tier AR(p) adequacy guard, zero-naive-RMSE guard, source-aware disclaimers |
| `01_Source_Code/scilab_gui_app/market_data_adapter.sce` | Required source | Null/numeric/list parsing fixes, path-safe caching, cross-CWD global safety, deterministic config precedence, error redaction |
| `01_Source_Code/scilab_gui_app/explanation_engine.sce` | Required source | Metric snapshot fixes (`theil_u2`, `rmse_std`), F-2 native `http_post` + `x-goog-api-key` header transport, CRLF/URL validation |
| `01_Source_Code/scilab_gui_app/gui_app.sce` | Required source | Ridge invalidation, Live placeholder state reset, export validation, AI call isolation, Twelve Data config error diagnostics |
| `01_Source_Code/scilab_gui_app/test_model_engine.sce` | Required tests | Expanded to `390` checks (`0` failures) |
| `01_Source_Code/scilab_gui_app/test_market_data_adapter.sce` | Required tests | Expanded to `110` checks (`0` failures; Group 8 config/precedence/diagnostics) |
| `01_Source_Code/scilab_gui_app/test_explanation_engine.sce` | Required tests | Expanded to `101` checks (`0` failures; non-vacuous Group 14 `14a`–`14f`) |
| `01_Source_Code/scilab_gui_app/test_gui_workflow.sce` | Required tests | Expanded to `79` checks (`0` failures; AI isolation + Twelve Data GUI config/INFY fetch) |
| `01_Source_Code/scilab_gui_app/test_forecasting_phase2.sce` | Required tests | OS exit code hardening (`93` checks, `0` failures) |
| `01_Source_Code/scilab_gui_app/test_statistical_integrity_phase5.sce` | Required tests | OS exit code hardening (`54` checks, `0` failures) |
| `README.md` | User-facing deliverable | Synchronized Ridge L2, 4 Info tabs, `http_get`/`http_post` roles, config precedence, `827` test counts, live API caveats, `?apikey=` follow-up |
| `06_Sample_Outputs/benchmarks/benchmark_report.txt` | Reproducible audit evidence | `Generated:` date header updated (`25-Oct-2026` $\to$ `26-Nov-2026`); CSV metrics byte-identical |
| ~~`verification_logs/engine_test_output.log`~~ *(deleted)* | Stale generated artifact | Obsolete pre-Phase-2 log (`311` checks, unreferenced anywhere) — eliminated |
| ~~`verification_logs/gui_workflow_test_output.log`~~ *(deleted)* | Stale generated artifact | Obsolete pre-Phase-2 log (`47` checks, unreferenced anywhere) — eliminated |

### 2.2 Approved Publication Set — New Files (`33` Audited in Bundle + `2` Final Audit Reports)
- `CURRENT_STATUS.md` *(User-facing deliverable / status summary)*
- `reports/audit/BUG09_AR_WALK_FORWARD_REMEDIATION.md` *(Reproducible audit evidence)*
- `reports/audit/BUG09_STATISTICAL_ROBUSTNESS_FOLLOWUP.md` *(Reproducible audit evidence)*
- `reports/audit/CLAUDE_INDEPENDENT_REVIEW_BUG01_BUG11.md` *(Reproducible audit evidence)*
- `reports/audit/CLAUDE_INDEPENDENT_REVIEW_BUG09.md` *(Reproducible audit evidence)*
- `reports/audit/CLAUDE_INDEPENDENT_REVIEW_BUG09_STATISTICAL_ROBUSTNESS.md` *(Reproducible audit evidence)*
- `reports/audit/F2_GEMINI_CREDENTIAL_SECURITY_REMEDIATION.md` *(Reproducible audit evidence)*
- `reports/audit/INDEPENDENT_REVIEW_F2_GEMINI_CREDENTIAL_SECURITY.md` *(Reproducible audit evidence)*
- `reports/audit/TWELVE_DATA_CONFIGURATION_FIX.md` *(Reproducible audit evidence)*
- `reports/audit/INDEPENDENT_REVIEW_TWELVE_DATA_CONFIGURATION.md` *(Reproducible audit evidence)*
- `reports/audit/GITHUB_PUBLICATION_READINESS.md` *(Updated in this audit task)*
- `reports/audit/PUBLICATION_FILE_REVIEW.md` *(Final audit file review — added post-bundle snapshot)*
- `reports/audit/PUBLICATION_TEST_RESULTS.md` *(Final audit test matrix — added post-bundle snapshot)*
- `reports/audit/harness/*` *(22 reproducible audit harness files)*

### 2.3 Excluded Files (Never Committed or Bundled)

| Path / Pattern | Category | Disposition |
|---|---|---|
| `config/market_data_config.json` | Private secret (`.gitignore`d) | Excluded (`283` B untouched locally; never read/printed/staged) |
| `config/ai_config.json`, `*.env` | Private secret (`.gitignore`d) | Absent / excluded |
| `cache/market_data/*` (6 JSONs) | Local runtime cache (`.gitignore`d) | Excluded from GitHub and bundle |
| `ANTIGRAVITY_STOCKVISION_FIX_REPORT.md` | Superseded internal draft | Kept untouched locally; **excluded** from GitHub (contains documented F-15 inaccuracies) |
| `ANTIGRAVITY_STOCKVISION_FULL_AUDIT.md` | Superseded internal snapshot | Kept untouched locally; **excluded** from GitHub |
| `ANTIGRAVITY_STOCKVISION_STABILITY_ASSESSMENT.md` | Superseded internal snapshot | Kept untouched locally; **excluded** from GitHub |
| `CLAUDE_STOCKVISION_NEXT_BACKLOG.md` | Superseded internal backlog | Kept untouched locally; **excluded** from GitHub (Milestone #1 completed) |
| `NEXT_TASK.md` | Completed internal prompt | Kept untouched locally; **excluded** from GitHub |

---

## 3. Repository Hygiene Decisions (Duplicates, Screenshots, Logs, README)

- **`verification_logs/*.log`:** Confirmed stale V1/V2 generated outputs with zero references across code or docs — **removed**.
- **Duplicate `05_GUI_Screenshots/` PNGs:** Two byte-identical clusters remain tracked (`67,369 B`: `05_Representative_Export_Report.png`, `06_Model_Comparison_Integrated.png`, `07_Backtest_Integrated.png`, `08_Walk_Forward_Validation.png`, `09_Final_Dashboard.png`; `51,625 B`: `02_Five_Model_Comparison.png`, `03_Data_Quality_Provenance.png`, `04_AI_Insights_Offline_Mode.png`). Scilab `xs2png()` captures axes graphics only and omits Swing tab panels. Because `README.md`, `02_Documentation/source/report.md`, `MANUAL_TEST_CHECKLIST.md`, `PHASE6_RELEASE_PACKAGE.md`, and `tools/capture_screens.sce` explicitly reference these paths — and no replacement PNGs were fabricated — all referenced screenshots are retained cleanly as **canonical `09_Final_Dashboard.png` / `02_Five_Model_Comparison.png` plus historical documentation references**.
- **Duplicate `outputs/sample_comparison.txt` vs `06_Sample_Outputs/sample_comparison.txt`:** `01_Source_Code/scilab_gui_app/outputs/` is the active output target of `generate_sample_outputs.sce` while `06_Sample_Outputs/` is the top-level presentation directory (`README.md` Section 14 references both); both are preserved intact.
- **`README.md` Reference Audit:** Verified all local relative file paths and directories cited in `README.md` exist cleanly (`05_GUI_Screenshots/09_Final_Dashboard.png`, `06_Sample_Outputs/*`, `config/*.example`, `LICENSE`, test scripts, and `reports/audit/*`).

---

## 4. Verification Summary (Post-Final-Edit, Isolated Copy, Scilab `2026.1.0`)

| Check / Suite | Passed | Failed | Skipped | Exit Code | Notes |
|---|---:|---:|---:|---:|---|
| `git diff --check` | — | 0 | — | **0** | Clean (CRLF checkout warning on LF `.sce`/`README.md` only) |
| `test_model_engine.sce` | **390** | 0 | — | **0** | Core mathematical & validation unit tests |
| `test_market_data_adapter.sce` | **110** | 0 | — | **0** | Group 8 config resolution, precedence & redaction |
| `test_explanation_engine.sce` | **101** | 0 | — | **0** | Group 14 `14a`–`14f` non-vacuous + `http_post` flags (`1/13` fail on `42b12b6`) |
| `test_forecasting_phase2.sce` | **93** | 0 | — | **0** | Ridge L2 & feature matrix |
| `test_gui_workflow.sce` | **79** | 0 | — | **0** | Live `uicontrol`, AI isolation, Twelve Data NSE diagnostics |
| `test_statistical_integrity_phase5.sce` | **52** *(clean-room)* / **54** *(cached)* | 0 | **2** *(clean-room)* | **0** | Independent numerical verification ($10^{-12}$); skips 2 real-AAPL cache checks when `cache/` is absent |
| **Core Unit Total** | **825** *(clean-room)* / **827** *(cached)* | **0** | **2** *(clean-room)* | **All 0** | Re-verified on fresh clone of `42b12b6` + `tracked_changes.patch` + `new_files/` |
| `run_reproducible_benchmark.sce` (cached) | **95** | 0 | 0 | **0** | 5 datasets |
| `tools/test_benchmark_nocache.sce` | **91** | 0 | 0 | **0** | 5 offline datasets |
| `tools/verify_e2e_release.sce` (cached) | **54** | 0 | 0 | **0** | Full E2E gate |
| `tools/verify_e2e_release.sce` (`STOCKVISION_NO_CACHE=1`) | **52** | 0 | **2** | **0** | Clean-room cacheless mode (explicit skip accounting) |
| Harness `repro_engine.sce` | `128` | `4` | `2` | `0` | 4 failures are pre-existing P3 F-6 malformed-response errors; 2 BOM omitted (`SV_REAL_BOM` unset) |
| Harness `repro_gui.sce` | **85** | **0** | — | **0** | Verifies `0` `host()`, empty `HOSTCMDS`, `1` `http_post` with header auth on Explain |
| Secret & Key Scan (Publication Set) | Pass | 0 real hits | — | — | Only labelled dummy `AIza...` test strings in test files; 0 Twelve Data keys; 0 private keys |

---

## 5. Unresolved Risks & Why Verdict is `READY WITH LIMITATIONS`

1. **External Live API Behaviour (NOT VERIFIED):** Live calls to `api.twelvedata.com` and `generativelanguage.googleapis.com` were never made; tests used mocked transports and `127.0.0.1` loopback.
2. **Remaining Twelve Data URL-Key Exposure (`?apikey=`):** `mda_fetch_market_data` still passes `apikey=` via `http_get` query string without `https://`/host allowlisting (`TD-8`), documented as a separate security follow-up.
3. **Minor Open P3 Items:** Gemini `base_url` host allowlist (`L-2`), Scilab `mode="2"` `TMPDIR/cookies.txt` creation on real `http_post` calls (`L-3`), `repro_engine.sce` 4 raw F-6 errors on malformed provider shapes, Twelve Data P3 edge refinements (`TD-1`..`TD-9`), duplicate `xs2png` screenshots in `05_GUI_Screenshots/`, `file:///E:/Projects/StockVision/...` desktop links inside 6 markdown files in `new_files/` (plus `PHASE1`–`PHASE6`), `?` em-dash rendering artifacts in bundle `PUBLICATION_MANIFEST.md`/`TEST_SUMMARY.md`, and pre-existing user-profile paths in historical tracked `PHASE7`/`PHASE8` reports.
4. **Publication Safety Warning:** Because superseded agent handoff markdown files remain untracked at repository root, do **not** run `git add .` — publish explicitly using the files listed in `E:\Projects\StockVision_Publication_Bundle_20261203\PUBLICATION_MANIFEST.md`.
