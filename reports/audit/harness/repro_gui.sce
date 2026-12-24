// GUI callback reproduction harness. SV_SRC=<app dir>, SV_TAG=<label>.
// host/http_get/http_post are intercepted AFTER gui_app.sce loads so no network is possible.
global gui_quiet gui app_state; gui_quiet = %t;
exec(getenv("SV_SRC", "") + "gui_app.sce", -1);   // gui_app.sce runs clear; everything below is defined after it

global NP NF HOSTCALLS HOSTCMDS HTTPCALLS HTTPGETCALLS HTTPPOSTCALLS HTTPPOST_URLS HTTPPOST_HDRS HTTPPOST_FLAGS gui app_state gui_quiet;
NP = 0; NF = 0; HOSTCALLS = 0; HOSTCMDS = []; HTTPCALLS = 0; HTTPGETCALLS = 0; HTTPPOSTCALLS = 0;
HTTPPOST_URLS = []; HTTPPOST_HDRS = []; HTTPPOST_FLAGS = [];
SRC = getenv("SV_SRC", "");
function ck(c, msg)
    global NP NF
    if c then mprintf("[%s] PASS: %s\n", getenv("SV_TAG","?"), msg); NP = NP + 1;
    else mprintf("[%s] FAIL: %s\n", getenv("SV_TAG","?"), msg); NF = NF + 1; end
endfunction
function note(msg)
    mprintf("[%s] NOTE: %s\n", getenv("SV_TAG","?"), msg);
endfunction
function s = status_text()
    global gui
    s = stripblanks(get(gui.status, "string"));
endfunction
function s = lb_first(h)
    s_ = get(h, "string"); s = strsubst(strsubst(s_(1), "&nbsp;", " "), "<html>", "");
endfunction
function s = lb_all(h)
    s_ = get(h, "string"); s = strsubst(strcat(s_, " | "), "&nbsp;", " ");
endfunction
funcprot(0);
function s = ifelse_s(c, a, b)
    if c then s = a; else s = b; end
endfunction
function st = host(cmd)
    global HOSTCALLS HOSTCMDS
    HOSTCALLS = HOSTCALLS + 1; HOSTCMDS = [HOSTCMDS; cmd];
    st = 7;   // simulate curl connect failure; nothing is executed
endfunction
function r = http_get(varargin)
    global HTTPCALLS HTTPGETCALLS
    HTTPCALLS = HTTPCALLS + 1; HTTPGETCALLS = HTTPGETCALLS + 1; error("AUDIT: intercepted http_get");
endfunction
function [r, hc] = http_post(url_p, data_p, headers, timeout, follow, verbose)
    global HTTPCALLS HTTPPOSTCALLS HTTPPOST_URLS HTTPPOST_HDRS HTTPPOST_FLAGS
    HTTPCALLS = HTTPCALLS + 1; HTTPPOSTCALLS = HTTPPOSTCALLS + 1;
    HTTPPOST_URLS = [HTTPPOST_URLS; url_p];
    HTTPPOST_HDRS = [HTTPPOST_HDRS; strcat(headers, " | ")];
    HTTPPOST_FLAGS = [HTTPPOST_FLAGS; msprintf("argc=%d timeout=%s follow=%s verbose=%s", argn(2), string(timeout), string(follow), string(verbose))];
    r = ""; hc = 0;
    error("AUDIT: intercepted http_post");
endfunction
h0 = HOSTCALLS; host("echo probe"); ck(HOSTCALLS == h0 + 1, "host() interception active (user function shadows builtin)");
HOSTCALLS = 0; HOSTCMDS = [];
function r = try_cb(cb)
    // returns "" when callback returns normally, else the uncaught error text
    r = "";
    try
        execstr(cb);
    catch
        r = strcat(lasterror(), " ");
    end
endfunction

