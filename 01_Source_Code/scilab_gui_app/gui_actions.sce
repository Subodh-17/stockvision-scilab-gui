// ============================================================================
// gui_actions.sce -- what the buttons, lists and sliders do
// Loaded by gui_app.sce; not meant to be run alone.
// ============================================================================

// ---------------------------------------------------------------------------
// State changes and actions
// ---------------------------------------------------------------------------
function ok = load_current_dataset()
    // Loads the selected CSV or mock fixture into app_state; shows a clear error otherwise.
    global gui app_state
    ok = %f;
    path = "";
    if app_state.custom_path <> "" then
        path = app_state.custom_path;
    elseif app_state.dataset_idx <= size(app_state.dataset_files, 2) then
        path = app_state.dataset_files(app_state.dataset_idx);
    end

    // Check if selecting an offline mock fixture (.json)
    if length(path) >= 5 & part(path, length(path)-4:length(path)) == ".json" then
        set_status("Loading offline market fixture...");
        try
            if strindex(path, "infy") <> [] then
                d = mda_load_mock(path, "INFY", "NSE");
            else
                d = mda_load_mock(path, "AAPL", "NASDAQ");
            end
        catch
            msg = strcat(lasterror(), " ");
            app_state.data = []; app_state.dq = [];
            set_status("Could not load mock fixture (see message).", "error");
            show_dialog("Fixture error", msg, "error");
            return;
        end
        app_state.data = d;
        app_state.dq = data_quality_summary(d, app_state.split_ratio);
        ok = %t;
        return;
    end

    // If path is empty (live market options 4, 5, 6), wait for Fetch button
    if path == "" then
        app_state.data = []; app_state.dq = [];
        set_status("Live market feed selected. Enter ticker symbol and click Fetch Live.", "info");
        return;
    end

    set_status("Loading dataset...");
    try
        d = load_dataset(path);
        if app_state.custom_path <> "" then d = mark_user_csv(d); end
    catch
        msg = strcat(lasterror(), " ");
        app_state.data = []; app_state.dq = [];
        set_status("Could not load dataset (see message).", "error");
        show_dialog("Dataset error", msg, "error");
        return;
    end
    set_status("Validating data...");
    app_state.data = d;
    app_state.dq = data_quality_summary(d, app_state.split_ratio);
    ok = %t;
endfunction


function set_loaded_status(why)
    // What the loader changed in the file stays in the message instead of being overwritten.
    global app_state
    w = app_state.data.warnings;
    level = "info";
    if size(w, 1) > 0 then why = why + " Loaded with warnings: " + strcat(w, " "); level = "warn"; end
    set_status(why, level);
endfunction


function invalidate(level, why)
    // Drops results that no longer match the settings, so stale numbers can
    // never stay on screen. level: "all", "model", "cmp", "bt".
    global app_state
    select level
    case "all" then
        app_state.analysis = []; app_state.naive = []; app_state.signal = [];
        app_state.cmp = []; app_state.bt = [];
        app_state.ai_explanation = [];
        app_state.info_ai = ["No analysis yet.", " ", "1. Pick a dataset and model.", "2. Click Run Analysis.", "3. Click Explain Forecast or open the Explanation tab."];
    case "model" then
        app_state.analysis = []; app_state.naive = []; app_state.signal = []; app_state.bt = [];
        app_state.ai_explanation = [];
        app_state.info_ai = ["No analysis yet.", " ", "1. Pick a dataset and model.", "2. Click Run Analysis.", "3. Click Explain Forecast or open the Explanation tab."];
    case "cmp" then
        app_state.cmp = [];
        app_state.ai_explanation = [];
    case "bt" then
        app_state.bt = [];
        app_state.ai_explanation = [];
    end
    refresh_all();
    if argn(2) >= 2 then set_status(why, "info"); end
endfunction


