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


// ---------------------------------------------------------------------------
// 2. Configuration Management
// ---------------------------------------------------------------------------

function cfg = mda_default_config()
    cfg = struct();
    cfg.provider = "twelvedata";
    cfg.api_key = "";
    cfg.cache_enabled = %t;
    cfg.cache_ttl_hours = 4.0;
    cfg.default_outputsize = 120;
    cfg.supported_exchanges = ["NASDAQ", "NYSE", "NSE", "BSE"];
    cfg.attribution = "Data provided by Twelve Data (twelvedata.com)";
    cfg.base_url = "https://api.twelvedata.com";
    cfg.config_source = "defaults";
    cfg.config_error = "";
    cfg.key_state = "missing";
endfunction


function out_s = mda_trim_key_edges(s)
    // Trims spaces, tabs, CR, LF, and one matching pair of enclosing quotes.
    out_s = "";
    if typeof(s) <> "string" | size(s, "*") <> 1 then return; end
    codes = asciimat(s);
    n = size(codes, "*");
    if n == 0 then return; end
    i1 = 1;
    while i1 <= n & or(codes(i1) == [9, 10, 13, 32])
        i1 = i1 + 1;
    end
    i2 = n;
    while i2 >= i1 & or(codes(i2) == [9, 10, 13, 32])
        i2 = i2 - 1;
    end
    if i1 > i2 then return; end
    out_s = part(s, i1:i2);
    if length(out_s) >= 2 then
        c_first = part(out_s, 1);
        c_last = part(out_s, length(out_s));
        if (c_first == """" & c_last == """") | (c_first == "''" & c_last == "''") then
            out_s = part(out_s, 2:length(out_s)-1);
            codes2 = asciimat(out_s);
            n2 = size(codes2, "*");
            j1 = 1;
            while j1 <= n2 & or(codes2(j1) == [9, 10, 13, 32])
                j1 = j1 + 1;
            end
            j2 = n2;
            while j2 >= j1 & or(codes2(j2) == [9, 10, 13, 32])
                j2 = j2 - 1;
            end
            if j1 > j2 then out_s = ""; else out_s = part(out_s, j1:j2); end
        end
    end
endfunction


function is_ph = mda_is_placeholder_key(k)
    // Returns %t if k matches any documented StockVision placeholder token.
    is_ph = %f;
    if typeof(k) <> "string" | size(k, "*") <> 1 then return; end
    kl = convstr(mda_trim_key_edges(k), "l");
    if kl == "" then return; end
    placeholders = ["your_twelve_data_api_key_here", ..
                    "your_actual_twelve_data_api_key", ..
                    "your_key_here", ..
                    "your_api_key", ..
                    "your_api_key_here", ..
                    "replace_me", ..
                    "change_me", ..
                    "<api_key>", ..
                    "twelve_data_api_key"];
    is_ph = or(kl == placeholders);
endfunction


function [clean_k, state, err_msg] = mda_validate_key_value(raw_val)
    // Normalizes and validates an API key field without echoing its contents in errors.
    clean_k = "";
    state = "empty";
    err_msg = "";
    if typeof(raw_val) == "constant" & isempty(raw_val) then
        // JSON null maps cleanly to empty unconfigured state
        return;
    end
    if typeof(raw_val) <> "string" | size(raw_val, "*") <> 1 then
        state = "invalid";
        err_msg = "Invalid api_key value (expected a single JSON string).";
        return;
    end
    k = mda_trim_key_edges(raw_val);
    if k == "" then
        state = "empty";
        return;
    end
    if mda_is_placeholder_key(k) then
        state = "placeholder";
        return;
    end
    kc = asciimat(k);
    if or(kc < 33 | kc == 127) then
        state = "invalid";
        err_msg = "Invalid Twelve Data API key (whitespace or control characters are not allowed).";
        return;
    end
    for bad_ch = ["&", "?", "#", "="]
        if strindex(k, bad_ch) <> [] then
            state = "invalid";
            err_msg = "Invalid Twelve Data API key (URL delimiter characters are not allowed).";
            return;
        end
    end
    clean_k = k;
    state = "valid";
endfunction


function [env_k, env_state, env_err] = mda_read_dotenv_key(dotenv_path)
    // Safely reads TWELVE_DATA_API_KEY from an optional .env file if present.
    env_k = "";
    env_state = "missing";
    env_err = "";
    if ~isfile(dotenv_path) then return; end
    try
        lines = mgetl(dotenv_path);
    catch
        return;
    end
    for i = 1:size(lines, 1)
        ln = stripblanks(strsubst(lines(i), ascii(13), ""));
        if ln == "" | part(ln, 1) == "#" then continue; end
        if length(ln) > 7 & convstr(part(ln, 1:7), "l") == "export " then
            ln = stripblanks(part(ln, 8:length(ln)));
        end
        eq_pos = strindex(ln, "=");
        if isempty(eq_pos) then continue; end
        kname = stripblanks(part(ln, 1:eq_pos(1)-1));
        if kname == "TWELVE_DATA_API_KEY" then
            raw_v = "";
            if eq_pos(1) < length(ln) then
                raw_v = part(ln, eq_pos(1)+1:length(ln));
            end
            [env_k, env_state, env_err] = mda_validate_key_value(raw_v);
            return;
        end
    end
endfunction


function cfg = mda_load_config(custom_path)
    // Loads Twelve Data configuration deterministically.
    // Precedence: Process env TWELVE_DATA_API_KEY > JSON config > optional .env file.
    cfg = mda_default_config();

    has_custom = %f;
    if argn(2) >= 1 && typeof(custom_path) == "string" && size(custom_path, "*") == 1 then
        if stripblanks(custom_path) <> "" then
            has_custom = %t;
        end
    end
    config_path = "";
    is_example_cfg = %f;

    if has_custom then
        cp_trim = stripblanks(custom_path);
        if isfile(cp_trim) then
            config_path = cp_trim;
            try config_path = fullpath(config_path); catch end
        else
            cfg.config_source = cp_trim;
            cfg.config_error = "Configuration file not found: " + cp_trim;
        end
    else
        root = mda_project_root();
        adir = mda_adapter_dir();
        cwd_dir = mda_norm_dir(pwd());
        candidates = [root + "config" + filesep() + "market_data_config.json";
                      root + "market_data_config.json";
                      adir + ".." + filesep() + ".." + filesep() + "config" + filesep() + "market_data_config.json";
                      cwd_dir + "config" + filesep() + "market_data_config.json";
                      cwd_dir + "market_data_config.json"];
        for i = 1:size(candidates, 1)
            if isfile(candidates(i)) then
                config_path = candidates(i);
                try config_path = fullpath(config_path); catch end
                break;
            end
        end

        // Fallback to example configuration only to inherit defaults (never as an API key)
        if config_path == "" then
            ex_candidates = [root + "config" + filesep() + "market_data_config.json.example";
                             root + "market_data_config.json.example";
                             adir + ".." + filesep() + ".." + filesep() + "config" + filesep() + "market_data_config.json.example"];
            for i = 1:size(ex_candidates, 1)
                if isfile(ex_candidates(i)) then
                    config_path = ex_candidates(i);
                    try config_path = fullpath(config_path); catch end
                    is_example_cfg = %t;
                    break;
                end
            end
        end
    end

    if config_path <> "" & isfile(config_path) then
        try
            lines = mgetl(config_path);
            raw = strcat(lines, "");
            if stripblanks(raw) == "" then
                error("Empty JSON file");
            end
            parsed = fromJSON(raw);
            if typeof(parsed) <> "st" then
                cfg.config_source = config_path;
                cfg.config_error = "Invalid JSON config (expected JSON object) at: " + config_path;
            else
                if isfield(parsed, "provider") then
                    if typeof(parsed.provider) == "string" & size(parsed.provider, "*") == 1 then
                        prov_str = stripblanks(parsed.provider);
                        if prov_str <> "" then cfg.provider = prov_str; end
                        if convstr(cfg.provider, "l") <> "twelvedata" then
                            cfg.config_error = "Unsupported market data provider [" + cfg.provider + "] in: " + config_path + " (expected twelvedata).";
                        end
                    elseif ~(typeof(parsed.provider) == "constant" & isempty(parsed.provider)) then
                        cfg.config_error = "Invalid provider field in: " + config_path + " (expected string ""twelvedata"").";
                    end
                end

                if isfield(parsed, "api_key") then
                    [clean_k, k_state, k_err] = mda_validate_key_value(parsed.api_key);
                    cfg.key_state = k_state;
                    if k_state == "valid" then
                        cfg.api_key = clean_k;
                    elseif k_state == "invalid" & cfg.config_error == "" then
                        cfg.config_error = k_err + " (in " + config_path + ")";
                    end
                elseif ~is_example_cfg then
                    cfg.key_state = "missing";
                end

                if isfield(parsed, "cache_enabled") & typeof(parsed.cache_enabled) == "boolean" then cfg.cache_enabled = parsed.cache_enabled; end
                if isfield(parsed, "cache_ttl_hours") & typeof(parsed.cache_ttl_hours) == "constant" & ~isempty(parsed.cache_ttl_hours) then cfg.cache_ttl_hours = parsed.cache_ttl_hours; end
                if isfield(parsed, "default_outputsize") & typeof(parsed.default_outputsize) == "constant" & ~isempty(parsed.default_outputsize) then cfg.default_outputsize = parsed.default_outputsize; end
                if isfield(parsed, "attribution") & typeof(parsed.attribution) == "string" then cfg.attribution = parsed.attribution; end
                if isfield(parsed, "base_url") & typeof(parsed.base_url) == "string" & stripblanks(parsed.base_url) <> "" then cfg.base_url = stripblanks(parsed.base_url); end
                cfg.config_source = config_path;
                if is_example_cfg then cfg.key_state = "missing"; end
            end
        catch
            cfg.config_source = config_path;
            cfg.config_error = "Malformed JSON config at: " + config_path;
        end
    end

    // Optional .env fallback when no custom_path, no active JSON key, and no config error
    if ~has_custom & cfg.api_key == "" & cfg.config_error == "" then
        root = mda_project_root();
        cwd_dir = mda_norm_dir(pwd());
        dotenv_cands = [root + ".env"; cwd_dir + ".env"];
        for i = 1:size(dotenv_cands, 1)
            [dk, d_state, d_err] = mda_read_dotenv_key(dotenv_cands(i));
            if d_state == "valid" then
                cfg.api_key = dk;
                cfg.key_state = "valid";
                cfg.config_source = dotenv_cands(i) + " (TWELVE_DATA_API_KEY)";
                break;
            elseif d_state == "invalid" then
                cfg.key_state = "invalid";
                cfg.config_error = d_err + " (in " + dotenv_cands(i) + ")";
                break;
            elseif (d_state == "placeholder" | d_state == "empty") & cfg.key_state == "missing" then
                cfg.key_state = d_state;
            end
        end
    end

    // Process environment variable overrides lower-precedence sources (empty/placeholder ignored)
    raw_env = getenv("TWELVE_DATA_API_KEY", "");
    if raw_env <> "" then
        [ek, e_state, e_err] = mda_validate_key_value(raw_env);
        if e_state == "valid" then
            cfg.api_key = ek;
            cfg.key_state = "valid";
            cfg.config_source = "environment: TWELVE_DATA_API_KEY";
            // Clear prior JSON/file-not-found error unless provider itself was invalid
            if strindex(cfg.config_error, "Unsupported market data provider") == [] then
                cfg.config_error = "";
            end
        elseif e_state == "invalid" then
            if cfg.api_key == "" then
                cfg.key_state = "invalid";
                cfg.config_error = "TWELVE_DATA_API_KEY environment variable: " + e_err;
            end
        elseif cfg.api_key == "" & cfg.key_state == "missing" then
            cfg.key_state = e_state;
        end
    end
endfunction


// ---------------------------------------------------------------------------
// 3. Local Cache Management
// ---------------------------------------------------------------------------

function cdir = mda_ensure_cache_dir()
    root = mda_project_root();
    cdir = root + "cache" + filesep() + "market_data" + filesep();
    if ~isdir(cdir) then
        try
            mkdir(root + "cache");
            mkdir(cdir);
        catch
            // Fall back to adapter directory if root is read-only
            cdir = mda_adapter_dir() + "cache" + filesep() + "market_data" + filesep();
            mkdir(cdir);
        end
    end
endfunction


function tok = mda_safe_filename_token(s)
    // Replaces path-unsafe characters with underscores for local cache filenames.
    tok = stripblanks(s);
    for ch = ["/", "\", ":", "*", "?", """", "<", ">", "|", " "]
        tok = strsubst(tok, ch, "_");
    end
    tok = strsubst(tok, "..", "_");
endfunction


function fpath = mda_cache_path(symbol, exchange, outputsize)
    cdir = mda_ensure_cache_dir();
    sym_clean = mda_safe_filename_token(convstr(stripblanks(symbol), "u"));
    exch_clean = mda_safe_filename_token(convstr(stripblanks(exchange), "u"));
    if exch_clean == "" then exch_clean = "AUTO"; end
    fname = sym_clean + "_" + exch_clean + "_" + string(outputsize) + ".json";
    fpath = cdir + fname;
endfunction


function [cached_struct, is_valid] = mda_read_cache(symbol, exchange, outputsize, ttl_hours)
    cached_struct = struct();
    is_valid = %f;
    fpath = mda_cache_path(symbol, exchange, outputsize);
    if ~isfile(fpath) then return; end

    fi = fileinfo(fpath);
    if size(fi, "*") < 6 then return; end
    mtime = fi(6);
    now_sec = getdate("s");
    age_hours = (now_sec - mtime) / 3600.0;
    if age_hours > ttl_hours then return; end

    try
        lines = mgetl(fpath);
        raw = strcat(lines, "");
        cached_struct = fromJSON(raw);
        // If _cache_meta is missing, derive original retrieval time from file modification timestamp
        if ~isfield(cached_struct, "_cache_meta") then
            md = getdate(mtime);
            dt_str = msprintf("%04d-%02d-%02d %02d:%02d:%02d", md(1), md(2), md(6), md(7), md(8), md(9));
            cached_struct._cache_meta = struct("retrieved_at", dt_str, "retrieved_sec", mtime);
        end
        is_valid = %t;
    catch
        is_valid = %f;
    end
endfunction


function ok = mda_write_cache(symbol, exchange, outputsize, payload_struct)
    ok = %f;
    try
        fpath = mda_cache_path(symbol, exchange, outputsize);
        // Attach cache provenance metadata distinguishing retrieval time from future access
        payload_struct._cache_meta = struct("retrieved_at", mda_current_iso_time(), ..
                                            "retrieved_sec", getdate("s"), ..
                                            "symbol", symbol, ..
                                            "exchange", exchange, ..
                                            "outputsize", outputsize);
        json_str = toJSON(payload_struct);
        mputl(json_str, fpath);
        ok = %t;
    catch
        ok = %f;
    end
endfunction


// ---------------------------------------------------------------------------
// 4. Time and Error Sanitization Helpers
// ---------------------------------------------------------------------------

function s = mda_current_iso_time()
    d = getdate();
    // d = [year, month, week, day_of_year, day_of_week, day, hour, min, sec, msec]
    y = string(d(1));
    m = string(d(2)); if length(m) < 2 then m = "0" + m; end
    day = string(d(6)); if length(day) < 2 then day = "0" + day; end
    h = string(d(7)); if length(h) < 2 then h = "0" + h; end
    minu = string(d(8)); if length(minu) < 2 then minu = "0" + minu; end
    sec = string(d(9)); if length(sec) < 2 then sec = "0" + sec; end
    s = y + "-" + m + "-" + day + " " + h + ":" + minu + ":" + sec;
endfunction


function clean_msg = mda_sanitize_error(err_raw, api_key)
    // Sanitizes error messages by masking API keys and credentials
    // before displaying in user dialogs or writing to reports/logs.
    if typeof(err_raw) <> "string" then
        clean_msg = string(err_raw);
    else
        clean_msg = strcat(err_raw, " ");
    end
    clean_msg = stripblanks(clean_msg);

    // 1. Mask explicit query param or auth header patterns case-insensitively if present
    try
        clean_msg = strsubst(clean_msg, "/(?i)apikey=[^& \t\r\n]+/", "apikey=***MASKED***", "r");
        clean_msg = strsubst(clean_msg, "/(?i)api_key=[^& \t\r\n]+/", "api_key=***MASKED***", "r");
        clean_msg = strsubst(clean_msg, "/(?i)authorization\s*:\s*[^\r\n]+/", "Authorization: ***MASKED***", "r");
    catch
        // In case regex engine throws on unexpected pattern
    end

    // 2. If api_key is non-empty and non-trivial (length >= 4), strip any raw occurrence
    if argn(2) >= 2 & typeof(api_key) == "string" then
        key_trimmed = mda_trim_key_edges(api_key);
        if length(key_trimmed) >= 4 & key_trimmed <> "demo" then
            clean_msg = strsubst(clean_msg, key_trimmed, "***MASKED_API_KEY***");
        end
    end
endfunction


// ---------------------------------------------------------------------------
// 5. Response Parsing, Validation, and Engine Normalization
// ---------------------------------------------------------------------------

function num = mda_to_double(val)
    // Safely converts a scalar JSON string or numeric field to double; %nan on invalid.
    num = %nan;
    if size(val, "*") <> 1 then return; end
    t = typeof(val);
    if t == "constant" then
        if ~isnan(val) & ~isinf(val) then num = val; end
    elseif t == "string" then
        s = stripblanks(val);
        if s == "" then return; end
        if exists("is_valid_number_string") then
            if ~is_valid_number_string(s) then return; end
        end
        v = strtod(s);
        if ~isnan(v) & ~isinf(v) then num = v; end
    end
endfunction


function data = mda_parse_timeseries_response(res, requested_symbol, requested_exchange, is_cache_hit)
    // Validates a parsed Twelve Data struct response and normalizes it into
    // the exact data schema expected by StockVision's model_engine.sce.
    //
    // Guaranteed invariants:
    // - Output rows are in strictly ASCENDING chronological order (oldest to newest).
    // - Every row has valid ISO YYYY-MM-DD date and numeric OHLCV with Low <= High.
    // - Duplicate dates are detected and rejected.
    // - Returns at least 30 usable bars (minimum for statistical model fitting).
    MIN_ROWS_LOAD = 30;

    if typeof(res) <> "st" then
        error("Market data error: response is not a valid structured object.");
    end

    // Check for provider error payload (explicit && short-circuit guards)
    if isfield(res, "status") && typeof(res.status) == "string" && size(res.status, "*") == 1 then
        if convstr(stripblanks(res.status), "l") == "error" then
            code_num = 0;
            if isfield(res, "code") then
                c_val = mda_to_double(res.code);
                if ~isnan(c_val) then code_num = round(c_val); end
            end
            msg_str = "Unknown provider error.";
            if isfield(res, "message") && typeof(res.message) == "string" && size(res.message, "*") == 1 then
                msg_str = res.message;
            end
            mda_raise_provider_http_error(code_num, msg_str, requested_symbol, requested_exchange, "");
        end
    end

    if ~isfield(res, "values") then
        error("Market data error: response payload does not contain a ''values'' array.");
    end

    is_list_vals = (typeof(res.values) == "list");
    if is_list_vals then
        n_raw = size(res.values);
    else
        n_raw = size(res.values, "*");
    end
    if n_raw == 0 then
        error("Market data error: provider returned 0 price observations for [" + ..
              requested_symbol + "]. Verify that the market is open or symbol is active.");
    end

    // Extract metadata
    meta_symbol = requested_symbol;
    meta_exchange = requested_exchange;
    meta_timezone = "UTC";
    meta_currency = "USD";
    if isfield(res, "meta") && typeof(res.meta) == "st" then
        if isfield(res.meta, "symbol") && typeof(res.meta.symbol) == "string" && size(res.meta.symbol, "*") == 1 then meta_symbol = res.meta.symbol; end
        if isfield(res.meta, "exchange") && typeof(res.meta.exchange) == "string" && size(res.meta.exchange, "*") == 1 then meta_exchange = res.meta.exchange; end
        if isfield(res.meta, "exchange_timezone") && typeof(res.meta.exchange_timezone) == "string" && size(res.meta.exchange_timezone, "*") == 1 then meta_timezone = res.meta.exchange_timezone; end
        if isfield(res.meta, "currency") && typeof(res.meta.currency) == "string" && size(res.meta.currency, "*") == 1 then meta_currency = res.meta.currency; end
    end

    // Preallocate storage (raw count)
    dates_raw = repmat("", n_raw, 1);
    open_raw = zeros(n_raw, 1);
    high_raw = zeros(n_raw, 1);
    low_raw = zeros(n_raw, 1);
    close_raw = zeros(n_raw, 1);
    volume_raw = zeros(n_raw, 1);
    serial_raw = zeros(n_raw, 1);

    warnings = repmat("", 0, 1);
    n_bad_numeric = 0; n_bad_date = 0; n_bad_ohlc = 0; n_bad_volume = 0;
    EPS = 1e-6;
    k = 0;

    // Twelve Data returns bars newest-first (res.values(1) is the most recent date).
    // We iterate backwards from n_raw down to 1 so that our raw vectors are chronologically ordered.
    for idx = n_raw:-1:1
        bar = res.values(idx);
        if ~isfield(bar, "datetime") | ~isfield(bar, "open") | ~isfield(bar, "high") | ..
           ~isfield(bar, "low") | ~isfield(bar, "close") | ~isfield(bar, "volume") then
            n_bad_numeric = n_bad_numeric + 1;
            continue;
        end

        dt_str = stripblanks(string(bar.datetime));
        // If datetime contains time component (e.g. YYYY-MM-DD HH:MM:SS), take YYYY-MM-DD
        if length(dt_str) >= 10 then
            dt_str = part(dt_str, 1:10);
        end

        [y, m, d, date_ok] = parse_iso_date(dt_str);
        if ~date_ok then
            n_bad_date = n_bad_date + 1;
            continue;
        end

        o = mda_to_double(bar.open);
        h = mda_to_double(bar.high);
        l = mda_to_double(bar.low);
        c = mda_to_double(bar.close);
        v = mda_to_double(bar.volume);

        if isnan(o) | isnan(h) | isnan(l) | isnan(c) | isnan(v) then
            n_bad_numeric = n_bad_numeric + 1;
            continue;
        end

        if v < 0 then
            n_bad_volume = n_bad_volume + 1;
            continue;
        end

        // Bar sanity: Low <= {Open, Close} <= High, all prices > 0
        if l <= 0 | h <= 0 | o <= 0 | c <= 0 | h < l - EPS | o < l - EPS | ..
           o > h + EPS | c < l - EPS | c > h + EPS then
            n_bad_ohlc = n_bad_ohlc + 1;
            continue;
        end

        k = k + 1;
        dates_raw(k) = dt_str;
        open_raw(k) = o; high_raw(k) = h; low_raw(k) = l;
        close_raw(k) = c; volume_raw(k) = v;
        if exists("iso_to_days") then
            serial_raw(k) = iso_to_days(y, m, d);
        else
            serial_raw(k) = y * 372 + m * 31 + d;
        end
    end

    n_kept = k;
    if n_kept == 0 then
        error("Market data error: no usable bars survived validation for [" + requested_symbol + "].");
    end

    dates_kept = dates_raw(1:n_kept);
    open_kept = open_raw(1:n_kept);
    high_kept = high_raw(1:n_kept);
    low_kept = low_raw(1:n_kept);
    close_kept = close_raw(1:n_kept);
    volume_kept = volume_raw(1:n_kept);
    serial_kept = serial_raw(1:n_kept);

    n_dropped = n_raw - n_kept;
    if n_dropped > 0 then
        detail = "";
        if n_bad_date > 0 then detail = detail + string(n_bad_date) + " bad date, "; end
        if n_bad_numeric > 0 then detail = detail + string(n_bad_numeric) + " non-numeric, "; end
        if n_bad_volume > 0 then detail = detail + string(n_bad_volume) + " negative vol, "; end
        if n_bad_ohlc > 0 then detail = detail + string(n_bad_ohlc) + " invalid OHLC, "; end
        detail = part(detail, 1:length(detail)-2);
        warnings = [warnings; "Dropped " + string(n_dropped) + " of " + string(n_raw) + ..
                    " market bars (" + detail + ")."];
    end

    // Verify chronological ordering and uniqueness
    [sorted_serial, sort_idx] = gsort(serial_kept, "g", "i");
    for i = 2:n_kept
        if sorted_serial(i) == sorted_serial(i-1) then
            error("Market data error: duplicate date [" + dates_kept(sort_idx(i)) + ..
                  "] detected in market feed for [" + requested_symbol + "].");
        end
    end

    was_sorted = %t;
    for i = 1:n_kept
        if sort_idx(i) <> i then was_sorted = %f; end
    end
    if ~was_sorted then
        dates_kept = dates_kept(sort_idx); open_kept = open_kept(sort_idx);
        high_kept = high_kept(sort_idx); low_kept = low_kept(sort_idx);
        close_kept = close_kept(sort_idx); volume_kept = volume_kept(sort_idx);
        serial_kept = sorted_serial;
        warnings = [warnings; "Market bars were re-sorted into strict ascending chronological order."];
    end

    if n_kept < MIN_ROWS_LOAD then
        error("Market data error: only " + string(n_kept) + " usable rows retrieved for [" + ..
              requested_symbol + "] -- at least " + string(MIN_ROWS_LOAD) + " rows required. Request larger outputsize.");
    end

    // Anomaly checks
    n_price_jumps = 0; n_zero_vol = 0; n_gaps = 0;
    for i = 2:n_kept
        ret_1d = abs(close_kept(i) - close_kept(i-1)) / close_kept(i-1);
        if ret_1d > 0.50 then n_price_jumps = n_price_jumps + 1; end
        if serial_kept(i) - serial_kept(i-1) > 14 then n_gaps = n_gaps + 1; end
    end
    n_zero_vol = sum(volume_kept == 0);
    n_anomalies = n_price_jumps + n_zero_vol + n_gaps;
    if n_price_jumps > 0 then
        warnings = [warnings; string(n_price_jumps) + " daily return jump(s) >50% detected in market feed."];
    end
    if n_zero_vol > 0 then
        warnings = [warnings; string(n_zero_vol) + " market bar(s) with volume == 0 detected."];
    end
    if n_gaps > 0 then
        warnings = [warnings; string(n_gaps) + " trading date gap(s) (>14 days) detected."];
    end

    // Populate standard quality structure
    q = struct();
    q.raw_rows = n_raw;
    q.rows = n_kept;
    q.dropped = n_dropped;
    q.missing = n_bad_numeric;
    q.bad_dates = n_bad_date;
    q.invalid_ohlc = n_bad_ohlc + n_bad_volume;
    q.duplicates = 0;
    q.was_chronological = was_sorted;
    q.date_first = dates_kept(1);
    q.date_last = dates_kept($);
    q.anomalies_detected = n_anomalies;
    q.price_jumps = n_price_jumps;
    q.zero_volume_bars = n_zero_vol;
    q.date_gaps = n_gaps;

    // Build data structure matching model_engine.sce schema
    data = struct();
    data.dates = dates_kept;
    data.open = open_kept;
    data.high = high_kept;
    data.low = low_kept;
    data.close = close_kept;
    data.volume = volume_kept;
    data.n = n_kept;
    data.warnings = warnings;
    data.quality = q;

    // Attach provider provenance metadata
    data.provider = "Twelve Data";
    data.symbol = meta_symbol;
    data.exchange = meta_exchange;
    data.currency = meta_currency;
    data.timezone = meta_timezone;
    data.attribution = "Data provided by Twelve Data (twelvedata.com)";
    data.source_mode = "LIVE_MARKET";

    if is_cache_hit then
        if isfield(res, "_cache_meta") & isfield(res._cache_meta, "retrieved_at") then
            data.retrieval_time = res._cache_meta.retrieved_at;
        else
            data.retrieval_time = mda_current_iso_time();
        end
        data.cache_access_time = mda_current_iso_time();
        data.data_freshness = "End-of-Day / 15m Delayed [Local Cache Hit]";
    else
        data.retrieval_time = mda_current_iso_time();
        data.cache_access_time = "N/A (Live Network Fetch)";
        data.data_freshness = "End-of-Day / 15m Delayed [Live Network Fetch]";
    end
endfunction


// ---------------------------------------------------------------------------
// 6. Primary Fetch API
// ---------------------------------------------------------------------------

function [base_u, url_err] = mda_validate_base_url(raw_url)
    // Enforces trusted HTTPS Twelve Data origin before constructing network requests.
    base_u = "";
    url_err = "";
    if typeof(raw_url) <> "string" | size(raw_url, "*") <> 1 then
        url_err = "Invalid market data base URL (expected scalar string).";
        return;
    end
    u = stripblanks(raw_url);
    while length(u) > 0 & part(u, length(u)) == "/"
        u = part(u, 1:length(u)-1);
    end
    if u == "" then
        url_err = "Invalid market data base URL (cannot be empty).";
        return;
    end
    uc = asciimat(u);
    if or(uc <= 32) | or(uc == 127) | strindex(u, "?") <> [] | strindex(u, "#") <> [] | strindex(u, "@") <> [] then
        url_err = "Invalid characters in market data base URL.";
        return;
    end
    ul = convstr(u, "l");
    if ul <> "https://api.twelvedata.com" then
        url_err = "Untrusted market data base URL (only https://api.twelvedata.com is allowed).";
        return;
    end
    base_u = u;
endfunction


function [resp_val, http_code] = mda_http_get(request_url, headers_vec)
    // Executes in-process HTTPS GET via Scilab's native libcurl gateway.
    // Keeps Twelve Data API credentials in HTTP headers rather than query strings.
    if exists("http_get") == 0 then
        error("Native Scilab http_get transport is unavailable in this runtime.");
    end
    [resp_val, http_code] = http_get(request_url, headers=headers_vec, timeout=15, follow=%f, verbose=%f);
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
    if typeof(api_key) == "string" then
        kt = mda_trim_key_edges(api_key);
        if length(kt) >= 4 & kt <> "demo" then
            out_msg = strsubst(out_msg, kt, "***MASKED_API_KEY***");
        end
    end
    error(out_msg);
endfunction


function data = mda_fetch_market_data(symbol, exchange, outputsize, force_refresh, config_override)
    // Primary entry point for acquiring real market data.
    // Handles config loading, local caching, HTTP network fetch, and normalization.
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

    // Check local cache first (if not forcing refresh)
    if ~force_refresh & cfg.cache_enabled then
        [cached_res, is_valid] = mda_read_cache(symbol, exchange, outputsize, cfg.cache_ttl_hours);
        if is_valid then
            try
                data = mda_parse_timeseries_response(cached_res, symbol, exchange, %t);
                return;
            catch
                // If cached payload was corrupted, proceed to live fetch
            end
        end
    end

    // Verify provider and configuration before network fetch
    if isfield(cfg, "provider") && typeof(cfg.provider) == "string" && convstr(stripblanks(cfg.provider), "l") <> "twelvedata" then
        error("Market data configuration error: Unsupported provider [" + stripblanks(cfg.provider) + "] (expected twelvedata).");
    end
    if isfield(cfg, "config_error") && cfg.config_error <> "" && cfg.api_key == "" then
        error("Market data configuration error: " + cfg.config_error);
    end

    // Live fetch requires a valid API key
    [fk_clean, fk_state, fk_err] = mda_validate_key_value(cfg.api_key);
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

    // Validate base URL before transmitting any credential header
    [base_u, base_err] = mda_validate_base_url(cfg.base_url);
    if base_err <> "" then
        error("Market data configuration error: " + base_err);
    end

    // Build URL without exposing API credentials in query parameters
    url = base_u + "/time_series?symbol=" + symbol + "&interval=1day&outputsize=" + string(outputsize);
    if exchange <> "" & exchange <> "AUTO" then
        url = url + "&exchange=" + exchange;
    end
    headers_vec = ["Authorization: apikey " + cfg.api_key];

    // Perform HTTP request with header authentication
    raw_res = [];
    http_code_num = -1;
    try
        [raw_res, http_code_num] = mda_http_get(url, headers_vec);
    catch
        net_err = mda_sanitize_error(lasterror(), cfg.api_key);
        error("Market data network error: Unable to reach Twelve Data API (" + net_err + ")." + ..
              ascii(10) + "Please check your internet connection or use bundled offline synthetic datasets.");
    end

    // Enforce HTTP 200 status before normal JSON parsing or market-data caching
    http_code = mda_normalize_http_code(http_code_num);
    if isnan(http_code) | http_code <> 200 then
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
        error("Market data response error (HTTP 200): Provider returned an empty response body.");
    end

    // If http_get returned string rather than struct, parse it
    if typeof(raw_res) == "string" then
        try
            raw_res = fromJSON(strcat(raw_res, ""));
        catch
            parse_err = mda_sanitize_error(lasterror(), cfg.api_key);
            error("Market data JSON error: Failed to parse provider response payload (" + parse_err + ").");
        end
    end

    // Parse, validate, normalize (re-sanitize errors against raw API key leakage)
    try
        data = mda_parse_timeseries_response(raw_res, symbol, exchange, %f);
    catch
        resp_err = mda_sanitize_error(lasterror(), cfg.api_key);
        error(resp_err);
    end

    // Save to cache on success
    if cfg.cache_enabled then
        mda_write_cache(symbol, exchange, outputsize, raw_res);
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
    data = mda_parse_timeseries_response(parsed, symbol, exchange, %f);
    data.data_freshness = "Offline Mock Fixture (Automated Test)";
    data.source_mode = "MOCK_MARKET";
    data.cache_access_time = "N/A (Mock Fixture)";
endfunction
