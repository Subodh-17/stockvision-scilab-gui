# Changelog

All notable changes to StockVision (`Subodh-17/stockvision-scilab-gui`) are documented in this file.

## [3.2.3] - 2027-01-02

### Added
- **Check on real prices:** on 12 real stocks the 95% ranges held 94.8% to 95.5% of the time on average. No model beat the naive guess there either (`tools/measure_real_prices.sce`).
- `test_damaged_files.sce`: 400 randomly damaged price files. All were cleaned or refused with a reason.

### Changed
- The four largest program files are split into 12 smaller ones that they load themselves. Keep all files of `scilab_gui_app` in one folder, as they are in the download.
- Four rare problems that were passed over in silence now print a message in the Scilab console, such as a helper file that could not be loaded.
- The PDF copies of the README and the project report are up to date. They dated from 25 December, and two of their links pointed to folders that only existed on the author's computer.

Forecasts, signals, backtest results and the CSV format are the same as in 3.2.2.

## [3.2.2] - 2026-12-30

### Changed
- The two charts no longer have a title line that touched the colour key above it. The panel heading says the same.
- Chart dates are written in full (2025-02-21, not 25-02-21).
- The backtest summary says "buy and hold" and "Max drawdown" instead of "B&H" and "Max DD".

### Fixed
- The results and information texts wrap to the current window width. In a window made smaller, the ends of long rows were cut off.
- `tools/capture_window.ps1` saves only the app's own window. When that came back blank, it copied that part of the screen, with whatever was open there.

## [3.2.1] - 2026-12-30

### Fixed
- **Same result on every computer:** when one price column was an exact combination of others, as in the bundled AAPL mock, Linear Regression and its walk-forward test depended on the processor's rounding (direction 53.8% on one computer, 46.2% on another). Results for the three sample stocks are unchanged.

### Changed
- The published sample files are regenerated, and a Windows test job checks that they stay current.

## [3.2.0] - 2026-12-29

### Changed
- **Three views:** the results are split into Forecast, Compare Models and Backtest. Before, nine panels shared one screen. Each button opens its view, and the tabs above the charts switch between them without calculating anything again.
- **Larger text:** tables use 13-point text instead of 9.5, and long rows wrap.
- **Ranking:** when the naive baseline has the lowest error, the comparison and the status line say so first. The ranking itself is unchanged.
- The selected view and information tab are navy with white text, and the explanation source has a label.
- The PDF export still holds all three charts, and their titles now name the line colours.

Forecasts, signals, backtest results and the CSV format are the same as in 3.1.5.

## [3.1.5] - 2026-12-29

### Fixed
- **Live prices:** the app says when it cannot tell whether the last price is a closing price: an exchange whose hours it does not know, a weekend session, or a saved reply without a usable time. Before, such a price was used without a word.
- **Live prices:** a row whose time carries a UTC offset is refused. Its date can be a different day at the exchange.
- Data warnings after loading are shown in amber, not in the normal text colour.

Known hours: NSE and BSE (15:30 in India); NASDAQ, NYSE, NYSE ARCA, CBOE and OTC (16:00 in New York, with summer time). There is no holiday or half-day calendar: after an early close, the day is left out until the normal closing time. An evening session on a weekday, such as Diwali trading, is not recognised.

## [3.1.4] - 2026-12-28

### Fixed
- **Live prices:** a day that is still being traded is left out, with a message. Before, its latest price was used as if it were the closing price. This covers New York and Indian exchanges. On a half-day session, the day is left out until the normal closing time.
- **Your own CSV:** the screen and the exports show only the file name. Before, they showed the full path, which can contain your Windows user name.
- **Your own CSV:** a doubled quote inside a quoted field is read as one quote character.
- Loading live prices keeps any data warnings on screen.
- An invalid BUY or SELL threshold shows a warning when the default thresholds are used instead.
- A forecast that is not a number gives NO SIGNAL.
- **Backtest:** with no losing trade there is no profit factor, so it shows "n/a". Before, it showed 999.9.

### Changed
- The walk-forward check behind the signal runs only the selected model and the naive guess. On 45 generated price series the same checks took 1.8 seconds instead of 7.8, with the same results.

## [3.1.3] - 2026-12-28

