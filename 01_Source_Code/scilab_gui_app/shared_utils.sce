// ============================================================================
// shared_utils.sce -- StockVision shared pure Scilab utility helpers.
//
// Centralizes number/percent formatting, credential/error redaction, and strict
// HTTPS/loopback base-URL validation shared by model_engine.sce,
// market_data_adapter.sce, and explanation_engine.sce.
//
// Headless & pure: zero GUI or network dependencies.
// Load with: exec("shared_utils.sce", -1);
// ============================================================================


// ---------------------------------------------------------------------------
// 1. Number and Percentage Formatting
// ---------------------------------------------------------------------------

function s = sv_fmt_num(val, dec, show_plus_inf)
    // Fixed-decimal number, or "n/a" for empty/NaN.
    // When show_plus_inf is %t, +Inf/-Inf render as "+Inf"/"-Inf".
    if argn(2) < 2 then dec = 2; end
    plus_inf = %f;
    if argn(2) >= 3 & typeof(show_plus_inf) == "boolean" & size(show_plus_inf, "*") == 1 then
        plus_inf = show_plus_inf;
    end
    if size(val, "*") == 0 then
        s = "n/a";
        return;
    end
    if isnan(val) then
        s = "n/a";
        return;
    end
    if isinf(val) then
        if plus_inf then
            if val > 0 then s = "+Inf"; else s = "-Inf"; end
        else
            s = string(val);
        end
        return;
    end
    s = msprintf("%." + string(dec) + "f", val);
endfunction


function s = sv_fmt_pct(val, dec)
    // Unsigned percentage (e.g. "5.00%", "-5.00%", or "n/a").
    if argn(2) < 2 then dec = 2; end
    s = sv_fmt_num(val, dec, %f);
    if s <> "n/a" then s = s + "%"; end
endfunction


function s = sv_fmt_signed_pct(val, dec)
    // Signed percentage with explicit '+' for non-negative values (e.g. "+5.00%", "-5.00%", or "n/a").
    if argn(2) < 2 then dec = 2; end
    if size(val, "*") == 0 | isnan(val) then
        s = "n/a";
        return;
    end
    s = sv_fmt_num(val, dec, %f);
    if s <> "n/a" then
        if val >= 0 then s = "+" + s; end
        s = s + "%";
    end
endfunction


// ---------------------------------------------------------------------------
// 2. String Encoding, Case-Insensitive Redaction, and Error Sanitization
// ---------------------------------------------------------------------------

function out_s = sv_trim_key_edges(s)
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


function out_s = sv_replace_ci(haystack, needle, repl)
    // Single-pass case-insensitive literal substring replacement.
    // Safe against regex metacharacters and never rescans its own replacement text.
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


function enc = sv_url_encode_token(s, lower_hex, encode_all_sym)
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


function b64 = sv_base64_encode(s)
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


function ustr = sv_b64_to_b64url(b64)
    ustr = strsubst(strsubst(strsubst(b64, "+", "-"), "/", "_"), "=", "");
endfunction


