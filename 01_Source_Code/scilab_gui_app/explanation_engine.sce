// ============================================================================
// explanation_engine.sce -- StockVision AI Explanation Assistant & Forecast Intelligence
//
// Pure Scilab quantitative intelligence layer that converts computed forecasts,
// model comparisons, evaluation metrics, prediction intervals, and data-quality
// metadata into rigorous, evidence-grounded natural-language briefings.
//
// Operating Modes:
//   - Mode A (Required): Fully deterministic, offline mathematical explanation engine.
//     Works with zero internet connection and zero API keys. 100% reproducible.
//   - Mode B (Optional): Evidence-grounded natural language briefing via Google Gemini API.
//     Strictly bounded by computed snapshot facts with automatic fallback to Mode A.
//
// Headless & pure: No GUI dependencies. Can be tested standalone or invoked
// from gui_app.sce callbacks.
//
// Load with: exec("explanation_engine.sce", -1);
// ============================================================================

global EE_SCRIPT_DIR;
try
    EE_SCRIPT_DIR = get_absolute_file_path("explanation_engine.sce");
catch
    if ~exists("EE_SCRIPT_DIR") then EE_SCRIPT_DIR = ""; end
end


// Ensure shared_utils.sce is available when explanation_engine.sce is loaded standalone
if ~exists("sv_validate_base_url") then
    try
        if typeof(EE_SCRIPT_DIR) == "string" & EE_SCRIPT_DIR <> "" & isfile(EE_SCRIPT_DIR + "shared_utils.sce") then
            exec(EE_SCRIPT_DIR + "shared_utils.sce", -1);
        elseif isfile(pwd() + filesep() + "shared_utils.sce") then
            exec(pwd() + filesep() + "shared_utils.sce", -1);
        end
    catch
        disp("shared_utils.sce could not be loaded: " + strcat(lasterror(), " "));
    end
end


// ---------------------------------------------------------------------------
// 1. Path and Directory Helpers
// ---------------------------------------------------------------------------

function p = ee_engine_dir()
    // Returns the directory containing this script.
    global EE_SCRIPT_DIR APP_DIR;
    if exists("EE_SCRIPT_DIR") & EE_SCRIPT_DIR <> "" & isdir(EE_SCRIPT_DIR) then
        p = EE_SCRIPT_DIR;
        return;
    end
    if exists("APP_DIR") & APP_DIR <> "" & isdir(APP_DIR) then
        p = APP_DIR;
        return;
    end
    try
        p = get_absolute_file_path("explanation_engine.sce");
        EE_SCRIPT_DIR = p;
        return;
    catch
        cand = pwd() + filesep();
        if isfile(cand + "explanation_engine.sce") then
            p = cand;
            return;
        end
        if isdir(cand + "01_Source_Code" + filesep() + "scilab_gui_app") then
            p = cand + "01_Source_Code" + filesep() + "scilab_gui_app" + filesep();
            return;
        end
        p = cand;
    end
endfunction


function p = ee_project_root()
    // Locates the project root (contains config/ or 01_Source_Code/).
    edir = ee_engine_dir();
    // 1. Check 2 levels up from engine dir
    cand = edir + ".." + filesep() + ".." + filesep();
    if isdir(cand + "config") | isdir(cand + "01_Source_Code") then
        p = cand;
        return;
    end
    // 2. Check 1 level up from engine dir
    cand = edir + ".." + filesep();
    if isdir(cand + "config") | isdir(cand + "01_Source_Code") then
        p = cand;
        return;
    end
    // 3. Engine dir itself
    if isdir(edir + "config") then
        p = edir;
        return;
    end
    // 4. Check pwd()
    cand = pwd() + filesep();
    if isdir(cand + "config") | isdir(cand + "01_Source_Code") then
        p = cand;
        return;
    end
    // 5. Check 2 levels up from pwd()
    cand = pwd() + filesep() + ".." + filesep() + ".." + filesep();
    if isdir(cand + "config") | isdir(cand + "01_Source_Code") then
        p = cand;
        return;
    end
    p = edir;
