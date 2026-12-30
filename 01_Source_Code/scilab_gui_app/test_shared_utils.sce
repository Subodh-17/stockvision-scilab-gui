// ============================================================================
// test_shared_utils.sce -- Headless unit tests for shared_utils.sce,
// CSV NaN export cleanliness, and tightened walk_forward_ratio() error filter.
// ============================================================================

clear; clc;
_SU_DIR = "";
try
    _SU_DIR = get_absolute_file_path("test_shared_utils.sce");
catch
    _SU_DIR = pwd() + filesep();
end
if _SU_DIR == "" then _SU_DIR = pwd() + filesep(); end

exec(_SU_DIR + "shared_utils.sce", -1);
exec(_SU_DIR + "model_engine.sce", -1);
exec(_SU_DIR + "market_data_adapter.sce", -1);
exec(_SU_DIR + "explanation_engine.sce", -1);

global __su_pass __su_fail;
__su_pass = 0; __su_fail = 0;

function su_check(cond, label)
    global __su_pass __su_fail;
    if cond then
        __su_pass = __su_pass + 1;
        mprintf("  [PASS] %s\n", label);
    else
        __su_fail = __su_fail + 1;
        mprintf("  [FAIL] %s\n", label);
    end
endfunction

mprintf("=== Running test_shared_utils.sce ===\n");

// 1. Number / percentage formatting
su_check(sv_fmt_num(3.14159, 2) == "3.14" & sv_fmt_num(%nan, 2) == "n/a" & sv_fmt_num([], 2) == "n/a", ..
         "sv_fmt_num formats finite, NaN, and empty");
su_check(sv_fmt_num(%inf, 2, %t) == "+Inf" & sv_fmt_num(-%inf, 2, %t) == "-Inf", ..
         "sv_fmt_num renders signed Inf when show_plus_inf=%t");
su_check(ee_fmt_num(%inf, 2) == "+Inf" & ee_fmt_num(-%inf, 2) == "-Inf" & ee_fmt_num(%nan, 3) == "n/a", ..
         "ee_fmt_num delegates cleanly to sv_fmt_num");
su_check(fmt_num(12.345, 2) == "12.35" & fmt_num(%nan, 2) == "n/a" & fmt_num([], 2) == "n/a", ..
         "fmt_num delegates cleanly to sv_fmt_num");
su_check(fmt_pct(5.5, 1) == "5.5%" & fmt_pct(-5.5, 1) == "-5.5%" & fmt_pct(%nan, 1) == "n/a", ..
         "fmt_pct stays unsigned via sv_fmt_pct");
su_check(fmt_signed_pct(5.5, 1) == "+5.5%" & fmt_signed_pct(-5.5, 1) == "-5.5%" & fmt_signed_pct(%nan, 1) == "n/a", ..
         "fmt_signed_pct adds plus sign via sv_fmt_signed_pct");
su_check(ee_fmt_pct(0, 2) == "+0.00%" & ee_fmt_pct(-1.2, 2) == "-1.20%" & ee_fmt_pct(%nan, 2) == "n/a", ..
         "ee_fmt_pct preserves signed semantics via sv_fmt_signed_pct");

// 2. Key trimming, CI replacement, encoding
su_check(sv_trim_key_edges("  ""my_key_123""  ") == "my_key_123" & sv_trim_key_edges("  ''abc''" + ascii(13) + ascii(10)) == "abc", ..
         "sv_trim_key_edges strips whitespace and matching quotes");
su_check(sv_replace_ci("a+b A+B [a+b]", "a+b", "X") == "X X [X]", ..
         "sv_replace_ci handles regex metacharacters case-insensitively");
su_check(sv_replace_ci("xKeyKEYkey", "key", "***MASKED_API_KEY***") == "x" + strcat(repmat("***MASKED_API_KEY***", 1, 3)), ..
         "sv_replace_ci is single-pass and never rescans replacement text");
su_check(sv_url_encode_token("a+b/c=d", %f, %f) == "a%2Bb%2Fc%3Dd" & sv_url_encode_token("a+b", %t, %f) == "a%2bb", ..
         "sv_url_encode_token handles upper/lower hex");
su_check(sv_base64_encode("foobar") == "Zm9vYmFy" & sv_b64_to_b64url("ab+c/d==") == "ab-c_d", ..
         "sv_base64_encode and sv_b64_to_b64url match RFC 4648");

// 3. Error sanitization (shared by EE and MDA)
_k = "Sec+Key/Val=98765";
_raw = "err monkey=3 key=abc123 apikey%3Dfoo api_key=bar x-goog-api-key: g1 x-api-key=g2 Authorization: Bearer tok1 raw=" + _k + " b64=" + sv_base64_encode(_k) + " pref=" + part(_k, 1:9);
_clean = sv_sanitize_error(_raw, _k);
su_check(strindex(_clean, "monkey=3") <> [] & ..
         strindex(_clean, "abc123") == [] & strindex(_clean, "apikey=***MASKED***") <> [] & ..
         strindex(_clean, "api_key=***MASKED***") <> [] & strindex(_clean, "g1") == [] & ..
         strindex(_clean, "g2") == [] & strindex(_clean, "tok1") == [] & ..
         strindex(_clean, _k) == [] & strindex(_clean, sv_base64_encode(_k)) == [] & ..
         strindex(_clean, part(_k, 1:9)) == [], ..
         "sv_sanitize_error masks headers/params/key encodings without mangling monkey=3");
