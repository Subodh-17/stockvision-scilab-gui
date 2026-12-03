// Tier-2 policy math, boundaries, messages and N-2 rank-test robustness. Current engine only.
SRC = getenv("SV_SRC", ""); TAG = getenv("SV_TAG", "?");
exec(SRC + "model_engine.sce", -1);
exec(SRC + "market_data_adapter.sce", -1);
funcprot(0);
global NP NF; NP = 0; NF = 0;
function ck(c, msg)
    global NP NF
    if c then mprintf("[%s] PASS: %s\n", getenv("SV_TAG","?"), msg); NP = NP + 1;
    else mprintf("[%s] FAIL: %s\n", getenv("SV_TAG","?"), msg); NF = NF + 1; end
endfunction
function note(msg); mprintf("[%s] NOTE: %s\n", getenv("SV_TAG","?"), msg); endfunction
function s = e1(); s = strcat(lasterror(), " "); endfunction
function s = b2s(b); if b then s = "T"; else s = "F"; end; endfunction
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
function md = mdf(p); md = max(10, ceil(0.25 * (p + 1))); endfunction
function m = msr(p); m = 2 * p + 1 + mdf(p); endfunction
function mt = wfmt(n, p); mt = max([round(0.4 * n), 40, msr(p)]); endfunction
function lb = maxwf(n)
    lb = 0;
    for q = 2:n
        if n - wfmt(n, q) >= 10 then lb = q; end
    end
endfunction

// ---------- A. Tier-2 identities ----------
okid = %t;
for p = 2:200
    r = ar_training_requirements(p);
    if r.n_params <> p + 1 | r.min_df_reliable <> mdf(p) | r.min_ar_reliable <> p + 1 + mdf(p) | r.min_split_cal_reliable <> msr(p) | r.min_split_cal <> 2*p + 2 then okid = %f; end
end
ck(okid, "A ar_training_requirements: k=p+1, min_df=max(10,ceil((p+1)/4)), min_ar=k+min_df, min_split=2p+1+min_df for p=2..200");
psw = 0; for p = 2:200; if mdf(p) > 10 then psw = p; break; end; end
note(msprintf("A min_df switches from 10 to 11 at p=%d; min_split_cal_reliable(10/29/39/40/60/100/120) = %d/%d/%d/%d/%d/%d/%d", psw, msr(10), msr(29), msr(39), msr(40), msr(60), msr(100), msr(120)));

// ---------- B. walk-forward sweep ----------
wtot = 0; wmis = 0; fbad = 0; folds = 0; hintbad = 0;
for n = [45, 49, 50, 60, 70, 80, 81, 90, 100, 120, 150, 200, 300]
    d = mk(rw(n, 3000 + n));
    tmax = maxwf(n);
    if n > 150 then plist = unique([2:7:tmax, max(2, tmax - 3):tmax + 3]); else plist = 2:max(2, tmax + 3); end
    for p = plist
        wtot = wtot + 1;
        pf = (n >= 50) & (n - wfmt(n, p) >= 10);
        ok = %t; m = "";
        try
            w = walk_forward_all(d, 10, p, 0.3, 0.1, %t, 1.0);
        catch
            ok = %f; m = e1();
        end
        if ok <> pf then
            wmis = wmis + 1;
            if wmis <= 8 then note(msprintf("B mismatch n=%d p=%d theory=%s actual=%s %s", n, p, b2s(pf), b2s(ok), part(m, 1:160))); end
        end
        if ok then
            folds = folds + w.n_used;
            dfv = w.train_end - 2*p - 1; tn = w.test_end - w.train_end;
            if or(dfv < mdf(p)) | or(tn < 10) | w.test_end($) <> n | or(isnan(w.fold_rmse)) | w.min_train <> wfmt(n, p) then fbad = fbad + 1; end
        else
            // hint must name the true maximum reliable lookback (or none for n < 50)
            if n < 50 then
                if strindex(m, "at least 50 rows") == [] | strindex(m, "max reliable lookback") <> [] then hintbad = hintbad + 1; end
            elseif tmax >= 2 then
                if strindex(m, "rows is " + string(tmax) + ")") == [] then
                    hintbad = hintbad + 1;
                    if hintbad <= 4 then note(msprintf("B hint n=%d p=%d expected max %d: %s", n, p, tmax, part(m, 1:220))); end
                end
            end
        end
    end
    note(msprintf("B n=%d: max reliable WF lookback = %d", n, tmax));
