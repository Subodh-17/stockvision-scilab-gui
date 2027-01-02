// ============================================================================
// market_data_parser.sce -- checking an answer from the provider and turning it into price rows
// Loaded by market_data_adapter.sce; not meant to be run alone.
// ============================================================================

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
    use_lower = %f;
    if argn(2) >= 2 & lower_hex then use_lower = %t; end
    all_sym = %f;
    if argn(2) >= 3 & encode_all_sym then all_sym = %t; end
    enc = sv_url_encode_token(s, use_lower, all_sym);
endfunction


function b64 = mda_base64_encode(s)
    // Pure Scilab RFC 4648 Base64 encoder on byte values (for log redaction checks).
    b64 = sv_base64_encode(s);
endfunction


function ustr = mda_b64_to_b64url(b64)
    ustr = sv_b64_to_b64url(b64);
endfunction


function clean_msg = mda_sanitize_error(err_raw, api_key)
    // Delegates to shared sv_sanitize_error() in shared_utils.sce.
    if argn(2) >= 2 then
        clean_msg = sv_sanitize_error(err_raw, api_key);
    else
        clean_msg = sv_sanitize_error(err_raw);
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


function [state, why] = mda_last_day_state(iso_date, exch, tz, fetched_sec)
    // Was the price of iso_date a closing price when it was fetched (UTC seconds)?
    //   "closed": yes.  "open": no.  "unknown": this app cannot tell; why says the reason, and the user is told.
    // Known hours: NSE and BSE (15:30 in India), and the US exchanges listed below (16:00 in New York, with summer time).
    // shortcut: no holiday or half-day calendar. A holiday has no price row, so it needs none. After an early close the
    // day counts as open until the normal closing time. An evening session on a weekday (Diwali) is not recognised.
    state = "unknown"; why = "its date could not be read";
    [y, m, d, ok] = parse_iso_date(iso_date);
    if ~ok then return; end
    why = "the time of the fetch is not known";
    now_sec = mda_to_double(fetched_sec);
    if isnan(now_sec) | now_sec <= 0 then return; end
    day = datenum(y, m, d);
    day_sec = (day - datenum(1970, 1, 1)) * 86400;
    // True for every exchange: clocks on Earth run from 14 hours ahead of UTC to 12 hours behind it.
    if now_sec < day_sec - 14 * 3600 then state = "open"; why = ""; return; end
    if now_sec >= day_sec + 36 * 3600 then state = "closed"; why = ""; return; end

    if or(exch == ["NSE" "BSE"]) then
        own_tz = "Asia/Kolkata"; offset_h = 5.5; close_h = 15.5;
    elseif or(exch == ["NASDAQ" "NYSE" "NYSE ARCA" "CBOE" "OTC"]) then
        // US summer time: second Sunday of March to first Sunday of November
        own_tz = "America/New_York"; offset_h = -5; close_h = 16;
        dst_start = datenum(y, 3, 8) + modulo(8 - weekday(datenum(y, 3, 8)), 7);
        dst_end = datenum(y, 11, 1) + modulo(8 - weekday(datenum(y, 11, 1)), 7);
        if day >= dst_start & day < dst_end then offset_h = -4; end
    else
        why = "this app does not know the trading hours of " + exch;
        return;
    end
    if tz <> "" & tz <> own_tz then why = "the time zone " + tz + " does not belong to " + exch; return; end
    if or(weekday(day) == [1 7]) then why = "it is a weekend session with its own hours"; return; end
    why = "";
    if now_sec + offset_h * 3600 < day_sec + close_h * 3600 then state = "open"; else state = "closed"; end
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
    meta_timezone = "";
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
        // A time of day after the date is dropped. With a UTC offset ("...T18:30:00Z") the date can be another day at the
        // exchange, so such a row is counted as a bad date instead of being filed under the wrong day.
        if length(dt_str) > 10 then
            time_part = part(dt_str, 11:length(dt_str));
            if isempty(strindex(time_part, ["Z" "z" "+" "-"])) then dt_str = part(dt_str, 1:10); end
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

    // Today's bar holds the latest price, not a close, until the exchange closes. A cached reply is judged by when it was fetched.
    as_of = getdate("s");
    if isfield(res, "_cache_meta") then
        cached_sec = %nan;
        if isfield(res._cache_meta, "retrieved_sec") then cached_sec = mda_to_double(res._cache_meta.retrieved_sec); end
        if cached_sec > as_of + 60 then cached_sec = %nan; end // saved "in the future": one of the two clock readings is wrong
        as_of = cached_sec;
    end
    [day_state, why] = mda_last_day_state(dates_kept($), convstr(meta_exchange, "u"), meta_timezone, as_of);
    if day_state == "unknown" then
        warnings = [warnings; "The price of " + dates_kept($) + " may not be a closing price: " + why + "."];
    elseif day_state == "open" then
        warnings = [warnings; "Left out " + dates_kept($) + ": the normal closing time had not passed when the prices were fetched."];
        n_kept = n_kept - 1; n_dropped = n_dropped + 1;
        dates_kept = dates_kept(1:n_kept); open_kept = open_kept(1:n_kept); high_kept = high_kept(1:n_kept);
        low_kept = low_kept(1:n_kept); close_kept = close_kept(1:n_kept); volume_kept = volume_kept(1:n_kept);
        serial_kept = serial_kept(1:n_kept);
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
    if data.timezone == "" then data.timezone = "Not stated"; end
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
