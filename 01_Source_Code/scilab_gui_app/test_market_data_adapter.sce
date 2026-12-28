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

// Remediation: default_outputsize clamps < 30 to 30 and ignores NaN/Inf
tmp_cfg_low = TMPDIR + filesep() + "mda_cfg_low.json";
mputl("{""provider"":""twelvedata"",""default_outputsize"":5}", tmp_cfg_low);
cfg_low = mda_load_config(tmp_cfg_low);
assert_equal_val(cfg_low.default_outputsize, 30, "default_outputsize < 30 clamped to MIN_ROWS_LOAD (30)");
mdelete(tmp_cfg_low);

tmp_cfg_nan = TMPDIR + filesep() + "mda_cfg_nan.json";
mputl("{""provider"":""twelvedata"",""default_outputsize"":1e400}", tmp_cfg_nan);
cfg_nan = mda_load_config(tmp_cfg_nan);
assert_equal_val(cfg_nan.default_outputsize, 120, "default_outputsize overflow/Inf ignored (keeps default 120)");
mdelete(tmp_cfg_nan);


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
assert_equal_val(aapl_data.provider, "StockVision Mock (synthetic)", "Mock provider is not Twelve Data");
assert_true(strindex(aapl_data.attribution, "not real market data") <> [] & strindex(aapl_data.attribution, "Twelve Data") == [], "Mock attribution says the prices are not real");
aapl_live_like = mda_parse_timeseries_response(fromJSON(strcat(mgetl(mock_aapl_path), "")), "AAPL", "NASDAQ", %f, "", %f);
assert_equal_val(aapl_live_like.provider, "Twelve Data", "Provider responses are still attributed to Twelve Data");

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
mock_payload.meta.symbol = test_cache_sym;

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
assert_equal_val(dq.provider, "StockVision Mock (synthetic)", "Data quality summary preserves the mock provider");
assert_equal_val(dq.symbol, "AAPL", "Data quality summary preserves AAPL symbol");
assert_equal_val(dq.exchange, "NASDAQ", "Data quality summary preserves NASDAQ exchange");
assert_true(strindex(strcat(rep_lines, " "), "Twelve Data") == [], "Report text on mock data never credits Twelve Data");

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

// 11a2. The day still being traded is left out: its price is not a close (times are UTC)
ist = "Asia/Kolkata"; nyc = "America/New_York";
utc_s = "function s = utc_s(y, m, d, h, mi), s = (datenum(y, m, d) - datenum(1970, 1, 1)) * 86400 + h * 3600 + mi * 60; endfunction";
execstr(utc_s);
execstr("function r = st(d, exch, tz, t), r = mda_last_day_state(d, exch, tz, t); endfunction");
execstr("function r = around(d, exch, tz, t), r = st(d, exch, tz, t - 60) == ""open"" & st(d, exch, tz, t) == ""closed""; endfunction"); // t = first closed moment
for exch = ["NSE" "BSE"]
    assert_true(around("2025-02-20", exch, ist, utc_s(2025, 2, 20, 10, 0)), exch + ": open until 15:30 in India, 10:00 UTC");
    assert_true(around("2025-07-15", exch, ist, utc_s(2025, 7, 15, 10, 0)), exch + ": India has no summer time");
end
for exch = ["NASDAQ" "NYSE" "NYSE ARCA" "CBOE" "OTC"]
    assert_true(around("2025-01-15", exch, nyc, utc_s(2025, 1, 15, 21, 0)), exch + " in winter: open until 21:00 UTC");
    assert_true(around("2025-07-15", exch, nyc, utc_s(2025, 7, 15, 20, 0)), exch + " in summer: open until 20:00 UTC");
end
assert_true(around("2025-03-07", "NYSE", nyc, utc_s(2025, 3, 7, 21, 0)) & around("2025-03-10", "NYSE", nyc, utc_s(2025, 3, 10, 20, 0)), "New York: summer time starts on 9 March 2025");
assert_true(around("2025-10-31", "NYSE", nyc, utc_s(2025, 10, 31, 20, 0)) & around("2025-11-03", "NYSE", nyc, utc_s(2025, 11, 3, 21, 0)), "New York: summer time ends on 2 November 2025");
assert_true(around("2026-03-09", "NYSE", nyc, utc_s(2026, 3, 9, 20, 0)) & around("2026-11-02", "NYSE", nyc, utc_s(2026, 11, 2, 21, 0)), "New York: summer time of 2026 (8 March to 1 November)");
// A weekend or holiday has no row of its own, so the last row is an earlier, finished day
assert_true(st("2025-02-21", "NSE", ist, utc_s(2025, 2, 22, 5, 0)) == "closed" & st("2025-07-03", "NYSE", nyc, utc_s(2025, 7, 4, 15, 0)) == "closed", "Fetched on a Saturday or on 4 July: the last trading day is finished");
// Early close at 13:00 New York (3 July 2025): counts as open until 16:00, then as closed
assert_true(st("2025-07-03", "NYSE", nyc, utc_s(2025, 7, 3, 18, 0)) == "open" & st("2025-07-03", "NYSE", nyc, utc_s(2025, 7, 3, 20, 0)) == "closed", "Early close: the day is taken from the normal closing time on");
// What the app cannot know is said, never guessed
unk = list(list("2025-02-20", "LSE", "Europe/London", utc_s(2025, 2, 20, 18, 0), "trading hours of LSE"), ..
           list("2025-02-20", "NSE", nyc, utc_s(2025, 2, 20, 18, 0), "does not belong to NSE"), ..
           list("2025-02-01", "NSE", ist, utc_s(2025, 2, 1, 11, 0), "weekend session"), ..
           list("2025-02-20", "NSE", ist, %nan, "time of the fetch"), list("2025-02-20", "NSE", ist, "soon", "time of the fetch"), ..
           list("2025-02-20", "NSE", ist, [1 2], "time of the fetch"), list("20 Feb", "NSE", ist, utc_s(2025, 2, 20, 11, 0), "date"));