end
note(msprintf("B WF sweep: %d configs, %d folds, %d feasibility mismatches, %d invalid-fold configs, %d wrong hints", wtot, folds, wmis, fbad, hintbad));
ck(wmis == 0 & fbad == 0 & hintbad == 0, "B walk_forward_all: feasibility, fold df>=min_df, test>=10 and max-lookback hint all exact");

// ---------- C. compare_models Tier-2 boundary and messages ----------
for cfg = list([120 10], [120 29], [120 40], [120 42], [300 60], [300 100], [300 120])
    n = cfg(1); p = cfg(2); d = mk(rw(n, 77 + n + p)); m2 = msr(p);
    for sc = [2*p+1, 2*p+2, m2-1, m2]
        if sc >= n - 4 | sc < 1 then continue; end
        ok = %t; m = "";
        try
            cm = compare_models(d, sc / n, p, 0.3, 0.1, 5, %f, 1.0);
        catch
            ok = %f; m = e1();
        end
        wfok = (n - wfmt(n, p) >= 10);
        expok = (sc >= m2) & (n - sc >= 5) & wfok;
        if ok then
            dfo = cm.results(3).model.df;
            note(msprintf("C n=%d p=%d split=%d (2p+2=%d, reliable=%d): OK outer df=%d", n, p, sc, 2*p+2, m2, dfo));
        else
            note(msprintf("C n=%d p=%d split=%d (2p+2=%d, reliable=%d): REJECT %s", n, p, sc, 2*p+2, m2, part(m, 1:230)));
        end
        ck(ok == expok, msprintf("C compare n=%d p=%d split=%d: outcome matches Tier-2 theory (%s)", n, p, sc, b2s(expok)));
    end
end
// A split below Tier-1: does the advice point at the Tier-2 share the user will actually need?
d300 = mk(rw(300, 777));
try; compare_models(d300, 0.40, 60, 0.3, 0.1, 5, %f, 1.0); catch; m = e1(); end
note("C n=300 p=60 sr=0.40 (split 120 < 2p+2=122): " + part(m, 1:260));
ck(strindex(m, "46%") <> [], "C below-Tier-1 Compare message names the Tier-2 share (>=46%) rather than only the Tier-1 share (41%)");

// ---------- D. legacy walk_forward_validate Tier 2 ----------
for cfg = list([120 10], [120 25], [140 60], [300 100])
    n = cfg(1); p = cfg(2);
    try
        lw = walk_forward_validate(mk(rw(n, 5 + n)), "AR", 3, p);
        dmin = min(lw.fold_train_end - p - 1);
        note(msprintf("D legacy WFV n=%d p=%d: min_train(samples)=%d min fold df=%d (required %d)", n, p, lw.min_train, dmin, mdf(p)));
        ck(dmin >= mdf(p), msprintf("D legacy WFV n=%d p=%d: every fold df >= %d", n, p, mdf(p)));
    catch
        note(msprintf("D legacy WFV n=%d p=%d: REJECT %s", n, p, e1()));
    end
end
min_req_samples = 1000;
lwl = walk_forward_validate(mk(rw(120, 9)), "LR", 3, 10);
clear min_req_samples;
ck(lwl.min_train == 33, "D N-3 caller variable min_req_samples=1000 no longer leaks into LR legacy WFV");