function clean_msg = sv_sanitize_error(err_raw, api_key)
    // Sanitizes error messages by masking API keys (exact & case-folded), single/double
    // percent-encoded forms, JSON-escaped slashes, padded/unpadded Base64 & Base64url across
    // all 3 byte alignments, >=8-char prefixes/suffixes, query params, and auth headers.
    if typeof(err_raw) <> "string" then
        clean_msg = string(err_raw);
    else
        clean_msg = strcat(err_raw, " ");
    end
    clean_msg = stripblanks(clean_msg);

    // 1. Mask explicit query params (raw or %3D-encoded) and auth/API-key headers case-insensitively
    try
        clean_msg = strsubst(clean_msg, "/(?i)apikey(%3d|=)[^& \t\r\n""'']+/", "apikey=***MASKED***", "r");
        clean_msg = strsubst(clean_msg, "/(?i)api_key(%3d|=)[^& \t\r\n""'']+/", "api_key=***MASKED***", "r");
        clean_msg = strsubst(clean_msg, "/(?i)(^|[?&;\s])key(%3d|=)[^& \t\r\n""'']+/", "$1key=***MASKED***", "r");
        clean_msg = strsubst(clean_msg, "/(?i)x-goog-api-key\s*[:=]\s*[^\r\n,;""''\}\]]+/", "x-goog-api-key: ***MASKED***", "r");
        clean_msg = strsubst(clean_msg, "/(?i)x-api-key\s*[:=]\s*[^\r\n,;""''\}\]]+/", "x-api-key: ***MASKED***", "r");
        clean_msg = strsubst(clean_msg, "/(?i)authorization\s*[:=]\s*[^\r\n,;""''\}\]]+/", "Authorization: ***MASKED***", "r");
        clean_msg = strsubst(clean_msg, "/(?i)bearer\s+[^& \t\r\n""'']+/", "Bearer ***MASKED***", "r");
    catch
        // In case regex engine throws on unexpected pattern
    end

    // 2. Mask raw key, case-folded, JSON-escaped, URL/double-URL encoded, Base64/Base64url, and >=8-char fragments
    if argn(2) >= 2 & typeof(api_key) == "string" & size(api_key, "*") == 1 then
        key_trimmed = sv_trim_key_edges(api_key);
        klen = length(key_trimmed);
        if klen >= 4 & convstr(key_trimmed, "l") <> "demo" then
            // Raw exact & case-insensitive (for length >= 6)
            clean_msg = strsubst(clean_msg, key_trimmed, "***MASKED_API_KEY***");
            if klen >= 6 then
                clean_msg = sv_replace_ci(clean_msg, key_trimmed, "***MASKED_API_KEY***");
            end

            // JSON-escaped slash representation (\/)
            if strindex(key_trimmed, "/") <> [] then
                clean_msg = strsubst(clean_msg, strsubst(key_trimmed, "/", "\/"), "***MASKED_API_KEY***");
            end

            // Single & double percent-encoded forms
            enc_candidates = [sv_url_encode_token(key_trimmed, %f, %f), ..
                              sv_url_encode_token(key_trimmed, %t, %f), ..
                              sv_url_encode_token(key_trimmed, %f, %t), ..
                              sv_url_encode_token(key_trimmed, %t, %t)];
            dbl_candidates = [];
            for ei = 1:size(enc_candidates, "*")
                ev = enc_candidates(ei);
                if ev <> "" then
                    dbl_candidates = [dbl_candidates, sv_url_encode_token(ev, %f, %f), sv_url_encode_token(ev, %t, %f)];
                end
            end
            for enc_var = [enc_candidates, dbl_candidates]
                if enc_var <> "" & enc_var <> key_trimmed then
                    if length(enc_var) >= 6 then
                        clean_msg = sv_replace_ci(clean_msg, enc_var, "***MASKED_API_KEY***");
                    else
                        clean_msg = strsubst(clean_msg, enc_var, "***MASKED_API_KEY***");
                    end
                end
            end

            // Base64 & Base64url across alignment 0 plus core interior triplets for offsets +1 and +2
            b64_tokens = [];
            b64_full = sv_base64_encode(key_trimmed);
            if length(b64_full) >= 4 then
                b64_tokens = [b64_tokens, b64_full, strsubst(b64_full, "=", ""), sv_b64_to_b64url(b64_full)];
            end
            for off_start = [2, 3]
                if klen - off_start + 1 >= 6 then
                    trip_bytes = 3 * floor((klen - off_start + 1) / 3);
                    if trip_bytes >= 6 then
                        core_b64 = sv_base64_encode(part(key_trimmed, off_start:(off_start + trip_bytes - 1)));
                        if length(core_b64) >= 8 then
                            b64_tokens = [b64_tokens, core_b64, sv_b64_to_b64url(core_b64)];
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
                    clean_msg = sv_replace_ci(clean_msg, pref, "***MASKED_API_KEY***");
                    suff = part(key_trimmed, (klen - flen + 1):klen);
                    clean_msg = sv_replace_ci(clean_msg, suff, "***MASKED_API_KEY***");
                end
            end
        end
    end
endfunction


// ---------------------------------------------------------------------------
// 3. Strict HTTPS / Loopback Base-URL Validation
// ---------------------------------------------------------------------------

