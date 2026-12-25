# StockVision: tests

| Suite | Result |
|---|---|
| Model engine | all checks pass |
| Statistical integrity | all checks pass |
| Forecasting phase 2 | all checks pass |
| Market data adapter | all checks pass |
| Explanation text | all checks pass |
| Window workflow | all checks pass |

On this computer Scilab ends the model engine suite with exit code 16 although it reports 0 failures. The same happens without these changes. Not tested: live calls to Twelve Data and Gemini.

## Tests added or changed for each fix

| No. | Fault | Check |
|---|---|---|
| V1 | The backtest traded one day after the day it had forecast | test_model_engine.sce: a perfect forecast earns exactly every rising day |
| V2 | BUY and SELL were shown for models that lose to the naive guess | test_model_engine.sce, test_statistical_integrity_phase5.sce |
| V3 | "AI Insights" was text from fixed rules, some of it wrong | test_explanation_engine.sce |
| V4 | 26 self-certifying process reports | link check |
| V5 | Outputs, PDFs and screenshots did not match the program | verify_static_hygiene.py |

## Evidence and limits

Work of 26 December 2026, on the branch `fix/engineering-excellence`, starting from commit `7fab087` and checked at `fa99d7a`. Nothing was deployed.
