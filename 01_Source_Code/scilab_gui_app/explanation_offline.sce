// ============================================================================
// explanation_offline.sce -- the explanation written without any AI service
// Loaded by explanation_engine.sce; not meant to be run alone.
// ============================================================================

// ---------------------------------------------------------------------------
// 4. Mode A: Deterministic Offline Explanation Engine (Required)
// ---------------------------------------------------------------------------

function lines = ee_generate_offline_explanation(snap)
    // Writes the briefing from the numbers in the snapshot alone: the same snapshot always gives the same text.

    lines = [ ..
        "================================================================================"; ..
        "  FORECAST EXPLANATION"; ..
        "  Mode: offline rules (no AI, no network)"; ..
        "================================================================================"; ..
        ""];

    if ~snap.has_data then
        lines = [lines; ..
            "STATUS: NO DATASET LOADED"; ..
            "  Please select a bundled dataset or fetch market data to initiate analysis."; ..
            "================================================================================"];
        return;
    end

    if ~snap.has_analysis then
        lines = [lines; ..
            "STATUS: DATA LOADED, NO MODEL ANALYSIS EXECUTED"; ..
            "  Asset: " + snap.symbol + " (" + snap.exchange + ", " + snap.currency + ")"; ..
            "  Observations: " + string(snap.total_bars) + " bars spanning [" + snap.date_first + " to " + snap.date_last + "]"; ..
            "  Last Close:   " + ee_fmt_num(snap.last_close, 2) + " " + snap.currency; ..
            ""; ..
            "  Action Required: Click [Run Analysis] to fit the selected model and evaluate"; ..
            "  out-of-sample forecast accuracy."; ..
            "================================================================================"];
        return;
    end

    // -----------------------------------------------------------------------
    // SECTION 1: Executive Forecast Summary
    // -----------------------------------------------------------------------
    sig_detail = " (Thresholds: BUY >= +" + ee_fmt_num(snap.buy_threshold, 2) + "%, SELL <= " + ee_fmt_num(snap.sell_threshold, 2) + "%)";
    if snap.active_signal == "NO SIGNAL" then
        sig_detail = " (suppressed: model did not beat the naive guess in both the test and walk-forward validation, or that is unavailable)";
    end
    lines = [lines; ..
        "--- 1. EXECUTIVE FORECAST SUMMARY ---"; ..
        "  Target Asset:     " + snap.symbol + " (" + snap.exchange + " | " + snap.currency + ")"; ..
        "  Forecast Horizon: " + snap.forecast_horizon; ..
        "  Current Price:    " + ee_fmt_num(snap.last_close, 2) + " " + snap.currency + " (Close on " + snap.date_last + ")"; ..
        "  Active Model:     " + snap.active_model_name; ..
        "  Point Forecast:   " + ee_fmt_num(snap.active_next_price, 2) + " " + snap.currency + " (" + ee_fmt_pct(snap.active_pct_change, 2) + " predicted change)"; ..
        "  Trading Signal:   " + snap.active_signal + sig_detail];

    // Below 19 test days the range cannot be calibrated, so it is never called 95%.
    is_rough_band = ~snap.interval_calibrated;
    if is_rough_band then
        band_lbl = "  Rough Range:      "; band_noun = "rough range";
    else
        band_lbl = "  95% Forecast Band:"; band_noun = "95% interval";
    end
    if snap.has_valid_ci then
        lines = [lines; ..
            band_lbl + "[" + ee_fmt_num(snap.active_ci_lo, 2) + " - " + ee_fmt_num(snap.active_ci_hi, 2) + "] " + snap.currency + ..
            " (Bandwidth: " + ee_fmt_num(snap.active_ci_width, 2) + " " + snap.currency + " / " + ee_fmt_pct(snap.active_ci_width_pct, 1) + ")"];
    else
        lines = [lines; ..
            "  95% Forecast Band: UNAVAILABLE or DEGENERATE (sample size or variance constraint)"];
    end

    // Core interpretation of point forecast
    if abs(snap.active_pct_change) < 0.1 then
        lines = [lines; ..
            "  Interpretation:   Model projects near-zero price movement. In accordance with"; ..
            "                    the efficient market hypothesis, expected return is indistinguishable"; ..
            "                    from random daily noise."];
    elseif snap.active_pct_change > 0 then
        lines = [lines; ..
            "  Interpretation:   Model identifies positive forward momentum of " + ee_fmt_pct(snap.active_pct_change, 2) + "."; ..
            "                    Confidence is bounded by the " + band_noun + " width."];
    else
        lines = [lines; ..
            "  Interpretation:   Model projects downward price adjustment of " + ee_fmt_pct(snap.active_pct_change, 2) + "."];
        if snap.active_signal == "NO SIGNAL" then
            lines = [lines; ..
                "                    Signal is suppressed because the model was not shown to beat the naive baseline."];
        else
            lines = [lines; ..
                "                    Confidence is bounded by the " + band_noun + " width."];
        end
    end
    lines = [lines; ""];

    // -----------------------------------------------------------------------
    // SECTION 2: Multi-Model Comparison & Disagreement Analysis
    // -----------------------------------------------------------------------
    lines = [lines; ..
        "--- 2. MULTI-MODEL FORECAST COMPARISON & DISAGREEMENT ---"];
    if snap.has_comparison then
        lines = [lines; ..
            "  Consensus Outlook:" + snap.directional_consensus; ..
            "  Spread Across Models: " + ee_fmt_num(snap.spread_abs, 2) + " " + snap.currency + " (" + ee_fmt_num(snap.spread_pct, 2) + "% of mean forecast)"; ..
            "  Forecast Range:   [" + ee_fmt_num(snap.min_forecast, 2) + " - " + ee_fmt_num(snap.max_forecast, 2) + "] " + snap.currency; ..
            "  Model Standard Dev: " + ee_fmt_num(snap.std_forecast, 3) + " " + snap.currency; ..
            ""; ..
            "  Model Breakdown (Ordered by Mean Benchmark Rank):"; ..
            "  " + part("Model", 1:16) + part("Forecast", 1:12) + part("Change", 1:10) + part("Signal", 1:8) + part("Test RMSE", 1:12) + part("Theil U2", 1:10)];

        for a = 1:size(snap.model_order, "*")
            idx = snap.model_order(a);
            lbl = snap.model_labels(idx);
            fc = ee_fmt_num(snap.cmp_forecasts(idx), 2);
            if snap.last_close > 0 then
                chg = ee_fmt_pct((snap.cmp_forecasts(idx) - snap.last_close) / snap.last_close * 100.0, 2);
            else
                chg = "n/a";
            end
            sig = snap.cmp_signals(idx);
            rm = ee_fmt_num(snap.cmp_rmses(idx), 3);
            u2 = ee_fmt_num(snap.cmp_u2s(idx), 3);
            lines = [lines; "  " + part(lbl, 1:16) + part(fc, 1:12) + part(chg, 1:10) + part(sig, 1:8) + part(rm, 1:12) + part(u2, 1:10)];
        end

        lines = [lines; ""];
        if snap.spread_pct > 2.0 then
            lines = [lines; ..
                "  Disagreement Warning: Model spread exceeds 2.0%. Structural divergence"; ..
                "  indicates that linear autoregression, exponential smoothing, and regression"; ..
                "  differ on current market regime. Rely on walk-forward rankings rather than"; ..
                "  any single model."];
        else
            lines = [lines; ..
                "  Disagreement Note: Models exhibit tight convergence (< 2.0% spread)."; ..
                "  Forecast estimates reflect high structural consensus."];
        end
    else
        lines = [lines; ..
            "  Multi-model comparison not executed yet."; ..
            "  Tip: Click [Compare Models] to compute simultaneous forecasts, disagreement"; ..
            "  spreads, and ranking across Naive, LR, AR, ES, and Ridge."];
    end
    lines = [lines; ""];

    // -----------------------------------------------------------------------
    // SECTION 3: Empirical Validation & Theil U Interpretation
    // -----------------------------------------------------------------------
    lines = [lines; ..
        "--- 3. EMPIRICAL VALIDATION & BENCHMARK EVALUATION ---"; ..
        "  Evaluation Protocol: Chronological split (" + string(snap.train_rows) + " train / " + string(snap.test_rows) + " test observations, strictly un-shuffled)"; ..
        "  Active Model Test RMSE: " + ee_fmt_num(snap.test_rmse, 3) + " " + snap.currency; ..
        "  Active Model Test MAE:  " + ee_fmt_num(snap.test_mae, 3) + " " + snap.currency; ..
        "  Directional Accuracy:   " + ee_fmt_num(snap.dir_acc, 1) + "%"; ..
        "  Theil U1 (Inequality):  " + ee_fmt_num(snap.theil_u, 4) + " (0 = perfect, 1 = maximum inequality)"];

    if ~isnan(snap.theil_u2_vs_naive) then
        lines = [lines; ..
            "  Theil U2 (vs Naive):    " + ee_fmt_num(snap.theil_u2_vs_naive, 4)];
        if snap.theil_u2_vs_naive < 0.98 then
            imprv = (1.0 - snap.theil_u2_vs_naive) * 100.0;
            lines = [lines; ..
                "  Theil U2 Meaning:    On these test days the active model had " + ee_fmt_num(imprv, 1) + "% lower RMSE than"; ..
                "                       guessing yesterday''s closing price. This can happen by chance: some model"; ..
                "                       did as well on 26% of 800 random 120-day price series."];
            if isnan(snap.wf_vs_naive) then
                lines = [lines; "                       Click Compare Models to check it on more periods."];
            elseif snap.wf_vs_naive < 1 then
                lines = [lines; "                       It also had the lower error in walk-forward validation. It may still be chance."];
            else
                lines = [lines; "                       Walk-forward validation did not confirm it, so treat it as chance."];
            end
        elseif snap.theil_u2_vs_naive > 1.02 then
            worse = (snap.theil_u2_vs_naive - 1.0) * 100.0;
            lines = [lines; ..
                "  Theil U2 Meaning:    U2 > 1.0 indicates underperformance. The active model has " + ee_fmt_num(worse, 1) + "%"; ..
                "                       higher out-of-sample error than simply guessing yesterday closing price."; ..
                "                       On this asset, the market behaves as a persistent random walk."];
        else
            lines = [lines; ..
                "  Theil U2 Meaning:    U2 ~ 1.0 indicates parity with random walk. The active model"; ..
                "                       neither beats nor substantially underperforms naive persistence."];
        end
    end

    if snap.has_comparison & snap.naive_beats_all then
        lines = [lines; ..
            "  CRITICAL BENCHMARK FINDING: Naive persistence (last closing price) ranked #1"; ..
            "  among all models on the validation window. This is common in efficient or"; ..
            "  highly liquid equities. Do NOT place high confidence in statistical extrapolations."];
    end
    lines = [lines; ""];

    // -----------------------------------------------------------------------
    // SECTION 4: Prediction Intervals & Uncertainty Calibration
    // -----------------------------------------------------------------------
    lines = [lines; ..
        "--- 4. UNCERTAINTY & RISK ASSESSMENT ---"];
    if snap.has_valid_ci then
        lo_pct = "n/a"; hi_pct = "n/a";
        if snap.last_close > 0 then
            lo_pct = ee_fmt_pct((snap.active_ci_lo - snap.last_close) / snap.last_close * 100.0, 2);
            hi_pct = ee_fmt_pct((snap.active_ci_hi - snap.last_close) / snap.last_close * 100.0, 2);
        end
        if is_rough_band then
            cov_line = "  Interval Coverage:  Not calibrated: fewer than 19 test days.";
            cal_lines = [
                "  Calibration Context:This is NOT a true prediction interval. It is the wider of the"; ..
                "                      training-error width and the largest miss on the test days."; ..
                "                      Use a longer history for a calibrated range."];
        else
            cov_line = "  Interval Coverage:  95% target; measured: " + snap.interval_check + ".";
            cal_lines = [
                "  Calibration Context:The width comes from this model''s own past errors on test days it"; ..
                "                      was not fitted on. It can hold less often than 95% when later price"; ..
                "                      moves are larger, so judge it by the measured count above."];
        end
        lines = [lines; ..
            cov_line; ..
            "  Lower Bound:        " + ee_fmt_num(snap.active_ci_lo, 2) + " " + snap.currency + " (" + lo_pct + ")"; ..
            "  Upper Bound:        " + ee_fmt_num(snap.active_ci_hi, 2) + " " + snap.currency + " (" + hi_pct + ")"; ..
            "  Total Uncertainty:  " + ee_fmt_num(snap.active_ci_width, 2) + " " + snap.currency + " (" + ee_fmt_num(snap.active_ci_width_pct, 1) + "% of current price)"; ..
            ""; ..
            cal_lines];
    else
        lines = [lines; ..
            "  Interval Status:    Valid prediction interval cannot be calibrated."; ..
            "  Reason:             Insufficient degrees of freedom, constant price series, or singular matrix."];
    end
    lines = [lines; ""];

    // -----------------------------------------------------------------------
    // SECTION 5: Data Quality, Provenance & Freshness
    // -----------------------------------------------------------------------
    lines = [lines; ..
        "--- 5. DATA QUALITY & PROVENANCE ASSESSMENT ---"; ..
        "  Data Source:        " + snap.provider; ..
        "  Data Freshness:     " + snap.freshness; ..
        "  Retrieval Time:     " + snap.retrieval_time; ..
        "  Total Usable Bars:  " + string(snap.total_bars) + " trading days"];

    if snap.total_bars < 30 then
        lines = [lines; ..
            "  WARNING: CRITICAL SAMPLE SIZE DEFICIT (" + string(snap.total_bars) + " < 30 bars). Statistical models"; ..
            "           suffer from severe small-sample variance. Validation metrics are unstable."];
    elseif snap.total_bars < 60 then
        lines = [lines; ..
            "  NOTE: LIMITED SAMPLE SIZE (" + string(snap.total_bars) + " bars). Walk-forward fold count is restricted."];
    else
        lines = [lines; ..
            "  Sample Adequacy:    Adequate statistical history (" + string(snap.total_bars) + " >= 60 bars)."];
    end

    if snap.anomalies_detected > 0 then
        lines = [lines; ..
            "  Anomaly Summary:    " + string(snap.anomalies_detected) + " data irregularities flagged:"; ..
            "                      " + string(snap.price_jumps) + " return jump(s) >50%, " + string(snap.zero_volume_bars) + ..
            " zero-volume bar(s), " + string(snap.date_gaps) + " trading calendar gap(s)."];
    else
        lines = [lines; ..
            "  Anomaly Summary:    Clean data feed (0 return jumps >50%, 0 zero-volume bars, 0 date gaps)."];
    end
    lines = [lines; ""];

    // -----------------------------------------------------------------------
    // SECTION 6: Methodological Limitations & Regulatory Disclaimers
    // -----------------------------------------------------------------------
    lines = [lines; ..
        "--- 6. METHODOLOGICAL WARNINGS & LIMITATIONS ---"; ..
        "  1. NO GUARANTEED RETURNS: Past statistical outperformance or backtest profit does"; ..
        "     NOT imply or guarantee future profitability. Market regimes change abruptly."; ..
        "  2. STATIONARITY ASSUMPTION: Models assume local stability of statistical moments."; ..
        "     Earnings announcements, macro interest rate shocks, and geopolitical events"; ..
        "     violate linear stationarity."; ..
        "  3. COSTS: A backtest uses the fee and slippage you set, and fills at the closing"; ..
        "     price. Real fills are often worse, above all in thinly traded stocks."; ..
        "  4. EXOGENOUS INFORMATION: These statistical models do NOT incorporate corporate"; ..
        "     fundamentals, news sentiment, order book depth, or regulatory filings."];
    lines = [lines; ""];

    // -----------------------------------------------------------------------
    // SECTION 7: Suggested Analytical Follow-Up Actions
    // -----------------------------------------------------------------------
    lines = [lines; ..
        "--- 7. SUGGESTED ANALYTICAL ACTIONS ---"; ..
        "  - If the model does not beat the naive guess in the test and in walk-forward: NO SIGNAL. Compare models against"; ..
        "    the naive baseline across walk-forward folds before relying on point forecasts."; ..
        "  - If Disagreement Spread > 2%: Run 5-fold Walk-Forward Validation to observe which"; ..
        "    model exhibited the lowest variance across changing market regimes."; ..
        "  - Sensitivity Test: Adjust the Train/Test slider to 70% or 85% to test whether"; ..
        "    model rankings are robust to sample window boundaries."];

    lines = [lines; ..
        "================================================================================"];
endfunction
