// Independent reproduction harness (engine / adapter / explanation; no GUI).
// Run with env SV_SRC=<dir containing model_engine.sce etc.>, SV_TAG=<label>.
// Writes only into TMPDIR (Scilab session temp dir).
SRC = getenv("SV_SRC", "");
TAG = getenv("SV_TAG", "?");
exec(SRC + "model_engine.sce", -1);
exec(SRC + "market_data_adapter.sce", -1);
exec(SRC + "explanation_engine.sce", -1);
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
function s = safe_err()
    s = strcat(lasterror(), " ");
endfunction
T = TMPDIR + filesep() + "svaudit_";
function b = has_bad_tok(txt)
    // word-boundary NaN/Inf detection (avoids matching PROVENANCE, Information, ...)
    b = (regexp(txt, "/(^|[^A-Za-z])(nan|NaN|Nan|NAN|Inf|inf|INF)([^A-Za-z]|$)/") <> []);
endfunction

function p = write_rows(fname, rows)
    p = TMPDIR + filesep() + "svaudit_" + fname;
    mputl(rows, p);
endfunction

// =====================================================================
mprintf("\n==== BUG-05: calendar arithmetic (iso_to_days vs datenum) ====\n");
if exists("iso_to_days") then
    nbad = 0; ntot = 0;
    base_off = datenum(1970,1,1);
    for y = [1600 1700 1899 1900 1999 2000 2001 2023 2024 2025 2100 2400]
        for m = 1:12
            dim = [31 28 31 30 31 30 31 31 30 31 30 31];
            dd = dim(m); if m == 2 & modulo(y,4)==0 & (modulo(y,100)<>0 | modulo(y,400)==0) then dd = 29; end
            for d = 1:dd
                ntot = ntot + 1;
                if iso_to_days(y, m, d) <> datenum(y, m, d) - base_off then nbad = nbad + 1; end
            end
        end
    end
    ck(nbad == 0, "iso_to_days matches Scilab datenum() for " + string(ntot) + " dates across 12 years incl. 1600/1700/1900/2000/2100/2400 (mismatches=" + string(nbad) + ")");
else
    note("iso_to_days does not exist in this build");
end

// gap scenarios: [start, end, expected_gap_flag] computed independently with datenum
function n = gaps_for(d1, d2, tag)
    rows = ["Date,Open,High,Low,Close,Volume"];
    // 30 consecutive valid days ending at d1 (we use day steps of 1), then d2, then 5 days after d2
    [y1,m1,dd1,ok1] = parse_iso_date(d1); [y2,m2,dd2,ok2] = parse_iso_date(d2);
    s1 = datenum(y1,m1,dd1); s2 = datenum(y2,m2,dd2);
    for k = 29:-1:0
        v = datevec(s1 - k); rows = [rows; msprintf("%04d-%02d-%02d,100,101,99,100,1000", v(1), v(2), v(3))];
    end
    for k = 0:4
        v = datevec(s2 + k); rows = [rows; msprintf("%04d-%02d-%02d,100,101,99,100,1000", v(1), v(2), v(3))];
    end
    p = write_rows("gap_" + tag + ".csv", rows);
    dd = load_dataset(p);
    n = dd.quality.date_gaps;
endfunction
cases = ["2025-02-20","2025-03-04","0","nonleap Feb->Mar 12d";
         "2025-02-20","2025-03-06","0","nonleap Feb->Mar 14d";
         "2025-02-20","2025-03-07","1","nonleap Feb->Mar 15d";
         "2024-02-20","2024-03-05","0","leap Feb->Mar 14d";
         "2024-02-20","2024-03-06","1","leap Feb->Mar 15d";
         "2024-12-20","2025-01-03","0","year boundary 14d";
         "2024-12-20","2025-01-04","1","year boundary 15d";
         "2025-04-16","2025-04-30","0","30-day month 14d";
         "2025-01-17","2025-01-31","0","31-day month 14d";
         "1900-02-20","1900-03-07","1","1900 (non-leap century) 15d";
         "2000-02-20","2000-03-05","0","2000 (leap century) 14d"];
