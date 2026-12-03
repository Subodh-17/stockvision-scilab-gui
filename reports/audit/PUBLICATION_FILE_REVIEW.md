# StockVision — Final Publication Bundle File & Hygiene Review

**Workspace:** `E:\Projects\StockVision`  
**Bundle Audited:** `E:\Projects\StockVision_Publication_Bundle_20261203`  
**Target Remote:** `Subodh-17/stockvision-scilab-gui` (`refs/heads/main`)  
**Audit Date:** 2026-12-03  
**Verdict:** **READY WITH LIMITATIONS**

---

## 1. Git Baseline & Remote Comparison

| Check | Result |
|---|---|
| Local `HEAD` (`main`) | `42b12b63b39685b8e2264e6712652d279697d874` (`42b12b6`) |
| Remote `origin/main` (`git ls-remote origin refs/heads/main`) | `42b12b63b39685b8e2264e6712652d279697d874` (**exact match**) |
| Staged changes (`git diff --cached --name-only`) | Empty (`0` files) |
| `git diff --check` | Passed (`exit 0`, trailing whitespace/conflict checks clean) |

---

## 2. Patch & Bundle Manifest Verification

Tested against a fresh isolated clone of `42b12b6` (`origin/main`):
- `git apply --check tracked_changes.patch` exited **`0`** (`14 files changed, 1747 insertions(+), 640 deletions(-)`).
- Overlaying all `33` files from `new_files/` produced **`114` files**, matching the repository's intended publication set (`0` missing, `0` unexpected extra files, `0` SHA-256 mismatches against `E:\Projects\StockVision_Publication_Bundle_20261203\PUBLICATION_MANIFEST.md`).
- EOL-normalized content comparison (`\r\n` $\to$ `\n`) across all `114` reconstructed files returned **`0` non-EOL content diffs**.

---

## 3. Exact Files to Publish

### 3.1 Tracked Modified (`12`) & Tracked Deleted (`2`) via `tracked_changes.patch`

| Path | Action | Classification & Purpose |
|---|---|---|
| [`01_Source_Code/scilab_gui_app/model_engine.sce`](../../01_Source_Code/scilab_gui_app/model_engine.sce) | Modified | Exact calendar (`iso_to_days`), strict ISO parsing, two-tier AR(p) adequacy guard, zero-naive-RMSE guard, dynamic source disclaimers |
| [`01_Source_Code/scilab_gui_app/market_data_adapter.sce`](../../01_Source_Code/scilab_gui_app/market_data_adapter.sce) | Modified | JSON `null`/numeric/`list` hardening, path-safe caching, `clearglobal` `mda_adapter_dir()` fix, deterministic config precedence (`env > JSON > .env`), error masking |
| [`01_Source_Code/scilab_gui_app/explanation_engine.sce`](../../01_Source_Code/scilab_gui_app/explanation_engine.sce) | Modified | Snapshot field fixes (`theil_u2`, `rmse_std`), F-2 native Scilab `http_post` + `x-goog-api-key` header transport, CRLF/scheme guards |
| [`01_Source_Code/scilab_gui_app/gui_app.sce`](../../01_Source_Code/scilab_gui_app/gui_app.sce) | Modified | Ridge invalidation, Live placeholder state reset, export param guards, AI network isolation, non-misleading Twelve Data diagnostics |
| [`01_Source_Code/scilab_gui_app/test_model_engine.sce`](../../01_Source_Code/scilab_gui_app/test_model_engine.sce) | Modified | Expanded unit tests (`390` assertions) |
| [`01_Source_Code/scilab_gui_app/test_market_data_adapter.sce`](../../01_Source_Code/scilab_gui_app/test_market_data_adapter.sce) | Modified | Expanded adapter + Group 8 config/precedence/diagnostics (`110` assertions) |
| [`01_Source_Code/scilab_gui_app/test_explanation_engine.sce`](../../01_Source_Code/scilab_gui_app/test_explanation_engine.sce) | Modified | Expanded explanation + non-vacuous Group 14 `14a`–`14f` (`101` assertions) |
| [`01_Source_Code/scilab_gui_app/test_gui_workflow.sce`](../../01_Source_Code/scilab_gui_app/test_gui_workflow.sce) | Modified | Expanded GUI workflow, AI isolation, and Twelve Data diagnostics (`79` assertions) |
| [`01_Source_Code/scilab_gui_app/test_forecasting_phase2.sce`](../../01_Source_Code/scilab_gui_app/test_forecasting_phase2.sce) | Modified | Exit code hardening (`93` assertions) |
| [`01_Source_Code/scilab_gui_app/test_statistical_integrity_phase5.sce`](../../01_Source_Code/scilab_gui_app/test_statistical_integrity_phase5.sce) | Modified | Exit code hardening (`52` clean-room / `54` cached assertions) |
| [`README.md`](../../README.md) | Modified | Updated models (incl. Ridge L2), 4 Info tabs (`AI Insights`), native `http_get`/`http_post`, precedence, current test counts, offline vs live caveats |
| [`06_Sample_Outputs/benchmarks/benchmark_report.txt`](../../06_Sample_Outputs/benchmarks/benchmark_report.txt) | Modified | Header `Generated:` date refreshed (`25-Oct-2026` $\to$ `26-Nov-2026`); metrics and CSVs unchanged |
| `verification_logs/engine_test_output.log` | **Deleted** | Stale pre-Phase-2 generated log (`311` assertions), unreferenced anywhere |
| `verification_logs/gui_workflow_test_output.log` | **Deleted** | Stale pre-Phase-2 generated log (`47` assertions), unreferenced anywhere |

