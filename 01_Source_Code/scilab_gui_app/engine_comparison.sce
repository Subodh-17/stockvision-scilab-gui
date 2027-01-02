// ============================================================================
// engine_comparison.sce -- running, comparing and ranking the models, walk-forward validation
// Loaded by model_engine.sce; not meant to be run alone.
// ============================================================================

// ---------------------------------------------------------------------------
// 4. Common-window runner, comparison and ranking
// ---------------------------------------------------------------------------
function r = run_model(data, model_type, split_cal, ar_lookback, es_alpha, es_beta, ridge_lambda)
    // Fits one model on calendar rows 1..split_cal and evaluates it on the
    // common test window split_cal+1..n. model_type: "LR","AR","ES","RIDGE","NAIVE".
    // The test window is identical for every model type.
    if argn(2) < 7 then ridge_lambda = 1.0; end
    n = data.n; close = data.close;
    MIN_TEST = 5; MIN_TRAIN_SAMPLES = 20;

    if model_type == "AR" then
        ar_req = ar_training_requirements(ar_lookback);
        if or(isnan(close)) | or(isinf(close)) then
            error("AR(" + string(ar_lookback) + "): close prices contain NaN or Inf values.");
        end
        min_rows_ar = max(ar_req.min_split_cal + MIN_TEST, ar_lookback + 20);
        if n < min_rows_ar then
            max_lb_ar = min(floor((n - MIN_TEST - 2) / 2), n - 20);
            hint_lb = "";
            if max_lb_ar >= 2 then
                hint_lb = " (max lookback for " + string(n) + " rows is " + string(max_lb_ar) + ")";
            end
            error("AR(" + string(ar_lookback) + "): impossible on " + string(n) + " row(s) -- needs at least " + ..
                  string(min_rows_ar) + " rows for >= " + string(ar_req.min_ar_samples) + " training sample(s) (" + ..
                  string(ar_req.n_params) + " parameters + 1 dof) and >= " + string(MIN_TEST) + ..
                  " test rows. Lower AR lookback" + hint_lb + " or load more rows.");
        end
    end

    if split_cal < 1 | split_cal >= n then
        error("run_model: split leaves an empty train or test side (" + string(split_cal) + ..
              " / " + string(n) + " rows).");
    end
    if n - split_cal < MIN_TEST then
        error("run_model: test window has only " + string(n - split_cal) + " rows -- need at " + ..
              "least " + string(MIN_TEST) + ". Lower the train share.");
    end

    r = struct();
    r.model_type = model_type;
    r.split_cal = split_cal;
    r.test_idx = (split_cal+1:n)';
    r.ma_history = close(1:split_cal);

    if model_type == "LR" then
        feat = build_lr_features(data);
        split_idx = sum(feat.row_idx + 1 <= split_cal);   // targets inside the training window
        if split_idx < MIN_TRAIN_SAMPLES then
            error("Linear Regression: only " + string(split_idx) + " training samples after the " + ..
                  "10-row feature warm-up -- need at least " + string(MIN_TRAIN_SAMPLES) + ..
                  ". Raise the train share or load more rows.");
        end
        model = fit_lr_at(feat, split_idx);
        if or(model.row_idx_test + 1 <> r.test_idx) then
            error("run_model: internal test-window misalignment for LR.");
        end
        ev = evaluate_model(model);
        [np, lo, hi] = predict_next_lr(model);
        y_true = model.y_test; y_prev = model.y_prev_test;
        r.name = "Linear Regression"; r.label = "LR";
        r.n_train = split_idx;

    elseif model_type == "AR" then
        ar_train = split_cal - ar_lookback;
        if ar_train < ar_req.min_ar_samples then
            min_pct = ceil(100 * ar_req.min_split_cal / n);
            share_hint = "Raise the train share, ";
            if min_pct > 95 then
                share_hint = "Train split >= " + string(min_pct) + "% exceeds GUI 95% slider cap; ";
            end
            error("AR(" + string(ar_lookback) + "): only " + string(ar_train) + " training sample(s) " + ..
                  "for " + string(ar_req.n_params) + " parameters -- need at least " + string(ar_req.min_ar_samples) + ..
                  " (" + string(ar_req.min_split_cal) + " training rows, >= " + string(min_pct) + ..
                  "% train share). " + share_hint + "lower AR lookback, or load more rows.");
        end
        model = fit_ar_at(data, ar_lookback, ar_train);
        ev = evaluate_ar_model(model);
        [np, lo, hi] = predict_next_ar(model);
        y_true = ev.y_test_real; y_prev = model.y_prev_test;
        r.name = "AR(" + string(ar_lookback) + ")"; r.label = "AR";
        r.n_train = model.split_idx;
        r.is_rank_deficient = model.is_rank_deficient;
        r.is_degenerate_pi = model.is_degenerate_pi;
        r.min_df_reliable = model.min_df_reliable;
        r.is_statistically_reliable = model.is_statistically_reliable;

    elseif model_type == "ES" then
        model = fit_es_at(data, split_cal, es_alpha, es_beta);
        ev = evaluate_es_model(model);
        [np, lo, hi] = predict_next_es(model);
        y_true = model.y_test; y_prev = model.y_prev_test;
        r.name = "Exp. Smoothing (a=" + string(es_alpha) + ", b=" + string(es_beta) + ")";
        r.label = "ES";
        r.n_train = split_cal;    // rows that build the smoothing state

    elseif model_type == "RIDGE" then
        feat = build_ridge_features(data);
        split_idx = sum(feat.row_idx + 1 <= split_cal);
        if split_idx < MIN_TRAIN_SAMPLES then
            error("Ridge Regression: only " + string(split_idx) + " training samples after warmup -- " + ..
                  "need at least " + string(MIN_TRAIN_SAMPLES) + ". Raise the train share or load more rows.");
        end
        model = fit_ridge_at(feat, split_idx, ridge_lambda);
        if or(model.row_idx_test + 1 <> r.test_idx) then
            error("run_model: internal test-window misalignment for Ridge.");
        end
        ev = evaluate_ridge_model(model);
        [np, lo, hi] = predict_next_ridge(model);
        y_true = model.y_test; y_prev = model.y_prev_test;
        r.name = "Ridge Regression (L2)"; r.label = "Ridge";
        r.n_train = split_idx;

    elseif model_type == "NAIVE" then
        // Tomorrow = today's close. No fitted parameters.
        if split_cal < 3 then error("run_model: naive baseline needs >= 3 training rows."); end
        y_true = close(split_cal+1:n); y_prev = close(split_cal:n-1);
        ev = compute_metrics(y_true, y_prev, y_prev);
        ev.y_pred = y_prev;
        np = close(n);
        sd = stdev(close(2:split_cal) - close(1:split_cal-1));
        lo = np - 1.96 * sd; hi = np + 1.96 * sd;
        model = struct();
        r.name = "Naive last-value"; r.label = "Naive";
        r.n_train = split_cal;
    else
        error("run_model: unknown model type [" + model_type + "].");
    end

    if size(y_true, 1) <> n - split_cal then
        error("run_model: test window length mismatch for " + model_type + ".");
    end

    if ~isfield(r, "is_rank_deficient") then r.is_rank_deficient = %f; end
    if ~isfield(r, "is_degenerate_pi") then r.is_degenerate_pi = %f; end
    if ~isfield(r, "min_df_reliable") then r.min_df_reliable = 0; end
    if ~isfield(r, "is_statistically_reliable") then r.is_statistically_reliable = %t; end
    r.model = model; r.metrics = ev;
    r.y_true = y_true(:); r.y_pred = ev.y_pred(:); r.y_prev = y_prev(:);
    r.n_test = size(y_true, 1);
    // Training errors understate real forecast errors, so the width comes from the test-window errors.
    iv = calibrated_interval(r.y_true - r.y_pred, (hi - lo) / 2);
    r.interval_calibrated = iv.calibrated;
    r.interval_check_hits = iv.check_hits; r.interval_check_days = iv.check_days;
    r.next_price = np; r.ci_lo = np - iv.half; r.ci_hi = np + iv.half;
    r.interval_low = r.ci_lo; r.interval_high = r.ci_hi;
