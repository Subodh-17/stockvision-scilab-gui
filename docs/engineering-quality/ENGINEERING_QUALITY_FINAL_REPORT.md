# StockVision: final quality report

**Quality 73 → 78.5 of 100. AI slop 42 → 33** (lower is better). 5 findings fixed, 3 left. Critical left: 0. High left: 0.

| Dimension | Points | Before | After | Reason |
|---|---|---|---|---|
| Functional correctness | 20 | 13 | 16.5 | The backtest traded one day too late, so even a perfect forecast could lose money. Corrected and proven with a perfect forecast. |
| Security and privacy | 15 | 12.5 | 12.5 | A desktop program with little to attack. Input files and online replies are checked strictly. |
| Reliability and fault tolerance | 15 | 12 | 12 | Bad rows, short files and failed downloads give clear messages. |
| Architecture and maintainability | 15 | 10.5 | 10.5 | Calculation and window are separate, but the files are long. Not changed. |
| Test quality and verification | 15 | 12 | 12.5 | All six Scilab suites pass. Live online calls are tested only against fixed replies. |
| Performance and resources | 10 | 7.5 | 7.5 | All five models with walk-forward checks take 0.2 to 0.4 s on 300 rows. |
| Simplicity (little AI slop) | 5 | 2.5 | 3 | Process reports moved to history. Some helper code is still duplicated. |
| Documentation and operation | 5 | 3 | 4 | README rewritten, outputs and screenshots regenerated. MIT licence. |
| **Total** | **100** | **73** | **78.5** | |

Both scores use the same scale. Allow about 5 points either way. The same reviewer fixed the code and scored it, so an outside check would add confidence.

## Hosting

**Fully operational** as a desktop program on Windows with Scilab 2026.1. There is nothing to host. The published release v3.0.0 is older and still has finding V1.

## Fixed

### V1. The backtest traded one day after the day it had forecast (High, fixed)

- **Files:** 01_Source_Code/scilab_gui_app/model_engine.sce
- **Cause:** A forecast for day T+1 was filled at the close of T+1.
- **Fix:** It now trades at the close of day T.
- **Check:** test_model_engine.sce: a perfect forecast earns exactly every rising day

### V2. BUY and SELL were shown for models that lose to the naive guess (Medium, fixed)

- **Files:** gui_app.sce, model_engine.sce
- **Cause:** The signal looked only at the forecast change.
- **Fix:** A model that does not beat the naive guess gives NO SIGNAL.
- **Check:** test_model_engine.sce, test_statistical_integrity_phase5.sce

### V3. "AI Insights" was text from fixed rules, some of it wrong (Medium, fixed)

- **Files:** explanation_engine.sce
- **Cause:** The name promised more than the code did.
- **Fix:** The tab is called Explanation, and the wrong advice is gone.
- **Check:** test_explanation_engine.sce

### V4. 26 self-certifying process reports (Medium, fixed)

- **Files:** reports/
- **Cause:** Written after each development phase.
- **Fix:** Moved to reports/history with a warning.
- **Check:** link check

### V5. Outputs, PDFs and screenshots did not match the program (Medium, fixed)

- **Files:** 05_GUI_Screenshots/, 06_Sample_Outputs/, 02_Documentation/
- **Cause:** Not regenerated after changes.
- **Fix:** Regenerated. The checklist and README match the new screenshots.
- **Check:** verify_static_hygiene.py

## Not fixed

### V6. Benchmark files and the demo video are older than the program (Medium, open)

- **Files:** 06_Sample_Outputs/benchmarks/, 03_Demo_Video/
- **Cause:** The benchmark uses real prices from an online service.
- **Status:** Stated in the README.

### V7. Labels are cut off in a small window (Medium, open)

- **Files:** gui_app.sce
- **Cause:** Fixed sizes.
- **Status:** Not changed.

### V8. Long files and duplicated helpers (Low, open)

- **Files:** model_engine.sce (2,843 lines), market_data_adapter.sce, gui_app.sce
- **Cause:** Grew over time.
- **Status:** Not changed: no fault comes from it.

## Remaining risks

A new release is needed before users get the corrected backtest. No model beats the naive guess on the bundled data, so the program is for learning, not for decisions.

## Tests

| Suite | Result |
|---|---|
| Model engine | all checks pass |
| Statistical integrity | all checks pass |
| Forecasting phase 2 | all checks pass |
| Market data adapter | all checks pass |
| Explanation text | all checks pass |
| Window workflow | all checks pass |

On this computer Scilab ends the model engine suite with exit code 16 although it reports 0 failures. The same happens without these changes. Not tested: live calls to Twelve Data and Gemini.

## Commits

- `be4c6a6` fix(backtest): trade the day the forecast is for; no signal from a model that loses to naive
- `fa99d7a` docs: match the screenshot checklist and README to the current screenshots

57 files changed, 390 insertions(+), 587 deletions(-). The list of files: `git diff --stat 7fab087..fa99d7a`.

See also: [before](ENGINEERING_QUALITY_BASELINE.md), [AI slop](AI_SLOP_AUDIT.md), [security](SECURITY_REVIEW.md), [architecture](ARCHITECTURE_REVIEW.md), [performance](PERFORMANCE_REVIEW.md), [tests](TEST_QUALITY_REPORT.md).

## Evidence and limits

Work of 26 December 2026, on the branch `fix/engineering-excellence`, starting from commit `7fab087` and checked at `fa99d7a`. Nothing was deployed.
