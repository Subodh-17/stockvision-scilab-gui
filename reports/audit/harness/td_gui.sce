// GUI diagnostics probe with the REAL mda_load_config. Only http_get/host/http_post are stubbed.
// The tree under test must be a scratch copy: this script writes dummy config files into its config/ folder.
global gui_quiet gui app_state; gui_quiet = %t;
exec(getenv("SV_SRC", "") + "gui_app.sce", -1);
global GETN GMODE gui app_state APP_DIR; GETN = 0; GMODE = "ok";
funcprot(0);
function st = host(c); st = 7; endfunction
function r = http_post(varargin); error("AUDIT: http_post blocked"); endfunction
function [r, hc] = http_get(u, headers, timeout, follow, verbose)
    global GETN GMODE APP_DIR
    GETN = GETN + 1;
    if GMODE == "ok" then
        hc = 200;
        r = strcat(mgetl(APP_DIR + "sample_data/mock_market_data/mock_twelvedata_infy_nse.json"), "");
    elseif GMODE == "throw_url" then
        error("CURL failed for " + u + " with " + strcat(headers, " "));
    else
        hc = 401;
        r = "{""status"":""error"",""code"":401,""message"":""Authorization: apikey TDGUIKEY777 is invalid""}";
    end
endfunction
function note(m); mprintf("[%s] %s\n", getenv("SV_TAG", "?"), strcat(string(m(:))', " | ")); endfunction
function s = cut(x, n); if length(x) > n then s = part(x, 1:n) + "..."; else s = x; end; endfunction
ROOT = fullpath(APP_DIR + "../../") ; CF = ROOT + "config" + filesep() + "market_data_config.json";
global CF;
function wc(t)
    global CF
    if t == "" then
        if isfile(CF) then mdelete(CF); end
    else
        mputl(t, CF);
    end
endfunction
function g(label, cfgtxt, envv, mode, preset)
    global gui app_state GETN GMODE
    wc(cfgtxt); setenv("TWELVE_DATA_API_KEY", envv); GMODE = mode;
    if preset == "live_empty" then
        set(gui.dataset_popup, "value", 5); on_dataset_changed();
    elseif preset == "bluechip" then
        set(gui.dataset_popup, "value", 2); on_dataset_changed();
    end
    set(gui.ed_symbol, "string", "INFY");
    had = has(app_state.data); g0 = GETN;
    try
        on_fetch_market_data();
    catch
        note("G " + label + " UNCAUGHT " + cut(strcat(lasterror(), " "), 120));
    end
    st = stripblanks(get(gui.status, "string"));
    dq = strcat(app_state.info_dq, " | ");
    leak = "no"; if strindex(st + dq, "TDGUIKEY777") <> [] then leak = "YES"; end
    claim = "-";
    if strindex(dq, "Currently active:") <> [] then claim = "claims-active-dataset"; end
    if strindex(dq, "No Dataset Loaded") <> [] then claim = "says-no-dataset"; end
    note(msprintf("G %-34s preset=%-10s data_before=%s data_after=%s http_get=%d key_leak=%s panel=%s", label, preset, string(had), string(has(app_state.data)), GETN - g0, leak, claim));
    note("    status: " + cut(st, 200));
    if strindex(dq, "Details:") <> [] then
        k = strindex(dq, "Details:"); note("    panel : " + cut(part(dq, k(1):length(dq)), 140));
    end
endfunction
V = "{""provider"":""twelvedata"",""api_key"":""TDGUIKEY777"",""cache_enabled"":false}";
g("no config (example only)", "", "", "ok", "live_empty");
g("malformed JSON", "{""provider"":", "", "ok", "live_empty");
g("array root", "[1,2]", "", "ok", "live_empty");
g("unsupported provider", "{""provider"":""alphavantage"",""api_key"":""TDGUIKEY777""}", "", "ok", "live_empty");
g("provider numeric, key present", "{""provider"":5,""api_key"":""TDGUIKEY777"",""cache_enabled"":false}", "", "ok", "live_empty");
g("placeholder key", "{""provider"":""twelvedata"",""api_key"":""YOUR_ACTUAL_TWELVE_DATA_API_KEY""}", "", "ok", "live_empty");
g("empty key", "{""provider"":""twelvedata"",""api_key"":""""}", "", "ok", "live_empty");
g("invalid key &", "{""provider"":""twelvedata"",""api_key"":""bad&key""}", "", "ok", "live_empty");
g("numeric key", "{""provider"":""twelvedata"",""api_key"":123}", "", "ok", "live_empty");
g("env invalid, no config", "", "bad key", "ok", "live_empty");
g("env placeholder, no config", "", "YOUR_KEY_HERE", "ok", "live_empty");
g("malformed JSON, Blue Chip loaded", "{""provider"":", "", "ok", "bluechip");
g("valid key, fetch ok", V, "", "ok", "live_empty");
g("valid key, http_get throws URL", V, "", "throw_url", "live_empty");
g("valid key, provider echoes key", V, "", "echo", "live_empty");
g("broken config after live INFY loaded", "{""provider"":", "", "ok", "none");
// cleared globals + unrelated working directory, with a VALID config present
wc(V); setenv("TWELVE_DATA_API_KEY", "");
set(gui.dataset_popup, "value", 5); on_dataset_changed();
chdir(TMPDIR); clearglobal MDA_SCRIPT_DIR APP_DIR;
GMODE = "ok"; g0 = GETN;
try; on_fetch_market_data(); catch; note("G cleared-globals UNCAUGHT " + cut(strcat(lasterror(), " "), 120)); end
note(msprintf("G %-34s http_get=%d status: %s", "VALID config, clearglobal + cwd=TMPDIR", GETN - g0, cut(stripblanks(get(gui.status, "string")), 170)));
wc(""); setenv("TWELVE_DATA_API_KEY", "");
note("DONE");