endfunction


function iv = calibrated_interval(errors, fitted_half)
    // Half-width of a 95% range from past forecast errors on rows the model was not fitted on: the
    // ceil(0.95*(m+1))-th smallest absolute error (split conformal). That rank needs m >= 19; with
    // fewer errors the wider of the fitted width and the largest error is kept, uncalibrated.
    // check_hits/check_days: each later day judged with the width its earlier days alone would give.
    e = abs(errors(:));
    e = e(~isnan(e) & ~isinf(e));
    m = size(e, "*"); MIN_ERRORS = 19;
    base = fitted_half;
    if isnan(base) | isinf(base) then base = 0; end
    if m == 0 then
        fallback = base;
    else
        fallback = max([base; e]);
    end
    iv = struct("half", fallback, "calibrated", m >= MIN_ERRORS, "check_hits", 0, "check_days", 0);
    if ~iv.calibrated then return; end
    for j = MIN_ERRORS+1:m+1
        past = gsort(e(1:j-1), "g", "i");
        half = past(ceil(0.95 * j - 1e-9));
        if j <= m then iv.check_hits = iv.check_hits + bool2s(e(j) <= half); end
    end
    iv.half = half; iv.check_days = m - MIN_ERRORS;
endfunction


function s = interval_check_text(r)
    // How often the range held, or why that is unknown.
    if ~r.interval_calibrated then
        s = "not measured (too few test days)";
    elseif r.interval_check_days == 0 then
        s = "not measured (no test day left to check)";
    else
        s = "held " + string(r.interval_check_hits) + " of " + string(r.interval_check_days) + " later test days (" + ..
            fmt_pct(100 * r.interval_check_hits / r.interval_check_days, 0) + ")";
    end
