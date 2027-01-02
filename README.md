# StockVision

A desktop app for Scilab that forecasts the next closing price of a stock with four simple models, and shows whether they beat the
simplest guess of all: *tomorrow equals today*.

On all three bundled datasets they do not. The app says so, and then shows **NO SIGNAL** instead of BUY or SELL. A signal needs a model that beats that guess
both on the test days and in walk-forward validation.

![StockVision main window](05_GUI_Screenshots/09_Final_Dashboard.png)

It is a learning project. It is **not investment advice**. The bundled price series are generated, not real; the forecast ranges were also checked on [real prices](#check-on-real-prices).

## What it does

- **Loads prices** from the bundled files, your own CSV, or Twelve Data with your own free key. Bad rows, duplicate dates, gaps and price
  jumps are counted and shown.
- **Forecasts** the next close with Linear Regression, Ridge Regression, AR and Holt exponential smoothing, next to the naive guess.
- **Gives a 95% range** sized from the model's past forecast errors, and counts how often the range held.
- **Compares** all five on the same test days, and again on five walk-forward folds.
- **Backtests** the forecasts with costs and slippage against buying once and holding.
- **Explains** the result in words from fixed rules. Google Gemini can write the text instead if you add your own key.
- **Exports** a text report, CSV files and a PDF chart.

## Run it

1. Install [Scilab 2026.1.0](https://www.scilab.org/). No toolboxes are needed.
2. In Scilab, go to `01_Source_Code/scilab_gui_app` and run:

```
exec("gui_app.sce", -1);
```

3. Choose a dataset and a model, then **Run Analysis**, **Compare Models** and **Run Backtest**. Each opens its own view: Forecast, Compare Models
   or Backtest. The tabs above the charts switch between them without calculating anything again.

The window is laid out for about 1500 x 980 pixels.

**Your own keys (optional).** Copy `config/market_data_config.json.example` to `config/market_data_config.json`, or set
`TWELVE_DATA_API_KEY`. For Gemini use `config/ai_config.json.example` or `GEMINI_API_KEY`. Git ignores both files. Keys are sent only in request
headers, only over HTTPS and only to these two services. Without keys, everything works offline.

## Models

| Model | What it uses |
| :--- | :--- |
| Naive | Today's close |
| Linear Regression | 12 features: prices, volume, 1-day return, moving averages, volatility and the last 3 closes |
| Ridge Regression | 13 features: returns, moving-average gaps, daily range, volume ratio and past closes, with a fixed penalty of 1.0 |
| AR(p) | The last *p* closes, 10 by default |
| Holt smoothing | Level and trend, with fixed weights 0.3 and 0.1 |

All are linear or smoothing methods. There is no neural network.

## Results on the bundled data

Test error (RMSE, lower is better), 80/20 split, from `generate_sample_outputs.sce`:

| Dataset (generated) | Measure | Naive | Linear | AR | Holt | Ridge |
| :--- | :--- | ---: | ---: | ---: | ---: | ---: |
| Tech Growth | Test days | **2.5810** | 2.7308 | 2.6780 | 3.1123 | 2.7098 |
| | Walk-forward mean | **2.4551** | 2.5608 | 2.5355 | 3.2314 | 2.5767 |
| Blue Chip | Test days | **1.6822** | 1.7692 | 1.7775 | 2.7713 | 1.8559 |
| | Walk-forward mean | **1.8542** | 2.0941 | 2.1382 | 2.6448 | 2.1566 |
| Volatile | Test days | **5.6014** | 6.7955 | 6.5915 | 8.3150 | 7.2723 |
| | Walk-forward mean | **3.7203** | 4.0955 | 3.9121 | 5.1572 | 4.1548 |

The naive guess has the lowest error everywhere.

**How often the 95% range held.** Over the last 150 days of each series, fitted again each day on the first 80% of the rows known by then, the
ranges held 90.7% to 98.0% of the time. The ranges used before, sized from training errors, held 76.0% to 96.7%.

### Check on real prices

Twelve stocks and funds from the US, India and the UK (picked before any result was seen), last 150 trading days up to 30 or 31 December 2026, each model
fitted again every day as the app does. From `tools/measure_real_prices.sce`; every stock is in `06_Sample_Outputs/benchmarks/real_price_check.csv`.

| | Naive | Linear | AR | Holt | Ridge |
| :--- | ---: | ---: | ---: | ---: | ---: |
| 95% range held, average | 95.5% | 95.3% | 95.1% | 94.8% | 95.0% |
| Lowest and highest stock | 92.0% to 96.7% | 92.7% to 97.3% | 92.0% to 96.7% | 92.7% to 96.7% | 92.7% to 96.7% |
| Average width of the range | 7.8% of the price | 8.1% | 8.0% | 10.7% | 7.9% |
| Error compared with the naive guess | 1.00 | 1.06 | 1.03 | 1.43 | 1.04 |
| Stocks where it beat the naive guess | | 0 of 12 | 0 of 12 | 0 of 12 | 1 of 12 |
| Direction called right | no call | 48.6% | 48.2% | 51.1% | 48.1% |

**So the range can be used and the predicted price cannot:** the range held about as often as it says, but no model forecasts the next close better
than today's close, and calling up or down is a coin toss. The 150 days are one market period. Ranges hold less often when price moves suddenly grow.
The prices came from Yahoo Finance, adjusted for splits and dividends, and are not kept here.

**Sample backtest.** Linear Regression on Tech Growth ended at +11.51%, against +11.15% for buy and hold. It made one trade and stayed
invested, so it only copied buy and hold.

## How the evaluation works

- **Order.** Rows are split by date, never shuffled. Scaling and fitting use training rows only. A forecast for a day uses data up to the day before.
- **Walk-forward.** Each fold trains on all earlier rows and is tested on the next block. Later rows do not exist for it. If the file is too short,
  the app uses fewer folds and says why.
- **Range.** The width is the 95th-percentile size of the errors on the test days (split conformal). It needs at least 19 test days; below that the app shows a
  "rough range" and does not call it 95%.
- **Backtest.** A forecast made from today's close trades at that close and earns the next day's return, the day it predicts. BUY at +0.5% or more, SELL at -0.5% or
  less. All in or all out, no short selling. Costs are taken from every trade; buy and hold pays them once.

## Limits

- Filling a trade at the same closing price the forecast uses is optimistic. There is no bid-ask spread, partial fill or market impact.
- The test window is about 60 days. That is too short to prove skill, and no significance test is run.
- Model settings are fixed or chosen by the user, not tuned.
- The forecast models are fitted on the training rows and not fitted again on the newest ones.
- Live calls to Twelve Data and Gemini are not part of the tests, which use fixed replies and a local server.
- The files in `06_Sample_Outputs/benchmarks/` and the demo video are older than the current version. The screenshots in `05_GUI_Screenshots` are current.

## Code

| Path | What is in it |
| :--- | :--- |
| `01_Source_Code/scilab_gui_app/model_engine.sce` | Loads the calculations: `engine_data`, `engine_models`, `engine_comparison`, `engine_backtest`, `engine_text` and `engine_export`. No window code |
| `.../market_data_adapter.sce` | Twelve Data; `market_data_settings` (settings, key, cache) and `market_data_parser` (checks an answer) |
| `.../explanation_engine.sce` | The optional Gemini call; `explanation_snapshot` (the figures it may use) and `explanation_offline` (the text without AI) |
| `.../gui_app.sce` | The window; `gui_display` (charts and panels) and `gui_actions` (buttons, lists and sliders) |
| `.../sample_data/`, `06_Sample_Outputs/` | Bundled data and example results |
| `02_Documentation/`, `03_Demo_Video/`, `04_Problem_Statement/`, `05_GUI_Screenshots/` | Report, video, problem statement and screenshots |
| `reports/` | [Old project reports](reports/history/README.md), kept as a record |

## Tests

From `01_Source_Code/scilab_gui_app`, for example:

```
scilab-cli -nb -quit -f test_model_engine.sce
```

| Suite | Covers |
| :--- | :--- |
| `test_model_engine.sce` | Data checks, models, metrics, ranges, backtest, export |
| `test_damaged_files.sce` | 400 price files damaged at random: cleaned or refused with a reason, never a crash or an empty forecast |
| `test_market_data_adapter.sce` | Twelve Data replies, cache, keys, error messages |
| `test_forecasting_phase2.sce` | Ridge and the five-model comparison (needs a display) |
| `test_explanation_engine.sce` | Explanation text and the Gemini request (needs a display) |
| `test_gui_workflow.sce` | The window and its buttons (needs a display) |
| `test_statistical_integrity_phase5.sce` | Formulas against hand calculations, no use of later data |
| `tools/test_benchmark_nocache.sce`, `tools/verify_e2e_release.sce` | Benchmark and the whole flow |

GitHub Actions runs all of them on Linux and the ones that need no display on Windows, and checks links and secrets with `tools/verify_static_hygiene.py`. On Windows use `WScilex-cli.exe`, or `WScilex.exe` for the three
that need a display.

## Licence

MIT, see [LICENSE](LICENSE). Contributions: run the suites above before you open a pull request.
