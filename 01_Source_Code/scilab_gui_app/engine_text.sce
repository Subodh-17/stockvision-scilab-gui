// ============================================================================
// engine_text.sce -- the texts shown in the window and written to files
// Loaded by model_engine.sce; not meant to be run alone.
// ============================================================================

// ---------------------------------------------------------------------------
// 7. Text reports (shared by GUI panels and exported files; ASCII only)
// ---------------------------------------------------------------------------
function s = fmt_num(v, nd)
    // Fixed-decimal number, or "n/a" for empty/NaN.
    s = sv_fmt_num(v, nd, %f);
endfunction


function s = fmt_pct(v, nd)
    s = sv_fmt_pct(v, nd);
endfunction


function s = fmt_signed_pct(v, nd)
    s = sv_fmt_signed_pct(v, nd);
endfunction


function cells = metric_cells(vals, nd, higher_better, suffix)
    // Right-aligned 9-char cells for one table row. The best value (ties
    // included) gets a trailing '*' when at least two values are comparable.
    k = size(vals, "*");
    cells = repmat("", 1, k);
    ok = ~isnan(vals);
    best = %nan;
    if or(ok) then
        if higher_better then best = max(vals(ok)); else best = min(vals(ok)); end
    end
    for j = 1:k
        if isnan(vals(j)) then
            c = "n/a";
        else
            c = msprintf("%." + string(nd) + "f", vals(j)) + suffix;
            if sum(ok) > 1 & abs(vals(j) - best) <= 1e-12 * max(1, abs(best)) then
                c = c + "*";
            end
        end
        cells(j) = msprintf("%9s", c);
    end
endfunction


function lines = format_data_quality(dq, label)
    // Compact data-quality block (dataset name goes in the report header).
    if dq.chronological then chrono = "YES"; else chrono = "NO (sorted on load)"; end
    anom_str = "0";
    if isfield(dq, "anomalies_detected") then
        anom_str = string(dq.anomalies_detected) + " (" + string(dq.price_jumps) + " jumps >50%, " + ..
                   string(dq.zero_volume_bars) + " zero-vol, " + string(dq.date_gaps) + " gaps)";
    end
    prov_str = "Synthetic (Offline)";
    fresh_str = "Offline Synthetic Benchmark";
    attr_str = "StockVision Synthetic Reference Benchmark";
    sym_str = "SYNTH (Simulation, UTC, USD)";
    time_str = "N/A (Prepackaged)";
    if isfield(dq, "provider") & dq.provider <> "" then prov_str = dq.provider; end
    if isfield(dq, "data_freshness") & dq.data_freshness <> "" then fresh_str = dq.data_freshness; end
    if isfield(dq, "attribution") & dq.attribution <> "" then attr_str = dq.attribution; end
    if isfield(dq, "symbol") & isfield(dq, "exchange") then
        sym_str = dq.symbol + " (" + dq.exchange + ", " + dq.timezone + ", " + dq.currency + ")";
    end
    if isfield(dq, "retrieval_time") & dq.retrieval_time <> "" then time_str = dq.retrieval_time; end
    if isfield(dq, "cache_access_time") & dq.cache_access_time <> "" & dq.cache_access_time <> "N/A" & dq.cache_access_time <> "N/A (Live Network Fetch)" & ..
       dq.cache_access_time <> "N/A (Mock Fixture)" then
        time_str = time_str + " (Loaded from cache: " + dq.cache_access_time + ")";
    end

    lines = [ ..
        "Data Provider:       " + prov_str; ..
        "Data Freshness:      " + fresh_str; ..
        "Attribution:         " + attr_str; ..
        "Symbol / Exchange:   " + sym_str; ..
        "Retrieval Time:      " + time_str; ..
        "Rows:                " + string(dq.rows); ..
        "Dropped on load:     " + string(dq.dropped) + " of " + string(dq.raw_rows) + " rows (" + string(dq.bad_dates) + " with a bad date)"; ..
        "Date range:          " + dq.date_first + " -> " + dq.date_last; ..
        "Missing values:      " + fmt_num(dq.missing_remaining, 0) + " (" + string(dq.missing_dropped) + " rows dropped on load)"; ..
        "Duplicate dates:     " + string(dq.duplicates) + " (rejected on load)"; ..
        "Chronological order: " + chrono; ..
        "Invalid OHLC rows:   " + string(dq.invalid_ohlc) + " (dropped on load)"; ..
        "Retained anomalies:  " + anom_str; ..
        "Training rows:       " + string(dq.train_rows) + "  (to " + dq.train_last + ")"; ..
        "Testing rows:        " + string(dq.test_rows) + "  (from " + dq.test_first + ")" ];