### Changed
- **Signal:** BUY and SELL now also need walk-forward validation to confirm that the model beats the naive guess. Before, one lucky test window was enough. On 1,200 random price series, where no model can have skill, the share where some model showed a BUY or SELL fell from 16% to 1.4%. On 400 series with a real pattern, it fell from 71% to 62%. Data too short for walk-forward gives NO SIGNAL.
- Compare Models and Walk-Forward update the signal, so it always matches the folds on screen.

### Fixed
- `default_outputsize` in the market data settings is used (1 to 5000 bars). It was read and then ignored.
- Section headings in the explanation are no longer greyed out like divider lines.

### Removed
- Two settings that did nothing: `supported_exchanges` and `fallback_to_offline`.

## [3.1.2] - 2026-12-27

### Fixed
- The explanation no longer calls a low test error "genuine predictive skill". It says the result can be chance, and whether walk-forward validation confirmed it. In our check, some model did as well on 26% of 800 random price series. The BUY and SELL rule is unchanged.
- **Your own CSV:** the message about dropped rows stays on screen after loading, and Data Quality counts dropped rows and bad dates.
- **Your own CSV:** numbers in quotes with separators, such as `"1,23,456.50"`, are read. Before, those rows were dropped.
- Changing the BUY or SELL threshold updates the explanation too. Before, an exported report could show two different signals.
- Choosing Gemini without a key says that Gemini is not set up.

## [3.1.1] - 2026-12-27

Replaces 3.1.0 for anyone who loads their own CSV. If you picked your CSV again after another dataset, run that analysis again: it may have used the other dataset's prices.

### Fixed
- **Your own CSV:** choosing it again after another dataset now loads your file. Before, the other dataset stayed in use under your file's name, and an analysis or export showed the wrong prices.
- **Your own CSV:** the screen, the exports and the Gemini prompt now say "Your CSV" with an unknown exchange and currency. Before, they called your file a synthetic benchmark in USD. The file name is not sent to Gemini.
- Clicking Fetch Live without a key while your own CSV is loaded shows the setup steps instead of an error.

## [3.1.0] - 2026-12-26

Replaces 3.0.0, whose backtest results are wrong. Run your backtests again with this version.

### Fixed
- **Backtest:** each trade now covers the day it forecasts. Before, it started one day later, when the forecast had already expired, so even a perfect forecast could lose money. A new test checks that a perfect forecast earns exactly every rising day. Trades fill at the closing price the forecast was made from, which is optimistic.
- **Signal:** a model whose test error is not below the naive forecast now shows "NO SIGNAL" instead of BUY or SELL. The same applies when that comparison cannot be calculated, or when prices never moved and the naive forecast had no error to beat.
- The "AI Insights" tab is now "Explanation": its text comes from fixed rules unless the user turns on Google Gemini.
- Ten phase reports moved from the root to `reports/history/`, with a note that nobody outside the project checked them.
- SELL is red and HOLD is amber in the results panel. Both were drawn in BUY green, because the colour rule matched the BUY threshold printed on the same line.
- The panel no longer shows a green "VALIDATED" under a model that loses to the naive forecast. It now says that the walk-forward comparison has run.
- The 95% range is sized from the model's past forecast errors instead of its smaller training errors. In a 150-day replay of the three bundled series it held 90.7% to 98.0% of the time, up from 76.0% to 96.7%. It is wider as a result. All five models use the same rule.
- With fewer than 19 test days the app shows a "rough range" and does not call it 95%.
- The panel, briefing and CSV export show how often the range held on later test days. The briefing no longer promises that 95 of 100 closes fall inside it.
- `run_model` returns `interval_calibrated`, `interval_check_hits` and `interval_check_days`. ES and Naive exports now use the `Prediction_Interval_95_*` rows when calibrated.
- The panel shows Theil's U2, which compares the model with the naive forecast, in place of U1.
- The panel says which rows trained the forecast. The model is not refitted on the newest rows.
- "Explain Forecast" is no longer labelled "AI": it uses a fixed template unless the user turns the AI mode on.

## [3.0.0-rc1] - 2026-12-24 *(Release Candidate — Live Provider Gate Pending)*

