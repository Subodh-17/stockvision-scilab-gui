// ============================================================================
// test_market_data_adapter.sce -- Verification suite for Market Data Adapter
//
// Tests retrieval, schema parsing, chronological ordering, caching,
// error handling, provider metadata, and seamless interoperability
// with StockVision's model_engine.sce algorithms.
//
// Run headlessly:
//   WScilex-cli -nb -f 01_Source_Code/scilab_gui_app/test_market_data_adapter.sce
// ============================================================================

clear;
mprintf("======================================================================\n");
mprintf("  StockVision Market Data Adapter Verification Suite\n");
mprintf("======================================================================\n\n");

// Locate scripts
try
    this_dir = get_absolute_file_path("test_market_data_adapter.sce");
catch
    this_dir = pwd() + filesep() + "01_Source_Code" + filesep() + "scilab_gui_app" + filesep();
end

engine_path = this_dir + "model_engine.sce";
adapter_path = this_dir + "market_data_adapter.sce";

if ~isfile(engine_path) then error("Engine script not found: " + engine_path); end
if ~isfile(adapter_path) then error("Adapter script not found: " + adapter_path); end

exec(engine_path, -1);
exec(adapter_path, -1);

global n_passed n_failed;
n_passed = 0;
n_failed = 0;

function assert_true(cond, desc)
    global n_passed n_failed;
    if cond then
        n_passed = n_passed + 1;
        mprintf("  [PASS] %s\n", desc);
    else
        n_failed = n_failed + 1;
        mprintf("  [FAIL] %s\n", desc);
    end
endfunction

function assert_equal_val(actual, expected, desc)
    global n_passed n_failed;
    if actual == expected then
        n_passed = n_passed + 1;
        mprintf("  [PASS] %s\n", desc);
    else
        n_failed = n_failed + 1;
        mprintf("  [FAIL] %s (expected %s, got %s)\n", desc, string(expected), string(actual));
    end
endfunction


// ---------------------------------------------------------------------------
// Group 1: Configuration Management
// ---------------------------------------------------------------------------
mprintf("\n--- Group 1: Configuration Management ---\n");

cfg = mda_default_config();
assert_equal_val(cfg.provider, "twelvedata", "Default provider is twelvedata");
assert_true(cfg.cache_enabled, "Cache is enabled by default");
assert_equal_val(cfg.cache_ttl_hours, 4.0, "Default cache TTL is 4.0 hours");
assert_equal_val(cfg.default_outputsize, 120, "Default outputsize is 120 bars");

loaded_cfg = mda_load_config();
assert_equal_val(loaded_cfg.provider, "twelvedata", "Loaded config preserves twelvedata provider");


// ---------------------------------------------------------------------------
// Group 2: US Equity Mock Parsing & Chronological Invariance (AAPL)
// ---------------------------------------------------------------------------
mprintf("\n--- Group 2: US Market Data Normalization (AAPL / NASDAQ) ---\n");

mock_aapl_path = this_dir + "sample_data" + filesep() + "mock_market_data" + filesep() + "mock_twelvedata_aapl.json";
assert_true(isfile(mock_aapl_path), "AAPL mock fixture exists");

aapl_data = mda_load_mock(mock_aapl_path, "AAPL", "NASDAQ");
assert_equal_val(aapl_data.n, 65, "AAPL parsed row count is 65");
assert_equal_val(aapl_data.symbol, "AAPL", "AAPL metadata symbol is AAPL");
assert_equal_val(aapl_data.exchange, "NASDAQ", "AAPL metadata exchange is NASDAQ");
assert_equal_val(aapl_data.currency, "USD", "AAPL currency is USD");
assert_equal_val(aapl_data.timezone, "America/New_York", "AAPL exchange timezone is America/New_York");
assert_equal_val(aapl_data.provider, "Twelve Data", "Provider is Twelve Data");

// Chronological sorting invariant: row 1 must be older than row $
[y1, m1, d1, ok1] = parse_iso_date(aapl_data.dates(1));
[y2, m2, d2, ok2] = parse_iso_date(aapl_data.dates($));
s1 = y1 * 372 + m1 * 31 + d1;
s2 = y2 * 372 + m2 * 31 + d2;
assert_true(s1 < s2, "AAPL chronological sort: dates(1) is earlier than dates($)");
assert_equal_val(aapl_data.quality.was_chronological, %t, "Quality struct flags valid chronological order");

// OHLC sanity invariants across all bars
ohlc_sane = %t;
for i = 1:aapl_data.n
    if aapl_data.low(i) > aapl_data.high(i) | aapl_data.open(i) < aapl_data.low(i) | ..
       aapl_data.open(i) > aapl_data.high(i) | aapl_data.close(i) < aapl_data.low(i) | ..
       aapl_data.close(i) > aapl_data.high(i) then
        ohlc_sane = %f;
    end
end
assert_true(ohlc_sane, "All AAPL bars satisfy Low <= {Open, Close} <= High");
assert_true(min(aapl_data.volume) >= 0, "All AAPL volumes are non-negative");


// ---------------------------------------------------------------------------
// Group 3: Indian Equity Mock Parsing (INFY / NSE)
// ---------------------------------------------------------------------------
mprintf("\n--- Group 3: Indian Market Data Normalization (INFY / NSE) ---\n");

mock_infy_path = this_dir + "sample_data" + filesep() + "mock_market_data" + filesep() + "mock_twelvedata_infy_nse.json";
assert_true(isfile(mock_infy_path), "INFY mock fixture exists");

infy_data = mda_load_mock(mock_infy_path, "INFY", "NSE");
assert_equal_val(infy_data.n, 65, "INFY parsed row count is 65");
assert_equal_val(infy_data.symbol, "INFY", "INFY metadata symbol is INFY");
assert_equal_val(infy_data.exchange, "NSE", "INFY metadata exchange is NSE");
assert_equal_val(infy_data.currency, "INR", "INFY currency is INR");
assert_equal_val(infy_data.timezone, "Asia/Kolkata", "INFY exchange timezone is Asia/Kolkata");

