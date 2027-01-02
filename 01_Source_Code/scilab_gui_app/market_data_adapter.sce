// ============================================================================
// market_data_adapter.sce -- StockVision Market Data Adapter (Twelve Data)
//
// Pure Scilab functions for retrieving, parsing, validating, normalizing,
// and caching real financial market data (US equities, Indian NSE/BSE stocks).
//
// Provider: Twelve Data (https://twelvedata.com)
// Supported markets: US (NASDAQ, NYSE), India (NSE, BSE), and other global exchanges.
// Primary endpoint: /time_series (daily OHLCV interval).
//
// Headless & pure: No GUI dependencies. Can be tested standalone or invoked
// from gui_app.sce callbacks.
//
// Load with: exec("market_data_adapter.sce", -1);
// ============================================================================
global MDA_SCRIPT_DIR;
try
    _mda_loaded_dir = get_absolute_file_path("market_data_adapter.sce");
    if typeof(_mda_loaded_dir) == "string" & size(_mda_loaded_dir, "*") == 1 & _mda_loaded_dir <> "" & isdir(_mda_loaded_dir) then
        MDA_SCRIPT_DIR = _mda_loaded_dir;
    end
catch
    if ~exists("MDA_SCRIPT_DIR") | typeof(MDA_SCRIPT_DIR) <> "string" then MDA_SCRIPT_DIR = ""; end
end
clear _mda_loaded_dir;

// Ensure shared_utils.sce is available when market_data_adapter.sce is loaded standalone
if ~exists("sv_validate_base_url") then
    try
        if typeof(MDA_SCRIPT_DIR) == "string" & MDA_SCRIPT_DIR <> "" & isfile(MDA_SCRIPT_DIR + "shared_utils.sce") then
            exec(MDA_SCRIPT_DIR + "shared_utils.sce", -1);
        elseif isfile(pwd() + filesep() + "shared_utils.sce") then
            exec(pwd() + filesep() + "shared_utils.sce", -1);
        end
    catch
        disp("shared_utils.sce could not be loaded: " + strcat(lasterror(), " "));
    end
end

// Ensure parse_iso_date helper from model_engine.sce is available if loaded standalone
if ~exists("parse_iso_date") then
    try
        if typeof(MDA_SCRIPT_DIR) == "string" & MDA_SCRIPT_DIR <> "" & isfile(MDA_SCRIPT_DIR + "model_engine.sce") then
            exec(MDA_SCRIPT_DIR + "model_engine.sce", -1);
        elseif isfile(pwd() + filesep() + "model_engine.sce") then
            exec(pwd() + filesep() + "model_engine.sce", -1);
        end
    catch
        // Handled dynamically if needed
    end
end


// ---------------------------------------------------------------------------
// 1. Path and Directory Helpers
// ---------------------------------------------------------------------------

function d_out = mda_norm_dir(d_in)
    // Returns normalized existing directory ending in filesep(), or "" if invalid.
    d_out = "";
    if typeof(d_in) <> "string" | size(d_in, "*") <> 1 then return; end
    s = stripblanks(d_in);
    if s == "" then return; end
    if ~isdir(s) then return; end
    try
        s = fullpath(s);
    catch
        s = stripblanks(d_in);  // keep the folder as it was written
    end
    if part(s, length(s)) <> "/" & part(s, length(s)) <> "\" then
        s = s + filesep();
    end
    if isdir(s) then d_out = s; end
endfunction


function p = mda_adapter_dir()
    // Returns the directory containing this script safely regardless of CWD or cleared globals.
    global MDA_SCRIPT_DIR APP_DIR;
    p = mda_norm_dir(MDA_SCRIPT_DIR);
    if p <> "" then return; end

    p = mda_norm_dir(APP_DIR);
    if p <> "" & isfile(p + "market_data_adapter.sce") then
        MDA_SCRIPT_DIR = p;
        return;
    end

    try
        p = mda_norm_dir(get_absolute_file_path("market_data_adapter.sce"));
        if p <> "" then
            MDA_SCRIPT_DIR = p;
            return;
        end
    catch
        p = "";  // not being loaded right now: try the current folder below
    end

    cwd_dir = mda_norm_dir(pwd());
    cands = [cwd_dir;
             cwd_dir + "01_Source_Code" + filesep() + "scilab_gui_app" + filesep();
             cwd_dir + ".." + filesep() + "scilab_gui_app" + filesep()];
    for i = 1:size(cands, 1)
        cand_norm = mda_norm_dir(cands(i));
        if cand_norm <> "" & isfile(cand_norm + "market_data_adapter.sce") then
            p = cand_norm;
            MDA_SCRIPT_DIR = p;
            return;
        end
    end
    p = cwd_dir;