for i = 1:size(cases, 1)
    try
        g = gaps_for(cases(i,1), cases(i,2), string(i));
        ck(g == strtod(cases(i,3)), "gap " + cases(i,4) + " " + cases(i,1) + "->" + cases(i,2) + ": expected " + cases(i,3) + " got " + string(g));
    catch
        ck(%f, "gap " + cases(i,4) + " raised: " + safe_err());
    end
end

mprintf("\n==== BUG-05: descending CSV alignment ====\n");
rows = ["Date,Open,High,Low,Close,Volume"];
// 40 rows newest-first; close encodes day-of-sequence; a 22-day hole in the middle
seq_dates = []; s0 = datenum(2025,1,1);
for k = 1:20; seq_dates = [seq_dates; s0 + k]; end
for k = 1:20; seq_dates = [seq_dates; s0 + 42 + k]; end
for k = 40:-1:1
    v = datevec(seq_dates(k)); c = 100 + k;
    rows = [rows; msprintf("%04d-%02d-%02d,%d,%d,%d,%d,%d", v(1), v(2), v(3), c, c+1, c-1, c, 1000+k)];
end
p = write_rows("desc_align.csv", rows);
dd = load_dataset(p);
aligned = %t;
for k = 1:dd.n
    [yy,mm,dk,okk] = parse_iso_date(dd.dates(k));
    if datenum(yy,mm,dk) <> seq_dates(k) | dd.close(k) <> 100 + k | dd.volume(k) <> 1000 + k | dd.open(k) <> 100+k then aligned = %f; end
end
ck(aligned, "descending CSV: after sort every row date/open/close/volume stays aligned");
ck(dd.quality.date_gaps == 1, "descending CSV: genuine 23-day gap detected after sort (got " + string(dd.quality.date_gaps) + ")");
ck(~dd.quality.was_chronological, "descending CSV: flagged as not chronological");

mprintf("\n==== BUG-05: ISO date strictness ====\n");
dts = ["2025-02-29","0"; "2024-02-29","1"; "1900-02-29","0"; "2000-02-29","1"; "2025-13-01","0"; "2025-00-10","0";
       "2025-01-00","0"; "2025-1-01","0"; "+202-01-01","0"; "2025-+1-01","0"; "20.5-01-01","0"; "2025-01-+1","0";
       "2025/01/01","0"; " 2025-01-01 ","1"; "2025-01-1a","0"; "-025-01-01","0"; "2025-01-01T0","0"; "0000-01-01","?"];
