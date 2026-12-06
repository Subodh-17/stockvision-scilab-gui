// Twelve Data configuration probe. Builds a throwaway project tree in TMPDIR with DUMMY keys only.
// http_get is replaced by a recording stub, so no request can leave the process.
// Env: SV_SRC=<app dir ending in />, SV_TAG=<label>
SRC = getenv("SV_SRC", ""); TAG = getenv("SV_TAG", "?");
funcprot(0);
function note(m)
    if m == [] then m = "(empty)"; end
    mprintf("[%s] %s\n", getenv("SV_TAG", "?"), strcat(string(m(:))', " | "));
endfunction
function s = j(v); if v == [] then s = ""; else s = strcat(string(v(:))', " | "); end; endfunction
function s = cut(x, n); if length(x) > n then s = part(x, 1:n) + "..."; else s = x; end; endfunction

sep = filesep();
TREE = TMPDIR + sep + "tdtree" + sep; APPD = TREE + "01_Source_Code" + sep + "scilab_gui_app" + sep;
UNREL = TMPDIR + sep + "unrelated" + sep; DECOY = TMPDIR + sep + "decoy" + sep;
global TREE APPD UNREL DECOY;
mkdir(TREE); mkdir(TREE + "01_Source_Code"); mkdir(APPD); mkdir(TREE + "config"); mkdir(TREE + "cache");
mkdir(UNREL); mkdir(DECOY); mkdir(DECOY + "config");
copyfile(SRC + "market_data_adapter.sce", APPD + "market_data_adapter.sce");
copyfile(SRC + "model_engine.sce", APPD + "model_engine.sce");
copyfile(SRC + "../../config/market_data_config.json.example", TREE + "config" + sep + "market_data_config.json.example");
CFG = TREE + "config" + sep + "market_data_config.json"; DOTENV = TREE + ".env";
mputl("{""provider"":""twelvedata"",""api_key"":""TDDECOYKEY999"",""base_url"":""http://decoy.invalid""}", DECOY + "config" + sep + "market_data_config.json");

function wcfg(txt)
    global CFGP
    if txt == "" then
        if isfile(CFGP) then mdelete(CFGP); end
    else
        mputl(txt, CFGP);
    end
endfunction
function wenv(txt)
    global DOTENVP
    if txt == "" then
        if isfile(DOTENVP) then mdelete(DOTENVP); end
    else
        mputl(txt, DOTENVP);
    end
endfunction
global CFGP DOTENVP; CFGP = CFG; DOTENVP = DOTENV;
function s = mk(k)
    // which dummy key (if any) ended up selected
    s = "none";
    for m = ["TDJSONKEY111", "TDDOTENV222", "TDENVKEY333", "TDDECOYKEY999"]
        if k == m then s = m; end
    end
    if s == "none" & k <> "" then s = "OTHER(" + string(length(k)) + " chars)"; end
endfunction
function s = lab(p)
    global TREE APPD UNREL DECOY
    s = p;
    if p == "" then s = "(empty)"; return; end
    try; p = fullpath(p); catch; noop_ = 0; end
    for pr = list(list(APPD, "TREE/app/"), list(TREE, "TREE/"), list(UNREL, "UNREL/"), list(DECOY, "DECOY/"), list(TMPDIR, "TMPDIR/"))
        pf = fullpath(pr(1));
        if part(p, 1:length(pf)) == pf then s = pr(2) + part(p, length(pf)+1:length(p)); return; end
    end
endfunction
function load_adapter()
    global APPD
    exec(APPD + "market_data_adapter.sce", -1);
endfunction
function r = cfgline(cfg)
    r = msprintf("key=%-14s state=%-11s source=%-34s err=[%s]", mk(cfg.api_key), cfg.key_state, cut(lab(cfg.config_source), 34), cut(lab(cfg.config_error), 90));
endfunction

exec(APPD + "market_data_adapter.sce", -1);
setenv("TWELVE_DATA_API_KEY", "");

// ---------------- A. path resolution x working directory x global state ----------------
wcfg("{""provider"":""twelvedata"",""api_key"":""TDJSONKEY111""}"); wenv("");
for cw = list(list(TREE, "TREE"), list(APPD, "TREE/app"), list(UNREL, "UNREL"), list(DECOY, "DECOY"))
    for gm = ["loaded", "clearglobal", "APP_DIR bogus string", "APP_DIR numeric", "clearglobal + re-exec"]
        chdir(cw(1));
        exec(APPD + "market_data_adapter.sce", -1);
        if gm == "clearglobal" then clearglobal MDA_SCRIPT_DIR APP_DIR; end
        if gm == "APP_DIR bogus string" then clearglobal MDA_SCRIPT_DIR APP_DIR; global APP_DIR; APP_DIR = "C:\nonexistent_dir\"; end
        if gm == "APP_DIR numeric" then clearglobal MDA_SCRIPT_DIR APP_DIR; global APP_DIR; APP_DIR = 5; end
        if gm == "clearglobal + re-exec" then clearglobal MDA_SCRIPT_DIR APP_DIR; exec(APPD + "market_data_adapter.sce", -1); end
        try
            ad = mda_adapter_dir(); rt = mda_project_root(); cfg = mda_load_config();
            note(msprintf("A cwd=%-8s globals=%-22s adapter_dir=%-12s root=%-10s %s", cw(2), gm, lab(ad), lab(rt), cfgline(cfg)));
        catch
            note(msprintf("A cwd=%-8s globals=%-22s CRASH %s", cw(2), gm, cut(j(lasterror()), 120)));
        end
        clearglobal APP_DIR;
    end
end
chdir(UNREL); exec(APPD + "market_data_adapter.sce", -1);

// ---------------- B. precedence matrix (cwd = UNREL, adapter loaded) ----------------
JS = list( ..
  list("absent", ""), ..
  list("valid", "{""provider"":""twelvedata"",""api_key"":""TDJSONKEY111""}"), ..
  list("empty key", "{""provider"":""twelvedata"",""api_key"":""""}"), ..
  list("no key field", "{""provider"":""twelvedata""}"), ..
  list("placeholder", "{""provider"":""twelvedata"",""api_key"":""YOUR_ACTUAL_TWELVE_DATA_API_KEY""}"), ..
  list("invalid key &", "{""provider"":""twelvedata"",""api_key"":""bad&key""}"), ..
  list("null key", "{""provider"":""twelvedata"",""api_key"":null}"), ..
  list("numeric key", "{""provider"":""twelvedata"",""api_key"":12345}"), ..
  list("malformed", "{""provider"":""twelvedata"",""api_key"":""TDJSONKEY111"""), ..
  list("array root", "[1,2,3]"), ..
  list("empty file", " "), ..
  list("unsupported provider", "{""provider"":""alphavantage"",""api_key"":""TDJSONKEY111""}"), ..
  list("provider numeric", "{""provider"":5,""api_key"":""TDJSONKEY111""}"));
DS = list(list("absent", ""), list("valid", "TWELVE_DATA_API_KEY=TDDOTENV222"), list("invalid", "TWELVE_DATA_API_KEY=bad key"), list("placeholder", "TWELVE_DATA_API_KEY=YOUR_KEY_HERE"));
ES = list(list("unset", ""), list("valid", "TDENVKEY333"), list("placeholder", "YOUR_TWELVE_DATA_API_KEY_HERE"), list("invalid", "a&b"), list("blank", "   " + ascii(9)));
for a = 1:size(JS)
    for b = 1:size(DS)
        for c = 1:size(ES)
            wcfg(JS(a)(2)); wenv(DS(b)(2)); setenv("TWELVE_DATA_API_KEY", ES(c)(2));
            try
                cfg = mda_load_config();
                note(msprintf("B json=%-20s dotenv=%-11s env=%-11s -> %s", JS(a)(1), DS(b)(1), ES(c)(1), cfgline(cfg)));
            catch
                note(msprintf("B json=%-20s dotenv=%-11s env=%-11s -> CRASH %s", JS(a)(1), DS(b)(1), ES(c)(1), cut(j(lasterror()), 100)));
            end
        end
    end
end
setenv("TWELVE_DATA_API_KEY", ""); wenv("");

// custom_path cases
wcfg("{""provider"":""twelvedata"",""api_key"":""TDJSONKEY111""}");
MISSING = TMPDIR + sep + "no_such_cfg.json";
for ev = list(list("unset", ""), list("valid", "TDENVKEY333"))
    setenv("TWELVE_DATA_API_KEY", ev(2));
    note("B custom=missing file env=" + ev(1) + " -> " + cfgline(mda_load_config(MISSING)));
    note("B custom=directory env=" + ev(1) + " -> " + cfgline(mda_load_config(TREE + "config")));
    note("B custom=valid file env=" + ev(1) + " -> " + cfgline(mda_load_config(CFG)));
    note("B custom=blank string env=" + ev(1) + " -> " + cfgline(mda_load_config("   ")));
end
setenv("TWELVE_DATA_API_KEY", "");

// ---------------- C. key validation ----------------
VK = list( ..
  list("plain", "TDKEYabc123"), list("lead/trail spaces", "  TDKEYabc123  "), list("tab+CRLF edges", ascii(9) + "TDKEYabc123" + ascii(13) + ascii(10)), ..
  list("double quotes", """TDKEYabc123"""), list("single quotes", "''TDKEYabc123''"), list("quotes+inner spaces", """  TDKEYabc123  """), ..
  list("inner space", "TDKEY abc"), list("inner TAB", "TDKEY" + ascii(9) + "abc"), list("inner CR", "TDKEY" + ascii(13) + "abc"), list("inner LF", "TDKEY" + ascii(10) + "abc"), ..
  list("DEL 127", "TDKEY" + ascii(127)), list("&", "TDKEY&x=1"), list("?", "TDKEY?x"), list("#", "TDKEY#x"), list("=", "TDKEY=x"), ..
  list("%26 encoded &", "TDKEY%26symbol%3DMSFT"), list("slash", "TDKEY/../x"), list("plus", "TDKEY+x"), list("semicolon", "TDKEY;x"), list("backslash", "TDKEY\x"), ..
  list("non-ASCII", "TDKEYé"), list("1 char", "x"), list("demo", "demo"), list("10k chars", strcat(repmat("A", 1, 10000))), ..
  list("placeholder upper", "YOUR_KEY_HERE"), list("placeholder mixed", "Your_Twelve_Data_Api_Key_Here"), list("placeholder quoted", """your_api_key"""), ..
  list("placeholder spaced", "  REPLACE_ME  "), list("README-style <YOUR_KEY>", "<YOUR_KEY>"), list("xxxx", "xxxxxxxx"), ..
  list("numeric", 12345), list("boolean", %t), list("vector", ["a", "b"]), list("empty matrix", []));
for vi = 1:size(VK)
    [ck, st, er] = mda_validate_key_value(VK(vi)(2));
    leak = "no";
    if typeof(VK(vi)(2)) == "string" & size(VK(vi)(2), "*") == 1 & length(VK(vi)(2)) > 3 then
        if strindex(er, "TDKEY") <> [] then leak = "YES"; end
    end
    note(msprintf("C %-24s -> state=%-11s clean_len=%-5d err_echoes_key=%s err=[%s]", VK(vi)(1), st, length(ck), leak, cut(er, 80)));
end

// ---------------- D. .env parsing ----------------
wcfg("{""provider"":""twelvedata"",""api_key"":""""}");
DV = list( ..
  list("plain", "TWELVE_DATA_API_KEY=TDDOTENV222"), list("export prefix", "export TWELVE_DATA_API_KEY=TDDOTENV222"), ..
  list("spaces around =", "TWELVE_DATA_API_KEY = TDDOTENV222"), list("double-quoted", "TWELVE_DATA_API_KEY=""TDDOTENV222"""), ..
  list("inline comment", "TWELVE_DATA_API_KEY=TDDOTENV222 # my key"), list("CRLF line", "TWELVE_DATA_API_KEY=TDDOTENV222" + ascii(13)), ..
  list("UTF-8 BOM first line", ascii([239 187 191]) + "TWELVE_DATA_API_KEY=TDDOTENV222"), list("lowercase name", "twelve_data_api_key=TDDOTENV222"), ..
  list("duplicate (2nd wins?)", ["TWELVE_DATA_API_KEY=TDDOTENV222"; "TWELVE_DATA_API_KEY=TDSECONDKEY"]), list("empty value", "TWELVE_DATA_API_KEY="), ..
  list("other vars first", ["# comment"; "FOO=bar"; ""; "TWELVE_DATA_API_KEY=TDDOTENV222"]), list("value with =", "TWELVE_DATA_API_KEY=TDDOTENV222=x"));
for di = 1:size(DV)
    wenv(DV(di)(2));
    cfg = mda_load_config();
    note(msprintf("D %-24s -> %s", DV(di)(1), cfgline(cfg)));
end
wenv("");
// .env picked up from an unrelated working directory?
wcfg(""); mputl("TWELVE_DATA_API_KEY=TDDOTENV222", UNREL + ".env");
chdir(UNREL); note("D .env only in UNRELATED cwd (repo has no key) -> " + cfgline(mda_load_config()));
mdelete(UNREL + ".env");
chdir(DECOY); note("D cwd=DECOY (has config/market_data_config.json), repo config absent -> " + cfgline(mda_load_config()));
chdir(UNREL);

// ---------------- E. fetch guard with a recording http_get stub ----------------
global LASTURL LASTHDRS LASTFOL LASTVERB GETCALLS STUBMODE;
LASTURL = ""; LASTHDRS = []; LASTFOL = %t; LASTVERB = %t; GETCALLS = 0; STUBMODE = "ok";
function [r, hc] = http_get(u, headers, timeout, follow, verbose)
    global LASTURL LASTHDRS LASTFOL LASTVERB GETCALLS STUBMODE SRC_G
    GETCALLS = GETCALLS + 1; LASTURL = u; LASTHDRS = headers; LASTFOL = follow; LASTVERB = verbose;
    if STUBMODE == "ok" then
        hc = 200;
        r = strcat(mgetl(SRC_G + "sample_data/mock_market_data/mock_twelvedata_infy_nse.json"), "");
    elseif STUBMODE == "throw_url" then
        error("CURL failed for " + u + " with " + strcat(headers, " "));
    elseif STUBMODE == "echo_key" then
        hc = 401;
        h_str = strcat(headers, " ");
        k = "UNKNOWN";
        p = strindex(h_str, "apikey ");
        if p <> [] then k = stripblanks(part(h_str, p(1)+7:length(h_str))); end
        r = "{""status"":""error"",""code"":401,""message"":""Authorization: apikey " + k + " is invalid or expired""}";
    end
endfunction
global SRC_G; SRC_G = SRC;
function fe(label, cfgjson, envv, mode)
    global LASTURL GETCALLS STUBMODE
    wcfg(cfgjson); setenv("TWELVE_DATA_API_KEY", envv); STUBMODE = mode;
    g0 = GETCALLS; LASTURL = "";
    try
        d = mda_fetch_market_data("INFY", "NSE", 120, %t);
        res = "OK n=" + string(d.n);
    catch
        e = j(lasterror()); res = "ERROR [" + cut(e, 110) + "]";
        if strindex(e, "TDJSONKEY111") <> [] | strindex(e, "TDENVKEY333") <> [] then res = res + " **KEY IN ERROR**"; end
    end
    hostpart = LASTURL;
    k = strindex(LASTURL, "/time_series"); if k <> [] then hostpart = part(LASTURL, 1:k(1)-1); end
    note(msprintf("E %-40s http_get calls=%d url_host=[%s] -> %s", label, GETCALLS - g0, hostpart, res));
endfunction
V = "{""provider"":""twelvedata"",""api_key"":""TDJSONKEY111"",""cache_enabled"":false}";
fe("valid JSON key", V, "", "ok");
fe("invalid JSON key, no env", "{""provider"":""twelvedata"",""api_key"":""bad&key"",""cache_enabled"":false}", "", "ok");
fe("invalid JSON key + valid env", "{""provider"":""twelvedata"",""api_key"":""bad&key"",""cache_enabled"":false}", "TDENVKEY333", "ok");
fe("malformed JSON + valid env", "{""provider"":", "TDENVKEY333", "ok");
fe("unsupported provider + valid env", "{""provider"":""alphavantage"",""api_key"":""TDJSONKEY111"",""cache_enabled"":false}", "TDENVKEY333", "ok");
fe("provider numeric + valid env", "{""provider"":5,""api_key"":""TDJSONKEY111"",""cache_enabled"":false}", "TDENVKEY333", "ok");
fe("placeholder only", "{""provider"":""twelvedata"",""api_key"":""YOUR_KEY_HERE"",""cache_enabled"":false}", "", "ok");
fe("base_url plain http", "{""provider"":""twelvedata"",""api_key"":""TDJSONKEY111"",""cache_enabled"":false,""base_url"":""http://plain.invalid""}", "", "ok");
fe("base_url userinfo host confusion", "{""provider"":""twelvedata"",""api_key"":""TDJSONKEY111"",""cache_enabled"":false,""base_url"":""https://api.twelvedata.com@evil.invalid""}", "", "ok");
fe("base_url other host + env key", "{""provider"":""twelvedata"",""api_key"":"""",""cache_enabled"":false,""base_url"":""https://evil.invalid""}", "TDENVKEY333", "ok");
fe("base_url with ?query", "{""provider"":""twelvedata"",""api_key"":""TDJSONKEY111"",""cache_enabled"":false,""base_url"":""https://api.twelvedata.com/x?y=1#""}", "", "ok");
fe("http_get throws error containing URL", V, "", "throw_url");
fe("provider 401 payload echoes key", V, "", "echo_key");
setenv("TWELVE_DATA_API_KEY", "");
// cache contents after a successful fetch with caching on
wcfg("{""provider"":""twelvedata"",""api_key"":""TDJSONKEY111"",""cache_enabled"":true}"); STUBMODE = "ok";
try; d = mda_fetch_market_data("INFY", "NSE", 120, %t); catch; noop_ = 0; end
cf = listfiles(TREE + "cache" + sep + "market_data");
hit = %f; for i = 1:size(cf, "*"); if strindex(strcat(mgetl(TREE + "cache" + sep + "market_data" + sep + cf(i)), " "), "TDJSONKEY111") <> [] then hit = %t; end; end
note("E cache files written: " + j(cf) + " ; any contains the key: " + string(hit));
// sanitizer
for sv = list(list("query apikey", "u?symbol=X&apikey=TDJSONKEY111&e=1"), list("APIKEY upper", "APIKEY=TDJSONKEY111"), list("Authorization header", "Authorization: apikey TDJSONKEY111"), ..
              list("bare key", "bad TDJSONKEY111 here"), list("key lowercased", "bad tdjsonkey111"), list("partial key", "bad TDJSONKEY1..."), list("percent-encoded", "apikey%3DTDJSONKEY111"))
    o = mda_sanitize_error(sv(2), "TDJSONKEY111");
    lk = "masked"; if strindex(convstr(o, "u"), "TDJSONKEY1") <> [] then lk = "LEAKS"; end
    note(msprintf("S %-22s -> %s [%s]", sv(1), lk, cut(o, 70)));
end
note("DONE");