endfunction


function p = mda_project_root()
    // Locates the normalized project root (contains config/ or 01_Source_Code/).
    adir = mda_adapter_dir();
    cwd_dir = mda_norm_dir(pwd());
    cands = [adir + ".." + filesep() + ".." + filesep();
             adir + ".." + filesep();
             adir;
             cwd_dir;
             cwd_dir + ".." + filesep();
             cwd_dir + ".." + filesep() + ".." + filesep()];
    for i = 1:size(cands, 1)
        cand = mda_norm_dir(cands(i));
        if cand <> "" & (isdir(cand + "config") | isdir(cand + "01_Source_Code")) then
            p = cand;
            return;
        end
    end
    p = adir;
endfunction


_mda_dir = MDA_SCRIPT_DIR;
if _mda_dir == "" then _mda_dir = pwd() + filesep(); end
exec(_mda_dir + "market_data_settings.sce", -1);
exec(_mda_dir + "market_data_parser.sce", -1);
clear _mda_dir;
// ---------------------------------------------------------------------------
// 6. Primary Fetch API
// ---------------------------------------------------------------------------

function [base_u, ok_url, url_err, is_loopback] = mda_validate_base_url(raw_url, allow_loopback)
    // Delegates to shared sv_validate_base_url() in shared_utils.sce.
    allow_lb = %f;
    if argn(2) >= 2 then allow_lb = allow_loopback; end
    [base_u, ok_url, url_err, is_loopback] = sv_validate_base_url( ..
        raw_url, "api.twelvedata.com", [""], allow_lb, %t, ..
        "market data base_url", "Twelve Data API base_url");
endfunction


function tmo = mda_sanitize_timeout(cfg)
    // Returns valid HTTP timeout in seconds clamped to [1, 120] (default 15).
    tmo = 15;
    if typeof(cfg) == "st" & isfield(cfg, "timeout_seconds") then
        tv = cfg.timeout_seconds;
        if typeof(tv) == "constant" & size(tv, "*") == 1 then
            if ~isnan(tv) & ~isinf(tv) & isreal(tv) & tv > 0 then
                tmo = min(120, max(1, tv));
            end
        end
    end
endfunction


function [resp_val, http_code] = mda_http_get_json(endpoint_url, headers_vec, timeout_sec)
    // Executes in-process HTTPS/HTTP GET via Scilab's native libcurl gateway.
    // Never invokes external shell binaries, sends API keys strictly via HTTP headers
    // (never in URL query parameters), disables redirects (follow=%f) so headers cannot
    // leak cross-origin, and keeps verbose=%f.
    if exists("http_get") == 0 then
        error("Native Scilab http_get transport is unavailable in this runtime.");
    end
    [resp_val, http_code] = http_get(endpoint_url, headers=headers_vec, timeout=timeout_sec, follow=%f, verbose=%f);
endfunction


function http_code = mda_normalize_http_code(http_code_num)
    // Normalizes numeric or scalar string HTTP status code to integer; %nan if invalid.
    http_code = %nan;
    if typeof(http_code_num) == "constant" & size(http_code_num, "*") == 1 then
        if ~isnan(http_code_num) & ~isinf(http_code_num) then
            http_code = round(http_code_num);
        end
    elseif typeof(http_code_num) == "string" & size(http_code_num, "*") == 1 then
        v = mda_to_double(http_code_num);
        if ~isnan(v) then http_code = round(v); end
    end
endfunction


