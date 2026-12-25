# StockVision: AI slop

**Before 42, after 33** (0 is clean, 100 is worst). AI slop means code, text or claims that add volume but no value.

| Part | Most possible | Before | After |
|---|---|---|---|
| Look and wording | 15 | 6 | 5 |
| Substance behind the claims | 25 | 8.5 | 5 |
| Code | 20 | 8 | 8 |
| Documents | 15 | 10.5 | 6.5 |
| Usefulness | 15 | 6.5 | 6.5 |
| Engineering habits | 10 | 2.5 | 2 |

## Findings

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

### V6. Benchmark files and the demo video are older than the program (Medium, open)

- **Files:** 06_Sample_Outputs/benchmarks/, 03_Demo_Video/
- **Cause:** The benchmark uses real prices from an online service.
- **Status:** Stated in the README.

### V8. Long files and duplicated helpers (Low, open)

- **Files:** model_engine.sce (2,843 lines), market_data_adapter.sce, gui_app.sce
- **Cause:** Grew over time.
- **Status:** Not changed: no fault comes from it.

Safety checks, validation, tests and useful documents were not removed to lower the score.

## Evidence and limits

Work of 26 December 2026, on the branch `fix/engineering-excellence`, starting from commit `7fab087` and checked at `fa99d7a`. Nothing was deployed. The score is a judgement; allow about 7 points either way.