mprintf("\n==== Launch / cross-directory ====\n");
note("pwd=" + pwd() + " ; APP_DIR=" + APP_DIR);
ck(has(app_state.data) & size(winsid(), "*") == 1, "GUI launched from a foreign working directory with dataset loaded, one window");

// -------------------------------------------------------------------------
mprintf("\n==== BUG-01: Compare (LR) -> Ridge -> Walk Forward ====\n");
set(gui.dataset_popup, "value", 1); on_dataset_changed();
set(gui.model_popup, "value", 1); on_model_changed();
e = try_cb("on_compare()");
ck(e == "" & has(app_state.cmp) & size(app_state.cmp.M, 1) == 5, "Compare under LR: 5-model comparison (incl. Ridge)");
set(gui.model_popup, "value", 4); on_model_changed();
note("after switching to Ridge: has(cmp)=" + string(has(app_state.cmp)) + ", has(analysis)=" + string(has(app_state.analysis)));
e = try_cb("on_walk_forward()");
ck(e == "", "Walk Forward after switch to Ridge raises no uncaught error" + ..
   ": [" + part(e, 1:min(160, length(e))) + "] status=[" + part(status_text(), 1:min(120, length(status_text()))) + "]");
if has(app_state.cmp) then
    ck(size(app_state.cmp.M, 1) == 5 & app_state.cmp.include_ridge, "Walk Forward under Ridge: comparison contains Ridge (rows=" + string(size(app_state.cmp.M, 1)) + ")");
end
ck(has(app_state.analysis) & app_state.analysis.model_type == "RIDGE", "Walk Forward under Ridge: displayed analysis is Ridge");

mprintf("\n==== BUG-01: Compare (LR) -> Ridge -> Run Analysis (validated flag) ====\n");
set(gui.model_popup, "value", 1); on_model_changed();
try_cb("on_compare()");
set(gui.model_popup, "value", 4); on_model_changed();
e = try_cb("on_run_analysis()");
res_txt = lb_all(gui.lb_res);
validated_shown = strindex(res_txt, "VALIDATED") <> [];
ridge_in_cmp = %f;
if has(app_state.cmp) then ridge_in_cmp = or(app_state.cmp.keys == "RIDGE"); end
ck(e == "" & ~(validated_shown & ~ridge_in_cmp), "Run Analysis (Ridge) after LR-only compare: not labelled VALIDATED unless Ridge is in the comparison (VALIDATED shown=" + string(validated_shown) + ", Ridge in cmp=" + string(ridge_in_cmp) + ")");
// export provenance of validated flag
if has(app_state.analysis) then
    rep_ = [];
    try
        rep_ = build_rep();
    catch
        rep_ = [];
    end
    if typeof(rep_) == "st" then note("build_rep().validated=" + string(rep_.validated) + " ; Ridge in rep.cmp=" + string(ridge_in_cmp)); end
end

mprintf("\n==== BUG-01: other model-switch paths ====\n");
set(gui.model_popup, "value", 4); on_model_changed(); try_cb("on_compare()");
note("Compare under Ridge: rows=" + string(size(app_state.cmp.M, 1)));
set(gui.model_popup, "value", 2); on_model_changed();
note("switch Ridge->AR after 5-model compare: has(cmp)=" + string(has(app_state.cmp)) + " (comparison discarded = conservative)");
e = try_cb("on_run_analysis()");
ck(e == "" & has(app_state.analysis), "Run Analysis AR after Ridge->AR switch works");
set(gui.model_popup, "value", 1); on_model_changed(); try_cb("on_compare()");
set(gui.model_popup, "value", 3); on_model_changed();
ck(has(app_state.cmp) & size(app_state.cmp.M, 1) == 5 & has(app_state.analysis) & app_state.analysis.model_type == "ES", "LR->ES switch keeps the 5-model comparison and valid ES analysis");
e = try_cb("on_walk_forward()");
ck(e == "" & has(app_state.analysis) & app_state.analysis.model_type == "ES", "Walk Forward under ES adopts ES from comparison");
set(gui.model_popup, "value", 4); on_model_changed();
e = try_cb("on_run_analysis()"); e2 = try_cb("on_walk_forward()");
ck(e == "" & e2 == "" & has(app_state.cmp) & size(app_state.cmp.M,1) == 5, "Ridge: Run Analysis then Walk Forward -> 5-model comparison");