for i = 1:size(dts,1)
    [yy,mm,dk,okk] = parse_iso_date(dts(i,1));
    if dts(i,2) == "?" then
        note("parse_iso_date(""" + dts(i,1) + """) -> ok=" + string(okk) + " (year 0 acceptance; informational)");
    else
        ck(okk == (dts(i,2) == "1"), "parse_iso_date(""" + dts(i,1) + """) ok=" + string(okk) + " expected " + dts(i,2));
    end
end

mprintf("\n==== BUG-05: UTF-8 BOM ====\n");
// (a) the repo test's construction: ascii([239 187 191]) written via mputl
p_fake = write_rows("bom_fake.csv", [ascii([239 187 191]) + "Date,Open,High,Low,Close,Volume"; "2025-01-01,1,2,1,1,5"]);
fd = mopen(p_fake, "rb"); b = mget(6, "uc", fd); mclose(fd);
note("bytes written by mputl(ascii([239 187 191])+...): " + strcat(string(b), " ") + " (real BOM is 239 187 191)");
// (b) real BOM file: written byte-exact by the shell harness, path passed via env
real_bom = getenv("SV_REAL_BOM", "");
if real_bom <> "" & isfile(real_bom) then
    ll = mgetl(real_bom);
    c1 = ascii(part(ll(1), 1));
    note("mgetl on real BOM file: first line length=" + string(length(ll(1))) + ", first char code(s)=" + strcat(string(c1), " ") + ", startsWithDate=" + string(part(ll(1),1:4) == "Date"));
    try
        db = load_dataset(real_bom);
        ck(db.n == 32, "real byte-level UTF-8 BOM CSV loads (n=" + string(db.n) + ")");
    catch
        ck(%f, "real byte-level UTF-8 BOM CSV loads -- raised: " + safe_err());
    end
end
real_bom_crlf = getenv("SV_REAL_BOM_CRLF", "");
if real_bom_crlf <> "" & isfile(real_bom_crlf) then
    try
        db = load_dataset(real_bom_crlf);
        ck(db.n == 32, "real UTF-8 BOM + CRLF CSV (Excel style) loads (n=" + string(db.n) + ")");
    catch
        ck(%f, "real UTF-8 BOM + CRLF CSV loads -- raised: " + safe_err());
    end
end

// =====================================================================
mprintf("\n==== BUG-04: adapter JSON robustness ====\n");
function res = mkpayload_json(vals_json)
    res = fromJSON("{""meta"":{""symbol"":""T"",""exchange"":""NASDAQ"",""currency"":""USD"",""exchange_timezone"":""UTC""},""values"":" + vals_json + ",""status"":""ok""}");
endfunction
function js = bars_json(n, numeric)
    s0 = datenum(2025,1,1); parts = [];
    for k = n:-1:1
        v = datevec(s0 + k); ds = msprintf("%04d-%02d-%02d", v(1), v(2), v(3)); c = 100 + k;
        if numeric then
            parts = [parts; msprintf("{""datetime"":""%s"",""open"":%d,""high"":%d,""low"":%d,""close"":%d,""volume"":%d}", ds, c, c+1, c-1, c, 1000)];
        else
            parts = [parts; msprintf("{""datetime"":""%s"",""open"":""%d"",""high"":""%d"",""low"":""%d"",""close"":""%d"",""volume"":""%d""}", ds, c, c+1, c-1, c, 1000)];
        end
    end
    js = "[" + strcat(parts, ",") + "]";
endfunction
scen = list();
scen($+1) = list("string OHLCV (canonical)", bars_json(35, %f), "ok");
scen($+1) = list("numeric OHLCV via fromJSON", bars_json(35, %t), "ok");
js_het = bars_json(35, %f); js_het = part(js_het, 1:length(js_het)-1) + ",{""datetime"":""2024-12-01"",""open"":""1""}]";
scen($+1) = list("heterogeneous bars (one missing fields)", js_het, "ok");
js_mix = bars_json(35, %f); js_mix = part(js_mix, 1:length(js_mix)-1) + ",5,""junk"",null]";
scen($+1) = list("list with number/string/null elements", js_mix, "ok_or_clean_error");
scen($+1) = list("values = null", "null", "clean_error");
scen($+1) = list("values = string", """abc""", "clean_error");
scen($+1) = list("values = number", "7", "clean_error");
scen($+1) = list("values = object", "{""a"":1}", "clean_error");
scen($+1) = list("values = []", "[]", "clean_error");
js_nulls = bars_json(35, %f); js_nulls = part(js_nulls, 1:length(js_nulls)-1) + ",{""datetime"":""2024-12-01"",""open"":null,""high"":null,""low"":null,""close"":null,""volume"":null}]";
scen($+1) = list("bar with null OHLCV fields", js_nulls, "ok");
for i = 1:size(scen)
    sc = scen(i);
    outcome = "";
    try
        r = mkpayload_json(sc(2));
        dd = mda_parse_timeseries_response(r, "T", "NASDAQ", %f);
        outcome = "ok n=" + string(dd.n);
        okc = (part(sc(3),1:2) == "ok");
    catch
        e = safe_err();
        outcome = "error: " + part(e, 1:min(160, length(e)));
        clean = (strindex(e, "Market data") <> []);
        okc = (sc(3) <> "ok") & clean;
        if (sc(3) == "clean_error" | sc(3) == "ok_or_clean_error") & ~clean then outcome = "UNCLEAN " + outcome; end
    end
    ck(okc, "adapter: " + sc(1) + " -> " + outcome);
end
// provider error payload shapes
errs = list();
errs($+1) = list("status=error code=429 numeric", "{""status"":""error"",""code"":429,""message"":""rate""}");
errs($+1) = list("status=error code as string", "{""status"":""error"",""code"":""429"",""message"":""rate""}");
errs($+1) = list("status=error message numeric", "{""status"":""error"",""code"":500,""message"":42}");
errs($+1) = list("status numeric", "{""status"":1,""values"":[]}");
errs($+1) = list("status null", "{""status"":null,""values"":[]}");
for i = 1:size(errs)
    sc = errs(i);
    try
        r = fromJSON(sc(2));
        dd = mda_parse_timeseries_response(r, "T", "NASDAQ", %f);
        ck(%f, "adapter error payload: " + sc(1) + " -> unexpectedly parsed");
    catch
        e = safe_err();
        ck(strindex(e, "Market data") <> [], "adapter error payload: " + sc(1) + " -> " + part(e, 1:min(150, length(e))));
    end
end
// adapter gap/calendar consistency with engine (Feb->Mar 12 days)
parts = [];
for dd_ = 15:-1:4; parts = [parts; msprintf("{""datetime"":""2025-03-%02d"",""open"":""100"",""high"":""101"",""low"":""99"",""close"":""100"",""volume"":""1000""}", dd_)]; end
for dd_ = 20:-1:1; parts = [parts; msprintf("{""datetime"":""2025-02-%02d"",""open"":""100"",""high"":""101"",""low"":""99"",""close"":""100"",""volume"":""1000""}", dd_)]; end
try
    da = mda_parse_timeseries_response(mkpayload_json("[" + strcat(parts, ",") + "]"), "T", "NASDAQ", %f);
    ck(da.quality.date_gaps == 0, "adapter: 12-day Feb->Mar gap not flagged (got " + string(da.quality.date_gaps) + ")");
catch
    ck(%f, "adapter Feb->Mar parse raised: " + safe_err());
end

mprintf("\n==== BUG-04/BUG-08: config sanitization ====\n");
kcases = list(list("null", "null", ""), list("number", "12345", ""), list("array", "[""a"",""b""]", ""), ..
              list("object", "{""x"":1}", ""), list("empty", """""", ""), list("spaces", """   """, ""), ..
              list("quoted", """\""abcd1234\""""", "abcd1234"), list("single-quoted", """''abcd1234''""", "abcd1234"), ..
              list("padded", """  abcd1234  """, "abcd1234"), list("placeholder", """YOUR_TWELVE_DATA_API_KEY_HERE""", ""), ..
              list("bool", "true", ""));
for i = 1:size(kcases)
    kc = kcases(i);
    pth = TMPDIR + filesep() + "svaudit_cfg_" + string(i) + ".json";
    mputl("{""provider"":""twelvedata"",""api_key"":" + kc(2) + "}", pth);
    try
        cf = mda_load_config(pth);
        ck(typeof(cf.api_key) == "string" & cf.api_key == kc(3), "mda_load_config api_key " + kc(1) + " -> [" + string(cf.api_key) + "] type=" + typeof(cf.api_key));
    catch
        ck(%f, "mda_load_config api_key " + kc(1) + " raised: " + safe_err());
    end
    pth2 = TMPDIR + filesep() + "svaudit_aicfg_" + string(i) + ".json";
    mputl("{""provider"":""gemini"",""api_key"":" + strsubst(kc(2), "TWELVE_DATA", "GEMINI") + "}", pth2);
    try
        cg = ee_load_config(pth2);
        ck(typeof(cg.api_key) == "string" & cg.api_key == kc(3), "ee_load_config api_key " + kc(1) + " -> [" + string(cg.api_key) + "] type=" + typeof(cg.api_key));
    catch
        ck(%f, "ee_load_config api_key " + kc(1) + " raised: " + safe_err());
    end
end
// provider null / model numeric in ai config
pth3 = TMPDIR + filesep() + "svaudit_aicfg_model.json";
mputl("{""provider"":null,""api_key"":""abcd1234"",""model"":5,""timeout_seconds"":""x""}", pth3);
try
    cg = ee_load_config(pth3);
    note("ee_load_config with model=5,timeout=""x"": model typeof=" + typeof(cg.model) + ", timeout typeof=" + typeof(cg.timeout_seconds) + " (unvalidated, used later in URL/command)");
catch
    note("ee_load_config with odd model/timeout raised: " + safe_err());
end

// =====================================================================
mprintf("\n==== BUG-10: cache path & URL token sanitization ====\n");
cdir = mda_ensure_cache_dir();
syms = ["../../etc/passwd", "..\..\Windows\x", "C:\Windows\win", "a/b", "AAPL?x=1", "A B", "...", "CON", "A:B", "A*B", "A""B", "..", "....//", "AA" + ascii(10) + "PL"];
for i = 1:size(syms, "*")
    try
        cp = mda_cache_path(syms(i), "NASDAQ", 120);
        rel = part(cp, length(cdir)+1:length(cp));
        bad = (strindex(rel, "/") <> []) | (strindex(rel, "\") <> []) | (strindex(rel, "..") <> []) | (strindex(rel, ":") <> []);
        ck(~bad & part(cp, 1:length(cdir)) == cdir, "mda_cache_path(" + strsubst(syms(i), ascii(10), "\n") + ") -> " + strsubst(rel, ascii(10), "<LF>"));
    catch
        ck(%f, "mda_cache_path raised: " + safe_err());
    end
end
// collision: distinct symbols mapping to the same cache file
c1 = mda_cache_path("EUR/USD", "AUTO", 120); c2 = mda_cache_path("EUR_USD", "AUTO", 120); c3 = mda_cache_path("EUR USD", "AUTO", 120);
note("cache collision check: EUR/USD, EUR_USD, EUR USD -> same file = " + string(c1 == c2 & c2 == c3));
// fetch-level validation (api_key empty + cache disabled => no network possible)
cfg0 = mda_default_config(); cfg0.api_key = ""; cfg0.cache_enabled = %f; cfg0.base_url = "http://127.0.0.1:9";
toks = ["AAPL&x=1", "AAPL?x", "AAPL=1", "AAPL#x", "AA PL", "AA" + ascii(9) + "PL", "../x", "a/b", "AAPL%26apikey%3Dx", "AAPL+X", "AA" + ascii(10) + "PL", "AA" + ascii(13) + "PL", "AAPL""", "AAPL;x", "AAPL|x", "AAPL\x", "EUR/USD", "AAPL''", "AAPL<x>"];
for i = 1:size(toks, "*")
    for which = 1:2
        e = "";
        try
            if which == 1 then mda_fetch_market_data(toks(i), "NASDAQ", 120, %t, cfg0);
            else mda_fetch_market_data("AAPL", toks(i), 120, %t, cfg0); end
        catch
            e = safe_err();
        end
        if strindex(e, "invalid characters") <> [] then res = "REJECTED";
        elseif strindex(e, "No Twelve Data API key") <> [] then res = "ACCEPTED (reaches URL builder)";
        else res = "OTHER: " + part(e, 1:min(120,length(e))); end
        lab = ["symbol", "exchange"];
        note("fetch token " + lab(which) + "=[" + strsubst(strsubst(strsubst(toks(i), ascii(10), "<LF>"), ascii(13), "<CR>"), ascii(9), "<TAB>") + "] -> " + res);
    end