function msg = mda_extract_struct_error_msg(st_obj)
    // Safely extracts a scalar error message string from a decoded error struct.
    msg = "";
    if typeof(st_obj) <> "st" then return; end
    if isfield(st_obj, "message") && typeof(st_obj.message) == "string" && size(st_obj.message, "*") == 1 then
        msg = stripblanks(st_obj.message);
    elseif isfield(st_obj, "error") && typeof(st_obj.error) == "st" && isfield(st_obj.error, "message") && typeof(st_obj.error.message) == "string" && size(st_obj.error.message, "*") == 1 then
        msg = stripblanks(st_obj.error.message);
    elseif isfield(st_obj, "error") && typeof(st_obj.error) == "string" && size(st_obj.error, "*") == 1 then
        msg = stripblanks(st_obj.error);
    end
endfunction


function detail = mda_extract_http_error_detail(raw_res, api_key)
    // Extracts a concise, credential-sanitized summary from non-200 HTTP responses.
    detail = "";
    if typeof(raw_res) == "st" then
        detail = mda_extract_struct_error_msg(raw_res);
    elseif typeof(raw_res) == "string" then
        txt = stripblanks(strsubst(strsubst(strcat(raw_res, " "), ascii(13), " "), ascii(10), " "));
        if txt == "" then
            detail = "Empty response body.";
        elseif part(txt, 1) == "{" then
            try
                parsed_err = fromJSON(txt);
                detail = mda_extract_struct_error_msg(parsed_err);
            catch
                detail = "";  // not JSON after all: the text itself is shown
            end
            if detail == "" then detail = txt; end
        elseif part(txt, 1) == "<" | strindex(convstr(txt, "l"), "<html") <> [] then
            detail = "Upstream returned an HTML error response.";
        else
            detail = txt;
        end
    elseif typeof(raw_res) == "constant" && isempty(raw_res) then
        detail = "Empty response body.";
    end
    detail = stripblanks(strsubst(strsubst(detail, ascii(13), " "), ascii(10), " "));
    if detail == "" then detail = "Provider returned no error details."; end
    detail = mda_sanitize_error(detail, api_key);
    if length(detail) > 200 then detail = part(detail, 1:197) + "..."; end
endfunction


function mda_raise_provider_http_error(code_num, detail_msg, requested_symbol, requested_exchange, api_key)
    // Raises a standardized, sanitized HTTP/provider exception without leaking credentials.
    safe_detail = mda_sanitize_error(detail_msg, api_key);
    safe_sym = mda_sanitize_error(requested_symbol, api_key);
    safe_exch = mda_sanitize_error(requested_exchange, api_key);
    if isnan(code_num) then
        code_str = "unknown";
    else
        code_str = string(code_num);
    end

    if ~isnan(code_num) & code_num == 429 then
        out_msg = "Market data rate limit (HTTP 429): " + safe_detail + ..
                  " Twelve Data free tier allows 8 API credits/min. Please wait 60s or select an offline synthetic dataset.";
    elseif ~isnan(code_num) & (code_num == 404 | code_num == 400) then
        out_msg = "Market data symbol error (HTTP " + code_str + "): " + safe_detail + ..
                  " Check ticker symbol [" + safe_sym + "] and exchange [" + safe_exch + "].";
    elseif ~isnan(code_num) & (code_num == 401 | code_num == 403) then
        out_msg = "Market data authentication error (HTTP " + code_str + "): " + safe_detail + ..
                  " Please configure your free API key in config/market_data_config.json or environment variable TWELVE_DATA_API_KEY.";
    elseif ~isnan(code_num) & code_num >= 500 & code_num < 600 then
        out_msg = "Market data server error (HTTP " + code_str + "): " + safe_detail + ..
                  " Upstream provider is temporarily unavailable.";
    else
        out_msg = "Market data error (HTTP " + code_str + "): " + safe_detail;
    end
    out_msg = mda_sanitize_error(out_msg, api_key);
    error(out_msg);
endfunction