endfunction


function rk = rank_models(M, labels)
    // Ranks models from a metric matrix (rows = models). Columns of M:
    // 1 RMSE, 2 MAE, 3 MAPE, 4 R^2, 5 DirAcc, 6 WF-RMSE, 7 WF-MAE, 8 WF-DirAcc.
    // Ranked metrics: RMSE, MAE, MAPE, DirAcc, WF-RMSE, WF-MAE; mean rank of
    // the available ones decides, ties broken by WF-RMSE then RMSE. R^2 is
    // not ranked separately (on one window it orders models like RMSE) and
    // a model with no value for a metric (naive direction) skips it.
    cols = [1 2 3 5 6 7];
    names = ["Test RMSE","Test MAE","Test MAPE","Direction accuracy","Walk-forward RMSE","Walk-forward MAE"];
    hib = [%f %f %f %t %f %f];
    nm = size(M, 1); nmet = size(cols, 2);
    ranks = zeros(nm, nmet) * %nan;
    for j = 1:nmet
        v = M(:, cols(j));
        ok = find(~isnan(v));
        if size(ok, "*") < 2 then continue; end
        vv = v(ok);
        if hib(j) then vv = -vv; end
        for a = 1:size(ok, "*")
            ranks(ok(a), j) = sum(vv < vv(a) - 1e-12) + 1;
        end
    end

    mean_rank = zeros(nm, 1) * %nan;
    for i = 1:nm
        rr = ranks(i, :);
        rr = rr(~isnan(rr));
        if size(rr, "*") > 0 then mean_rank(i) = mean(rr); end
    end

    // Sort by mean rank; tie-break by WF-RMSE then RMSE.
    wf = M(:, 6); wf(isnan(wf)) = 0;
    te = M(:, 1); te(isnan(te)) = 0;
    mr = mean_rank; mr(isnan(mr)) = 1e6;
    [dummy, order] = gsort(mr * 1e9 + wf * 1e3 + te, "g", "i");

    wins = repmat("", nm, 1);
    for i = 1:nm
        for j = 1:nmet
            if ranks(i, j) == 1 then
                if wins(i) <> "" then wins(i) = wins(i) + ", "; end
                wins(i) = wins(i) + names(j);
            end
        end
    end

    rk = struct();
    rk.labels = labels; rk.metric_names = names; rk.ranks = ranks;
    rk.mean_rank = mean_rank; rk.order = order(:); rk.wins = wins;
    rk.primary_metric = "Mean rank over available metrics (Test RMSE, MAE, MAPE, DirAcc, WF-RMSE, WF-MAE)";
    rk.tie_break_rule = "Ties broken by Walk-Forward RMSE, then Test RMSE";
    rk.n_metrics_used = zeros(nm, 1);
    for i = 1:nm
        rk.n_metrics_used(i) = sum(~isnan(ranks(i, :)));
    end

    // Best of the three StockVision models (index 1 is the naive baseline).
    rk.best_idx = 0;
    for a = 1:size(order, "*")
        if order(a) > 1 then rk.best_idx = order(a); break; end
    end
    rk.skill_rmse = zeros(nm, 1) * %nan;
    rk.skill_wf_rmse = zeros(nm, 1) * %nan;
    for i = 2:nm
        if M(1, 1) > 1e-12 & ~isinf(M(1, 1)) then rk.skill_rmse(i) = (1 - M(i, 1) / M(1, 1)) * 100; end
        if M(1, 6) > 1e-12 & ~isinf(M(1, 6)) then rk.skill_wf_rmse(i) = (1 - M(i, 6) / M(1, 6)) * 100; end
    end
    rk.naive_rank_pos = find(order == 1);

    // Near-tie flag: top two StockVision models within 1% on test RMSE.
    rk.near_tie = %f; rk.tie_gap_pct = %nan;
    sv = []; for a = 1:size(order, "*"); if order(a) > 1 then sv = [sv; order(a)]; end; end
    if size(sv, "*") >= 2 then
        r1 = M(sv(1), 1); r2 = M(sv(2), 1);
        if min(r1, r2) > 1e-12 & ~isinf(r1) & ~isinf(r2) then
            rk.tie_gap_pct = abs(r2 - r1) / min(r1, r2) * 100;
            rk.near_tie = rk.tie_gap_pct < 1;
        end
    end