// Chronological sort
[iy1, im1, id1, iok1] = parse_iso_date(infy_data.dates(1));
[iy2, im2, id2, iok2] = parse_iso_date(infy_data.dates($));
is1 = iy1 * 372 + im1 * 31 + id1;
is2 = iy2 * 372 + im2 * 31 + id2;
assert_true(is1 < is2, "INFY chronological sort: dates(1) is earlier than dates($)");


// ---------------------------------------------------------------------------
// Group 4: Error Handling & Security (No Silent Fallbacks)
// ---------------------------------------------------------------------------
mprintf("\n--- Group 4: Provider Error Handling (Rate Limit, Invalid Symbol, Auth) ---\n");

// Rate limit 429
rate_limit_path = this_dir + "sample_data" + filesep() + "mock_market_data" + filesep() + "mock_twelvedata_rate_limit.json";
rl_lines = mgetl(rate_limit_path);
rl_json = fromJSON(strcat(rl_lines, ""));
caught_rl = %f;
try
    mda_parse_timeseries_response(rl_json, "AAPL", "NASDAQ", %f);
catch
    caught_rl = %t;
    err_str = strcat(lasterror(), " ");
    assert_true(strindex(err_str, "429") > 0, "Rate limit error message references HTTP 429");
end
assert_true(caught_rl, "Rate limit 429 raises explicit exception");

// Invalid symbol 404
sym_err_path = this_dir + "sample_data" + filesep() + "mock_market_data" + filesep() + "mock_twelvedata_invalid_symbol.json";
sym_lines = mgetl(sym_err_path);
sym_json = fromJSON(strcat(sym_lines, ""));
caught_sym = %f;
try
    mda_parse_timeseries_response(sym_json, "UNKNOWN", "NASDAQ", %f);
catch
    caught_sym = %t;
    err_str = strcat(lasterror(), " ");
    assert_true(strindex(err_str, "404") > 0, "Invalid symbol error message references HTTP 404");
end
assert_true(caught_sym, "Invalid symbol 404 raises explicit exception");

// Auth error 401
auth_err_path = this_dir + "sample_data" + filesep() + "mock_market_data" + filesep() + "mock_twelvedata_auth_error.json";
auth_lines = mgetl(auth_err_path);
auth_json = fromJSON(strcat(auth_lines, ""));
caught_auth = %f;
try
    mda_parse_timeseries_response(auth_json, "AAPL", "NASDAQ", %f);
catch
    caught_auth = %t;
    err_str = strcat(lasterror(), " ");
    assert_true(strindex(err_str, "401") > 0, "Auth error message references HTTP 401");
end
assert_true(caught_auth, "Auth error 401 raises explicit exception");

// Empty symbol validation
caught_empty = %f;
try
    mda_fetch_market_data("", "NASDAQ", 120, %f);
catch
    caught_empty = %t;
end
assert_true(caught_empty, "Empty symbol raises explicit validation error");

// Missing API key validation (when unconfigured)
dummy_cfg = mda_default_config();
dummy_cfg.api_key = "";
caught_no_key = %f;
try
    mda_fetch_market_data("AAPL", "NASDAQ", 120, %t, dummy_cfg);
catch
    caught_no_key = %t;
    err_str = strcat(lasterror(), " ");
    assert_true(strindex(err_str, "No Twelve Data API key configured") > 0, "Unconfigured API key explains remediation steps");
end
assert_true(caught_no_key, "Missing API key raises explicit configuration error");

// Error sanitization (API key masking)
raw_leak = "HTTP error on https://api.twelvedata.com/time_series?symbol=AAPL&apikey=secret_token_abc12345&interval=1day";
clean_leak = mda_sanitize_error(raw_leak, "secret_token_abc12345");
assert_true(isempty(strindex(clean_leak, "secret_token_abc12345")), "mda_sanitize_error strips explicit secret token");
assert_true(~isempty(strindex(clean_leak, "apikey=***MASKED***")), "mda_sanitize_error masks apikey URL parameter");

raw_leak2 = "Connection failed with key super_secret_passphrase in response";
clean_leak2 = mda_sanitize_error(raw_leak2, "super_secret_passphrase");
assert_true(~isempty(strindex(clean_leak2, "***MASKED_API_KEY***")), "mda_sanitize_error masks custom api_key parameter in text");


// ---------------------------------------------------------------------------
// Group 5: Local Caching, Expiration & Provenance
// ---------------------------------------------------------------------------
mprintf("\n--- Group 5: Local Caching, Expiration & Provenance ---\n");

test_cache_sym = "MOCK_TEST_SYM";
test_cache_exch = "NASDAQ";
mock_payload = fromJSON(strcat(mgetl(mock_aapl_path), ""));

// Write cache
w_ok = mda_write_cache(test_cache_sym, test_cache_exch, 65, mock_payload);
assert_true(w_ok, "Writing payload to local cache succeeds");

// Read cache hit (with 4 hour TTL)
[cached_res, is_valid] = mda_read_cache(test_cache_sym, test_cache_exch, 65, 4.0);
assert_true(is_valid, "Cache read indicates valid hit within TTL");
assert_equal_val(cached_res.status, "ok", "Cached payload preserves status");

// Cache provenance metadata: retrieval time vs cache access time
parsed_cached = mda_parse_timeseries_response(cached_res, test_cache_sym, test_cache_exch, %t);
assert_true(isfield(parsed_cached, "retrieval_time"), "Cached response has retrieval_time");
assert_true(isfield(parsed_cached, "cache_access_time"), "Cached response has cache_access_time");
assert_true(strindex(parsed_cached.data_freshness, "Local Cache Hit") > 0, "Cached response freshness indicates Local Cache Hit");

// Read cache with 0 TTL (expired)
[cached_expired, is_expired_valid] = mda_read_cache(test_cache_sym, test_cache_exch, 65, -0.01);
assert_true(~is_expired_valid, "Cache read correctly rejects expired payload (TTL <= 0)");

