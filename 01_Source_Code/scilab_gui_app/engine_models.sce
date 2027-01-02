// ============================================================================
// engine_models.sce -- error measures and the forecasting models
// Loaded by model_engine.sce; not meant to be run alone.
// ============================================================================

// ---------------------------------------------------------------------------
// 2. Shared metrics
// ---------------------------------------------------------------------------
function m = compute_metrics(y_true, y_pred, y_prev)
    // RMSE, MAE, MAPE, R^2, accuracy and directional accuracy for one test
    // window. y_prev (the close before each target) is optional; without it
    // dir_acc is NaN.
    // Directional accuracy: share of days whose predicted move sign matches
    // the actual move sign; days with zero actual move are excluded, and a
    // forecast that never moves from y_prev (e.g. naive) has no direction
    // skill to score, so it returns NaN.
    if argn(2) < 3 then y_prev = []; end
    y_true = y_true(:); y_pred = y_pred(:);
    residuals = y_true - y_pred;

    m = struct();
    m.n_eval = size(y_true, 1);
    m.rmse = sqrt(mean(residuals.^2));
    m.mae = mean(abs(residuals));

    mape_mask = abs(y_true) > 1e-8;      // zero actual price: % error undefined
    if or(mape_mask) then
        m.mape = mean(abs(residuals(mape_mask) ./ y_true(mape_mask))) * 100;
    else
        m.mape = %nan;
    end

    ss_res = sum(residuals.^2);
    ss_tot = sum((y_true - mean(y_true)).^2);
    if ss_tot > 1e-12 then
        m.r2 = 1 - ss_res / ss_tot;
    elseif ss_res < 1e-12 then
        m.r2 = 1;                         // constant target, matched exactly
    else
        m.r2 = %nan;                      // constant target: R^2 undefined
    end

    if isnan(m.mape) then
        m.accuracy_pct = %nan;
    else
        m.accuracy_pct = max(0, 100 - m.mape);
    end

    // Theil's Inequality Coefficient (U1): U = RMSE / (sqrt(mean(y_true^2)) + sqrt(mean(y_pred^2)))
    rms_true = sqrt(mean(y_true.^2));
    rms_pred = sqrt(mean(y_pred.^2));
    theil_denom = rms_true + rms_pred;
    if theil_denom > 1e-12 then
        m.theil_u = m.rmse / theil_denom;
    else
        m.theil_u = 0;
    end

    // Theil's U2 (relative to naive persistence): RMSE / RMSE_naive
    m.theil_u2 = %nan;
    if size(y_prev, "*") == size(y_true, "*") & size(y_true, "*") > 0 then
        y_prev_col = y_prev(:);
        rmse_naive = sqrt(mean((y_true - y_prev_col).^2));
        if rmse_naive > 1e-12 then
            m.theil_u2 = m.rmse / rmse_naive;
        elseif m.rmse < 1e-12 then
            m.theil_u2 = 1.0;
        elseif ~isnan(m.rmse) then
            m.theil_u2 = %inf;
        end
    end

    m.dir_acc = %nan;
    m.n_dir_scored = 0;
    if size(y_prev, "*") == size(y_true, "*") & size(y_true, "*") > 0 then
        y_prev = y_prev(:);
        act_move = y_true - y_prev;
        prd_move = y_pred - y_prev;
        scored = act_move <> 0;
        m.n_dir_scored = sum(scored);
        if or(scored) & ~and(prd_move == 0) then
            m.dir_acc = sum(sign(prd_move(scored)) == sign(act_move(scored))) / sum(scored) * 100;
        end
    end
endfunction


