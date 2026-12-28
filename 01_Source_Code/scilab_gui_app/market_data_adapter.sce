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
    cfg.attribution = "Data provided by Twelve Data (twelvedata.com)";
    cfg.base_url = "https://api.twelvedata.com";
    cfg.allow_loopback_base_url = %f;
    cfg.timeout_seconds = 15;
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
                if isfield(parsed, "default_outputsize") & typeof(parsed.default_outputsize) == "constant" & ~isempty(parsed.default_outputsize) then
                    raw_os = parsed.default_outputsize(1);
                    if isreal(raw_os) & ~isnan(raw_os) & ~isinf(raw_os) then
                        cfg.default_outputsize = min(max(round(raw_os), 30), 5000);   // 30 = MIN_ROWS_LOAD
                    end
                end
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


function h8 = mda_origin_hash(s)
    // Deterministic 32-bit polynomial rolling hash (base 131, prime mod 4294967291, seeded at 2166136261)
    // exact within IEEE-754 53-bit integer precision. Exact source_origin string comparison still guards equality.
    h = 2166136261;
    codes = asciimat(s);
    for idx = 1:size(codes, "*")
        h = modulo(h * 131 + double(codes(idx)), 4294967291);
    end
    h8 = convstr(dec2hex(round(h)), "l");
    while length(h8) < 8
        h8 = "0" + h8;
    end
endfunction


function [origin_key, origin_tag, is_official] = mda_cache_origin(provider, base_url)
    // Binds cache namespace & metadata provenance to normalized provider + origin URL.
    prov = "twelvedata";
    if argn(2) >= 1 & typeof(provider) == "string" & size(provider, "*") == 1 then
        p_trim = convstr(stripblanks(provider), "l");
        if p_trim <> "" then prov = p_trim; end
    end
    burl = "https://api.twelvedata.com";
    if argn(2) >= 2 & typeof(base_url) == "string" & size(base_url, "*") == 1 then
        b_trim = stripblanks(base_url);
        while length(b_trim) > 0 & part(b_trim, length(b_trim)) == "/"
            b_trim = part(b_trim, 1:length(b_trim)-1);
        end
        if b_trim <> "" then
            burl = convstr(b_trim, "l");
        end
    end
    if burl == "https://api.twelvedata.com:443" then
        burl = "https://api.twelvedata.com";
    end
    origin_key = prov + "|" + burl;
    is_official = (origin_key == "twelvedata|https://api.twelvedata.com");
    if is_official then
        origin_tag = "";
    else
        origin_tag = "origin_" + mda_origin_hash(origin_key);
    end
endfunction


function fpath = mda_cache_path(symbol, exchange, outputsize, origin_key, create_dir)
    cdir = mda_ensure_cache_dir();
    sym_clean = mda_safe_filename_token(convstr(stripblanks(symbol), "u"));
    exch_clean = mda_safe_filename_token(convstr(stripblanks(exchange), "u"));
    if exch_clean == "" then exch_clean = "AUTO"; end
    fname = sym_clean + "_" + exch_clean + "_" + string(outputsize) + ".json";

    origin_norm = "twelvedata|https://api.twelvedata.com";
    if argn(2) >= 4 & typeof(origin_key) == "string" & size(origin_key, "*") == 1 & stripblanks(origin_key) <> "" then
        origin_norm = convstr(stripblanks(origin_key), "l");
    end
    do_mkdir = %f;
    if argn(2) >= 5 & typeof(create_dir) == "boolean" & size(create_dir, "*") == 1 then
        do_mkdir = create_dir;
    end
    if origin_norm == "twelvedata|https://api.twelvedata.com" then
        fpath = cdir + fname;
    else
        sub_dir = cdir + "origin_" + mda_origin_hash(origin_norm) + filesep();
        if do_mkdir & ~isdir(sub_dir) then
            try mkdir(sub_dir); catch end
        end
        fpath = sub_dir + fname;
    end
endfunction