// Corrupted cache file handling
corrupt_sym = "CORRUPT_TEST_SYM";
corrupt_fpath = mda_cache_path(corrupt_sym, "NASDAQ", 65);
mputl("{invalid_json_content: [[[[", corrupt_fpath);
[corrupt_res, is_corrupt_valid] = mda_read_cache(corrupt_sym, "NASDAQ", 65, 4.0);
assert_true(~is_corrupt_valid, "Corrupt cache JSON is safely rejected without crash");
if isfile(corrupt_fpath) then mdelete(corrupt_fpath); end


// ---------------------------------------------------------------------------
// Group 6: Model Engine Interoperability on Live Market Schema
// ---------------------------------------------------------------------------
mprintf("\n--- Group 6: Model Engine Interoperability on Real Market Data ---\n");

// Quality summary & report formatting
dq = data_quality_summary(aapl_data, 0.8);
assert_equal_val(dq.rows, 65, "dq.rows matches market data row count");
assert_equal_val(dq.train_rows, 52, "dq.train_rows = round(65 * 0.8) = 52");
assert_equal_val(dq.test_rows, 13, "dq.test_rows = 13");
assert_equal_val(dq.duplicates, 0, "dq.duplicates is 0");
assert_true(dq.chronological, "dq.chronological is %t");

rep_lines = format_data_quality(dq, "Live Market: AAPL (NASDAQ)");
assert_true(size(rep_lines, 1) >= 12, "format_data_quality returns complete text report with provider metadata");
assert_equal_val(dq.provider, "Twelve Data", "Data quality summary preserves Twelve Data provider");
assert_equal_val(dq.symbol, "AAPL", "Data quality summary preserves AAPL symbol");
assert_equal_val(dq.exchange, "NASDAQ", "Data quality summary preserves NASDAQ exchange");
assert_true(strindex(strcat(rep_lines, " "), "Twelve Data") > 0, "Report text includes Twelve Data attribution");

// Cached data quality summary provenance
dq_cached = data_quality_summary(parsed_cached, 0.8);
assert_equal_val(dq_cached.provider, "Twelve Data", "Cached data preserves provider");
assert_true(isfield(dq_cached, "cache_access_time"), "dq struct contains cache_access_time");
rep_cached = format_data_quality(dq_cached, "Cached AAPL");
assert_true(strindex(strcat(rep_cached, " "), "Loaded from cache:") > 0, "format_data_quality displays Loaded from cache timestamp");

// Model Fitting: Linear Regression
split_cal = dq.train_rows;
lr_res = run_model(aapl_data, "LR", split_cal, 5, 0.2, 0.1);
assert_true(lr_res.next_price > 0, "LR produces positive next price forecast on real market data");
assert_true(lr_res.metrics.rmse > 0, "LR test RMSE > 0");
assert_true(lr_res.ci_hi > lr_res.ci_lo, "LR forecast interval upper > lower");

// Model Fitting: Autoregressive AR(5)
ar_res = run_model(aapl_data, "AR", split_cal, 5, 0.2, 0.1);
assert_true(ar_res.next_price > 0, "AR produces positive next price forecast on real market data");
assert_true(ar_res.ci_hi > ar_res.ci_lo, "AR forecast interval upper > lower");

// Model Fitting: Exponential Smoothing (Holt linear)
es_res = run_model(aapl_data, "ES", split_cal, 5, 0.2, 0.1);
assert_true(es_res.next_price > 0, "ES produces positive next price forecast on real market data");
assert_true(es_res.ci_hi > es_res.ci_lo, "ES forecast interval upper > lower");

// Model Comparison & Ranking
cmp = compare_models(aapl_data, 0.8, 5, 0.2, 0.1, 3);
assert_equal_val(length(cmp.results), 4, "compare_models fits all 4 models (LR, AR, ES, Naive)");
assert_true(cmp.rank.best_idx >= 2 & cmp.rank.best_idx <= 4, "compare_models identifies best predictive model");
best_res = cmp.results(cmp.rank.best_idx);
assert_true(best_res.next_price > 0, "Best model has positive next price forecast");

// Walk-Forward Validation
wf = walk_forward_all(aapl_data, 2, 5, 0.2, 0.1);
assert_true(wf.n_used >= 1, "Walk-forward completes fold(s) on market data");
assert_true(wf.mean_rmse(4) > 0, "Walk-forward ES mean RMSE > 0");

// Backtest Execution
curr_price = aapl_data.close(split_cal);
sig = generate_signal(curr_price, lr_res.next_price, 1.0, -1.0);
y_act = aapl_data.close(split_cal+1:$);
test_dates = aapl_data.dates(split_cal+1:$);
bt = run_backtest(y_act, lr_res.y_pred, 1.0, -1.0, 10000.0, 0.1, 0.05);
assert_true(bt.strategy_final > 0, "Backtest completes with positive portfolio value");
assert_true(bt.n_trades >= 0, "Backtest records trade count");


// ---------------------------------------------------------------------------
// Group 7: Live Fetch Configuration Robustness & Directory Independence
// ---------------------------------------------------------------------------
mprintf("\n--- Group 7: Live Fetch Configuration Robustness & Directory Independence ---\n");

// 1. Missing API key handling
cfg_missing = mda_default_config();
assert_equal_val(cfg_missing.api_key, "", "Default config has empty API key");
missing_err_thrown = %f;
try
    mda_fetch_market_data("AAPL", "NASDAQ", 120, %t, cfg_missing);
catch
    err_str = strcat(lasterror(), " ");
    if strindex(err_str, "Market data configuration required") <> [] then
        missing_err_thrown = %t;
    end
end
assert_true(missing_err_thrown, "Missing API key raises explicit configuration error");