// -------------------------------------------------------------------------
mprintf("\n==== BUG-03: synthetic -> Live Market placeholders ====\n");
labels = ["US", "NSE", "BSE"];
for li = 4:6
    set(gui.dataset_popup, "value", 1); on_dataset_changed();
    set(gui.model_popup, "value", 1); on_model_changed();
    on_run_analysis(); try_cb("on_compare()"); try_cb("on_run_backtest()");
    set(gui.dataset_popup, "value", li); on_dataset_changed();
    stale = has(app_state.data) | has(app_state.analysis) | has(app_state.cmp) | has(app_state.bt);
    ck(~stale, "Live " + labels(li-3) + ": no synthetic data/analysis/cmp/bt left in app_state");
    ck(get(gui.ax_main, "visible") == "off" & get(gui.ax_cmp, "visible") == "off" & get(gui.ax_eq, "visible") == "off", "Live " + labels(li-3) + ": all three charts cleared to placeholders");
    ck(get(gui.btn_export, "enable") == "off" & get(gui.btn_run, "enable") == "off", "Live " + labels(li-3) + ": Export and Run disabled");
    ck(strindex(lb_first(gui.lb_res), "No analysis") <> [] & strindex(get(gui.strip, "string"), "not run") <> [], "Live " + labels(li-3) + ": results panel and KPI strip reset");
    note("Live " + labels(li-3) + ": dataset_label()=[" + dataset_label() + "] info_dq=[" + strcat(app_state.info_dq, " ") + "]");
    e = try_cb("on_export()");
    ck(e == "" & strindex(status_text(), "Run Analysis first") <> [], "Live " + labels(li-3) + ": Export callback refuses (" + status_text() + ")");
end
// Fetch Live with no API key while a live placeholder is selected
set(gui.dataset_popup, "value", 4); on_dataset_changed();
e = try_cb("on_fetch_market_data()");
note("Fetch Live without key on empty Live placeholder: err=[" + e + "] info_dq=" + strcat(app_state.info_dq, " / "));
ck(HTTPCALLS == 0, "no http_get attempted without key");

// -------------------------------------------------------------------------
mprintf("\n==== BUG-06: export with malformed strategy parameters ====\n");
set(gui.dataset_popup, "value", 1); on_dataset_changed();
set(gui.model_popup, "value", 1); on_model_changed();
on_run_analysis();
exp_dir = TMPDIR + "/svaudit_exports/"; mkdir(exp_dir);
bad_vals = list(list(gui.ed_buy, "abc", "0.5"), list(gui.ed_sell, "0.9", "-0.5"), list(gui.ed_capital, "-5", "100000"), ..
                list(gui.ed_cost, "11", "0.1"), list(gui.ed_slip, "", "0.05"), list(gui.ed_buy, "1e3", "0.5"), list(gui.ed_capital, "Inf", "100000"));
