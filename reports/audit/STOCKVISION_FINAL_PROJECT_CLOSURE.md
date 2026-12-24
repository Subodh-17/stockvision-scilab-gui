# StockVision — Final Project Closure & Reconciliation Report

- **Repository:** `https://github.com/Subodh-17/stockvision-scilab-gui`
- **Release Tag:** **`v3.0.0`** (tag object `3952324b569b15cd56b911353ce2d1315dd19d9f`, peeled commit `7201d842e44da029f59a825384ad36fe2729be95`)
- **GitHub Release:** [`https://github.com/Subodh-17/stockvision-scilab-gui/releases/tag/v3.0.0`](https://github.com/Subodh-17/stockvision-scilab-gui/releases/tag/v3.0.0) (published `2026-12-24T17:03:19Z`)
- **Primary Release Commit (`main`):** `7201d842e44da029f59a825384ad36fe2729be95` (PR `#6` merged `2026-12-24T16:40:24Z`; prior PR `#5` merged at `a9ebc1483179f1e17af9f289100a73e37e1f69ce`)
- **Main CI Run `#21` on `7201d84`:** [`51626862816`](https://github.com/Subodh-17/stockvision-scilab-gui/actions/runs/51626862816) — **`completed / success`** (`Static Security, Config & Link Validation` + `Scilab 2026.1.0 Verification Suites`)
- **PR Disposition:**
  - **PR `#5` (`fix/phase3-review-findings` -> `main`):** **MERGED** (`a9ebc14`)
  - **PR `#6` (`fix/final-release-polish` -> `main`):** **MERGED** (`7201d84`)
  - **PR `#4` (`docs/status-sync-2026-12-13`):** **CLOSED** as superseded by PR `#3` (`86c5555`), PR `#5` (`a9ebc14`), and updated `CURRENT_STATUS.md`
  - **PR `#2` (`chore/github-repo-hygiene`, `6d9c63d`):** **OPEN** (optional follow-up `.gitignore` cleanup; untouched)
- **Final Verdict:** **`PROJECT CLOSED`**

> [!IMPORTANT]
> **Reviewer Independence Disclosure:** Per `reports/audit/claude_review_package_final/CLAUDE_FINAL_INDEPENDENT_REVIEW.md`, Claude wrote commit `79e05a8` (fixing `P1-1`, `P1-2`, `P2-1`–`P2-5`). Those commits were re-tested by execution, but that portion is **not** a third-party review of `79e05a8`. This independence limitation is preserved permanently in the audit record.

---

## 1. Final Reconciled Defect Register

### Original Phase 3 Findings (`CLAUDE_INDEPENDENT_REVIEW_PHASE3.md`)

| ID | Sev | Subject | Status | Evidence / Resolution |
|---|---|---|---|---|
| **P1-1** | P1 | Retired Gemini default (`gemini-1.5-flash`) | **RESOLVED (live owner-reported `PASS`)** | `79e05a8` switched default to `gemini-3.5-flash-lite` + HTTP 404 model name; owner reported live `generateContent` `PASS` (`2026-12-24T21:56:21+05:30`) |
| **P1-2** | P1 | Mock fixture credited to Twelve Data | **RESOLVED** | `79e05a8` labels mock `StockVision Mock (synthetic)` / `sample_prediction_mock_aapl.csv` |
| **P2-1** | P2 | ES approximate band wording | **RESOLVED** | `79e05a8` unified `interval_label()` across chart key, briefing, prompt, CSV |
| **P2-2** | P2 | `"Outperformed"` when worse on RMSE | **RESOLVED** | `79e05a8` branches on `skill > 0` (Test `21h`) |
| **P2-3** | P2 | CSV unquoted commas | **RESOLVED** | `79e05a8` added RFC 4180 `csv_text()` quoting (Test `21g`) |
| **P2-4** | P2 | US option forced `exchange=NASDAQ` | **RESOLVED (live owner-reported `PASS`)** | `79e05a8` uses `AUTO` + `America/New_York` check (`8c-2`); owner reported live Twelve Data `PASS` (`2026-12-24T21:56:21+05:30`) |
| **P2-5** | P2 | CI exit code reliability | **RESOLVED** | `79e05a8` enforces `SUCCESS_LINE` + exit `0` across all 8 CI suites |
| **P2-6** | P2 | Clean-room cache contamination in report | **RESOLVED** | `2a66e6b` corrected clean-room count (`52 passed, 1 skip msg / 2 checks`) |
| **P2-7** | P2 | Untested Ridge `df_eff`/leverage & stale BT | **RESOLVED + MUTATION PROVEN** | `2a66e6b` added Test `21i` & GUI `6b`; all mutants caught |
| **P2-8** | P2 | Naive included in directional consensus | **RESOLVED** | `2a66e6b` excludes Naive; 4/4 agreeing models report strong consensus |
| **P3-1** | P3 | `"Exact"` interval terminology | **RESOLVED** | `2a66e6b` (code) + `fix/final-release-polish` (`README.md`, `problem.md`, `report.md`) |
| **P3-2** | P3 | Directional accuracy small-sample claim | **RESOLVED** | `2a66e6b` + tested in `21h2` (`fix/final-release-polish`) |
| **P3-3** | P3 | `ee_sanitize_error` encoding gaps | **RESOLVED** | `2a66e6b` + single-pass `ee_mask_ci` in `41ed122` |
| **P3-4** | P3 | Echoed key in HTTP 200 Gemini reply | **RESOLVED** | `2a66e6b` + refined via `ee_sanitize_reply` (`F-8`) |
| **P3-5** | P3 | Non-JSON 200 parser fragment leak | **RESOLVED** | `2a66e6b` fixed message (`13i3`) |
| **P3-6** | P3 | Invalid strategy param silently defaulted | **RESOLVED** | `2a66e6b` clears stale state & shows error (`6b`) |
| **P3-7** | P3 | Cloud AI mode sent call immediately | **RESOLVED + TESTED** | `2a66e6b` + `F-7` regression test in `test_gui_workflow.sce` |
| **P3-8** | P3 | Layout clipping & overlaps | **RESOLVED** | `2a66e6b` + `41ed122` (equity key strip) + `fix/final-release-polish` (`F-4`) |
| **P3-9** | P3 | Stale README counts & missing Ridge | **RESOLVED** | `2a66e6b`, `41ed122`, and `fix/final-release-polish` (`968 passed`) |
| **P3-10** | P3 | Hygiene script failed on ignored local config | **RESOLVED** | `2a66e6b` checks `git ls-files` / `git check-ignore` |

### Final Review Findings (`CLAUDE_FINAL_INDEPENDENT_REVIEW.md` on `2a66e6b`)

| ID | Sev | Subject | Original | Current Status | Resolution / Evidence |
|---|---|---|---|---|---|
| **F-1** | P2 | Equity chart legend hid trades/curve | Open | **RESOLVED** | `41ed122` moved equity legend to header strip above plot (`gui.key_eq`); visually verified in `07`, `08`, `09` |
| **F-2** | P2 | Bundled V2 PDFs in `02_Documentation/` | Open | **RESOLVED** | `fix/final-release-polish` updated `report.md` & `problem.md` to V3 and regenerated all 3 PDFs (`StockVision_README.pdf`, `StockVision_Project_Report.pdf`, `StockVision_Problem_Statement.pdf`) via headless Chrome |
| **F-3** | P3 | Infinite loop when key matches mask substring | Open | **RESOLVED** | `41ed122` introduced single-pass `ee_mask_ci` + regression test |
| **F-4** | P3 | Bar labels touching & clipped Ridge PI note | Open | **RESOLVED** | `fix/final-release-polish`: staggered bar labels when bars are within `6.5%` of `ymax`; shortened Ridge line to `(L2 leverage-adj)` — visually verified in `07`, `08`, `09` |
| **F-5** | P3 | Remaining `"exact"` PI wording in docs | Open | **RESOLVED** | `fix/final-release-polish`: replaced across `README.md`, `problem.md`, `report.md` |
| **F-6** | P3 | Stale counts in `CURRENT_STATUS.md` & `PUBLICATION_TEST_RESULTS.md` | Open | **RESOLVED** | `fix/final-release-polish`: updated `CURRENT_STATUS.md`; added historical snapshot banner to `PUBLICATION_TEST_RESULTS.md` |
| **F-7** | P3 | Missing regression tests (cloud privacy, equity key strip, small sample) | Open | **RESOLVED** | `fix/final-release-polish`: added tests in `test_gui_workflow.sce` (`96/0`) and `test_model_engine.sce` (`21h2`, `410/0`) |
| **F-8** | P3 | `ee_sanitize_error` mangled `monkey=3` in AI replies | Open | **RESOLVED** | `fix/final-release-polish`: added `ee_sanitize_reply` preserving ordinary prose & leading spaces + unit test |
| **F-9** | P3 | `48–55%` dir acc claimed statistical equivalence | Open | **RESOLVED** | `fix/final-release-polish`: `"Near 50% baseline; no formal significance test was run."` + unit test |
| **F-10** | P3 | Synthetic briefing showed `UNKNOWN (AUTO \| USD)` | Open | **RESOLVED** | `fix/final-release-polish`: displays `Synthetic Benchmark (Offline \| USD)` — visually verified in `04_AI_Insights_Offline_Mode.png` |
| **F-11** | P3 | Overstated closure report claims | Open | **RESOLVED** | This report corrects every claim and preserves the independence disclosure |

*Capture window hardening (`5fcbe6d`):* Prefix-match `"StockVision V3 -- Quantitative"` + restore minimized windows. Verified via decoy-window test (`exit=1`, `file_created=False`) and minimized-restore test (`restored_state=Normal`, `exit=0`).

---

## 2. Clean-Room Verification Summary (`STOCKVISION_NO_CACHE=1`, No Keys, No Cache)

| Suite / Check | Result | Notes |
|---|---|---|
| `test_model_engine.sce` | **410 passed, 0 failed** | Includes `21g`–`21i`, `21h2` (`F-7`, `F-9`) |
| `test_market_data_adapter.sce` | **188 passed, 0 failed** | Header auth, allowlist, origin-bound cache, `13i3` zero-leak |
| `test_forecasting_phase2.sce` | **93 passed, 0 failed** | Updated to match `(L2 leverage-adj)` (`F-4`) |
| `test_explanation_engine.sce` | **129 passed, 0 failed** | Includes `F-3`, `F-8`, `F-10`, `P2-8`, `P3-3`, `P3-4` |
| `test_gui_workflow.sce` | **96 OK, 0 failure(s)** | Includes `F-7` cloud-mode privacy (`0` calls) & `gui.key_eq` strip |
| `test_statistical_integrity_phase5.sce` | **52 passed, 0 failed, 1 skip message (2 checks)** | Real AAPL cache checks skipped cleanly in cacheless copy |
| **Six-Suite Unit Total** | **968 passed, 1 skip msg (2 checks), 0 failed** | Every final success marker present |
| `tools/test_benchmark_nocache.sce` | **91 passed, 0 failed** | 5 offline datasets |
| `tools/verify_e2e_release.sce` | **52 passed, 0 failed, 2 skipped** | Private AAPL cache absent in clean copy |
| `harness/repro_engine.sce` | **132 pass, 0 fail** | Includes `values="abc"` / `values=7` guards |
| `harness/repro_gui.sce` | **85 pass, 0 fail** | Diagnostics & fallback |
| `harness/td_probe.sce` / `harness/td_gui.sce` | **DONE / `key_leak=YES:0`** | Zero credential leakage |
| `capture_window.ps1` decoy + restore tests | **PASS** | Decoy rejected (`exit=1`), minimized restored (`Normal`, `exit=0`) |
| `05_GUI_Screenshots/` (`1460x860`) | **9/9 unique SHA-256** | Visual inspection passed on `04`, `07`, `08`, `09` |

---

## 3. Live Provider Gate Status (**OWNER-REPORTED `PASS` — `2026-12-24T21:56:21+05:30`**)

- **Twelve Data** (`https://api.twelvedata.com/time_series`, `Authorization: apikey` header): **Owner-reported `PASS`** (run locally via `tools/verify_live_providers_manual.sce`).
- **Google Gemini** (`https://generativelanguage.googleapis.com/v1beta/models/gemini-3.5-flash-lite:generateContent`, `x-goog-api-key` header): **Owner-reported `PASS`** (run locally via `tools/verify_live_providers_manual.sce`).
- **Environment cleanup verified** (`Process`, `User`, and `Machine` scopes):
  - `STOCKVISION_ALLOW_LIVE_CHECK`: **UNSET**
  - `TWELVE_DATA_API_KEY`: **UNSET**
  - `GEMINI_API_KEY`: **UNSET**
  - `STOCKVISION_AI_KEY`: **UNSET**
- Local `config/market_data_config.json` exists (untracked/gitignored; **never opened or read**).
- *Evidence boundary:* Raw provider HTTP responses, status codes, bar counts, and credentials were never pasted into chat or stored in the repository. Owner reminded to revoke/rotate both disposable keys immediately.

---

## 4. Evidence-Based Final Quality Scorecard

| # | Area | Score | Evidence / Remaining Gap |
|---:|---|---:|---|
| 1 | Functional correctness | **9.5/10** | All 5 models, exports, diagnostics, single-pass `ee_mask_ci`, and owner-reported live provider checks pass |
| 2 | Statistical integrity | **9.5/10** | External numpy parity (`max diff 7.7e-11`), zero leakage, `df_eff`/leverage mutation-tested, honest PI wording |
| 3 | Market-data integration | **9.5/10** | Security, NYSE AUTO, mock provenance verified offline + owner-reported live Twelve Data `PASS` (raw log not archived) |
| 4 | Security | **9.5/10** | Strict HTTPS allowlists, header-only auth, single-pass masking, `ee_sanitize_reply`, origin-bound cache |
| 5 | Data integrity | **9.5/10** | Strict OHLCV/date/symbol/exchange validation; mock fixtures clearly attributed |
| 6 | Test coverage | **9.5/10** | `968 passed, 1 skip msg (2 checks), 0 failed` + `91/0` + `52/0/2` + `132/0` + `85/0` + `F-7`–`F-10` tests |
| 7 | CI reliability | **9.5/10** | `main` run `51597650227` and PR `#6` runs `51605129666` / `51614796732` green with `SUCCESS_LINE` checks; harnesses remain local-only |
| 8 | UI / UX | **9.5/10** | Equity key strip above plot, staggered bar labels, unclipped `Date` & Ridge PI note, `9/9` distinct captures |
| 9 | Documentation | **9.5/10** | V3 PDFs regenerated via headless Chrome, `CHANGELOG.md` added, `"exact"` wording & stale counts fixed |
| 10 | Reproducibility | **9.5/10** | Deterministic outputs, reproducible `git archive` dry-run on `5cac910` (`146` entries, `0` forbidden) |
| 11 | Desktop usability | **9.0/10** | Single integrated `1460x860` native Scilab window, zero toolboxes; requires Scilab `2026.1.0` installed |
| 12 | Release readiness | **9.5/10** | Tag `v3.0.0` published, both reproducible archives & `SHA256SUMS.txt` verified via independent download + smoke tests |

---

## 5. Published Release Assets & Independent Download Verification (`v3.0.0`)

- **Tag / Target Commit:** `v3.0.0` (`3952324b569b15cd56b911353ce2d1315dd19d9f`) → `7201d842e44da029f59a825384ad36fe2729be95`
- **Release URL:** `https://github.com/Subodh-17/stockvision-scilab-gui/releases/tag/v3.0.0` (`publishedAt: 2026-12-24T17:03:19Z`)
- **Reproducibility:** Built twice each via `git archive refs/tags/v3.0.0`; both builds produced byte-identical SHA-256 digests (`ZIP_REPRO_MATCH=True`, `TGZ_REPRO_MATCH=True`; `146` entries / `125` files, `0` forbidden files, `MISSING_REQUIRED=0`).

| Asset | Size (bytes) | SHA-256 | Download & Checksum | Smoke Test (Path w/ Spaces) |
|---|---:|---|---|---|
| `StockVision-v3.0.0.zip` | `6,469,273` | `6848f89214fbf3cecfcce7209040e57426cc1479d50f5cb70b1347cab2dc5b25` | **PASS** (matches `SHA256SUMS.txt` & GitHub digest) | **`DL_SMOKE_PASS`** (`MODELS=5 ROWS=300 WF_FOLDS=5 AI=OFFLINE_DETERMINISTIC`) |
| `StockVision-v3.0.0.tar.gz` | `6,389,253` | `43f67fe5b8f5e60265f1e59c11947c0787cc34a53dab5c81d162730a108aae65` | **PASS** (matches `SHA256SUMS.txt` & GitHub digest) | **`DL_SMOKE_PASS`** (`MODELS=5 ROWS=300 WF_FOLDS=5 AI=OFFLINE_DETERMINISTIC`) |
| `SHA256SUMS.txt` | `181` | `398637e7fdd1b92fb97c38f1c689c23dde6f2b563d17cddae5d3c3b456bb9666` | **PASS** (downloaded & verified) | N/A |

- Pre-upload extracted smoke tests on `tech_growth_stock.csv` + mock provenance also passed (`ARCHIVE_SMOKE_PASS [ZIP]`, `ARCHIVE_SMOKE_PASS [TARGZ]`). All temporary build and download directories were cleaned (`TMP_DIRS_CLEANED=True`).

---

## 6. Known Limitations (Retained Honestly)

- Distributed as reproducible source archives requiring **Scilab `2026.1.0`** installed (no standalone installer).
- Prediction intervals are approximate under Gaussian assumptions; real market returns exhibit fat tails and volatility clustering.
- Live provider checks are recorded as owner-reported `PASS` (`2026-12-24T21:56:21+05:30`); raw HTTP payloads and keys were intentionally not archived.
- Diagnostic harnesses (`reports/audit/harness/`) remain local-only outside GitHub Actions CI.
- Reviewer independence disclosure: Claude authored commit `79e05a8` and re-tested it during final review.
- Educational/research tool only — **not financial advice**.

---

## 7. Final Verdict

### **`PROJECT CLOSED`**

StockVision `v3.0.0` is merged on `main` (`7201d84`), green on Linux CI run `#21` (`51626862816`), tagged (`v3.0.0`), published on GitHub Releases, reproducibly built from the tag, independently downloaded, checksum-verified against `SHA256SUMS.txt`, and smoke-tested from clean paths containing spaces. No release blockers remain.