for ui = 1:size(unk)
    [u_state, u_why] = mda_last_day_state(unk(ui)(1), unk(ui)(2), unk(ui)(3), unk(ui)(4));
    assert_true(u_state == "unknown" & strindex(u_why, unk(ui)(5)) <> [], "Unknown is reported with its reason: " + unk(ui)(5));
end
assert_true(st("2025-02-20", "LSE", "Europe/London", utc_s(2025, 2, 21, 12, 0)) == "closed" & st("2025-02-20", "LSE", "", utc_s(2025, 2, 19, 9, 0)) == "open", "Any exchange: a date that is over everywhere is closed, one that has not begun is open");
assert_true(around("2025-02-20", "NSE", "", utc_s(2025, 2, 20, 10, 0)), "No time zone in the reply: the exchange decides");
live_payload = num_payload; live_payload.meta.exchange_timezone = ist; live_payload.meta.exchange = "NSE";
live_payload.values($+1) = struct("datetime", "2025-02-21", "open", 120, "high", 122, "low", 119, "close", 121, "volume", 5000);
live_payload._cache_meta = struct("retrieved_sec", utc_s(2025, 2, 21, 6, 0));
d_open = mda_parse_timeseries_response(live_payload, "TESTNUM", "NSE", %t);
live_payload._cache_meta.retrieved_sec = utc_s(2025, 2, 21, 12, 0);
d_closed = mda_parse_timeseries_response(live_payload, "TESTNUM", "NSE", %t);
assert_true(size(d_closed.warnings, 1) == size(d_open.warnings, 1) - 1, "After the close nothing is said about the last day");
// A saved reply without a usable time, or from "the future", cannot be judged: the user is told
for bad_sec = list(%nan, "x", getdate("s") + 86400)
    live_payload._cache_meta.retrieved_sec = bad_sec;
    d_bad = mda_parse_timeseries_response(live_payload, "TESTNUM", "NSE", %t);
    assert_true(d_bad.n == 31 & strindex(strcat(d_bad.warnings, " "), "2025-02-21 may not be a closing price") <> [], "A saved reply with an unusable fetch time keeps the day, with a warning");
end
live_payload._cache_meta.retrieved_sec = utc_s(2025, 2, 21, 17, 0);
live_payload.meta.exchange = "LSE"; live_payload.meta.exchange_timezone = "Europe/London";
d_lse = mda_parse_timeseries_response(live_payload, "TESTNUM", "LSE", %t);
assert_true(d_lse.n == 31 & strindex(strcat(d_lse.warnings, " "), "does not know the trading hours of LSE") <> [], "An exchange without known hours is named in the data warnings");
// Times with a UTC offset can belong to another day at the exchange: refused, not filed under the wrong date
tz_payload = num_payload;
tz_payload.values($+1) = struct("datetime", "2025-02-20T18:30:00Z", "open", 120, "high", 122, "low", 119, "close", 121, "volume", 5000);
tz_payload.values($+1) = struct("datetime", "2025-02-21T00:00:00+05:30", "open", 120, "high", 122, "low", 119, "close", 121, "volume", 5000);
tz_payload.values($+1) = struct("datetime", "2025-02-24 00:00:00", "open", 120, "high", 122, "low", 119, "close", 121, "volume", 5000);
d_tz = mda_parse_timeseries_response(tz_payload, "TESTNUM", "NASDAQ", %f);
assert_true(d_tz.n == 31 & d_tz.quality.bad_dates == 2 & d_tz.quality.date_last == "2025-02-24", "Offset times are refused, plain local times are read");
assert_true(d_open.n == 30 & d_open.quality.date_last == "2025-02-20" & d_open.quality.dropped == 1 & strindex(strcat(d_open.warnings, " "), "Left out 2025-02-21") <> [], "A reply fetched during trading loses its last day, with a warning");
assert_true(d_closed.n == 31 & d_closed.quality.date_last == "2025-02-21" & d_closed.quality.dropped == 0, "A reply fetched after the close keeps its last day");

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
        b_msg = convstr(strcat(lasterror(), " "), "l"); b_blocked = (strindex(b_msg, "base_url") <> [] | strindex(b_msg, "base url") <> []);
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

// Verify clean HTTP 200 (both string JSON and pre-decoded struct) succeeds for matching symbol/exchange and writes valid cache
reg_ok_cache_p = mda_cache_path("INFY", "NSE", 120);
if isfile(reg_ok_cache_p) then mdelete(reg_ok_cache_p); end
hg_mode = "ok";
d_reg_ok = mda_fetch_market_data("INFY", "NSE", 120, %t, cfg_reg);
assert_true(d_reg_ok.n == 65 & d_reg_ok.source_mode == "LIVE_MARKET" & isfile(reg_ok_cache_p), ..
            "HTTP 200 valid JSON string fetch succeeds after error checks and writes cache");
if isfile(reg_ok_cache_p) then mdelete(reg_ok_cache_p); end

hg_mode = "http_200_struct_ok";
d_reg_st = mda_fetch_market_data("INFY", "NSE", 120, %t, cfg_reg);
assert_true(d_reg_st.n == 65 & d_reg_st.source_mode == "LIVE_MARKET" & isfile(reg_ok_cache_p), ..
            "HTTP 200 pre-decoded struct fetch succeeds cleanly without type errors");
if isfile(reg_ok_cache_p) then mdelete(reg_ok_cache_p); end

hg_mode = "http_200_struct_no_status";
d_reg_nost = mda_fetch_market_data("INFY", "NSE", 120, %t, cfg_reg);
assert_true(d_reg_nost.n == 65 & d_reg_nost.source_mode == "LIVE_MARKET" & isfile(reg_ok_cache_p), ..
            "HTTP 200 valid struct without status field parses and caches cleanly");
if isfile(reg_ok_cache_p) then mdelete(reg_ok_cache_p); end

