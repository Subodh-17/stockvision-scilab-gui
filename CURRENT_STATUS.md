# StockVision Scilab GUI — Current Project Status

**Repository:** `Subodh-17/stockvision-scilab-gui` (`main`)
**Last Updated:** 2026-12-24 (Phase 2 Execution)
**Active Environment:** Windows 11 64-bit, Scilab `2026.1.0` (`WScilex-cli.exe` / `WScilex.exe`, zero external toolboxes required)

---

## 1. Preserved History & Git Reconciliation

- Reconciled local `main` (`ade0db5`) with `origin/main` (`86c5555`, 1 ahead / 2 behind) via non-destructive merge commit `823ac51` preserving both sides:
  - Recovery branches retained locally: `backup/local-main-ade0db5`, `backup/origin-main-86c5555`.
  - Preserved local strict `base_url` validation, loopback test-only opt-in, pre-cache origin isolation, fail-closed legacy cache rejection, extended API-key redaction, strict `meta.symbol`/`meta.exchange` checks, and repaired diagnostic harnesses (`td_probe.sce`, `td_gui.sce`).
  - Preserved remote GitHub Actions CI workflow (`.github/workflows/ci.yml`), static hygiene validator (`01_Source_Code/scilab_gui_app/tools/verify_static_hygiene.py`), `&&` short-circuit guards, HTTP error extraction helpers, and struct edge-case regression tests.
  - Open PRs (`#2` and `#4`) and all 8 pre-existing untracked Markdown documents were preserved untouched.

---

## 2. Phase 2 Engineering & Security State

- **External API Security:**
  - Twelve Data (`01_Source_Code/scilab_gui_app/market_data_adapter.sce`): header-only `Authorization: apikey` auth, strict HTTPS `api.twelvedata.com` allowlist, loopback disabled by default behind `allow_loopback_base_url`, fail-closed origin-bound cache, strict HTTP `200`, extended redaction, strict response identity.
  - Google Gemini (`01_Source_Code/scilab_gui_app/explanation_engine.sce`): header-only `x-goog-api-key` auth, strict HTTPS `generativelanguage.googleapis.com` allowlist (`/v1beta/models` or `/v1/models`), loopback disabled by default behind `allow_loopback_base_url` (ignored from JSON config), model path/traversal guards.
- **Consistent 5-Model Suite (`01_Source_Code/scilab_gui_app/gui_app.sce`, `model_engine.sce`):**
  - GUI comparison and `build_report_struct` consistently evaluate all 5 models (`Naive`, `LR`, `AR`, `ES`, `Ridge (L2)`).
  - Switching models when a 5-model comparison exists preserves `app_state.cmp` and updates selected-model analysis directly; Ridge never disappears.
  - Updated About dialog, comparison placeholder, and tooltips.
- **CSV Prediction Interval Hygiene:**
  - Eliminated duplicate/conflicting PI rows in `export_results_csv`.
  - Emits `Interval_Type` plus `Prediction_Interval_95_Low/High` for `LR`/`AR`/`RIDGE` OR `Rough_Band_Low/High_NOT_a_true_prediction_interval` for `ES`/`NAIVE`.
- **UI & Reproducible Outputs:**
  - Upgraded `01_Source_Code/scilab_gui_app/tools/capture_screens.sce` + `capture_window.ps1` to capture genuine full-window Scilab GUI screenshots (`1460x860`, **9/9 unique SHA256 hashes** in `05_GUI_Screenshots/`).
  - Regenerated `01_Source_Code/scilab_gui_app/outputs/` and `06_Sample_Outputs/` cleanly with 5-model benchmarks and deduplicated CSV schemas.
- **Static Hygiene & Documentation:**
  - Updated `01_Source_Code/scilab_gui_app/tools/verify_static_hygiene.py` to enforce hardened `mda_validate_base_url` and `ee_validate_base_url` signatures.
  - Removed all non-portable local file-scheme links from tracked Markdown documentation.

---

## 3. Verification Summary (Clean-Room, `STOCKVISION_NO_CACHE=1`, No Live Secrets)

- `verify_static_hygiene.py`: **4/4 PASS** (exit `0`).
- `test_model_engine.sce`: **401 passed, 0 failed**.
- `test_market_data_adapter.sce`: **185 passed, 0 failed**.
- `test_forecasting_phase2.sce`: **93 passed, 0 failed**.
- `test_explanation_engine.sce`: **119 passed, 0 failed**.
- `test_gui_workflow.sce`: **84 OK, 0 failure(s)**.
- `test_statistical_integrity_phase5.sce`: **54 passed, 0 failed**.
- `tools/test_benchmark_nocache.sce`: **91 passed, 0 failed**.
- `tools/verify_e2e_release.sce`: **52 passed, 0 failed, 2 skipped**.
- Harnesses: `repro_engine.sce` **132 pass, 0 fail**; `repro_gui.sce` **85 pass, 0 fail**; `td_probe.sce` **0 leaks** (including lowercased key masked); `td_gui.sce` **16 rows, `LEAK_YES=0`**.
- Dual real loopback TCP probe: **5/5 PASS** (3 wire requests verifying header-only auth for Twelve Data GET + Gemini POST and HTTP 302 rejection; default loopback made 0 connections).

---

## 4. Remaining Blockers Before Release

1. **External Claude Pro Review:** `claude.ps1` in this environment points to a missing `@anthropic-ai/claude-code/bin/claude.exe` binary, so an independent Claude Pro CLI review could not be executed locally.
2. **Live Provider Verification (Owner Action):** Live authenticated requests against `https://api.twelvedata.com/time_series` (`Authorization: apikey`) and `https://generativelanguage.googleapis.com` (`x-goog-api-key`) were intentionally not run. Verify once with disposable keys before claiming live production compatibility.
3. **Remote Sync & PRs:** Changes remain local on `main` (not pushed, PRs `#2` and `#4` untouched, no release published).

See [`reports/audit/PHASE2_EXECUTION_REPORT.md`](reports/audit/PHASE2_EXECUTION_REPORT.md) for full details.