function [cached_struct, is_valid] = mda_read_cache(symbol, exchange, outputsize, ttl_hours, origin_key)
    cached_struct = struct();
    is_valid = %f;
    expected_origin = "twelvedata|https://api.twelvedata.com";
    if argn(2) >= 5 & typeof(origin_key) == "string" & size(origin_key, "*") == 1 & stripblanks(origin_key) <> "" then
        expected_origin = convstr(stripblanks(origin_key), "l");
    end
    fpath = mda_cache_path(symbol, exchange, outputsize, expected_origin, %f);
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
        if typeof(cached_struct) <> "st" then
            is_valid = %f;
            return;
        end
        // Fail closed: require valid _cache_meta struct with matching scalar source_origin.
        // Legacy or unattributed entries lacking _cache_meta.source_origin are never trusted.
        if ~isfield(cached_struct, "_cache_meta") | typeof(cached_struct._cache_meta) <> "st" then
            cached_struct = struct();
            is_valid = %f;
            return;
        end
        if ~isfield(cached_struct._cache_meta, "source_origin") | ..
           typeof(cached_struct._cache_meta.source_origin) <> "string" | ..
           size(cached_struct._cache_meta.source_origin, "*") <> 1 then
            cached_struct = struct();
            is_valid = %f;
            return;
        end
        actual_origin = convstr(stripblanks(cached_struct._cache_meta.source_origin), "l");
        if actual_origin == "" | actual_origin <> expected_origin then
            cached_struct = struct();
            is_valid = %f;
            return;
        end
        is_valid = %t;
    catch
        cached_struct = struct();
        is_valid = %f;
    end
endfunction


function ok = mda_write_cache(symbol, exchange, outputsize, payload_struct, origin_key)
    ok = %f;
    expected_origin = "twelvedata|https://api.twelvedata.com";
    if argn(2) >= 5 & typeof(origin_key) == "string" & size(origin_key, "*") == 1 & stripblanks(origin_key) <> "" then
        expected_origin = convstr(stripblanks(origin_key), "l");
    end
    try
        fpath = mda_cache_path(symbol, exchange, outputsize, expected_origin, %t);
        // Attach cache provenance metadata distinguishing retrieval time from future access
        payload_struct._cache_meta = struct("retrieved_at", mda_current_iso_time(), ..
                                            "retrieved_sec", getdate("s"), ..
                                            "symbol", symbol, ..
                                            "exchange", exchange, ..
                                            "outputsize", outputsize, ..
                                            "source_origin", expected_origin);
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


function enc = mda_url_encode_token(s, lower_hex, encode_all_sym)
    // Percent-encodes ASCII tokens for credential redaction matching.
    enc = "";
    if typeof(s) <> "string" | size(s, "*") <> 1 | s == "" then return; end
    use_lower = %f;
    if argn(2) >= 2 & lower_hex then use_lower = %t; end
    all_sym = %f;
    if argn(2) >= 3 & encode_all_sym then all_sym = %t; end
    hex_chars = "0123456789ABCDEF";
    if use_lower then hex_chars = "0123456789abcdef"; end
    codes = asciimat(s);
    out = [];
    for idx = 1:size(codes, "*")
        b = modulo(codes(idx), 256);
        is_alnum = (b >= 65 & b <= 90) | (b >= 97 & b <= 122) | (b >= 48 & b <= 57);
        is_unres = is_alnum | (~all_sym & or(b == [45, 95, 46, 126]));
        if is_unres then
            out = [out, part(s, idx)];
        else
            hi = floor(b / 16) + 1;
            lo = modulo(b, 16) + 1;
            out = [out, "%" + part(hex_chars, hi) + part(hex_chars, lo)];
        end
    end
    enc = strcat(out, "");
endfunction


