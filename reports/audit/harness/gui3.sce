// GUI probe for N-4, F-10, Tier-1/Tier-2 display and recovery. Network builtins are stubbed.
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
function note(msg); mprintf("[%s] NOTE: %s\n", getenv("SV_TAG","?"), msg); endfunction
function st = host(cmd); global HOSTCALLS; HOSTCALLS = HOSTCALLS + 1; st = 7; endfunction
function r = http_get(varargin); global HTTPCALLS; HTTPCALLS = HTTPCALLS + 1; error("AUDIT: http_get"); endfunction
function r = http_post(varargin); global HTTPCALLS; HTTPCALLS = HTTPCALLS + 1; error("AUDIT: http_post"); endfunction
function s = st(); global gui; s = stripblanks(get(gui.status, "string")); endfunction
function s = res_txt(); global gui; s_ = get(gui.lb_res, "string"); s = strsubst(strcat(s_, " | "), "&nbsp;", " "); endfunction
function b = val(); b = (strindex(res_txt(), "VALIDATED") <> []); endfunction
function s = bs(b); if b then s = "T"; else s = "F"; end; endfunction
function snap(tag)
    global app_state gui
    a = "none"; if has(app_state.analysis) then a = app_state.analysis.name; end
    c = "none"; if has(app_state.cmp) then c = msprintf("lb=%d folds_req=%d used=%d", app_state.cmp.ar_lookback, app_state.cmp.wf.n_req, app_state.cmp.wf.n_used); end
    note(msprintf("%s | analysis=%s | cmp=%s | state lb=%d folds=%d | ed_lb=[%s] ed_folds=[%s] | VALIDATED=%s | status=[%s]", tag, a, c, app_state.ar_lookback, app_state.n_folds, ..
         get(gui.ed_lookback, "string"), get(gui.ed_folds, "string"), bs(val()), part(st(), 1:170)));
endfunction
function csvp = write_csv(n, name)
    l = ["Date,Open,High,Low,Close,Volume"]; x = 4242; lvl = 100;
    for kk = 1:n
        x = modulo(1103515245 * x + 12345, 2147483648); lvl = lvl + 1.6 * (x / 2147483648 - 0.5) + 0.03;
        yy = 2020 + floor((kk - 1) / 336); r = modulo(kk - 1, 336);
        l = [l; msprintf("%04d-%02d-%02d,%.4f,%.4f,%.4f,%.4f,1000", yy, 1 + floor(r / 28), modulo(r, 28) + 1, lvl, lvl + 1, lvl - 1, lvl)];
    end
    csvp = TMPDIR + "/" + name; mputl(l, csvp);
endfunction
function set_lb(v, commit); global gui; set(gui.ed_lookback, "string", v); if commit then on_model_params_changed(); end; endfunction
function set_folds(v, commit); global gui; set(gui.ed_folds, "string", v); if commit then on_model_params_changed(); end; endfunction
function set_model(k); global gui; set(gui.model_popup, "value", k); on_model_changed(); endfunction
function set_box(h, v); set(h, "string", v); endfunction

c120 = write_csv(120, "g3_120.csv");
use_custom_csv(c120); set_model(2); set_lb("10", %t); set_folds("5", %t);

// N-4: fold count edited without Enter
on_compare(); snap("N4 start: compare 5 folds");
set_folds("3", %f); on_run_analysis(); snap("N4 uncommitted folds=3 + Run Analysis");
ck(~has(app_state.cmp) & ~val() & app_state.n_folds == 3, "N-4 Run Analysis with uncommitted fold change drops the 5-fold comparison");
on_compare(); snap("N4 Compare after folds=3");
ck(has(app_state.cmp) & app_state.cmp.wf.n_req == 3 & val(), "N-4 Compare then uses the new fold count");
set_folds("5", %f); on_walk_forward(); snap("N4 uncommitted folds=5 + Walk Forward");
ck(has(app_state.cmp) & app_state.cmp.wf.n_req == 5, "N-4 Walk Forward picks up uncommitted fold count");

// Invalid fold-count and lookback inputs
for v = ["abc", "0", "11", "2.5", "-1", "", "1e1"]
    set_folds(v, %f); had = has(app_state.cmp); on_compare();
    note(msprintf("folds=[%s] Compare -> cmp=%s status=[%s]", v, bs(has(app_state.cmp)), part(st(), 1:110)));
    ck(strindex(st(), "folds must be") <> [] | v == "1e1", "invalid fold count [" + v + "] rejected with message");