for bi = 1:size(bad_vals)
    bv = bad_vals(bi);
    set(bv(1), "string", bv(2));
    for ext = [".txt", ".csv", ".pdf"]
        before = size(listfiles(exp_dir), "*");
        e = try_cb("export_to(""" + exp_dir + "bad" + string(bi) + ext + """)");
        after = size(listfiles(exp_dir), "*");
        ck(e <> "" & after == before & strindex(e, "Unknown field") == [], "export_to(" + ext + ") with [" + bv(2) + "] refused, no file written: " + part(e, 1:min(90, length(e))));
    end
    e = try_cb("on_export()");
    ck(e == "" & strindex(status_text(), "Export failed") <> [], "on_export with [" + bv(2) + "]: status=" + part(status_text(), 1:min(100, length(status_text()))));
    set(bv(1), "string", bv(3));
end
// valid export still works
e = try_cb("export_to(""" + exp_dir + "good.txt"")");
ck(e == "" & isfile(exp_dir + "good.txt"), "valid export_to(.txt) still writes the report");
// side effects of invalid params on other callbacks
set(gui.ed_buy, "string", "abc");
set(gui.model_popup, "value", 2); on_model_changed();
e = try_cb("on_compare()");
note("on_compare with invalid Buy: uncaught=[" + e + "] has(cmp)=" + string(has(app_state.cmp)) + " has(analysis)=" + string(has(app_state.analysis)) + " lb_cmp=[" + part(lb_first(gui.lb_cmp), 1:min(60,length(lb_first(gui.lb_cmp)))) + "] status=[" + part(status_text(),1:min(110,length(status_text()))) + "]");
set(gui.ed_buy, "string", "0.5");

// -------------------------------------------------------------------------
mprintf("\n==== BUG-08: no Gemini call from ordinary actions ====\n");
setenv("STOCKVISION_AI_KEY", "FAKEAUDITKEY_0123456789");
TMPF1 = TMPDIR + filesep() + "sv_ai_req.json"; TMPF2 = TMPDIR + filesep() + "sv_ai_resp.txt";
if isfile(TMPF1) then mdelete(TMPF1); end
if isfile(TMPF2) then mdelete(TMPF2); end
set(gui.dataset_popup, "value", 1); on_dataset_changed();
set(gui.model_popup, "value", 1); on_model_changed();
set(gui.ai_mode_popup, "value", 2); on_ai_mode_changed();
HOSTCALLS = 0; HOSTCMDS = [];
acts = ["on_run_analysis()", "on_compare()", "on_walk_forward()", "on_run_backtest()", "on_strategy_changed()", ..
        "show_info_tab(""ai"")", "show_info_tab(""dq"")", "on_model_params_changed()", "on_slider_moved()"];
for ai = 1:size(acts, "*")
    h0 = HOSTCALLS; p0 = HTTPPOSTCALLS; e = try_cb(acts(ai));
    ck(HOSTCALLS == h0 & HTTPPOSTCALLS == p0, "AI mode on, " + acts(ai) + ": no host or http_post call (host=" + ..
       string(HOSTCALLS - h0) + ", post=" + string(HTTPPOSTCALLS - p0) + ")" + ..
       ifelse_s(e <> "", " err=" + e, ""));
end
// AI tab visible + Run Analysis + Compare
show_info_tab("ai"); h0 = HOSTCALLS; p0 = HTTPPOSTCALLS;
try_cb("on_run_analysis()"); try_cb("on_compare()"); try_cb("on_run_backtest()");
ck(HOSTCALLS == h0 & HTTPPOSTCALLS == p0, "AI tab visible + AI mode: Run/Compare/Backtest make no host or http_post call");
// Explicit AI actions
h0 = HOSTCALLS; p0 = HTTPPOSTCALLS; set(gui.ai_mode_popup, "value", 1); on_ai_mode_changed(); set(gui.ai_mode_popup, "value", 2); on_ai_mode_changed();
note("toggling AI mode dropdown while AI tab visible -> host calls=" + string(HOSTCALLS - h0) + ", http_post calls=" + string(HTTPPOSTCALLS - p0) + " (explicit mode change triggers a cloud request)");
h0 = HOSTCALLS; p0 = HTTPPOSTCALLS; e = try_cb("on_explain()");
ck(HOSTCALLS == h0, "Explain Forecast in AI mode issues zero host/curl calls (" + string(HOSTCALLS - h0) + ")");
ck(HTTPPOSTCALLS == p0 + 1, "Explain Forecast in AI mode issues exactly one native http_post call (" + string(HTTPPOSTCALLS - p0) + ")");
ck(size(HOSTCMDS, "*") == 0, "Zero curl/host shell invocations recorded across AI mode checks (no argv secret exposure)");
if size(HTTPPOST_URLS, "*") > 0 then
    last_url = HTTPPOST_URLS($); last_hdr = HTTPPOST_HDRS($); last_flg = HTTPPOST_FLAGS($);
    ck(strindex(last_url, "FAKEAUDITKEY_0123456789") == [] & strindex(last_url, "key=") == [] & ..
       strindex(last_hdr, "x-goog-api-key: FAKEAUDITKEY_0123456789") <> [], ..
       "Explain Forecast native http_post omits key from URL and sends x-goog-api-key header");
    note("http_post args: " + last_flg + " url=" + last_url);