// ---------------------------------------------------------------------------
// 3a. Linear Regression (12 engineered features)
// ---------------------------------------------------------------------------
function feat = build_lr_features(data)
    // Features at row i use data up to day i only; target is close(i+1).
    // feat.row_idx(j) is the calendar row of feature row j (its target is
    // calendar row row_idx+1). feat.latest_raw is today's own feature row,
    // used for the next-day forecast.
    n = data.n;
    close = data.close;

    if n < 15 then
        error("build_lr_features: need at least 15 rows to build lag/MA10 features " + ..
              "(got " + string(n) + ").");
    end

    lag1 = [%nan; close(1:$-1)];
    lag2 = [%nan; %nan; close(1:$-2)];
    lag3 = [%nan; %nan; %nan; close(1:$-3)];

    ma5 = zeros(n, 1); ma10 = zeros(n, 1); vol5 = zeros(n, 1);
    for i = 5:n
        ma5(i) = mean(close(i-4:i));
        vol5(i) = stdev(close(i-4:i));
    end
    for i = 10:n
        ma10(i) = mean(close(i-9:i));
    end
    ma5(1:4) = %nan; vol5(1:4) = %nan; ma10(1:9) = %nan;

    return_1d = [%nan; (close(2:$) - close(1:$-1)) ./ close(1:$-1)];
    target = [close(2:$); %nan];   // row i's target is TOMORROW's close

    X_raw_all = [data.open, data.high, data.low, close, data.volume, ..
                 return_1d, ma5, ma10, vol5, lag1, lag2, lag3];
    valid_rows = and(~isnan(X_raw_all), "c") & ~isnan(target);

    feat = struct();
    feat.X_raw = X_raw_all(valid_rows, :);
    feat.y = target(valid_rows);
    feat.row_idx = matrix(find(valid_rows), -1, 1);
    feat.n_valid = size(feat.X_raw, 1);
    feat.feature_names = ["Open","High","Low","Close","Volume", ..
                           "Return_1d","MA_5","MA_10","Volatility_5","Lag_1","Lag_2","Lag_3"];

    // Today's row has no target (excluded above) but its features are known
    // and are exactly what the next-day forecast needs.
    if or(isnan(X_raw_all(n, :))) then
        error("build_lr_features: the most recent row is missing feature values " + ..
              "(need at least 15 rows before the newest one).");
    end
    feat.latest_raw = X_raw_all(n, :);

    if feat.n_valid < 20 then
        error("build_lr_features: only " + string(feat.n_valid) + " valid training rows " + ..
              "survive after dropping warm-up/NaN rows -- need at least 20. " + ..
              "Load a longer dataset.");
    end
endfunction


function beta = least_squares(X, y)
    // When one column is an exact combination of others, plain X \ y may give coefficients near 1e13 that depend on the
    // processor's rounding. Directions below 1e-10 of the largest are dropped; other data gives the same result as X \ y.
    beta = lsq(X, y, 1e-10);
endfunction


function model = fit_lr_at(feat, split_idx)
    // Least squares on standardized features; the first split_idx valid rows
    // train, the rest test. mu/sigma come from the training rows only.
    n_valid = feat.n_valid;
    if split_idx < 1 | split_idx >= n_valid then
        error("fit_linear_regression: train/test split leaves an empty side (" + ..
              string(split_idx) + " train / " + string(n_valid - split_idx) + ..
              " test rows) -- adjust the split slider.");
    end

    X_train_raw = feat.X_raw(1:split_idx, :);
    y_train = feat.y(1:split_idx);
    X_test_raw = feat.X_raw(split_idx+1:$, :);
    y_test = feat.y(split_idx+1:$);

    mu = mean(X_train_raw, "r");
    sigma = stdev(X_train_raw, "r");
    sigma(sigma == 0) = 1;

    n_train = split_idx; n_test = n_valid - split_idx;
    X_train = (X_train_raw - repmat(mu, n_train, 1)) ./ repmat(sigma, n_train, 1);
    X_test  = (X_test_raw  - repmat(mu, n_test, 1))  ./ repmat(sigma, n_test, 1);

    X_train_aug = [ones(n_train, 1), X_train];
    beta = least_squares(X_train_aug, y_train);

    model = struct();
    model.beta = beta; model.mu = mu; model.sigma = sigma;
    model.X_test = X_test; model.y_test = y_test;
    model.y_prev_test = X_test_raw(:, 4);          // Close column = previous close
    model.row_idx_test = feat.row_idx(split_idx+1:$);
    model.split_idx = split_idx;
    model.latest_raw = feat.latest_raw;

    train_pred = X_train_aug * beta;
    resid = y_train - train_pred;
    p_feat = size(X_train, 2);
    df = max(1, n_train - (p_feat + 1));
    s_unbiased = sqrt(sum(resid.^2) / df);
    model.train_residual_std = s_unbiased;
    model.df = df;

    XtX = X_train_aug' * X_train_aug;
    if rcond(XtX) > 1e-12 then
        model.XtX_inv = inv(XtX);
    else
        model.XtX_inv = pinv(XtX);
    end
