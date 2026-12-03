// Faithful non-fatal port of repo Test 23 (47 assertions) so it can be run against
// baseline / pre-remediation engines. Same data, same conditions, same order. Every
// computation is guarded; a computation error makes the dependent assertion FAIL.
SRC = getenv("SV_SRC", "");
exec(SRC + "model_engine.sce", -1);
funcprot(0);
global NP NF;
NP = 0; NF = 0;
function check(c, msg)
    global NP NF
    if c then mprintf("[%s] PASS: %s\n", getenv("SV_TAG","?"), msg); NP = NP + 1;
    else mprintf("[%s] FAIL: %s\n", getenv("SV_TAG","?"), msg); NF = NF + 1; end
endfunction
function s2 = pad2(v)
    if v < 10 then s2 = "0" + string(v); else s2 = string(v); end
endfunction
function s = make_date(base_year, day_offset)
    days_in_month = [31 29 31 30 31 30 31 31 30 31 30 31];
    m = 1; d = day_offset + 1;
    while d > days_in_month(m)
        d = d - days_in_month(m); m = m + 1;
        if m > 12 then m = 1; end
    end
    s = string(base_year) + "-" + pad2(m) + "-" + pad2(d);
endfunction
function ds = make_det_series(n_len, eps_scale)
    if argn(2) < 2 then eps_scale = 1.0; end
    c = zeros(n_len, 1);
    for k = 1:n_len
        c(k) = 100 + eps_scale * (2.5 * sin(k * 0.23) + 0.7 * cos(k * 0.71) + 0.08 * k);
    end
    ds = struct();
    ds.close = c; ds.open = c; ds.high = c + max(eps_scale, 1e-6); ds.low = c - max(eps_scale, 1e-6);
    ds.volume = 1000 * ones(n_len, 1);
    ds.dates = repmat("", n_len, 1);
    for k = 1:n_len; ds.dates(k) = make_date(2024, k - 1); end
    ds.n = n_len; ds.warnings = repmat("", 0, 1);
endfunction
function s = e1()
    s = strcat(lasterror(), " ");
endfunction
ES_A = 0.3; ES_B = 0.1;
d120_m = make_det_series(120, 1.0);
d300_m = make_det_series(300, 1.0);

valid_matrix = [120, 10, 0.80, 48; 120, 28, 0.80, 58; 120, 29, 0.80, 60; 120, 30, 0.80, 62; ..
                300, 30, 0.80, 120; 300, 60, 0.80, 122; 300, 100, 0.80, 202; 300, 120, 0.85, 242];
for row_i = 1:size(valid_matrix, 1)
    n_len = valid_matrix(row_i, 1); lb = valid_matrix(row_i, 2); sr = valid_matrix(row_i, 3); exp_mt = valid_matrix(row_i, 4);
    if n_len == 120 then dm_cur = d120_m; else dm_cur = d300_m; end
    sc_cur = round(n_len * sr);
    pre = msprintf("23a (n=%d, lb=%d)", n_len, lb);
    ok_rm = %t; ok_wf = %t; ok_cmp = %t;
    try
        rm_ar = run_model(dm_cur, "AR", sc_cur, lb, ES_A, ES_B);
    catch
        ok_rm = %f; mprintf("[%s] ERR %s run_model: %s\n", getenv("SV_TAG","?"), pre, e1());
    end
    if ok_rm then
        df_ok = %f; if isfield(rm_ar.model, "df") then df_ok = (rm_ar.model.df == sc_cur - 2 * lb - 1 & rm_ar.model.df >= 1); end
        check(rm_ar.n_train == sc_cur - lb & df_ok, pre + ": standalone n_train/df");
        check(rm_ar.ci_lo < rm_ar.next_price & rm_ar.next_price < rm_ar.ci_hi & ~isnan(rm_ar.ci_lo) & ~isinf(rm_ar.ci_hi), pre + ": finite PI");
    else
        check(%f, pre + ": standalone n_train/df"); check(%f, pre + ": finite PI");
    end
    try
        wf_cur = walk_forward_all(dm_cur, 5, lb, ES_A, ES_B, %f);
    catch
        ok_wf = %f; mprintf("[%s] ERR %s walk_forward_all: %s\n", getenv("SV_TAG","?"), pre, e1());
    end
    if ok_wf then
        check(wf_cur.min_train == exp_mt & wf_cur.n_used == 5 & ~or(isnan(wf_cur.fold_rmse)), pre + msprintf(": WF min_train=%d (got %d)", exp_mt, wf_cur.min_train));
        check(and(wf_cur.train_end - lb >= lb + 2), pre + ": every fold ar_train >= lb+2");
    else
        check(%f, pre + ": WF min_train"); check(%f, pre + ": every fold ar_train >= lb+2");
    end
    try
        cmp_cur = compare_models(dm_cur, sr, lb, ES_A, ES_B, 5, %f);
    catch
        ok_cmp = %f; mprintf("[%s] ERR %s compare_models: %s\n", getenv("SV_TAG","?"), pre, e1());
    end
    if ok_cmp & ok_rm & ok_wf then
        check(abs(cmp_cur.M(3, 1) - rm_ar.metrics.rmse) < 1e-12 & abs(cmp_cur.M(3, 6) - wf_cur.mean_rmse(3)) < 1e-12, pre + ": compare == standalone and WF");
    else
        check(%f, pre + ": compare == standalone and WF");
    end