### Merged on `main` (`a9ebc14`, PR `#5`)
- **Security Hardening**
  - Migrated Twelve Data authentication exclusively to the `Authorization: apikey` HTTP header (`market_data_adapter.sce`).
  - Added strict HTTPS host allowlists for Twelve Data (`https://api.twelvedata.com`) and Google Gemini (`https://generativelanguage.googleapis.com`, `/v1beta/models` or `/v1/models`), rejecting redirects (`follow=%f`), alternate ports, userinfo, traversal, and non-opt-in loopback URLs.
  - Added fail-closed origin-bound caching (`_cache_meta.source_origin` + `origin_<hash8>/` isolation), strict `meta.symbol` / `meta.exchange` validation, and non-JSON parser snippet suppression.
  - Hardened API-key masking across error paths and HTTP 200 Gemini replies using single-pass case-insensitive matching (`ee_mask_ci`, eliminating infinite-loop risk on keys matching mask substrings).
  - Updated `tools/verify_static_hygiene.py` to check git tracking/ignore state for local secret configs while still failing tracked or clean-room secret files.
- **Forecasting, Statistical Integrity & Exports**
  - Unified all 5 models (`Naive`, `Linear Regression`, `AR(p)`, `Holt Exponential Smoothing`, `Ridge Regression L2`) in the GUI comparison and report pipeline on a shared chronological window.
  - Fixed `format_analytical_interpretation` so a model with higher test RMSE than Naive is never described as outperforming it.
  - Unified approximate residual band labeling (`approx. band` / NOT a true prediction interval) across chart keys, offline briefings, AI grounding prompts, and CSV exports.
  - Excluded the Naive baseline from directional consensus vote and spread so 4/4 agreeing models report strong consensus.
  - Added RFC 4180 CSV quoting (`csv_text`) for dataset and model names containing commas or quotes.
  - Added Ridge effective degrees-of-freedom (`n - tr(2H - H^2)`) and sandwich-leverage regression tests (mutation-verified).
  - Switched default Gemini model from retired `gemini-1.5-flash` to `gemini-3.5-flash-lite` with explicit HTTP 404 model-not-found diagnostics.
  - Replaced misleading Twelve Data attribution on bundled mock fixtures with `StockVision Mock (synthetic)` and renamed `sample_prediction_mock_aapl.csv`.
  - Allowed US live market fetch (`AUTO`) to resolve both NASDAQ and NYSE listings while rejecting non-US exchanges.
- **GUI/UX & Tooling**
  - Widened comparison and walk-forward panels so all 5 model columns fit without horizontal scroll at `1460x860`.
  - Moved the equity curve legend into a header strip above the plot so curves and BUY/SELL markers are never obscured.
  - Deferred Cloud AI requests until the user clicks `Explain Forecast`; surfaced invalid strategy parameter errors on model switch.
  - Hardened `tools/capture_window.ps1` and `tools/capture_screens.sce` to match the full StockVision window title prefix and restore minimized windows.
  - Added opt-in owner-controlled live verification script (`tools/verify_live_providers_manual.sce`, gated by `STOCKVISION_ALLOW_LIVE_CHECK=1`).
- **CI**
  - `.github/workflows/ci.yml` runs Scilab `2026.1.0` headless CLI and Xvfb GUI suites on Linux, enforcing both exit code `0` and explicit `SUCCESS_LINE` markers.

### Final Review Polish (`fix/final-release-polish`, post-`a9ebc14`)
- Regenerated V3 PDF documentation (`02_Documentation/StockVision_README.pdf`, `02_Documentation/StockVision_Project_Report.pdf`, `04_Problem_Statement/StockVision_Problem_Statement.pdf`) from current V3 sources via headless Chrome, replacing obsolete V2 PDFs (`F-2`).
- Improved comparison bar-label vertical staggering when neighboring bars are close and shortened the Ridge interval line in `MODEL RESULTS` (`F-4`).
- Updated remaining `"exact"` 95% PI wording to `"approximate"` in `README.md` and `02_Documentation/source/` (`F-5`).
- Updated `CURRENT_STATUS.md` and added historical snapshot banner to `reports/audit/PUBLICATION_TEST_RESULTS.md` (`F-6`).
- Added regression tests for Cloud AI mode switch privacy (`0` HTTP calls), equity key strip presence, small-sample directional accuracy, `48–55%` wording, `ee_sanitize_reply` ordinary-prose preservation, and synthetic asset briefing labels (`F-7`–`F-10`).
- Closed obsolete PR `#4` (`docs/status-sync-2026-12-13`); preserved PR `#2` (`.gitignore` hygiene) open for owner review.

## [3.0.0-alpha] - 2026-12-21
- Merged PR `#3` (`86c5555`): initial Twelve Data `Authorization` header auth and Scilab `2026.1.0` GitHub Actions CI.
- Merged PR `#1` (`cba73ab`): clean-room vs. cached test count clarification and repository documentation updates.
