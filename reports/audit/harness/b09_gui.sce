// BUG-09 GUI / state-management probe. SV_SRC=<app dir ending in />, SV_TAG=<label>.
// Network builtins are shadowed after gui_app.sce loads, so no request can leave the process.
global gui_quiet gui app_state; gui_quiet = %t;
exec(getenv("SV_SRC", "") + "gui_app.sce", -1);

global NP NF HOSTCALLS HTTPCALLS gui app_state gui_quiet;
NP = 0; NF = 0; HOSTCALLS = 0; HTTPCALLS = 0;
funcprot(0);
function ck(c, msg)
    global NP NF
    if c then mprintf("[%s] PASS: %s\n", getenv("SV_TAG","?"), msg); NP = NP + 1;
    else mprintf("[%s] FAIL: %s\n", getenv("SV_TAG","?"), msg); NF = NF + 1; end
endfunction
function note(msg)
    mprintf("[%s] NOTE: %s\n", getenv("SV_TAG","?"), msg);
endfunction
function st = host(cmd)
    global HOSTCALLS
    HOSTCALLS = HOSTCALLS + 1; st = 7;
endfunction
function r = http_get(varargin)
    global HTTPCALLS
    HTTPCALLS = HTTPCALLS + 1; error("AUDIT: intercepted http_get");
endfunction
function r = http_post(varargin)
    global HTTPCALLS
    HTTPCALLS = HTTPCALLS + 1; error("AUDIT: intercepted http_post");
endfunction
function s = st()
    global gui
    s = stripblanks(get(gui.status, "string"));
endfunction
function s = res_txt()
    global gui
    s_ = get(gui.lb_res, "string"); s = strsubst(strcat(s_, " | "), "&nbsp;", " ");
endfunction
function s = cmp_txt()
    global gui
    s_ = get(gui.lb_cmp, "string"); s = strsubst(strcat(s_, " | "), "&nbsp;", " ");
endfunction
function b = shows_validated()
    b = (strindex(res_txt(), "VALIDATED") <> []);
endfunction
function s = bs(b)
    if b then s = "T"; else s = "F"; end
endfunction
function s = snap(tag)
    global app_state gui
    a = "none"; if has(app_state.analysis) then a = app_state.analysis.name; end
    c = "none"; if has(app_state.cmp) then c = msprintf("lb=%d folds_req=%d used=%d", app_state.cmp.ar_lookback, app_state.cmp.wf.n_req, app_state.cmp.wf.n_used); end
    s = msprintf("%s | analysis=%s | cmp=%s | state.lb=%d state.folds=%d | ed_lb=[%s] ed_folds=[%s] | VALIDATED shown=%s | status=[%s]", ..
        tag, a, c, app_state.ar_lookback, app_state.n_folds, get(gui.ed_lookback, "string"), get(gui.ed_folds, "string"), bs(shows_validated()), part(st(), 1:150));
    note(s);
endfunction
function csvp = write_csv(n, name)
    l = ["Date,Open,High,Low,Close,Volume"];
    x = 4242; lvl = 100;
    for kk = 1:n
        x = modulo(1103515245 * x + 12345, 2147483648);
        lvl = lvl + 1.6 * (x / 2147483648 - 0.5) + 0.03;
        yy = 2020 + floor((kk - 1) / 336); r = modulo(kk - 1, 336);
        mm_k = 1 + floor(r / 28); dd_k = modulo(r, 28) + 1;
        l = [l; msprintf("%04d-%02d-%02d,%.4f,%.4f,%.4f,%.4f,1000", yy, mm_k, dd_k, lvl, lvl + 1, lvl - 1, lvl)];
    end
    csvp = TMPDIR + "/" + name;
    mputl(l, csvp);
endfunction
function set_lb(v, commit)
    global gui
    set(gui.ed_lookback, "string", v);
    if commit then on_model_params_changed(); end
endfunction
function set_folds(v, commit)
    global gui
    set(gui.ed_folds, "string", v);
    if commit then on_model_params_changed(); end
endfunction
function set_model(k)
    global gui
    set(gui.model_popup, "value", k); on_model_changed();
endfunction

c120 = write_csv(120, "b09_120.csv");
c300 = write_csv(300, "b09_300.csv");

// ---- S1: lookback edited without Enter, then Run Analysis succeeds -> old comparison must go
use_custom_csv(c120); set_model(2); set_lb("10", %t); set_folds("5", %t);
on_compare(); snap("S1 after AR(10) Compare");
ck(has(app_state.cmp) & shows_validated(), "S1 baseline: AR(10) compare -> VALIDATED");
set_lb("20", %f); on_run_analysis(); snap("S1 after uncommitted lb=20 + Run Analysis");
ck(~has(app_state.cmp) & ~shows_validated() & has(app_state.analysis) & app_state.analysis.name == "AR(20)", "S1 uncommitted lookback: Run Analysis drops AR(10) comparison, AR(20) shown as READY");

// ---- S2: fold count edited without Enter, then Run Analysis -> comparison built with old folds stays VALIDATED
set_lb("10", %t); on_compare(); snap("S2 after Compare with 5 folds");
set_folds("3", %f); on_run_analysis(); snap("S2 after uncommitted folds=3 + Run Analysis");
stale_folds = has(app_state.cmp);
if stale_folds then stale_folds = (app_state.cmp.wf.n_req <> app_state.n_folds); end
note("S2 comparison kept with n_req different from app_state.n_folds: " + bs(stale_folds));
ck(~stale_folds, "S2 uncommitted fold count: Run Analysis does not keep a comparison built with a different fold count");
set_folds("5", %t);