endfunction


function cmp = compare_models(data, split_ratio, ar_lookback, es_alpha, es_beta, n_folds_req, include_ridge, ridge_lambda)
    // Runs models on the SAME dataset/split/test window with the same metrics,
    // adds walk-forward results and ranking.
    // If include_ridge is %t (or 7th arg present and %t), includes Ridge Regression (L2).
    // Defaults to canonical 4 models (Naive, LR, AR, ES) when include_ridge is omitted or %f.
    if argn(2) < 7 then include_ridge = %f; end
    if argn(2) < 8 then ridge_lambda = 1.0; end
    ar_req = ar_training_requirements(ar_lookback);

    if include_ridge then
        keys = ["NAIVE", "LR", "AR", "ES", "RIDGE"];
        labels = ["Naive"; "LR"; "AR"; "ES"; "Ridge"];
    else
        keys = ["NAIVE", "LR", "AR", "ES"];
        labels = ["Naive"; "LR"; "AR"; "ES"];
    end
    n_models = size(keys, 2);
    n = data.n;
    split_cal = round(n * split_ratio);

    results = list();
    for i = 1:n_models
        if keys(i) == "AR" then
            MIN_TEST = 5;
            min_rows_rel = max(ar_req.min_split_cal_reliable + MIN_TEST, ar_lookback + 20);
            if n >= max(ar_req.min_split_cal + MIN_TEST, ar_lookback + 20) & split_cal >= ar_req.min_split_cal & split_cal < ar_req.min_split_cal_reliable then
                df_cur = (split_cal - ar_lookback) - ar_req.n_params;
                if n < min_rows_rel then
                    error("Compare Models: AR(" + string(ar_lookback) + ") is mathematically feasible (df=" + string(df_cur) + ..
                          ") for exploratory Run Analysis, but statistically unreliable for ranking -- needs df >= " + ..
                          string(ar_req.min_df_reliable) + " (" + string(min_rows_rel) + " total rows; have " + string(n) + ..
                          "). Lower AR lookback or load more rows.");
                else
                    min_pct = ceil(100 * ar_req.min_split_cal_reliable / n);
                    share_msg = "Raise train share, ";
                    if min_pct > 95 then share_msg = "Need >= " + string(min_pct) + "% (>95% slider cap); "; end
                    error("Compare Models: AR(" + string(ar_lookback) + ") has only df=" + string(df_cur) + ..
                          " on " + string(split_cal) + " training rows -- reliable ranking requires df >= " + ..
                          string(ar_req.min_df_reliable) + " (" + string(ar_req.min_split_cal_reliable) + ..
                          " training rows, >= " + string(min_pct) + "% share). " + share_msg + ..
                          "lower AR lookback, or use Run Analysis for exploratory standalone fit.");
                end
            end
        end
        results($+1) = run_model(data, keys(i), split_cal, ar_lookback, es_alpha, es_beta, ridge_lambda);
    end
    wf = walk_forward_all(data, n_folds_req, ar_lookback, es_alpha, es_beta, include_ridge, ridge_lambda);

    M = zeros(n_models, 8) * %nan;
    for i = 1:n_models
        m = results(i).metrics;
        M(i, 1:5) = [m.rmse, m.mae, m.mape, m.r2, m.dir_acc];
        M(i, 6:8) = [wf.mean_rmse(i), wf.mean_mae(i), wf.mean_dir(i)];
    end

    for i = 1:n_models, results(i).wf_vs_naive = wf_over_naive(wf, i); end
    cmp = struct();
    cmp.keys = keys; cmp.labels = labels; cmp.results = results; cmp.wf = wf;
    cmp.M = M; cmp.split_cal = split_cal; cmp.split_ratio = split_ratio;
    cmp.ar_lookback = ar_lookback; cmp.es_alpha = es_alpha; cmp.es_beta = es_beta;
    cmp.include_ridge = include_ridge; cmp.ridge_lambda = ridge_lambda;
    cmp.rank = rank_models(M, labels);
