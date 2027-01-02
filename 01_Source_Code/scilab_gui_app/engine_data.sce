// ============================================================================
// engine_data.sce -- reading and checking price files
// Loaded by model_engine.sce; not meant to be run alone.
// ============================================================================

// ---------------------------------------------------------------------------
// 1. CSV parsing and validation
// ---------------------------------------------------------------------------
function ok = is_valid_number_string(s)
    // Optional sign, digits, at most one '.'; no exponents or separators.
    // Digits are compared via ascii() codes: Scilab has no <,> on strings.
    s = stripblanks(s);
    ok = %f;
    if s == "" then return; end
    n = length(s);
    i = 1;
    if part(s, 1) == "+" | part(s, 1) == "-" then i = 2; end
    if i > n then return; end
    has_digit = %f; has_dot = %f;
    ZERO_CODE = ascii("0"); NINE_CODE = ascii("9");
    while i <= n
        c = part(s, i);
        c_code = ascii(c);
        if c_code >= ZERO_CODE & c_code <= NINE_CODE then
            has_digit = %t;
        elseif c == "." & ~has_dot then
            has_dot = %t;
        else
            return
        end
        i = i + 1;
    end
    ok = has_digit;
endfunction


function ok = is_valid_calendar_date(y, m, d)
    // Real calendar check, leap years included.
    days_in_month = [31 28 31 30 31 30 31 31 30 31 30 31];
    ok = %f;
    if m < 1 | m > 12 then return; end
    dim = days_in_month(m);
    if m == 2 & modulo(y, 4) == 0 & (modulo(y, 100) <> 0 | modulo(y, 400) == 0) then
        dim = 29;
    end
    ok = (d >= 1) & (d <= dim);
endfunction


function ok = is_digits_only(s)
    // Pure ASCII digits only (0-9); rejects signs and decimal points.
    s = stripblanks(s);
    ok = %f;
    n = length(s);
    if n == 0 then return; end
    ZERO_CODE = ascii("0"); NINE_CODE = ascii("9");
    for i = 1:n
        c_code = ascii(part(s, i));
        if c_code < ZERO_CODE | c_code > NINE_CODE then
            return;
        end
    end
    ok = %t;
endfunction


function days = iso_to_days(y, m, d)
    // Exact Gregorian proleptic civil-day count (days since 1970-01-01).
    yy = y;
    if m <= 2 then yy = yy - 1; end
    era = floor(yy / 400);
    yoe = yy - era * 400;
    mm = m;
    if mm > 2 then mm = mm - 3; else mm = mm + 9; end
    doy = floor((153 * mm + 2) / 5) + d - 1;
    doe = yoe * 365 + floor(yoe / 4) - floor(yoe / 100) + doy;
    days = era * 146097 + doe - 719468;
endfunction


function [y, m, d, ok] = parse_iso_date(s)
    // Strict YYYY-MM-DD; day-level ordering only, no time zones.
    y = 0; m = 0; d = 0; ok = %f;
    s = stripblanks(s);
    if length(s) <> 10 then return; end
    if part(s, 5) <> "-" | part(s, 8) <> "-" then return; end
    y_str = part(s, 1:4); m_str = part(s, 6:7); d_str = part(s, 9:10);
    if ~is_digits_only(y_str) | ~is_digits_only(m_str) | ~is_digits_only(d_str) then
        return
    end
    y = strtod(y_str); m = strtod(m_str); d = strtod(d_str);
    if ~is_valid_calendar_date(y, m, d) then
        y = 0; m = 0; d = 0; return
    end
    ok = %t;
endfunction


