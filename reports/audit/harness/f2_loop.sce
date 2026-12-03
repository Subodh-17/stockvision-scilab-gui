// F-2 loopback probe: REAL (unmocked) http_post against a 127.0.0.1 test server. Dummy credential only.
// Env: SV_SRC=<app dir ending in />, SV_PORTS=<ports.json>, SV_TAG=<label>
SRC = getenv("SV_SRC", ""); TAG = getenv("SV_TAG", "?");
exec(SRC + "model_engine.sce", -1);
exec(SRC + "explanation_engine.sce", -1);
funcprot(0);
KEY = "AUDITDUMMY-F2-KEY-0123456789abcdef";
PART = part(KEY, 1:13);   // "AUDITDUMMY-F2"
pj = fromJSON(strcat(mgetl(getenv("SV_PORTS", "")), ""));
P1 = pj.p1; P2 = pj.p2; P3 = pj.p3;
B1 = "http://127.0.0.1:" + string(P1) + "/v1beta/models";
function s = fl(b); if b then s = "T"; else s = "F"; end; endfunction
function s = leak(txt)
    global KEY PART
    s = "none";
    if strindex(txt, KEY) <> [] then s = "FULL-KEY";
    elseif strindex(txt, "AUDITDUMMY") <> [] then s = "PARTIAL-KEY"; end
endfunction
global KEY PART; KEY = "AUDITDUMMY-F2-KEY-0123456789abcdef"; PART = part(KEY, 1:13);
function L = tmplist()
    L = gsort(listfiles(TMPDIR), "g", "i");