endfunction


// ---------------------------------------------------------------------------
// 5. Walk-forward validation
// ---------------------------------------------------------------------------
function ratio = wf_over_naive(wf, i)
    // NaN when prices never moved: the naive guess then has no error to beat.
    ratio = %nan;
    if wf.mean_rmse(1) > 1e-12 then ratio = wf.mean_rmse(i) / wf.mean_rmse(1); end
endfunction


function ratio = walk_forward_ratio(data, model_key, n_req, ar_lookback, es_alpha, es_beta)
    // Walk-forward error of one model over the naive guess; NaN when the data is too short to check.
    // Evaluates only Naive + the requested model (same fold geometry as walk_forward_all).
    ratio = %nan;
    if model_key == "NAIVE" then
        only_keys = ["NAIVE"];
    else
        only_keys = ["NAIVE", model_key];
    end
    try
        wf = walk_forward_all(data, n_req, ar_lookback, es_alpha, es_beta, %t, 1.0, only_keys);
        idx = find(wf.keys == model_key);
        if ~isempty(idx) then ratio = wf_over_naive(wf, idx(1)); end
    catch
        err = lasterror();
        err_l = convstr(err, "l");
        if strindex(err_l, "walk-forward needs at least") <> [] | ..
           strindex(err_l, "too few") <> [] | ..
           strindex(err_l, "not enough") <> [] | ..
           strindex(err_l, "insufficient") <> [] | ..
           strindex(err_l, "requires at least") <> [] | ..
           strindex(err_l, "need at least") <> [] | ..
           strindex(err_l, "needs >= ") <> [] | ..
           strindex(err_l, "test window has only") <> [] then
            return;   // expected short-dataset / AR df case: NaN gives NO SIGNAL
        end
        error("walk_forward_ratio(" + model_key + ") failed: " + err);
    end
endfunction