function fields = split_quoted_csv_line(line)
    // Fields in double quotes may hold commas; RFC 4180 doubled quotes ("") unescape to ".
    // Valid grouped numbers ("1,234.50", "1,23,456.50", "-1,234.50") lose their separators.
    fields = []; cur = ""; quoted = %f;
    n = length(line);
    pos = 1;
    while pos <= n
        ch = part(line, pos);
        if ch == """" then
            if quoted & pos < n & part(line, pos + 1) == """" then
                cur = cur + """";
                pos = pos + 1;
            else
                quoted = ~quoted;
            end
        elseif ch == "," & ~quoted then
            fields = [fields, cur]; cur = "";
        else
            cur = cur + ch;
        end
        pos = pos + 1;
    end
    fields = [fields, cur];
    for j = 1:size(fields, 2)
        sf = stripblanks(fields(j));
        if regexp(sf, "/^-?(\d{1,3}(,\d{3})+|\d{1,2}(,\d{2})*,\d{3})(\.\d+)?$/") <> [] then
            fields(j) = strsubst(sf, ",", "");
        end
    end
endfunction


function fields = split_csv_line(line)
    // Splits on commas into a 1xN string row. Two passes (count, then fill)
    // so the result is preallocated as a string matrix.
    if strindex(line, """") <> [] then
        fields = split_quoted_csv_line(line);
        return;
    end
    n = length(line);
    n_commas = 0;
    for pos = 1:n
        if part(line, pos) == "," then
            n_commas = n_commas + 1;
        end
    end
    fields = repmat("", 1, n_commas + 1);
    field_idx = 1;
    field_start = 1;
    for pos = 1:n
        if part(line, pos) == "," then
            fields(field_idx) = part(line, field_start:pos-1);
            field_idx = field_idx + 1;
            field_start = pos + 1;
        end
    end
    fields(field_idx) = part(line, field_start:n);
endfunction