function b64 = mda_base64_encode(s)
    // Pure Scilab RFC 4648 Base64 encoder on byte values (for log redaction checks).
    b64 = "";
    if typeof(s) <> "string" | size(s, "*") <> 1 | s == "" then return; end
    alpha = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    codes = asciimat(s);
    n = size(codes, "*");
    out = [];
    idx = 1;
    while idx <= n
        b1 = modulo(codes(idx), 256);
        has2 = (idx + 1 <= n);
        has3 = (idx + 2 <= n);
        b2 = 0; if has2 then b2 = modulo(codes(idx + 1), 256); end
        b3 = 0; if has3 then b3 = modulo(codes(idx + 2), 256); end
        triplet = b1 * 65536 + b2 * 256 + b3;
        c1 = floor(triplet / 262144);
        c2 = modulo(floor(triplet / 4096), 64);
        c3 = modulo(floor(triplet / 64), 64);
        c4 = modulo(triplet, 64);
        out = [out, part(alpha, c1 + 1), part(alpha, c2 + 1)];
        if has2 then out = [out, part(alpha, c3 + 1)]; else out = [out, "="]; end
        if has3 then out = [out, part(alpha, c4 + 1)]; else out = [out, "="]; end
        idx = idx + 3;
    end
    b64 = strcat(out, "");
endfunction


function out_s = mda_replace_ci(haystack, needle, repl)
    // Case-insensitive literal substring replacement (safe against regex metacharacters).
    out_s = haystack;
    if typeof(haystack) <> "string" | typeof(needle) <> "string" | needle == "" then return; end
    nl = convstr(needle, "l");
    nlen = length(nl);
    if length(out_s) < nlen then return; end
    hl = convstr(out_s, "l");
    hits = strindex(hl, nl);
    if isempty(hits) then return; end
    res = [];
    cursor = 1;
    olen = length(out_s);
    for hi = 1:size(hits, "*")
        pos = hits(hi);
        if pos < cursor then continue; end
        if pos > cursor then
            res = [res, part(out_s, cursor:pos-1)];
        end
        res = [res, repl];
        cursor = pos + nlen;
    end
    if cursor <= olen then
        res = [res, part(out_s, cursor:olen)];
    end
    out_s = strcat(res, "");
endfunction


function ustr = mda_b64_to_b64url(b64)
    ustr = strsubst(strsubst(strsubst(b64, "+", "-"), "/", "_"), "=", "");
endfunction