function wf = walk_forward_all(data, n_req, ar_lookback, es_alpha, es_beta, include_ridge, ridge_lambda, model_keys)
    // Expanding-window validation for models on the same folds.
    // Fold f trains on rows 1..train_end(f) and tests on the next fold_size rows.
    // Each fold runs on data TRUNCATED at its own test end, so nothing after the fold exists.
    if argn(2) < 6 then include_ridge = %f; end
    if argn(2) < 7 then ridge_lambda = 1.0; end
    if argn(2) < 8 then model_keys = []; end
    ar_req = ar_training_requirements(ar_lookback);

    if ~isempty(model_keys) then
        keys = model_keys;
        labels = model_keys';
    elseif include_ridge then
        keys = ["NAIVE", "LR", "AR", "ES", "RIDGE"];
        labels = ["Naive"; "LR"; "AR"; "ES"; "Ridge"];
    else
        keys = ["NAIVE", "LR", "AR", "ES"];
        labels = ["Naive"; "LR"; "AR"; "ES"];
    end
    n_models = size(keys, 2);

    n = data.n;
    MIN_FOLD = 10;
    MIN_INIT_FLOOR = 40;
    n_req = max(1, round(n_req));
    if n < MIN_INIT_FLOOR + MIN_FOLD then
        error("Walk-forward needs at least " + string(MIN_INIT_FLOOR + MIN_FOLD) + ..
              " rows (minimum " + string(MIN_INIT_FLOOR) + " initial training rows plus " + ..
              string(MIN_FOLD) + " test rows; have " + string(n) + ") regardless of AR lookback. Load a longer dataset.");
    end
    min_train = max([round(0.4 * n), MIN_INIT_FLOOR, ar_req.min_split_cal_reliable]);
    max_folds = floor((n - min_train) / MIN_FOLD);
    if max_folds < 1 then
        max_wf_lb = 0;
        for cand_lb = 2:n
            if 2 * cand_lb + 1 + max(10, ceil(0.25 * (cand_lb + 1))) <= n - MIN_FOLD then
                max_wf_lb = cand_lb;
            else
                break;
            end
        end
        hint_lb = "";
        if max_wf_lb >= 2 then
            hint_lb = " (max reliable lookback for walk-forward on " + string(n) + " rows is " + string(max_wf_lb) + ")";
        end
        error("Walk-forward needs at least " + string(min_train + MIN_FOLD) + " rows for statistically reliable AR(" + ..
              string(ar_lookback) + ") (df >= " + string(ar_req.min_df_reliable) + " requires >= " + ..
              string(ar_req.min_split_cal_reliable) + " initial training rows for " + string(ar_req.min_ar_reliable) + ..
              " samples plus " + string(MIN_FOLD) + " test rows; have " + string(n) + ..
              "). Load a longer dataset or lower AR lookback" + hint_lb + ".");
    end
    n_used = min(n_req, max_folds);
    reason = "";
    if n_used < n_req then
        reason = "Reduced from " + string(n_req) + " to " + string(n_used) + " fold(s): with " + ..
                 string(n) + " rows, " + string(min_train) + " are kept for initial training and " + ..
                 "each fold needs at least " + string(MIN_FOLD) + " test rows.";
    end
    fold_size = floor((n - min_train) / n_used);

    f_rmse = zeros(n_used, n_models); f_mae = zeros(n_used, n_models);
    f_mape = zeros(n_used, n_models); f_dir = zeros(n_used, n_models);
    train_end = zeros(n_used, 1); test_end = zeros(n_used, 1);

    for f = 1:n_used
        train_end(f) = min_train + (f - 1) * fold_size;
        test_end(f) = train_end(f) + fold_size;
        if f == n_used then test_end(f) = n; end
        d = slice_data(data, test_end(f));      // future rows removed
        for i = 1:n_models
            r = run_model(d, keys(i), train_end(f), ar_lookback, es_alpha, es_beta, ridge_lambda);
            f_rmse(f, i) = r.metrics.rmse; f_mae(f, i) = r.metrics.mae;
            f_mape(f, i) = r.metrics.mape; f_dir(f, i) = r.metrics.dir_acc;
        end
    end

    wf = struct();
    wf.keys = keys; wf.labels = labels;
    wf.n_req = n_req; wf.n_used = n_used; wf.reason = reason;
    wf.n_total = n; wf.min_train = min_train; wf.fold_size = fold_size;
    wf.train_end = train_end; wf.test_end = test_end;
    wf.fold_rmse = f_rmse; wf.fold_mae = f_mae; wf.fold_mape = f_mape; wf.fold_dir = f_dir;
    wf.mean_rmse = mean(f_rmse, "r")'; wf.mean_mae = mean(f_mae, "r")';
    wf.mean_mape = mean(f_mape, "r")';
    if n_used > 1 then
        wf.rmse_std = stdev(f_rmse, "r")';
    else
        wf.rmse_std = zeros(n_models, 1);
    end
    wf.total_eval_obs = sum(test_end - train_end);
    wf.mean_dir = zeros(n_models, 1) * %nan;
    for i = 1:n_models
        v = f_dir(:, i); v = v(~isnan(v));
        if size(v, "*") > 0 then wf.mean_dir(i) = mean(v); end
    end
