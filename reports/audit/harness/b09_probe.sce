// BUG-09 independent probe: AR(p) requirements, fold-by-fold walk-forward evidence,
// reproduction matrix, feasibility sweep, adversarial inputs. Engine only, no GUI, no I/O.
// Env: SV_SRC=<dir with model_engine.sce, ending in />, SV_TAG=<label>, SV_SWEEP=1 to run sweeps.
SRC = getenv("SV_SRC", "");
TAG = getenv("SV_TAG", "?");
exec(SRC + "model_engine.sce", -1);
funcprot(0);
global NP NF;
NP = 0; NF = 0;
function ck(c, msg)
    global NP NF
    if c then mprintf("[%s] PASS: %s\n", getenv("SV_TAG","?"), msg); NP = NP + 1;
    else mprintf("[%s] FAIL: %s\n", getenv("SV_TAG","?"), msg); NF = NF + 1; end
endfunction
function note(msg)
    mprintf("[%s] NOTE: %s\n", getenv("SV_TAG","?"), msg);
endfunction
function s = e1()
    s = strcat(lasterror(), " ");
    if length(s) > 260 then s = part(s, 1:260) + "..."; end
endfunction
function s = b2s(b)
    if b then s = "T"; else s = "F"; end
endfunction

// ---------- deterministic data (independent of the repo test generator) ----------
function d = mk(c)
    n = size(c, "*"); c = c(:);
    d = struct();
    d.close = c; d.open = c; d.high = c + 1; d.low = c - 1;
    d.volume = 1000 * ones(n, 1);
    d.dates = string((1:n)');
    d.n = n; d.warnings = repmat("", 0, 1);
endfunction
function c = rw(n, seed)
    // LCG-driven random walk with drift (deterministic, platform independent)
    x = seed; c = zeros(n, 1); lvl = 100;
    for k = 1:n
        x = modulo(1103515245 * x + 12345, 2147483648);
        u = x / 2147483648 - 0.5;
        lvl = lvl + 1.6 * u + 0.03;
        c(k) = lvl;
    end
endfunction

// ---------- wrappers that never throw ----------
function [ok, r, msg] = t_rm(d, typ, sc, p)
    ok = %f; r = []; msg = "";
    try
        r = run_model(d, typ, sc, p, 0.3, 0.1, 1.0); ok = %t;
    catch
        msg = e1();
    end
endfunction
function [ok, w, msg] = t_wf(d, nreq, p, rid)
    ok = %f; w = []; msg = "";
    try
        w = walk_forward_all(d, nreq, p, 0.3, 0.1, rid, 1.0); ok = %t;
    catch
        msg = e1();
    end
endfunction
function [ok, c, msg] = t_cmp(d, sr, p, nf, rid)
    ok = %f; c = []; msg = "";
    try
        c = compare_models(d, sr, p, 0.3, 0.1, nf, rid, 1.0); ok = %t;
    catch
        msg = e1();
    end
endfunction
function [ok, w, msg] = t_wfv(d, typ, nf, p)
    ok = %f; w = []; msg = "";
    try
        w = walk_forward_validate(d, typ, nf, p, 1.0); ok = %t;
    catch
        msg = e1();
    end
endfunction
function [ok, m, msg] = t_fit(d, p, si)
    ok = %f; m = []; msg = "";
    try
        m = fit_ar_at(d, p, si); ok = %t;
    catch
        msg = e1();
    end
endfunction

// ---------- independent OLS (raw prices, no scaling) ----------
function [rmse, np, lo, hi, df, rk] = ind_ar(c, p, sc)
    // trains on targets close(p+1..sc), tests targets close(sc+1..n)
    n = size(c, "*"); c = c(:);
    m = sc - p;
    X = zeros(m, p + 1); y = zeros(m, 1);
    for i = 1:m
        X(i, :) = [1, c(i:i+p-1)']; y(i) = c(i+p);
    end
    b = X \ y;
    rk = rank(X);
    nt = n - sc;
    Xt = zeros(nt, p + 1);
    for j = 1:nt
        t = sc + j;
        Xt(j, :) = [1, c(t-p:t-1)'];
    end
    pred = Xt * b;
    rmse = sqrt(mean((c(sc+1:n) - pred).^2));
    df = m - (p + 1);
    s2 = sum((y - X * b).^2) / max(df, 1);
    x0 = [1, c(n-p+1:n)'];
    np = x0 * b;
    [Qh, Rh] = qr(X, "e");
    if rk == p + 1 then
        h = norm(Rh' \ x0')^2;
    else
        h = x0 * pinv(X' * X) * x0';
    end
    tc = cdft("T", max(df, 1), 0.975, 0.025);
    lo = np - tc * sqrt(s2 * (1 + h)); hi = np + tc * sqrt(s2 * (1 + h));
endfunction

function pf = feas_sa(n, p)
    pf = (n >= max(2*p + 7, p + 20));
endfunction
function mt = wf_mt(n, p)
    mt = max([round(0.4 * n), 40, p + 30, 2*p + 2]);
endfunction

mprintf("[%s] ===== BUG-09 probe start =====\n", TAG);
c120 = rw(120, 12345); c300 = rw(300, 777);
d120 = mk(c120); d300 = mk(c300);

// =====================================================================
// A. Reproduction matrix
// =====================================================================
MAT = [120 10; 120 28; 120 29; 120 30; 300 30; 300 60; 300 100; 300 120];
for ri = 1:size(MAT, 1)
    n = MAT(ri, 1); p = MAT(ri, 2);
    if n == 120 then d = d120; c = c120; else d = d300; c = c300; end
    pre = "M(" + string(n) + "," + string(p) + ")";
    sa_min_n = max(2*p + 7, p + 20); mt = wf_mt(n, p);
    note(msprintf("%s theory: standalone n_min=%d feasible=%s, min split_cal=%d (share>=%.4f), WF min_train=%d feasible=%s max_folds=%d", ..
         pre, sa_min_n, b2s(feas_sa(n, p)), 2*p+2, (2*p+2)/n, mt, b2s(n - mt >= 10), floor((n - mt) / 10)));
    // standalone at 0.80 and at the exact minimum split, one below, at max split
    for sc = [round(0.8 * n), 2*p + 1, 2*p + 2, 2*p + 3, n - 5, n - 4]
        [ok, r, msg] = t_rm(d, "AR", sc, p);
        if ok then
            [irm, inp, ilo, ihi, idf, irk] = ind_ar(c, p, sc);
            note(msprintf("%s SA split_cal=%d OK n_train=%d df=%d next=%.4f PI=[%.4f, %.4f] width=%.4f | indep rmse diff=%.2e next diff=%.2e width diff=%.2e rank=%d/%d", ..
                 pre, sc, r.n_train, r.model.df, r.next_price, r.ci_lo, r.ci_hi, r.ci_hi - r.ci_lo, ..
                 abs(r.metrics.rmse - irm), abs(r.next_price - inp), abs((r.ci_hi - r.ci_lo) - (ihi - ilo)), irk, p + 1));
            ck(r.n_train == sc - p & r.model.df == sc - 2*p - 1 & r.model.df >= 1, pre + " SA split " + string(sc) + ": n_train=sc-p and df=sc-2p-1>=1");
            ck(abs(r.metrics.rmse - irm) < 1e-6 * max(1, irm) & abs(r.next_price - inp) < 1e-6 * abs(inp), pre + " SA split " + string(sc) + ": matches independent raw-price OLS");
            ck(abs((r.ci_hi - r.ci_lo) - (ihi - ilo)) < 1e-6 * (ihi - ilo) & r.ci_lo < r.next_price & r.next_price < r.ci_hi, pre + " SA split " + string(sc) + ": PI matches independent t-interval");
        else
            note(msprintf("%s SA split_cal=%d REJECT: %s", pre, sc, msg));
            exp_ok = feas_sa(n, p) & sc >= 2*p + 2 & sc <= n - 5;
            ck(~exp_ok, pre + " SA split " + string(sc) + ": rejection expected by theory");
        end
    end
    for sr = [0.5, 0.8, 0.95]
        for rid = [%f, %t]
            [ok, cm, msg] = t_cmp(d, sr, p, 5, rid);
            if ok then
                note(msprintf("%s CMP sr=%.2f ridge=%s OK split_cal=%d AR rmse=%.4f wf_used=%d best=%s", pre, sr, b2s(rid), cm.split_cal, cm.M(3,1), cm.wf.n_used, cm.labels(cm.rank.best_idx)));
            else
                note(msprintf("%s CMP sr=%.2f ridge=%s REJECT: %s", pre, sr, b2s(rid), msg));
            end
            exp_ok = feas_sa(n, p) & round(n * sr) >= 2*p + 2 & round(n * sr) <= n - 5 & (n - mt >= 10);
            ck(ok == exp_ok, pre + " CMP sr=" + string(sr) + " ridge=" + b2s(rid) + ": outcome matches theory (" + b2s(exp_ok) + ")");
        end
    end
    // walk-forward, fold by fold
    for nreq = [5, 10]
        [ok, w, msg] = t_wf(d, nreq, p, %t);
        if ~ok then
            note(msprintf("%s WF nreq=%d REJECT: %s", pre, nreq, msg));
            ck(n - mt < 10, pre + " WF nreq=" + string(nreq) + ": rejection expected by theory");
            continue;
        end
        ck(w.min_train == mt & w.n_used == min(nreq, floor((n - mt) / 10)), pre + " WF nreq=" + string(nreq) + ": min_train=" + string(mt) + " n_used=" + string(w.n_used));
        allgood = %t;
        for f = 1:w.n_used
            te = w.train_end(f); tz = w.test_end(f);
            ds = slice_data(d, tz);
            [ok2, rf, msg2] = t_rm(ds, "AR", te, p);
            [irm, inp, ilo, ihi, idf, irk] = ind_ar(c(1:tz), p, te);
            if ok2 then
                okf = (te - p >= p + 2) & (rf.model.df == te - 2*p - 1) & (rf.model.df >= 1) & (tz - te >= 10) & (tz - p >= 20) & ..
                      abs(rf.metrics.rmse - w.fold_rmse(f, 3)) < 1e-12 & abs(irm - w.fold_rmse(f, 3)) < 1e-6 * max(1, irm) & ..
                      rf.ci_lo < rf.next_price & rf.next_price < rf.ci_hi & ~isnan(rf.ci_lo) & ~isinf(rf.ci_hi);
                note(msprintf("%s WF nreq=%d fold %d: cal_train=1..%d test=%d..%d (n_test=%d) slice_n=%d lag_rows=%d ar_train=%d k=%d df=%d horizon=1-step PI=[%.3f,%.3f] t=%.3f rmse=%.4f indep=%.4f rank=%d %s", ..
                     pre, nreq, f, te, te+1, tz, tz-te, tz, p, te-p, p+1, rf.model.df, rf.ci_lo, rf.ci_hi, student_t_crit(rf.model.df, 0.05), w.fold_rmse(f,3), irm, irk, b2s(okf)));
            else
                okf = %f;
                note(msprintf("%s WF nreq=%d fold %d: refit FAILED %s", pre, nreq, f, msg2));
            end
            allgood = allgood & okf;
        end
        ck(allgood, pre + " WF nreq=" + string(nreq) + ": every fold has ar_train>=p+2, df>=1, >=10 test rows, finite PI, RMSE = independent OLS on truncated data");
        ck(~or(isnan(w.fold_rmse)) & size(w.fold_rmse, 2) == 5, pre + " WF nreq=" + string(nreq) + ": 5-model fold table finite");
    end
    // legacy validator
    [ok, lw, msg] = t_wfv(d, "AR", 5, p);
    if ok then
        dfs = lw.fold_train_end - p - 1;
        note(msprintf("%s legacy WFV AR 5 folds OK min_train(samples)=%d train_end=%s min df=%d test sizes=%s", pre, lw.min_train, ..
             strcat(string(lw.fold_train_end'), ","), min(dfs), strcat(string((lw.fold_test_end - lw.fold_train_end)'), ",")));
        ck(min(dfs) >= 1 & lw.min_train == max([20, round((n - p) * 0.3), p + 2]), pre + " legacy WFV: min_train=max(20,0.3(n-p),p+2) and df>=1");
    else
        note(msprintf("%s legacy WFV REJECT: %s", pre, msg));
    end
end

// =====================================================================
// B. Boundaries around the standalone minimum dataset length
// =====================================================================
for p = [2, 10, 13, 14, 20, 30, 56]
    nmin = max(2*p + 7, p + 20);
    for n = [nmin - 1, nmin, nmin + 1]
        d = mk(rw(n, 99 + p));
        best = %f; msgs = "";
        for sc = max(1, 2*p + 2):n - 5
            [ok, r, msg] = t_rm(d, "AR", sc, p);
            if ok then best = %t; break; end
        end
        [ok5, r5, msg5] = t_rm(d, "AR", n - 5, p);
        if ~ok5 then msgs = msg5; end
        note(msprintf("B p=%d n=%d (n_min=%d): any valid split=%s; split=n-5 -> %s %s", p, n, nmin, b2s(best), b2s(ok5), msgs));
        ck(best == (n >= nmin), "B p=" + string(p) + " n=" + string(n) + ": feasibility == (n >= max(2p+7,p+20))");
    end
end

// =====================================================================
// C. Lookback adversarial inputs across every entry point
// =====================================================================
bad = list(0, 1, -5, 2.5, 10 + 1e-9, %nan, %inf, -%inf, [], [10 20], "10", %t, 10 + 0*%i, 10 + %i, int8(10), 1e6);
names = ["0", "1", "-5", "2.5", "10+1e-9", "NaN", "Inf", "-Inf", "[]", "[10 20]", "string 10", "%t", "10+0i", "10+1i", "int8(10)", "1e6"];
for bi = 1:size(bad)
    lb = bad(bi);
    [o1, r1, m1] = t_rm(d120, "AR", 96, lb);
    [o2, r2, m2] = t_cmp(d120, 0.8, lb, 5, %f);
    [o3, r3, m3] = t_wf(d120, 5, lb, %f);
    [o4, r4, m4] = t_wfv(d120, "AR", 5, lb);
    [o5, r5, m5] = t_fit(d120, lb, 60);
    note(msprintf("C lb=%s: run_model=%s [%s] | compare=%s [%s] | wf_all=%s | wf_validate=%s [%s] | fit_ar_at=%s [%s]", ..
         names(bi), b2s(o1), m1, b2s(o2), part(m2, 1:90), b2s(o3), b2s(o4), part(m4, 1:90), b2s(o5), part(m5, 1:90)));
    should_reject = %t;
    if names(bi) == "10+0i" then should_reject = %f; end
    if should_reject then
        ck(~o1 & ~o2 & ~o3 & ~o4 & ~o5, "C lb=" + names(bi) + ": rejected by all 5 AR entry points");
    end
end
// LR / ES / Ridge / Naive must not depend on the AR lookback in run_model
for lb = [60, 200]
    okall = %t; s = "";
    for typ = ["NAIVE", "LR", "ES", "RIDGE"]
        [o, r, m] = t_rm(d120, typ, 96, lb);
        okall = okall & o; s = s + typ + "=" + b2s(o) + " ";
    end
    [oa, ra, ma] = t_rm(d120, "AR", 96, lb);
    [oc, rc, mc] = t_cmp(d120, 0.8, lb, 5, %t);
    note(msprintf("C2 lb=%d: %s AR=%s compare=%s [%s]", lb, s, b2s(oa), b2s(oc), part(mc, 1:160)));
    ck(okall, "C2 lb=" + string(lb) + ": non-AR models unaffected by an infeasible AR lookback in run_model");
end

// =====================================================================
// D. Degenerate / non-finite data
// =====================================================================
dc = mk(50 * ones(120, 1));
dn = mk(100 + 1e-12 * (1:120)');
dl = mk(100 + 0.5 * (1:120)');
dq = mk(100 + 0.002 * ((1:120)').^2);
lbl = ["constant", "near-constant 1e-12 slope", "exact linear", "exact quadratic"];
D = list(dc, dn, dl, dq);
for di = 1:4
    for p = [10, 30]
        [ok, r, msg] = t_rm(D(di), "AR", 96, p);
        if ok then
            [irm, inp, ilo, ihi, idf, irk] = ind_ar(D(di).close, p, 96);
            note(msprintf("D %s p=%d: SA OK df(reported)=%d rank(design)=%d of %d next=%.6f PI width=%.3e resid_std=%.3e", ..
                 lbl(di), p, r.model.df, irk, p + 1, r.next_price, r.ci_hi - r.ci_lo, r.model.train_residual_std));
        else
            note(msprintf("D %s p=%d: SA REJECT %s", lbl(di), p, msg));
        end
        [okw, w, msgw] = t_wf(D(di), 5, p, %t);
        if okw then
            note(msprintf("D %s p=%d: WF OK folds=%d AR fold rmse=%s", lbl(di), p, w.n_used, strcat(msprintf("%.2e\n", w.fold_rmse(:, 3)), ",")));
        else
            note(msprintf("D %s p=%d: WF REJECT %s", lbl(di), p, msgw));
        end
    end
end
for pos = [1, 50, 120]
    for v = [%nan, %inf, -%inf]
        dd = d120; dd.close(pos) = v;
        [o1, r1, m1] = t_rm(dd, "AR", 96, 10);
        [o2, r2, m2] = t_wf(dd, 5, 10, %f);
        [o3, r3, m3] = t_wfv(dd, "AR", 3, 10);
        [o4, r4, m4] = t_fit(dd, 10, 60);
        [o5, r5, m5] = t_rm(dd, "LR", 96, 10);
        note(msprintf("D close(%d)=%s: AR run_model=%s wf_all=%s wf_validate=%s fit_ar_at=%s | LR run_model=%s", pos, string(v), b2s(o1), b2s(o2), b2s(o3), b2s(o4), b2s(o5)));
        ck(~o1 & ~o2 & ~o3 & ~o4, "D close(" + string(pos) + ")=" + string(v) + ": every AR entry point rejects");
    end
end

// =====================================================================
// E. Messages: impossible vs raise-share advice, hints
// =====================================================================
[ok, r, m] = t_rm(d120, "AR", 96, 60); note("E n=120 p=60 run_model: " + m);
ck(~ok & strindex(m, "impossible") <> [] & strindex(m, "train share") == [] & strindex(m, "max lookback for 120 rows is 56") <> [], "E impossible AR(60)@120: no train-share advice, max lookback 56");
[ok, r, m] = t_rm(d300, "AR", 240, 120); note("E n=300 p=120 sc=240: " + m);
ck(~ok & strindex(m, "Raise the train share") <> [] & strindex(m, "81%") <> [], "E AR(120)@300 sc=240: advises >=81% train share");
d111 = mk(rw(111, 5));
[ok, r, m] = t_rm(d111, "AR", round(111 * 0.95), 52); note("E n=111 p=52 sc=round(0.95n)=105: " + m);
[ok2, r2, m2] = t_rm(d111, "AR", 106, 52);
note("E n=111 p=52 sc=106 (unreachable with slider max 0.95): ok=" + b2s(ok2));
d45 = mk(rw(45, 3));
[ok, w, m] = t_wf(d45, 5, 3, %f); note("E n=45 p=3 walk_forward_all: " + m);
ck(~ok, "E n=45: walk-forward infeasible for every lookback (40-row floor)");
[ok, w, m] = t_wf(d120, 5, 55, %f); note("E n=120 p=55 walk_forward_all: " + m);
ck(~ok & strindex(m, "max lookback for walk-forward on 120 rows is 54") <> [], "E WF hint at n=120 says 54");
[ok, w, m] = t_wf(d120, 5, 54, %f);
if ok then
    ck(w.n_used == 1, "E WF p=54 at n=120: exactly 1 fold");
else
    note("E WF p=54 at n=120: " + m);
    ck(%f, "E WF p=54 at n=120: exactly 1 fold");
end

// =====================================================================
// F. Legacy validator: fold counts and scope leakage via exists()
// =====================================================================
for nf = [0, -1, 2.5, %nan]
    [ok, w, m] = t_wfv(d120, "AR", nf, 10);
    if ok then
        note(msprintf("F legacy WFV n_folds=%s: OK (n_folds stored=%s, min_train=%d)", string(nf), string(w.n_folds), w.min_train));
    else
        note(msprintf("F legacy WFV n_folds=%s: REJECT %s", string(nf), m));
    end
end
[ok, w0, m] = t_wfv(d120, "LR", 3, 10);
min_req_samples = 1000;
[ok2, w1, m2] = t_wfv(d120, "LR", 3, 10);
clear min_req_samples;
if ok & ok2 then
    note(msprintf("F legacy LR WFV min_train: without caller var=%d, with caller min_req_samples=1000 -> %d", w0.min_train, w1.min_train));
    ck(w0.min_train == w1.min_train, "F legacy LR WFV unaffected by a caller variable named min_req_samples");
else
    note("F legacy LR WFV with caller min_req_samples=1000: ok=" + b2s(ok2) + " msg=" + m2);
    ck(ok2, "F legacy LR WFV unaffected by a caller variable named min_req_samples");
end

// =====================================================================
// G. Exhaustive feasibility sweeps (optional, slow)
// =====================================================================
if getenv("SV_SWEEP", "0") == "1" then
    mism = 0; tot = 0; dfbad = 0;
    for n = 22:140
        cn = rw(n, 4242 + n); dn_ = mk(cn);
        for p = 2:min(75, n)
            tot = tot + 1;
            pf = feas_sa(n, p);
            [okA, rA, mA] = t_rm(dn_, "AR", n - 5, p);
            okM = %f; okB = %f;
            if 2*p + 2 <= n - 5 then
                [okM, rM, mM] = t_rm(dn_, "AR", 2*p + 2, p);
                if okM then
                    if rM.model.df <> 1 then dfbad = dfbad + 1; end
                end
                [okB, rB, mB] = t_rm(dn_, "AR", 2*p + 1, p);
            end
            if (okA <> pf) | (pf & ~okM) | okB then
                mism = mism + 1;
                if mism <= 10 then note(msprintf("G SA mismatch n=%d p=%d theory=%s max-split=%s min-split=%s below=%s %s", n, p, b2s(pf), b2s(okA), b2s(okM), b2s(okB), mA)); end
            end
        end
    end
    note(msprintf("G SA sweep: %d (n,p) configs, %d mismatches vs n>=max(2p+7,p+20); df at split=2p+2 not 1: %d", tot, mism, dfbad));
    ck(mism == 0 & dfbad == 0, "G standalone feasibility sweep n=22..140, p=2..75: theory exact (necessary and sufficient)");

    wtot = 0; wmis = 0; fbad = 0; nfolds_tot = 0;
    for n = [50, 60, 71, 72, 90, 120, 150, 200, 300]
        cn = rw(n, 9000 + n); dn_ = mk(cn);
        pmax = min(n - 40, floor((n - 12) / 2));
        if n > 150 then
            plist = unique([2:9:pmax, max(2, pmax - 3):pmax + 3]);
        else
            plist = 2:max(2, pmax + 3);
        end
        for p = plist
            wtot = wtot + 1;
            mt = wf_mt(n, p); pf = (n - mt >= 10);
            [ok, w, m] = t_wf(dn_, 10, p, %t);
            if ok <> pf then
                wmis = wmis + 1;
                if wmis <= 10 then note(msprintf("G WF mismatch n=%d p=%d theory=%s actual=%s %s", n, p, b2s(pf), b2s(ok), m)); end
            end
            if ok then
                nfolds_tot = nfolds_tot + w.n_used;
                ar_tr = w.train_end - p; dfv = ar_tr - p - 1; tn = w.test_end - w.train_end;
                if or(dfv < 1) | or(tn < 10) | or(w.test_end - p < 20) | w.test_end($) <> n | or(isnan(w.fold_rmse)) then
                    fbad = fbad + 1;
                end
                if or(w.train_end(2:$) <= w.train_end(1:$-1)) then fbad = fbad + 1; end
            end
        end
    end
    note(msprintf("G WF sweep: %d configs, %d folds inspected, %d feasibility mismatches, %d configs with an invalid fold", wtot, nfolds_tot, wmis, fbad));
    ck(wmis == 0 & fbad == 0, "G walk-forward sweep: feasibility == (n - min_train >= 10) and every fold valid");
end

mprintf("[%s] SUMMARY: %d passed, %d failed\n", TAG, NP, NF);