function clean_msg = mda_sanitize_error(err_raw, api_key)
    // Sanitizes error messages by masking API keys (exact & case-folded), single/double
    // percent-encoded forms, JSON-escaped slashes, padded/unpadded Base64 & Base64url across
    // all 3 byte alignments, >=8-char prefixes/suffixes, and auth headers before GUI/log output.
    if typeof(err_raw) <> "string" then
        clean_msg = string(err_raw);
    else
        clean_msg = strcat(err_raw, " ");
    end
    clean_msg = stripblanks(clean_msg);

    // 1. Mask explicit query param (raw or %3D-encoded) and auth header patterns case-insensitively
    try
        clean_msg = strsubst(clean_msg, "/(?i)apikey(%3d|=)[^& \t\r\n""'']+/", "apikey=***MASKED***", "r");
        clean_msg = strsubst(clean_msg, "/(?i)api_key(%3d|=)[^& \t\r\n""'']+/", "api_key=***MASKED***", "r");
        clean_msg = strsubst(clean_msg, "/(?i)authorization\s*:\s*[^\r\n]+/", "Authorization: ***MASKED***", "r");
    catch
        // In case regex engine throws on unexpected pattern
    end

    // 2. Mask raw key, case-folded, URL/double-URL encoded, JSON-escaped, Base64/Base64url alignments, and >=8-char prefixes/suffixes
    if argn(2) >= 2 & typeof(api_key) == "string" & size(api_key, "*") == 1 then
        key_trimmed = mda_trim_key_edges(api_key);
        klen = length(key_trimmed);
        if klen >= 4 & convstr(key_trimmed, "l") <> "demo" then
            // Raw exact & case-insensitive (for length >= 6)
            clean_msg = strsubst(clean_msg, key_trimmed, "***MASKED_API_KEY***");
            if klen >= 6 then
                clean_msg = mda_replace_ci(clean_msg, key_trimmed, "***MASKED_API_KEY***");
            end

            // JSON-escaped slash representation (\/)
            if strindex(key_trimmed, "/") <> [] then
                clean_msg = strsubst(clean_msg, strsubst(key_trimmed, "/", "\/"), "***MASKED_API_KEY***");
            end

            // Single & double percent-encoded forms
            enc_candidates = [mda_url_encode_token(key_trimmed, %f, %f), ..
                              mda_url_encode_token(key_trimmed, %t, %f), ..
                              mda_url_encode_token(key_trimmed, %f, %t), ..
                              mda_url_encode_token(key_trimmed, %t, %t)];
            dbl_candidates = [];
            for ei = 1:size(enc_candidates, "*")
                ev = enc_candidates(ei);
                if ev <> "" then
                    dbl_candidates = [dbl_candidates, mda_url_encode_token(ev, %f, %f), mda_url_encode_token(ev, %t, %f)];
                end
            end
            for enc_var = [enc_candidates, dbl_candidates]
                if enc_var <> "" & enc_var <> key_trimmed then
                    if length(enc_var) >= 6 then
                        clean_msg = mda_replace_ci(clean_msg, enc_var, "***MASKED_API_KEY***");
                    else
                        clean_msg = strsubst(clean_msg, enc_var, "***MASKED_API_KEY***");
                    end
                end
            end

            // Base64 & Base64url across alignment 0 plus core interior triplets for offsets +1 and +2
            b64_tokens = [];
            b64_full = mda_base64_encode(key_trimmed);
            if length(b64_full) >= 4 then
                b64_tokens = [b64_tokens, b64_full, strsubst(b64_full, "=", ""), mda_b64_to_b64url(b64_full)];
            end
            for off_start = [2, 3]
                if klen - off_start + 1 >= 6 then
                    trip_bytes = 3 * floor((klen - off_start + 1) / 3);
                    if trip_bytes >= 6 then
                        core_b64 = mda_base64_encode(part(key_trimmed, off_start:(off_start + trip_bytes - 1)));
                        if length(core_b64) >= 8 then
                            b64_tokens = [b64_tokens, core_b64, mda_b64_to_b64url(core_b64)];
                        end
                    end
                end
            end
            for bt = b64_tokens
                if length(bt) >= 4 & strindex(clean_msg, bt) <> [] then
                    clean_msg = strsubst(clean_msg, bt, "***MASKED_API_KEY***");
                end
            end

            // Truncated prefixes and suffixes >= 8 chars (longest-first, case-insensitive)
            if klen >= 8 then
                max_frag = min(klen - 1, 128);
                for flen = max_frag:-1:8
                    pref = part(key_trimmed, 1:flen);
                    clean_msg = mda_replace_ci(clean_msg, pref, "***MASKED_API_KEY***");
                    suff = part(key_trimmed, (klen - flen + 1):klen);
                    clean_msg = mda_replace_ci(clean_msg, suff, "***MASKED_API_KEY***");
                end
            end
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


function [base_sym, sfx_exch] = mda_split_symbol_suffix(sym_u)
    // Extracts optional exchange suffix (.NS/.NSE/.BO/.BSE) without stripping dot-share classes like BRK.B.
    base_sym = sym_u;
    sfx_exch = "";
    suffixes = [".NS", ".NSE", ".BO", ".BSE"];
    exchs    = ["NSE", "NSE",  "BSE", "BSE"];
    for i = 1:size(suffixes, "*")
        sfx = suffixes(i);
        sl = length(sfx);
        if length(sym_u) > sl & part(sym_u, length(sym_u)-sl+1:length(sym_u)) == sfx then
            base_sym = part(sym_u, 1:length(sym_u)-sl);
            sfx_exch = exchs(i);
            return;
        end
    end
endfunction