### 3.2 Approved New Files (`33` Audited in Bundle + `2` Final Audit Reports Added Here)

- **Audited `33` files in `new_files/`:**
  - [`CURRENT_STATUS.md`](../../CURRENT_STATUS.md)
  - [`BUG09_AR_WALK_FORWARD_REMEDIATION.md`](./BUG09_AR_WALK_FORWARD_REMEDIATION.md), [`BUG09_STATISTICAL_ROBUSTNESS_FOLLOWUP.md`](./BUG09_STATISTICAL_ROBUSTNESS_FOLLOWUP.md)
  - [`CLAUDE_INDEPENDENT_REVIEW_BUG01_BUG11.md`](./CLAUDE_INDEPENDENT_REVIEW_BUG01_BUG11.md), [`CLAUDE_INDEPENDENT_REVIEW_BUG09.md`](./CLAUDE_INDEPENDENT_REVIEW_BUG09.md), [`CLAUDE_INDEPENDENT_REVIEW_BUG09_STATISTICAL_ROBUSTNESS.md`](./CLAUDE_INDEPENDENT_REVIEW_BUG09_STATISTICAL_ROBUSTNESS.md)
  - [`F2_GEMINI_CREDENTIAL_SECURITY_REMEDIATION.md`](./F2_GEMINI_CREDENTIAL_SECURITY_REMEDIATION.md), [`INDEPENDENT_REVIEW_F2_GEMINI_CREDENTIAL_SECURITY.md`](./INDEPENDENT_REVIEW_F2_GEMINI_CREDENTIAL_SECURITY.md)
  - [`TWELVE_DATA_CONFIGURATION_FIX.md`](./TWELVE_DATA_CONFIGURATION_FIX.md), [`INDEPENDENT_REVIEW_TWELVE_DATA_CONFIGURATION.md`](./INDEPENDENT_REVIEW_TWELVE_DATA_CONFIGURATION.md)
  - [`GITHUB_PUBLICATION_READINESS.md`](./GITHUB_PUBLICATION_READINESS.md) *(updated in this audit task)*
  - `reports/audit/harness/*` (`22` files: [`harness/README.md`](./harness/README.md), `run_suite.sh`, `drive.sce`, `loop_server.py`, `repro_engine.sce`, `repro_gui.sce`, `sens_engine.sce`, `ridge_rank.sce`, `b09_probe.sce`, `b09_gui.sce`, `t23_port.sce`, `b09_lev.sce`, `dupcol.sce`, `stat_probe.sce`, `tier2_probe.sce`, `gui3.sce`, `parity.sce`, `f2_loop.sce`, `gui_f2.sce`, `t14_port.sce`, `td_probe.sce`, `td_gui.sce`)
- **Final Audit Deliverables Added Now (`2` new + `1` updated):**
  - [`PUBLICATION_FILE_REVIEW.md`](./PUBLICATION_FILE_REVIEW.md) *(this file)*
  - [`PUBLICATION_TEST_RESULTS.md`](./PUBLICATION_TEST_RESULTS.md)
  - Updated [`GITHUB_PUBLICATION_READINESS.md`](./GITHUB_PUBLICATION_READINESS.md)

*(No tracked file on `origin/main` is unexpectedly overwritten or deleted beyond the intended `12` source/test/doc updates and `2` stale `verification_logs/*.log` removals.)*

---

## 4. Exact Files Excluded & Rationale