end

// =====================================================================
mprintf("\n==== BUG-09: AR(p) boundary ====\n");
dt = load_dataset(SRC + "sample_data/tech_growth_stock.csv");
for p = [2 5 10]
    for sc_ = [2*p, 2*p+1, 2*p+2, 2*p+3]
        e = ""; r = [];
        try
            r = run_model(dt, "AR", sc_, p, 0.3, 0.1);
        catch
            e = safe_err();
        end
        if e == "" then
            w = r.ci_hi - r.ci_lo;
            note(msprintf("AR(%d) split_cal=%d ar_train=%d -> accepted, df=%d, CI width=%.6g, train_resid_sd=%.3g", p, sc_, sc_-p, r.model.df, w, r.model.train_residual_std));
            ck(sc_ - p >= p + 2 & w > 0 & ~isnan(w), msprintf("AR(%d) split_cal=%d: accepted only when ar_train>=p+2 and interval non-degenerate", p, sc_));
        else
            ck(sc_ - p < p + 2, msprintf("AR(%d) split_cal=%d ar_train=%d -> rejected: %s", p, sc_, sc_-p, part(e,1:min(90,length(e)))));
        end
    end
end
// minimum dataset 30 rows, p=10, split 0.8
rows = ["Date,Open,High,Low,Close,Volume"]; s0 = datenum(2025,1,1);
for k = 1:30; v = datevec(s0+k); c = 100 + sin(k) * 3 + k*0.1; rows = [rows; msprintf("%04d-%02d-%02d,%.4f,%.4f,%.4f,%.4f,1000", v(1),v(2),v(3), c, c+1, c-1, c)]; end
d30 = load_dataset(write_rows("n30.csv", rows));
try
    r30 = run_model(d30, "AR", round(30*0.8), 10, 0.3, 0.1);
    ck(r30.ci_hi > r30.ci_lo, "n=30, AR(10), split 0.8 (ar_train=14) still accepted with finite interval");