endfunction


function lines = format_model_results(r, naive_r, sig, validated)
    // Single-model panel: forecast, test metrics, baseline check, status.
    m = r.metrics;
    if validated then status = "WALK-FORWARD DONE (see comparison)"; else status = "READY"; end
    lines = [ ..
        "Model:            " + r.name; ..
        "Prediction:       " + fmt_num(r.next_price, 2) + "  (next close)"];
    rng = "[" + fmt_num(r.ci_lo, 2) + " - " + fmt_num(r.ci_hi, 2) + "]";
    if r.interval_calibrated then
        lines = [lines; "95% range:        " + rng + "  (from " + string(r.n_test) + " past errors)"];
    else
        lines = [lines; "Rough range:      " + rng + "  (NOT calibrated: " + string(r.n_test) + " test days, needs 19)"];
    end
    theil_str = "n/a";
    if isfield(m, "theil_u2") then theil_str = fmt_num(m.theil_u2, 4) + "  (vs naive; 1 = same, lower is better)"; end
    sig_note = "  (BUY >= " + fmt_num(sig.buy_thr, 2) + "%, SELL <= " + fmt_num(sig.sell_thr, 2) + "%)";
    if sig.action == "NO SIGNAL" then sig_note = "  (not shown to beat the naive guess in both the test and walk-forward)"; end
    lines = [lines; ..
        "Range check:      " + interval_check_text(r); ..
        "Current close:    " + fmt_num(sig.current_price, 2) + "  (" + fmt_signed_pct(sig.pct_change, 2) + " predicted)"; ..
        "Signal:           " + sig.action + sig_note; ..
        "Actual/Test RMSE: " + fmt_num(m.rmse, 4); ..
        "MAE:              " + fmt_num(m.mae, 4); ..
        "MAPE:             " + fmt_pct(m.mape, 3); ..
        "Theil''s U2:       " + theil_str; ..
        "R^2:              " + fmt_num(m.r2, 4); ..
        "Direction acc.:   " + fmt_pct(m.dir_acc, 1)];
    if r.model_type == "NAIVE" then
        lines = [lines; "Baseline:         this IS the naive forecast"];
    elseif naive_r.metrics.rmse > 1e-12 then
        skill = (1 - m.rmse / naive_r.metrics.rmse) * 100;
        if skill > 0 then verdict = "beats"; else verdict = "does NOT beat"; end
        lines = [lines; "Naive RMSE:       " + fmt_num(naive_r.metrics.rmse, 4) + "  -> " + verdict + " naive (" + fmt_signed_pct(skill, 1) + ")"];
    else
        lines = [lines; "Naive RMSE:       " + fmt_num(naive_r.metrics.rmse, 4) + "  -> zero baseline error (flat test prices)"];
    end
    lines = [lines; ..
        "Train samples:    " + string(r.n_train) + "  (first " + string(r.split_cal) + " of " + ..
            string(r.split_cal + r.n_test) + " rows; not refitted)"; ..
        "Test samples:     " + string(r.n_test); ..
        "Model status:     " + status];
    if isfield(r, "is_rank_deficient") & r.is_rank_deficient then
        rk_str = "deficient";
        if isfield(r.model, "design_rank") & isfield(r.model, "p") then
            rk_str = string(r.model.design_rank) + "/" + string(r.model.p + 1);
        end
        lines = [lines; "Rank/Interval:    DEGENERATE -- rank-deficient design (" + rk_str + "); 0-variance deterministic series"];
    elseif isfield(r, "is_degenerate_pi") & r.is_degenerate_pi then
        lines = [lines; "Rank/Interval:    DEGENERATE -- zero training residual variance"];
    end
    if isfield(r, "is_statistically_reliable") & ~r.is_statistically_reliable & isfield(r.model, "df") then
        lines = [lines; "Stat adequacy:    LOW df (df=" + string(r.model.df) + " < " + string(r.min_df_reliable) + ..
                        " recommended for reliable ranking)"];
    end