endfunction
function note(m)
    if m == [] then m = "(empty)"; end
    if typeof(m) <> "string" then m = string(m); end
    mprintf("[%s] %s\n", getenv("SV_TAG", "?"), strcat(m(:)', " | "));
endfunction
function s = j(v)
    // join a possibly-empty or multi-line string matrix into one line
    if v == [] then s = ""; else s = strcat(string(v(:))', " | "); end
endfunction
function s = flat(v)
    if typeof(v) == "string" then s = strcat(v, " "); else s = typeof(v); end
    if length(s) > 140 then s = part(s, 1:140) + "..."; end
endfunction

d = load_dataset(SRC + "sample_data/blue_chip_stock.csv");
r = run_model(d, "LR", round(d.n * 0.8), 10, 0.3, 0.1);
nv = run_model(d, "NAIVE", round(d.n * 0.8), 10, 0.3, 0.1);
snap = ee_build_snapshot(d, r, nv, [], [], [], struct("buy", 0.5, "sell", -0.5));
tmp0 = tmplist();
note("TMPDIR at start: " + j(tmp0));

// ---------------- T. direct transport (the real wrapper) ----------------
hdr = ["Content-Type: application/json", "x-goog-api-key: " + KEY];
cases = ["m_ok", "m_text", "m_cookie", "m_403echo", "m_401", "m_429", "m_500", "m_204", "m_redir307port", "m_redir302host", "m_badjson_partial", "m_badjson_full", "m_html"];
for c = cases
    u = B1 + "/" + c + ":generateContent";
    t0 = tmplist();
    try
        [rv, hc] = ee_http_post_json(u, hdr, "{""a"":1}", 5);
        note(msprintf("T %-18s status=%s type=%s leak_in_result=%s", c, string(hc), typeof(rv), leak(flat(rv))));
    catch
        e = j(lasterror());
        note(msprintf("T %-18s THROWS leak_in_error=%s err=[%s]", c, leak(e), part(strsubst(e, KEY, "<KEY>"), 1:160)));
    end
    t1 = tmplist();
    nf = setdiff(t1, t0);
    if size(nf, "*") > 0 then note("T   new TMPDIR files after " + c + ": " + j(nf)); end
end
// timeout and connection failure
tic();
try
    [rv, hc] = ee_http_post_json(B1 + "/m_slow:generateContent", hdr, "{}", 1);
    note(msprintf("T m_slow timeout=1: status=%s after %.1fs", string(hc), toc()));
catch
    e = j(lasterror()); note(msprintf("T m_slow timeout=1: THROWS after %.1fs leak=%s err=[%s]", toc(), leak(e), part(e, 1:150)));
end
try
    [rv, hc] = ee_http_post_json("http://127.0.0.1:9/v1beta/models/m_ok:generateContent", hdr, "{}", 3);
    note("T closed port: status=" + string(hc));
catch
    e = j(lasterror()); note("T closed port: THROWS leak=" + leak(e) + " err=[" + part(e, 1:150) + "]");
end
// TLS with an untrusted self-signed certificate (default cert handling)
try
    [rv, hc] = ee_http_post_json("https://127.0.0.1:" + string(P3) + "/v1beta/models/m_ok:generateContent", hdr, "{}", 5);
    note("T TLS self-signed: ACCEPTED status=" + string(hc) + " (certificate NOT verified)");
catch
    e = j(lasterror()); note("T TLS self-signed: REJECTED leak=" + leak(e) + " err=[" + part(e, 1:160) + "]");
end

// ---------------- D. what the flags protect against (not app code) ----------------
try
    [rv, hc] = http_post(B1 + "/m_redir307port:generateContent", "{}", headers=hdr, timeout=5, follow=%t, verbose=%f);
    note("D follow=%t on 307 to another port: final status=" + string(hc));
catch
    note("D follow=%t: THROWS " + part(j(lasterror()), 1:120));
end
try
    [rv, hc] = http_post(B1 + "/m_redir302host:generateContent", "{}", headers=hdr, timeout=5, follow=%t, verbose=%f);
    note("D follow=%t on 302 to localhost: final status=" + string(hc));
catch
    note("D follow=%t (host): THROWS " + part(j(lasterror()), 1:120));
end
mprintf("[%s] D-VERBOSE-BEGIN\n", TAG);
try
    [rv, hc] = http_post(B1 + "/m_ok:generateContent", "{}", headers=hdr, timeout=5, follow=%f, verbose=%t);
catch
end
mprintf("\n[%s] D-VERBOSE-END\n", TAG);

// ---------------- E. end-to-end through ee_generate_ai_explanation ----------------
function [m, s, lk, el] = run_e2e(base, model, key, tmo)
    cfg = ee_default_config(); cfg.base_url = base; cfg.model = model; cfg.api_key = key; cfg.timeout_seconds = tmo;
    tic();
    [lines, s, m] = ee_generate_ai_explanation(snap, cfg);
    el = toc();
    lk = leak(s + " " + strcat(lines, " "));
endfunction
for c = ["m_ok", "m_text", "m_cookie", "m_403echo", "m_401", "m_400", "m_404", "m_418", "m_429", "m_500", "m_502", "m_503", "m_204", "m_redir307port", "m_redir302host", "m_badjson_partial", "m_badjson_full", "m_html", "m_short", "m_nocand", "m_candstr", "m_textnum", "m_echo200"]
    try
        [m, s, lk, el] = run_e2e(B1, c, KEY, 5);
        note(msprintf("E %-18s mode=%-20s leak=%-11s status=[%s]", c, m, lk, part(strsubst(s, KEY, "<KEY>"), 1:150)));
    catch
        e = j(lasterror()); note(msprintf("E %-18s UNCAUGHT leak=%s err=[%s]", c, leak(e), part(e, 1:150)));
    end
end
for tmo = [0.5, 0, -1, %nan, %inf, 1e6, 3]
    try
        [m, s, lk, el] = run_e2e(B1, "m_slow", KEY, tmo);
        note(msprintf("E m_slow timeout_seconds=%s -> mode=%s after %.1fs status=[%s]", string(tmo), m, el, part(s, 1:110)));
    catch
        note("E m_slow timeout " + string(tmo) + " UNCAUGHT " + part(j(lasterror()), 1:120));
    end
end
try
    [m, s, lk, el] = run_e2e("https://127.0.0.1:" + string(P3) + "/v1beta/models", "m_ok", KEY, 5);
    note(msprintf("E TLS self-signed base_url -> mode=%s leak=%s status=[%s]", m, lk, part(s, 1:150)));
catch
    note("E TLS UNCAUGHT " + part(j(lasterror()), 1:150));
end

// ---------------- V. validation matrix ----------------
function vcase(label, base, model, key)
    global KEY
    try
        cfg = ee_default_config(); cfg.base_url = base; cfg.model = model; cfg.api_key = key; cfg.timeout_seconds = 3;
        [lines, s, m] = ee_generate_ai_explanation(snap, cfg);
        note(msprintf("V %-44s mode=%-20s status=[%s]", label, m, part(strsubst(s, KEY, "<KEY>"), 1:120)));
    catch
        note(msprintf("V %-44s UNCAUGHT err=[%s]", label, part(j(lasterror()), 1:140)));
    end
endfunction
hp = "127.0.0.1:" + string(P1);
vcase("base http:// (plaintext)", "http://" + hp + "/v1beta/models", "m_ok", KEY);
vcase("base HTTP:// upper-case", "HTTP://" + hp + "/v1beta/models", "m_ok", KEY);
vcase("base userinfo googleapis@loopback", "http://generativelanguage.googleapis.com@" + hp + "/v1beta/models", "m_ok", KEY);
vcase("base trailing slashes", "http://" + hp + "/v1beta/models///", "m_ok", KEY);
vcase("base leading/trailing spaces", "  http://" + hp + "/v1beta/models  ", "m_ok", KEY);
vcase("base with ?query", "http://" + hp + "/v1beta/models?x=1", "m_ok", KEY);
vcase("base with #fragment", "http://" + hp + "/v1beta/models#f", "m_ok", KEY);
vcase("base percent-encoded dot-dot", "http://" + hp + "/v1beta/%2e%2e/v1beta/models", "m_ok", KEY);
vcase("base raw dot-dot path", "http://" + hp + "/x/../v1beta/models", "m_ok", KEY);
vcase("base backslash host", "http://" + hp + "\v1beta\models", "m_ok", KEY);
vcase("base ftp://", "ftp://" + hp + "/v1beta/models", "m_ok", KEY);
vcase("base file://", "file:///etc/passwd", "m_ok", KEY);
vcase("base javascript:", "javascript:alert(1)", "m_ok", KEY);
vcase("base https:// (no host)", "https://", "m_ok", KEY);
vcase("base http:/ single slash", "http:/" + hp + "/v1beta/models", "m_ok", KEY);
vcase("base empty", "", "m_ok", KEY);
vcase("base numeric", 5, "m_ok", KEY);
vcase("base vector", ["http://a", "http://b"], "m_ok", KEY);
vcase("model with ../", B1, "m_ok/../../x", KEY);
vcase("model with %2e%2e", B1, "m_ok%2F%2e%2e%2Fx", KEY);
vcase("model with space", B1, "m_ok x", KEY);
vcase("model with ?", B1, "m_ok?k=1", KEY);
vcase("model with @", B1, "m_ok@evil", KEY);
vcase("model with %0d%0a", B1, "m_ok%0d%0aX-Evil:1", KEY);
vcase("model with TAB", B1, "m_ok" + ascii(9), KEY);
vcase("model empty", B1, "", KEY);
vcase("key empty", B1, "m_ok", "");
vcase("key blanks", B1, "m_ok", "   ");
vcase("key placeholder", B1, "m_ok", "YOUR_GEMINI_API_KEY_HERE");
vcase("key 2 chars", B1, "m_ok", "ab");
vcase("key CR LF injection", B1, "m_ok", "AUDITDUMMY" + ascii(13) + ascii(10) + "X-Injected: 1");
vcase("key LF only", B1, "m_ok", "AUDITDUMMY" + ascii(10) + "X-Injected: 1");
vcase("key TAB", B1, "m_ok", "AUDITDUMMY" + ascii(9) + "x");
vcase("key DEL 127", B1, "m_ok", "AUDITDUMMY" + ascii(127));
vcase("key with inner space", B1, "m_ok", "AUDITDUMMY inner space");
vcase("key with colon", B1, "m_ok", "AUDITDUMMY:colon");
vcase("key non-ASCII", B1, "m_ok", "AUDITDUMMY" + "é");
vcase("key numeric", B1, "m_ok", 12345);
vcase("key vector", B1, "m_ok", ["AUDITDUMMYa", "AUDITDUMMYb"]);
vcase("key boolean", B1, "m_ok", %t);
vcase("provider offline", B1, "m_ok", KEY);

// ---------------- S. sanitizer ----------------
function sc(label, txt)
    global KEY
    o = ee_sanitize_error(txt, KEY);
    note(msprintf("S %-40s -> %s", label, leak(o)));
endfunction
sc("exact key bare", "failed for " + KEY);
sc("x-goog-api-key header", "x-goog-api-key: " + KEY);
sc("header no space / upper", "X-GOOG-API-KEY:" + KEY);
sc("key= query", "url?key=" + KEY);
sc("Bearer", "Authorization: Bearer " + KEY);
sc("partial prefix (13 chars)", "invalid key " + PART + "...");
sc("key upper-cased", "INVALID " + convstr(KEY, "u"));
sc("key split by newline", part(KEY, 1:10) + ascii(10) + part(KEY, 11:length(KEY)));
sc("key JSON-escaped hyphen as -", strsubst(KEY, "-", "-"));
sc("key percent-encoded hyphen", strsubst(KEY, "-", "%2D"));
o2 = ee_sanitize_error("monkey=5 and turnkey=solution", KEY); note("S over-masking check: [" + o2 + "]");

tmp9 = tmplist();
nf = setdiff(tmp9, tmp0);
note("TMPDIR new files over whole probe: [" + j(nf) + "]");
cf = TMPDIR + filesep() + "cookies.txt";
if isfile(cf) then
    cl = mgetl(cf); note("cookies.txt exists, " + string(size(cl, "*")) + " lines, contains dummy key: " + fl(strindex(strcat(cl, " "), "AUDITDUMMY") <> []));
end
note("DONE");