function [base_u, ok_url, url_err, is_loopback] = sv_validate_base_url(raw_url, allowed_host, allowed_paths, allow_loopback, root_only, label, host_label)
    // Shared strict URL validator for provider endpoints:
    // - Rejects non-scalar/empty strings, whitespace, control, non-ASCII, ?, #, @, \, ;, ", ', and "..".
    // - Production origin must be exact https://<allowed_host> (default or :443) with an allowed path.
    // - When root_only is %t, non-root paths are rejected for both remote and loopback URLs.
    // - Loopback (127.0.0.1 / localhost with numeric port 1..65535) is rejected unless allow_loopback == %t.
    base_u = "";
    ok_url = %f;
    url_err = "";
    is_loopback = %f;

    allow_lb = %f;
    if argn(2) >= 4 & typeof(allow_loopback) == "boolean" & size(allow_loopback, "*") == 1 then
        allow_lb = allow_loopback;
    end
    require_root = %f;
    if argn(2) >= 5 & typeof(root_only) == "boolean" & size(root_only, "*") == 1 then
        require_root = root_only;
    end
    lbl = "base URL";
    if argn(2) >= 6 & typeof(label) == "string" & label <> "" then lbl = label; end
    hlbl = lbl;
    if argn(2) >= 7 & typeof(host_label) == "string" & host_label <> "" then hlbl = host_label; end

    if typeof(raw_url) <> "string" | size(raw_url, "*") <> 1 then
        url_err = "Invalid " + lbl + " (expected scalar string).";
        return;
    end
    if raw_url == "" then
        url_err = "Invalid " + lbl + " (empty).";
        return;
    end

    raw_codes = asciimat(raw_url);
    if or(raw_codes <= 32 | raw_codes >= 127) | ..
       strindex(raw_url, "?") <> [] | strindex(raw_url, "#") <> [] | ..
       strindex(raw_url, "@") <> [] | strindex(raw_url, "\") <> [] | ..
       strindex(raw_url, ";") <> [] | strindex(raw_url, """") <> [] | strindex(raw_url, "''") <> [] | ..
       strindex(raw_url, "..") <> [] then
        url_err = "Invalid characters in " + lbl + " (whitespace, control, non-ASCII, @, ?, #, \, and .. are forbidden).";
        return;
    end

    u_trim = raw_url;
    if ~require_root then
        while length(u_trim) > 0 & part(u_trim, length(u_trim)) == "/"
            u_trim = part(u_trim, 1:length(u_trim)-1);
        end
    end

    ul = convstr(u_trim, "l");
    scheme_l = "";
    rest = "";
    orig_rest = "";
    is_https = %f;
    if length(ul) > 8 & part(ul, 1:8) == "https://" then
        is_https = %t;
        scheme_l = "https";
        rest = part(ul, 9:length(ul));
        orig_rest = part(u_trim, 9:length(u_trim));
    elseif length(ul) > 7 & part(ul, 1:7) == "http://" then
        scheme_l = "http";
        rest = part(ul, 8:length(ul));
        orig_rest = part(u_trim, 8:length(u_trim));
    else
        url_err = "Unsupported scheme in " + lbl + " (HTTPS required).";
        return;
    end

    slash_pos = strindex(rest, "/");
    if isempty(slash_pos) then
        authority = rest;
        path_part = "";
        orig_path = "";
    else
        authority = part(rest, 1:slash_pos(1)-1);
        path_part = part(rest, slash_pos(1):length(rest));
        orig_path = part(orig_rest, slash_pos(1):length(orig_rest));
    end
    if authority == "" then
        url_err = "Missing hostname in " + lbl + ".";
        return;
    end

    if require_root & path_part <> "" & path_part <> "/" then
        url_err = "Unexpected path in " + lbl + " (expected origin root only).";
        return;
    end

    // Explicit host and integer port parsing
    colon_pos = strindex(authority, ":");
    host_l = authority;
    port_str = "";
    port_num = -1;
    if ~isempty(colon_pos) then
        if size(colon_pos, "*") > 1 then
            url_err = "Invalid port syntax in " + lbl + ".";
            return;
        end
        host_l = part(authority, 1:colon_pos(1)-1);
        port_str = part(authority, colon_pos(1)+1:length(authority));
        if port_str == "" | length(port_str) > 5 then
            url_err = "Invalid port in " + lbl + " (expected digits 1-65535).";
            return;
        end
        pcodes = asciimat(port_str);
        if or(pcodes < 48 | pcodes > 57) then
            url_err = "Malformed non-numeric port in " + lbl + ".";
            return;
        end
        port_num = strtod(port_str);
        if isnan(port_num) | isinf(port_num) | port_num < 1 | port_num > 65535 then
            url_err = "Out-of-range port in " + lbl + " (expected 1-65535).";
            return;
        end
    end

    // Strict ASCII hostname validation
    if host_l == "" | part(host_l, 1) == "." | part(host_l, length(host_l)) == "." then
        url_err = "Invalid hostname syntax in " + lbl + ".";
        return;
    end
    hcodes = asciimat(host_l);
    for hi = 1:size(hcodes, "*")
        c = hcodes(hi);
        if ~((c >= 97 & c <= 122) | (c >= 48 & c <= 57) | c == 45 | c == 46) then
            url_err = "Invalid character in " + lbl + " hostname.";
            return;
        end
    end

    // Production origin allowlist
    if host_l == allowed_host then
        if ~is_https then
            url_err = "Insecure http:// scheme is prohibited for " + lbl + " (HTTPS required).";
            return;
        end
        if port_str <> "" & port_num <> 443 then
            url_err = "Disallowed custom port for " + hlbl + " (expected default HTTPS port).";
            return;
        end
        if require_root then
            base_u = "https://" + allowed_host;
        else
            path_ok = %f;
            for pi = 1:size(allowed_paths, "*")
                if path_part == allowed_paths(pi) then
                    path_ok = %t;
                    break;
                end
            end
            if ~path_ok then
                url_err = "Unexpected path in " + lbl + " (expected " + strcat(allowed_paths, " or ") + ").";
                return;
            end
            base_u = "https://" + allowed_host + path_part;
        end
        ok_url = %t;
        is_loopback = %f;
        return;
    end

    // Explicit test-only loopback opt-in
    if host_l == "127.0.0.1" | host_l == "localhost" then
        is_loopback = %t;
        if ~allow_lb then
            url_err = "Loopback " + lbl + " is disabled by default (requires explicit allow_loopback_base_url=%t test flag).";
            return;
        end
        if require_root then
            lb_path = "";
        else
            lb_path = orig_path;
        end
        if port_str <> "" then
            base_u = scheme_l + "://" + host_l + ":" + string(round(port_num)) + lb_path;
        else
            base_u = scheme_l + "://" + host_l + lb_path;
        end
        ok_url = %t;
        return;
    end

    if ~is_https then
        url_err = "Insecure http:// scheme is prohibited for remote " + lbl + " (HTTPS required).";
    else
        url_err = "Disallowed " + lbl + " host (expected https://" + allowed_host + ").";
    end
endfunction