catch
    ck(%f, "n=30 AR(10) split 0.8 raised: " + safe_err());
end
// Walk-forward interaction with the new guard
function try_cmp(d, lb, tagm)
    e = "";
    try
        c = compare_models(d, 0.8, lb, 0.3, 0.1, 5, %f);
        note(tagm + ": compare_models OK (" + string(c.wf.n_used) + " folds, min_train=" + string(c.wf.min_train) + ")");
    catch
        e = safe_err();
        note(tagm + ": compare_models FAILED -> " + part(e, 1:min(200, length(e))));
    end
endfunction
rows = ["Date,Open,High,Low,Close,Volume"];
for k = 1:120; v = datevec(s0+k); c = 100 + sin(k/3) * 3 + k*0.1; rows = [rows; msprintf("%04d-%02d-%02d,%.4f,%.4f,%.4f,%.4f,1000", v(1),v(2),v(3), c, c+1, c-1, c)]; end
d120 = load_dataset(write_rows("n120.csv", rows));
try_cmp(d120, 28, "n=120 lb=28");
try_cmp(d120, 29, "n=120 lb=29");
try_cmp(d120, 35, "n=120 lb=35");
try_cmp(dt, 59, "tech n=300 lb=59");
try_cmp(dt, 60, "tech n=300 lb=60");