end

// 23b
ok = %t;
try
    rm_bmin = run_model(d120_m, "AR", 42, 20, ES_A, ES_B);
    c_m = d120_m.close;
    X_ind_tr = zeros(22, 20); y_ind_tr = zeros(22, 1);
    for ii = 1:22; X_ind_tr(ii, :) = c_m(ii:ii+19)'; y_ind_tr(ii) = c_m(ii+20); end
    pmin_ind = min([X_ind_tr(:); y_ind_tr]); prng_ind = max([X_ind_tr(:); y_ind_tr]) - pmin_ind;
    beta_ind = [ones(22, 1), (X_ind_tr - pmin_ind) / prng_ind] \ ((y_ind_tr - pmin_ind) / prng_ind);
    X_ind_te = zeros(78, 20);
    for ii = 1:78; jj = 22 + ii; X_ind_te(ii, :) = c_m(jj:jj+19)'; end
    pred_ind = ([ones(78, 1), (X_ind_te - pmin_ind) / prng_ind] * beta_ind) * prng_ind + pmin_ind;
    rmse_ind = sqrt(mean((c_m(43:120) - pred_ind).^2));
    ok = abs(rm_bmin.metrics.rmse - rmse_ind) < 1e-10 & rm_bmin.model.df == 1 & rm_bmin.ci_hi > rm_bmin.ci_lo;
catch
    ok = %f; mprintf("[%s] ERR 23b: %s\n", getenv("SV_TAG","?"), e1());
end
check(ok, "23b boundary minimum df=1 matches independent OLS");

// 23c
c_below = %f; try; run_model(d120_m, "AR", 41, 20, ES_A, ES_B); catch; c_below = %t; end
c_fit_below = %f; try; fit_ar_at(d120_m, 20, 21); catch; c_fit_below = %t; end
c_wf_leg_below = %f; try; walk_forward_validate(make_det_series(54, 1.0), "AR", 3, 25); catch; c_wf_leg_below = %t; end
ok = %f;
try
    wf_leg_min = walk_forward_validate(make_det_series(55, 1.0), "AR", 3, 25);
    rm_babove = run_model(d120_m, "AR", 43, 20, ES_A, ES_B);
    ok = c_below & c_fit_below & c_wf_leg_below & wf_leg_min.min_train == 27 & rm_babove.model.df == 2;
catch
    mprintf("[%s] ERR 23c: %s\n", getenv("SV_TAG","?"), e1());
end
mprintf("[%s] NOTE 23c parts: run_model41 rejected=%s fit21 rejected=%s wfv54 rejected=%s\n", getenv("SV_TAG","?"), string(c_below), string(c_fit_below), string(c_wf_leg_below));
check(ok, "23c one below / at / above boundary");

// 23d
e_300_rm = ""; e_300_cmp = "";
try; run_model(d300_m, "AR", round(300 * 0.8), 120, ES_A, ES_B); catch; e_300_rm = strcat(lasterror(), " "); end
try; compare_models(d300_m, 0.8, 120, ES_A, ES_B, 5, %f); catch; e_300_cmp = strcat(lasterror(), " "); end
check(strindex(e_300_rm, "need at least 122") <> [] & strindex(e_300_rm, "Raise the train share") <> [] & e_300_cmp <> "", "23d AR(120)@300 0.80 rejected with train-share advice");

