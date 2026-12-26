# Final Quality Scorecard — StockVision (Scilab 2026.1.0)

**Date:** 2026-12-26  
**Note:** Antigravity scored independently from live execution, diff inspection, visual screenshot review, and ToUnicode PDF decoding. Scores are not copied from Claude.

## 1. Eight-Dimension Rubric Comparison (100 points)

| Dimension | Max | Claude (`7fab087`) | Claude (`fa99d7a`) | Antigravity (`7b60895`) | Antigravity (post-fix) | Key Basis for Antigravity Post-Fix Score |
|---|---:|---:|---:|---:|---:|---|
| Functional correctness | 20 | 13.0 | 16.5 | 15.5 | **16.5** | Backtest timing & lookahead mathematically verified (`0` error); AG-1/AG-2/AG-4 fixed. Deducted for optimistic same-close fill, day-1 vs day-k>1 entry-cost asymmetry in `equity_stats`, and no significance test. |
| Security and privacy | 15 | 12.5 | 12.5 | 13.0 | **13.0** | Header-only auth, strict HTTPS allowlists, redirect blocking, origin-bound cache, key masking, 0 tracked secrets, 0 network calls in harness. Not externally pen-tested. |
| Reliability and fault tolerance | 15 | 12.0 | 12.0 | 12.0 | **12.5** | Robust CSV validation, offline fallback, fail-closed `%nan` and `+Inf` `theil_u2` handling. Deducted for Windows `WScilex.exe` exit `10000` on `test_forecasting_phase2.sce`. |
| Architecture and maintainability | 15 | 10.5 | 10.5 | 10.0 | **10.0** | Clean headless engine separation. Deducted for large monoliths (`model_engine.sce` 2,843 lines, `gui_app.sce` 1,638 lines, `explanation_engine.sce` 1,438 lines), duplicated helpers, CRLF/LF CSV drift. |
| Test quality and verification | 15 | 12.0 | 12.5 | 13.0 | **13.5** | 1,163 CI assertions + 217 harness checks (0 failures), hand-calculated & perfect-forecast tests, static hygiene, new edge-case tests. Deducted for no live Twelve Data/Gemini tests. |
| Performance and resources | 10 | 7.5 | 7.5 | 8.0 | **8.0** | `0.0185s` engine load, `0.3344s` CSV load, `0.2264s` 5-model+WF (300 rows), `0.5978s` (1k), `1.3221s` (2k), `4.2214s` (5k). Slight super-linear scaling at 5k rows. |
| Simplicity (little AI slop) | 5 | 2.5 | 3.0 | 3.0 | **3.0** | Clean `README.md`, `Explanation` rename, quarantined `reports/history/`. Deducted for verbose offline template prose and residual historical AI-era markdown. |
| Documentation and operation | 5 | 3.0 | 4.0 | 3.5 | **4.0** | Checklist synced to actual PNGs & `Scilab 2026.1.0, Windows`; `on_about()` updated; clean MIT licence. Deducted for stale 1-sentence `StockVision_README.pdf` (AG-7), older `benchmarks/` & video, `"frictionless"` phrasing in `sample_outputs.txt:75`. |
| **Total** | **100** | **73.0** | **78.5** | **78.0** | **80.5** | **+2.5 pts over Claude's `7b60895`** |

## 2. AI-Slop Score (0–100, lower is better)

| Metric | Claude (`7fab087`) | Claude (`fa99d7a`) | Antigravity (`7b60895`) | Antigravity (post-fix) |
|---|---:|---:|---:|---:|
| AI-slop score | 42 | 33 | **36** | **34** |

Why Antigravity rates AI slop slightly higher than Claude (`36` at `7b60895`, `34` post-fix):
- Offline explanation template retains verbose banner/corporate wording (`"STOCKVISION FORECAST INTELLIGENCE & EXPLANATION BRIEFING"`).
- `MANUAL_TEST_CHECKLIST.md` drifted from actual screenshots in the very commit claiming to sync them (`fa99d7a`) — fixed post-audit.
- `reports/history/` and `reports/audit/` remain large repositories of historical AI-authored markdown (properly quarantined with a blunt warning banner, which keeps the penalty bounded).

## 3. Final Verdict

**PASS — Ready for owner review/merge of `audit/antigravity-excellence`.**  
Claude's core engineering fixes (`be4c6a6` backtest timing and `7b60895` trailing-space cleanup) are verified sound. No P0 or P1 defects remain. Five P2/P3 defects missed or introduced by Claude (`AG-1`–`AG-6`) are fixed with regression tests on `audit/antigravity-excellence`; three minor documentation/formatting items (`AG-7`–`AG-9`) remain open and transparently recorded.