endfunction


function lines = format_comparison(cmp)
    // Metric table across models on one common test window.
    M = cmp.M; lab = cmp.labels;
    header_str = msprintf("%-17s", "Metric");
    divider = "-----------------";
    for i = 1:size(lab, 1)
        header_str = header_str + msprintf("%9s", lab(i));
        divider = divider + "---------";
    end
    lines = [ ..
        string(cmp.results(1).n_test) + " test rows, " + string(cmp.wf.n_used) + " WF folds; * = best in row"; ..
        header_str; ..
        divider];
    spec = list(list("RMSE", 1, 4, %f, ""), list("MAE", 2, 4, %f, ""), ..
                list("MAPE", 3, 3, %f, "%"), list("R^2", 4, 4, %t, ""), ..
                list("Direction acc.", 5, 1, %t, "%"), list("Walk-fwd RMSE", 6, 4, %f, ""), ..
                list("Walk-fwd MAE", 7, 4, %f, ""));
    for k = 1:size(spec)
        sp = spec(k);
        cells = metric_cells(M(:, sp(2))', sp(3), sp(4), sp(5));
        lines = [lines; msprintf("%-17s", sp(1)) + strcat(cells, "")];
    end
endfunction


function lines = format_ranking(cmp)
    // Ranking text; every statement is derived from cmp.M / cmp.rank.
    rk = cmp.rank; lab = cmp.labels; nm = size(cmp.M, 1);
    nmet = max(rk.n_metrics_used);
    lines = ["MODEL RANKING (mean rank over " + string(nmet) + " metrics; lower = better)"];
    row = ""; place = 0;
    for a = 1:size(rk.order, 1)
        i = rk.order(a);
        if i > 1 then
            place = place + 1;
            row = row + msprintf("%d. %s %s   ", place, lab(i), fmt_num(rk.mean_rank(i), 2));
        end
    end
    lines = [lines; row + "| Naive " + fmt_num(rk.mean_rank(1), 2)];
    b = rk.best_idx;
    w = rk.wins(b);
    n_w = sum(rk.ranks(b, :) == 1);
    if n_w == 0 then
        why = "best average rank (no outright win)";
    elseif n_w > 2 then
        why = "best on " + string(n_w) + " of " + string(nmet) + " metrics";
    else
        why = "best on " + w;
    end
    if rk.naive_rank_pos == 1 then lines = [lines; "The naive baseline ranks first."]; end
    lines = [lines; "Best StockVision model: " + lab(b) + " -- " + why];
    if rk.near_tie then
        lines = [lines; "Note: top two differ by only " + fmt_num(rk.tie_gap_pct, 2) + "% RMSE (near-tie)."];
    end
    vs = "RMSE vs naive:"; beat = "";
    for i = 2:nm
        if ~isnan(rk.skill_rmse(i)) then
            vs = vs + "  " + lab(i) + " " + fmt_signed_pct(rk.skill_rmse(i), 1);
            if rk.skill_rmse(i) > 0 then beat = beat + lab(i) + " "; end
        end
    end
    lines = [lines; vs];
    if beat == "" then
        lines = [lines; "No StockVision model beat the naive baseline on test RMSE."];
    else
        lines = [lines; "Beats naive on test RMSE: " + stripblanks(beat)];
    end
endfunction


function lines = format_walk_forward(wf)
    lab = wf.labels; nm = size(lab, 1);
    hdr = msprintf("%-5s", "Fold") + msprintf("%-12s", "Test rows");
    divider = "-----------------";
    for i = 1:nm
        hdr = hdr + msprintf("%9s", lab(i));
        divider = divider + "---------";
    end
    lines = ["Expanding window: train on all earlier rows, test on the next block."];
    lines = [lines; "Folds: " + string(wf.n_used) + " used (" + string(wf.n_req) + " requested); first train block " + ..
             string(wf.min_train) + " rows."];
    if wf.reason <> "" then
        lines = [lines; "Folds reduced: " + string(wf.n_total) + " rows, " + string(wf.min_train) + " kept for first training block,"; ..
                 "each fold needs >= 10 test rows."];
    end
    lines = [lines; hdr + "  (RMSE)"];
    for f = 1:wf.n_used
        rng = string(wf.train_end(f) + 1) + "-" + string(wf.test_end(f));
        cells = metric_cells(wf.fold_rmse(f, :), 4, %f, "");
        lines = [lines; msprintf("%-5s", string(f)) + msprintf("%-12s", rng) + strcat(cells, "")];
    end
    lines = [lines; divider];
    lines = [lines; msprintf("%-17s", "Mean RMSE") + strcat(metric_cells(wf.mean_rmse', 4, %f, ""), "")];
    if isfield(wf, "rmse_std") then
        lines = [lines; msprintf("%-17s", "Std Dev RMSE") + strcat(metric_cells(wf.rmse_std', 4, %f, ""), "")];
    end
    lines = [lines; msprintf("%-17s", "Mean MAE") + strcat(metric_cells(wf.mean_mae', 4, %f, ""), "")];
    lines = [lines; msprintf("%-17s", "Mean Dir. acc.") + strcat(metric_cells(wf.mean_dir', 1, %t, "%"), "")];
    lines = [lines; "Note: Expanding folds share training data (nested windows; not independent)."];
endfunction


function c = bt_row(a, b)
    // One two-column row of the backtest table: label, strategy, buy & hold.
    c = msprintf("%-22s", a(1)) + msprintf("%13s", a(2)) + msprintf("%13s", b);
endfunction


function lines = format_backtest(bt, model_name)
    // Strategy vs buy & hold over the same evaluation window.
    diff_pts = bt.strategy_return_pct - bt.buyhold_return_pct;
    if diff_pts >= 0 then verdict = "AHEAD of"; else verdict = "BEHIND"; end
    cal_s = "n/a"; cal_b = "n/a"; exp_s = "n/a"; cost_s = "n/a"; cost_b = "n/a";
    if isfield(bt, "calmar_ratio") then cal_s = fmt_num(bt.calmar_ratio, 2); end
    if isfield(bt, "buyhold_calmar") then cal_b = fmt_num(bt.buyhold_calmar, 2); end
    if isfield(bt, "exposure_pct") then exp_s = fmt_pct(bt.exposure_pct, 1); end
    if isfield(bt, "total_costs_paid") then cost_s = fmt_num(bt.total_costs_paid, 2); end
    if isfield(bt, "buyhold_costs_paid") then cost_b = fmt_num(bt.buyhold_costs_paid, 2); end
    lines = [ ..
        msprintf("%-22s", "") + msprintf("%13s", "Strategy") + msprintf("%13s", "Buy & Hold"); ..
        bt_row(["Starting capital", fmt_num(bt.starting_capital, 2)], fmt_num(bt.starting_capital, 2)); ..
        bt_row(["Ending capital", fmt_num(bt.strategy_final, 2)], fmt_num(bt.buyhold_final, 2)); ..
        bt_row(["Total return", fmt_signed_pct(bt.strategy_return_pct, 2)], fmt_signed_pct(bt.buyhold_return_pct, 2)); ..
        bt_row(["Annualized return*", fmt_signed_pct(bt.annualized_return_pct, 1)], fmt_signed_pct(bt.buyhold_annualized_pct, 1)); ..
        bt_row(["Max drawdown", fmt_pct(bt.max_drawdown_pct, 2)], fmt_pct(bt.buyhold_max_drawdown_pct, 2)); ..
        bt_row(["Volatility (ann.)", fmt_pct(bt.volatility_pct_annualized, 2)], fmt_pct(bt.buyhold_volatility_pct, 2)); ..
        bt_row(["Sharpe (rf=0)", fmt_num(bt.sharpe_ratio, 2)], fmt_num(bt.buyhold_sharpe, 2)); ..
        bt_row(["Calmar ratio", cal_s], cal_b); ..
        bt_row(["Market exposure", exp_s], "100.0%"); ..
        bt_row(["Costs & slip. paid", cost_s], cost_b); ..
        "Trades executed: " + string(bt.n_trades) + "   Round trips: " + string(bt.n_completed_trades); ..
        "Winning: " + string(bt.n_wins) + "   Losing: " + string(bt.n_losses) + "   Win rate: " + fmt_pct(bt.win_rate_pct, 1); ..
        "Strategy is " + verdict + " buy & hold by " + fmt_num(abs(diff_pts), 2) + " pts."];
    if bt.open_position_at_end then
        lines = [lines; "Position still open at the end (not a trade)."];
    end
    if isnan(bt.annualized_return_pct) then
        lines = [lines; "* needs >= 30 days of data"];
    else
        lines = [lines; "* annualized from " + string(bt.n_days) + " days: short-window extrapolation"];
    end
endfunction


function s = format_backtest_headline(bt)
    exp_str = "";
    if isfield(bt, "exposure_pct") then exp_str = "  |  Exposure " + fmt_pct(bt.exposure_pct, 1); end
    s = "Return " + fmt_signed_pct(bt.strategy_return_pct, 2) + " (buy and hold " + fmt_signed_pct(bt.buyhold_return_pct, 2) + ..
        ")  |  Max drawdown " + fmt_pct(bt.max_drawdown_pct, 2) + " (buy and hold " + fmt_pct(bt.buyhold_max_drawdown_pct, 2) + ..
        ")  |  Sharpe " + fmt_num(bt.sharpe_ratio, 2) + exp_str + "  |  Win rate " + fmt_pct(bt.win_rate_pct, 1);
endfunction


function lines = format_assumptions(p)
    // Backtest assumptions, shown before and after a backtest is run.
    // p: capital, cost, slip, buy, sell, train/test first+last dates and row counts.
    lines = [ ..
        "Initial capital:  " + fmt_num(p.capital, 2); ..
        "Costs per trade:  " + fmt_num(p.cost, 3) + "% transaction + " + fmt_num(p.slip, 3) + "% slippage"; ..
        "Timing:           forecast of day T+1 uses data through close T;"; ..
        "                  trade at close T; the return earned is"; ..
        "                  T -> T+1, the day that was forecast"; ..
        "Fill price:       optimistic: assumes a trade at that same close"; ..
        "Position rule:    long-only, all-in/all-out; no shorting,"; ..
        "                  no leverage, no interest on cash"; ..
        "Entry/exit:       BUY if forecast >= " + fmt_signed_pct(p.buy, 2) + ", SELL if <= " + fmt_signed_pct(p.sell, 2); ..
        "Train period:     " + p.train_first + " -> " + p.train_last + " (" + string(p.train_rows) + " rows)"; ..
        "Test period:      " + p.test_first + " -> " + p.test_last + " (" + string(p.test_rows) + " rows)"; ..
        "Execution:        daily close; no rebalancing between signals"; ..
        "Benchmark:        buy & hold, same period, one entry cost"; ..
        "Risk stats:       252 bars/year, risk-free rate 0"];
endfunction


function lines = format_analytical_interpretation(cmp, selected_res, dq, bt)
    // Generates a dynamic, mathematically rigorous interpretation of results.
    // Explicitly addresses:
    // 1. Best performing model and mean rank.
    // 2. Comparison with naive baseline (skill score, persistence vs predictive power).
    // 3. Directional accuracy vs 50% random benchmark.
    // 4. Sample size and statistical reliability.
    // 5. Backtest context (if run) and caveats.
    // 6. Non-financial advice disclaimer.
    if argn(2) < 4 then bt = []; end
    lines = ["QUANTITATIVE RESEARCH INTERPRETATION"; ..
             "-----------------------------------------------------"];
    if typeof(cmp) <> "st" then
        lines = [lines; "Run Model Comparison to generate full research interpretation."];
        return
    end
    if ~isfield(cmp, "rank") then
        lines = [lines; "Run Model Comparison to generate full research interpretation."];
        return
    end

    rk = cmp.rank; lab = cmp.labels; M = cmp.M;
    n_test = cmp.results(1).n_test;
    best_m = lab(rk.best_idx);
    naive_rmse = M(1, 1);
    best_rmse = M(rk.best_idx, 1);
    naive_wf = M(1, 6);
    best_wf = M(rk.best_idx, 6);

    // 1. Benchmark & Winner analysis
    lines = [lines; "1. MODEL BENCHMARK & RANKING:"];
    date_range_str = "";
    if typeof(dq) == "st" & isfield(dq, "test_first") & isfield(dq, "date_last") then
        date_range_str = " (" + dq.test_first + " to " + dq.date_last + ")";
    end
    lines = [lines; "   Evaluated on " + string(n_test) + " out-of-sample trading days" + date_range_str + "."];
    lines = [lines; "   Primary ranking metric: Mean rank across 6 metrics (RMSE, MAE,"; ..
             "   MAPE, Direction Accuracy, Walk-Forward RMSE, Walk-Forward MAE)."];
    lines = [lines; "   Top-ranked candidate model: " + best_m + " (Mean Rank: " + fmt_num(rk.mean_rank(rk.best_idx), 2) + ")."];

    // 2. Naive Baseline comparison (Honest statistical reporting)
    lines = [lines; " "; "2. COMPARISON WITH NAIVE BASELINE (Tomorrow = Today):"];
    if rk.naive_rank_pos == 1 then
        lines = [lines; "   RESULT: Naive baseline outperformed all statistical models overall."];
        lines = [lines; "   Test RMSE: Naive=" + fmt_num(naive_rmse, 4) + " vs Best Model (" + best_m + ")=" + fmt_num(best_rmse, 4) + "."];
        lines = [lines; "   Walk-Forward RMSE: Naive=" + fmt_num(naive_wf, 4) + " vs Best Model (" + best_m + ")=" + fmt_num(best_wf, 4) + "."];
        lines = [lines; "   Interpretation: Price series exhibits strong persistence consistent"; ..
                 "   with a near random walk. Statistical models did not discover sufficient"; ..
                 "   incremental signal to overcome parameter estimation variance."];
    else
        if naive_rmse > 1e-12 then
            skill = (1 - best_rmse / naive_rmse) * 100;
            if skill > 0 then
                lines = [lines; "   RESULT: " + best_m + " outperformed the naive baseline on test RMSE by " + fmt_signed_pct(skill, 2) + "."];
            else
                // Ranked above naive on the other metrics, yet not better on RMSE.
                lines = [lines; "   RESULT: " + best_m + " did NOT beat the naive baseline on test RMSE (" + fmt_signed_pct(skill, 2) + ")."; ..
                         "   It ranks above naive only on the combined metrics."];
            end
        else
            lines = [lines; "   RESULT: " + best_m + " matched zero naive baseline error on flat test prices."];
        end
        lines = [lines; "   Test RMSE: " + best_m + "=" + fmt_num(best_rmse, 4) + " vs Naive=" + fmt_num(naive_rmse, 4) + "."];
    end

    // 3. Directional Accuracy
    lines = [lines; " "; "3. DIRECTIONAL TIMING CAPABILITY:"];
    best_dir = M(rk.best_idx, 5);
    if isnan(best_dir) then
        lines = [lines; "   Directional accuracy: Not applicable (zero move variance)."];
    elseif best_dir > 55.0 then
        if n_test < 30 then
            lines = [lines; "   Directional accuracy: " + fmt_pct(best_dir, 1) + " on only " + string(n_test) + " test days (small sample; not statistically conclusive)."];
        else
            lines = [lines; "   Directional accuracy: " + fmt_pct(best_dir, 1) + " on " + string(n_test) + " test days (above 50%; no formal significance test run)."];
        end
    elseif best_dir >= 48.0 & best_dir <= 55.0 then
        lines = [lines; "   Directional accuracy: " + fmt_pct(best_dir, 1) + " (marginal, near 50% coin flip)."; ..
                 "   Near 50% baseline; no formal significance test was run."];
    else
        lines = [lines; "   Directional accuracy: " + fmt_pct(best_dir, 1) + " (poor, below 50% coin flip)."; ..
                 "   Model exhibits persistent sign lag/whipsaw on out-of-sample data."];
    end

    // 4. Sample size and statistical reliability
    lines = [lines; " "; "4. STATISTICAL RELIABILITY & POWER:"];
    if n_test >= 60 then
        lines = [lines; "   Sample size: " + string(n_test) + " bars (sufficient for short-horizon comparative evaluation)."];
    elseif n_test >= 30 then
        lines = [lines; "   Sample size: " + string(n_test) + " bars (moderate; higher sampling variance on risk metrics)."];
    else
        lines = [lines; "   CAUTION: Short test window (" + string(n_test) + " bars). Standard errors are wide; interpret with care."];
    end
    lines = [lines; "   Walk-forward folds used: " + string(cmp.wf.n_used) + " expanding-window folds."];
    if isfield(cmp.wf, "rmse_std") then
        lines = [lines; "   Fold RMSE Std Dev: " + best_m + " = " + fmt_num(cmp.wf.rmse_std(rk.best_idx), 4) + ..
                 " (dispersion across sequential market regimes)."];
    end

    // 5. Backtest context if available
    if typeof(bt) == "st" then
        lines = [lines; " "; "5. BACKTEST SUMMARY & IMPLEMENTATION REALISM:"];
        lines = [lines; "   Each trade covers the day it forecasts and fills at the close; " + fmt_num(bt.transaction_cost_pct, 2) + "% cost, " + ..
                 fmt_num(bt.slippage_pct, 2) + "% slippage."];
        lines = [lines; "   Strategy return: " + fmt_signed_pct(bt.strategy_return_pct, 2) + ..
                 " vs Buy & Hold: " + fmt_signed_pct(bt.buyhold_return_pct, 2) + "."];
        lines = [lines; "   Trades: " + string(bt.n_trades) + " (" + string(bt.n_completed_trades) + " completed round trips). Market exposure: " + fmt_pct(bt.exposure_pct, 1) + "."];
        if bt.n_completed_trades <= 2 then
            lines = [lines; "   NOTE: Low trade count (" + string(bt.n_completed_trades) + " round trips). Performance is an illustrative sample,"; ..
                     "   not proof of persistent market-beating alpha."];
        end
    end

    // 6. Explicit disclaimers
    lines = [lines; " "; "6. METHODOLOGICAL LIMITATIONS:"];
    data_note = "   - Bundled datasets are synthetic. NOT financial advice.";
    if typeof(dq) == "st" & isfield(dq, "source_mode") then
        if dq.source_mode == "LIVE_MARKET" then
            data_note = "   - Market data supplied by " + dq.provider + ". Research only, NOT financial advice.";
        elseif dq.source_mode == "MOCK_MARKET" then
            data_note = "   - Offline mock market fixture for validation. NOT financial advice.";
        elseif dq.source_mode == "USER_CSV" then
            data_note = "   - Prices come from your own file, not checked against a market source. NOT financial advice.";
        end
    end
    lines = [lines; "   - Assumes stationarity, and fills at the daily close with a fixed cost and slippage."; ..
             "   - Forecast intervals assume homoscedastic innovations."; ..
             data_note];
endfunction


function lines = model_info_text(model_type, ar_lookback, es_alpha, es_beta)
    // Plain-language model description for the Model Info dialog/report.
    if model_type == "LR" then
        lines = [ ..
            "LINEAR REGRESSION"; " "; ..
            "Purpose:"; ..
            "  Predict the next closing price from engineered features."; " "; ..
            "Features (12, all known at the close of day t):"; ..
            "  Open, High, Low, Close, Volume, 1-day return, 5- and 10-day"; ..
            "  moving averages, 5-day volatility, lagged closes (1, 2, 3)."; " "; ..
            "Method: ordinary least squares on features standardized with"; ..
            "  TRAINING-period mean/std only (no test information)."; " "; ..
            "Assumptions:"; ..
            "  - the relationship is approximately linear"; ..
            "  - historical relationships remain useful out of sample"; ..
            "  - the features carry enough predictive information"; " "; ..
            "Limitations:"; ..
            "  - cannot capture nonlinear market dynamics"; ..
            "  - sensitive to regime changes; relationships may not persist"; ..
            "  - features are highly correlated (OHLC/MA/lags), so single"; ..
            "    coefficients are unstable even when forecasts are fine"];
    elseif model_type == "AR" then
        lines = [ ..
            "AR (AUTOREGRESSIVE) MODEL"; " "; ..
            "Purpose:"; ..
            "  Predict the next close from the last " + string(ar_lookback) + " closes."; " "; ..
            "Lookback window: " + string(ar_lookback) + " days (set in the Parameters panel)."; ..
            "Autoregressive assumption: tomorrow is a linear combination of"; ..
            "  recent past prices plus an intercept."; ..
            "Estimation: linear least squares on prices scaled to [0,1]"; ..
            "  using the TRAINING period min/max only."; ..
            "Short-memory assumption: only the last " + string(ar_lookback) + " days matter;"; ..
            "  anything older is ignored."; " "; ..
            "It is a linear model. It is NOT an LSTM, NOT a neural network,"; ..
            "and has no gates, nonlinearity or learned memory."; " "; ..
            "Limitations:"; ..
            "  - linear and short-memory; misses regime shifts and jumps"; ..
            "  - no exogenous inputs (volume, news, macro)"; ..
            "  - one fixed lookback for all market conditions"];
    elseif model_type == "ES" then
        lines = [ ..
            "EXPONENTIAL SMOOTHING (HOLT LINEAR TREND)"; " "; ..
            "Purpose:"; ..
            "  Track a smoothed price level and trend; forecast one step"; ..
            "  ahead as level + trend."; " "; ..
            "Level: smoothed price estimate, update weight alpha = " + string(es_alpha); ..
            "Trend: smoothed daily change, update weight beta = " + string(es_beta); ..
            "One-step forecasting: the forecast for day t uses only the state"; ..
            "  built from days before t, then the state is updated."; ..
            "Parameters: alpha and beta are FIXED defaults, not fitted to the"; ..
            "  data (so nothing is tuned on the test period, but they are"; ..
            "  also not optimal for any particular series)."; " "; ..
            "Limitations:"; ..
            "  - fixed alpha/beta; a poor choice lags or over-reacts"; ..
            "  - extrapolates the recent trend; weak at turning points"; ..
            "  - uses no volume or other features"];
    elseif model_type == "RIDGE" then
        lines = [ ..
            "RIDGE REGRESSION (L2 REGULARIZATION)"; " "; ..
            "Purpose:"; ..
            "  Predict the next closing price using regularized technical,"; ..
            "  momentum, volatility, and volume indicators."; " "; ..
            "Features (13, all strictly known at the close of day t):"; ..
            "  Close, 1-day/3-day/5-day returns, 5-day and 10-day moving average"; ..
            "  oscillators, normalized intraday range (H-L)/C, close position in bar,"; ..
            "  volume ratio (10-day SMA), lagged closes (1, 2, 3), 5-day volatility."; " "; ..
            "Method: Tikhonov-regularized least squares with L2 penalty lambda = 1.0."; ..
            "  Features standardized strictly on TRAINING data (no future leakage)."; ..
            "  Analytical solution: beta = (Z''*Z + lambda*I_reg) \ (Z''*y)."; " "; ..
            "Mathematical advantages over OLS:"; ..
            "  - Regularization penalty eliminates multicollinearity breakdowns"; ..
            "  - Shrinks coefficient variance, stabilizing out-of-sample predictions"; ..
            "  - The 95% range comes from past forecast errors on the test window"; " "; ..
            "Limitations:"; ..
            "  - Linear combination in feature space; does not capture jump diffusions"; ..
            "  - Regularization parameter lambda shrinks coefficients toward zero,"; ..
            "    which introduces slight in-sample bias to reduce out-of-sample variance"];
    else
        lines = [ ..
            "NAIVE LAST-VALUE BASELINE"; " "; ..
            "Forecast for tomorrow = today close. No fitted parameters."; ..
            "Any real model should beat this on the same test window;"; ..
            "if it does not, that is reported as-is."];
    end
endfunction
