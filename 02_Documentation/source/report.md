---
title: "StockVision V3 - Project Report"
subtitle: "Technical Report (V3) | Native Scilab 2026.1.0 Desktop Application"
---

# 1. Purpose and scope

StockVision V3 is an interactive native Scilab desktop application for quantitative stock analysis, five-model forecasting, rigorous comparison, walk-forward validation, and lagged backtesting. Controls, embedded charts, data-quality anomaly flags, leverage-adjusted approximate 95% prediction intervals, dynamic quantitative interpretation, and an optional Mode A (offline) / Mode B (Google Gemini) briefing assistant all live inside a single integrated window.

All offline benchmarks in this report come from executable runs of `generate_sample_outputs.sce` on bundled synthetic data. StockVision is an educational and research tool — **not financial advice**.

![Final integrated dashboard.](05_GUI_Screenshots/09_Final_Dashboard.png){width=100%}

# 2. System overview

- **Core engine (`model_engine.sce`):** Pure headless Scilab with zero GUI dependencies — CSV/OHLCV loading, Gregorian date arithmetic, anomaly detection, 5-model fitting/prediction, approximate 95% prediction intervals (Student's *t* with leverage for LR/AR/Ridge; approximate `+/-1.96 s_e` residual bands for ES/Naive), ranking, expanding-window walk-forward CV, lagged backtesting, RFC 4180 CSV export, and analytical interpretation.
- **Market data adapter (`market_data_adapter.sce`):** Optional Twelve Data live OHLCV acquisition (`Authorization: apikey` header only, strict HTTPS `api.twelvedata.com` allowlist, redirect blocking, origin-bound fail-closed cache, strict `meta.symbol`/`meta.exchange` checks, comprehensive API-key masking) plus explicit synthetic mock fixtures labelled `StockVision Mock (synthetic)`.
- **Explanation engine (`explanation_engine.sce`):** Mode A deterministic offline quantitative briefing and optional Mode B Google Gemini explanation (`x-goog-api-key` header only, strict HTTPS `generativelanguage.googleapis.com` allowlist, default model `gemini-3.5-flash-lite`, single-pass reply & error key masking, automatic offline fallback on error).
- **Desktop GUI (`gui_app.sce`):** Single Scilab figure with embedded `newaxes` charts, header key strips above both the price and equity plots (no in-plot legend hiding curves or trade markers), monospaced panels showing all 5 model columns cleanly at `1460x860`, and reactive state invalidation on parameter/model changes.

# 3. Models implemented

| Model | Method | Inputs | Interval Type |
|---|---|---|---|
| Linear Regression | OLS (`\`) on standardized features (training stats only) | 12 engineered price/return/MA/vol/lag features | Approximate 95% Student's *t* PI (with leverage) |
| Ridge Regression (L2) | Tikhonov-regularized least squares (`lambda = 1.0`) | 13 technical, range, return & volume features | Approximate 95% Student's *t* PI (`df_eff = n - tr(2H - H^2)` & sandwich leverage) |
| AR(p) | Linear autoregression (default `p = 10`, training min/max scaling) | Last *p* closing prices | Approximate 95% Student's *t* PI (with leverage) |
| Holt Exponential Smoothing | Level + trend recursion (fixed `alpha = 0.3, beta = 0.1`) | Closing prices | Approximate residual band (`+/-1.96 s_e`, NOT a true PI) |
| Naive Baseline | Tomorrow = today's close | Closing price | Random-walk residual band (`+/-1.96 s_e`, NOT a true PI) |

# 4. Evaluation protocol & leakage controls

All 5 models share the exact same chronological split (`1..split_cal` train, `split_cal+1..n` test), target, and evaluation dates. Walk-forward validation uses expanding windows truncated at each fold boundary (5 folds default on 300 rows). Backtests execute at `T+1` close with configurable transaction cost (`0.10%`) and slippage (`0.05%`) against buy-and-hold over the identical period.

Mutating prices after day *k* by `1.7x` leaves every prediction on days `<= k` unchanged (difference `0`). Training scalers, coefficients, and walk-forward folds never read future bars.

# 5. Benchmark results on bundled synthetic data

Settings: 80/20 split, AR lookback 10, ES `0.3 / 0.1`, Ridge `lambda = 1.0`, 5 folds. Lower RMSE is better.

| Dataset (synthetic) | Metric | Naive | LR | AR | ES | Ridge |
|---|---|---:|---:|---:|---:|---:|
| Tech Growth Stock | Test RMSE | 2.5810 | 2.7308 | 2.6780 | 3.1123 | 2.7098 |
| | Walk-forward mean RMSE | 2.4551 | 2.5608 | 2.5355 | 3.2314 | 2.5767 |
| Blue Chip Stock | Test RMSE | 1.6822 | 1.7692 | 1.7775 | 2.7713 | 1.8559 |
| | Walk-forward mean RMSE | 1.8542 | 2.0941 | 2.1382 | 2.6448 | 2.1566 |
| Volatile Stock | Test RMSE | 5.6014 | 6.7955 | 6.5915 | 8.3150 | 7.2723 |
| | Walk-forward mean RMSE | 3.7203 | 4.0955 | 3.9121 | 5.1572 | 4.1548 |

On all three bundled synthetic datasets, the Naive baseline achieves the lowest test RMSE and lowest walk-forward RMSE and MAE. StockVision reports this transparently rather than masking negative results.

# 6. Verification & security summary

- **Clean-room unit test suites (Scilab `2026.1.0`, zero keys, `STOCKVISION_NO_CACHE=1`):** Verified across model engine (`test_model_engine.sce`), market data adapter (`test_market_data_adapter.sce`), Phase 2 forecasting (`test_forecasting_phase2.sce`), explanation engine (`test_explanation_engine.sce`), GUI workflow (`test_gui_workflow.sce`), and Phase 5 statistical integrity (`test_statistical_integrity_phase5.sce`), plus benchmark, end-to-end release check, diagnostic harnesses (`repro_engine.sce`, `repro_gui.sce`), and Python static hygiene (`verify_static_hygiene.py`). See `README.md` Section 15 and `reports/audit/STOCKVISION_FINAL_PROJECT_CLOSURE.md` for exact per-suite counts from the latest run.
- **GitHub Actions CI:** Linux Scilab `2026.1.0` CI enforces exit code `0` **and** explicit suite success markers (`SUCCESS_LINE`) across headless CLI and Xvfb GUI suites.
- **Security controls:** Header-only authentication (`Authorization: apikey`, `x-goog-api-key`), strict HTTPS host allowlists, redirect rejection (`follow=%f`), loopback disabled by default, fail-closed origin-bound cache, RFC 4180 CSV quoting, and single-pass secret masking across errors and AI replies.
- **Independent statistical parity:** External numpy/scipy re-implementation matches all 5 models across 3 datasets (maximum relative difference `7.7e-11`); Gaussian random-walk coverage simulations (`9,220` runs) yield `93.7%`–`95.4%` empirical coverage.

# 7. Known limitations

- **Live provider checks:** Live authenticated calls to Twelve Data and Google Gemini (`gemini-3.5-flash-lite` on `generateContent`) are opt-in via `tools/verify_live_providers_manual.sce` and require owner-supplied disposable keys. Offline tests use mocked transports and `127.0.0.1` loopback HTTP probes.
- **Prediction intervals:** Labeled *approximate* 95% intervals because real market returns exhibit fat tails, volatility clustering, and non-fixed predictors; ES and Naive bands ignore parameter uncertainty and are explicitly marked NOT true prediction intervals.
- **Backtesting & sample size:** Short ~60-day test windows, long/cash only, no spreads/market impact; no formal statistical significance test is run for directional accuracy.
- **Standalone runtime:** StockVision is distributed as a reproducible source archive requiring Scilab `2026.1.0` (no bundled installer).

# 8. License

MIT License — Copyright (c) 2026 Subodh Shivmurti Bansode.