function matched = mda_symbols_match(req_sym, resp_sym, req_exchange)
    // Case-insensitive ticker identity check preventing cross-exchange (.NS vs .BO) confusion.
    matched = %f;
    if typeof(req_sym) <> "string" | typeof(resp_sym) <> "string" then return; end
    if size(req_sym, "*") <> 1 | size(resp_sym, "*") <> 1 then return; end
    r = convstr(stripblanks(req_sym), "u");
    m = convstr(stripblanks(resp_sym), "u");
    if r == "" | m == "" then return; end

    ex_u = "";
    if argn(2) >= 3 & typeof(req_exchange) == "string" & size(req_exchange, "*") == 1 then
        ex_u = convstr(stripblanks(req_exchange), "u");
        if ex_u == "AUTO" then ex_u = ""; end
    end

    [r_base, r_sfx] = mda_split_symbol_suffix(r);
    [m_base, m_sfx] = mda_split_symbol_suffix(m);

    // Reject explicit conflicting exchange suffixes (e.g. INFY.NS vs INFY.BO)
    if r_sfx <> "" & m_sfx <> "" & r_sfx <> m_sfx then return; end
    // Reject any suffix that contradicts an explicitly named exchange (e.g. INFY.BO on NSE)
    if ex_u <> "" then
        if r_sfx <> "" & r_sfx <> ex_u then return; end
        if m_sfx <> "" & m_sfx <> ex_u then return; end
    end

    if r == m then
        matched = %t;
        return;
    end
    matched = (r_base == m_base);
endfunction


function data = mda_parse_timeseries_response(res, requested_symbol, requested_exchange, is_cache_hit, api_key, strict_symbol)
    // Validates a parsed Twelve Data struct response and normalizes it into
    // the exact data schema expected by StockVision's model_engine.sce.
    //
    // Guaranteed invariants:
    // - Output rows are in strictly ASCENDING chronological order (oldest to newest).
    // - Every row has valid ISO YYYY-MM-DD date and numeric OHLCV with Low <= High.
    // - Duplicate dates are detected and rejected.
    // - Returns at least 30 usable bars (minimum for statistical model fitting).
    MIN_ROWS_LOAD = 30;
    sanitize_key = "";
    if argn(2) >= 5 && typeof(api_key) == "string" && size(api_key, "*") == 1 then
        sanitize_key = api_key;
    end
    enforce_symbol = %t;
    if argn(2) >= 6 && typeof(strict_symbol) == "boolean" && size(strict_symbol, "*") == 1 then
        enforce_symbol = strict_symbol;
    end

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
            mda_raise_provider_http_error(code_num, msg_str, requested_symbol, requested_exchange, sanitize_key);
        end
    end

    if ~isfield(res, "values") then
        error("Market data error: response payload does not contain a ''values'' array.");
    end

    vals_type = typeof(res.values);
    if vals_type <> "list" & vals_type <> "st" then
        error("Market data error: response ''values'' field must be a list or struct array (got " + vals_type + ").");
    end

    is_list_vals = (vals_type == "list");
    if is_list_vals then
        n_raw = size(res.values);
    else
        n_raw = size(res.values, "*");
    end
    if n_raw == 0 then
        error("Market data error: provider returned 0 price observations for [" + ..
              requested_symbol + "]. Verify that the market is open or symbol is active.");
    end

    // Extract & verify provider response identity metadata (R-2)
    req_exch_u = convstr(stripblanks(requested_exchange), "u");
    meta_symbol = requested_symbol;
    meta_exchange = requested_exchange;
    meta_timezone = "UTC";
    meta_currency = "USD";

    if enforce_symbol then
        if ~isfield(res, "meta") | typeof(res.meta) <> "st" | ~isfield(res.meta, "symbol") then
            error("Market data validation error: Provider response must include a valid meta.symbol object.");
        end
    end

    if isfield(res, "meta") && typeof(res.meta) == "st" then
        if isfield(res.meta, "symbol") then
            if typeof(res.meta.symbol) <> "string" | size(res.meta.symbol, "*") <> 1 | stripblanks(res.meta.symbol) == "" then
                error("Market data validation error: Provider response meta.symbol must be a non-empty string.");
            end
            meta_symbol = stripblanks(res.meta.symbol);
            if enforce_symbol & ~mda_symbols_match(requested_symbol, meta_symbol, requested_exchange) then
                safe_req = mda_sanitize_error(requested_symbol, sanitize_key);
                safe_resp = mda_sanitize_error(meta_symbol, sanitize_key);
                error("Market data validation error: Provider response symbol mismatch (requested [" + safe_req + "], received [" + safe_resp + "]).");
            end
        end
        if isfield(res.meta, "exchange") then
            if typeof(res.meta.exchange) <> "string" | size(res.meta.exchange, "*") <> 1 | stripblanks(res.meta.exchange) == "" then
                if enforce_symbol then
                    error("Market data validation error: Provider response meta.exchange must be a non-empty string.");
                end
            else
                meta_exchange = stripblanks(res.meta.exchange);
                if enforce_symbol & req_exch_u <> "" & req_exch_u <> "AUTO" then
                    if convstr(meta_exchange, "u") <> req_exch_u then
                        safe_req_ex = mda_sanitize_error(req_exch_u, sanitize_key);
                        safe_resp_ex = mda_sanitize_error(meta_exchange, sanitize_key);
                        error("Market data validation error: Provider response exchange mismatch (requested [" + safe_req_ex + "], received [" + safe_resp_ex + "]).");
                    end
                end
            end
        elseif enforce_symbol & req_exch_u <> "" & req_exch_u <> "AUTO" then
            error("Market data validation error: Provider response must include meta.exchange when exchange is specified.");
        end
        if isfield(res.meta, "exchange_timezone") && typeof(res.meta.exchange_timezone) == "string" && size(res.meta.exchange_timezone, "*") == 1 then
            meta_timezone = res.meta.exchange_timezone;
        end
        if isfield(res.meta, "currency") && typeof(res.meta.currency) == "string" && size(res.meta.currency, "*") == 1 then
            meta_currency = res.meta.currency;
        end
    end
    meta_symbol = mda_sanitize_error(meta_symbol, sanitize_key);
    meta_exchange = mda_sanitize_error(meta_exchange, sanitize_key);
    meta_timezone = mda_sanitize_error(meta_timezone, sanitize_key);
    meta_currency = mda_sanitize_error(meta_currency, sanitize_key);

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
        if typeof(bar) <> "st" then
            n_bad_numeric = n_bad_numeric + 1;
            continue;
        end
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

