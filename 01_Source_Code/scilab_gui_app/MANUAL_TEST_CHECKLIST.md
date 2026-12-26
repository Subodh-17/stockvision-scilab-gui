# StockVision V3 manual test checklist (integrated dashboard)

Run from this folder in Scilab: `exec("gui_app.sce", -1);`
Recommended window: about 1500 x 980 px (the window shrinks to the screen; text panels then scroll).

Automated coverage that does **not** replace this list:
- `test_model_engine.sce` (311 checks, 0 failures on Scilab 2026.1.0)
- `test_market_data_adapter.sce` (60 checks, 0 failures on Scilab 2026.1.0)
- `test_gui_workflow.sce` (56 checks, 0 failures, drives the real GUI callbacks and graphics contexts)
- Total automated assertions: 427 checks (100% passing)

## A. Launch and single-window rule
- [ ] The app opens **one** figure window with title band ("STOCKVISION V3"), left controls, and panels for price chart,
      info (Data Quality / Assumptions / Interpretation tabs), model results, comparison + ranking, comparison chart,
      equity curve, backtest summary and walk-forward.
- [ ] Charts/results panels show "No analysis yet" / "No comparison yet" / "No backtest yet".
- [ ] Run Backtest and Export Results are greyed out; Run Analysis, Compare Models, Walk Forward are enabled.
- [ ] Status bar reads "Ready. ..."; no popup appeared.

## B. Data quality & anomaly flags
- [ ] Info panel, *Data Quality* tab: rows, date range, missing values, duplicate dates,
      chronological order, invalid OHLC rows, training rows, testing rows (numbers match the dataset).
- [ ] Anomaly detection: Non-fatal price jumps (>50%), zero-volume bars, and date gaps (>14 days) are displayed.
- [ ] Move the split slider: training/testing rows change immediately; any earlier results are cleared.
- [ ] File > Load Custom CSV > `sample_data/messy_demo_data_quality.csv`: Chronological order = NO (sorted on load),
      Invalid OHLC rows = 1, "1 rows dropped on load" (118 rows kept of 120).
- [ ] A CSV with a wrong header or a duplicate date shows an error dialog and the app stays usable.

## B2. Real market data & provider provenance (Twelve Data)
- [ ] Select **Live Market: US Stock (Twelve Data)** or enter ticker `AAPL`: click **Fetch Live**.
      - Status bar indicates retrieval progress.
      - On success: Data Quality panel displays Data Provider (`Twelve Data`), Data Freshness (`Delayed 15m / End-of-Day`), Attribution notice (`Twelve Data`), Exchange (`NASDAQ`), Timezone (`America/New_York`), and retrieval timestamp.
      - Chart displays prices in USD (`Price (USD)`).
- [ ] Select **Live Market: India NSE (Twelve Data)** or enter ticker `INFY`: click **Fetch Live**.
      - Data Quality panel displays Indian exchange (`NSE`), Timezone (`Asia/Kolkata`), Currency (`INR`).
      - Chart Y-axis automatically displays `Price (INR)`.
- [ ] Offline Mock Fixtures: select `Mock Market: US AAPL (Offline)` or `Mock Market: India INFY (Offline)`.
      - Instantly loads prepackaged 65-bar market feed fixture without network access.
- [ ] Local Caching: re-fetching the same symbol within the configured 4-hour TTL loads from local cache with `[Local Cache Hit]` provenance label.
- [ ] Error Handling & No-Silent-Fallback Rule:
      - Empty ticker symbol triggers clear status error: "Ticker symbol cannot be empty."
      - Unconfigured API key raises explicit configuration notice directing user to `config/market_data_config.json` or `TWELVE_DATA_API_KEY`.
      - Under no circumstances does a fetch error silently substitute synthetic data. Prepackaged synthetic datasets remain available as explicitly labeled offline fallbacks.

## C. Single-model analysis (repeat for each model)
- [ ] Choose Linear Regression, AR Time-Series, Exponential Smoothing; click **Run Analysis**.
- [ ] Status shows "Training ...", "Updating dashboard...", then "Analysis complete." (green).
- [ ] Main chart shows training context, actual, predicted, 20-day MA, train/test divider, next-day forecast marker,
      and the **95% range whisker**; the colour key above it matches.
- [ ] Model Results lists model, prediction with 95% range [ci_lo, ci_hi] and range check, current close, signal, test RMSE, MAE, MAPE, R^2, direction accuracy,
      naive RMSE and the "beats / does NOT beat naive" verdict, train/test samples, model status (READY).
- [ ] Toggle "Show 20-day moving average": the MA line appears/disappears without re-running.
- [ ] Changing the model clears results (status says so) and disables Run Backtest / Export.