function data = mda_fetch_market_data(symbol, exchange, outputsize, force_refresh, config_override)
    // Primary entry point for acquiring real market data.
    // Handles config loading, origin validation, local caching, HTTP network fetch, and normalization.
    //
    // Never silently falls back to synthetic data. Errors are raised explicitly.

    symbol = convstr(stripblanks(symbol), "u");
    exchange = convstr(stripblanks(exchange), "u");
    if symbol == "" then
        error("Market data error: symbol cannot be empty.");
    end
    for bad_ch = ["&", "?", "=", "#", " ", ascii(9), ".."]
        if strindex(symbol, bad_ch) <> [] | strindex(exchange, bad_ch) <> [] then
            error("Market data error: invalid characters in ticker symbol or exchange.");
        end
    end

    if argn(2) < 3 then outputsize = 120; end
    if argn(2) < 4 then force_refresh = %f; end
    if argn(2) >= 5 & typeof(config_override) == "st" then
        cfg = config_override;
    else
        cfg = mda_load_config();
    end

    // Verify provider, configuration, and origin URL BEFORE cache lookup or transport
    prov_clean = "twelvedata";
    if isfield(cfg, "provider") && typeof(cfg.provider) == "string" && size(cfg.provider, "*") == 1 then
        if stripblanks(cfg.provider) <> "" then
            prov_clean = convstr(stripblanks(cfg.provider), "l");
        end
        if prov_clean <> "twelvedata" then
            error("Market data configuration error: Unsupported provider [" + stripblanks(cfg.provider) + "] (expected twelvedata).");
        end
    elseif isfield(cfg, "provider") then
        error("Market data configuration error: Invalid provider field (expected twelvedata).");
    end

    raw_base_url = "https://api.twelvedata.com";
    if isfield(cfg, "base_url") then raw_base_url = cfg.base_url; end
    allow_lb = %f;
    if isfield(cfg, "allow_loopback_base_url") & typeof(cfg.allow_loopback_base_url) == "boolean" & size(cfg.allow_loopback_base_url, "*") == 1 then
        allow_lb = cfg.allow_loopback_base_url;
    end
    [base_u, ok_url, url_err, is_lb_url] = mda_validate_base_url(raw_base_url, allow_lb);
    if ~ok_url then
        error("Market data configuration error: " + url_err);
    end
    [origin_key, origin_tag, is_official_origin] = mda_cache_origin(prov_clean, base_u);

    // Check origin-bound local cache (if not forcing refresh)
    cache_enabled = %t;
    if isfield(cfg, "cache_enabled") & typeof(cfg.cache_enabled) == "boolean" & size(cfg.cache_enabled, "*") == 1 then
        cache_enabled = cfg.cache_enabled;
    end
    cache_ttl = 4.0;
    if isfield(cfg, "cache_ttl_hours") & typeof(cfg.cache_ttl_hours) == "constant" & size(cfg.cache_ttl_hours, "*") == 1 then
        cache_ttl = cfg.cache_ttl_hours;
    end
    if ~force_refresh & cache_enabled then
        [cached_res, is_valid] = mda_read_cache(symbol, exchange, outputsize, cache_ttl, origin_key);
        if is_valid then
            try
                data = mda_parse_timeseries_response(cached_res, symbol, exchange, %t, "", %t);
                return;
            catch
                // If cached payload was corrupted or failed verification, proceed to live fetch
            end
        end
    end

    if isfield(cfg, "config_error") && cfg.config_error <> "" && (~isfield(cfg, "api_key") || cfg.api_key == "") then
        error("Market data configuration error: " + cfg.config_error);
    end

    // Live fetch requires a valid API key
    raw_api_key = "";
    if isfield(cfg, "api_key") then raw_api_key = cfg.api_key; end
    [fk_clean, fk_state, fk_err] = mda_validate_key_value(raw_api_key);
    if fk_state == "invalid" then
        error("Market data configuration error: " + fk_err);
    elseif fk_state <> "valid" then
        error("Market data configuration required: No Twelve Data API key configured." + ..
              ascii(10) + "To enable live data:" + ..
              ascii(10) + "1. Obtain a free API key at https://twelvedata.com (free 8 credits/min)." + ..
              ascii(10) + "2. Save it in config/market_data_config.json or set TWELVE_DATA_API_KEY." + ..
              ascii(10) + "You can also switch to bundled synthetic datasets (Tech Growth, Blue Chip, Volatile).");
    end
    cfg.api_key = fk_clean;

    // Build request URL (never embed API keys in URL query parameters)
    url = base_u + "/time_series?symbol=" + mda_url_encode_token(symbol, %f, %f) + "&interval=1day&outputsize=" + string(outputsize);
    if exchange <> "" & exchange <> "AUTO" then
        url = url + "&exchange=" + mda_url_encode_token(exchange, %f, %f);
    end
    headers_vec = ["Authorization: apikey " + cfg.api_key];
    timeout_sec = mda_sanitize_timeout(cfg);

    // Perform HTTP request with Authorization header authentication
    raw_res = [];
    http_code_num = -1;
    try
        [raw_res, http_code_num] = mda_http_get_json(url, headers_vec, timeout_sec);
    catch
        net_err = mda_sanitize_error(lasterror(), cfg.api_key);
        net_err_l = convstr(net_err, "l");
        if strindex(net_err_l, "wrong number of input") <> [] | ..
           strindex(net_err_l, "wrong number of output") <> [] | ..
           strindex(net_err_l, "undefined variable: http_get") <> [] then
            error("Market data transport error (internal HTTP call mismatch): " + net_err);
        end
        error("Market data network error: Unable to reach Twelve Data API (" + net_err + ")." + ..
              ascii(10) + "Please check your internet connection or use bundled offline synthetic datasets.");
    end

    // Reject missing/invalid HTTP status codes and all HTTP redirects explicitly before parsing body
    http_code = mda_normalize_http_code(http_code_num);
    if isnan(http_code) then
        error("Market data HTTP error: Invalid or missing HTTP status code returned by transport.");
    end
    if or(http_code == [301, 302, 303, 307, 308]) then
        error("Market data HTTP error (HTTP " + string(http_code) + "): HTTP redirects are disabled and redirect responses are rejected.");
    end
    if http_code <> 200 then
        detail = mda_extract_http_error_detail(raw_res, cfg.api_key);
        mda_raise_provider_http_error(http_code, detail, symbol, exchange, cfg.api_key);
    end

    // Reject empty HTTP 200 bodies explicitly before JSON parsing (type-safe for struct returns)
    is_empty_body = %f;
    if typeof(raw_res) == "constant" then
        is_empty_body = isempty(raw_res);
    elseif typeof(raw_res) == "string" then
        is_empty_body = (stripblanks(strsubst(strsubst(strcat(raw_res, ""), ascii(13), " "), ascii(10), " ")) == "");
    end
    if is_empty_body then
        error("Market data HTTP error (HTTP 200): Empty response body received from provider.");
    end

    // Parse JSON payload when transport returned a string
    if typeof(raw_res) == "string" then
        if size(raw_res, "*") <> 1 then
            raw_res = strcat(raw_res, "");
        end
        try
            raw_res = fromJSON(raw_res);
        catch
            // Do not echo raw parser snippets — non-JSON replies can start with credential fragments.
            error("Market data JSON error: Failed to parse provider response payload (malformed or non-JSON body).");
        end
    end

    // Parse, validate (including strict meta.symbol/meta.exchange identity), and sanitize errors
    try
        data = mda_parse_timeseries_response(raw_res, symbol, exchange, %f, cfg.api_key, %t);
    catch
        resp_err = mda_sanitize_error(lasterror(), cfg.api_key);
        error(resp_err);
    end

    // Save to origin-bound cache ONLY on verified success
    if cache_enabled then
        mda_write_cache(symbol, exchange, outputsize, raw_res, origin_key);
    end
endfunction


// ---------------------------------------------------------------------------
// 7. Mock Loading Helper (for automated tests and offline verification)
// ---------------------------------------------------------------------------

function data = mda_load_mock(json_path, symbol, exchange)
    if ~isfile(json_path) then
        error("Mock file not found: [" + json_path + "].");
    end
    lines = mgetl(json_path);
    raw = strcat(lines, "");
    parsed = fromJSON(raw);
    data = mda_parse_timeseries_response(parsed, symbol, exchange, %f, "", %f);
    data.provider = "StockVision Mock (synthetic)";
    data.attribution = "Synthetic test fixture - not real market data";
    data.data_freshness = "Offline Mock Fixture (Automated Test)";
    data.source_mode = "MOCK_MARKET";
    data.cache_access_time = "N/A (Mock Fixture)";
endfunction