function on_dataset_changed()
    global gui app_state
    app_state.dataset_idx = get(gui.dataset_popup, "value");
    app_state.custom_path = "";
    if app_state.dataset_idx > size(app_state.dataset_labels, 2) then
        app_state.custom_path = app_state.custom_file;
    end
    if app_state.dataset_idx == 4 then
        set(gui.ed_symbol, "string", "AAPL");
        app_state.symbol = "AAPL"; app_state.exchange = "NASDAQ";
        app_state.data = []; app_state.dq = [];
        invalidate("all", "Selected Live US Stock (Twelve Data). Enter ticker (e.g. AAPL, MSFT) and click Fetch Live.");
        return;
    elseif app_state.dataset_idx == 5 then
        set(gui.ed_symbol, "string", "INFY");
        app_state.symbol = "INFY"; app_state.exchange = "NSE";
        app_state.data = []; app_state.dq = [];
        invalidate("all", "Selected Live India NSE (Twelve Data). Enter ticker (e.g. INFY, RELIANCE) and click Fetch Live.");
        return;
    elseif app_state.dataset_idx == 6 then
        set(gui.ed_symbol, "string", "RELIANCE");
        app_state.symbol = "RELIANCE"; app_state.exchange = "BSE";
        app_state.data = []; app_state.dq = [];
        invalidate("all", "Selected Live India BSE (Twelve Data). Enter ticker and click Fetch Live.");
        return;
    elseif app_state.dataset_idx == 7 then
        set(gui.ed_symbol, "string", "AAPL");
        app_state.symbol = "AAPL"; app_state.exchange = "NASDAQ";
    elseif app_state.dataset_idx == 8 then
        set(gui.ed_symbol, "string", "INFY");
        app_state.symbol = "INFY"; app_state.exchange = "NSE";
    end

    if load_current_dataset() then
        invalidate("all"); set_loaded_status("Dataset changed -- previous results cleared. Click Run Analysis.");
    else
        invalidate("all");
    end
endfunction


function on_symbol_changed()
    global gui app_state
    sym = stripblanks(get(gui.ed_symbol, "string"));
    app_state.symbol = convstr(sym, "u");
    set_status("Symbol changed to [" + app_state.symbol + "]. Click Fetch Live to retrieve market data.", "info");
endfunction