// =====================================================================
mprintf("\n==== BUG-07: zero naive RMSE / numerical boundaries ====\n");
rows = ["Date,Open,High,Low,Close,Volume"];
for k = 1:120; v = datevec(s0+k); rows = [rows; msprintf("%04d-%02d-%02d,100,100,100,100,1000", v(1),v(2),v(3))]; end
dflat = load_dataset(write_rows("flat.csv", rows));
sc_ = round(dflat.n * 0.8);
nvf = run_model(dflat, "NAIVE", sc_, 10, 0.3, 0.1);
for mk = ["LR", "AR", "ES", "RIDGE"]
    try
        rf = run_model(dflat, mk, sc_, 10, 0.3, 0.1);
        sg = generate_signal(100, rf.next_price, 0.5, -0.5);
        txt = strcat(format_model_results(rf, nvf, sg, %f), " | ");
        bad = has_bad_tok(txt);
        ck(~bad, "flat series " + mk + ": format_model_results has no NaN/Inf (rmse=" + string(rf.metrics.rmse) + ")");
        if bad then note("   text: " + part(txt, 1:min(400, length(txt)))); end
    catch
        ck(%f, "flat series " + mk + " raised: " + safe_err());
    end
end
try
    cflat = compare_models(dflat, 0.8, 10, 0.3, 0.1, 3, %t);
    lines_i = format_analytical_interpretation(cflat, cflat.results(2), data_quality_summary(dflat, 0.8), []);
    txt = strcat(lines_i, " | ");
    ck(~has_bad_tok(txt), "flat series: format_analytical_interpretation has no NaN/Inf");
    for q = 1:size(lines_i,"*"); if has_bad_tok(lines_i(q)) then note("   interp: " + lines_i(q)); end; end
    txc = strcat([format_comparison(cflat); format_ranking(cflat)], " | ");
    note("flat series: format_comparison/ranking NaN/Inf tokens present = " + string(has_bad_tok(txc)));
    [lx, sx, ux] = ee_explain(dflat, cflat.results(2), cflat.results(1), cflat, cflat.wf, [], struct("buy",0.5,"sell",-0.5), "offline");
    tx = strcat(lx, " | ");
    ck(~has_bad_tok(tx), "flat series: offline explanation has no NaN/Inf tokens");
    for q = 1:size(lx,"*"); if has_bad_tok(lx(q)) then note("   expl: " + lx(q)); end; end
    vals = [cflat.M(:,1), cflat.M(:,6)];
    note("flat series: comparison chart vals max=" + string(max(vals)) + " -> ymax(new)=" + string(max(max(vals)*1.25, 1e-6)));
catch
    ck(%f, "flat series compare/explain raised: " + safe_err());
