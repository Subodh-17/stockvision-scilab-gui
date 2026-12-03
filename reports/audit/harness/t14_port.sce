// Standalone copy of repo Group 14 (lines extracted verbatim) for running against other engines.
SRC = getenv("SV_SRC", "");
global APP_DIR; APP_DIR = SRC;
exec(SRC + "model_engine.sce", -1);
exec(SRC + "explanation_engine.sce", -1);
global n_pass n_fail; n_pass = 0; n_fail = 0;
function assert_true(cond, msg)
    global n_pass n_fail;
    if cond then n_pass = n_pass + 1; mprintf("  [PASS] %s\n", msg); else n_fail = n_fail + 1; mprintf("  [FAIL] %s\n", msg); end
endfunction
function assert_equal(actual, expected, msg)
    global n_pass n_fail;
    if actual == expected then n_pass = n_pass + 1; mprintf("  [PASS] %s\n", msg);
    else n_fail = n_fail + 1; mprintf("  [FAIL] %s (Expected: %s, Got: %s)\n", msg, string(expected), string(actual)); end
endfunction
app_state = struct(); app_state.data = load_dataset(SRC + "sample_data/blue_chip_stock.csv");
// Group 14: F-2 Gemini Credential Transport & Security Adversarial Checks
// ============================================================================
mprintf("\n--- Group 14: F-2 Gemini Credential Transport & Security ---\n");

// 14a. Error sanitization covers headers, URL params, Bearer tokens, and raw keys
dummy_adv_key = "AIzaSy_ADVERSARIAL_DUMMY_987654";
raw_hdr_err = "POST https://generativelanguage.googleapis.com/v1beta/models/gemini-1.5-flash:generateContent " + ..
              "headers x-goog-api-key: " + dummy_adv_key + " / Authorization: Bearer " + dummy_adv_key + " failed";
clean_hdr_err = ee_sanitize_error(raw_hdr_err, dummy_adv_key);
assert_true(strindex(clean_hdr_err, dummy_adv_key) == [] & strindex(clean_hdr_err, "987654") == [], ..
            "ee_sanitize_error masks x-goog-api-key header, Bearer token, and literal key");

// Clean any legacy TMPDIR files before testing
f_req_old = TMPDIR + filesep() + "sv_ai_req.json";
f_rsp_old = TMPDIR + filesep() + "sv_ai_resp.txt";
if isfile(f_req_old) then mdelete(f_req_old); end
if isfile(f_rsp_old) then mdelete(f_rsp_old); end

global APP_DIR spy_host_calls spy_post_calls spy_url spy_hdrs spy_body spy_mode;
spy_host_calls = 0; spy_post_calls = 0; spy_url = ""; spy_hdrs = []; spy_body = ""; spy_mode = "200_st";
funcprot(0);
function st_h = host(cmd_s)
    global spy_host_calls
    spy_host_calls = spy_host_calls + 1;
    st_h = 99;
endfunction
function [rv, hc] = ee_http_post_json(u, h, b, tmo)
    global spy_post_calls spy_url spy_hdrs spy_body spy_mode dummy_adv_key
    spy_post_calls = spy_post_calls + 1;
    spy_url = u; spy_hdrs = h; spy_body = b;
    if spy_mode == "200_st" then
        rv = struct("candidates", list(struct("content", struct("parts", list(struct("text", ..
             "F2 SECURE TRANSPORT SUMMARY" + ascii(10) + "Deterministic header-auth verification response over fifty characters long."))))));
        hc = 200;
    elseif spy_mode == "200_str" then
        rv = "{""candidates"":[{""content"":{""parts"":[{""text"":""STRING PAYLOAD RESPONSE" + "\n" + "Verified JSON string body over fifty characters long for decoding.""}]}}]}";
        hc = 200;
    elseif spy_mode == "429" then
        rv = struct("error", struct("message", "Rate limit"));
        hc = 429;
    elseif spy_mode == "403_echo" then
        rv = "Forbidden x-goog-api-key: " + dummy_adv_key;
        hc = 403;
    elseif spy_mode == "throw_secret" then
        error("CURL failed calling " + u + "?key=" + dummy_adv_key + " x-goog-api-key: " + dummy_adv_key);
    end
endfunction

