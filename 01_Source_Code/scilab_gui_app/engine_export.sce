// ============================================================================
// engine_export.sce -- writing reports and tables to files
// Loaded by model_engine.sce; not meant to be run alone.
// ============================================================================

// ---------------------------------------------------------------------------
// 8. Export (file writing only, no GUI)
// ---------------------------------------------------------------------------
function s = csv_text(v)
    // Text -> one CSV field (RFC 4180: quoted only when it holds a comma, quote or newline).
    s = safe_str(v);
    if strindex(s, [",", """", ascii(10), ascii(13)]) <> [] then
        s = """" + strsubst(s, """", """""") + """";
    end
endfunction


function s = interval_label(r)
    // Chart wording: only a range calibrated on enough past errors is called 95%.
    if r.interval_calibrated then s = "95% range"; else s = "rough range"; end
endfunction


function s = safe_str(v)
    // Any value -> one-line string (multi-element input is joined with "; ").
    // Numeric NaN renders as "n/a" instead of literal "Nan" for clean CSV exports.
    if type(v) == 10 & size(v, "*") <= 1 then
        if size(v, "*") == 0 then s = ""; else s = v; end
    elseif size(v, "*") == 0 then
        s = "n/a";
    elseif size(v, "*") == 1 then
        if type(v) == 1 & isnan(v) then
            s = "n/a";
        else
            s = string(v);
        end
    else
        parts = string(v);
        if type(v) == 1 then
            nan_mask = isnan(v);
            if or(nan_mask) then parts(nan_mask) = "n/a"; end
        end
        s = parts(1);
        for k = 2:size(parts, "*")
            s = s + "; " + parts(k);
        end
    end
endfunction


function acc = append_line(acc, piece)
    // Appends one guaranteed-scalar line to a column of strings (avoids
    // "inconsistent row/column dimensions" from unexpectedly shaped pieces).
    line1 = safe_str(piece);
    if size(acc, "*") == 0 then
        acc = line1;
    else
        acc = [acc; line1];
    end
endfunction


function s = timestamp_string()
    c = clock();
    s = msprintf("%04d-%02d-%02d %02d:%02d:%02d", c(1), c(2), c(3), c(4), c(5), floor(c(6)));
endfunction


function p = unique_path(path)
    // Never overwrites: returns path, or path with _2, _3, ... before the extension.
    p = path;
    if ~isfile(p) then return; end
    [pth, nm, ext] = fileparts(path);
    k = 2;
    while isfile(pth + nm + "_" + string(k) + ext)
        k = k + 1;
    end
    p = pth + nm + "_" + string(k) + ext;
endfunction


function write_lines(path, lines)
    fd = mopen(path, "w");
    if fd < 0 then
        error("File I/O error: unable to open file for writing at [" + path + "].");
    end
    mputl(lines, fd);
    mclose(fd);
endfunction


function lines = build_report_lines(rep)
    // Full human-readable report. rep fields: dataset_label, data, dq, cfg,
    // analysis, naive, signal, validated, cmp, bt (empty [] when not run).
    cfg = rep.cfg;
    rule = "============================================================";
    lines = [];
    lines = append_line(lines, "STOCKVISION V3 RESULTS REPORT");
    lines = append_line(lines, "Generated: " + timestamp_string() + "  |  Platform: " + getversion());
    lines = append_line(lines, rule);
    lines = append_line(lines, "DATA QUALITY");
    lines = append_line(lines, "Dataset: " + rep.dataset_label);
    d = format_data_quality(rep.dq, rep.dataset_label);
    for k = 1:size(d, 1); lines = append_line(lines, d(k)); end

    lines = append_line(lines, rule);
    lines = append_line(lines, "PARAMETERS");
    lines = append_line(lines, "Train/test split:  " + string(round(cfg.split_ratio*100)) + "% / " + string(round((1-cfg.split_ratio)*100)) + "%");
    lines = append_line(lines, "AR lookback:       " + string(cfg.ar_lookback) + " days");
    lines = append_line(lines, "ES parameters:     alpha=" + string(cfg.es_alpha) + ", beta=" + string(cfg.es_beta) + " (fixed)");
    lines = append_line(lines, "Walk-forward:      " + string(cfg.n_folds) + " folds requested");
    lines = append_line(lines, "Signal thresholds: BUY >= " + string(cfg.buy) + "%, SELL <= " + string(cfg.sell) + "%");
    lines = append_line(lines, "Transaction cost:  " + string(cfg.cost) + "%   Slippage: " + string(cfg.slip) + "%");

    if typeof(rep.analysis) == "st" then
        lines = append_line(lines, rule);
        lines = append_line(lines, "SELECTED MODEL RESULTS");
        d = format_model_results(rep.analysis, rep.naive, rep.signal, rep.validated);
        for k = 1:size(d, 1); lines = append_line(lines, d(k)); end
    end
    if typeof(rep.cmp) == "st" then
        lines = append_line(lines, rule);
        lines = append_line(lines, "MODEL COMPARISON");
        d = [format_comparison(rep.cmp); " "; format_ranking(rep.cmp)];
        for k = 1:size(d, 1); lines = append_line(lines, d(k)); end
        lines = append_line(lines, rule);
        lines = append_line(lines, "WALK-FORWARD VALIDATION");
        d = format_walk_forward(rep.cmp.wf);
        for k = 1:size(d, 1); lines = append_line(lines, d(k)); end

        lines = append_line(lines, rule);
        lines = append_line(lines, "RESEARCH INTERPRETATION");
        d = format_analytical_interpretation(rep.cmp, rep.analysis, rep.dq, rep.bt);
        for k = 1:size(d, 1); lines = append_line(lines, d(k)); end
    end
    lines = append_line(lines, rule);
    lines = append_line(lines, "BACKTEST ASSUMPTIONS");
    d = format_assumptions(rep.assump);
    for k = 1:size(d, 1); lines = append_line(lines, d(k)); end
    if typeof(rep.bt) == "st" then
        lines = append_line(lines, rule);
        lines = append_line(lines, "BACKTEST RESULTS");
        d = format_backtest(rep.bt, rep.analysis.name);
        for k = 1:size(d, 1); lines = append_line(lines, d(k)); end
    end
    if isfield(rep, "explanation") & size(rep.explanation, "*") > 0 then
        lines = append_line(lines, rule);
        lines = append_line(lines, "FORECAST EXPLANATION");
        d = rep.explanation;
        for k = 1:size(d, 1); lines = append_line(lines, d(k)); end
    end
    lines = append_line(lines, rule);
    lines = append_line(lines, "Educational/research tool, not financial advice.");
    if typeof(rep.dq) == "st" & isfield(rep.dq, "source_mode") & rep.dq.source_mode == "LIVE_MARKET" then
        lines = append_line(lines, "Market feed: " + safe_str(rep.dq.provider) + ". Historical results do not predict future returns.");
    elseif typeof(rep.dq) == "st" & isfield(rep.dq, "source_mode") & rep.dq.source_mode == "USER_CSV" then
        lines = append_line(lines, "Prices come from your own file, not checked against a market source. Historical results do not predict future returns.");
    else
        lines = append_line(lines, "Bundled datasets are synthetic. Historical results do not predict future returns.");
    end
endfunction


function export_report_txt(path, rep)
    write_lines(path, build_report_lines(rep));
endfunction


function export_results_csv(path, rep)
    // Metric,Value block (selected model, backtest if run) followed by the
    // actual-vs-predicted test-window table.
    cfg = rep.cfg; r = rep.analysis; m = r.metrics; dq = rep.dq;
    L = [];
    L = append_line(L, "Metric,Value");
    L = append_line(L, "Application,StockVision V3");
    L = append_line(L, "Platform," + safe_str(getversion()));
    L = append_line(L, "Timestamp," + timestamp_string());
    L = append_line(L, "Dataset," + csv_text(rep.dataset_label));
    L = append_line(L, "Date_First," + dq.date_first);
    L = append_line(L, "Date_Last," + dq.date_last);
    L = append_line(L, "Model," + csv_text(r.name));
    L = append_line(L, "Rows_Used," + safe_str(dq.rows));
    L = append_line(L, "Train_Pct," + safe_str(round(cfg.split_ratio*100)));
    L = append_line(L, "Test_Pct," + safe_str(round((1-cfg.split_ratio)*100)));
    L = append_line(L, "Train_Samples," + safe_str(r.n_train));
    L = append_line(L, "Test_Samples," + safe_str(r.n_test));
    L = append_line(L, "AR_Lookback," + safe_str(cfg.ar_lookback));
    L = append_line(L, "ES_Alpha," + safe_str(cfg.es_alpha));
    L = append_line(L, "ES_Beta," + safe_str(cfg.es_beta));
    L = append_line(L, "RMSE," + safe_str(m.rmse));
    L = append_line(L, "MAE," + safe_str(m.mae));
    L = append_line(L, "MAPE_pct," + safe_str(m.mape));
    L = append_line(L, "R2," + safe_str(m.r2));
    theil_u_val = "n/a"; theil_u2_val = "n/a";
    if isfield(m, "theil_u") then theil_u_val = safe_str(m.theil_u); end
    if isfield(m, "theil_u2") then theil_u2_val = safe_str(m.theil_u2); end
    L = append_line(L, "Theil_U," + theil_u_val);
    L = append_line(L, "Theil_U2_vs_Naive," + theil_u2_val);
    L = append_line(L, "Direction_Accuracy_pct," + safe_str(m.dir_acc));
    L = append_line(L, "Prediction_Accuracy_pct," + safe_str(m.accuracy_pct));
    L = append_line(L, "Naive_RMSE," + safe_str(rep.naive.metrics.rmse));
    L = append_line(L, "Current_Price," + safe_str(rep.signal.current_price));
    L = append_line(L, "Predicted_Next_Price," + safe_str(r.next_price));
    if r.interval_calibrated then
        L = append_line(L, "Interval_Type,95% Range (split conformal on " + string(r.n_test) + " past forecast errors)");
        L = append_line(L, "Prediction_Interval_95_Low," + safe_str(r.ci_lo));
        L = append_line(L, "Prediction_Interval_95_High," + safe_str(r.ci_hi));
    else
        L = append_line(L, "Interval_Type,Rough Range (NOT calibrated; fewer than 19 test days)");
        L = append_line(L, "Rough_Band_Low_NOT_a_true_prediction_interval," + safe_str(r.ci_lo));
        L = append_line(L, "Rough_Band_High_NOT_a_true_prediction_interval," + safe_str(r.ci_hi));
    end
    L = append_line(L, "Interval_Check," + interval_check_text(r));
    L = append_line(L, "Predicted_Change_pct," + safe_str(rep.signal.pct_change));
    L = append_line(L, "Signal," + safe_str(rep.signal.action));
    L = append_line(L, "Buy_Threshold_pct," + safe_str(cfg.buy));
    L = append_line(L, "Sell_Threshold_pct," + safe_str(cfg.sell));
    if typeof(rep.cmp) == "st" then
        lab = rep.cmp.labels; M = rep.cmp.M;
        for i = 1:size(lab, 1)
            L = append_line(L, "WalkForward_RMSE_" + lab(i) + "," + safe_str(M(i, 6)));
        end
        L = append_line(L, "Best_Model," + lab(rep.cmp.rank.best_idx));
    end
    if typeof(rep.bt) == "st" then
        bt = rep.bt;
        L = append_line(L, "Backtest_Starting_Capital," + safe_str(bt.starting_capital));
        L = append_line(L, "Backtest_Ending_Capital," + safe_str(bt.strategy_final));
        L = append_line(L, "Backtest_Trades_Made," + safe_str(bt.n_trades));
        L = append_line(L, "Backtest_Completed_RoundTrips," + safe_str(bt.n_completed_trades));
        L = append_line(L, "Backtest_Winning_Trades," + safe_str(bt.n_wins));
        L = append_line(L, "Backtest_Losing_Trades," + safe_str(bt.n_losses));
        L = append_line(L, "Backtest_Transaction_Cost_pct," + safe_str(bt.transaction_cost_pct));
        L = append_line(L, "Backtest_Slippage_pct," + safe_str(bt.slippage_pct));
        L = append_line(L, "Backtest_Strategy_Return_pct," + safe_str(bt.strategy_return_pct));
        L = append_line(L, "Backtest_Annualized_Return_pct," + safe_str(bt.annualized_return_pct));
        L = append_line(L, "Backtest_BuyHold_Final," + safe_str(bt.buyhold_final));
        L = append_line(L, "Backtest_BuyHold_Return_pct," + safe_str(bt.buyhold_return_pct));
        L = append_line(L, "Backtest_Max_Drawdown_pct," + safe_str(bt.max_drawdown_pct));
        L = append_line(L, "Backtest_BuyHold_Max_Drawdown_pct," + safe_str(bt.buyhold_max_drawdown_pct));
        L = append_line(L, "Backtest_Annualized_Volatility_pct," + safe_str(bt.volatility_pct_annualized));
        L = append_line(L, "Backtest_Sharpe_Ratio," + safe_str(bt.sharpe_ratio));
        L = append_line(L, "Backtest_Win_Rate_pct," + safe_str(bt.win_rate_pct));
        L = append_line(L, "Backtest_Exposure_pct," + safe_str(bt.exposure_pct));
        L = append_line(L, "Backtest_Total_Costs_Paid," + safe_str(bt.total_costs_paid));
        L = append_line(L, "Backtest_Calmar_Ratio," + safe_str(bt.calmar_ratio));
        L = append_line(L, "Backtest_Profit_Factor," + safe_str(bt.profit_factor));
    end
    L = append_line(L, "");
    L = append_line(L, "Index,Date,Actual,Predicted");
    for i = 1:r.n_test
        L = append_line(L, string(i) + "," + rep.data.dates(r.test_idx(i)) + "," + ..
                        safe_str(r.y_true(i)) + "," + safe_str(r.y_pred(i)));
    end
    write_lines(path, L);
endfunction


function written = export_companion_csvs(base, rep)
    // Extra tables next to the TXT report: <base>_predictions.csv,
    // _comparison.csv, _walkforward.csv, _backtest.csv (only what exists).
    // Existing files are never overwritten. Returns the paths written.
    written = [];
    r = rep.analysis;
    if typeof(rep.cmp) == "st" then
        res = rep.cmp.results;
        lab = rep.cmp.labels;
        nm = size(lab, 1);
        L = "Index,Date,Actual";
        for k = 1:nm; L = L + "," + lab(k); end
        for i = 1:r.n_test
            row = string(i) + "," + rep.data.dates(res(1).test_idx(i)) + "," + safe_str(res(1).y_true(i));
            for k = 1:nm
                row = row + "," + safe_str(res(k).y_pred(i));
            end
            L = append_line(L, row);
        end
    else
        L = "Index,Date,Actual,Predicted";
        for i = 1:r.n_test
            L = append_line(L, string(i) + "," + rep.data.dates(r.test_idx(i)) + "," + ..
                            safe_str(r.y_true(i)) + "," + safe_str(r.y_pred(i)));
        end
    end
    p = unique_path(base + "_predictions.csv"); write_lines(p, L); written = [written; p];

    if typeof(rep.cmp) == "st" then
        lab = rep.cmp.labels; M = rep.cmp.M; nm = size(M, 1);
        names = ["RMSE","MAE","MAPE_pct","R2","Direction_Accuracy_pct","WalkForward_RMSE","WalkForward_MAE","WalkForward_Direction_Accuracy_pct"];
        L = "Metric," + strcat(lab', ",");
        for j = 1:8
            row = names(j);
            for i = 1:nm; row = row + "," + safe_str(M(i, j)); end
            L = append_line(L, row);
        end
        p = unique_path(base + "_comparison.csv"); write_lines(p, L); written = [written; p];

        wf = rep.cmp.wf;
        L = "Fold,Train_Rows,Test_First_Row,Test_Last_Row,Model,RMSE,MAE,MAPE_pct,Direction_Accuracy_pct";
        for f = 1:wf.n_used
            for i = 1:nm
                L = append_line(L, string(f) + "," + string(wf.train_end(f)) + "," + string(wf.train_end(f)+1) + "," + ..
                    string(wf.test_end(f)) + "," + wf.labels(i) + "," + safe_str(wf.fold_rmse(f,i)) + "," + ..
                    safe_str(wf.fold_mae(f,i)) + "," + safe_str(wf.fold_mape(f,i)) + "," + safe_str(wf.fold_dir(f,i)));
            end
        end
        p = unique_path(base + "_walkforward.csv"); write_lines(p, L); written = [written; p];
    end

    if typeof(rep.bt) == "st" then
        bt = rep.bt;
        L = "Day,Date,Actual_Close,Strategy_Value,BuyHold_Value,Position_Held";
        for i = 1:size(bt.strategy_value, 1)
            L = append_line(L, string(i) + "," + rep.data.dates(r.test_idx(i)) + "," + safe_str(r.y_true(i)) + "," + ..
                safe_str(bt.strategy_value(i)) + "," + safe_str(bt.buyhold_value(i)) + "," + string(bt.position(i)));
        end
        p = unique_path(base + "_backtest.csv"); write_lines(p, L); written = [written; p];
    end
endfunction


function a = assumptions_struct(data, dq, cfg)
    // Inputs for format_assumptions() from the dataset, its quality summary
    // and the strategy settings in cfg.
    a = struct("capital", cfg.capital, "cost", cfg.cost, "slip", cfg.slip, "buy", cfg.buy, ..
               "sell", cfg.sell, "split_ratio", cfg.split_ratio, "n", data.n, ..
               "train_first", data.dates(1), "train_last", dq.train_last, ..
               "test_first", dq.test_first, "test_last", data.dates($), ..
               "train_rows", dq.train_rows, "test_rows", dq.test_rows);
endfunction


function rep = build_report_struct(label, data, cfg, model_key, with_backtest)
    // Runs the whole pipeline headlessly (all 5 models including Ridge, walk-forward,
    // optional backtest) and returns the struct the export functions consume.
    dq = data_quality_summary(data, cfg.split_ratio);
    include_ridge = %t;
    cmp = compare_models(data, cfg.split_ratio, cfg.ar_lookback, cfg.es_alpha, cfg.es_beta, cfg.n_folds, include_ridge);
    k_idx = find(cmp.keys == model_key);
    if isempty(k_idx) then
        error("build_report_struct: unknown model key [" + string(model_key) + "].");
    end
    r = cmp.results(k_idx(1));
    sig = generate_signal(data.close($), r.next_price, cfg.buy, cfg.sell, r.metrics.theil_u2, r.wf_vs_naive);
    sig.current_price = data.close($); sig.buy_thr = cfg.buy; sig.sell_thr = cfg.sell;
    bt = [];
    if with_backtest then
        bt = run_backtest(r.y_true, r.y_pred, cfg.buy, cfg.sell, cfg.capital, cfg.cost, cfg.slip);
    end
    rep = struct("dataset_label", label, "data", data, "dq", dq, "cfg", cfg, "analysis", r, ..
                 "naive", cmp.results(1), "signal", sig, "validated", %t, "cmp", cmp, ..
                 "bt", bt, "assump", assumptions_struct(data, dq, cfg), ..
                 "interp", format_analytical_interpretation(cmp, r, dq, bt));
endfunction
