# StockVision: quality before the work

**73 of 100.** This is the newest code at the start (`7fab087`), including open pull requests. The public main branch is older and has more faults.

| Dimension | Points | Score |
|---|---|---|
| Functional correctness | 20 | 13 |
| Security and privacy | 15 | 12.5 |
| Reliability and fault tolerance | 15 | 12 |
| Architecture and maintainability | 15 | 10.5 |
| Test quality and verification | 15 | 12 |
| Performance and resources | 10 | 7.5 |
| Simplicity (little AI slop) | 5 | 2.5 |
| Documentation and operation | 5 | 3 |

Points are given for behaviour that was seen to work, not because a test, document or library exists. Allow about 5 points either way.

## What was wrong

| No. | Severity | Finding | Files |
|---|---|---|---|
| V1 | High | The backtest traded one day after the day it had forecast | 01_Source_Code/scilab_gui_app/model_engine.sce |
| V2 | Medium | BUY and SELL were shown for models that lose to the naive guess | gui_app.sce, model_engine.sce |
| V3 | Medium | "AI Insights" was text from fixed rules, some of it wrong | explanation_engine.sce |
| V4 | Medium | 26 self-certifying process reports | reports/ |
| V5 | Medium | Outputs, PDFs and screenshots did not match the program | 05_GUI_Screenshots/, 06_Sample_Outputs/, 02_Documentation/ |
| V6 | Medium | Benchmark files and the demo video are older than the program | 06_Sample_Outputs/benchmarks/, 03_Demo_Video/ |
| V7 | Medium | Labels are cut off in a small window | gui_app.sce |
| V8 | Low | Long files and duplicated helpers | model_engine.sce (2,843 lines), market_data_adapter.sce, gui_app.sce |

Causes and results are in the [final report](ENGINEERING_QUALITY_FINAL_REPORT.md).

## Evidence and limits

Work of 26 December 2026, on the branch `fix/engineering-excellence`, starting from commit `7fab087` and checked at `fa99d7a`. Nothing was deployed.