| Excluded Path | Reason for Exclusion | Local Preservation |
|---|---|---|
| `config/market_data_config.json` | Contains live 32-char Twelve Data API key; `.gitignore`d | Preserved untouched (`283` B) |
| `config/ai_config.json`, `*.env` | Private credentials; `.gitignore`d | Absent locally |
| `cache/market_data/*` (6 JSON files) | Local runtime market caches; `.gitignore`d | Preserved locally only |
| `ANTIGRAVITY_STOCKVISION_FIX_REPORT.md` | Superseded internal report with documented F-15 inaccuracies | Preserved locally untracked |
| `ANTIGRAVITY_STOCKVISION_FULL_AUDIT.md` | Superseded pre-fix internal audit snapshot | Preserved locally untracked |
| `ANTIGRAVITY_STOCKVISION_STABILITY_ASSESSMENT.md` | Superseded internal snapshot (`curl.exe`, `708` tests) | Preserved locally untracked |
| `CLAUDE_STOCKVISION_NEXT_BACKLOG.md` | Superseded internal agent backlog | Preserved locally untracked |
| `NEXT_TASK.md` | Completed internal agent prompt (F-2 done) | Preserved locally untracked |

---

## 5. Security, Hygiene, Duplicates & Link Findings

- **Credentials & Private Artifacts:** `0` real Twelve Data keys, `0` non-dummy Google `AIza...` keys, `0` private keys (`BEGIN ... PRIVATE KEY`), `0` `.env`/`cookies.txt`/`.log`/cache/port files anywhere in `tracked_changes.patch`, `new_files/`, or the reconstructed `114`-file tree. (`test_explanation_engine.sce` and `tools/verify_e2e_release.sce` use explicitly labelled dummy test literals.)
- **Personal & Machine-Local Paths:**
  - `0` `C:\Users\...` paths exist in `tracked_changes.patch` or `new_files/`. (`6` pre-existing `C:\Users\...` references remain inside committed `42b12b6` `PHASE7_INDEPENDENT_RELEASE_AUDIT.md`, `PHASE8_1_FINAL_REVIEW.md`, and `PHASE8_RELEASE_REMEDIATION_REPORT.md`.)
  - **Broken GitHub URI Note:** `73` Windows-local `file:///E:/Projects/StockVision/...` markdown links exist across `6` `new_files/` markdown documents (`CURRENT_STATUS.md`, `BUG09_*`, `F2_*`, `TWELVE_DATA_*`, and pre-audit `GITHUB_PUBLICATION_READINESS.md`), plus `27` in committed `PHASE*` docs. They work locally in desktop editors but do not resolve on GitHub web (`P3` cosmetic link issue). The new `PUBLICATION_FILE_REVIEW.md`, `PUBLICATION_TEST_RESULTS.md`, and updated `GITHUB_PUBLICATION_READINESS.md` use relative markdown links.
- **Bundle Metadata Cosmetic Artifact:** `PUBLICATION_MANIFEST.md` line 1 and `TEST_SUMMARY.md` table placeholders contain `?` where UTF-8 em-dashes (`—`) passed through PowerShell pipe encoding during bundle generation (cosmetic only; zero impact on `tracked_changes.patch` or `new_files/`).
- **Duplicate Assets Preserved Intentionally:**
  - [`05_GUI_Screenshots/`](../../05_GUI_Screenshots): `67,369 B` (`05_Representative_Export_Report.png`, `06_Model_Comparison_Integrated.png`, `07_Backtest_Integrated.png`, `08_Walk_Forward_Validation.png`, `09_Final_Dashboard.png`) and `51,625 B` (`02_Five_Model_Comparison.png`, `03_Data_Quality_Provenance.png`, `04_AI_Insights_Offline_Mode.png`) remain intact because `README.md`, `02_Documentation/source/report.md`, `MANUAL_TEST_CHECKLIST.md`, `PHASE6_RELEASE_PACKAGE.md`, and `tools/capture_screens.sce` reference them.
  - [`01_Source_Code/scilab_gui_app/outputs/sample_comparison.txt`](../../01_Source_Code/scilab_gui_app/outputs/sample_comparison.txt) matches [`06_Sample_Outputs/sample_comparison.txt`](../../06_Sample_Outputs/sample_comparison.txt); preserved because `generate_sample_outputs.sce` targets `outputs/` and `README.md` Section 14 documents both directories.
- **Legacy Doc Lag:** `MANUAL_TEST_CHECKLIST.md`, `PHASE6_RELEASE_PACKAGE.md`, `02_Documentation/source/report.md`, and compiled PDFs remain historical artifacts from earlier phases (`README.md` and `CURRENT_STATUS.md` hold the current verification state).