function on_fetch_market_data()
    global gui app_state
    sym = stripblanks(get(gui.ed_symbol, "string"));
    if sym == "" then
        set_status("Please enter a ticker symbol to fetch (e.g. AAPL, INFY).", "error");
        show_dialog("Market Data Error", "Ticker symbol cannot be empty.", "error");
        return;
    end
    sym = convstr(sym, "u");

    // Determine exchange from dataset selection or symbol suffix
    exch = "AUTO";
    idx = get(gui.dataset_popup, "value");
    if idx == 5 then
        exch = "NSE";
    elseif idx == 6 then
        exch = "BSE";
    end   // US option stays AUTO: the ticker may be listed on NASDAQ, NYSE, ...

    // Handle symbols with exchange suffix like INFY.NS or RELIANCE.BO
    if length(sym) > 3 & part(sym, length(sym)-2:length(sym)) == ".NS" then
        sym = part(sym, 1:length(sym)-3);
        exch = "NSE";
    elseif length(sym) > 3 & part(sym, length(sym)-2:length(sym)) == ".BO" then
        sym = part(sym, 1:length(sym)-3);
        exch = "BSE";
    end

    // Verify configuration before network request
    cfg = mda_load_config();
    prov_lower = "twelvedata";
    if isfield(cfg, "provider") && typeof(cfg.provider) == "string" then
        prov_lower = convstr(stripblanks(cfg.provider), "l");
    end

    cfg_problem = "";
    cfg_title = "=== MARKET DATA CONFIGURATION REQUIRED ===";
    cfg_status = "Twelve Data API key required for live fetch. Configure in config/market_data_config.json or set TWELVE_DATA_API_KEY.";
    if prov_lower <> "twelvedata" then
        cfg_title = "=== MARKET DATA CONFIGURATION ERROR ===";
        if isfield(cfg, "config_error") && cfg.config_error <> "" then
            cfg_problem = cfg.config_error;
        else
            cfg_problem = "Unsupported market data provider [" + stripblanks(cfg.provider) + "] (expected twelvedata).";
        end
        cfg_status = "Configuration error: " + cfg_problem;
    elseif isfield(cfg, "config_error") && cfg.config_error <> "" && cfg.api_key == "" then
        cfg_title = "=== MARKET DATA CONFIGURATION ERROR ===";
        cfg_problem = cfg.config_error;
        cfg_status = "Configuration error: " + cfg_problem;
    elseif cfg.api_key == "" | mda_is_placeholder_key(cfg.api_key) then
        if isfield(cfg, "key_state") && cfg.key_state == "placeholder" && isfield(cfg, "config_source") && cfg.config_source <> "defaults" then
            cfg_problem = "Placeholder API key found in " + cfg.config_source + ". Replace it with your Twelve Data key.";
            cfg_status = cfg_problem + " Configure in config/market_data_config.json or set TWELVE_DATA_API_KEY.";
        elseif isfield(cfg, "key_state") && cfg.key_state == "empty" && isfield(cfg, "config_source") && cfg.config_source <> "defaults" then
            cfg_problem = "Empty api_key field in " + cfg.config_source + ".";
            cfg_status = cfg_problem + " Add your key to config/market_data_config.json or set TWELVE_DATA_API_KEY.";
        else
            cfg_problem = "No Twelve Data API key found (checked TWELVE_DATA_API_KEY and config/market_data_config.json).";
        end
    end

    if prov_lower <> "twelvedata" | (isfield(cfg, "config_error") && cfg.config_error <> "" && cfg.api_key == "") | cfg.api_key == "" | mda_is_placeholder_key(cfg.api_key) then
        set_status(cfg_status, "error");
        if has(app_state.data) then
            active_lines = [
                "Active Dataset Preserved:";
                "  Currently active: " + dataset_label();
                "  You can continue offline analysis with the loaded dataset.";
                "  (Click Run Analysis or Compare Models without an API key)."
            ];
        else
            active_lines = [
                "No Dataset Loaded (Live Market Placeholder Selected):";
                "  Select Tech Growth, Blue Chip, Volatile, or Mock Market for offline analysis."
            ];
        end
        app_state.info_dq = [
            cfg_title;
            "";
            "Details: " + cfg_problem;
            "";
            "Live market fetching requires a free Twelve Data API key:";
            "  1. Register for free at https://twelvedata.com (8 credits/min free tier).";
            "  2. Option A (File): Save to config/market_data_config.json:";
            "     { ""provider"": ""twelvedata"", ""api_key"": ""YOUR_ACTUAL_TWELVE_DATA_API_KEY"" }";
            "  3. Option B (Environment): Set environment variable (highest precedence):";
            "     $env:TWELVE_DATA_API_KEY = ""YOUR_ACTUAL_TWELVE_DATA_API_KEY""";
            "";
            active_lines
        ];
        show_info_tab("dq");
        return;
    end

    set_status("Fetching market data for [" + sym + "] (" + exch + ") from Twelve Data...");
    try
        d = mda_fetch_market_data(sym, exch, cfg.default_outputsize, %f, cfg);
    catch
        err_msg = mda_sanitize_error(lasterror(), cfg.api_key);
        set_status("Fetch failed: " + err_msg, "error");
        show_dialog("Market Data Fetch Error", err_msg, "error");
        return;
    end

    if exch == "AUTO" then
        // No exchange was requested, so confirm the provider resolved a US listing.
        if d.timezone <> "America/New_York" then
            err_msg = "[" + sym + "] resolved to " + d.exchange + ", not a US exchange. Select the matching market and fetch again.";
            set_status("Fetch failed: " + err_msg, "error");
            show_dialog("Market Data Fetch Error", err_msg, "error");
            return;
        end
        exch = d.exchange;
    end

    app_state.custom_path = "";
    app_state.data = d;
    app_state.dq = data_quality_summary(d, app_state.split_ratio);

    // If user was on a synthetic or mock dataset, switch dropdown to the live market option
    if idx < 4 | idx > 6 then
        if exch == "NSE" then
            set(gui.dataset_popup, "value", 5);
            app_state.dataset_idx = 5;
        elseif exch == "BSE" then
            set(gui.dataset_popup, "value", 6);
            app_state.dataset_idx = 6;
        else
            set(gui.dataset_popup, "value", 4);
            app_state.dataset_idx = 4;
        end
    end

    invalidate("all", "Market data loaded: " + sym + " (" + exch + ", " + string(d.n) + " bars). Click Run Analysis.");
    show_info_tab("dq");
    done_msg = "Market data loaded: " + sym + " (" + exch + ", " + string(d.n) + " bars, " + d.data_freshness + ").";
    if size(d.warnings, 1) > 0 then set_loaded_status(done_msg); else set_status(done_msg, "ok"); end
