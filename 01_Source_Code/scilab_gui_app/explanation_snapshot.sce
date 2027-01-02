// ============================================================================
// explanation_snapshot.sce -- the figures an explanation may use
// Loaded by explanation_engine.sce; not meant to be run alone.
// ============================================================================

// ---------------------------------------------------------------------------
// 3. Structured Quantitative Snapshot Builder
// ---------------------------------------------------------------------------

function s = ee_fmt_num(val, dec)
    if argn(2) < 2 then dec = 2; end
    s = sv_fmt_num(val, dec, %t);
endfunction


function s = ee_fmt_pct(val, dec)
    if argn(2) < 2 then dec = 2; end
    s = sv_fmt_signed_pct(val, dec);
endfunction


function snap = ee_build_snapshot(data, analysis_res, naive_res, cmp_res, wf_res, bt_res, app_params)
    // Extracts and normalizes an immutable, evidence-grounded snapshot of already-computed
    // StockVision metrics and forecasts. Never alters underlying numbers.
    snap = struct();

    // 1. Asset & Provenance Metadata
    snap.has_data = (typeof(data) == "st" && isfield(data, "close") && size(data.close, "*") > 0);
    if snap.has_data then
        if isfield(data, "symbol") & stripblanks(string(data.symbol)) <> "" then
            snap.symbol = data.symbol;
        elseif isfield(data, "name") & stripblanks(string(data.name)) <> "" then
            snap.symbol = data.name;
        else
            snap.symbol = "Synthetic Benchmark";
        end
        if isfield(data, "exchange") & stripblanks(string(data.exchange)) <> "" then
            snap.exchange = data.exchange;
        else
            snap.exchange = "Offline";
        end
        if isfield(data, "currency") then snap.currency = data.currency; else snap.currency = "USD"; end
        if isfield(data, "provider") then snap.provider = data.provider; else snap.provider = "Synthetic"; end
        if isfield(data, "data_freshness") then snap.freshness = data.data_freshness; else snap.freshness = "Bundled Dataset"; end
        if isfield(data, "retrieval_time") then snap.retrieval_time = data.retrieval_time; else snap.retrieval_time = "N/A"; end
        if isfield(data, "cache_access_time") then snap.cache_access_time = data.cache_access_time; else snap.cache_access_time = "N/A"; end
        snap.is_cache_hit = (strindex(snap.freshness, "Local Cache Hit") <> []);
        snap.total_bars = data.n;
        snap.date_first = data.dates(1);
        snap.date_last = data.dates($);
        snap.last_close = data.close($);
        if size(data.close, "*") >= 2 & data.close($-1) > 0 then
            snap.last_return_1d = (data.close($) - data.close($-1)) / data.close($-1) * 100.0;
        else
            snap.last_return_1d = 0.0;
        end
        snap.anomalies_detected = 0;
        if isfield(data, "quality") && typeof(data.quality) == "st" then
            if isfield(data.quality, "anomalies_detected") then snap.anomalies_detected = data.quality.anomalies_detected; end
            if isfield(data.quality, "price_jumps") then snap.price_jumps = data.quality.price_jumps; else snap.price_jumps = 0; end
            if isfield(data.quality, "zero_volume_bars") then snap.zero_volume_bars = data.quality.zero_volume_bars; else snap.zero_volume_bars = 0; end
            if isfield(data.quality, "date_gaps") then snap.date_gaps = data.quality.date_gaps; else snap.date_gaps = 0; end
            if isfield(data.quality, "dropped") then snap.dropped_rows = data.quality.dropped; else snap.dropped_rows = 0; end
        else
            snap.price_jumps = 0; snap.zero_volume_bars = 0; snap.date_gaps = 0; snap.dropped_rows = 0;
        end
    else
        snap.symbol = "NONE"; snap.exchange = ""; snap.currency = ""; snap.provider = "";
        snap.freshness = ""; snap.retrieval_time = ""; snap.cache_access_time = "";
        snap.is_cache_hit = %f; snap.total_bars = 0; snap.date_first = ""; snap.date_last = "";
        snap.last_close = %nan; snap.last_return_1d = %nan; snap.anomalies_detected = 0;
        snap.price_jumps = 0; snap.zero_volume_bars = 0; snap.date_gaps = 0; snap.dropped_rows = 0;
    end

    // Fixed Horizon Invariant
    snap.forecast_horizon = "1 trading day (next close)";

    // 2. Active Model Analysis
    snap.has_analysis = (typeof(analysis_res) == "st" && isfield(analysis_res, "next_price"));
    if snap.has_analysis then
        snap.active_model_name = analysis_res.name;
        snap.active_model_type = analysis_res.model_type;
        snap.active_next_price = analysis_res.next_price;
        if snap.has_data & snap.last_close > 0 then
            snap.active_pct_change = (analysis_res.next_price - snap.last_close) / snap.last_close * 100.0;
        else
            snap.active_pct_change = %nan;
        end
        // Signal logic
        buy_thr = 0.5; sell_thr = -0.5;
        if argn(2) >= 7 & typeof(app_params) == "st" then
            if isfield(app_params, "buy") then buy_thr = app_params.buy; end
            if isfield(app_params, "sell") then sell_thr = app_params.sell; end
        end
        snap.buy_threshold = buy_thr;
        snap.sell_threshold = sell_thr;
        u2 = %nan;
        if isfield(analysis_res, "metrics") && isfield(analysis_res.metrics, "theil_u2") then u2 = analysis_res.metrics.theil_u2; end
        wf_ratio = %nan;
        if isfield(analysis_res, "wf_vs_naive") then wf_ratio = analysis_res.wf_vs_naive; end
        sig = generate_signal(snap.last_close, analysis_res.next_price, buy_thr, sell_thr, u2, wf_ratio);
        snap.active_signal = sig.action;

        // Prediction intervals
        snap.active_ci_lo = analysis_res.ci_lo;
        snap.active_ci_hi = analysis_res.ci_hi;
        snap.has_valid_ci = (~isnan(snap.active_ci_lo) & ~isnan(snap.active_ci_hi) & ..
                             ~isinf(snap.active_ci_lo) & ~isinf(snap.active_ci_hi) & ..
                             snap.active_ci_lo > 0 & snap.active_ci_hi > snap.active_ci_lo);
        if snap.has_valid_ci then
            snap.active_ci_width = snap.active_ci_hi - snap.active_ci_lo;
            if snap.last_close > 0 then
                snap.active_ci_width_pct = snap.active_ci_width / snap.last_close * 100.0;
            else
                snap.active_ci_width_pct = %nan;
            end
        else
            snap.active_ci_width = %nan;
            snap.active_ci_width_pct = %nan;
        end

        snap.interval_check = "not measured"; snap.interval_calibrated = %f;
        if isfield(analysis_res, "interval_calibrated") then
            snap.interval_calibrated = analysis_res.interval_calibrated;
            snap.interval_check = interval_check_text(analysis_res);
        end

        // Validation metrics
        m = analysis_res.metrics;
        snap.test_rmse = m.rmse;
        snap.test_mae = m.mae;
        snap.test_mape = m.mape;
        snap.test_r2 = m.r2;
        snap.dir_acc = m.dir_acc;
        if isfield(m, "theil_u") then snap.theil_u = m.theil_u; else snap.theil_u = %nan; end
        if isfield(m, "theil_u2") then
            snap.theil_u2_vs_naive = m.theil_u2;
        elseif isfield(m, "theil_u2_vs_naive") then
            snap.theil_u2_vs_naive = m.theil_u2_vs_naive;
        else
            snap.theil_u2_vs_naive = %nan;
        end
        if isfield(analysis_res, "split_cal") then
            snap.train_rows = analysis_res.split_cal;
        elseif isfield(analysis_res, "n_train") then
            snap.train_rows = analysis_res.n_train;
        else
            snap.train_rows = 0;
        end
        if isfield(analysis_res, "n_test") then
            snap.test_rows = analysis_res.n_test;
        elseif isfield(analysis_res, "y_pred") then
            snap.test_rows = size(analysis_res.y_pred, "*");
        else
            snap.test_rows = 0;
        end
    else
        snap.active_model_name = "None"; snap.active_model_type = "";
        snap.active_next_price = %nan; snap.active_pct_change = %nan;
        snap.active_signal = "NONE"; snap.buy_threshold = 0.5; snap.sell_threshold = -0.5;
        snap.active_ci_lo = %nan; snap.active_ci_hi = %nan; snap.has_valid_ci = %f; snap.interval_calibrated = %f;
        snap.active_ci_width = %nan; snap.active_ci_width_pct = %nan;
        snap.interval_check = "not measured";
        snap.test_rmse = %nan; snap.test_mae = %nan; snap.test_mape = %nan;
        snap.test_r2 = %nan; snap.dir_acc = %nan; snap.theil_u = %nan;
        snap.theil_u2_vs_naive = %nan; snap.train_rows = 0; snap.test_rows = 0;
    end

    // 3. Naive Baseline
    snap.has_naive = (typeof(naive_res) == "st" && isfield(naive_res, "next_price"));
    if snap.has_naive then
        snap.naive_next_price = naive_res.next_price;
        snap.naive_test_rmse = naive_res.metrics.rmse;
        snap.naive_test_mae = naive_res.metrics.mae;
    else
        snap.naive_next_price = %nan;
        snap.naive_test_rmse = %nan;
        snap.naive_test_mae = %nan;
    end

    // 4. Multi-Model Comparison & Disagreement
    snap.has_comparison = (typeof(cmp_res) == "st" && isfield(cmp_res, "results") && size(cmp_res.results) > 0);
    snap.wf_vs_naive = %nan;   // walk-forward error of the active model over the naive one
    if typeof(analysis_res) == "st" && isfield(analysis_res, "wf_vs_naive") then snap.wf_vs_naive = analysis_res.wf_vs_naive; end
    if snap.has_comparison then
        snap.n_models = size(cmp_res.labels, 1);
        snap.model_labels = cmp_res.labels;
        snap.model_keys = cmp_res.keys;
        f_vec = zeros(snap.n_models, 1) * %nan;
        rmse_vec = zeros(snap.n_models, 1) * %nan;
        mae_vec = zeros(snap.n_models, 1) * %nan;
        r2_vec = zeros(snap.n_models, 1) * %nan;
        dir_vec = zeros(snap.n_models, 1) * %nan;
        u2_vec = zeros(snap.n_models, 1) * %nan;
        wf_rmse_vec = zeros(snap.n_models, 1) * %nan;
        sigs = repmat("", snap.n_models, 1);

        for i = 1:snap.n_models
            r_item = cmp_res.results(i);
            f_vec(i) = r_item.next_price;
            m_item = r_item.metrics;
            rmse_vec(i) = m_item.rmse;
            mae_vec(i) = m_item.mae;
            r2_vec(i) = m_item.r2;
            dir_vec(i) = m_item.dir_acc;
            if isfield(m_item, "theil_u2") then
                u2_vec(i) = m_item.theil_u2;
            elseif isfield(m_item, "theil_u2_vs_naive") then
                u2_vec(i) = m_item.theil_u2_vs_naive;
            end
            if isfield(cmp_res, "M") & size(cmp_res.M, 2) >= 6 then
                wf_rmse_vec(i) = cmp_res.M(i, 6);
                if typeof(analysis_res) == "st" && isfield(analysis_res, "name") && analysis_res.name == r_item.name & wf_rmse_vec(1) > 1e-12 then
                    snap.wf_vs_naive = wf_rmse_vec(i) / wf_rmse_vec(1);
                end
            end
            if snap.has_data & snap.last_close > 0 then
                wf_ratio = %nan;
                if isfield(r_item, "wf_vs_naive") then wf_ratio = r_item.wf_vs_naive; end
                sig = generate_signal(snap.last_close, r_item.next_price, snap.buy_threshold, snap.sell_threshold, u2_vec(i), wf_ratio);
                sigs(i) = sig.action;
            end
        end

        snap.cmp_forecasts = f_vec;
        snap.cmp_rmses = rmse_vec;
        snap.cmp_maes = mae_vec;
        snap.cmp_r2s = r2_vec;
        snap.cmp_dir_accs = dir_vec;
        snap.cmp_u2s = u2_vec;
        snap.cmp_wf_rmses = wf_rmse_vec;
        snap.cmp_signals = sigs;

        // Disagreement calculations across candidate forecasting models (excluding Naive baseline)
        is_stat = ~isnan(f_vec);
        for i = 1:snap.n_models
            r_it = cmp_res.results(i);
            if isfield(r_it, "model_type") && convstr(stripblanks(string(r_it.model_type)), "u") == "NAIVE" then
                is_stat(i) = %f;
            end
        end
        valid_f = f_vec(is_stat);
        if size(valid_f, "*") == 0 then
            valid_f = f_vec(~isnan(f_vec));
        end
        if size(valid_f, "*") >= 2 then
            snap.min_forecast = min(valid_f);
            snap.max_forecast = max(valid_f);
            snap.mean_forecast = mean(valid_f);
            snap.spread_abs = snap.max_forecast - snap.min_forecast;
            if snap.mean_forecast > 0 then
                snap.spread_pct = (snap.spread_abs / snap.mean_forecast) * 100.0;
            else
                snap.spread_pct = 0.0;
            end
            snap.std_forecast = stdev(valid_f);

            // Consensus direction relative to current close
            n_up = 0; n_down = 0; n_flat = 0;
            for i = 1:size(valid_f, "*")
                if valid_f(i) > snap.last_close + 1e-4 then n_up = n_up + 1;
                elseif valid_f(i) < snap.last_close - 1e-4 then n_down = n_down + 1;
                else n_flat = n_flat + 1; end
            end
            snap.n_models_up = n_up;
            snap.n_models_down = n_down;
            snap.n_models_flat = n_flat;
            tot = size(valid_f, "*");
            if n_up == tot then
                snap.directional_consensus = "Strong Bullish Consensus (" + string(n_up) + "/" + string(tot) + " UP)";
            elseif n_down == tot then
                snap.directional_consensus = "Strong Bearish Consensus (" + string(n_down) + "/" + string(tot) + " DOWN)";
            elseif n_up > n_down & n_up >= round(tot / 2) then
                snap.directional_consensus = "Moderate Bullish Lean (" + string(n_up) + "/" + string(tot) + " UP)";
            elseif n_down > n_up & n_down >= round(tot / 2) then
                snap.directional_consensus = "Moderate Bearish Lean (" + string(n_down) + "/" + string(tot) + " DOWN)";
            else
                snap.directional_consensus = "Divergent / Split Consensus (" + string(n_up) + " UP, " + string(n_down) + " DOWN, " + string(n_flat) + " FLAT)";
            end
        else
            snap.min_forecast = %nan; snap.max_forecast = %nan; snap.mean_forecast = %nan;
            snap.spread_abs = 0.0; snap.spread_pct = 0.0; snap.std_forecast = 0.0;
            snap.n_models_up = 0; snap.n_models_down = 0; snap.n_models_flat = 0;
            snap.directional_consensus = "Single model only (no comparison spread)";
        end

        // Ranking details
        if isfield(cmp_res, "rank") && typeof(cmp_res.rank) == "st" then
            rk = cmp_res.rank;
            snap.best_model_idx = rk.best_idx;
            if rk.best_idx > 0 & rk.best_idx <= snap.n_models then
                snap.best_model_label = snap.model_labels(rk.best_idx);
                snap.best_model_rmse = snap.cmp_rmses(rk.best_idx);
            else
                snap.best_model_label = "None";
                snap.best_model_rmse = %nan;
            end
            // Check if naive baseline outperformed candidate models
            if rk.naive_rank_pos == 1 then
                snap.naive_beats_all = %t;
            else
                snap.naive_beats_all = %f;
            end
            snap.model_order = rk.order;
        else
            snap.best_model_idx = 0; snap.best_model_label = "None"; snap.best_model_rmse = %nan;
            snap.naive_beats_all = %f; snap.model_order = [];
        end
    else
        snap.n_models = 0; snap.model_labels = []; snap.model_keys = [];
        snap.cmp_forecasts = []; snap.cmp_rmses = []; snap.cmp_maes = [];
        snap.cmp_r2s = []; snap.cmp_dir_accs = []; snap.cmp_u2s = [];
        snap.cmp_wf_rmses = []; snap.cmp_signals = [];
        snap.min_forecast = %nan; snap.max_forecast = %nan; snap.mean_forecast = %nan;
        snap.spread_abs = 0.0; snap.spread_pct = 0.0; snap.std_forecast = 0.0;
        snap.n_models_up = 0; snap.n_models_down = 0; snap.n_models_flat = 0;
        snap.directional_consensus = "Not evaluated yet";
        snap.best_model_idx = 0; snap.best_model_label = "None"; snap.best_model_rmse = %nan;
        snap.naive_beats_all = %f; snap.model_order = [];
    end

    // 5. Walk-Forward Cross-Validation
    snap.has_wf = (typeof(wf_res) == "st" && isfield(wf_res, "mean_rmse"));
    if snap.has_wf then
        if isfield(wf_res, "n_used") then
            snap.wf_k = wf_res.n_used;
        elseif isfield(wf_res, "k") then
            snap.wf_k = wf_res.k;
        else
            snap.wf_k = 0;
        end
        snap.wf_mean_rmse = wf_res.mean_rmse;
        if isfield(wf_res, "rmse_std") then
            snap.wf_std_rmse = wf_res.rmse_std;
        elseif isfield(wf_res, "std_rmse") then
            snap.wf_std_rmse = wf_res.std_rmse;
        else
            snap.wf_std_rmse = zeros(wf_res.mean_rmse);
        end
    else
        snap.wf_k = 0; snap.wf_mean_rmse = []; snap.wf_std_rmse = [];
    end

    // 6. Backtest Simulation
    snap.has_bt = (typeof(bt_res) == "st" && isfield(bt_res, "strategy_return_pct"));
    if snap.has_bt then
        if isfield(bt_res, "starting_capital") then snap.initial_capital = bt_res.starting_capital;
        elseif isfield(bt_res, "initial_capital") then snap.initial_capital = bt_res.initial_capital;
        else snap.initial_capital = 100000; end

        if isfield(bt_res, "strategy_final") then snap.ending_capital = bt_res.strategy_final;
        elseif isfield(bt_res, "ending_capital") then snap.ending_capital = bt_res.ending_capital;
        else snap.ending_capital = %nan; end

        snap.strategy_return_pct = bt_res.strategy_return_pct;
        if isfield(bt_res, "buyhold_return_pct") then snap.buy_hold_return_pct = bt_res.buyhold_return_pct;
        elseif isfield(bt_res, "buy_hold_return_pct") then snap.buy_hold_return_pct = bt_res.buy_hold_return_pct;
        else snap.buy_hold_return_pct = %nan; end
        snap.excess_return_pct = snap.strategy_return_pct - snap.buy_hold_return_pct;

        if isfield(bt_res, "n_trades") then snap.total_trades = bt_res.n_trades;
        elseif isfield(bt_res, "total_trades") then snap.total_trades = bt_res.total_trades;
        else snap.total_trades = 0; end

        if isfield(bt_res, "win_rate_pct") then snap.win_rate_pct = bt_res.win_rate_pct; else snap.win_rate_pct = %nan; end
        if isfield(bt_res, "max_drawdown_pct") then snap.max_drawdown_pct = bt_res.max_drawdown_pct; else snap.max_drawdown_pct = %nan; end
        if isfield(bt_res, "sharpe_ratio") then snap.sharpe_ratio = bt_res.sharpe_ratio; else snap.sharpe_ratio = %nan; end
        if isfield(bt_res, "calmar_ratio") then snap.calmar_ratio = bt_res.calmar_ratio; else snap.calmar_ratio = %nan; end
        if isfield(bt_res, "profit_factor") then snap.profit_factor = bt_res.profit_factor; else snap.profit_factor = %nan; end
        if isfield(bt_res, "total_costs_paid") then snap.total_costs_paid = bt_res.total_costs_paid; else snap.total_costs_paid = %nan; end
        if isfield(bt_res, "transaction_cost_pct") then snap.transaction_cost_pct = bt_res.transaction_cost_pct; else snap.transaction_cost_pct = 0.1; end
        if isfield(bt_res, "slippage_pct") then snap.slippage_pct = bt_res.slippage_pct; else snap.slippage_pct = 0.05; end
    else
        snap.initial_capital = %nan; snap.ending_capital = %nan;
        snap.strategy_return_pct = %nan; snap.buy_hold_return_pct = %nan;
        snap.excess_return_pct = %nan; snap.total_trades = 0; snap.win_rate_pct = %nan;
        snap.max_drawdown_pct = %nan; snap.sharpe_ratio = %nan; snap.calmar_ratio = %nan;
        snap.profit_factor = %nan; snap.total_costs_paid = %nan;
        snap.transaction_cost_pct = %nan; snap.slippage_pct = %nan;
    end
endfunction