end
set_folds("5", %t);
for v = ["abc", "1", "61", "2.5", "", "%nan"]
    set_lb(v, %f); on_run_analysis();
    note(msprintf("lookback=[%s] Run Analysis -> status=[%s]", v, part(st(), 1:100)));
    ck(strindex(st(), "AR lookback must be") <> [], "invalid lookback [" + v + "] rejected with message");
end
set_lb("10", %t);

// F-10: no analysis, invalid / partly invalid strategy boxes
invalidate("all");
set_box(gui.ed_buy, "abc");
on_compare(); snap("F10 Compare, no analysis, Buy=abc");
sig_line = ""; rr = get(gui.lb_res, "string"); for i = 1:size(rr, "*"); if strindex(rr(i), "Signal") <> [] then sig_line = strsubst(rr(i), "&nbsp;", " "); end; end
note("F10 signal line shown: " + sig_line);
ck(has(app_state.cmp) & has(app_state.analysis), "F-10 Compare runs with an invalid Buy box and no prior analysis");
ck(strindex(st(), "default") <> [] | strindex(sig_line, "default") <> [], "F-10 user is told the signal used fallback thresholds");
invalidate("all");
set_box(gui.ed_buy, "2"); set_box(gui.ed_sell, "abc");
on_compare();
sig_line = ""; rr = get(gui.lb_res, "string"); for i = 1:size(rr, "*"); if strindex(rr(i), "Signal") <> [] then sig_line = strsubst(rr(i), "&nbsp;", " "); end; end
note("F10 Buy=2 (valid), Sell=abc -> signal line: " + sig_line + " ; signal.buy_thr=" + string(app_state.signal.buy_thr));
ck(app_state.signal.buy_thr == 2, "F-10 a valid Buy threshold (2) is honoured when only Sell is invalid");
on_run_backtest(); note("F10 Run Backtest with Sell=abc -> " + part(st(), 1:120));
ck(~has(app_state.bt), "F-10 Run Backtest still refuses invalid strategy fields");
set_box(gui.ed_buy, "0.5"); set_box(gui.ed_sell, "-0.5"); on_strategy_changed();
note("F10 after fixing boxes: signal thresholds " + string(app_state.signal.buy_thr) + "/" + string(app_state.signal.sell_thr));

// Tier 1 only: AR(45) on 120 rows
invalidate("all"); set_model(2); set_lb("45", %t);
on_run_analysis(); snap("T1 AR(45)@120 Run Analysis");
ck(has(app_state.analysis) & strindex(res_txt(), "LOW df") <> [] & ~val(), "Tier-1 AR(45)@120 runs standalone, shows LOW df, not VALIDATED");
on_compare(); snap("T1 AR(45)@120 Compare");
ck(~has(app_state.cmp) & has(app_state.analysis) & ~val() & strindex(st(), "Comparison failed") <> [], "Tier-2 Compare refuses AR(45)@120 and keeps the exploratory analysis READY");

// Recovery after failures
set_lb("48", %f); on_compare(); snap("R AR(48)@120 Compare");
ok48 = has(app_state.cmp);
set_lb("49", %f); on_walk_forward(); snap("R AR(49)@120 Walk Forward");
ck(~has(app_state.cmp) & strindex(st(), "failed") <> [], "AR(49)@120 Walk Forward fails cleanly (max reliable WF lookback 48)");
set_lb("10", %f); on_compare(); snap("R back to AR(10) Compare");
ck(has(app_state.cmp) & has(app_state.analysis) & val(), "Recovery: valid Compare after a failed one restores VALIDATED state");
on_run_analysis(); on_run_analysis(); on_compare();
ck(has(app_state.cmp) & val() & size(winsid(), "*") == 1, "Repeated runs after recovery: VALIDATED, one window");
note("AR(48)@120 Compare outcome: cmp=" + bs(ok48));

note(msprintf("network: host() calls=%d http calls=%d", HOSTCALLS, HTTPCALLS));
ck(HOSTCALLS == 0 & HTTPCALLS == 0, "no network attempts");
mprintf("[%s] SUMMARY: %d passed, %d failed\n", getenv("SV_TAG","?"), NP, NF);