// ---- S3: infeasible AR in GUI (120 rows, lb=60): Run Analysis / Compare / WF fail cleanly
set_lb("10", %t); on_compare(); snap("S3 start (VALIDATED AR(10))");
set_lb("60", %f); on_run_analysis(); snap("S3 uncommitted lb=60 + Run Analysis");
ck(~has(app_state.analysis) & ~has(app_state.cmp) & ~shows_validated() & strindex(st(), "Analysis failed") <> [] & strindex(st(), "impossible") <> [], "S3 Run Analysis AR(60)@120: cleared, clear error");
on_compare(); snap("S3 Compare at lb=60");
ck(~has(app_state.cmp) & strindex(st(), "Comparison failed") <> [], "S3 Compare AR(60)@120 fails cleanly");
on_walk_forward(); snap("S3 Walk Forward at lb=60");
ck(~has(app_state.cmp) & strindex(st(), "Walk-forward failed") <> [], "S3 Walk Forward AR(60)@120 fails cleanly");

// ---- S4: other models while AR lookback is infeasible
for k = [1, 3, 4]
    set_model(k); on_run_analysis();
    nm = "none"; if has(app_state.analysis) then nm = app_state.analysis.name; end
    note("S4 model " + string(k) + " with lb=60 on 120 rows: Run Analysis -> " + nm + " ; status=" + part(st(), 1:100));
    ck(has(app_state.analysis), "S4 model " + string(k) + ": single-model analysis works despite infeasible AR lookback");
    on_compare();
    note("S4 model " + string(k) + " Compare -> cmp=" + bs(has(app_state.cmp)) + " analysis kept=" + bs(has(app_state.analysis)) + " VALIDATED=" + bs(shows_validated()) + " ; " + part(st(), 1:120));
    ck(~has(app_state.cmp) & has(app_state.analysis) & ~shows_validated(), "S4 model " + string(k) + ": failed Compare leaves the valid single-model analysis READY");
end

// ---- S5: F-10 re-check
set_model(1); set_lb("10", %t);
invalidate("all");
set(gui.ed_buy, "string", "abc");
on_compare(); snap("S5a Compare, no analysis, invalid Buy");
ck(~has(app_state.cmp) & strindex(st(), "Comparison failed") <> [] & strindex(cmp_txt(), "No comparison") <> [], "S5a no hidden cmp, panel and state agree");
on_walk_forward(); snap("S5b Walk Forward, no analysis, invalid Buy");
ck(~has(app_state.cmp), "S5b Walk Forward: no hidden cmp");
set(gui.ed_buy, "string", "0.5"); on_run_analysis();
set(gui.ed_buy, "string", "abc");
on_compare(); snap("S5c Compare, analysis exists, invalid Buy");
ck(has(app_state.cmp) & strindex(cmp_txt(), "No comparison") == [], "S5c Compare with analysis present runs and panel shows it (state consistent)");
set(gui.ed_buy, "string", "0.5");

// ---- S6: valid large lookback on 300 rows; model switching and repeated runs
use_custom_csv(c300); set_model(2); set_lb("60", %t);
on_run_analysis(); snap("S6 AR(60)@300 Run Analysis");
ck(has(app_state.analysis) & app_state.analysis.n_train == 180 & app_state.analysis.model.df == 119, "S6 AR(60)@300 standalone n_train=180 df=119");
on_walk_forward(); snap("S6 AR(60)@300 Walk Forward");
ck(has(app_state.cmp) & app_state.cmp.wf.min_train == 122 & app_state.cmp.wf.n_used == 5 & shows_validated(), "S6 WF min_train=122, 5 folds, VALIDATED");
for k = [1, 3, 2, 1, 2]
    set_model(k); on_run_analysis();
end
snap("S6 after switching LR/ES/AR/LR/AR");
ck(has(app_state.analysis) & app_state.analysis.name == "AR(60)" & has(app_state.cmp) & shows_validated(), "S6 switching models keeps the (model-independent) comparison and VALIDATED");
r1 = app_state.analysis.metrics.rmse; on_run_analysis(); on_run_analysis();
ck(abs(app_state.analysis.metrics.rmse - r1) == 0 & size(winsid(), "*") == 1, "S6 repeated Run Analysis deterministic, one window");
set_model(4); snap("S6 switch to Ridge (scope change)");
ck(~has(app_state.cmp), "S6 Ridge switch drops the 4-model comparison");
on_compare(); snap("S6 Ridge Compare at lb=60");
ck(has(app_state.cmp) & size(app_state.cmp.M, 1) == 5, "S6 5-model Compare with AR(60)@300 succeeds");

// ---- S7: invalid lookback text
set_lb("abc", %f); on_compare(); snap("S7 Compare with lookback text abc");
ck(~has(app_state.cmp) & strindex(st(), "AR lookback must be") <> [], "S7 invalid lookback text rejected with message, cmp cleared");
set_lb("2.5", %f); on_run_analysis(); snap("S7 Run Analysis with lookback 2.5");
ck(strindex(st(), "AR lookback must be") <> [], "S7 fractional lookback rejected");
set_lb("61", %f); on_run_analysis(); snap("S7 Run Analysis with lookback 61");
ck(strindex(st(), "AR lookback must be") <> [], "S7 lookback 61 rejected (GUI cap 2..60)");

note(msprintf("network: host() calls=%d http calls=%d", HOSTCALLS, HTTPCALLS));
ck(HOSTCALLS == 0 & HTTPCALLS == 0, "no network attempts during the BUG-09 GUI scenarios");
mprintf("[%s] SUMMARY: %d passed, %d failed\n", getenv("SV_TAG","?"), NP, NF);