endfunction


// Legacy single-model walk-forward (per-model sample indexing), kept so the
// original API and its tests still work. The GUI uses walk_forward_all().
function results = walk_forward_validate(data, model_type, n_folds, ar_lookback, ridge_lambda)
    if argn(2) < 5 then ridge_lambda = 1.0; end
    if typeof(n_folds) <> "constant" | size(n_folds, "*") <> 1 | ~isreal(n_folds) | isnan(n_folds) | isinf(n_folds) | n_folds <> round(n_folds) | n_folds < 1 then
        error("walk_forward_validate: n_folds must be a whole number >= 1.");
    end
    min_req_samples = 20;
    if model_type == "LR" then
        feat = build_lr_features(data);
        Xall = feat.X_raw; yall = feat.y; n = feat.n_valid;
        min_req_samples = 20;
    elseif model_type == "RIDGE" then
        feat = build_ridge_features(data);
        Xall = feat.X_raw; yall = feat.y; n = feat.n_valid;
        min_req_samples = 20;
    else
        ar_req = ar_training_requirements(ar_lookback);
        if or(isnan(data.close)) | or(isinf(data.close)) then
            error("walk_forward_validate: close prices contain NaN or Inf values.");
        end
        p = ar_lookback;
        n_data = data.n;
        n = n_data - p;
        if n < ar_req.min_ar_reliable + n_folds then
            error("walk_forward_validate: AR(" + string(p) + ") requires at least " + ..
                  string(ar_req.min_split_cal_reliable + n_folds) + " rows for " + string(n_folds) + ..
                  " fold(s) with df >= " + string(ar_req.min_df_reliable) + " (got " + string(n_data) + ").");
        end
        Xall = zeros(n, p); yall = zeros(n, 1);
        for i = 1:n
            Xall(i, :) = data.close(i:i+p-1)';
            yall(i) = data.close(i+p);
        end
        min_req_samples = ar_req.min_ar_reliable;
    end

    min_train = max([20, round(n * 0.3), min_req_samples]);
    fold_size = floor((n - min_train) / n_folds);
    if fold_size < 1 then
        error("walk_forward_validate: not enough data for " + string(n_folds) + ..
              " folds -- use fewer folds or a longer dataset.");
    end

    fold_rmse = zeros(n_folds, 1); fold_mae = zeros(n_folds, 1);
    fold_mape = zeros(n_folds, 1); fold_r2 = zeros(n_folds, 1);
    fold_train_end = zeros(n_folds, 1); fold_test_end = zeros(n_folds, 1);

    for f = 1:n_folds
        train_end = min_train + (f-1)*fold_size;
        test_end = train_end + fold_size;
        if f == n_folds then test_end = n; end   // last fold absorbs the remainder
        fold_train_end(f) = train_end; fold_test_end(f) = test_end;

        Xtr = Xall(1:train_end, :); ytr = yall(1:train_end);
        Xte = Xall(train_end+1:test_end, :); yte = yall(train_end+1:test_end);

        mu = mean(Xtr, "r"); sigma = stdev(Xtr, "r"); sigma(sigma == 0) = 1;
        Xtr_s = (Xtr - repmat(mu, size(Xtr,1), 1)) ./ repmat(sigma, size(Xtr,1), 1);
        Xte_s = (Xte - repmat(mu, size(Xte,1), 1)) ./ repmat(sigma, size(Xte,1), 1);

        Xtr_aug = [ones(size(Xtr_s,1),1), Xtr_s];
        if model_type == "RIDGE" then
            p_f = size(Xtr_s, 2);
            I_reg = diag([0; ones(p_f, 1) * ridge_lambda]);
            beta = (Xtr_aug' * Xtr_aug + I_reg) \ (Xtr_aug' * ytr);
        else
            beta = least_squares(Xtr_aug, ytr);
        end
        Xte_aug = [ones(size(Xte_s,1),1), Xte_s];
        pred = Xte_aug * beta;
        mt = compute_metrics(yte, pred);
        fold_rmse(f) = mt.rmse; fold_mae(f) = mt.mae;
        fold_mape(f) = mt.mape; fold_r2(f) = mt.r2;
    end
    results = wf_pack(fold_rmse, fold_mae, fold_mape, fold_r2, fold_train_end, ..
                      fold_test_end, n, min_train, n_folds);