endfunction


// ---------------------------------------------------------------------------
// 2. Configuration Management & Credential Security
// ---------------------------------------------------------------------------

function cfg = ee_default_config()
    cfg = struct();
    cfg.provider = "gemini";
    cfg.api_key = "";
    cfg.model = "gemini-3.5-flash-lite";
    cfg.timeout_seconds = 15;
    cfg.temperature = 0.2;
    cfg.max_output_tokens = 1000;
    cfg.attribution = "Natural language explanation powered by Google Gemini API";
    cfg.base_url = "https://generativelanguage.googleapis.com/v1beta/models";
    cfg.allow_loopback_base_url = %f;
    cfg.mock_response_file = "";
endfunction


function cfg = ee_load_config(custom_path)
    // Loads configuration from config/ai_config.json or environment variables.
    // Environment variables (STOCKVISION_AI_KEY, GEMINI_API_KEY) take highest precedence.
    cfg = ee_default_config();

    config_path = "";
    if argn(2) >= 1 & custom_path <> "" then
        if isfile(custom_path) then config_path = custom_path; end
    end
    if config_path == "" then
        root = ee_project_root();
        cand1 = root + "config" + filesep() + "ai_config.json";
        cand2 = root + "config" + filesep() + "ai_config.json.example";
        if isfile(cand1) then
            config_path = cand1;
        elseif isfile(cand2) then
            config_path = cand2;
        end
    end

    if config_path <> "" & isfile(config_path) then
        try
            lines = mgetl(config_path);
            raw = strcat(lines, "");
            parsed = fromJSON(raw);
            if isfield(parsed, "provider") & typeof(parsed.provider) == "string" then cfg.provider = parsed.provider; end
            if isfield(parsed, "api_key") & typeof(parsed.api_key) == "string" & size(parsed.api_key, "*") == 1 then
                raw_k = stripblanks(parsed.api_key);
                if length(raw_k) >= 2 then
                    if (part(raw_k, 1) == """" & part(raw_k, length(raw_k)) == """") | ..
                       (part(raw_k, 1) == "''" & part(raw_k, length(raw_k)) == "''") then
                        raw_k = stripblanks(part(raw_k, 2:length(raw_k)-1));
                    end
                end
                if raw_k <> "" & raw_k <> "YOUR_GEMINI_API_KEY_HERE" then
                    cfg.api_key = raw_k;
                end
            end
            if isfield(parsed, "model") then cfg.model = parsed.model; end
            if isfield(parsed, "timeout_seconds") then cfg.timeout_seconds = parsed.timeout_seconds; end
            if isfield(parsed, "temperature") then cfg.temperature = parsed.temperature; end
            if isfield(parsed, "max_output_tokens") then cfg.max_output_tokens = parsed.max_output_tokens; end
            if isfield(parsed, "attribution") then cfg.attribution = parsed.attribution; end
            if isfield(parsed, "base_url") then cfg.base_url = parsed.base_url; end
        catch
            // Fall back to defaults on corrupt config file
        end
    end

    // Environment variables override file config for security
    env_key = stripblanks(getenv("STOCKVISION_AI_KEY", ""));
    if env_key == "" then
        env_key = stripblanks(getenv("GEMINI_API_KEY", ""));
    end
    if length(env_key) >= 2 then
        if (part(env_key, 1) == """" & part(env_key, length(env_key)) == """") | ..
           (part(env_key, 1) == "''" & part(env_key, length(env_key)) == "''") then
            env_key = stripblanks(part(env_key, 2:length(env_key)-1));
        end
    end
    if env_key <> "" & env_key <> "YOUR_GEMINI_API_KEY_HERE" then
        cfg.api_key = env_key;
    end
endfunction


function out = ee_mask_ci(msg, needle)
    // Case-insensitive single-pass masking via shared sv_replace_ci().
    out = sv_replace_ci(msg, needle, "***MASKED_API_KEY***");
endfunction


function clean_msg = ee_sanitize_error(err_raw, api_key)
    // Delegates to shared sv_sanitize_error() in shared_utils.sce.
    if argn(2) >= 2 then
        clean_msg = sv_sanitize_error(err_raw, api_key);
    else
        clean_msg = sv_sanitize_error(err_raw);
    end
endfunction


function clean_line = ee_sanitize_reply(reply_raw, api_key)
    // Masks only the actual API key (and explicit auth headers) in a successful AI reply,
    // preserving ordinary prose (e.g. "monkey=3") and leading indentation.
    if typeof(reply_raw) <> "string" then
        clean_line = string(reply_raw);
    else
        clean_line = strcat(reply_raw, " ");
    end
    try
        clean_line = strsubst(clean_line, "/[xX]-[gG][oO][oO][gG]-[aA][pP][iI]-[kK][eE][yY]\s*[:=]\s*[^\r\n,;""''\}\]]+/", "x-goog-api-key: ***MASKED***", "r");
        clean_line = strsubst(clean_line, "/[aA][uU][tT][hH][oO][rR][iI][zZ][aA][tT][iI][oO][n]\s*[:=]\s*[^\r\n,;""''\}\]]+/", "Authorization: ***MASKED***", "r");
    catch
        disp("The reply was not searched for header names: " + strcat(lasterror(), " "));  // the key itself is still masked below
    end
    if argn(2) >= 2 & typeof(api_key) == "string" & size(api_key, "*") == 1 then
        key_trimmed = stripblanks(api_key);
        klen = length(key_trimmed);
        if klen >= 4 & convstr(key_trimmed, "l") <> "demo" then
            if klen >= 6 then
                clean_line = ee_mask_ci(clean_line, key_trimmed);
            else
                clean_line = strsubst(clean_line, key_trimmed, "***MASKED_API_KEY***");
            end
            if strindex(key_trimmed, "/") <> [] then
                clean_line = strsubst(clean_line, strsubst(key_trimmed, "/", "\/"), "***MASKED_API_KEY***");
            end
            enc_key = strsubst(strsubst(strsubst(strsubst(strsubst(key_trimmed, "%", "%25"), "+", "%2B"), "/", "%2F"), "=", "%3D"), "-", "%2D");
            if enc_key <> key_trimmed then
                clean_line = ee_mask_ci(clean_line, enc_key);
            end
            if klen >= 8 then
                for flen = min(klen - 1, 64):-1:8
                    clean_line = ee_mask_ci(clean_line, part(key_trimmed, 1:flen));
                    clean_line = ee_mask_ci(clean_line, part(key_trimmed, klen-flen+1:klen));
                end
            end
        end
    end
endfunction


_ee_dir = EE_SCRIPT_DIR;
if _ee_dir == "" then _ee_dir = pwd() + filesep(); end
exec(_ee_dir + "explanation_snapshot.sce", -1);
exec(_ee_dir + "explanation_offline.sce", -1);
clear _ee_dir;
// ---------------------------------------------------------------------------
// 5. Prompt Construction for Evidence-Grounded AI (Mode B)
// ---------------------------------------------------------------------------

function prompt = ee_build_grounding_prompt(snap)
    // Converts the quantitative snapshot into an evidence-grounded prompt
    // that forbids hallucination and constrains the LLM to supplied facts only.
    if ~snap.interval_calibrated then
        band_prompt = "Active Model Rough Range (too few test days to calibrate, NOT a 95% prediction interval)";
    else
        band_prompt = "Active Model 95% Range (measured: " + snap.interval_check + ")";
    end
    p = [ ..
        "You are the StockVision quantitative explanation assistant. Explain the following computed statistical forecast snapshot."; ..
        "CRITICAL CONSTRAINTS & GROUNDING RULES:"; ..
        "1. Use ONLY the facts and computed metrics provided in the JSON snapshot below."; ..
        "2. Do NOT invent stock prices, corporate news, dates, historical events, or financial metrics."; ..
        "3. Explicitly state when a metric or prediction interval is missing or degenerate."; ..
        "4. NEVER promise or guarantee financial returns. Frame all forecasts strictly as statistical estimates."; ..
        "5. NEVER give direct investment or trading directives (e.g. do NOT say: You must buy this stock)."; ..
        "6. Emphasize that models are statistical approximations and past backtest performance does not guarantee future results."; ..
        ""; ..
        "FACTUAL COMPUTED SNAPSHOT:"; ..
        "Asset Symbol: " + snap.symbol; ..
        "Exchange: " + snap.exchange; ..
        "Currency: " + snap.currency; ..
        "Data Provider: " + snap.provider; ..
        "Data Freshness: " + snap.freshness; ..
        "Historical Bars: " + string(snap.total_bars); ..
        "Date Range: " + snap.date_first + " to " + snap.date_last; ..
        "Latest Observed Close: " + ee_fmt_num(snap.last_close, 2) + " " + snap.currency; ..
        "Forecast Horizon: " + snap.forecast_horizon; ..
        "Active Model: " + snap.active_model_name; ..
        "Active Model Forecast: " + ee_fmt_num(snap.active_next_price, 2) + " (" + ee_fmt_pct(snap.active_pct_change, 2) + ")"; ..
        "Active Model Signal: " + snap.active_signal; ..
        band_prompt + ": [" + ee_fmt_num(snap.active_ci_lo, 2) + " - " + ee_fmt_num(snap.active_ci_hi, 2) + "] (Valid: " + string(snap.has_valid_ci) + ")"; ..
        "Active Model Test RMSE: " + ee_fmt_num(snap.test_rmse, 3); ..
        "Active Model Test MAE: " + ee_fmt_num(snap.test_mae, 3); ..
        "Active Model Theil U2 vs Naive: " + ee_fmt_num(snap.theil_u2_vs_naive, 4); ..
        "Directional Accuracy: " + ee_fmt_num(snap.dir_acc, 1) + "%"; ..
        "Consensus Outlook: " + snap.directional_consensus; ..
        "Model Disagreement Spread: " + ee_fmt_num(snap.spread_abs, 2) + " " + snap.currency + " (" + ee_fmt_num(snap.spread_pct, 2) + "%)"; ..
        "Naive Beats All Models: " + string(snap.naive_beats_all); ..
        "Data Anomalies Detected: " + string(snap.anomalies_detected); ..
        ""; ..
        "Please provide a structured, professional 5-paragraph briefing:"; ..
        "Paragraph 1: Executive Forecast & Horizon Summary"; ..
        "Paragraph 2: Model Disagreement & Consensus Spread"; ..
        "Paragraph 3: Validation & Theil U Interpretation"; ..
        "Paragraph 4: Uncertainty, Prediction Intervals & Data Quality"; ..
        "Paragraph 5: Methodological Warnings & Limitations (No Guarantees)"];

    prompt = strcat(p, ascii(10));
endfunction


// ---------------------------------------------------------------------------
// 6. Mode B: Optional AI-Generated Explanation (Google Gemini API)
// ---------------------------------------------------------------------------

function [base_u, ok_url, url_err, is_loopback] = ee_validate_base_url(raw_url, allow_loopback)
    // Delegates to shared sv_validate_base_url() in shared_utils.sce.
    allow_lb = %f;
    if argn(2) >= 2 then allow_lb = allow_loopback; end
    [base_u, ok_url, url_err, is_loopback] = sv_validate_base_url( ..
        raw_url, "generativelanguage.googleapis.com", ["/v1beta/models", "/v1/models"], allow_lb, %f, ..
        "AI provider base URL", "Gemini AI provider base URL");
endfunction


function [resp_val, http_code] = ee_http_post_json(endpoint_url, headers_vec, json_payload, timeout_sec)
    // Executes in-process HTTPS/HTTP POST via Scilab's native libcurl gateway.
    // Never invokes external shell binaries, never places credentials in URLs or process argv,
    // and never writes request payloads or responses to temporary files.
    if exists("http_post") == 0 then
        error("Native Scilab http_post transport is unavailable in this runtime.");
    end
    [resp_val, http_code] = http_post(endpoint_url, json_payload, headers=headers_vec, timeout=timeout_sec, follow=%f, verbose=%f);
endfunction


function [lines, status_msg, used_mode] = ee_generate_ai_explanation(snap, cfg)
    // Generates an explanation using Google Gemini API when configured,
    // with strict JSON payload construction, header-based authentication (x-goog-api-key),
    // zero process-argument / URL-query / TMPDIR credential exposure, and graceful
    // automatic fallback to Mode A if offline, keyless, rate-limited, or network fails.

    lines = [];
    status_msg = "";
    used_mode = "OFFLINE_DETERMINISTIC";

    // 1. Check if mock fixture is provided (for offline automated testing)
    if isfield(cfg, "mock_response_file") & cfg.mock_response_file <> "" then
        if isfile(cfg.mock_response_file) then
            try
                m_lines = mgetl(cfg.mock_response_file);
                m_raw = strcat(m_lines, "");
                m_json = fromJSON(m_raw);
                text_out = strsubst(m_json.candidates(1).content.parts(1).text, ascii(13), "");
                // Parse lines
                text_lines = strsplit(text_out, ascii(10));
                lines = [ ..
                    "================================================================================"; ..
                    "  FORECAST EXPLANATION"; ..
                    "  Mode: Evidence-Grounded AI Assistant (Google Gemini API — Mock Fixture)"; ..
                    "  Recorded reply used by the tests, not a live answer. Does not constitute financial or investment advice."; ..
                    "================================================================================"; ..
                    ""; ..
                    text_lines; ..
                    ""; ..
                    "================================================================================"];
                status_msg = "SUCCESS_AI_MOCK";
                used_mode = "AI_GEMINI_MOCK";
                return;
            catch
                // If mock fails to parse, proceed to fallback
            end
        end
    end

    // 2. Validate API key and transport configuration
    api_key_str = "";
    if isfield(cfg, "api_key") & typeof(cfg.api_key) == "string" & size(cfg.api_key, "*") == 1 then
        api_key_str = stripblanks(cfg.api_key);
    end
    if api_key_str == "" | api_key_str == "YOUR_GEMINI_API_KEY_HERE" | cfg.provider == "offline" then
        lines = ee_generate_offline_explanation(snap);
        status_msg = "OFFLINE_MODE (No AI API key configured)";
        used_mode = "OFFLINE_DETERMINISTIC";
        return;
    end

    ai_success = %f;
    fail_reason = "";
    resp_text = "";

    // Reject header-injection / malformed configuration before issuing any transport call
    key_codes = ascii(api_key_str);
    valid_cfg = %t;
    if or(key_codes < 32) | or(key_codes == 127) then
        fail_reason = "Invalid AI API key format (control characters rejected)";
        valid_cfg = %f;
    end

    base_u = "";
    model_u = "";
    if valid_cfg then
        allow_lb_ee = %f;
        if isfield(cfg, "allow_loopback_base_url") & typeof(cfg.allow_loopback_base_url) == "boolean" & size(cfg.allow_loopback_base_url, "*") == 1 then
            allow_lb_ee = cfg.allow_loopback_base_url;
        end
        [base_u, ok_ee_url, ee_url_err, ee_is_lb] = ee_validate_base_url(cfg.base_url, allow_lb_ee);
        if ~ok_ee_url then
            fail_reason = ee_url_err;
            valid_cfg = %f;
        elseif typeof(cfg.model) <> "string" | size(cfg.model, "*") <> 1 then
            fail_reason = "Invalid AI provider model configuration";
            valid_cfg = %f;
        else
            model_u = stripblanks(cfg.model);
            if model_u == "" then
                fail_reason = "Invalid AI provider base URL or model name";
                valid_cfg = %f;
            else
                m_codes = asciimat(model_u);
                if or(m_codes <= 32 | m_codes >= 127) | strindex(model_u, "?") <> [] | strindex(model_u, "#") <> [] | ..
                   strindex(model_u, "@") <> [] | strindex(model_u, "\") <> [] | strindex(model_u, "..") <> [] | strindex(model_u, "/") <> [] then
                    fail_reason = "Invalid characters in AI model configuration";
                    valid_cfg = %f;
                end
            end
        end
    end

    timeout_sec = 15;
    if isfield(cfg, "timeout_seconds") & typeof(cfg.timeout_seconds) == "constant" & size(cfg.timeout_seconds, "*") == 1 then
        if ~isnan(cfg.timeout_seconds) & ~isinf(cfg.timeout_seconds) & cfg.timeout_seconds > 0 then
            timeout_sec = min(120, max(1, cfg.timeout_seconds));
        end
    end

    if valid_cfg then
        // 3. Construct prompt & Gemini JSON payload strictly in memory (zero TMPDIR files)
        prompt_text = ee_build_grounding_prompt(snap);
        req_struct = struct();
        part_struct = struct("text", prompt_text);
        content_struct = struct("parts", list(part_struct));
        req_struct.contents = list(content_struct);
        req_struct.generationConfig = struct("temperature", cfg.temperature, "maxOutputTokens", cfg.max_output_tokens);
        json_payload = toJSON(req_struct);

        // Endpoint URL contains ZERO query parameters or credentials
        endpoint_url = base_u + "/" + model_u + ":generateContent";
        headers_vec = ["Content-Type: application/json", "x-goog-api-key: " + api_key_str];

        resp_val = [];
        http_code_num = -1;
        net_ok = %f;
        try
            [resp_val, http_code_num] = ee_http_post_json(endpoint_url, headers_vec, json_payload, timeout_sec);
            net_ok = %t;
        catch
            raw_net_err = lasterror();
            net_err = ee_sanitize_error(raw_net_err, api_key_str);
            if strindex(convstr(net_err, "l"), "timed out") <> [] | strindex(convstr(net_err, "l"), "timeout") <> [] then
                fail_reason = "Network timeout exceeded (" + string(timeout_sec) + "s): " + net_err;
            else
                fail_reason = "Network request failed (" + net_err + ")";
            end
        end

        if net_ok then
            try
                http_code = "";
                if typeof(http_code_num) == "constant" & size(http_code_num, "*") == 1 & ~isnan(http_code_num) then
                    http_code = string(round(http_code_num));
                elseif typeof(http_code_num) == "string" & size(http_code_num, "*") == 1 then
                    http_code = stripblanks(http_code_num);
                end

                if http_code == "200" then
                    parsed_res = [];
                    if typeof(resp_val) == "st" then
                        parsed_res = resp_val;
                    elseif typeof(resp_val) == "string" then
                        body_raw = strcat(resp_val, "");
                        parsed_res = fromJSON(body_raw);
                    end
                    if typeof(parsed_res) == "st" & isfield(parsed_res, "candidates") & size(parsed_res.candidates) > 0 then
                        cand0 = parsed_res.candidates(1);
                        if isfield(cand0, "content") & isfield(cand0.content, "parts") then
                            resp_text = cand0.content.parts(1).text;
                            if length(stripblanks(resp_text)) > 50 then
                                ai_success = %t;
                            else
                                fail_reason = "Empty or incomplete response payload";
                            end
                        else
                            fail_reason = "Malformed response payload structure";
                        end
                    else
                        fail_reason = "Empty or incomplete response payload";
                    end
                elseif http_code == "400" then
                    fail_reason = "HTTP 400 Bad Request (Malformed parameters or schema)";
                elseif http_code == "401" | http_code == "403" then
                    fail_reason = "HTTP " + http_code + " Forbidden (Invalid or unauthorized API key)";
                elseif http_code == "404" then
                    fail_reason = "HTTP 404 Model Not Found (AI model [" + model_u + "] is unavailable or retired; update model in config/ai_config.json)";
                elseif http_code == "429" then
                    fail_reason = "HTTP 429 Rate Limit Exceeded (Google Gemini free tier quota reached)";
                elseif http_code == "500" | http_code == "503" then
                    fail_reason = "HTTP " + http_code + " Provider Service Unavailable";
                elseif http_code <> "" then
                    fail_reason = "HTTP " + http_code + " Unexpected Provider Response";
                else
                    fail_reason = "Network connection failed or timeout exceeded (" + string(timeout_sec) + "s)";
                end
            catch
                parse_err = ee_sanitize_error(lasterror(), api_key_str);
                fail_reason = "JSON parsing failure: " + parse_err;
            end
        end
    end

    // 4. On Success: Sanitize (never echo leaked keys/headers), Format and Return
    if ai_success then
        raw_lines = strsplit(strsubst(resp_text, ascii(13), ""), ascii(10));
        text_lines = [];
        for li = 1:size(raw_lines, "*")
            text_lines = [text_lines; ee_sanitize_reply(raw_lines(li), api_key_str)];
        end
        lines = [ ..
            "================================================================================"; ..
            "  FORECAST EXPLANATION"; ..
            "  Mode: Evidence-Grounded AI Assistant (Google Gemini: " + model_u + ")"; ..
            "  Written by Google Gemini from the numbers computed here. Check it against them."; ..
            "          Does not constitute financial or investment advice."; ..
            "================================================================================"; ..
            ""; ..
            text_lines; ..
            ""; ..
            "================================================================================"];
        status_msg = "SUCCESS_AI (" + model_u + ")";
        used_mode = "AI_GEMINI_LIVE";
        return;
    end

    // 5. On Failure: Graceful Fallback to Mode A
    clean_fail = ee_sanitize_error(fail_reason, api_key_str);
    lines = ee_generate_offline_explanation(snap);
    // Prepend diagnostic banner explaining fallback
    banner = [ ..
        "================================================================================"; ..
        "  [AI MODE DIAGNOSTIC NOTICE]"; ..
        "  External AI provider failed: " + clean_fail; ..
        "  -> Showing the offline explanation instead."; ..
        "================================================================================"; ..
        ""];
    lines = [banner; lines];
    status_msg = "FALLBACK_OFFLINE: " + clean_fail;
    used_mode = "FALLBACK_TO_OFFLINE";
endfunction


// ---------------------------------------------------------------------------
// 7. Unified Primary Entry Point
// ---------------------------------------------------------------------------

function [lines, status_msg, used_mode] = ee_explain(data, analysis_res, naive_res, cmp_res, wf_res, bt_res, app_params, mode, config_override)
    // Primary entry point for generating forecast explanations in StockVision.
    //
    // Inputs:
    //   data, analysis_res, naive_res, cmp_res, wf_res, bt_res, app_params: StockVision engine structs
    //   mode: "offline" (default) or "ai"
    //   config_override: optional custom struct from ee_load_config()

    if argn(2) < 8 then mode = "offline"; end
    if argn(2) >= 9 & typeof(config_override) == "st" then
        cfg = config_override;
    else
        cfg = ee_load_config();
    end

    snap = ee_build_snapshot(data, analysis_res, naive_res, cmp_res, wf_res, bt_res, app_params);

    if convstr(stripblanks(mode), "l") == "ai" then
        [lines, status_msg, used_mode] = ee_generate_ai_explanation(snap, cfg);
    else
        lines = ee_generate_offline_explanation(snap);
        status_msg = "OFFLINE_DETERMINISTIC_SUCCESS";
        used_mode = "OFFLINE_DETERMINISTIC";
    end
endfunction