endfunction


function on_model_changed()
    global gui app_state
    idx = get(gui.model_popup, "value");
    keys = ["LR", "AR", "ES", "RIDGE"];
    app_state.model_type = keys(idx);
    if has(app_state.cmp) & isfield(app_state.cmp, "include_ridge") & app_state.cmp.include_ridge then
        // All 5 models are already computed on the shared window: preserve comparison and valid analysis!
        matches = find(app_state.cmp.keys == app_state.model_type);
        if ~isempty(matches) then
            [ok, p, msg] = read_params();
            if ~ok then
                app_state.analysis = [];
                app_state.signal = [];
                app_state.bt = [];
                app_state.ai_explanation = [];
                refresh_all();
                set_status("Invalid strategy parameter: " + msg, "error");
                return;
            end
            app_state.analysis = app_state.cmp.results(matches(1));
            app_state.naive = app_state.cmp.results(1);
            app_state.signal = make_signal(app_state.analysis, p);
            app_state.bt = [];
            app_state.ai_explanation = [];
            refresh_all();
            set_status("Switched to " + model_display_name(app_state.model_type) + " (5-model comparison preserved).", "ok");
            return;
        end
    end
    invalidate("model", "Model changed -- click Run Analysis.");
endfunction


function on_slider_moved()
    global gui app_state
    v = round(get(gui.split_slider, "value") * 100) / 100;
    if abs(v - app_state.split_ratio) < 1e-9 then return; end
    app_state.split_ratio = v;
    set(gui.split_label, "string", "Train/test split: " + string(round(v*100)) + "% / " + string(round((1-v)*100)) + "%");
    if has(app_state.data) then
        invalidate("all", "Split changed -- previous results cleared. Click Run Analysis.");
    end
endfunction


function on_ma_toggled()
    global gui app_state
    app_state.show_ma = (get(gui.cb_ma, "value") == 1);
    draw_main_chart();
    show_page("forecast");
endfunction


function on_model_params_changed()
    // AR lookback or fold count edited.
    global gui app_state
    [ok, lb, nf, msg] = read_model_params();
    if ~ok then set_status(msg, "error"); return; end
    if lb <> app_state.ar_lookback then
        app_state.ar_lookback = lb; app_state.n_folds = nf;
        invalidate("all", "AR lookback changed -- previous results cleared.");
    elseif nf <> app_state.n_folds then
        app_state.n_folds = nf;
        invalidate("cmp", "Fold count changed -- comparison cleared. Click Compare Models.");
    end
endfunction


function on_strategy_changed()
    // Thresholds, capital, costs or slippage edited.
    global gui app_state
    [ok, p, msg] = read_params();
    if ~ok then set_status(msg, "error"); return; end
    refresh_assumptions();
    if has(app_state.analysis) then
        r = app_state.analysis;
        app_state.signal = make_signal(r, p);
        refresh_results();
    end
    if has(app_state.bt) then
        invalidate("bt", "Strategy settings changed -- backtest cleared. Click Run Backtest.");
    else
        refresh_ai_insights();   // the explanation quotes the signal, so it follows the new thresholds
        set_status("Strategy settings updated.", "info");
    end
endfunction


function sig = make_signal(r, p)
    global app_state
    cur = app_state.data.close($);
    sig = generate_signal(cur, r.next_price, p.buy, p.sell, r.metrics.theil_u2, r.wf_vs_naive);
    sig.current_price = cur; sig.buy_thr = p.buy; sig.sell_thr = p.sell;