// ---------- E. N-2 rank test ----------
function [rk, kk, ratio, rc] = rank_info(d, p, sc)
    // rebuild the scaled training design exactly as fit_ar_at does
    c = d.close; m = sc - p;
    X = zeros(m, p); y = zeros(m, 1);
    for i = 1:m; X(i, :) = c(i:i+p-1)'; y(i) = c(i+p); end
    pmin = min([X(:); y]); pr = max([X(:); y]) - pmin; if pr < 1e-8 then pr = 1; end
    Xa = [ones(m, 1), (X - pmin) / pr];
    s = svd(Xa); tol = max(size(Xa)) * s(1) * %eps;
    rk = rank(Xa); kk = p + 1; ratio = s($) / tol; rc = rcond(Xa' * Xa);
endfunction
t = (1:120)'; t3 = (1:300)';
sin_det = 100 + 2.5 * sin(t * 0.23) + 0.7 * cos(t * 0.71) + 0.08 * t;
E = list();
E($+1) = list("constant", mk(50 * ones(120, 1)));
E($+1) = list("linear", mk(100 + 0.5 * t));
E($+1) = list("quadratic", mk(100 + 0.2 * t + 0.01 * t.^2));
E($+1) = list("near-const 1e-12 slope", mk(100 + 1e-12 * t));
E($+1) = list("sinusoid-sum (old Test 23 data)", mk(sin_det));
E($+1) = list("sinusoid-sum + 1e-3 noise", mk(sin_det + 1e-3 * (rw(120, 11) - 100 - 0.03 * t)));
E($+1) = list("sinusoid-sum + 1e-6 noise", mk(sin_det + 1e-6 * (rw(120, 11) - 100 - 0.03 * t)));
E($+1) = list("sinusoid-sum + 1e-9 noise", mk(sin_det + 1e-9 * (rw(120, 11) - 100 - 0.03 * t)));
E($+1) = list("sinusoid-sum + 1e-12 noise", mk(sin_det + 1e-12 * (rw(120, 11) - 100 - 0.03 * t)));
E($+1) = list("RW noisy", mk(rw(120, 12345)));
E($+1) = list("RW x 1e-4 (penny scale)", mk(1e-4 * rw(120, 12345)));
E($+1) = list("RW + 1e6 level", mk(1e6 + rw(120, 12345)));
E($+1) = list("RW + 1e9 level", mk(1e9 + rw(120, 12345)));
E($+1) = list("RW rounded to 0.05 (quantized)", mk(round(rw(120, 12345) / 0.05) * 0.05));
stale = rw(40, 5); stale = [stale'; stale'; stale']; E($+1) = list("stale prices (each close repeated 3x)", mk(stale(:)));
E($+1) = list("RW300 (ill-conditioned at p=120)", mk(rw(300, 777)));
E($+1) = list("TECH csv", load_dataset(SRC + "sample_data/tech_growth_stock.csv"));
E($+1) = list("BLUE csv", load_dataset(SRC + "sample_data/blue_chip_stock.csv"));
E($+1) = list("VOL csv", load_dataset(SRC + "sample_data/volatile_stock.csv"));
E($+1) = list("AAPL120 cached", mda_load_mock(SRC + "../../cache/market_data/AAPL_NASDAQ_120.json", "AAPL", "NASDAQ"));
E($+1) = list("INFY120 cached", mda_load_mock(SRC + "../../cache/market_data/INFY_NSE_120.json", "INFY", "NSE"));
for ei = 1:size(E)
    nm = E(ei)(1); d = E(ei)(2); n = d.n;
    if n >= 300 then plist = [10 30 60 120]; else plist = [5 10 30 45]; end
    for p = plist
        sc = round(0.8 * n);
        if p >= 100 then sc = round(0.91 * n); end
        if sc - p < p + 2 | n - p < 20 then continue; end
        try
            r = run_model(d, "AR", sc, p, 0.3, 0.1, 1.0);
            [rk, kk, ratio, rc] = rank_info(d, p, sc);
            txt = strcat(format_model_results(r, r, generate_signal(d.close($), r.next_price, 0.5, -0.5), %f), " | ");
            lab = "none";
            if strindex(txt, "rank-deficient") <> [] then lab = "DEG-rank"; elseif strindex(txt, "zero training residual") <> [] then lab = "DEG-zero-var"; end
            note(msprintf("E %-38s p=%3d: rank %d/%d smin/tol=%9.3g rcond=%8.2g resid_sd=%9.3g PIw=%9.3g flags rank_def=%s degen=%s reliable=%s label=%s", ..
                 nm, p, rk, kk, ratio, rc, r.model.train_residual_std, r.ci_hi - r.ci_lo, b2s(r.is_rank_deficient), b2s(r.is_degenerate_pi), b2s(r.is_statistically_reliable), lab));
        catch
            note(msprintf("E %-38s p=%3d: ERROR %s", nm, p, part(e1(), 1:150)));
        end
    end
end
// Does a degenerate AR still get ranked and VALIDATED by compare_models?
try
    cm = compare_models(mk(sin_det), 0.8, 10, 0.3, 0.1, 5, %f, 1.0);
    note(msprintf("E compare on sinusoid-sum p=10: OK, AR rank_deficient=%s, AR position %d of 4, best=%s", b2s(cm.results(3).is_rank_deficient), find(cm.rank.order == 3), cm.labels(cm.rank.best_idx)));
catch
    note("E compare on sinusoid-sum p=10: REJECT " + e1());
end
try
    cm = compare_models(mk(100 + 0.5 * t), 0.8, 10, 0.3, 0.1, 5, %f, 1.0);
    note(msprintf("E compare on exact linear p=10: OK, AR rank_deficient=%s, AR position %d, best=%s", b2s(cm.results(3).is_rank_deficient), find(cm.rank.order == 3), cm.labels(cm.rank.best_idx)));
catch
    note("E compare on exact linear p=10: REJECT " + e1());
end
mprintf("[%s] SUMMARY: %d passed, %d failed\n", TAG, NP, NF);