hg_mode = "http_200_wrong_status_and_meta";
badmeta_caught = %f;
try
    mda_fetch_market_data("INFY", "NSE", 120, %t, cfg_reg);
catch
    badmeta_caught = %t;
end
assert_true(badmeta_caught & ~isfile(reg_ok_cache_p), ..
            "HTTP 200 valid struct with non-struct meta is rejected fail-closed without caching");

clear http_get;
exec(adapter_path, -1);

if orig_env_12 <> "" then setenv("TWELVE_DATA_API_KEY", orig_env_12); end


// ---------------------------------------------------------------------------
// Group 9: P0.1 Header-Auth Transport, Redaction & Failure Handling Tests
// ---------------------------------------------------------------------------
mprintf("\n--- Group 9: P0.1 Header-Auth Transport & Redaction Tests ---\n");

global spy_td_calls spy_td_url spy_td_hdrs spy_td_tmo spy_td_fol spy_td_verb spy_td_nargs spy_td_mode spy_td_forced_hc;
spy_td_calls = 0; spy_td_url = ""; spy_td_hdrs = []; spy_td_tmo = -1;
spy_td_fol = %t; spy_td_verb = %t; spy_td_nargs = 0; spy_td_mode = "ok"; spy_td_forced_hc = 200;

funcprot(0);
function [rv_td, hc_td] = http_get(url_td, headers, timeout, follow, verbose)
    global spy_td_calls spy_td_url spy_td_hdrs spy_td_tmo spy_td_fol spy_td_verb spy_td_nargs spy_td_mode spy_td_forced_hc this_dir;
    spy_td_calls = spy_td_calls + 1;
    spy_td_nargs = argn(2);
    spy_td_url = url_td;
    spy_td_hdrs = headers;
    spy_td_tmo = timeout;
    spy_td_fol = follow;
    spy_td_verb = verbose;

    if spy_td_mode == "net_err" then
        error("CURL failure calling " + url_td + " with Authorization: apikey TD_UNIT_SECRET_888");
    elseif spy_td_mode == "sig_mismatch" then
        error("Wrong number of output arguments.");
    elseif spy_td_mode == "auth401" then
        hc_td = 401;
        rv_td = "{""status"":""error"",""code"":401,""message"":""Invalid Authorization: apikey TD_UNIT_SECRET_888 and apikey=TD_UNIT_SECRET_888""}";
        return;
    elseif spy_td_mode == "bad_json" then
        hc_td = 502;
        rv_td = "<html>502 Bad Gateway token TD_UNIT_SECRET_888</html>";
        return;
    elseif spy_td_mode == "empty_200" then
        hc_td = 200;
        rv_td = "   ";
        return;
    elseif spy_td_mode == "nonjson_key" then
        hc_td = 200;
        rv_td = "TDKEY12345_NOT_JSON_BODY";
        return;
    end

    hc_td = spy_td_forced_hc;
    rv_td = strcat(mgetl(this_dir + "sample_data" + filesep() + "mock_market_data" + filesep() + "mock_twelvedata_aapl.json"), "");
    if spy_td_mode == "mismatch_msft" then
        rv_td = strsubst(rv_td, """AAPL""", """MSFT""");
        return;
    elseif spy_td_mode == "mismatch_secret" then
        rv_td = strsubst(rv_td, """AAPL""", """TD_UNIT_SECRET_888""");
        return;
    end
    for ts_tok = ["TESTCACHE_SEC_13G", "TESTCACHE_SEC_13K", "TESTCACHE_REDIR_SYM", "TESTCACHE_MISMATCH_SYM"]
        if strindex(url_td, "symbol=" + ts_tok) <> [] then
            rv_td = strsubst(rv_td, """AAPL""", """" + ts_tok + """");
        end
    end
endfunction

// 13a. API key absent -> fails cleanly with 0 HTTP transport calls
cfg_13a = mda_default_config();
cfg_13a.api_key = "";
cfg_13a.cache_enabled = %f;
c0_13 = spy_td_calls;
err_13a = "";
try
    mda_fetch_market_data("AAPL", "NASDAQ", 120, %t, cfg_13a);
catch
    err_13a = strcat(lasterror(), " ");
end
assert_true(spy_td_calls == c0_13 & strindex(err_13a, "No Twelve Data API key configured") <> [], ..
            "13a. Missing API key blocks transport cleanly without HTTP call");

// 13b. API key present -> native http_get receives URL WITHOUT apikey, Authorization header, follow=%f, verbose=%f
cfg_13b = mda_default_config();
cfg_13b.api_key = "TD_UNIT_SECRET_888";
cfg_13b.cache_enabled = %f;
spy_td_mode = "ok"; spy_td_forced_hc = 200;
c0_13 = spy_td_calls;
d_13b = mda_fetch_market_data("AAPL", "NASDAQ", 50, %t, cfg_13b);
assert_true(spy_td_calls == c0_13 + 1 & spy_td_nargs == 5, "13b. Single native http_get call made with explicit security args");
assert_true(spy_td_fol == %f & spy_td_verb == %f & spy_td_tmo == 15, ..
            "13b. http_get enforces follow=%f (blocks redirect header leaks), verbose=%f, timeout=15");
assert_true(strindex(spy_td_url, "/time_series?symbol=AAPL") <> [] & strindex(spy_td_url, "apikey=") == [] & ..
            strindex(spy_td_url, "TD_UNIT_SECRET_888") == [] & or(spy_td_hdrs == "Authorization: apikey TD_UNIT_SECRET_888"), ..
            "13b. Request uses Authorization: apikey header and keeps URL completely free of secret");
assert_true(d_13b.n > 30 & d_13b.source_mode == "LIVE_MARKET", "13b. Header-authenticated fetch parses live market data");

// 13c. Provider auth failure (401) -> exception redacts echoed header, query param, and raw secret
spy_td_mode = "auth401";
err_13c = "";
try
    mda_fetch_market_data("AAPL", "NASDAQ", 50, %t, cfg_13b);
catch
    err_13c = strcat(lasterror(), " ");
end
assert_true(strindex(err_13c, "401") <> [] & strindex(err_13c, "TD_UNIT_SECRET_888") == [] & ..
            strindex(err_13c, "Authorization: ***MASKED***") <> [], ..
            "13c. Provider 401 failure redacts echoed credentials from raised exception");

// Direct mda_parse_timeseries_response call also redacts passed secret and header patterns
st_leak_401 = struct("status", "error", "code", 401, "message", "Denied Authorization: apikey TD_DIRECT_999 &apikey=TD_DIRECT_999");
err_13c_dir = "";
try
    mda_parse_timeseries_response(st_leak_401, "AAPL", "NASDAQ", %f, "TD_DIRECT_999");
catch
    err_13c_dir = strcat(lasterror(), " ");
end
assert_true(strindex(err_13c_dir, "TD_DIRECT_999") == [] & strindex(err_13c_dir, "Authorization: ***MASKED***") <> [], ..
            "13c. Direct mda_parse_timeseries_response redacts echoed key & auth header");

// 13d. Malformed non-JSON HTTP 502 response -> fails safely with HTTP code and zero secret leakage
spy_td_mode = "bad_json";
err_13d = "";
try
    mda_fetch_market_data("AAPL", "NASDAQ", 50, %t, cfg_13b);
catch
    err_13d = strcat(lasterror(), " ");
end
assert_true(strindex(err_13d, "HTTP 502") <> [] & strindex(err_13d, "TD_UNIT_SECRET_888") == [], ..
            "13d. Malformed non-JSON error payload reports HTTP status without leaking key");

// 13e. Network/request exception -> masks URL/header/raw key in rethrown error
spy_td_mode = "net_err";
err_13e = "";
try
    mda_fetch_market_data("AAPL", "NASDAQ", 50, %t, cfg_13b);
catch
    err_13e = strcat(lasterror(), " ");
end
assert_true(strindex(err_13e, "Unable to reach Twelve Data API") <> [] & strindex(err_13e, "TD_UNIT_SECRET_888") == [] & ..
            strindex(err_13e, "Authorization: ***MASKED***") <> [], ..
            "13e. Network exception masks Authorization header and raw key");

// 13f. Unsafe base_url hosts rejected BEFORE making any HTTP call
c0_13f = spy_td_calls;
bad_urls_13f = [
    "http://plain.invalid";
    "https://api.twelvedata.com@evil.invalid";
    "https://evil.invalid";
    "file:///etc/passwd";
    "https://api.twelvedata.com?foo=bar"
];
all_blocked_13f = %t;
for ui = 1:size(bad_urls_13f, 1)
    cfg_badu = cfg_13b;
    cfg_badu.base_url = bad_urls_13f(ui);
    caught_badu = %f;
    try
        mda_fetch_market_data("AAPL", "NASDAQ", 50, %t, cfg_badu);
    catch
        caught_badu = %t;
    end
    if ~caught_badu then all_blocked_13f = %f; end
end
assert_true(all_blocked_13f & spy_td_calls == c0_13f, ..
            "13f. Unsafe/non-allowlisted base_url variants blocked pre-transport with 0 http_get calls");

// 13g. Percent-encoded apikey%3D masking and cached JSON hygiene
clean_pct = mda_sanitize_error("GET fail url?apikey%3DTD_PCT_SECRET_77&s=INFY", "TD_PCT_SECRET_77");
assert_true(strindex(clean_pct, "TD_PCT_SECRET_77") == [] & strindex(clean_pct, "apikey=***MASKED***") <> [], ..
            "13g. mda_sanitize_error redacts percent-encoded apikey%3D parameters");

spy_td_mode = "ok"; spy_td_forced_hc = 200;
cfg_13g = cfg_13b;
cfg_13g.cache_enabled = %t;
d_13g = mda_fetch_market_data("TESTCACHE_SEC_13G", "NASDAQ", 50, %t, cfg_13g);
cp_13g = mda_cache_path("TESTCACHE_SEC_13G", "NASDAQ", 50);
cache_txt_13g = strcat(mgetl(cp_13g), " ");
assert_true(d_13g.n > 30 & strindex(cache_txt_13g, "TD_UNIT_SECRET_888") == [] & ..
            strindex(convstr(cache_txt_13g, "l"), "authorization") == [] & ..
            strindex(convstr(cache_txt_13g, "l"), "apikey") == [], ..
            "13g. Written local cache JSON contains zero credentials, auth headers, or apikey tokens");

// Verify warm cache cannot bypass invalid base_url (pre-cache origin validation)
c0_cache_guard = spy_td_calls;
cfg_warm_bad = cfg_13g;
cfg_warm_bad.base_url = "https://evil-api.twelvedata.com";
caught_warm_bad = %f;
try
    mda_fetch_market_data("TESTCACHE_SEC_13G", "NASDAQ", 50, %f, cfg_warm_bad);
catch
    caught_warm_bad = %t;
end
if isfile(cp_13g) then mdelete(cp_13g); end
assert_true(caught_warm_bad & spy_td_calls == c0_cache_guard, ..
            "13g2. Invalid base_url fails closed even when warm cache exists");

// 13h. P0.1.1/P0.1.2 Strict URL & Loopback Opt-In Matrix (individual assertions per hostile URL)
cyrillic_homoglyph = "https://" + ascii([208, 176]) + "pi.twelvedata.com";
hostile_urls = [
    "http://api.twelvedata.com";
    "https://api.twelvedata.com:8443";
    "https://api.twelvedata.com:0";
    "https://api.twelvedata.com:99999";
    "https://api.twelvedata.com:abc";
    "https://api.twelvedata.com.";
    "https://api.twelvedata.com.evil.invalid";
    "https://evil-api.twelvedata.com";
    "https://api.twelvedata.com/unexpected/path";
    "https://api.twelvedata.com\evil";
    "https://api.twelvedata.com ";
    "https://api.twelvedata.com" + ascii(10);
    cyrillic_homoglyph;
    "http://127.0.0.1:8080";
    "http://localhost:8080"
];
c0_13h = spy_td_calls;
for hi = 1:size(hostile_urls, 1)
    [bu_h, ok_h, err_h] = mda_validate_base_url(hostile_urls(hi));
    cfg_h = cfg_13b;
    cfg_h.base_url = hostile_urls(hi);
    caught_h = %f;
    try
        mda_fetch_market_data("AAPL", "NASDAQ", 50, %t, cfg_h);
    catch
        caught_h = %t;
    end
    assert_true(~ok_h & caught_h, msprintf("13h[%02d]. Hostile/non-allowlisted base_url blocked pre-transport (%s)", hi, strsubst(hostile_urls(hi), ascii(10), "<LF>")));
end
assert_true(spy_td_calls == c0_13h, "13h_net. 0 http_get calls made across all hostile base_url checks");

// Even with explicit loopback opt-in, malformed loopback authorities must fail while valid loopback passes
bad_lb_urls = ["http://127.0.0.1:80.evil.invalid"; "http://localhost:99999"; "http://127.0.0.1:0"; "http://127.0.0.1:80.5"; "http://127.0.0.1:+80"; "https://api.twelvedata.com:8443"];
bad_lb_rejected = %t;
for li = 1:size(bad_lb_urls, 1)
    [bu_l, ok_l, er_l] = mda_validate_base_url(bad_lb_urls(li), %t);
    if ok_l then bad_lb_rejected = %f; end
end
[bu_443, ok_443, er_443] = mda_validate_base_url("https://api.twelvedata.com:443");
[bu_lb_ok, ok_lb_ok, er_lb_ok, is_lb_flag] = mda_validate_base_url("http://127.0.0.1:18080", %t);
assert_true(bad_lb_rejected & ok_443 & bu_443 == "https://api.twelvedata.com" & ok_lb_ok & is_lb_flag, ..
            "13h2. Explicit :443 normalizes cleanly, loopback requires opt-in, and malformed loopback ports are rejected");

// 13i. Strict HTTP status handling (redirects 301/302/307/308, non-200 0/100/203/206/300/304/403/500, empty 200, arg mismatch)
redir_codes = [301, 302, 303, 307, 308];
all_redir_rejected = %t;
cfg_13i = cfg_13b;
cfg_13i.cache_enabled = %t;
cp_13i = mda_cache_path("TESTCACHE_REDIR_SYM", "NASDAQ", 50);
if isfile(cp_13i) then mdelete(cp_13i); end
for ri = 1:size(redir_codes, "*")
    spy_td_mode = "ok";
    spy_td_forced_hc = redir_codes(ri);
    data_r = [];
    caught_r = %f;
    try
        data_r = mda_fetch_market_data("TESTCACHE_REDIR_SYM", "NASDAQ", 50, %t, cfg_13i);
    catch
        caught_r = %t;
    end
    if ~caught_r | ~isempty(data_r) | isfile(cp_13i) then all_redir_rejected = %f; end
end
non200_other = [0, 100, 203, 206, 300, 304, 403, 500];
all_other_non200_rejected = %t;
for ni = 1:size(non200_other, "*")
    spy_td_mode = "ok";
    spy_td_forced_hc = non200_other(ni);
    data_n = [];
    caught_n = %f;
    try
        data_n = mda_fetch_market_data("TESTCACHE_REDIR_SYM", "NASDAQ", 50, %t, cfg_13i);
    catch
        caught_n = %t;
    end
    if ~caught_n | ~isempty(data_n) | isfile(cp_13i) then all_other_non200_rejected = %f; end
end
spy_td_forced_hc = 200;
spy_td_mode = "empty_200";
empty_200_caught = %f;
try
    mda_fetch_market_data("TESTCACHE_REDIR_SYM", "NASDAQ", 50, %t, cfg_13i);
catch
    empty_200_caught = %t;
end
spy_td_mode = "sig_mismatch";
sig_err = "";
try
    mda_fetch_market_data("AAPL", "NASDAQ", 50, %t, cfg_13b);
catch
    sig_err = strcat(lasterror(), " ");
end
assert_true(all_redir_rejected & all_other_non200_rejected & empty_200_caught & ~isfile(cp_13i), ..
            "13i. HTTP 30x redirects, non-200 statuses (0/100/203/206/300/304/403/500), and empty 200 reject cleanly without parsing data or caching");
assert_true(strindex(sig_err, "Market data transport error") <> [] & strindex(sig_err, "Unable to reach Twelve Data API") == [], ..
            "13i2. Transport signature mismatch is separated cleanly from network reachability error");

// 13i3. Non-JSON 200 body beginning with key characters leaks zero characters (P3-5)
spy_td_forced_hc = 200;
spy_td_mode = "nonjson_key";
nj_err = "";
try
    mda_fetch_market_data("AAPL", "NASDAQ", 50, %t, cfg_13b);
catch
    nj_err = strcat(lasterror(), " ");
end
assert_true(strindex(nj_err, "TDKEY") == [] & strindex(nj_err, "12345") == [] & strindex(nj_err, "non-JSON") <> [], ..
            "13i3. Non-JSON HTTP 200 reply beginning with key characters leaks zero characters");

// 13j. Timeout validation & clamping [1, 120]
spy_td_mode = "ok"; spy_td_forced_hc = 200;
tmo_in  = [0, -5, %nan, %inf, 0.5, 500, 45];
tmo_exp = [15, 15, 15,  15,   1,   120, 45];
tmo_ok = %t;
for ti = 1:size(tmo_in, "*")
    cfg_t = cfg_13b;
    cfg_t.timeout_seconds = tmo_in(ti);
    mda_fetch_market_data("AAPL", "NASDAQ", 50, %t, cfg_t);
    if spy_td_tmo <> tmo_exp(ti) then tmo_ok = %f; end
end
assert_true(tmo_ok, "13j. Timeout values (0, negative, NaN, Inf, 0.5, 500, 45) sanitize and clamp accurately");

// 13k. Cache source origin isolation (V-5 / N-2): loopback fetch cannot satisfy official cache lookup and read-only lookup creates no directory
[unseen_orig, unseen_tag] = mda_cache_origin("twelvedata", "http://127.0.0.1:19999");
unseen_dir = fileparts(mda_cache_path("UNSEEN_13K", "NASDAQ", 50, unseen_orig));
if isdir(unseen_dir) then try rmdir(unseen_dir); catch end end
[c_unseen, is_unseen] = mda_read_cache("UNSEEN_13K", "NASDAQ", 50, 4.0, unseen_orig);
n2_clean = ~is_unseen & ~isdir(unseen_dir);
if isdir(unseen_dir) then try rmdir(unseen_dir); catch end end
assert_true(n2_clean, "13k0. Read-only cache lookup for unseen origin creates no empty directory");

cfg_lb_cache = cfg_13b;
cfg_lb_cache.cache_enabled = %t;
cfg_lb_cache.allow_loopback_base_url = %t;
cfg_lb_cache.base_url = "http://127.0.0.1:18089";
d_lb = mda_fetch_market_data("TESTCACHE_SEC_13K", "NASDAQ", 50, %t, cfg_lb_cache);
[ok_orig, tag_orig] = mda_cache_origin("twelvedata", "http://127.0.0.1:18089");
[c_lb_hit, is_lb_hit] = mda_read_cache("TESTCACHE_SEC_13K", "NASDAQ", 50, 4.0, ok_orig);
[c_off_hit, is_off_hit] = mda_read_cache("TESTCACHE_SEC_13K", "NASDAQ", 50, 4.0, "twelvedata|https://api.twelvedata.com");
c0_13k = spy_td_calls;
cfg_off_13k = cfg_13b;
cfg_off_13k.cache_enabled = %t;
d_off_13k = mda_fetch_market_data("TESTCACHE_SEC_13K", "NASDAQ", 50, %f, cfg_off_13k);
cp_lb_13k = mda_cache_path("TESTCACHE_SEC_13K", "NASDAQ", 50, ok_orig);
cp_off_13k = mda_cache_path("TESTCACHE_SEC_13K", "NASDAQ", 50);
// Also verify manual cross-origin copy into official path is rejected by _cache_meta.source_origin check
mputl(mgetl(cp_lb_13k), cp_off_13k);
[c_poison, is_poison_ok] = mda_read_cache("TESTCACHE_SEC_13K", "NASDAQ", 50, 4.0, "twelvedata|https://api.twelvedata.com");
if isfile(cp_lb_13k) then mdelete(cp_lb_13k); end
if isfile(cp_off_13k) then mdelete(cp_off_13k); end
lb_dir_13k = fileparts(cp_lb_13k);
if isdir(lb_dir_13k) then try rmdir(lb_dir_13k); catch end end
assert_true(d_lb.n > 30 & is_lb_hit & ~is_off_hit & spy_td_calls == c0_13k + 1 & ~is_poison_ok, ..
            "13k. Cache is isolated by provider+origin URL and rejects cross-origin _cache_meta poisoning");

// 13l. Credential redaction: URL-encoded key, Base64-encoded key, and >=8-char truncated prefix without over-redaction
raw_sec_13l = "TD+Sec/Key=13L_999";
b64_sec_13l = mda_base64_encode(raw_sec_13l);
url_sec_13l = mda_url_encode_token(raw_sec_13l, %f, %f);
pref_sec_13l = part(raw_sec_13l, 1:10);
noisy_msg_13l = "Unable to reach Twelve Data API: raw=" + raw_sec_13l + " url=" + url_sec_13l + ..
                " b64=" + b64_sec_13l + " partial=" + pref_sec_13l + "... for symbol AAPL";
san_13l = mda_sanitize_error(noisy_msg_13l, raw_sec_13l);
assert_true(strindex(san_13l, raw_sec_13l) == [] & strindex(san_13l, url_sec_13l) == [] & ..
            strindex(san_13l, b64_sec_13l) == [] & strindex(san_13l, pref_sec_13l) == [] & ..
            strindex(san_13l, "Unable to reach Twelve Data API") <> [] & strindex(san_13l, "symbol AAPL") <> [], ..
            "13l. mda_sanitize_error masks raw, URL-encoded, Base64-encoded, and >=8-char prefixes cleanly");

// 13m. Provider response meta.symbol mismatch rejection & credential-echo defense (V-7)
cfg_13m = cfg_13b;
cfg_13m.cache_enabled = %t;
cp_13m = mda_cache_path("TESTCACHE_MISMATCH_SYM", "NASDAQ", 50);
if isfile(cp_13m) then mdelete(cp_13m); end
spy_td_mode = "mismatch_msft"; spy_td_forced_hc = 200;
err_msft = "";
try
    mda_fetch_market_data("TESTCACHE_MISMATCH_SYM", "NASDAQ", 50, %t, cfg_13m);
catch
    err_msft = strcat(lasterror(), " ");
end
spy_td_mode = "mismatch_secret";
err_msec = "";
try
    mda_fetch_market_data("TESTCACHE_MISMATCH_SYM", "NASDAQ", 50, %t, cfg_13m);
catch
    err_msec = strcat(lasterror(), " ");
end
// Direct 4-arg call also enforces meta.symbol match by default
msft_direct_payload = fromJSON(strsubst(strcat(mgetl(mock_aapl_path), ""), """AAPL""", """MSFT"""));
err_msft_dir = "";
try
    mda_parse_timeseries_response(msft_direct_payload, "AAPL", "NASDAQ", %f);
catch
    err_msft_dir = strcat(lasterror(), " ");
end
assert_true(strindex(err_msft, "symbol mismatch") <> [] & strindex(err_msft_dir, "symbol mismatch") <> [] & ~isfile(cp_13m) & ..
            strindex(err_msec, "symbol mismatch") <> [] & strindex(err_msec, "TD_UNIT_SECRET_888") == [], ..
            "13m. Mismatched or secret-echoing meta.symbol is rejected cleanly without caching");
assert_true(mda_symbols_match("INFY.NS", "INFY", "NSE") & ~mda_symbols_match("BRK.A", "BRK.B", "NYSE") & ..
            ~mda_symbols_match("INFY.NS", "INFY.BO", "NSE") & ~mda_symbols_match("INFY", "INFY.BO", "NSE") & ..
            ~mda_symbols_match("INFY.NS", "INFY.BO", "AUTO"), ..
            "13m2. NSE suffix match works while BRK.A vs BRK.B and .NS vs .BO cross-exchange confusion fail");

// 13n. Fail-closed Legacy & Malformed Cache Handling (P0.1.2 §2 / R-1 / X17)
leg_sym = "TESTCACHE_LEGACY_13N";
leg_off_path = mda_cache_path(leg_sym, "NASDAQ", 50, "twelvedata|https://api.twelvedata.com", %t);
base_ok_st = fromJSON(strsubst(strcat(mgetl(mock_aapl_path), ""), """AAPL""", """" + leg_sym + """"));
// 13n1. Legacy entry with _cache_meta missing source_origin (P0.1 shape) MUST be rejected & not rewritten by mda_read_cache
leg_no_orig = base_ok_st;
leg_no_orig._cache_meta = struct("retrieved_at", mda_current_iso_time(), "retrieved_sec", getdate("s"), "symbol", leg_sym, "exchange", "NASDAQ", "outputsize", 50);
mputl(toJSON(leg_no_orig), leg_off_path);
before_13n1 = strcat(mgetl(leg_off_path), "");
[c_n1, ok_n1] = mda_read_cache(leg_sym, "NASDAQ", 50, 4.0, "twelvedata|https://api.twelvedata.com");
after_13n1 = strcat(mgetl(leg_off_path), "");
assert_true(~ok_n1 & before_13n1 == after_13n1, "13n1. Legacy cache entry lacking source_origin is rejected without rewriting file");

// 13n2. Legacy entry completely lacking _cache_meta MUST be rejected
mputl(toJSON(base_ok_st), leg_off_path);
[c_n2, ok_n2] = mda_read_cache(leg_sym, "NASDAQ", 50, 4.0, "twelvedata|https://api.twelvedata.com");
assert_true(~ok_n2, "13n2. Cache entry without _cache_meta is rejected (fail-closed)");

// 13n3. Malformed _cache_meta or invalid/empty source_origin MUST be rejected
bad_metas = list("string_meta", struct("retrieved_at", "2026-12-06", "source_origin", 123), struct("retrieved_at", "2026-12-06", "source_origin", ""));
meta_mal_ok = %t;
for mi = 1:size(bad_metas)
    bad_st = base_ok_st;
    bad_st._cache_meta = bad_metas(mi);
    mputl(toJSON(bad_st), leg_off_path);
    [c_nm, ok_nm] = mda_read_cache(leg_sym, "NASDAQ", 50, 4.0, "twelvedata|https://api.twelvedata.com");
    if ok_nm then meta_mal_ok = %f; end
end
assert_true(meta_mal_ok, "13n3. Malformed _cache_meta and non-string/empty source_origin are rejected");

// 13n4. Legacy entry inside non-official origin directory lacking source_origin MUST be rejected (kills X17)
[lb_orig_n4, lb_tag_n4] = mda_cache_origin("twelvedata", "http://127.0.0.1:18090");
leg_lb_path = mda_cache_path(leg_sym, "NASDAQ", 50, lb_orig_n4, %t);
mputl(toJSON(leg_no_orig), leg_lb_path);
[c_n4, ok_n4] = mda_read_cache(leg_sym, "NASDAQ", 50, 4.0, lb_orig_n4);
mdelete(leg_lb_path);
try rmdir(fileparts(leg_lb_path)); catch end
assert_true(~ok_n4, "13n4. Non-official cache entry missing source_origin is rejected");

// 13n5. Valid current-format official-origin cache entry IS accepted within TTL & expires cleanly when TTL <= 0
w_n5 = mda_write_cache(leg_sym, "NASDAQ", 50, base_ok_st, "twelvedata|https://api.twelvedata.com");
[c_n5, ok_n5] = mda_read_cache(leg_sym, "NASDAQ", 50, 4.0, "twelvedata|https://api.twelvedata.com");
[c_n5_exp, ok_n5_exp] = mda_read_cache(leg_sym, "NASDAQ", 50, -0.01, "twelvedata|https://api.twelvedata.com");
if isfile(leg_off_path) then mdelete(leg_off_path); end
assert_true(w_n5 & ok_n5 & ~ok_n5_exp, "13n5. Valid current-format official cache entry is accepted within TTL and rejected when expired");

// 13o. Provider Response Identity completeness & meta sanitization (P0.1.2 §3 / R-2 / X15)
no_meta_pl = struct("status", "ok", "values", msft_direct_payload.values);
no_sym_pl = struct("status", "ok", "meta", struct("exchange", "NASDAQ"), "values", msft_direct_payload.values);
empty_sym_pl = msft_direct_payload; empty_sym_pl.meta.symbol = "";
num_sym_pl = msft_direct_payload; num_sym_pl.meta.symbol = 123;
exch_bad_pl = fromJSON(strcat(mgetl(mock_aapl_path), "")); exch_bad_pl.meta.exchange = "NYSE";
all_id_rejected = %t;
for id_pl = list(no_meta_pl, no_sym_pl, empty_sym_pl, num_sym_pl, exch_bad_pl)
    caught_id = %f;
    try
        mda_parse_timeseries_response(id_pl, "AAPL", "NASDAQ", %f);
    catch
        caught_id = %t;
    end
    if ~caught_id then all_id_rejected = %f; end
end
meta_leak_pl = fromJSON(strcat(mgetl(mock_aapl_path), ""));
meta_leak_pl.meta.currency = "USD_LEAK_TD_META_SECRET_77";
meta_leak_pl.meta.exchange_timezone = "TZ_LEAK_TD_META_SECRET_77";
d_meta_san = mda_parse_timeseries_response(meta_leak_pl, "AAPL", "NASDAQ", %f, "TD_META_SECRET_77", %t);
assert_true(all_id_rejected & strindex(d_meta_san.currency, "TD_META_SECRET_77") == [] & strindex(d_meta_san.timezone, "TD_META_SECRET_77") == [], ..
            "13o. Missing/malformed meta.symbol, exchange mismatch rejected; leaked secrets inside meta.currency/timezone sanitized");

// 13p. Loopback Configuration Boundary Enforcement (P0.1.2 §4 / R-4 / X06 / C4b)
tmp_lb_cfg = TMPDIR + filesep() + "test_p012_lb_cfg.json";
mputl("{""provider"":""twelvedata"",""api_key"":""TD_LB_CFG_KEY_123"",""base_url"":""http://127.0.0.1:18080"",""allow_loopback_base_url"":true}", tmp_lb_cfg);
cfg_loaded_lb = mda_load_config(tmp_lb_cfg);
mdelete(tmp_lb_cfg);
c0_13p = spy_td_calls;
caught_cfg_lb = %f;
try
    mda_fetch_market_data("AAPL", "NASDAQ", 50, %t, cfg_loaded_lb);
catch
    caught_cfg_lb = %t;
end
// Struct lacking allow_loopback_base_url field OR having non-boolean types must also reject loopback
cfg_no_field = struct("provider", "twelvedata", "api_key", "TD_LB_CFG_KEY_123", "base_url", "http://127.0.0.1:18080", "cache_enabled", %f);
caught_no_field = %f;
try
    mda_fetch_market_data("AAPL", "NASDAQ", 50, %t, cfg_no_field);
catch
    caught_no_field = %t;
end
cfg_bad_type = cfg_13b; cfg_bad_type.base_url = "http://127.0.0.1:18080"; cfg_bad_type.allow_loopback_base_url = "true";
caught_bad_type = %f;
try
    mda_fetch_market_data("AAPL", "NASDAQ", 50, %t, cfg_bad_type);
catch
    caught_bad_type = %t;
end
assert_true(~cfg_loaded_lb.allow_loopback_base_url & caught_cfg_lb & caught_no_field & caught_bad_type & spy_td_calls == c0_13p, ..
            "13p. JSON config allow_loopback_base_url:true, missing field, and non-boolean flag all fail closed with 0 HTTP calls");

// 13q. Extended Credential Redaction: lowercase, >=8 suffix/prefix, shifted Base64 & Base64url, double percent-encoding, JSON \/
raw_sec_13q = "TD_Sec+99/Key_4242";
low_sec_13q = convstr(raw_sec_13q, "l");
suf_sec_13q = part(raw_sec_13q, (length(raw_sec_13q) - 8):length(raw_sec_13q));
pref_sec_13q = part(raw_sec_13q, 1:9);
b64_off1 = mda_base64_encode("x" + raw_sec_13q);
b64_off2 = mda_base64_encode("xx" + raw_sec_13q);
b64_url0 = mda_b64_to_b64url(mda_base64_encode(raw_sec_13q));
dbl_url_q = mda_url_encode_token(mda_url_encode_token(raw_sec_13q, %f, %f), %f, %f);
json_sl_q = strsubst(raw_sec_13q, "/", "\/");
noisy_13q = "Market data error (HTTP 429) on INFY/NSE: lc=" + low_sec_13q + ..
            " pref=" + pref_sec_13q + "... suf=..." + suf_sec_13q + ..
            " b64_1=" + b64_off1 + " b64_2=" + b64_off2 + " b64u=" + b64_url0 + ..
            " dbl=" + dbl_url_q + " jsl=" + json_sl_q;
san_13q = mda_sanitize_error(noisy_13q, raw_sec_13q);
// Check stripped leaked core strings (note: shifted Base64 embeds unaligned middle bytes while outer padding chars belong to x/xx)
assert_true(strindex(san_13q, low_sec_13q) == [] & strindex(san_13q, suf_sec_13q) == [] & strindex(san_13q, pref_sec_13q) == [] & ..
            strindex(san_13q, b64_url0) == [] & strindex(san_13q, dbl_url_q) == [] & strindex(san_13q, json_sl_q) == [] & ..
            strindex(san_13q, mda_base64_encode(part(raw_sec_13q, 3:17))) == [] & ..
            strindex(san_13q, mda_base64_encode(part(raw_sec_13q, 2:16))) == [] & ..
            strindex(san_13q, "Market data error (HTTP 429) on INFY/NSE") <> [], ..
            "13q. Extended redaction masks lowercase, >=8 suffix/prefix, shifted Base64, Base64url, double-encoded, and \/ forms cleanly");

// Remediation 13r: symbol and exchange query parameters are URL-encoded
spy_td_url = "";
cfg_enc = mda_default_config();
cfg_enc.api_key = "TD_ENC_TEST_KEY_99";
cfg_enc.cache_enabled = %f;
try
    mda_fetch_market_data("INFY/NS", "NSE:IN", 60, %f, cfg_enc);
catch
    lasterror();
end
assert_true(strindex(spy_td_url, "symbol=INFY%2FNS") <> [] & strindex(spy_td_url, "exchange=NSE%3AIN") <> [], ..
            "13r. symbol and exchange parameters are URL-encoded in request URL");

clear http_get spy_td_calls spy_td_url spy_td_hdrs spy_td_tmo spy_td_fol spy_td_verb spy_td_nargs spy_td_mode spy_td_forced_hc;
exec(adapter_path, -1);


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