function [base_u, ok_url, url_err, is_loopback] = mda_validate_base_url(raw_url, allow_loopback)
    // Validates provider base_url strictly before cache reads or sending Authorization headers:
    // - Rejects whitespace, control chars, non-ASCII (Unicode/homoglyphs), query (?), fragment (#),
    //   userinfo (@), backslash (\), trailing dot hosts, and non-443 arbitrary ports.
    // - Remote production origin must be exact https://api.twelvedata.com (default port or :443, root path only).
    // - Loopback (127.0.0.1 / localhost with valid integer port 1..65535) is rejected unless allow_loopback == %t.
    base_u = "";
    ok_url = %f;
    url_err = "";
    is_loopback = %f;

    allow_lb = %f;
    if argn(2) >= 2 & typeof(allow_loopback) == "boolean" & size(allow_loopback, "*") == 1 then
        allow_lb = allow_loopback;
    end

    if typeof(raw_url) <> "string" | size(raw_url, "*") <> 1 then
        url_err = "Invalid market data base_url (expected string).";
        return;
    end
    if raw_url == "" then
        url_err = "Invalid market data base_url (empty).";
        return;
    end

    raw_codes = asciimat(raw_url);
    if or(raw_codes <= 32 | raw_codes >= 127) | ..
       strindex(raw_url, "?") <> [] | strindex(raw_url, "#") <> [] | ..
       strindex(raw_url, "@") <> [] | strindex(raw_url, "\") <> [] | ..
       strindex(raw_url, ";") <> [] | strindex(raw_url, """") <> [] | strindex(raw_url, "''") <> [] then
        url_err = "Invalid characters in market data base_url (whitespace, control, non-ASCII, @, ?, #, and \ are forbidden).";
        return;
    end

    ul = convstr(raw_url, "l");
    scheme_l = "";
    rest = "";
    is_https = %f;
    if length(ul) > 8 & part(ul, 1:8) == "https://" then
        is_https = %t;
        scheme_l = "https";
        rest = part(ul, 9:length(ul));
    elseif length(ul) > 7 & part(ul, 1:7) == "http://" then
        scheme_l = "http";
        rest = part(ul, 8:length(ul));
    else
        url_err = "Unsupported scheme in market data base_url (HTTPS required).";
        return;
    end

    slash_pos = strindex(rest, "/");
    if isempty(slash_pos) then
        authority = rest;
        path_part = "";
    else
        authority = part(rest, 1:slash_pos(1)-1);
        path_part = part(rest, slash_pos(1):length(rest));
    end
    if authority == "" then
        url_err = "Missing hostname in market data base_url.";
        return;
    end

    // Reject arbitrary paths (allow only empty path or single trailing "/")
    if path_part <> "" & path_part <> "/" then
        url_err = "Unexpected path in market data base_url (expected origin root only).";
        return;
    end

    // Explicit host and integer port parsing
    colon_pos = strindex(authority, ":");
    host_l = authority;
    port_str = "";
    port_num = -1;
    if ~isempty(colon_pos) then
        if size(colon_pos, "*") > 1 then
            url_err = "Invalid port syntax in market data base_url.";
            return;
        end
        host_l = part(authority, 1:colon_pos(1)-1);
        port_str = part(authority, colon_pos(1)+1:length(authority));
        if port_str == "" | length(port_str) > 5 then
            url_err = "Invalid port in market data base_url (expected digits 1-65535).";
            return;
        end
        pcodes = asciimat(port_str);
        if or(pcodes < 48 | pcodes > 57) then
            url_err = "Malformed non-numeric port in market data base_url.";
            return;
        end
        port_num = strtod(port_str);
        if isnan(port_num) | isinf(port_num) | port_num < 1 | port_num > 65535 then
            url_err = "Out-of-range port in market data base_url (expected 1-65535).";
            return;
        end
    end

    // Validate normalized ASCII host syntax and reject trailing/empty dots
    if host_l == "" | part(host_l, 1) == "." | part(host_l, length(host_l)) == "." | strindex(host_l, "..") <> [] then
        url_err = "Invalid hostname syntax in market data base_url.";
        return;
    end
    hcodes = asciimat(host_l);
    for hi = 1:size(hcodes, "*")
        c = hcodes(hi);
        is_ok_h = (c >= 97 & c <= 122) | (c >= 48 & c <= 57) | (c == 45) | (c == 46);
        if ~is_ok_h then
            url_err = "Invalid character in market data base_url hostname.";
            return;
        end
    end

    // Remote provider host allowlist
    if host_l == "api.twelvedata.com" then
        if ~is_https then
            url_err = "Insecure http:// scheme is prohibited for remote market data base_url (HTTPS required).";
            return;
        end
        if port_str <> "" & port_num <> 443 then
            url_err = "Disallowed custom port for Twelve Data API base_url (expected default HTTPS port).";
            return;
        end
        base_u = "https://api.twelvedata.com";
        ok_url = %t;
        is_loopback = %f;
        return;
    end

    // Explicit test-only loopback opt-in
    if host_l == "127.0.0.1" | host_l == "localhost" then
        is_loopback = %t;
        if ~allow_lb then
            url_err = "Loopback market data base_url is disabled by default (requires explicit allow_loopback_base_url=%t test flag).";
            return;
        end
        if port_str <> "" then
            base_u = scheme_l + "://" + host_l + ":" + string(round(port_num));
        else
            base_u = scheme_l + "://" + host_l;
        end
        ok_url = %t;
        return;
    end

    if ~is_https then
        url_err = "Insecure http:// scheme is prohibited for remote market data base_url (HTTPS required).";
    else
        url_err = "Disallowed market data base_url host (expected https://api.twelvedata.com).";
    end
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