endfunction


function on_run_analysis()
    global gui app_state ES_ALPHA ES_BETA
    if ~has(app_state.data) then set_status("Load a dataset first.", "error"); return; end
    [ok, lb, nf, msg] = read_model_params();
    if ~ok then set_status(msg, "error"); return; end
    [ok2, p, msg2] = read_params();
    if ~ok2 then set_status(msg2, "error"); return; end
    if lb <> app_state.ar_lookback then
        app_state.ar_lookback = lb; app_state.n_folds = nf;
        invalidate("all");
    elseif nf <> app_state.n_folds then
        app_state.n_folds = nf;
        invalidate("cmp");
    end
    set_status("Validating data...");
    split_cal = round(app_state.data.n * app_state.split_ratio);
    try
        set_status("Training " + model_display_name(app_state.model_type) + "...");
        r = run_model(app_state.data, app_state.model_type, split_cal, lb, ES_ALPHA, ES_BETA);
        r.wf_vs_naive = walk_forward_ratio(app_state.data, app_state.model_type, nf, lb, ES_ALPHA, ES_BETA);
        set_status("Evaluating naive baseline on the same test window...");
        nv = run_model(app_state.data, "NAIVE", split_cal, lb, ES_ALPHA, ES_BETA);
    catch
        err = lasterror();
        app_state.analysis = []; app_state.naive = []; app_state.signal = []; app_state.bt = [];
        app_state.ai_explanation = [];
        refresh_all();
        set_status("Analysis failed: " + err, "error");
        show_dialog("Analysis error", err, "error");
        return
    end
    app_state.analysis = r; app_state.naive = nv; app_state.bt = [];
    app_state.signal = make_signal(r, p);
    set_status("Updating the charts...");
    app_state.page = "forecast";
    refresh_all();
    set_status("Analysis complete.", "ok");
endfunction


function ensure_comparison()
    // Runs all models + walk-forward on the common window if needed.
    global gui app_state ES_ALPHA ES_BETA
    [ok, lb, nf, msg] = read_model_params();
    if ~ok then error(msg); end
    if lb <> app_state.ar_lookback then
        app_state.ar_lookback = lb; app_state.n_folds = nf;
        invalidate("all");
    elseif nf <> app_state.n_folds then
        app_state.n_folds = nf;
        invalidate("cmp");
    end
    // Always evaluate all 5 models (Naive, LR, AR, ES, Ridge) so Ridge never disappears across model selections
    include_ridge = %t;
    set_status("Training all 5 models and running walk-forward validation...");
    app_state.cmp = compare_models(app_state.data, app_state.split_ratio, lb, ES_ALPHA, ES_BETA, nf, include_ridge);
endfunction


function warn_msg = adopt_selected_model_from_comparison()
    // When Compare runs first, the chart/results panels still show the selected model.
    // Strategy thresholds only format the display signal here and must not block Compare/WF (F-10).
    global app_state
    warn_msg = "";
    [ok, p, msg] = read_params();
    if ~ok then
        p = struct("buy", 0.5, "sell", -0.5);
        warn_msg = "Warning: " + msg + " Using fallback display thresholds (buy=0.5, sell=-0.5).";
    end
    kmap = app_state.cmp.keys(2:$);
    matches = find(kmap == app_state.model_type);
    if isempty(matches) then
        ensure_comparison();
        kmap = app_state.cmp.keys(2:$);
        matches = find(kmap == app_state.model_type);
    end
    k = matches(1) + 1;
    app_state.analysis = app_state.cmp.results(k);
    app_state.naive = app_state.cmp.results(1);
    app_state.signal = make_signal(app_state.analysis, p);
endfunction