// 2. Valid environment-variable configuration
setenv("TWELVE_DATA_API_KEY", "  test_env_key_valid_999  ");
cfg_env = mda_load_config();
assert_equal_val(cfg_env.api_key, "test_env_key_valid_999", "Whitespace in TWELVE_DATA_API_KEY is trimmed");
setenv("TWELVE_DATA_API_KEY", """quoted_env_key_888""");
cfg_env_q = mda_load_config();
assert_equal_val(cfg_env_q.api_key, "quoted_env_key_888", "Enclosing quotes in TWELVE_DATA_API_KEY are stripped");

// 3. Valid JSON configuration
tmp_json = TMPDIR + filesep() + "test_mda_config.json";
mputl(["{""provider"": ""twelvedata"", ""api_key"": ""custom_json_key_777""}"], tmp_json);
setenv("TWELVE_DATA_API_KEY", "");
cfg_json = mda_load_config(tmp_json);
assert_equal_val(cfg_json.api_key, "custom_json_key_777", "mda_load_config parses valid JSON config");

// 4. Relative-path and alternate-working-directory startup
orig_pwd = pwd();
try
    chdir(TMPDIR);
    root_from_tmp = mda_project_root();
    assert_true(isdir(root_from_tmp), "mda_project_root resolves to valid directory from arbitrary CWD");
    assert_true(isdir(root_from_tmp + "01_Source_Code") | isdir(root_from_tmp + "config"), ..
                "mda_project_root discovers StockVision root containing 01_Source_Code or config");
    chdir(orig_pwd);
catch
    chdir(orig_pwd);
    assert_true(%f, "Directory independence test encountered error");
end

// 5. Malformed configuration JSON
tmp_bad_json = TMPDIR + filesep() + "test_mda_bad_config.json";
mputl(["{ provider: INVALID_JSON_WITHOUT_QUOTES ..."], tmp_bad_json);
cfg_bad = mda_load_config(tmp_bad_json);
assert_equal_val(cfg_bad.api_key, "", "Malformed JSON does not crash and defaults api_key to empty");
assert_true(cfg_bad.config_error <> "", "Malformed JSON records config_error message");

// 6. Environment variable precedence and empty values
// 6a: Empty env var does not overwrite file key
setenv("TWELVE_DATA_API_KEY", "   ");
cfg_prec1 = mda_load_config(tmp_json);
assert_equal_val(cfg_prec1.api_key, "custom_json_key_777", "Empty env var does not overwrite valid file key");

// 6b: Placeholder env var does not overwrite file key
setenv("TWELVE_DATA_API_KEY", "YOUR_TWELVE_DATA_API_KEY_HERE");
cfg_prec2 = mda_load_config(tmp_json);
assert_equal_val(cfg_prec2.api_key, "custom_json_key_777", "Placeholder env var does not overwrite valid file key");

// 6c: Valid env var overrides file key
setenv("TWELVE_DATA_API_KEY", "override_env_key_666");
cfg_prec3 = mda_load_config(tmp_json);
assert_equal_val(cfg_prec3.api_key, "override_env_key_666", "Valid env var overrides JSON file key");
setenv("TWELVE_DATA_API_KEY", "");

// Clean up temp test files
mdelete(tmp_json);
mdelete(tmp_bad_json);

// 7. Offline analysis with no API key
d_synth_test = load_dataset(mda_adapter_dir() + "sample_data/tech_growth_stock.csv");
assert_true(d_synth_test.n >= 100, "Offline synthetic dataset loads without API key");
lr_synth = run_model(d_synth_test, "LR", 80, 5, 0.2, 0.1);
assert_true(lr_synth.next_price > 0, "Model engine runs offline analysis without API key");

// 8. Fetch Live failure preserving existing data
existing_data = d_synth_test;
fetch_failed = %f;
dummy_bad_cfg = mda_default_config();
dummy_bad_cfg.api_key = "";
try
    mda_fetch_market_data("NONEXISTENT_TICKER_XYZ", "NASDAQ", 120, %t, dummy_bad_cfg);
catch
    fetch_failed = %t;
end
assert_true(fetch_failed, "Invalid fetch raises error without crashing");
assert_equal_val(existing_data.n, d_synth_test.n, "Existing data structure is perfectly preserved on fetch failure");
assert_equal_val(existing_data.close(1), d_synth_test.close(1), "Existing price series unaltered on fetch failure");

// 9. Ensuring mock/synthetic data is never labelled as live
is_live_flag = %f;
if isfield(d_synth_test, "source_mode") then
    if d_synth_test.source_mode == "LIVE_MARKET" then is_live_flag = %t; end
end
assert_true(~is_live_flag, "Synthetic dataset is never flagged as LIVE_MARKET");
assert_true(aapl_data.data_freshness <> "End-of-Day / 15m Delayed [Live Network Fetch]", ..
            "Mock market fixture is never labeled as live network fetch");

// 10. Credential redaction in logs and error messages
secret_key = "secret_test_token_abc123";
err_with_secret = "Failed to connect to https://api.twelvedata.com/time_series?apikey=" + secret_key + " (HTTP 401)";
clean_err = mda_sanitize_error(err_with_secret, secret_key);
assert_true(strindex(clean_err, secret_key) == [], "Secret key is redacted from error text");
assert_true(strindex(clean_err, "***MASKED") <> [], "Error text contains masked marker");

// 11. Audit Sprint Regression Tests: Numeric JSON, List Payloads, Null Key, Safe Paths & Unsorted Gaps
// 11a. Numeric OHLCV fields & unsorted chronological gap detection
num_payload = struct("meta", struct("symbol", "TESTNUM", "exchange", "NASDAQ", "currency", "USD", "exchange_timezone", "UTC"), ..
                     "values", list());
for dd = 20:-1:1
    num_payload.values($+1) = struct("datetime", msprintf("2025-02-%02d", dd), "open", 100+dd, "high", 102+dd, "low", 99+dd, "close", 101+dd, "volume", 5000);
end
for dd = 10:-1:1
    num_payload.values($+1) = struct("datetime", msprintf("2025-01-%02d", dd), "open", 90+dd, "high", 92+dd, "low", 89+dd, "close", 91+dd, "volume", 5000);