// 23e
e_imp_rm = ""; e_imp_wf = "";
try; run_model(d120_m, "AR", 96, 60, ES_A, ES_B); catch; e_imp_rm = strcat(lasterror(), " "); end
try; walk_forward_all(d120_m, 5, 60, ES_A, ES_B, %f); catch; e_imp_wf = strcat(lasterror(), " "); end
check(strindex(e_imp_rm, "impossible") <> [] & strindex(e_imp_rm, "Raise the train share") == [] & ..
      strindex(e_imp_wf, "train share") == [] & strindex(e_imp_wf, "132") <> [], "23e impossible AR(60)@120 without train-share advice");

// 23f
ok = %f;
try
    wf72 = walk_forward_all(make_det_series(72, 1.0), 1, 30, ES_A, ES_B, %f);
    e_wf71 = "";
    try; walk_forward_all(make_det_series(71, 1.0), 1, 30, ES_A, ES_B, %f); catch; e_wf71 = strcat(lasterror(), " "); end
    ok = wf72.n_used == 1 & wf72.min_train == 62 & ~isnan(wf72.mean_rmse(3)) & e_wf71 <> "" & strindex(e_wf71, "train share") == [];
catch
    mprintf("[%s] ERR 23f: %s\n", getenv("SV_TAG","?"), e1());
end
check(ok, "23f WF length boundary n=72/71 at lb=30");

// 23g
ok = %f;
try
    rm_hi_ok = run_model(d120_m, "AR", 115, 20, ES_A, ES_B);
    hi_caught = %f; lo_caught = %f;
    try; run_model(d120_m, "AR", 117, 20, ES_A, ES_B); catch; hi_caught = %t; end
    try; run_model(d120_m, "AR", 36, 20, ES_A, ES_B); catch; lo_caught = %t; end
    rm_p56 = run_model(d120_m, "AR", 114, 56, ES_A, ES_B);
    wf_p56_caught = %f; rm_p57_caught = %f;
    try; walk_forward_all(d120_m, 1, 56, ES_A, ES_B, %f); catch; wf_p56_caught = %t; end
    try; run_model(d120_m, "AR", 115, 57, ES_A, ES_B); catch; rm_p57_caught = %t; end
    ok = rm_hi_ok.n_test == 5 & hi_caught & lo_caught & rm_p56.model.df == 1 & wf_p56_caught & rm_p57_caught;
catch
    mprintf("[%s] ERR 23g: %s\n", getenv("SV_TAG","?"), e1());
end
check(ok, "23g train share extremes / horizon");

// 23h
ok = %f;
try
    bad_lbs = list(0, 1, -5, 2.5, %nan, %inf);
    bad_lb_ok = %t;
    for bi = 1:size(bad_lbs)
        c1 = %f; c2 = %f; c3 = %f;
        try; run_model(d120_m, "AR", 96, bad_lbs(bi), ES_A, ES_B); catch; c1 = %t; end
        try; walk_forward_all(d120_m, 5, bad_lbs(bi), ES_A, ES_B, %f); catch; c2 = %t; end
        try; compare_models(d120_m, 0.8, bad_lbs(bi), ES_A, ES_B, 5, %f); catch; c3 = %t; end
        if ~(c1 & c2 & c3) then bad_lb_ok = %f; end
    end
    d_nearconst = make_det_series(120, 1e-10);
    rm_nc = run_model(d_nearconst, "AR", 96, 30, ES_A, ES_B);
    wf_nc = walk_forward_all(d_nearconst, 5, 30, ES_A, ES_B, %f);
    d_nan = d120_m; d_nan.close(50) = %nan;
    d_inf = d120_m; d_inf.close(50) = %inf;
    nan_caught = %f; inf_caught = %f;
    try; run_model(d_nan, "AR", 96, 10, ES_A, ES_B); catch; nan_caught = %t; end
    try; fit_ar_at(d_inf, 10, 50); catch; inf_caught = %t; end
    mprintf("[%s] NOTE 23h parts: bad_lb_ok=%s nan_caught=%s inf_caught=%s\n", getenv("SV_TAG","?"), string(bad_lb_ok), string(nan_caught), string(inf_caught));
    ok = bad_lb_ok & ~isnan(rm_nc.ci_lo) & ~isinf(rm_nc.ci_hi) & ~or(isnan(wf_nc.fold_rmse)) & nan_caught & inf_caught;
catch
    mprintf("[%s] ERR 23h: %s\n", getenv("SV_TAG","?"), e1());
end
check(ok, "23h invalid lookbacks, near-constant, NaN/Inf");
mprintf("[%s] SUMMARY: %d passed, %d failed\n", getenv("SV_TAG","?"), NP, NF);