## D. Compare Models, ranking & research interpretation
- [ ] Click **Compare Models**. Table shows Naive, LR, AR, ES for RMSE, MAE, MAPE, R^2, direction accuracy,
      walk-forward RMSE/MAE; best value per row is green with `*`.
- [ ] Ranking lists mean ranks, primary ranking metric (RMSE), tie-break rule, best StockVision model with reasons,
      RMSE vs naive, and an honest statement when naive wins.
- [ ] Bar chart shows test-window RMSE and walk-forward mean RMSE per model, inside the main window.
- [ ] Switch to the **Interpretation** tab on the Info panel: displays dynamic quantitative research commentary
      covering model ranking, naive comparison, directional timing, sample power, walk-forward regime variation,
      and methodological limitations.
- [ ] Model status becomes WALK-FORWARD DONE once walk-forward has run.

## E. Walk-forward validation
- [ ] Click **Walk Forward Validation**: one row per fold with test-row range and RMSE per model, plus
      mean RMSE, mean MAE, fold RMSE std dev, total evaluated observations count.
- [ ] Load `messy_demo_data_quality.csv` (118 rows), set folds to 10, click Walk Forward Validation: the panel says 7 folds were used and why.
- [ ] Set folds to 3 and 6: the fold count in the panel follows.

## F. Backtest vs buy and hold
- [ ] Run Analysis, then **Run Backtest**; the Info panel switches to *Assumptions*.
- [ ] Summary strip and panel show starting/ending capital, total and annualized return, max drawdown,
      volatility, Sharpe, Calmar ratio, market exposure %, cumulative costs paid, trades, winning/losing, win rate,
      strategy vs buy and hold over identical period.
- [ ] Equity chart shows both curves and BUY/SELL markers.
- [ ] Change transaction cost or slippage: the backtest is cleared and the assumptions panel updates;
      re-running with higher costs lowers ending capital and increases cumulative costs paid.
- [ ] Enter `abc` as a threshold: red status-bar message, no crash, no popup.

## G. Export
- [ ] **Export Results** > `.txt`: report with V3 branding, Scilab platform version, data quality, parameters, results,
      95% ranges with their check, comparison, ranking, walk-forward dispersion, assumptions, backtest realism metrics,
      dynamic research interpretation, plus companion CSV tables (`_predictions.csv`, `_comparison.csv`,
      `_walkforward.csv`, `_backtest.csv`) next to it.
- [ ] Exporting twice to the same name creates `_2` files; nothing is overwritten.
- [ ] `.csv` gives the single Metric,Value table; `.pdf` gives the three charts only (no text panels or colour key).

## H. Reset, Model Info, stale state
- [ ] **Model Info** opens a dialog describing the selected model (assumptions, limitations; AR states it is not an LSTM).
- [ ] **Reset** restores dataset, model, split 80/20, lookback 10, folds 5, thresholds, costs and clears all panels.
- [ ] After any of: dataset change, split change, lookback change -> all results cleared.
      Fold change -> comparison cleared only. Cost/threshold change -> backtest cleared only.

## I. Capturing the required screenshots (if repeating by hand)
Use a window of about 1500 x 980 and the Tech Growth dataset unless stated. Capture the whole window.

| File | Steps |
|---|---|
| 01_Main_Analysis_Screen.png | Dataset = Volatile; Model = Ridge Regression (L2); Run Analysis. |
| 02_Five_Model_Comparison.png | Compare Models; Interpretation tab. |
| 03_Data_Quality_Provenance.png | Data Quality tab (still on Volatile). |
| 04_AI_Insights_Offline_Mode.png | Explanation tab with `Offline (rules)` selected; Explain Forecast. |
| 05_Representative_Export_Report.png | Run Backtest; Assumptions tab. |
| 06_Model_Comparison_Integrated.png | Switch Model to Linear Regression (keeps 5-model comparison); Data Quality tab. |
| 07_Backtest_Integrated.png | Dataset = Tech Growth; Model = AR Time-Series; Run Analysis; Compare Models; Run Backtest; Interpretation tab. |
| 08_Walk_Forward_Validation.png | Dataset = Blue Chip; Model = Exponential Smoothing; folds = 5; Walk Forward Validation; Run Backtest; Data Quality tab. |
| 09_Final_Dashboard.png | Dataset = Tech Growth; Model = Ridge Regression (L2); Run Analysis; Compare Models; Run Backtest; Explain Forecast; Interpretation tab. |

The committed screenshots were produced automatically with `tools/capture_screens.sce`
(Scilab 2026.1.0, Windows). `xs2png` does not capture uicontrols, so a screen capture is required.