function data = load_dataset_impl(csv_path)
    // Loads Date,Open,High,Low,Close,Volume. Returns a struct: dates, open,
    // high, low, close, volume, n, warnings, quality.
    // Fatal problems (header, no/too few usable rows, duplicate dates) call
    // error(); fixable ones (bad rows, unsorted file) are cleaned and
    // reported in data.warnings. The file is read with mgetl + manual split
    // (not csvRead) so every field stays a plain string until validated.
    MIN_ROWS_LOAD = 30;

    if ~isfile(csv_path) then
        error("CSV error: file not found -- [" + csv_path + "].");
    end

    all_lines = mgetl(csv_path);
    if size(all_lines, 1) == 0 then
        error("CSV error: [" + csv_path + "] is empty.");
    end

    // Strip a trailing CR left by Windows line endings.
    CR = ascii(13);
    for i = 1:size(all_lines, 1)
        li = all_lines(i);
        if length(li) > 0 then
            if part(li, length(li)) == CR then
                all_lines(i) = part(li, 1:length(li)-1);
            end
        end
    end

    // Drop trailing blank lines (guarded so all_lines($) is never read when empty).
    trimming = %t;
    while trimming
        n_ll = size(all_lines, 1);
        if n_ll == 0 then
            trimming = %f;
        elseif stripblanks(all_lines(n_ll)) == "" then
            all_lines = all_lines(1:n_ll-1);
        else
            trimming = %f;
        end
    end

    if size(all_lines, 1) < 2 then
        error("CSV error: [" + csv_path + "] has no data rows (only a header, or is empty).");
    end

    // Strip optional UTF-8 BOM from the header line if present (e.g. Excel UTF-8 CSV).
    UTF8_BOM = ascii([239 187 191]);
    if length(all_lines(1)) >= 3 & part(all_lines(1), 1:3) == UTF8_BOM then
        all_lines(1) = part(all_lines(1), 4:length(all_lines(1)));
    end

    expected = ["Date", "Open", "High", "Low", "Close", "Volume"];
    header_fields = split_csv_line(all_lines(1));
    if size(header_fields, 2) <> 6 then
        error("CSV error: expected exactly 6 columns (Date,Open,High,Low,Close,Volume), " + ..
              "found " + string(size(header_fields, 2)) + " in [" + csv_path + "].");
    end
    for j = 1:6
        if convstr(stripblanks(header_fields(j)), "l") <> convstr(expected(j), "l") then
            error("CSV error: column " + string(j) + " is labeled [" + header_fields(j) + ..
                  "], expected [" + expected(j) + "]. Columns must appear in the order " + ..
                  "Date,Open,High,Low,Close,Volume.");
        end
    end

    n_raw = size(all_lines, 1) - 1;
    warnings = repmat("", 0, 1);
    n_bad_numeric = 0; n_bad_date = 0; n_bad_ohlc = 0; n_bad_volume = 0; n_blank = 0;
    n_bad_fieldcount = 0;

    // Preallocated Nx1 columns, filled by counter k and truncated below.
    dates_kept = repmat("", n_raw, 1);
    open_kept = zeros(n_raw, 1); high_kept = zeros(n_raw, 1); low_kept = zeros(n_raw, 1);
    close_kept = zeros(n_raw, 1); volume_kept = zeros(n_raw, 1); serial_kept = zeros(n_raw, 1);
    k = 0;

    EPS = 1e-6;
    for i = 1:n_raw
        line_i = all_lines(i + 1);
        if stripblanks(line_i) == "" then
            n_blank = n_blank + 1;
            continue
        end

        row = split_csv_line(line_i);
        if size(row, 2) <> 6 then
            n_bad_fieldcount = n_bad_fieldcount + 1;
            continue
        end
        if and(stripblanks(row) == "") then
            n_blank = n_blank + 1;
            continue
        end

        [y, m, d, date_ok] = parse_iso_date(row(1));
        if ~date_ok then
            n_bad_date = n_bad_date + 1;
            continue
        end

        nums_ok = is_valid_number_string(row(2)) & is_valid_number_string(row(3)) & ..
                  is_valid_number_string(row(4)) & is_valid_number_string(row(5)) & ..
                  is_valid_number_string(row(6));
        if ~nums_ok then
            n_bad_numeric = n_bad_numeric + 1;
            continue
        end

        o = strtod(row(2)); h = strtod(row(3)); l = strtod(row(4));
        c = strtod(row(5)); v = strtod(row(6));

        if v < 0 then
            n_bad_volume = n_bad_volume + 1;
            continue
        end

        // Daily bar sanity: Low <= {Open, Close} <= High, all prices > 0.
        if l <= 0 | h <= 0 | o <= 0 | c <= 0 | h < l - EPS | o < l - EPS | ..
           o > h + EPS | c < l - EPS | c > h + EPS then
            n_bad_ohlc = n_bad_ohlc + 1;
            continue
        end

        k = k + 1;
        dates_kept(k) = stripblanks(row(1));
        open_kept(k) = o; high_kept(k) = h; low_kept(k) = l;
        close_kept(k) = c; volume_kept(k) = v;
        serial_kept(k) = iso_to_days(y, m, d);   // exact Gregorian day index
    end

    n_kept = k;
    if n_kept == 0 then
        error("CSV error: no usable rows survived validation in [" + csv_path + "] -- " + ..
              "check the file has valid YYYY-MM-DD dates, numeric OHLCV values, " + ..
              "and High >= Low.");
    end

    dates_kept = dates_kept(1:n_kept); open_kept = open_kept(1:n_kept);
    high_kept = high_kept(1:n_kept); low_kept = low_kept(1:n_kept);
    close_kept = close_kept(1:n_kept); volume_kept = volume_kept(1:n_kept);
    serial_kept = serial_kept(1:n_kept);

    n_dropped = n_raw - n_kept;
    if n_dropped > 0 then
        detail = "";
        if n_blank > 0 then detail = detail + string(n_blank) + " blank, "; end
        if n_bad_fieldcount > 0 then detail = detail + string(n_bad_fieldcount) + " wrong field count, "; end
        if n_bad_date > 0 then detail = detail + string(n_bad_date) + " bad/malformed date, "; end
        if n_bad_numeric > 0 then detail = detail + string(n_bad_numeric) + " non-numeric OHLCV, "; end
        if n_bad_volume > 0 then detail = detail + string(n_bad_volume) + " negative volume, "; end
        if n_bad_ohlc > 0 then detail = detail + string(n_bad_ohlc) + " impossible OHLC (e.g. Low>High), "; end
        detail = part(detail, 1:length(detail)-2);
        warnings = [warnings; "Dropped " + string(n_dropped) + " of " + string(n_raw) + ..
                    " rows (" + detail + ")."];
    end

    // Duplicate dates cannot be repaired safely: fatal.
    [sorted_serial, sort_idx] = gsort(serial_kept, "g", "i");
    for i = 2:n_kept
        if sorted_serial(i) == sorted_serial(i-1) then
            error("CSV error: duplicate date [" + dates_kept(sort_idx(i)) + "] found in [" + ..
                  csv_path + "]. Every row must have a unique date.");
        end
    end

    // Unsorted files are sorted ascending (e.g. newest-first exports).
    was_sorted = %t;
    for i = 1:n_kept
        if sort_idx(i) <> i then was_sorted = %f; end
    end
    if ~was_sorted then
        dates_kept = dates_kept(sort_idx); open_kept = open_kept(sort_idx);
        high_kept = high_kept(sort_idx); low_kept = low_kept(sort_idx);
        close_kept = close_kept(sort_idx); volume_kept = volume_kept(sort_idx);
        serial_kept = sorted_serial;
        warnings = [warnings; "Rows were not in ascending chronological order -- " + ..
                    "automatically sorted by date."];
    end

    if n_kept < MIN_ROWS_LOAD then
        error("CSV error: only " + string(n_kept) + " usable rows in [" + csv_path + ..
              "] -- need at least " + string(MIN_ROWS_LOAD) + " for the models to fit " + ..
              "reliably. Load a longer dataset.");
    end

    // Anomaly inspection on validated data: flag suspicious price swings or gaps
    // without dropping valid records.
    n_price_jumps = 0; n_zero_vol = 0; n_gaps = 0;
    for i = 2:n_kept
        ret_1d = abs(close_kept(i) - close_kept(i-1)) / close_kept(i-1);
        if ret_1d > 0.50 then
            n_price_jumps = n_price_jumps + 1;
        end
        if serial_kept(i) - serial_kept(i-1) > 14 then
            n_gaps = n_gaps + 1;
        end
    end
    n_zero_vol = sum(volume_kept == 0);
    n_anomalies = n_price_jumps + n_zero_vol + n_gaps;
    if n_price_jumps > 0 then
        warnings = [warnings; string(n_price_jumps) + " extreme daily return jump(s) (>50% anomaly threshold) detected."];
    end
    if n_zero_vol > 0 then
        warnings = [warnings; string(n_zero_vol) + " bar(s) with volume is 0 detected."];
    end
    if n_gaps > 0 then
        warnings = [warnings; string(n_gaps) + " date gap(s) (>14 days) detected."];
    end

    data = struct();
    data.dates = dates_kept; data.open = open_kept; data.high = high_kept;
    data.low = low_kept; data.close = close_kept; data.volume = volume_kept;
    data.n = n_kept;
    data.warnings = warnings;

    // Counters behind the GUI's Data Quality panel (raw-file view).
    q = struct();
    q.raw_rows = n_raw;
    q.rows = n_kept;
    q.dropped = n_dropped;
    q.missing = n_blank + n_bad_fieldcount + n_bad_numeric;
    q.bad_dates = n_bad_date;
    q.invalid_ohlc = n_bad_ohlc + n_bad_volume;
    q.duplicates = 0;                 // duplicates are fatal above
    q.was_chronological = was_sorted;
    q.date_first = dates_kept(1);
    q.date_last = dates_kept($);
    q.anomalies_detected = n_anomalies;
    q.price_jumps = n_price_jumps;
    q.zero_volume_bars = n_zero_vol;
    q.date_gaps = n_gaps;
    data.quality = q;