function on_compare()
    global gui app_state
    if ~has(app_state.data) then set_status("Load a dataset first.", "error"); return; end
    try
        ensure_comparison();
        adopt_warn = adopt_selected_model_from_comparison();   // the signal follows the walk-forward result shown
    catch
        err = lasterror();
        app_state.cmp = []; app_state.ai_explanation = [];
        refresh_all();
        set_status("Comparison failed: " + err, "error");
        show_dialog("Comparison error", err, "error");
        return
    end
    set_status("Updating the charts...");
    app_state.page = "compare";
    refresh_all();
    rk = app_state.cmp.rank;
    msg = "Comparison complete. ";
    if rk.naive_rank_pos == 1 then msg = msg + "The naive baseline ranks first. "; end
    msg = msg + "Best StockVision model: " + app_state.cmp.labels(rk.best_idx);
    if adopt_warn <> "" then
        set_status(msg + ". " + adopt_warn, "warn");
    else
        set_status(msg + ".", "ok");
    end
endfunction


function on_walk_forward()
    global gui app_state
    if ~has(app_state.data) then set_status("Load a dataset first.", "error"); return; end
    try
        ensure_comparison();
        adopt_warn = adopt_selected_model_from_comparison();   // the signal follows the walk-forward result shown
    catch
        err = lasterror();
        app_state.cmp = []; app_state.ai_explanation = [];
        refresh_all();
        set_status("Walk-forward failed: " + err, "error");
        show_dialog("Walk-forward error", err, "error");
        return
    end
    app_state.page = "compare";
    refresh_all();
    wf = app_state.cmp.wf;
    msg = "Walk-forward validation complete: " + string(wf.n_used) + " fold(s)";
    if wf.reason <> "" then msg = msg + " -- " + wf.reason; end
    if adopt_warn <> "" then
        set_status(msg + ". " + adopt_warn, "warn");
    else
        set_status(msg, "ok");
    end
endfunction


function on_run_backtest()
    global gui app_state
    if ~has(app_state.analysis) then set_status("Run Analysis first.", "error"); return; end
    [ok, p, msg] = read_params();
    if ~ok then set_status(msg, "error"); return; end
    set_status("Running backtest...");
    r = app_state.analysis;
    try
        app_state.bt = run_backtest(r.y_true, r.y_pred, p.buy, p.sell, p.capital, p.cost, p.slip);
    catch
        err = lasterror();
        set_status("Backtest failed: " + err, "error");
        show_dialog("Backtest error", err, "error");
        return
    end
    set_status("Updating the charts...");
    app_state.page = "backtest";
    refresh_all();
    show_info_tab("asm");
    set_status("Backtest complete.", "ok");
endfunction


function on_ai_mode_changed()
    global gui app_state
    v = get(gui.ai_mode_popup, "value");
    if v == 2 then
        app_state.ai_mode = "ai";
        app_state.ai_explanation = [];
        set_status("Explanation mode: AI Assistant (click Explain Forecast to call Gemini API).", "info");
    else
        app_state.ai_mode = "offline";
        app_state.ai_explanation = [];
        set_status("Explanation mode: offline rules, no network.", "info");
        if app_state.info_tab == "ai" | app_state.info_tab == "insights" then
            refresh_ai_insights(%f);
        end
    end
endfunction


function on_explain()
    global gui app_state
    if ~has(app_state.data) then set_status("Load a dataset first.", "error"); return; end
    if ~has(app_state.analysis) then set_status("Click Run Analysis first before explaining.", "error"); return; end
    thresh_warn = "";
    [ok, p, msg] = read_params();
    if ~ok then
        p = struct("buy", 0.5, "sell", -0.5);
        thresh_warn = "Warning: " + msg + " Using fallback display thresholds (buy=0.5, sell=-0.5).";
    end
    set_status("Generating forecast explanation (" + app_state.ai_mode + ")...");
    drawnow();
    try
        wf_data = [];
        if isfield(app_state, "cmp") && has(app_state.cmp) && isfield(app_state.cmp, "wf") then
            wf_data = app_state.cmp.wf;
        end
        bt_data = [];
        if isfield(app_state, "bt") && has(app_state.bt) then
            bt_data = app_state.bt;
        end
        cmp_data = [];
        if isfield(app_state, "cmp") && has(app_state.cmp) then
            cmp_data = app_state.cmp;
        end
        nv_data = [];
        if isfield(app_state, "naive") && has(app_state.naive) then
            nv_data = app_state.naive;
        end
        [lines, status_msg, used_mode] = ee_explain(app_state.data, app_state.analysis, nv_data, cmp_data, wf_data, bt_data, p, app_state.ai_mode);
        app_state.info_ai = lines;
        app_state.ai_explanation = lines;
        show_info_tab("ai");
        show_page("forecast");
        if used_mode == "AI_GEMINI_LIVE" | used_mode == "AI_GEMINI_MOCK" then
            base_msg = "Forecast explanation generated via Google Gemini AI Assistant.";
            base_kind = "ok";
        elseif used_mode == "FALLBACK_TO_OFFLINE" then
            base_msg = "The AI service did not answer. Showing the offline explanation.";
            base_kind = "info";
        elseif app_state.ai_mode == "ai" then
            base_msg = "Gemini is not set up, so this is the offline explanation. Set GEMINI_API_KEY to use it.";
            base_kind = "info";
        else
            base_msg = "Offline explanation ready.";
            base_kind = "ok";
        end
        if thresh_warn <> "" then
            set_status(base_msg + " " + thresh_warn, "warn");
        else
            set_status(base_msg, base_kind);
        end
    catch
        err = lasterror();
        set_status("Explanation error: " + err, "error");
    end
