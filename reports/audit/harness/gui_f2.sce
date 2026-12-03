// Counts host() and http_post() during AI-mode GUI actions, using the same stubbing approach as repro_gui.sce.
global gui_quiet gui app_state; gui_quiet = %t;
exec(getenv("SV_SRC", "") + "gui_app.sce", -1);
global HOSTC HTTPC LASTURL LASTHDR gui app_state;
HOSTC = 0; HTTPC = 0; LASTURL = ""; LASTHDR = [];
funcprot(0);
function st = host(cmd); global HOSTC; HOSTC = HOSTC + 1; st = 7; endfunction
function [r, c] = http_post(url, data, headers, timeout, follow, verbose)
    global HTTPC LASTURL LASTHDR
    HTTPC = HTTPC + 1; LASTURL = url; LASTHDR = headers;
    mprintf("STUB http_post called: follow=%s verbose=%s timeout=%s nargs=%d\n", string(follow), string(verbose), string(timeout), argn(2));
    error("AUDIT: intercepted http_post");
endfunction
setenv("STOCKVISION_AI_KEY", "AUDITDUMMY-GUI-KEY-777");
set(gui.ai_mode_popup, "value", 2); on_ai_mode_changed();
on_run_analysis();
h0 = HOSTC; p0 = HTTPC; show_info_tab("ai"); set(gui.ai_mode_popup, "value", 1); on_ai_mode_changed(); set(gui.ai_mode_popup, "value", 2); on_ai_mode_changed();
mprintf("TOGGLE with AI tab visible: host=%d http_post=%d\n", HOSTC - h0, HTTPC - p0);
h0 = HOSTC; p0 = HTTPC; on_explain();
mprintf("EXPLAIN: host=%d http_post=%d key_in_url=%s key_in_header=%s status_has_key=%s panel_has_key=%s\n", HOSTC - h0, HTTPC - p0, ..
    string(strindex(LASTURL, "AUDITDUMMY") <> []), string(or(LASTHDR == "x-goog-api-key: AUDITDUMMY-GUI-KEY-777")), ..
    string(strindex(get(gui.status, "string"), "AUDITDUMMY") <> []), string(strindex(strcat(app_state.info_ai, " "), "AUDITDUMMY") <> []));
setenv("STOCKVISION_AI_KEY", "");