endfunction


function results = walk_forward_validate_es(data, n_folds, alpha, beta)
    // Legacy ES walk-forward: slices of one continuous Holt recursion.
    close = data.close; n = data.n;
    min_train = max(20, round(n * 0.3));
    fold_size = floor((n - min_train) / n_folds);
    if fold_size < 1 then
        error("walk_forward_validate_es: not enough data for " + string(n_folds) + ..
              " folds -- use fewer folds or a longer dataset.");
    end

    [L, T, fcst] = holt_recursion(close, alpha, beta);

    fold_rmse = zeros(n_folds, 1); fold_mae = zeros(n_folds, 1);
    fold_mape = zeros(n_folds, 1); fold_r2 = zeros(n_folds, 1);
    fold_train_end = zeros(n_folds, 1); fold_test_end = zeros(n_folds, 1);

    for f = 1:n_folds
        train_end = min_train + (f-1)*fold_size;
        test_end = train_end + fold_size;
        if f == n_folds then test_end = n; end
        fold_train_end(f) = train_end; fold_test_end(f) = test_end;
        mt = compute_metrics(close(train_end+1:test_end), fcst(train_end+1:test_end));
        fold_rmse(f) = mt.rmse; fold_mae(f) = mt.mae;
        fold_mape(f) = mt.mape; fold_r2(f) = mt.r2;
    end
    results = wf_pack(fold_rmse, fold_mae, fold_mape, fold_r2, fold_train_end, ..
                      fold_test_end, n, min_train, n_folds);
endfunction


function results = wf_pack(fold_rmse, fold_mae, fold_mape, fold_r2, fold_train_end, ..
                           fold_test_end, n, min_train, n_folds)
    // Shared result struct for the legacy walk-forward functions.
    results = struct();
    results.fold_rmse = fold_rmse; results.fold_mae = fold_mae;
    results.fold_mape = fold_mape; results.fold_r2 = fold_r2;
    results.fold_train_end = fold_train_end; results.fold_test_end = fold_test_end;
    results.n_total = n; results.min_train = min_train; results.n_folds = n_folds;
    results.mean_rmse = mean(fold_rmse); results.mean_mae = mean(fold_mae);
    v = fold_mape(~isnan(fold_mape));
    if size(v, 1) > 0 then results.mean_mape = mean(v); else results.mean_mape = %nan; end
    v = fold_r2(~isnan(fold_r2));
    if size(v, 1) > 0 then results.mean_r2 = mean(v); else results.mean_r2 = %nan; end
endfunction
