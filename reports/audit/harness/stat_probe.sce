// Statistical-quality probe for the BUG-09 follow-up. Works on the df>=1 (prev) and two-tier (cur) engines.
// Env: SV_SRC=<app dir ending in />, SV_TAG=<label>. Writes nothing; output lines are parsed afterwards.
SRC = getenv("SV_SRC", ""); TAG = getenv("SV_TAG", "?");
exec(SRC + "model_engine.sce", -1);
exec(SRC + "market_data_adapter.sce", -1);
funcprot(0);
function s = e1()
    s = strcat(lasterror(), " "); if length(s) > 200 then s = part(s, 1:200); end
endfunction
function d = mk(c)
    n = size(c, "*"); c = c(:);
    d = struct(); d.close = c; d.open = c; d.high = c + 1; d.low = c - 1;
    d.volume = 1000 * ones(n, 1); d.dates = string((1:n)'); d.n = n; d.warnings = repmat("", 0, 1);
endfunction
function c = rw(n, seed)
    x = seed; c = zeros(n, 1); lvl = 100;
    for k = 1:n
        x = modulo(1103515245 * x + 12345, 2147483648);
        lvl = lvl + 1.6 * (x / 2147483648 - 0.5) + 0.03; c(k) = lvl;
    end
endfunction
function z = lnorm(n, seed)
    // Box-Muller on an LCG: deterministic N(0,1) draws
    x = seed; z = zeros(n, 1);
    for k = 1:n
        x = modulo(1103515245 * x + 12345, 2147483648); u1 = (x + 1) / 2147483649;
        x = modulo(1103515245 * x + 12345, 2147483648); u2 = x / 2147483648;
        z(k) = sqrt(-2 * log(u1)) * cos(2 * %pi * u2);
    end
endfunction
t300 = (1:300)';
e1s = lnorm(300, 101); e2s = lnorm(300, 202); e3s = lnorm(300, 303); e4s = lnorm(300, 404); e5s = lnorm(300, 505);
c_trend = 100 + 0.08 * t300 + 0.8 * e1s;
c_ar1 = zeros(300, 1); xv = 100;
for k = 1:300; xv = 100 + 0.9 * (xv - 100) + 0.8 * e2s(k); c_ar1(k) = xv; end
c_seas = 100 + 0.02 * t300 + 3 * sin(2 * %pi * t300 / 25) + 0.6 * e3s;
sdv = 0.3 * ones(300, 1); sdv(151:300) = 2.0;
c_volreg = 100 + cumsum(sdv .* e4s);
c_break = 100 + cumsum(0.8 * e5s); c_break(180:300) = c_break(180:300) + 15;

S = list();
S($+1) = list("RW120", mk(rw(120, 12345)), [10 20 28 29 35 45]);
S($+1) = list("AAPL120", mda_load_mock(SRC + "../../cache/market_data/AAPL_NASDAQ_120.json", "AAPL", "NASDAQ"), [10 20 28 29 35 45]);
S($+1) = list("INFY120", mda_load_mock(SRC + "../../cache/market_data/INFY_NSE_120.json", "INFY", "NSE"), [10 20 28 29 35 45]);
P300 = [10 30 60 100 120];
S($+1) = list("RW300", mk(rw(300, 777)), P300);
S($+1) = list("TREND", mk(c_trend), P300);
S($+1) = list("AR1", mk(c_ar1), P300);
S($+1) = list("SEAS", mk(c_seas), P300);
S($+1) = list("VOLREG", mk(c_volreg), P300);
S($+1) = list("BREAK", mk(c_break), P300);
S($+1) = list("TECH", load_dataset(SRC + "sample_data/tech_growth_stock.csv"), P300);
S($+1) = list("BLUE", load_dataset(SRC + "sample_data/blue_chip_stock.csv"), P300);
S($+1) = list("VOL", load_dataset(SRC + "sample_data/volatile_stock.csv"), P300);

t50 = 0.5; t80 = 0.8;
for si = 1:size(S)
    nm = S(si)(1); d = S(si)(2); plist = S(si)(3); n = d.n; c = d.close;
    for p = plist
        pre = msprintf("[%s] %s n=%d p=%d", TAG, nm, n, p);
        ok = %t;
        try
            wf = walk_forward_all(d, 5, p, 0.3, 0.1, %f, 1.0);
        catch
            ok = %f; mprintf("%s WF REJECT | %s\n", pre, e1());
        end
        if ok then
            nu = wf.n_used; cov95 = 0; cov80 = 0; cov50 = 0; ntot = 0;
            for f = 1:nu
                te = wf.train_end(f); tz = wf.test_end(f);
                r = run_model(slice_data(d, tz), "AR", te, p, 0.3, 0.1, 1.0);
                m = r.model; pr = m.price_max - m.price_min; dfv = m.df;
                t95 = student_t_crit(dfv, 0.05); t80v = cdft("T", dfv, 0.9, 0.1); t50v = cdft("T", dfv, 0.75, 0.25);
                k95 = 0; k80 = 0; k50 = 0; w = zeros(tz - te, 1); ae = zeros(tz - te, 1);
                for j = 1:(tz - te)
                    t = te + j;
                    xs = [1, (c(t-p:t-1)' - m.price_min) / pr];
                    yh = (xs * m.beta) * pr + m.price_min;
                    h = max(0, xs * m.XtX_inv * xs');
                    se = m.train_residual_std * sqrt(1 + h);
                    er = abs(c(t) - yh); ae(j) = er;
                    w(j) = 2 * t95 * se;
                    if er <= t95 * se then k95 = k95 + 1; end
                    if er <= t80v * se then k80 = k80 + 1; end
                    if er <= t50v * se then k50 = k50 + 1; end
                end
                ntot = ntot + (tz - te); cov95 = cov95 + k95; cov80 = cov80 + k80; cov50 = cov50 + k50;
                mprintf("%s FOLD %d train=1..%d test=%d..%d df=%d t95=%.3f rmse=%.4f mae=%.4f naive_rmse=%.4f cov95=%.3f cov80=%.3f cov50=%.3f w_med=%.3f w_max=%.3f nextPIw=%.3f\n", ..
                    pre, f, te, te+1, tz, dfv, t95, wf.fold_rmse(f,3), wf.fold_mae(f,3), wf.fold_rmse(f,1), ..
                    k95/(tz-te), k80/(tz-te), k50/(tz-te), median(w), max(w), r.ci_hi - r.ci_lo);
            end
            fr = wf.fold_rmse(:, 3); frn = wf.fold_rmse(:, 1);
            others = %nan; if nu > 1 then others = mean(fr(2:$)); end
            // WF-only ranking of the 4 models by mean fold RMSE, with and without fold 1
            [s1, o1] = gsort(wf.mean_rmse, "g", "i"); pos_all = find(o1 == 3);
            pos_x1 = %nan;
            if nu > 1 then
                mr = mean(wf.fold_rmse(2:$, :), "r")'; [s2, o2] = gsort(mr, "g", "i"); pos_x1 = find(o2 == 3);
            end
            mprintf("%s SUM folds=%d min_train=%d eval_obs=%d AR_wf_rmse=%.4f AR_wf_mae=%.4f naive_wf_rmse=%.4f AR/naive=%.4f f1_rmse=%.4f f1_share=%.3f f1/others=%.2f cov95=%.3f cov80=%.3f cov50=%.3f wf_rank_AR=%d wf_rank_AR_without_f1=%s\n", ..
                pre, nu, wf.min_train, ntot, wf.mean_rmse(3), wf.mean_mae(3), wf.mean_rmse(1), wf.mean_rmse(3) / wf.mean_rmse(1), ..
                fr(1), fr(1) / sum(fr), fr(1) / others, cov95 / ntot, cov80 / ntot, cov50 / ntot, pos_all, string(pos_x1));
        end
        // full compare ranking at the GUI default share (and the smallest share that works for p=120)
        for sr = [0.8, 0.85, 0.91]
            if sr > 0.8 & p < 100 then continue; end
            try
                cm = compare_models(d, sr, p, 0.3, 0.1, 5, %f, 1.0);
                mprintf("%s CMP sr=%.2f OK AR_pos=%d mean_rank_AR=%.3f best=%s order=%s\n", pre, sr, find(cm.rank.order == 3), cm.rank.mean_rank(3), cm.labels(cm.rank.best_idx), strcat(cm.labels(cm.rank.order)', ">"));
            catch
                mprintf("%s CMP sr=%.2f REJECT | %s\n", pre, sr, e1());
            end
        end
    end
end
// t-quantile and residual variance spot checks
mprintf("[%s] TQ df=1 %.6f df=10 %.6f df=16 %.6f df=31 %.6f df=1000 %.6f\n", TAG, student_t_crit(1,0.05), student_t_crit(10,0.05), student_t_crit(16,0.05), student_t_crit(31,0.05), student_t_crit(1000,0.05));
mprintf("[%s] DONE\n", TAG);