cfg_adv = ee_default_config();
cfg_adv.api_key = dummy_adv_key;
r_pen2 = run_model(app_state.data, "LR", round(app_state.data.n * 0.8), 10, 0.3, 0.1);
nv_pen2 = run_model(app_state.data, "NAIVE", round(app_state.data.n * 0.8), 10, 0.3, 0.1);
snap_adv = ee_build_snapshot(app_state.data, r_pen2, nv_pen2, [], [], [], struct("buy", 0.5, "sell", -0.5));

// 14b. Successful Gemini call (struct decoded): zero host(), zero URL key, header auth present, zero temp files
spy_mode = "200_st"; spy_host_calls = 0; spy_post_calls = 0;
[l_ok, s_ok, m_ok] = ee_generate_ai_explanation(snap_adv, cfg_adv);
assert_equal(m_ok, "AI_GEMINI_LIVE", "Mocked transport returns AI_GEMINI_LIVE");
assert_equal(spy_host_calls, 0, "Zero child shell processes (host/curl.exe) invoked");
assert_equal(spy_post_calls, 1, "Exactly one native http_post transport call invoked");
assert_true(strindex(spy_url, dummy_adv_key) == [] & strindex(spy_url, "key=") == [], ..
            "Endpoint URL contains zero API keys or ?key= query parameters");
assert_true(or(spy_hdrs == ("x-goog-api-key: " + dummy_adv_key)) & or(spy_hdrs == "Content-Type: application/json"), ..
            "API key transmitted exclusively via x-goog-api-key header");
assert_true(~isfile(f_req_old) & ~isfile(f_rsp_old), "Zero temporary credential/payload files created in TMPDIR (success path)");

// 14c. JSON string response form also decodes cleanly
spy_mode = "200_str";
[l_str, s_str, m_str] = ee_generate_ai_explanation(snap_adv, cfg_adv);
assert_equal(m_str, "AI_GEMINI_LIVE", "String JSON response payload decodes identically to AI_GEMINI_LIVE");

// 14d. HTTP 429, HTTP 403 echoing secret, and thrown exception leaking secret -> safe fallback & zero key leaked
spy_mode = "429";
[l_429, s_429, m_429] = ee_generate_ai_explanation(snap_adv, cfg_adv);
assert_true(m_429 == "FALLBACK_TO_OFFLINE" & strindex(s_429, "429") <> [] & strindex(s_429, dummy_adv_key) == [], ..
            "HTTP 429 triggers Mode A fallback without exposing secret");

spy_mode = "403_echo";
[l_403, s_403, m_403] = ee_generate_ai_explanation(snap_adv, cfg_adv);
assert_true(m_403 == "FALLBACK_TO_OFFLINE" & strindex(s_403 + strcat(l_403, " "), dummy_adv_key) == [], ..
            "HTTP 403 echoing secret falls back without leaking key in status or lines");

spy_mode = "throw_secret";
[l_thr, s_thr, m_thr] = ee_generate_ai_explanation(snap_adv, cfg_adv);
assert_true(m_thr == "FALLBACK_TO_OFFLINE" & spy_host_calls == 0 & ..
            strindex(s_thr + strcat(l_thr, " "), dummy_adv_key) == [] & strindex(s_thr, "987654") == [] & ..
            ~isfile(f_req_old) & ~isfile(f_rsp_old), ..
            "Transport exception containing key redacts all secrets and leaves zero TMPDIR files");

// 14e. Control characters (CRLF header injection) & invalid base_url blocked BEFORE calling transport
spy_post_calls = 0;
cfg_crlf = cfg_adv; cfg_crlf.api_key = "BAD" + ascii(13) + ascii(10) + "X-Evil: 1";
[l_inj, s_inj, m_inj] = ee_generate_ai_explanation(snap_adv, cfg_crlf);
cfg_badurl = cfg_adv; cfg_badurl.base_url = "file:///etc/passwd";
[l_url, s_url, m_url] = ee_generate_ai_explanation(snap_adv, cfg_badurl);
assert_true(spy_post_calls == 0 & m_inj == "FALLBACK_TO_OFFLINE" & m_url == "FALLBACK_TO_OFFLINE", ..
            "CRLF header injection and non-HTTP scheme rejected cleanly before transport");

// Restore original explanation_engine.sce functions
clear ee_http_post_json host;
exec(APP_DIR + "explanation_engine.sce", -1);


mprintf("GROUP14 SUMMARY: %d passed, %d failed\n", n_pass, n_fail);
