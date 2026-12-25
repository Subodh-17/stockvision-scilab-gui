# StockVision: performance review

| Measure | Result |
|---|---|
| Loading a 300-row file | 0.3 s |
| Five models with 5-fold walk-forward check, 300 rows | 0.16 to 0.42 s |
| Loading the engine | 0.02 s |

No speed change was made. Files with many thousands of rows were not tried.

## Findings

None found.

## Evidence and limits

Work of 26 December 2026, on the branch `fix/engineering-excellence`, starting from commit `7fab087` and checked at `fa99d7a`. Nothing was deployed. Times come from one Windows laptop and vary between runs.