endfunction


function rep = build_rep()
    // Everything an export needs, taken from the current dashboard state.
    global app_state ES_ALPHA ES_BETA
    [ok, p, msg] = read_params();
    if ~ok then error(msg); end
    cfg = struct("split_ratio", app_state.split_ratio, "ar_lookback", app_state.ar_lookback, ..
                 "es_alpha", ES_ALPHA, "es_beta", ES_BETA, "n_folds", app_state.n_folds, ..
                 "buy", p.buy, "sell", p.sell, "cost", p.cost, "slip", p.slip, "capital", p.capital);
    rep = struct("dataset_label", dataset_label(), "data", app_state.data, "dq", app_state.dq, ..
                 "cfg", cfg, "analysis", app_state.analysis, "naive", app_state.naive, ..
                 "signal", app_state.signal, "validated", has(app_state.cmp), ..
                 "cmp", app_state.cmp, "bt", app_state.bt, "assump", current_assumptions(), ..
                 "explanation", app_state.info_ai);
endfunction


function msg = export_to(path)
    global APP_DIR
    // Writes .txt (full report + companion CSVs), .csv (single table) or
    // .pdf (the dashboard charts). Never overwrites: a free name is chosen.
    global gui app_state
    [pth, nm, ext] = fileparts(path);
    ext = convstr(ext, "l");
    if pth == "" then pth = APP_DIR + "outputs/exports/"; end
    if ~isdir(pth) then mkdir(pth); end
    target = unique_path(pth + nm + ext);
    rep = build_rep();
    select ext
    case ".txt" then
        export_report_txt(target, rep);
        [p2, n2, e2] = fileparts(target);
        extra = export_companion_csvs(p2 + n2, rep);
        msg = "Exported report + " + string(size(extra, 1)) + " CSV file(s): " + target;
    case ".csv" then
        export_results_csv(target, rep);
        msg = "Exported CSV: " + target;
    case ".pdf" then
        print_charts(target);
        msg = "Exported dashboard charts (PDF): " + target;
    else
        error("Unsupported export type [" + ext + "] -- use .txt, .csv or .pdf.");
    end
endfunction


function on_export()
    global gui app_state gui_quiet APP_DIR
    if ~has(app_state.analysis) then set_status("Run Analysis first.", "error"); return; end
    c = clock();
    stamp = msprintf("%04d%02d%02d_%02d%02d%02d", c(1), c(2), c(3), c(4), c(5), floor(c(6)));
    default_name = "StockVision_" + app_state.model_type + "_" + stamp + ".txt";
    outdir = APP_DIR + "outputs/exports/";
    if ~isdir(outdir) then mkdir(outdir); end
    if gui_quiet then
        path = outdir + default_name;
    else
        path = uiputfile(["*.txt"; "*.csv"; "*.pdf"], outdir + default_name, "Export results (.txt = full report + CSVs)");
        if path == "" then set_status("Export cancelled.", "info"); return; end
    end
    set_status("Exporting results...");
    try
        msg = export_to(path);
    catch
        err = lasterror();
        set_status("Export failed: " + err, "error");
        show_dialog("Export error", err, "error");
        return
    end
    set_status(msg, "ok");