end
note("chart ymax with NaN present: max(max([%nan 1])*1.25,1e-6)=" + string(max(max([%nan 1])*1.25, 1e-6)) + "; all-NaN -> " + string(max(max([%nan %nan])*1.25, 1e-6)));

// =====================================================================
mprintf("\n==== BUG-02: explanation snapshot metric wiring ====\n");
for dn = ["tech_growth_stock", "blue_chip_stock", "volatile_stock"]
    dd = load_dataset(SRC + "sample_data/" + dn + ".csv");
    c = compare_models(dd, 0.8, 10, 0.3, 0.1, 5, %t);
    for mi = 2:5
        r = c.results(mi);
        sn = ee_build_snapshot(dd, r, c.results(1), c, c.wf, [], struct("buy",0.5,"sell",-0.5));
        indep_u2 = sqrt(mean((r.y_true - r.y_pred).^2)) / sqrt(mean((r.y_true - r.y_prev).^2));
        ck(abs(sn.theil_u2_vs_naive - indep_u2) < 1e-10, dn + " " + r.label + ": snapshot Theil U2 = independent RMSE/RMSE_naive (" + msprintf("%.6f vs %.6f", sn.theil_u2_vs_naive, indep_u2) + ")");
    end
    indep_std = zeros(size(c.wf.fold_rmse, 2), 1);
    for j = 1:size(c.wf.fold_rmse, 2); indep_std(j) = stdev(c.wf.fold_rmse(:, j)); end
    ck(norm(sn.wf_std_rmse(:) - indep_std) < 1e-10 & sum(sn.wf_std_rmse) > 0, dn + ": snapshot WF std = independent per-model stdev of fold RMSE");
    ck(abs(sn.last_return_1d - (dd.close($)-dd.close($-1))/dd.close($-1)*100) < 1e-10, dn + ": snapshot 1-day return matches independent calc");
    [lx, sx, ux] = ee_explain(dd, c.results(2), c.results(1), c, c.wf, run_backtest(c.results(2).y_true, c.results(2).y_pred, 0.5, -0.5, 100000, 0.1, 0.05), struct("buy",0.5,"sell",-0.5), "offline");
    tx = strcat(lx, " | ");
    ck(~has_bad_tok(tx), dn + ": offline explanation contains no NaN/Inf tokens");
    for q = 1:size(lx,"*"); if has_bad_tok(lx(q)) then note("   expl: " + lx(q)); end; end
    na = size(strindex(tx, "n/a"), "*");
    note(dn + ": offline explanation n/a token count = " + string(na) + "; Theil U2 section present = " + string(strindex(tx, "Theil U2 (vs Naive)") <> []));
end
// mock fixtures
for mf = ["mock_twelvedata_aapl.json", "mock_twelvedata_infy_nse.json"]
    dm = mda_load_mock(SRC + "sample_data/mock_market_data/" + mf, "X", "Y");
    c = compare_models(dm, 0.8, 10, 0.3, 0.1, 3, %t);
    [lx, sx, ux] = ee_explain(dm, c.results(2), c.results(1), c, c.wf, [], struct("buy",0.5,"sell",-0.5), "offline");
    tx = strcat(lx, " | ");
    ck(~has_bad_tok(tx), mf + ": offline explanation contains no NaN/Inf tokens");
    for q = 1:size(lx,"*"); if has_bad_tok(lx(q)) then note("   expl: " + lx(q)); end; end
end
// 1-row and 2-row data
d1 = struct("dates", ["2025-01-02"], "open", [100], "high", [101], "low", [99], "close", [100], "volume", [1000], "n", 1);
try
    s1 = ee_build_snapshot(d1, [], [], [], [], [], struct());
    ck(s1.last_return_1d == 0, "1-row snapshot: no index crash, last_return_1d=0");
catch
    ck(%f, "1-row snapshot raised: " + safe_err());
end
d2 = struct("dates", ["2025-01-02";"2025-01-03"], "open", [1;1.1], "high", [1;1.2], "low", [1;1], "close", [1.00;1.15], "volume", [1000;1000], "n", 2);
s2 = ee_build_snapshot(d2, [], [], [], [], [], struct());
ck(abs(s2.last_return_1d - 15) < 1e-9, "2-row penny snapshot: 1d return = +15% (got " + string(s2.last_return_1d) + ")");