else
    ck(%f, "Explain Forecast native http_post captured request metadata");
end
ck(~isfile(TMPF1) & ~isfile(TMPF2), "AI temp request/response files removed after call");
// Reset intended AI HTTP counts before teardown checks unexpected calls
HTTPPOSTCALLS = 0; HTTPCALLS = HTTPGETCALLS;
ck(strindex(strcat(app_state.info_ai, " "), "FAKEAUDITKEY") == [] & strindex(status_text(), "FAKEAUDITKEY") == [], "fake key not echoed into AI panel / status");
note("AI panel banner after simulated failure: " + strcat(app_state.info_ai(1:min(4, size(app_state.info_ai, "*"))), " / "));
// AI text then overwritten by later ordinary refresh?
had_banner = strindex(strcat(app_state.info_ai, " "), "AI MODE DIAGNOSTIC") <> [];
try_cb("on_strategy_changed()");
set(gui.ed_buy, "string", "0.6"); try_cb("on_strategy_changed()"); try_cb("on_run_backtest()");
note("explicit AI output still shown after Run Backtest: " + string(strindex(strcat(app_state.info_ai, " "), "AI MODE DIAGNOSTIC") <> []) + " (was " + string(had_banner) + ")");
set(gui.ed_buy, "string", "0.5");
set(gui.ai_mode_popup, "value", 1); on_ai_mode_changed();
setenv("STOCKVISION_AI_KEY", "");

// CR stripping in mock response path
mock_p = TMPDIR + filesep() + "svaudit_mock_crlf.json";
mputl("{""candidates"":[{""content"":{""parts"":[{""text"":""Line one\r\nLine two\r\nLine three""}]}}]}", mock_p);
cfgm = ee_default_config(); cfgm.mock_response_file = mock_p;
sn = ee_build_snapshot(app_state.data, app_state.analysis, app_state.naive, [], [], [], struct("buy", 0.5, "sell", -0.5));
[lm, sm, um] = ee_generate_ai_explanation(sn, cfgm);
ck(um == "AI_GEMINI_MOCK" & strindex(strcat(lm, ""), ascii(13)) == [], "mock AI response: CR characters stripped (mode=" + um + ")");

// -------------------------------------------------------------------------
mprintf("\n==== BUG-07: comparison chart axis on zero-error data ====\n");
rows = ["Date,Open,High,Low,Close,Volume"]; s0 = datenum(2025,1,1);
for k = 1:120; v = datevec(s0+k); rows = [rows; msprintf("%04d-%02d-%02d,100,100,100,100,1000", v(1),v(2),v(3))]; end
flat_p = TMPDIR + filesep() + "svaudit_flat.csv"; mputl(rows, flat_p);
use_custom_csv(flat_p);
e = try_cb("on_compare()");
db = gui.ax_cmp.data_bounds;
ck(e == "" & db(2,2) > db(1,2), "flat dataset Compare: comparison chart y-bounds valid [" + string(db(1,2)) + ", " + string(db(2,2)) + "] err=[" + e + "]");
note("flat dataset dq label: " + dataset_label() + " ; provider=" + app_state.dq.provider);
// trend-then-flat: model RMSE > 0 while naive RMSE == 0
rows = ["Date,Open,High,Low,Close,Volume"];
for k = 1:120
    v = datevec(s0+k);
    if k <= 96 then c = 100 + k * 0.5; else c = 148; end
    rows = [rows; msprintf("%04d-%02d-%02d,%.2f,%.2f,%.2f,%.2f,1000", v(1),v(2),v(3), c, c, c, c)];