su_check(ee_sanitize_error(_raw, _k) == _clean & mda_sanitize_error(_raw, _k) == _clean, ..
         "ee_sanitize_error and mda_sanitize_error share identical sv_sanitize_error behavior");

// 4. Base URL validation (shared by EE and MDA)
[u1, ok1, e1, lb1] = sv_validate_base_url("https://api.twelvedata.com:443/", "api.twelvedata.com", [""], %f, %t, "test", "test");
su_check(ok1 & u1 == "https://api.twelvedata.com" & ~lb1, "sv_validate_base_url accepts exact HTTPS origin with :443");
[u2, ok2] = sv_validate_base_url("http://127.0.0.1:8080/v1beta/models", "generativelanguage.googleapis.com", ["/v1beta/models"], %t, %f, "test", "test");
su_check(ok2 & u2 == "http://127.0.0.1:8080/v1beta/models", "sv_validate_base_url preserves path on opt-in loopback when root_only=%f");
[u3, ok3] = mda_validate_base_url("http://127.0.0.1:8080/evil", %t);
su_check(~ok3, "mda_validate_base_url rejects non-root loopback path (root_only=%t)");
[u4, ok4] = ee_validate_base_url("https://generativelanguage.googleapis.com/v1/models/", %f);
su_check(ok4 & u4 == "https://generativelanguage.googleapis.com/v1/models", "ee_validate_base_url accepts /v1/models with trailing slash");
[u5, ok5] = ee_validate_base_url("https://generativelanguage.googleapis.com/v1beta/models/../evil", %f);
su_check(~ok5, "ee_validate_base_url rejects path traversal dot-dot");

// 5. safe_str and CSV export NaN cleanliness
su_check(safe_str(%nan) == "n/a" & safe_str([1; %nan; 3]) == "1; n/a; 3" & safe_str("") == "" & safe_str([]) == "n/a", ..
         "safe_str converts scalar and vector numeric NaN to n/a");

_d = load_dataset(_SU_DIR + "sample_data/tech_growth_stock.csv");
_cfg = struct("split_ratio", 0.8, "ar_lookback", 5, "es_alpha", 0.3, "es_beta", 0.1, ..
              "ridge_lambda", 1.0, "buy", 0.5, "sell", -0.5, "capital", 10000, ..
              "cost", 0.0, "slip", 0.0, "n_folds", 3);
_rep = build_report_struct("TestCSV", _d, _cfg, "LR", %t);
_rep.bt.profit_factor = %nan;
_csv_path = TMPDIR + filesep() + "test_su_nan_pf.csv";
export_results_csv(_csv_path, _rep);
_lines = mgetl(_csv_path);
_blob = strcat(_lines, ascii(10));
su_check(strindex(_blob, "Backtest_Profit_Factor,n/a") <> [] & strindex(_blob, ",Nan") == [], ..
         "export_results_csv emits Backtest_Profit_Factor,n/a (zero literal ,Nan)");
if isfile(_csv_path) then mdelete(_csv_path); end

// 6. Tightened walk_forward_ratio() error filter
// Replace walk_forward_all temporarily with a stub emitting an unexpected error containing "df="
funcprot(0);
_orig_wfa = walk_forward_all;
function wf = walk_forward_all(data, n_req, ar_lookback, es_alpha, es_beta, include_ridge, ridge_lambda, model_keys)
    error("unexpected cache corruption in path C:/tmp/df=123/file.csv");
endfunction
_df_raised = %f;
_df_msg = "";
try
    _r_bad = walk_forward_ratio(_d, "LR", 3, 5, 0.3, 0.1);
catch
    _df_raised = %t;
    _df_msg = lasterror();
end
su_check(_df_raised & strindex(_df_msg, "unexpected cache corruption") <> [], ..
         "walk_forward_ratio surfaces unexpected error containing df= instead of swallowing");

// Genuine short-data error still returns %nan
function wf = walk_forward_all(data, n_req, ar_lookback, es_alpha, es_beta, include_ridge, ridge_lambda, model_keys)
    error("Walk-forward needs at least 60 rows for statistically reliable AR(5)");
endfunction
_r_short = walk_forward_ratio(_d, "AR", 3, 5, 0.3, 0.1);
su_check(isnan(_r_short), "walk_forward_ratio returns NaN on genuine short-data error");
walk_forward_all = _orig_wfa;
funcprot(1);

mprintf("\n=== test_shared_utils.sce: %d passed, %d failed ===\n", __su_pass, __su_fail);
if __su_fail > 0 then
    mprintf("FAIL: shared utils test suite did not pass.\n");
    exit(1);
else
    mprintf("ALL SHARED UTILS TESTS PASSED\n");
    exit(0);
end