// =====================================================================
mprintf("\n==== BUG-11: provenance labels ====\n");
dts_ = load_dataset(SRC + "sample_data/tech_growth_stock.csv");
cts = compare_models(dts_, 0.8, 10, 0.3, 0.1, 3, %t);
dq_s = data_quality_summary(dts_, 0.8);
dm = mda_load_mock(SRC + "sample_data/mock_market_data/mock_twelvedata_aapl.json", "AAPL", "NASDAQ");
cm = compare_models(dm, 0.8, 10, 0.3, 0.1, 3, %t);
dq_m = data_quality_summary(dm, 0.8);
dl = dm; dl.source_mode = "LIVE_MARKET"; dl.data_freshness = "End-of-Day / 15m Delayed [Live Network Fetch]";
dq_l = data_quality_summary(dl, 0.8);
for kk = 1:3
    if kk == 1 then dq_ = dq_s; c_ = cts; lab = "synthetic"; elseif kk == 2 then dq_ = dq_m; c_ = cm; lab = "mock"; else dq_ = dq_l; c_ = cm; lab = "live"; end
    li = format_analytical_interpretation(c_, c_.results(2), dq_, []);
    note("interp disclaimer (" + lab + "): " + stripblanks(li($)));
end
ck(strindex(strcat(format_analytical_interpretation(cm, cm.results(2), dq_l, []), " "), "Bundled datasets are synthetic") == [], "live dq: interpretation does not claim synthetic");
ck(strindex(strcat(format_analytical_interpretation(cm, cm.results(2), dq_m, []), " "), "Bundled datasets are synthetic") == [], "mock dq: interpretation does not claim bundled synthetic");
try
    li0 = format_analytical_interpretation(cts, cts.results(2), [], []);
    ck(%t, "format_analytical_interpretation with dq=[] does not crash");
catch
    ck(%f, "format_analytical_interpretation with dq=[] raised: " + safe_err());
end
// custom CSV (user's own data) provenance
dq_c = data_quality_summary(d120, 0.8);
note("custom CSV provenance: dq.provider=[" + dq_c.provider + "], source_mode=[" + string(dq_c.source_mode) + "]");
// build_report_lines provenance for live/mock/[] dq
cfgx = struct("split_ratio", 0.8, "ar_lookback", 10, "es_alpha", 0.3, "es_beta", 0.1, "n_folds", 3, "buy", 0.5, "sell", -0.5, "cost", 0.1, "slip", 0.05, "capital", 100000);
for kk = 1:3
    try
        if kk == 1 then rep = build_report_struct("Live test", dl, cfgx, "LR", %t); rep.dq = dq_l; lab = "live";
        elseif kk == 2 then rep = build_report_struct("Mock test", dm, cfgx, "LR", %t); lab = "mock";
        else rep = build_report_struct("Synth", dts_, cfgx, "LR", %t); lab = "synthetic"; end
        bl = build_report_lines(rep);
        note("build_report_lines footer (" + lab + "): " + strcat(bl($-1:$), " / "));
    catch
        note("build_report_lines (" + string(kk) + ") raised: " + safe_err());
    end
end
// Mean-rank header vs actual order
[lx, sx, ux] = ee_explain(dts_, cts.results(2), cts.results(1), cts, cts.wf, [], struct("buy",0.5,"sell",-0.5), "offline");
hdr = [];
for q = 1:size(lx, "*"); if strindex(lx(q), "Model Breakdown") <> [] then hdr = q; end; end
note("explanation header: " + stripblanks(lx(hdr)));
note("rank order (labels): " + strcat(cts.labels(cts.rank.order)', ", ") + " ; mean ranks: " + strcat(string(cts.rank.mean_rank(cts.rank.order)'), ", "));
tbl = lx(hdr+2:hdr+1+size(cts.rank.order,"*"));
ord_ok = %t;
for a = 1:size(tbl, "*")
    if strindex(tbl(a), cts.labels(cts.rank.order(a))) == [] then ord_ok = %f; end
end
ck(ord_ok, "explanation table rows follow rank.order (mean-rank), consistent with header");

mprintf("\n[%s] HARNESS SUMMARY: %d pass, %d fail\n", TAG, NP, NF);
exit(0);
