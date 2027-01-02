// ============================================================================
// engine_backtest.sce -- buy and sell signals and the backtest
// Loaded by model_engine.sce; not meant to be run alone.
// ============================================================================

// ---------------------------------------------------------------------------
// 6. Signals and backtest
// ---------------------------------------------------------------------------
function signal = generate_signal(current_price, predicted_price, buy_threshold, sell_threshold, theil_u2, wf_vs_naive)
    // BUY / SELL / HOLD from the predicted % change. SELL means "exit a long
    // position": the app never shorts. Optional theil_u2 = the model's test RMSE
    // over the naive one: when supplied, non-finite/NaN or >= 1 suppresses the
    // signal (fail-closed when skill vs naive is not proven < 1). Optional wf_vs_naive
    // = the same ratio in walk-forward validation, with the same rule. On 1,200
    // random walks of 120 days the first check alone gave a BUY or SELL on 16%, both on 1.4%.
    has_u2 = (argn(2) >= 5);
    if ~has_u2 then theil_u2 = %nan; end
    has_wf = (argn(2) >= 6);
    if ~has_wf then wf_vs_naive = %nan; end
    if isnan(current_price) | isinf(current_price) | current_price <= 0 | isnan(predicted_price) | isinf(predicted_price) then
        pct_change = %nan;
        action = "NO SIGNAL";
    else
        pct_change = (predicted_price - current_price) / current_price * 100;
        if (has_u2 & (isnan(theil_u2) | theil_u2 >= 1)) | (has_wf & (isnan(wf_vs_naive) | wf_vs_naive >= 1)) then
            action = "NO SIGNAL";
        elseif pct_change >= buy_threshold then
            action = "BUY";
        elseif pct_change <= sell_threshold then
            action = "SELL";
        else
            action = "HOLD";
        end
    end
    signal = struct();
    signal.action = action;
    signal.pct_change = pct_change;
    signal.current_price = current_price;
    signal.predicted_price = predicted_price;
    signal.buy_thr = buy_threshold;
    signal.sell_thr = sell_threshold;
endfunction


function ma = moving_average(series, window, history)
    // Trailing moving average of `series`. Optional `history` (values just
    // before series) fills the first window-1 points instead of leaving NaN.
    if argn(2) < 3 then
        history = [];
    end
    n = size(series, 1);
    ma = zeros(n, 1) * %nan;
    combined = [history; series];
    offset = size(history, 1);
    for i = 1:n
        w_end = offset + i;
        w_start = w_end - window + 1;
        if w_start >= 1 then
            ma(i) = mean(combined(w_start:w_end));
        end
    end
endfunction


function st = equity_stats(values)
    // Max drawdown %, annualized volatility % and Sharpe (rf = 0) for an
    // equity curve; 252 bars per year.
    n = size(values, 1);
    peak = values(1); max_dd = 0;
    for i = 1:n
        if values(i) > peak then peak = values(i); end
        dd = (peak - values(i)) / peak * 100;
        if dd > max_dd then max_dd = dd; end
    end
    dr = zeros(max(n-1, 0), 1);
    for i = 2:n
        dr(i-1) = (values(i) - values(i-1)) / values(i-1);
    end
    st = struct();
    st.max_drawdown_pct = max_dd;
    st.volatility_pct = %nan; st.sharpe = %nan;
    if size(dr, 1) >= 2 then
        s = stdev(dr);
        st.volatility_pct = s * sqrt(252) * 100;
        if s > 1e-12 then st.sharpe = mean(dr) / s * sqrt(252); end
    end
    st.daily_returns = dr;
endfunction