endfunction


function model = fit_linear_regression(feat, split_ratio)
    model = fit_lr_at(feat, round(feat.n_valid * split_ratio));
endfunction


function ev = evaluate_model(model)
    // Test-window metrics for an LR (or any intercept+X_test) model.
    X_test_aug = [ones(size(model.X_test,1),1), model.X_test];
    y_pred = X_test_aug * model.beta;
    prev = [];
    if isfield(model, "y_prev_test") then prev = model.y_prev_test; end
    ev = compute_metrics(model.y_test, y_pred, prev);
    ev.y_pred = y_pred;
endfunction


function t_crit = student_t_crit(df, alpha)
    // Computes exact two-sided critical value t_{1 - alpha/2, df} using Scilab's built-in cdft.
    // Falls back defensively to conservative quantile table if df < 1 or if cdft fails.
    if argn(2) < 2 then alpha = 0.05; end
    df_safe = max(1, round(df));
    t_crit = 1.96;
    try
        p = 1 - alpha / 2;
        q = alpha / 2;
        [t_val] = cdft("T", df_safe, p, q);
        if ~isnan(t_val) & ~isinf(t_val) & t_val > 0 then
            t_crit = t_val;
        end
    catch
        if df_safe < 5 then t_crit = 2.57;
        elseif df_safe < 15 then t_crit = 2.15;
        elseif df_safe < 30 then t_crit = 2.05;
        else t_crit = 1.96;
        end
    end
endfunction


