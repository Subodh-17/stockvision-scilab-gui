// ============================================================================
// market_data_settings.sce -- settings, API key and saved answers
// Loaded by market_data_adapter.sce; not meant to be run alone.
// ============================================================================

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
    out_s = sv_trim_key_edges(s);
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