endfunction


function data = load_dataset(csv_path)
    // Wraps load_dataset_impl so unexpected internal errors still name the
    // file; its own validation errors pass through with that context added.
    try
        data = load_dataset_impl(csv_path);
    catch
        underlying = lasterror();
        error("CSV error: failed to load [" + csv_path + "] -- " + underlying + ..
              " -- if this message does not look like one of the load_dataset_impl " + ..
              "validation errors, it is an unexpected internal error; please " + ..
              "report the exact text above.");
    end
endfunction


function d = slice_data(data, k)
    // First k rows only. Used by walk-forward so fold models cannot see
    // anything after the fold's end (structural no-future guarantee).
    d = struct();
    d.dates = data.dates(1:k); d.open = data.open(1:k); d.high = data.high(1:k);
    d.low = data.low(1:k); d.close = data.close(1:k); d.volume = data.volume(1:k);
    d.n = k; d.warnings = data.warnings;
    if isfield(data, "quality") then d.quality = data.quality; end
endfunction


function dq = data_quality_summary(data, split_ratio)
    // Dataset-level quality numbers; train/test rows use the common split
    // (split_cal = round(n*ratio) calendar rows before the test window).
    q = data.quality;
    dq = struct();
    dq.rows = data.n;
    dq.date_first = q.date_first; dq.date_last = q.date_last;
    dq.missing_dropped = q.missing;
    dq.missing_remaining = sum(isnan(data.close)) + sum(isnan(data.open)) + ..
                           sum(isnan(data.high)) + sum(isnan(data.low)) + sum(isnan(data.volume));
    dq.duplicates = q.duplicates;
    dq.chronological = q.was_chronological;   // source file order (loader always sorts)
    dq.bad_dates = q.bad_dates;
    dq.invalid_ohlc = q.invalid_ohlc;
    dq.dropped = q.dropped; dq.raw_rows = q.raw_rows;
    dq.split_ratio = split_ratio;
    dq.train_rows = round(data.n * split_ratio);
    dq.test_rows = data.n - dq.train_rows;
    if isfield(q, "anomalies_detected") then
        dq.anomalies_detected = q.anomalies_detected;
        dq.price_jumps = q.price_jumps;
        dq.zero_volume_bars = q.zero_volume_bars;
        dq.date_gaps = q.date_gaps;
    else
        dq.anomalies_detected = 0;
        dq.price_jumps = 0;
        dq.zero_volume_bars = 0;
        dq.date_gaps = 0;
    end
    if dq.train_rows >= 1 & dq.train_rows <= data.n then
        dq.train_last = data.dates(dq.train_rows);
    else
        dq.train_last = "n/a";
    end
    if dq.test_rows >= 1 then
        dq.test_first = data.dates(dq.train_rows + 1);
    else
        dq.test_first = "n/a";
    end

    // Provider provenance metadata (for real market feeds or synthetic benchmarks)
    if isfield(data, "provider") then
        dq.provider = data.provider;
        dq.symbol = data.symbol;
        dq.exchange = data.exchange;
        dq.currency = data.currency;
        dq.timezone = data.timezone;
        dq.data_freshness = data.data_freshness;
        dq.retrieval_time = data.retrieval_time;
        if isfield(data, "cache_access_time") then
            dq.cache_access_time = data.cache_access_time;
        else
            dq.cache_access_time = "N/A";
        end
        dq.attribution = data.attribution;
        dq.source_mode = data.source_mode;
    else
        dq.provider = "Synthetic (Offline)";
        dq.symbol = "SYNTH";
        dq.exchange = "Simulation";
        dq.currency = "USD";
        dq.timezone = "UTC";
        dq.data_freshness = "Offline Synthetic Benchmark";
        dq.retrieval_time = "N/A (Prepackaged)";
        dq.cache_access_time = "N/A";
        dq.attribution = "StockVision Synthetic Reference Benchmark";
        dq.source_mode = "SYNTHETIC";
    end
endfunction


function data = mark_user_csv(data)
    // Source details for a CSV the user loaded. The file states no symbol,
    // exchange or currency, so none is claimed. The file name is left out
    // because these details go to Google when the optional AI mode is on.
    data.provider = "File you loaded";
    data.symbol = "Your CSV";
    data.exchange = "unknown exchange";
    data.currency = "unknown currency";
    data.timezone = "unknown time zone";
    data.data_freshness = "As supplied in the file";
    data.retrieval_time = "N/A (Local file)";
    data.attribution = "Your own file, not checked against a market source";
    data.source_mode = "USER_CSV";
endfunction