function bt = run_backtest(y_actual, y_pred, buy_threshold, sell_threshold, starting_capital, ..
                            transaction_cost_pct, slippage_pct)
    // Long-only, all-in/all-out simulation over the evaluation window.
    // y_pred(i) is the forecast of y_actual(i) made with data through i-1.
    //
    // Timing: the forecast of day i trades at the close of day i-1 and earns
    // day i's return, the period it predicts. Only y_pred(i) and closes up to
    // i-1 decide, never y_actual(i). position(i) = 1 if that return was earned.
    // shortcut: assumes a fill at the same close the forecast uses; needs open
    // prices in the result struct to trade at the next open instead.
    //
    // Costs: (transaction_cost_pct + slippage_pct)/100 of portfolio value is
    // deducted on every executed BUY and SELL. Buy & hold is invested from
    // the first day and pays one entry cost. Percent inputs, default 0.
    if argn(2) < 7 then slippage_pct = 0; end
    if argn(2) < 6 then transaction_cost_pct = 0; end

    // A NaN/non-positive price would corrupt the whole multiplicative chain.
    // A NaN y_pred is harmless (fails both thresholds -> HOLD).
    if isnan(starting_capital) | isinf(starting_capital) | starting_capital <= 0 then
        error("run_backtest: starting_capital must be finite and positive.");
    end
    if or(isnan(y_actual)) | or(isinf(y_actual)) | or(y_actual <= 0) then
        error("run_backtest: y_actual contains a NaN, Inf, or non-positive price -- clean the data " + ..
              "(e.g. via load_dataset()) before backtesting.");
    end

    cost_frac = (transaction_cost_pct + slippage_pct) / 100;

    n = size(y_actual, 1);
    if n < 1 then
        error("run_backtest: y_actual must be non-empty.");
    end
    // Note: n == 1 returns starting_capital unchanged with zero trades (see test 7d).
    strategy_value = zeros(n, 1);
    buyhold_value = zeros(n, 1);
    position = zeros(n, 1);
    in_position = %f;
    n_trades = 0;
    entry_price = %nan; entry_idx = 0;
    trade_gross = []; trade_net = []; trade_entry = []; trade_exit = [];
    total_costs_paid = 0;

    strategy_value(1) = starting_capital;
    buyhold_value(1) = starting_capital * (1 - cost_frac);

    for i = 2:n
        prev_price = y_actual(i-1);
        pct = (y_pred(i) - prev_price) / prev_price * 100;
        if pct >= buy_threshold & ~in_position then
            cost_amt = strategy_value(i-1) * cost_frac;
            strategy_value(i-1) = strategy_value(i-1) - cost_amt;
            total_costs_paid = total_costs_paid + cost_amt;
            in_position = %t;
            n_trades = n_trades + 1;
            entry_price = prev_price; entry_idx = i - 1;
        elseif pct <= sell_threshold & in_position then
            cost_amt = strategy_value(i-1) * cost_frac;
            strategy_value(i-1) = strategy_value(i-1) - cost_amt;
            total_costs_paid = total_costs_paid + cost_amt;
            in_position = %f;
            n_trades = n_trades + 1;
            g = (prev_price - entry_price) / entry_price;
            trade_gross = [trade_gross; g];
            trade_net = [trade_net; (1 + g) * (1 - cost_frac)^2 - 1];   // entry + exit cost
            trade_entry = [trade_entry; entry_idx]; trade_exit = [trade_exit; i - 1];
        end

        day_factor = y_actual(i) / prev_price;
        buyhold_value(i) = buyhold_value(i-1) * day_factor;
        strategy_value(i) = strategy_value(i-1);
        if in_position then
            strategy_value(i) = strategy_value(i) * day_factor;
            position(i) = 1;
        end
    end

    s_stats = equity_stats(strategy_value);
    b_stats = equity_stats(buyhold_value);

    n_completed = size(trade_net, 1);
    n_wins = 0; n_losses = 0;
    if n_completed > 0 then
        n_wins = sum(trade_net > 0); n_losses = sum(trade_net < 0);
        win_rate_pct = n_wins / n_completed * 100;
    else
        win_rate_pct = %nan;
    end

    n_days = max(n - 1, 0);
    ann_s = %nan; ann_b = %nan;
    if n_days >= 30 then          // shorter windows are too noisy to annualize
        yrs = n_days / 252;
        if strategy_value($) > 0 then
            ann_s = ((strategy_value($) / starting_capital)^(1/yrs) - 1) * 100;
        end
        if buyhold_value($) > 0 then
            ann_b = ((buyhold_value($) / starting_capital)^(1/yrs) - 1) * 100;
        end
    end

    buyhold_costs_paid = starting_capital * cost_frac;
    exposure_pct = 0;
    if n > 1 then
        exposure_pct = sum(position(2:$) == 1) / (n - 1) * 100;
    end

    calmar_s = %nan; calmar_b = %nan;
    if ~isnan(ann_s) & s_stats.max_drawdown_pct > 1e-4 then
        calmar_s = ann_s / s_stats.max_drawdown_pct;
    end
    if ~isnan(ann_b) & b_stats.max_drawdown_pct > 1e-4 then
        calmar_b = ann_b / b_stats.max_drawdown_pct;
    end

    profit_factor = %nan;
    if n_completed > 0 then
        gains = sum(trade_net(trade_net > 0));
        losses = abs(sum(trade_net(trade_net < 0)));
        if losses > 1e-8 then
            profit_factor = gains / losses;
        end
        // Undefined (%nan) when there are no losing trades (never report a magic sentinel like 999.9).
    end

    bt = struct();
    bt.starting_capital = starting_capital;
    bt.strategy_value = strategy_value;
    bt.buyhold_value = buyhold_value;
    bt.position = position;
    bt.n_trades = n_trades;
    bt.strategy_final = strategy_value($);
    bt.buyhold_final = buyhold_value($);
    bt.strategy_return_pct = (strategy_value($) - starting_capital) / starting_capital * 100;
    bt.buyhold_return_pct = (buyhold_value($) - starting_capital) / starting_capital * 100;
    bt.annualized_return_pct = ann_s;
    bt.buyhold_annualized_pct = ann_b;
    bt.max_drawdown_pct = s_stats.max_drawdown_pct;
    bt.buyhold_max_drawdown_pct = b_stats.max_drawdown_pct;
    bt.sharpe_ratio = s_stats.sharpe;
    bt.buyhold_sharpe = b_stats.sharpe;
    bt.volatility_pct_annualized = s_stats.volatility_pct;
    bt.buyhold_volatility_pct = b_stats.volatility_pct;
    bt.win_rate_pct = win_rate_pct;
    bt.n_completed_trades = n_completed;
    bt.n_wins = n_wins; bt.n_losses = n_losses;
    bt.n_breakeven = n_completed - n_wins - n_losses;
    bt.open_position_at_end = in_position;
    bt.trade_gross = trade_gross; bt.trade_net = trade_net;
    bt.trade_entry = trade_entry; bt.trade_exit = trade_exit;
    bt.transaction_cost_pct = transaction_cost_pct;
    bt.slippage_pct = slippage_pct;
    bt.buy_threshold = buy_threshold; bt.sell_threshold = sell_threshold;
    bt.n_days = n_days;
    bt.exposure_pct = exposure_pct;
    bt.total_costs_paid = total_costs_paid;
    bt.buyhold_costs_paid = buyhold_costs_paid;
    bt.calmar_ratio = calmar_s;
    bt.buyhold_calmar = calmar_b;
    bt.profit_factor = profit_factor;
endfunction