end
tf_p = TMPDIR + filesep() + "svaudit_trend_flat.csv"; mputl(rows, tf_p);
use_custom_csv(tf_p);
for mk = 1:4
    set(gui.model_popup, "value", mk); on_model_changed();
    e = try_cb("on_run_analysis()");
    if has(app_state.analysis) then
        t = lb_all(gui.lb_res);
        bad = regexp(t, "/(^|[^A-Za-z])(nan|NaN|Nan|Inf|inf)([^A-Za-z]|$)/") <> [];
        ck(e == "" & ~bad, "trend-then-flat " + app_state.model_type + ": results panel has no NaN/Inf (rmse=" + msprintf("%.4f", app_state.analysis.metrics.rmse) + ", naive=" + msprintf("%.4f", app_state.naive.metrics.rmse) + ")");
        if bad then
            s_ = get(gui.lb_res, "string");
            for q = 1:size(s_, "*"); tq = strsubst(s_(q), "&nbsp;", " "); if regexp(tq, "/(^|[^A-Za-z])(nan|NaN|Nan|Inf|inf)([^A-Za-z]|$)/") <> [] then note("   " + tq); end; end
        end
    else
        note("trend-then-flat model " + string(mk) + " analysis error: " + e + " / " + status_text());
    end
end
e = try_cb("on_compare()");
ti = strcat(app_state.info_interp, " | ");
ck(e == "" & regexp(ti, "/(^|[^A-Za-z])(nan|NaN|Nan|Inf|inf)([^A-Za-z]|$)/") == [], "trend-then-flat Compare: interpretation has no NaN/Inf");
ta = strcat(app_state.info_ai, " | ");
ck(regexp(ta, "/(^|[^A-Za-z])(nan|NaN|Nan|Inf|inf)([^A-Za-z]|$)/") == [], "trend-then-flat Compare: AI insights panel has no NaN/Inf");
for q = 1:size(app_state.info_ai, "*"); if regexp(app_state.info_ai(q), "/(^|[^A-Za-z])(nan|NaN|Nan|Inf|inf)([^A-Za-z]|$)/") <> [] then note("   ai: " + app_state.info_ai(q)); end; end
for q = 1:size(app_state.info_interp, "*"); if regexp(app_state.info_interp(q), "/(^|[^A-Za-z])(nan|NaN|Nan|Inf|inf)([^A-Za-z]|$)/") <> [] then note("   interp: " + app_state.info_interp(q)); end; end

// -------------------------------------------------------------------------
mprintf("\n==== BUG-11: Ridge labelling in GUI ====\n");
on_reset();
ck(strindex(get(gui.subtitle, "string"), "Ridge") <> [], "header subtitle mentions Ridge");
ps = get(gui.model_popup, "string"); note("model popup items: " + strcat(ps, " | "));
set(gui.model_popup, "value", 4); on_model_changed(); try_cb("on_compare()");
ck(strindex(lb_all(gui.lb_cmp), "Ridge") <> [] & strindex(lb_all(gui.lb_wf), "Ridge") <> [], "comparison and walk-forward panels show Ridge row");
try_cb("on_about()");

mprintf("\n==== Teardown ====\n");
ck(size(winsid(), "*") == 1, "still exactly one figure");
ck(HTTPCALLS == 0, "no http_get/http_post attempted during harness (" + string(HTTPCALLS) + ")");
delete(gui.fig);
ck(size(winsid(), "*") == 0, "figure closes cleanly");
mprintf("\n[%s] GUI HARNESS SUMMARY: %d pass, %d fail\n", getenv("SV_TAG","?"), NP, NF);
exit(0);