function [next_price, ci_low, ci_high] = predict_next_lr(model)
    // Tomorrow's close from today's own feature row, with an approximate 95% OLS
    // prediction interval (exact only under Gaussian errors with fixed predictors)
    // incorporating residual standard error and observation leverage.
    latest_scaled = (model.latest_raw - model.mu) ./ model.sigma;
    latest_aug = [1, latest_scaled];
    next_price = latest_aug * model.beta;

    h = 0;
    if isfield(model, "XtX_inv") then
        h = max(0, latest_aug * model.XtX_inv * latest_aug');
    end
    se_pred = model.train_residual_std * sqrt(1 + h);
    df_val = 30;
    if isfield(model, "df") then df_val = model.df; end
    t_crit = student_t_crit(df_val, 0.05);
    margin = t_crit * se_pred;
    ci_low = next_price - margin;
    ci_high = next_price + margin;
endfunction


// ---------------------------------------------------------------------------
// 3b. AR(p): linear autoregression on the last p closes, fit by least
// squares. NOT an LSTM and not a neural network.
// ---------------------------------------------------------------------------
function ar_req = ar_training_requirements(p)
    // Two-tier OLS bounds for AR(p): design matrix [1, close(t-1..t-p)] fits k = p + 1 parameters.
    // Tier 1 (mathematical feasibility): df = ar_train - (p + 1) >= 1 -> ar_train >= p + 2, split_cal >= 2*p + 2.
    // Tier 2 (statistical adequacy for CV/ranking): min_df_reliable = max(10, ceil(0.25*(p+1)))
    //   bounds Student-t tail inflation (<= 2.228 vs 12.71 at df=1), error variance CV, and leverage.
    if typeof(p) <> "constant" | size(p, "*") <> 1 then
        error("AR lookback (p) must be a whole number >= 2.");
    end
    if ~isreal(p) then
        error("AR lookback (p) must be a real whole number >= 2.");
    end
    if isnan(p) | isinf(p) | p <> round(p) | p < 2 then
        if ~isnan(p) & ~isinf(p) & p <> round(p) then
            p_str = msprintf("%.12g", p);
        else
            p_str = string(p);
        end
        error("AR lookback (p) must be a whole number >= 2 (got " + p_str + ").");
    end
    ar_req = struct();
    ar_req.p = p;
    ar_req.n_params = p + 1;
    ar_req.min_ar_samples = p + 2;
    ar_req.min_split_cal = 2 * p + 2;
    ar_req.min_df_reliable = max(10, ceil(0.25 * (p + 1)));
    ar_req.min_ar_reliable = ar_req.n_params + ar_req.min_df_reliable;
    ar_req.min_split_cal_reliable = p + ar_req.min_ar_reliable;
endfunction


function model = fit_ar_at(data, p, split_idx)
    // Sample i uses close(i..i+p-1) to predict close(i+p). The first
    // split_idx samples train; the price scaling range uses them only.
    close = data.close;
    n = data.n;

    ar_req = ar_training_requirements(p);
    if or(isnan(close)) | or(isinf(close)) then
        error("fit_ar_at: close prices contain NaN or Inf values.");
    end
    n_samples = n - p;
    if n_samples < 20 then
        error("fit_ar_model: only " + string(n_samples) + " samples available with a " + ..
              string(p) + "-day lookback on " + string(n) + " rows -- need at least 20. " + ..
              "Use a shorter lookback or a longer dataset.");
    end
    if split_idx < 1 | split_idx >= n_samples then
        error("fit_ar_model: train/test split leaves an empty side -- adjust the split slider.");
    end
    if split_idx < ar_req.min_ar_samples then
        error("fit_ar_at: AR(" + string(p) + ") requires at least " + string(ar_req.min_ar_samples) + ..
              " training sample(s) (" + string(ar_req.n_params) + " parameters + 1 dof; got " + ..
              string(split_idx) + ").");
    end

    X_raw = zeros(n_samples, p);
    y = zeros(n_samples, 1);
    for i = 1:n_samples
        X_raw(i, :) = close(i:i+p-1)';
        y(i) = close(i+p);
    end

    X_train_raw = X_raw(1:split_idx, :); y_train_raw = y(1:split_idx);
    X_test_raw  = X_raw(split_idx+1:$, :); y_test_raw  = y(split_idx+1:$);

    price_min = min([X_train_raw(:); y_train_raw]);
    price_max = max([X_train_raw(:); y_train_raw]);
    price_range = price_max - price_min;
    if price_range < 1e-8 then
        price_range = 1;   // all training prices identical
    end

    X_train = (X_train_raw - price_min) / price_range;
    y_train = (y_train_raw - price_min) / price_range;
    X_test  = (X_test_raw  - price_min) / price_range;
    y_test  = (y_test_raw  - price_min) / price_range;

    X_train_aug = [ones(size(X_train,1),1), X_train];
    beta = least_squares(X_train_aug, y_train);

    model = struct();
    model.beta = beta; model.p = p; model.split_idx = split_idx;
    model.price_min = price_min; model.price_max = price_min + price_range;
    model.X_test = X_test; model.y_test = y_test;
    model.y_prev_test = X_test_raw(:, p);          // last close in each window
    model.y_train_real = y_train_raw;

    latest_window = (close($-p+1:$)' - price_min) / price_range;
    model.X_scaled_last_row = latest_window;

    train_pred_scaled = X_train_aug * beta;
    resid_scaled = y_train - train_pred_scaled;
    n_tr = size(X_train, 1);
    df_ar = max(1, n_tr - (p + 1));
    s_scaled = sqrt(sum(resid_scaled.^2) / df_ar);
    model.train_residual_std = s_scaled * price_range;   // price units
    model.df = df_ar;

    // Numerical rank & adequacy diagnostics (N-1 / N-2)
    design_rank = rank(X_train_aug);
    model.design_rank = design_rank;
    model.is_rank_deficient = (design_rank < ar_req.n_params);
    scale_ref = max([1; abs(y_train_raw)]);
    model.is_degenerate_pi = model.is_rank_deficient | (model.train_residual_std <= 1e-10 * scale_ref);
    model.min_df_reliable = ar_req.min_df_reliable;
    model.is_statistically_reliable = (~model.is_rank_deficient) & (df_ar >= ar_req.min_df_reliable);

    XtX_ar = X_train_aug' * X_train_aug;
    if rcond(XtX_ar) > 1e-12 then
        model.XtX_inv = inv(XtX_ar);
    else
        model.XtX_inv = pinv(XtX_ar);
    end
endfunction


function model = fit_ar_model(data, p, split_ratio)
    n_samples = max(data.n - p, 0);
    model = fit_ar_at(data, p, round(n_samples * split_ratio));
endfunction


function ev = evaluate_ar_model(model)
    // Works in scaled space; metrics are computed in real price units.
    X_test_aug = [ones(size(model.X_test,1),1), model.X_test];
    y_pred_scaled = X_test_aug * model.beta;

    rng_p = model.price_max - model.price_min;
    y_test_real = model.y_test * rng_p + model.price_min;
    y_pred_real = y_pred_scaled * rng_p + model.price_min;

    ev = compute_metrics(y_test_real, y_pred_real, model.y_prev_test);
    ev.y_pred = y_pred_real;
    ev.y_test_real = y_test_real;
endfunction


function [next_price, ci_low, ci_high] = predict_next_ar(model)
    latest_aug = [1, model.X_scaled_last_row];
    next_price_scaled = latest_aug * model.beta;
    price_range = model.price_max - model.price_min;
    next_price = next_price_scaled * price_range + model.price_min;

    h = 0;
    if isfield(model, "XtX_inv") then
        h = max(0, latest_aug * model.XtX_inv * latest_aug');
    end
    se_pred = model.train_residual_std * sqrt(1 + h);
    df_val = 30;
    if isfield(model, "df") then df_val = model.df; end
    t_crit = student_t_crit(df_val, 0.05);
    margin = t_crit * se_pred;
    ci_low = next_price - margin;
    ci_high = next_price + margin;
endfunction


// ---------------------------------------------------------------------------
// 3c. Exponential smoothing (Holt's linear trend). alpha (level) and beta
// (trend) are fixed inputs, not fitted, so there is no parameter leakage.
// The state is ONE continuous recursion over the series: each forecast
// uses only earlier prices, and restarting cold at the train/test boundary
// would throw away the sequential memory that defines the model.
// ---------------------------------------------------------------------------
function [L, T, fcst] = holt_recursion(close, alpha, beta)
    // L, T: running level/trend (L(1), T(1) are seeds). fcst(1) = NaN;
    // fcst(t) = L(t-1) + T(t-1), the forecast of close(t) made BEFORE close(t)
    // updates the state.
    n = size(close, 1);
    L = zeros(n, 1); T = zeros(n, 1); fcst = zeros(n, 1) * %nan;
    L(1) = close(1);
    T(1) = close(2) - close(1);
    for t = 2:n
        fcst(t) = L(t-1) + T(t-1);
        L(t) = alpha * close(t) + (1 - alpha) * (L(t-1) + T(t-1));
        T(t) = beta * (L(t) - L(t-1)) + (1 - beta) * T(t-1);
    end
endfunction


function model = fit_es_at(data, split_idx, alpha, beta)
    if alpha <= 0 | alpha > 1 | beta < 0 | beta > 1 then
        error("fit_exponential_smoothing: alpha must be in (0,1] and beta in [0,1] " + ..
              "(got alpha=" + string(alpha) + ", beta=" + string(beta) + ").");
    end
    close = data.close;
    n = data.n;
    if n < 10 then
        error("fit_exponential_smoothing: need at least 10 rows (got " + string(n) + ").");
    end
    if split_idx < 2 | split_idx >= n then
        error("fit_exponential_smoothing: train/test split leaves an empty side -- " + ..
              "adjust the split slider.");
    end

    [L, T, fcst] = holt_recursion(close, alpha, beta);

    train_pred = fcst(2:split_idx);
    train_actual = close(2:split_idx);
    resid_es = train_actual - train_pred;
    df_es = max(1, size(resid_es, 1) - 2);

    model = struct();
    model.alpha = alpha; model.beta = beta;
    model.split_idx = split_idx; model.n = n;
    model.y_test = close(split_idx+1:n);
    model.y_pred = fcst(split_idx+1:n);
    model.y_prev_test = close(split_idx:n-1);
    model.train_residual_std = sqrt(sum(resid_es.^2) / df_es);
    model.df = df_es;
    model.final_level = L(n); model.final_trend = T(n);
endfunction


function model = fit_exponential_smoothing(data, split_ratio, alpha, beta)
    model = fit_es_at(data, round(data.n * split_ratio), alpha, beta);
endfunction


function ev = evaluate_es_model(model)
    ev = compute_metrics(model.y_test, model.y_pred, model.y_prev_test);
    ev.y_pred = model.y_pred;
endfunction


function [next_price, ci_low, ci_high] = predict_next_es(model)
    // Level + trend are already up to date through today.
    next_price = model.final_level + model.final_trend;
    margin = 1.96 * model.train_residual_std;
    ci_low = next_price - margin;
    ci_high = next_price + margin;
endfunction


// ---------------------------------------------------------------------------
// 3d. Ridge Regression (L2-Regularized Technical & Return Model)
// ---------------------------------------------------------------------------

function feat = build_ridge_features(data)
    // Features at calendar row i use data up to day i only; target is close(i+1).
    // feat.row_idx(j) is the calendar row of feature row j (target is close(row_idx+1)).
    // feat.latest_raw is today's own feature row (calendar row n), used for next-day forecast.
    n = data.n;
    close = data.close;
    high_p = data.high;
    low_p = data.low;
    vol = data.volume;

    MIN_HISTORY = 15;
    if n < MIN_HISTORY then
        error("build_ridge_features: need at least " + string(MIN_HISTORY) + ..
              " rows to construct regularized technical & return features (got " + string(n) + ").");
    end

    // 1. Returns over multiple horizons (momentum / mean-reversion)
    ret_1d = [%nan; (close(2:$) - close(1:$-1)) ./ max(close(1:$-1), 1e-6)];
    ret_3d = zeros(n, 1) * %nan;
    ret_5d = zeros(n, 1) * %nan;
    for i = 4:n
        ret_3d(i) = (close(i) - close(i-3)) / max(close(i-3), 1e-6);
    end
    for i = 6:n
        ret_5d(i) = (close(i) - close(i-5)) / max(close(i-5), 1e-6);
    end

    // 2. Moving averages & price oscillators (5-day and 10-day)
    ma5 = zeros(n, 1) * %nan;
    ma10 = zeros(n, 1) * %nan;
    osc_ma5 = zeros(n, 1) * %nan;
    osc_ma10 = zeros(n, 1) * %nan;
    for i = 5:n
        m5 = mean(close(i-4:i));
        ma5(i) = m5;
        if m5 > 1e-8 then osc_ma5(i) = (close(i) - m5) / m5; end
    end
    for i = 10:n
        m10 = mean(close(i-9:i));
        ma10(i) = m10;
        if m10 > 1e-8 then osc_ma10(i) = (close(i) - m10) / m10; end
    end

    // 3. Normalized Parkinson intraday range & close position
    hl_range = (high_p - low_p) ./ max(close, 1e-6);
    intraday_pos = (close - low_p) ./ max(high_p - low_p, 1e-6);

    // 4. Volume ratio to 10-day volume average
    vol_ratio = zeros(n, 1) * %nan;
    for i = 10:n
        v_mean = mean(vol(i-9:i));
        if v_mean > 1e-8 then
            vol_ratio(i) = vol(i) / v_mean;
        else
            vol_ratio(i) = 1.0;
        end
    end

    // 5. Short price lags (autoregressive components)
    lag1 = [%nan; close(1:$-1)];
    lag2 = [%nan; %nan; close(1:$-2)];
    lag3 = [%nan; %nan; %nan; close(1:$-3)];

    // 6. Rolling volatility (5-day standard deviation)
    volat5 = zeros(n, 1) * %nan;
    for i = 5:n
        volat5(i) = stdev(close(i-4:i));
    end

    // Target is tomorrow's close price: close(i+1)
    target = [close(2:$); %nan];

    // Combine features: 13 engineered features
    X_raw_all = [close, ret_1d, ret_3d, ret_5d, osc_ma5, osc_ma10, ..
                 hl_range, intraday_pos, vol_ratio, lag1, lag2, lag3, volat5];

    valid_rows = and(~isnan(X_raw_all), "c") & ~isnan(target);

    feat = struct();
    feat.X_raw = X_raw_all(valid_rows, :);
    feat.y = target(valid_rows);
    feat.row_idx = matrix(find(valid_rows), -1, 1);
    feat.n_valid = size(feat.X_raw, 1);
    feat.feature_names = ["Close", "Return_1d", "Return_3d", "Return_5d", ..
                          "Osc_MA5", "Osc_MA10", "HL_Range", "Intraday_Pos", ..
                          "Vol_Ratio10", "Lag_1", "Lag_2", "Lag_3", "Volat_5"];

    // Today's row (row n) for next-day forecast
    if or(isnan(X_raw_all(n, :))) then
        error("build_ridge_features: the most recent row is missing feature values (need >= 15 rows).");
    end
    feat.latest_raw = X_raw_all(n, :);

    if feat.n_valid < 20 then
        error("build_ridge_features: only " + string(feat.n_valid) + " valid rows survive after warmup -- need >= 20. Load a longer dataset.");
    end
endfunction


function model = fit_ridge_at(feat, split_idx, lambda_val)
    // Ridge regression (L2 regularization) on standardized features.
    // The first split_idx valid rows train; the rest test.
    // mu and sigma are computed STRICTLY from training rows (zero future leakage).
    // The penalty lambda_val shrinks coefficients toward zero to eliminate multicollinearity.
    if argn(2) < 3 then lambda_val = 1.0; end
    if lambda_val <= 0 then lambda_val = 1e-4; end

    n_valid = feat.n_valid;
    if split_idx < 1 | split_idx >= n_valid then
        error("fit_ridge_regression: train/test split leaves an empty side (" + ..
              string(split_idx) + " train / " + string(n_valid - split_idx) + ..
              " test rows) -- adjust the split slider.");
    end

    X_train_raw = feat.X_raw(1:split_idx, :);
    y_train = feat.y(1:split_idx);
    X_test_raw = feat.X_raw(split_idx+1:$, :);
    y_test = feat.y(split_idx+1:$);

    mu = mean(X_train_raw, "r");
    sigma = stdev(X_train_raw, "r");
    sigma(sigma == 0) = 1;

    n_train = split_idx; n_test = n_valid - split_idx;
    X_train = (X_train_raw - repmat(mu, n_train, 1)) ./ repmat(sigma, n_train, 1);
    X_test  = (X_test_raw  - repmat(mu, n_test, 1))  ./ repmat(sigma, n_test, 1);

    // Augmented matrix with intercept
    X_train_aug = [ones(n_train, 1), X_train];
    p_feat = size(X_train, 2);

    // Regularization penalty matrix: unpenalized intercept, penalty lambda on features
    I_reg = diag([0; ones(p_feat, 1) * lambda_val]);

    XtX = X_train_aug' * X_train_aug;
    XtX_reg = XtX + I_reg;

    // Solve (X'X + lambda*I_reg) \ (X' * y)
    beta = XtX_reg \ (X_train_aug' * y_train);

    model = struct();
    model.beta = beta; model.mu = mu; model.sigma = sigma;
    model.lambda = lambda_val;
    model.X_test = X_test; model.y_test = y_test;
    model.y_prev_test = X_test_raw(:, 1);   // Column 1 is Close (previous close)
    model.row_idx_test = feat.row_idx(split_idx+1:$);
    model.split_idx = split_idx;
    model.latest_raw = feat.latest_raw;

    // Training residuals and effective degrees of freedom
    train_pred = X_train_aug * beta;
    resid = y_train - train_pred;

    if rcond(XtX_reg) > 1e-12 then
        XtX_reg_inv = inv(XtX_reg);
    else
        XtX_reg_inv = pinv(XtX_reg);
    end
    model.XtX_reg_inv = XtX_reg_inv;
    model.XtX = XtX;

    // Effective degrees of freedom: df_eff = n - tr(2*H - H*H')
    // tr(H) = tr(X' * X * inv(X'X + lambda*I))
    M_hat = XtX * XtX_reg_inv;
    tr_H = sum(diag(M_hat));
    tr_HH = sum(diag(M_hat * M_hat));
    df_eff = max(1, n_train - (2 * tr_H - tr_HH));
    s_unbiased = sqrt(sum(resid.^2) / df_eff);

    model.train_residual_std = s_unbiased;
    model.df = df_eff;
    model.effective_p = tr_H;
endfunction


function model = fit_ridge_regression(feat, split_ratio, lambda_val)
    if argn(2) < 3 then lambda_val = 1.0; end
    model = fit_ridge_at(feat, round(feat.n_valid * split_ratio), lambda_val);
endfunction


function ev = evaluate_ridge_model(model)
    X_test_aug = [ones(size(model.X_test, 1), 1), model.X_test];
    y_pred = X_test_aug * model.beta;
    prev = [];
    if isfield(model, "y_prev_test") then prev = model.y_prev_test; end
    ev = compute_metrics(model.y_test, y_pred, prev);
    ev.y_pred = y_pred;
endfunction


function [next_price, ci_low, ci_high] = predict_next_ridge(model)
    // Tomorrow's close from today's feature row, with an approximate 95% Ridge prediction interval
    // (incorporating residual standard error, regularization shrinkage, and observation leverage).
    latest_scaled = (model.latest_raw - model.mu) ./ model.sigma;
    latest_aug = [1, latest_scaled];
    next_price = latest_aug * model.beta;

    // Ridge leverage for observation x*:
    // h* = x* * inv(X'X + lambda*I) * X'X * inv(X'X + lambda*I) * x*'
    h = 0;
    if isfield(model, "XtX_reg_inv") & isfield(model, "XtX") then
        h = max(0, latest_aug * model.XtX_reg_inv * model.XtX * model.XtX_reg_inv * latest_aug');
    end
    se_pred = model.train_residual_std * sqrt(1 + h);
    df_val = 30;
    if isfield(model, "df") then df_val = model.df; end
    t_crit = student_t_crit(df_val, 0.05);
    margin = t_crit * se_pred;
    ci_low = next_price - margin;
    ci_high = next_price + margin;
endfunction