end
d_num_list = mda_parse_timeseries_response(num_payload, "TESTNUM", "NASDAQ", %f);
assert_equal_val(d_num_list.n, 30, "mda_parse_timeseries_response handles list() and numeric OHLCV fields");
assert_equal_val(d_num_list.quality.date_gaps, 1, "mda_parse_timeseries_response preserves true date gap on unsorted bars");

// 11b. Null api_key in JSON defaults cleanly to empty string "" (never [])
null_cfg_path = TMPDIR + filesep() + "sv_null_key_cfg.json";
mputl("{""provider"":""twelvedata"",""api_key"":null}", null_cfg_path);
cfg_null = mda_load_config(null_cfg_path);
assert_true(typeof(cfg_null.api_key) == "string" & cfg_null.api_key == "", "Null JSON api_key resolves safely to empty string");

// 11c. Cache path sanitization for unsafe symbol tokens & fetch URL guard
safe_cache_p = mda_cache_path("BTC/USD", "AUTO", 120);
assert_true(strindex(basename(safe_cache_p), "/") == [] & strindex(basename(safe_cache_p), "\") == [], "mda_cache_path sanitizes slash characters");
bad_sym_caught = %f;
try
    mda_fetch_market_data("AAPL&bad=1", "NASDAQ", 120, %f);
catch
    bad_sym_caught = %t;
end
assert_true(bad_sym_caught, "mda_fetch_market_data rejects URL-unsafe query characters in symbol");


// ---------------------------------------------------------------------------
// Group 8: Twelve Data Configuration Resolution, Precedence & Diagnostics
// ---------------------------------------------------------------------------
mprintf("\n--- Group 8: Twelve Data Configuration Resolution & Diagnostics ---\n");

// 12a. Cleared globals + unrelated CWD must never crash mda_adapter_dir / mda_project_root
orig_pwd_12 = pwd();
orig_env_12 = getenv("TWELVE_DATA_API_KEY", "");
setenv("TWELVE_DATA_API_KEY", "");
clearglobal MDA_SCRIPT_DIR APP_DIR;
no_crash_clr = %t;
root_after_clr = "";
try
    chdir(TMPDIR);
    adir_clr = mda_adapter_dir();
    root_after_clr = mda_project_root();
    chdir(orig_pwd_12);
catch
    chdir(orig_pwd_12);
    no_crash_clr = %f;
end
// Restore MDA_SCRIPT_DIR cleanly
exec(adapter_path, -1);
assert_true(no_crash_clr, "Cleared globals + unrelated CWD does not crash mda_adapter_dir()");
assert_true(isdir(root_after_clr), "mda_project_root() resolves valid directory even after clearglobal");

// 12b. Missing explicit custom_path does NOT silently fall back to repo config
missing_custom = TMPDIR + filesep() + "nonexistent_sv_cfg_12345.json";
if isfile(missing_custom) then mdelete(missing_custom); end
cfg_miss_custom = mda_load_config(missing_custom);
assert_equal_val(cfg_miss_custom.api_key, "", "Missing custom_path returns empty api_key (no silent repo fallback)");
assert_true(strindex(cfg_miss_custom.config_error, "not found") <> [], "Missing custom_path sets clear not-found config_error");

// 12c. Known placeholders & control-char keys rejected cleanly
ph_cfg = TMPDIR + filesep() + "sv_ph_cfg.json";
mputl("{""provider"":""twelvedata"",""api_key"":""YOUR_ACTUAL_TWELVE_DATA_API_KEY""}", ph_cfg);
cfg_ph1 = mda_load_config(ph_cfg);
assert_true(cfg_ph1.api_key == "" & cfg_ph1.key_state == "placeholder", "Rejects YOUR_ACTUAL_TWELVE_DATA_API_KEY placeholder");
mputl("{""provider"":""twelvedata"",""api_key"":""YOUR_KEY_HERE""}", ph_cfg);
cfg_ph2 = mda_load_config(ph_cfg);
assert_true(cfg_ph2.api_key == "" & cfg_ph2.key_state == "placeholder", "Rejects YOUR_KEY_HERE placeholder");
if isfile(ph_cfg) then mdelete(ph_cfg); end

// Tab/CRLF trimmed on valid env key; delimiter/control-char key rejected safely without leaking key
setenv("TWELVE_DATA_API_KEY", ascii(9) + "td_env_clean_789" + ascii(13) + ascii(10));
cfg_env_trim = mda_load_config();
assert_equal_val(cfg_env_trim.api_key, "td_env_clean_789", "TWELVE_DATA_API_KEY trims tabs and CR/LF");
setenv("TWELVE_DATA_API_KEY", "bad&secret=leak123");
cfg_env_bad = mda_load_config(missing_custom);
assert_true(cfg_env_bad.api_key == "" & strindex(cfg_env_bad.config_error, "not allowed") <> [] & ..
            strindex(cfg_env_bad.config_error, "leak123") == [], ..
            "Invalid delimiter in TWELVE_DATA_API_KEY produces diagnostic without leaking secret");
setenv("TWELVE_DATA_API_KEY", "");

// 12d. Unsupported provider and non-object JSON rejected accurately
unsup_cfg = TMPDIR + filesep() + "sv_unsup_cfg.json";
mputl("{""provider"":""alphavantage"",""api_key"":""td_dummy_key_123""}", unsup_cfg);
cfg_unsup = mda_load_config(unsup_cfg);
assert_true(strindex(cfg_unsup.config_error, "Unsupported") <> [], "Unsupported provider records explicit config_error");
arr_cfg = TMPDIR + filesep() + "sv_arr_cfg.json";
mputl("[1, 2, 3]", arr_cfg);
cfg_arr = mda_load_config(arr_cfg);
assert_true(cfg_arr.api_key == "" & strindex(cfg_arr.config_error, "JSON object") <> [], "Non-object JSON records explicit config_error");
if isfile(unsup_cfg) then mdelete(unsup_cfg); end
if isfile(arr_cfg) then mdelete(arr_cfg); end

// 12e. Precedence: TWELVE_DATA_API_KEY env > config/market_data_config.json > .env (isolated temp tree)
iso_dir = TMPDIR + filesep() + "sv_prec_iso";
mkdir(iso_dir);
mkdir(iso_dir + filesep() + "config");
mputl("TWELVE_DATA_API_KEY=dotenv_only_key_111", iso_dir + filesep() + ".env");
mputl("{""provider"":""twelvedata"",""api_key"":""""}", iso_dir + filesep() + "config" + filesep() + "market_data_config.json");
clearglobal MDA_SCRIPT_DIR APP_DIR;
try
    chdir(iso_dir);
    // Stub mda_adapter_dir momentarily to point to iso_dir so cand1..3 stay inside iso_dir
    funcprot(0);
    function p_iso = mda_adapter_dir(); p_iso = pwd() + filesep(); endfunction
    cfg_p1 = mda_load_config();
    mputl("{""provider"":""twelvedata"",""api_key"":""json_file_key_222""}", iso_dir + filesep() + "config" + filesep() + "market_data_config.json");
    cfg_p2 = mda_load_config();
    setenv("TWELVE_DATA_API_KEY", "process_env_key_333");
    cfg_p3 = mda_load_config();
    setenv("TWELVE_DATA_API_KEY", "");
    clear mda_adapter_dir;
    chdir(orig_pwd_12);
    exec(adapter_path, -1);
    assert_equal_val(cfg_p1.api_key, "dotenv_only_key_111", "Precedence: .env supplies key when env and JSON are unset");
    assert_equal_val(cfg_p2.api_key, "json_file_key_222", "Precedence: JSON config overrides .env key");
    assert_equal_val(cfg_p3.api_key, "process_env_key_333", "Precedence: TWELVE_DATA_API_KEY env overrides JSON and .env");
catch
    setenv("TWELVE_DATA_API_KEY", "");
    clear mda_adapter_dir;
    chdir(orig_pwd_12);
    exec(adapter_path, -1);
    assert_true(%f, "Isolated precedence check threw unexpected error");
end
mdelete(iso_dir + filesep() + "config" + filesep() + "market_data_config.json");
mdelete(iso_dir + filesep() + ".env");
rmdir(iso_dir + filesep() + "config");
rmdir(iso_dir);

// 12f. Case-insensitive apikey + Authorization redaction in mda_sanitize_error
raw_leak_ci = "GET fail https://api.twelvedata.com/time_series?symbol=INFY&APIKEY=TD_Secret_999&exchange=NSE Authorization: apikey TD_Secret_999";
clean_ci = mda_sanitize_error(raw_leak_ci, "TD_Secret_999");
assert_true(strindex(clean_ci, "TD_Secret_999") == [] & strindex(clean_ci, "apikey=***MASKED***") <> [] & ..
            strindex(clean_ci, "Authorization: ***MASKED***") <> [], ..
            "mda_sanitize_error masks uppercase APIKEY, Authorization header, and raw key");

// ---------------------------------------------------------------------------
// Group 9: Header Authentication, Host Allowlist & Error Redaction
// ---------------------------------------------------------------------------
mprintf("\n--- Group 9: Twelve Data Header Auth & Base URL Security ---\n");

// 13a. Base URL allowlist blocks non-HTTPS, userinfo @, untrusted hosts, and query/fragment overrides
bad_bases = ["http://plain.invalid", ..
             "https://api.twelvedata.com@evil.invalid", ..
             "https://evil.invalid", ..
             "https://api.twelvedata.com/x?y=1#"];
for bi = 1:size(bad_bases, "*")
    cfg_badb = mda_default_config();
    cfg_badb.api_key = "TD_UNIT_HDR_KEY_99";
    cfg_badb.cache_enabled = %f;
    cfg_badb.base_url = bad_bases(bi);
    b_blocked = %f;
    try
        mda_fetch_market_data("INFY", "NSE", 120, %t, cfg_badb);
    catch
        b_blocked = (strindex(lasterror(), "base URL") <> []);
    end
    assert_true(b_blocked, "Blocks untrusted base_url before transport: " + bad_bases(bi));
end

// 13b. Direct http_get spy confirms zero ?apikey= in URL, Authorization header, and safe curl flags
global hg_calls hg_argc hg_url hg_hdrs hg_timeout hg_follow hg_verbose hg_mode;
hg_calls = 0; hg_argc = 0; hg_url = ""; hg_hdrs = []; hg_timeout = -1; hg_follow = %t; hg_verbose = %t; hg_mode = "ok";
funcprot(0);
function [rv_hg, hc_hg] = http_get(url_hg, headers, timeout, follow, verbose)
    global hg_calls hg_argc hg_url hg_hdrs hg_timeout hg_follow hg_verbose hg_mode;
    hg_calls = hg_calls + 1;
    hg_argc = argn(2);
    hg_url = url_hg; hg_hdrs = headers; hg_timeout = timeout; hg_follow = follow; hg_verbose = verbose;
    if hg_mode == "throw_hdr" then
        error("Transport failure Authorization: apikey TD_UNIT_HDR_KEY_99 url=" + url_hg);
    elseif hg_mode == "timeout_err" then
        error("Operation timed out after 15000 milliseconds with Authorization: apikey TD_UNIT_HDR_KEY_99");
    elseif hg_mode == "echo_401" then
        rv_hg = "{""status"":""error"",""code"":401,""message"":""Invalid key TD_UNIT_HDR_KEY_99""}";
        hc_hg = 401;
    elseif hg_mode == "http_400_json" then
        rv_hg = "{""status"":""error"",""code"":400,""message"":""Invalid symbol BADSYM with key TD_UNIT_HDR_KEY_99""}";
        hc_hg = 400;
    elseif hg_mode == "http_401_text" then
        rv_hg = "Unauthorized access for Authorization: apikey TD_UNIT_HDR_KEY_99";
        hc_hg = 401;
    elseif hg_mode == "http_403_empty" then
        rv_hg = "";
        hc_hg = 403;
    elseif hg_mode == "http_429_html" then
        rv_hg = "<html><body><h1>429 Too Many Requests</h1>Authorization: apikey TD_UNIT_HDR_KEY_99</body></html>";
        hc_hg = 429;
    elseif hg_mode == "http_500_html" then
        rv_hg = "<html><body>500 Internal Server Error key=TD_UNIT_HDR_KEY_99</body></html>";
        hc_hg = 500;
    elseif hg_mode == "http_503_json_no_status" then
        rv_hg = "{""message"":""Service overloaded for TD_UNIT_HDR_KEY_99""}";
        hc_hg = 503;
    elseif hg_mode == "http_200_bad_json" then
        rv_hg = "{""values"":[{bad_json_TD_UNIT_HDR_KEY_99";
        hc_hg = 200;
    elseif hg_mode == "http_200_no_values" then
        rv_hg = "{""status"":""ok"",""meta"":{""symbol"":""REG_TEST_SYM""}}";
        hc_hg = 200;
    elseif hg_mode == "http_200_struct_ok" then
        rv_hg = fromJSON(strcat(mgetl(mda_adapter_dir() + "sample_data/mock_market_data/mock_twelvedata_infy_nse.json"), ""));
        hc_hg = 200;
    elseif hg_mode == "http_200_struct_err429" then
        rv_hg = struct("status", "error", "code", 429, "message", "Rate limit for TD_UNIT_HDR_KEY_99");
        hc_hg = 200;
    elseif hg_mode == "http_503_struct_no_status" then
        rv_hg = struct("error", struct("message", "Backend overloaded TD_UNIT_HDR_KEY_99"));
        hc_hg = 503;
    elseif hg_mode == "http_500_trunc_key" then
        pad_prefix = strcat(repmat("X", 1, 188), "");
        rv_hg = pad_prefix + "TD_UNIT_HDR_KEY_99_TRAILING_TEXT";
        hc_hg = 500;
    elseif hg_mode == "http_200_struct_no_status" then
        base_st = fromJSON(strcat(mgetl(mda_adapter_dir() + "sample_data/mock_market_data/mock_twelvedata_infy_nse.json"), ""));
        rv_hg = struct("meta", base_st.meta, "values", base_st.values);
        hc_hg = 200;
    elseif hg_mode == "http_200_wrong_status_and_meta" then
        base_st = fromJSON(strcat(mgetl(mda_adapter_dir() + "sample_data/mock_market_data/mock_twelvedata_infy_nse.json"), ""));
        rv_hg = struct("status", 200, "meta", 123, "values", base_st.values);
        hc_hg = 200;
    elseif hg_mode == "http_503_struct_err_empty" then
        rv_hg = struct("error", struct());
        hc_hg = 503;
    elseif hg_mode == "http_200_struct_err_no_msg" then
        rv_hg = struct("status", "error", "code", 403);
        hc_hg = 200;
    elseif hg_mode == "http_502_struct_wrong_types" then
        rv_hg = struct("message", [1, 2], "error", 502);
        hc_hg = 502;
    elseif hg_mode == "http_200_struct_wrong_error_types" then
        rv_hg = struct("status", "error", "code", "401", "message", ["err1", "err2"]);
        hc_hg = 200;
    else
        rv_hg = strcat(mgetl(mda_adapter_dir() + "sample_data/mock_market_data/mock_twelvedata_infy_nse.json"), "");
        hc_hg = 200;
    end
endfunction

cfg_hdr = mda_default_config();
cfg_hdr.api_key = "TD_UNIT_HDR_KEY_99";
cfg_hdr.cache_enabled = %f;
d_hdr = mda_fetch_market_data("INFY", "NSE", 120, %t, cfg_hdr);
assert_true(hg_calls == 1 & d_hdr.symbol == "INFY" & d_hdr.source_mode == "LIVE_MARKET", ..
            "mda_http_get delegates cleanly to native http_get");
assert_true(hg_argc == 5 & hg_timeout == 15 & hg_follow == %f & hg_verbose == %f, ..
            "Native http_get enforces timeout=15, follow=%f, verbose=%f");
assert_true(strindex(convstr(hg_url, "l"), "apikey") == [] & strindex(hg_url, "TD_UNIT_HDR_KEY_99") == [] & ..
            or(hg_hdrs == "Authorization: apikey TD_UNIT_HDR_KEY_99"), ..
            "Twelve Data API key sent strictly in Authorization: apikey header (zero ?apikey= in URL)");

// 13c. Transport error and 401 payload echoing key never leak raw secret
hg_mode = "throw_hdr";
err_net_caught = %f; err_net_msg = "";
try
    mda_fetch_market_data("INFY", "NSE", 120, %t, cfg_hdr);
catch
    err_net_caught = %t;
    err_net_msg = strcat(lasterror(), " ");
end
assert_true(err_net_caught & strindex(err_net_msg, "TD_UNIT_HDR_KEY_99") == [] & ..
            strindex(err_net_msg, "***MASKED") <> [], ..
            "Transport exception redacts Authorization header and raw API key");

hg_mode = "echo_401";
err_401_caught = %f; err_401_msg = "";
try
    mda_fetch_market_data("INFY", "NSE", 120, %t, cfg_hdr);
catch
    err_401_caught = %t;
    err_401_msg = strcat(lasterror(), " ");
end
assert_true(err_401_caught & strindex(err_401_msg, "TD_UNIT_HDR_KEY_99") == [] & ..
            strindex(err_401_msg, "***MASKED") <> [], ..
            "Provider HTTP 401 error echoing API key is sanitized before propagation");

// 13d. Non-200 HTTP status handling, malformed 200 JSON, timeout, cache safety & secret sanitization
reg_sym = "REG_HTTP_TEST";
reg_exch = "NASDAQ";
reg_cache_p = mda_cache_path(reg_sym, reg_exch, 120);
if isfile(reg_cache_p) then mdelete(reg_cache_p); end

cfg_reg = mda_default_config();
cfg_reg.api_key = "TD_UNIT_HDR_KEY_99";
cfg_reg.cache_enabled = %t;

reg_cases = ["http_400_json", "HTTP 400", "values", "HTTP 400 JSON error preserved"; ..
             "http_401_text", "HTTP 401", "JSON error", "HTTP 401 plain-text auth error preserved without JSON misreporting"; ..
             "http_403_empty", "HTTP 403", "values", "HTTP 403 empty body returns auth error cleanly"; ..
             "http_429_html", "HTTP 429", "JSON error", "HTTP 429 HTML response returns rate-limit error cleanly"; ..
             "http_500_html", "HTTP 500", "values", "HTTP 500 HTML response returns server error cleanly"; ..
             "http_503_json_no_status", "HTTP 503", "values", "HTTP 503 JSON without status field reports HTTP 503 (not missing values)"; ..
             "http_503_struct_no_status", "HTTP 503", "values", "HTTP 503 decoded struct reports HTTP 503 cleanly"; ..
             "http_200_struct_err429", "HTTP 429", "values", "HTTP 200 JSON error struct maps to sanitized HTTP 429 error"; ..
             "http_200_bad_json", "JSON error", "values", "HTTP 200 malformed JSON reports parse failure cleanly"; ..
             "http_200_no_values", "values", "HTTP 401", "HTTP 200 JSON missing values reports missing values error"; ..
             "http_500_trunc_key", "HTTP 500", "TD_UNIT", "HTTP 500 redacts key before 200-char truncation (no partial key leak)"; ..
             "http_503_struct_err_empty", "HTTP 503", "Unknown field", "HTTP 503 error struct without message fails safely without field error"; ..
             "http_200_struct_err_no_msg", "HTTP 403", "Unknown field", "HTTP 200 status:error struct without message maps cleanly to HTTP 403"; ..
             "http_502_struct_wrong_types", "HTTP 502", "values", "HTTP 502 struct with wrongly typed message/error fails safely"; ..
             "http_200_struct_wrong_error_types", "HTTP 401", "Unknown field", "HTTP 200 error struct with string code and array message fails cleanly"; ..
             "timeout_err", "network error", "values", "Timeout failure raises sanitized Market data network error"];

for ri = 1:size(reg_cases, 1)
    hg_mode = reg_cases(ri, 1);
    exp_sub = reg_cases(ri, 2);
    forbid_sub = reg_cases(ri, 3);
    desc_r = reg_cases(ri, 4);
    caught_r = %f; msg_r = "";
    try
        mda_fetch_market_data(reg_sym, reg_exch, 120, %t, cfg_reg);
    catch
        caught_r = %t;
        msg_r = strcat(lasterror(), " ");
    end
    assert_true(caught_r & strindex(msg_r, exp_sub) <> [] & strindex(msg_r, forbid_sub) == [] & ..
                strindex(msg_r, "TD_UNIT_HDR_KEY_99") == [] & ~isfile(reg_cache_p), desc_r);
end

// Verify clean HTTP 200 (both string JSON and pre-decoded struct) succeeds and writes valid cache
reg_ok_cache_p = mda_cache_path("REG_CACHE_OK", "NSE", 120);
if isfile(reg_ok_cache_p) then mdelete(reg_ok_cache_p); end
hg_mode = "ok";
d_reg_ok = mda_fetch_market_data("REG_CACHE_OK", "NSE", 120, %t, cfg_reg);
assert_true(d_reg_ok.n == 65 & d_reg_ok.source_mode == "LIVE_MARKET" & isfile(reg_ok_cache_p), ..
            "HTTP 200 valid JSON string fetch succeeds after error checks and writes cache");
if isfile(reg_ok_cache_p) then mdelete(reg_ok_cache_p); end

hg_mode = "http_200_struct_ok";
d_reg_st = mda_fetch_market_data("REG_CACHE_OK", "NSE", 120, %t, cfg_reg);
assert_true(d_reg_st.n == 65 & d_reg_st.source_mode == "LIVE_MARKET" & isfile(reg_ok_cache_p), ..
            "HTTP 200 pre-decoded struct fetch succeeds cleanly without type errors");
if isfile(reg_ok_cache_p) then mdelete(reg_ok_cache_p); end

hg_mode = "http_200_struct_no_status";
d_reg_nost = mda_fetch_market_data("REG_CACHE_OK", "NSE", 120, %t, cfg_reg);
assert_true(d_reg_nost.n == 65 & d_reg_nost.source_mode == "LIVE_MARKET" & isfile(reg_ok_cache_p), ..
            "HTTP 200 valid struct without status field parses and caches cleanly");
if isfile(reg_ok_cache_p) then mdelete(reg_ok_cache_p); end

hg_mode = "http_200_wrong_status_and_meta";
d_reg_badmeta = mda_fetch_market_data("REG_CACHE_OK", "NSE", 120, %t, cfg_reg);
assert_true(d_reg_badmeta.n == 65 & d_reg_badmeta.symbol == "REG_CACHE_OK", ..
            "HTTP 200 valid struct with non-string status and non-struct meta falls back safely");
if isfile(reg_ok_cache_p) then mdelete(reg_ok_cache_p); end

clear http_get;
exec(adapter_path, -1);

if orig_env_12 <> "" then setenv("TWELVE_DATA_API_KEY", orig_env_12); end


// ---------------------------------------------------------------------------
// Final Summary
// ---------------------------------------------------------------------------
mprintf("\n======================================================================\n");
mprintf("  Market Data Adapter Verification Results\n");
mprintf("  Total assertions: %d\n", n_passed + n_failed);
mprintf("  Passed:           %d\n", n_passed);
mprintf("  Failed:           %d\n", n_failed);
mprintf("======================================================================\n");

if n_failed > 0 then
    mprintf("FAIL: Market data adapter test suite encountered %d failure(s).\n", n_failed);
    exit(1);
else
    mprintf("ALL MARKET DATA ADAPTER TESTS PASSED SUCCESSFULLY.\n");
    exit(0);
end