endfunction


function on_model_info()
    global app_state ES_ALPHA ES_BETA
    lines = model_info_text(app_state.model_type, app_state.ar_lookback, ES_ALPHA, ES_BETA);
    lines = [lines; " "; "Evaluation protocol (all models):"; ..
        "  - chronological split, never shuffled; same test window for all"; ..
        "  - scaling/fit parameters come from training rows only"; ..
        "  - the forecast for day t uses data up to day t-1 only"; ..
        "  - a naive last-value baseline is always reported alongside"];
    show_dialog("Model Info", lines, "info");
    set_status("Model info shown.", "info");
endfunction


function on_about()
    show_dialog("About StockVision V3", ["StockVision V3 -- Stock Forecasting and Backtesting (Scilab)."; ..
        "5-model shared-window suite: Linear Regression, Ridge Regression (L2),"; ..
        "AR(p) time-series, and Holt exponential smoothing vs Naive baseline."; ..
        "Includes expanding-window walk-forward CV and backtest vs buy & hold"; ..
        "(fills at the forecast-origin close, optimistic assumption)."; " "; ..
        "Uncertainty & Explanation: 95% ranges from past forecast errors on the test"; ..
        "window (all models; rough range below 19 test days), offline rules-based"; ..
        "explanation, and optional Google Gemini cloud explanation (header-only auth)."; " "; ..
        "Security: Header-based auth with strict HTTPS host allowlists for Twelve Data"; ..
        "(api.twelvedata.com) and Gemini (generativelanguage.googleapis.com)."; " "; ..
        "Educational research tool, not financial advice. Bundled data is synthetic."], "info");
endfunction


function use_custom_csv(path)
    // Selects a custom CSV as the active dataset and clears stale results.
    global gui app_state
    app_state.custom_path = path;
    app_state.custom_file = path;
    app_state.dataset_idx = size(app_state.dataset_labels, 2) + 1;
    names = [app_state.dataset_labels, "Custom: " + basename(path)];
    set(gui.dataset_popup, "string", strcat(names, "|"));
    set(gui.dataset_popup, "value", app_state.dataset_idx);
    if load_current_dataset() then
        invalidate("all"); set_loaded_status("Custom dataset loaded. Click Run Analysis.");
    else
        invalidate("all");
    end
endfunction


function on_load_custom_csv()
    path = uigetfile(["*.csv"], "", "Select a CSV (Date,Open,High,Low,Close,Volume)");
    if path == "" then return; end
    use_custom_csv(path);
endfunction


function on_reset()
    global gui app_state
    set(gui.dataset_popup, "string", strcat(app_state.dataset_labels, "|"));
    set(gui.dataset_popup, "value", 1); app_state.dataset_idx = 1;
    app_state.custom_path = "";
    set(gui.ed_symbol, "string", "AAPL");
    set(gui.model_popup, "value", 1); app_state.model_type = "LR";
    set(gui.split_slider, "value", 0.8); app_state.split_ratio = 0.8;
    set(gui.split_label, "string", "Train/test split: 80% / 20%");
    set(gui.cb_ma, "value", 1); app_state.show_ma = %t;
    set(gui.ed_lookback, "string", "10"); app_state.ar_lookback = 10;
    set(gui.ed_folds, "string", "5"); app_state.n_folds = 5;
    set(gui.ed_buy, "string", "0.5"); set(gui.ed_sell, "string", "-0.5");
    set(gui.ed_capital, "string", "100000");
    set(gui.ed_cost, "string", "0.1"); set(gui.ed_slip, "string", "0.05");
    set(gui.ai_mode_popup, "value", 1); app_state.ai_mode = "offline";
    app_state.ai_explanation = [];
    if load_current_dataset() then
        invalidate("all", "Reset to defaults. No analysis yet.");
    else
        invalidate("all");
    end
    show_info_tab("dq");
endfunction
