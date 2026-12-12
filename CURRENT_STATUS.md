# StockVision Scilab GUI — Current Project Status

**Repository:** `E:\Projects\StockVision` (`main` @ `42b12b6`, `origin/main` matched at baseline)  
**Last Updated:** 2026-12-03  
**Active Environment:** Windows 11 64-bit, Scilab `2026.1.0` (`WScilex-cli.exe`, zero external toolboxes required)

> **GitHub status check (`2026-12-12`):** `main` is at `cba73ab` (PR #1, merged `2026-12-07`), so the publication prepared in §2 has happened; §2's "uncommitted" notes describe the local state before publication. `main` has no CI workflow yet. Open PRs: #2 (`.gitignore` hygiene) and #3 (Twelve Data `Authorization` header and Scilab CI; CI passing on `3878c4c`).

---

## 1. Preserved Phase History (Baseline Prior to This Sprint)

StockVision V3 progressed through structured engineering and verification phases preserved in repository history and `PHASE1`–`PHASE8_2` reports:
- **V3 Foundation & Phase 1:** Single-window embedded GUI dashboard, OLS Linear Regression / AR(p) / Holt Exponential Smoothing / Naive persistence, exact 95% Student's t prediction intervals (`cdft`), Theil's `U1`/`U2`, expanding-window Walk-Forward CV, 1-bar causal backtesting, and Twelve Data market acquisition with 4-hour local cache & mock fallbacks.
- **Phase 2:** Ridge Regression (`L2` Tikhonov) with 13 engineered technical features and shared-window benchmark parity.
- **Phase 3:** Explanation Engine (`Mode A` deterministic offline 7-section briefing + `Mode B` optional Google Gemini API with anti-hallucination snapshot grounding & key redaction).
- **Phase 4–6:** Reproducible multi-asset benchmarking (`run_reproducible_benchmark.sce`), strict statistical hand-verification (`test_statistical_integrity_phase5.sce`), and V3 release packaging.
- **Phase 7–8.2 (`42b12b6`):** Portable clean-room dataset discovery (`tools/test_benchmark_nocache.sce`), tri-state `verify_e2e_release.sce` skip accounting (`STOCKVISION_NO_CACHE=1`), API key hardening, and non-disruptive offline behavior.

---

## 2. Current State After Remediation, Hardening & Publication Preparation (Uncommitted)

- **Git Working Tree State:** All source, test, documentation, and audit modifications remain **uncommitted and unstaged** awaiting explicit user publication approval (`git diff --cached --name-only` is empty):
  - 4 production scripts updated: [`model_engine.sce`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/model_engine.sce), [`market_data_adapter.sce`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/market_data_adapter.sce), [`explanation_engine.sce`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/explanation_engine.sce), [`gui_app.sce`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/gui_app.sce)
  - All 6 core test suites updated (`test_model_engine.sce`, `test_gui_workflow.sce`, `test_market_data_adapter.sce`, `test_forecasting_phase2.sce`, `test_explanation_engine.sce`, `test_statistical_integrity_phase5.sce`).
  - Stale pre-Phase-2 `verification_logs/*.log` removed; `README.md` synchronized; permanent audit reports & harnesses compiled in `reports/audit/`.
  - `config/market_data_config.json` remains untracked and `.gitignore`d (zero credentials leaked).
- **Verified Post-Fix Test Totals (Scilab `2026.1.0`, Isolated Clean Copy, All Exit Code `0`):**
  - **6 Core Unit Suites:** **827 / 827 passed** (`0 failed`) — Engine `390`, Adapter `110`, Explanation `101`, Phase 2 Ridge `93`, GUI Workflow `79`, Phase 5 Stat Integrity `54`.
  - **Benchmarks:** `95 / 95` (cached repo mode); `91 / 91` (`tools/test_benchmark_nocache.sce`, 5 offline datasets).
  - **End-to-End Release Gate (`tools/verify_e2e_release.sce`):** `54 passed, 0 failed, 0 skipped` (cached); `52 passed, 0 failed, 2 skipped` (`STOCKVISION_NO_CACHE=1`).
  - **Permanent Harnesses (`reports/audit/harness/`):** `repro_gui.sce`: `85 / 85 passed` (`0 failed`); `repro_engine.sce`: `128 passed, 4 failed` (pre-existing F-6 BUG-04 residue, `2` BOM checks omitted without `SV_REAL_BOM`).

---

## 3. Immediate Next Action Required

1. **Review Publication Package & Audit:** Review [`GITHUB_PUBLICATION_READINESS.md`](file:///E:/Projects/StockVision/reports/audit/GITHUB_PUBLICATION_READINESS.md) and the external publication bundle before authorizing staging/commit/push to `Subodh-17/stockvision-scilab-gui` (`main`).
2. **Remaining Follow-Up (Post-Publication):** Migrate Twelve Data `http_get` from `?apikey=` query param to HTTP `Authorization: apikey` header (with `https://` host allowlist) in [`market_data_adapter.sce`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/market_data_adapter.sce).
