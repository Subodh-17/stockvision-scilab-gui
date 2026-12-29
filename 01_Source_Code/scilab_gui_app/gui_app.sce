// ============================================================================
// gui_app.sce -- StockVision: unified stock analysis & prediction dashboard.
//
// One Scilab figure holds everything: the controls on the left and three views
// on the right (Forecast, Compare Models, Backtest), each with its own chart and
// text panels. Nothing opens in a separate window.
//
// Run from this folder:  exec("gui_app.sce", -1);
// All modelling lives in model_engine.sce; this file only builds widgets,
// holds state and renders results. The figure is never cleared with
// clf()/scf()/xdel(): charts are refreshed by deleting the children of their
// own axes only, so the controls always survive.
// ============================================================================

clear; clc;

// Resolve the app folder so the script works from any working directory.
global APP_DIR;
try
    APP_DIR = get_absolute_file_path("gui_app.sce");
catch
    APP_DIR = pwd() + filesep();
end
if APP_DIR == "" then APP_DIR = pwd() + filesep(); end
exec(APP_DIR + "shared_utils.sce", -1);
exec(APP_DIR + "model_engine.sce", -1);
exec(APP_DIR + "market_data_adapter.sce", -1);
exec(APP_DIR + "explanation_engine.sce", -1);

global gui app_state gui_quiet ES_ALPHA ES_BETA GUI_BG GUI_HEAD;
if ~exists("gui_quiet") | isempty(gui_quiet) then gui_quiet = %f; end   // %t: print instead of dialogs
ES_ALPHA = 0.3; ES_BETA = 0.1;                                          // fixed Holt parameters

gui = struct();
app_state = struct();
app_state.dataset_files = [APP_DIR + "sample_data/tech_growth_stock.csv", ..
                           APP_DIR + "sample_data/blue_chip_stock.csv", ..
                           APP_DIR + "sample_data/volatile_stock.csv", ..
                           "", "", "", ..
                           APP_DIR + "sample_data/mock_market_data/mock_twelvedata_aapl.json", ..
                           APP_DIR + "sample_data/mock_market_data/mock_twelvedata_infy_nse.json"];
app_state.dataset_labels = ["Tech Growth Stock (synthetic)", ..
                            "Blue Chip Stock (synthetic)", ..
                            "Volatile Stock (synthetic)", ..
                            "Live Market: US Stock (Twelve Data)", ..
                            "Live Market: India NSE (Twelve Data)", ..
                            "Live Market: India BSE (Twelve Data)", ..
                            "Mock Market: US AAPL (Offline)", ..
                            "Mock Market: India INFY (Offline)"];
app_state.dataset_idx = 1;
app_state.custom_path = "";   // the user's CSV while it is the selected entry
app_state.custom_file = "";   // the user's CSV, kept so it can be selected again
app_state.symbol = "AAPL";
app_state.exchange = "NASDAQ";
app_state.data = [];
app_state.dq = [];
app_state.model_type = "LR";
app_state.split_ratio = 0.8;
app_state.ar_lookback = 10;
app_state.n_folds = 5;
app_state.analysis = [];     // run_model result for the selected model
app_state.naive = [];        // naive baseline on the same window
app_state.signal = [];
app_state.cmp = [];          // compare_models result (all models + walk-forward)
app_state.bt = [];           // run_backtest result for the analysed model
app_state.show_ma = %t;
app_state.page = "forecast"; // visible view: "forecast", "compare" or "backtest"
app_state.info_tab = "dq";   // panel in the Forecast view: "dq", "asm", "interp", or "ai"
app_state.info_dq = ""; app_state.info_asm = ""; app_state.info_interp = "";
app_state.info_ai = ["No analysis yet.", " ", "1. Pick a dataset and model.", "2. Click Run Analysis.", "3. Click Explain Forecast or open the Explanation tab."];
app_state.ai_mode = "offline";
app_state.ai_explanation = [];

// Palette
GUI_BG = [0.94 0.95 0.97];              // Window background
GUI_HEAD = [0.08 0.16 0.30];            // Navy: title band, headings, main button
GUI_STRIP_BG = [0.90 0.93 0.98];        // KPI summary strip background (#e6edf9)
GUI_STRIP_FG = [0.06 0.16 0.36];        // KPI strip navy text (#0f295c)
GUI_STATUS_BG = [0.86 0.89 0.93];       // Status bar light slate (#dce3ed)


// ---------------------------------------------------------------------------
// Small helpers
// ---------------------------------------------------------------------------
function r = has(x)
    r = (typeof(x) == "st");
endfunction


function set_status(msg, level)
    // level: "info" (charcoal slate), "ok" (forest green), "warn" (amber), "error" (crimson).
    global gui
    if argn(2) < 2 then level = "info"; end
    select level
    case "ok" then col = [0.04 0.48 0.16];
    case "warn" then col = [0.71 0.33 0.04];
    case "error" then col = [0.80 0.10 0.10];
    else col = [0.10 0.16 0.26];
    end
    set(gui.status, "foregroundcolor", col);
    set(gui.status, "string", "  " + msg);
    drawnow();
endfunction


function show_dialog(title, msg, kind)
    // Popups only for real problems; in quiet mode (scripted runs) print.
    global gui_quiet
    if gui_quiet then
        mprintf("[%s] %s\n", title, strcat(msg, " / "));
    else
        messagebox(msg, title, kind);
    end
endfunction


function out = html_escape(s)
    out = strsubst(s, "&", "&amp;");
    out = strsubst(out, "<", "&lt;");
    out = strsubst(out, ">", "&gt;");
endfunction


function out = to_html_lines(lines)
    // Listbox rows as HTML: keeps spacing (&nbsp;), bolds best-value cells
    // (tokens ending in '*') in green, and colours signal / baseline lines.
    out = repmat("", size(lines, 1), 1);
    for k = 1:size(lines, 1)
        raw = lines(k);
        s = html_escape(raw);
        body = ""; i = 1; n = length(s);
        while i <= n
            c = part(s, i);
            if c == " " then
                body = body + "&nbsp;"; i = i + 1;
            else
                j = i;
                while j <= n & part(s, j) <> " "
                    j = j + 1;
                end
                tok = part(s, i:j-1);
                if length(tok) > 1 & part(tok, length(tok)) == "*" & or(part(tok, 1) == ["0","1","2","3","4","5","6","7","8","9","-","+","."]) then
                    tok = "<span style=''color:#057a28;font-weight:bold''>" + tok + "</span>";
                end
                body = body + tok; i = j;
            end
        end
        col = ""; is_bold = %f;
        if part(raw, 1:7) == "Signal:" then
            rest = stripblanks(part(raw, 8:$));
            words = tokens(rest, " ");
            action = "";
            if size(words, "*") >= 1 then action = words(1); end
            if part(rest, 1:9) == "NO SIGNAL" then col = "#b45309"; is_bold = %t;
            elseif action == "BUY" then col = "#057a28"; is_bold = %t;
            elseif action == "SELL" then col = "#c52222"; is_bold = %t;
            else col = "#b45309"; is_bold = %t; end
        elseif strindex(raw, "does NOT beat") <> [] | strindex(raw, "No StockVision model") <> [] then
            col = "#c52222"; is_bold = %t;
        elseif strindex(raw, "beats naive") <> [] then
            col = "#057a28"; is_bold = %t;
        elseif strindex(raw, "ANOMALY") <> [] | strindex(raw, "WARNING") <> [] then
            col = "#b45309"; is_bold = %t;
        elseif length(raw) > 3 & strsubst(strsubst(raw, "-", ""), "=", "") == "" then
            col = "#94a3b8";   // a divider without words
        elseif strindex(raw, "===") <> [] | part(raw, 1:3) == "---" then
            col = "#1e3a8a"; is_bold = %t;
        end
        if col <> "" then
            if is_bold then
                body = "<span style=''color:" + col + ";font-weight:bold''>" + body + "</span>";
            else
                body = "<span style=''color:" + col + "''>" + body + "</span>";
            end
        end
        out(k) = "<html>" + body + "</html>";
    end
endfunction


function out = wrap_lines(lines, width)
    // Breaks long rows between words. Rows of the form "Label:   text" continue
    // under their text, other rows under their own first word.
    out = [];
    for k = 1:size(lines, "*")
        s = lines(k);
        body = stripblanks(s);
        n_pad = strindex(s, part(body, 1));
        if body == "" then n_pad = 1; end
        [a, b] = regexp(s, "/^[^:]{1,20}:\s{2,}/", "o");
        if ~isempty(b) then n_pad = b + 1; end
        pad = blanks(min(n_pad(1), 24) - 1);
        while length(s) > width
            cut = strindex(part(s, 1:width + 1), " ");
            cut = cut(cut > length(pad) + 1);
            if isempty(cut) then break; end
            out = [out; part(s, 1:cut($) - 1)];
            s = pad + stripblanks(part(s, cut($) + 1:length(s)));
        end
        out = [out; s];
    end
endfunction


function set_list(h, lines)
    global gui
    if h == gui.lb_res then lines = wrap_lines(lines, gui.wrap_at(1)); end
    if h == gui.lb_info then lines = wrap_lines(lines, gui.wrap_at(2)); end
    set(h, "string", to_html_lines(lines));
    set(h, "value", []);
endfunction


function [ok, p, msg] = read_params()
    // Validates every edit box. On failure ok=%f and msg says which field.
    global gui
    p = struct(); msg = ""; ok = %f;
    names = ["Buy threshold", "Sell threshold", "Starting capital", "Transaction cost", "Slippage"];
    hs = list(gui.ed_buy, gui.ed_sell, gui.ed_capital, gui.ed_cost, gui.ed_slip);
    v = zeros(1, 5);
    for k = 1:5
        s = stripblanks(get(hs(k), "string"));
        if ~is_valid_number_string(s) then
            msg = names(k) + " must be a plain number (got [" + s + "])."; return
        end
        v(k) = strtod(s);
    end
    if v(1) <= v(2) then msg = "Buy threshold must be greater than the sell threshold."; return; end
    if v(1) > 100 | v(2) < -100 then msg = "Buy and sell thresholds must be within [-100, 100] percent."; return; end
    if v(3) <= 0 | v(3) > 1e11 then msg = "Starting capital must be positive and realistic (<= 1e11)."; return; end
    if v(4) < 0 | v(4) > 10 | v(5) < 0 | v(5) > 10 then
        msg = "Transaction cost and slippage must be between 0 and 10 (percent)."; return
    end
    p.buy = v(1); p.sell = v(2); p.capital = v(3); p.cost = v(4); p.slip = v(5);
    ok = %t;
endfunction


function [ok, lb, nf, msg] = read_model_params()
    global gui
    ok = %f; lb = 10; nf = 5; msg = "";
    s1 = stripblanks(get(gui.ed_lookback, "string"));
    s2 = stripblanks(get(gui.ed_folds, "string"));
    if ~is_valid_number_string(s1) | strtod(s1) <> round(strtod(s1)) | strtod(s1) < 2 | strtod(s1) > 60 then
        msg = "AR lookback must be a whole number from 2 to 60."; return
    end
    if ~is_valid_number_string(s2) | strtod(s2) <> round(strtod(s2)) | strtod(s2) < 1 | strtod(s2) > 10 then
        msg = "Walk-forward folds must be a whole number from 1 to 10."; return
    end
    lb = strtod(s1); nf = strtod(s2); ok = %t;
endfunction


function set_button_states()
    // Disable actions whose prerequisites are missing.
    global gui app_state
    have_data = has(app_state.data);
    have_an = has(app_state.analysis);
    set(gui.btn_run, "enable", tf_str(have_data));
    set(gui.btn_compare, "enable", tf_str(have_data));
    set(gui.btn_wf, "enable", tf_str(have_data));
    set(gui.btn_backtest, "enable", tf_str(have_an));
    set(gui.btn_explain, "enable", tf_str(have_an));
    set(gui.btn_export, "enable", tf_str(have_an));
endfunction


function s = tf_str(b)
    if b then s = "on"; else s = "off"; end
endfunction


function nm = model_display_name(key)
    global app_state ES_ALPHA ES_BETA
    select key
    case "LR" then nm = "Linear Regression";
    case "AR" then nm = "AR(" + string(app_state.ar_lookback) + ")";
    case "ES" then nm = "Exp. Smoothing";
    case "RIDGE" then nm = "Ridge Regression (L2)";
    case "NAIVE" then nm = "Naive baseline";
    else nm = key;
    end
endfunction


// ---------------------------------------------------------------------------
// Chart drawing (embedded axes; only each axes' own children are deleted)
// ---------------------------------------------------------------------------
function ax = make_axes(x, y, w, h)
    // Axes occupying the normalized panel (x, y, w, h), origin bottom-left.
    // axes_bounds uses a top-left origin, hence 1 - (y + h).
    global gui
    ax = newaxes(gui.fig);
    ax.axes_bounds = [x, 1 - (y + h), w, h];
    ax.margins = [0.11, 0.04, 0.04, 0.17];
    ax.background = color(255, 255, 255);
    ax.box = "on";
    ax.font_size = 2;
    ax.grid = [color(225, 230, 238), color(225, 230, 238)];
endfunction


function clear_axes(ax, ph, msg)
    // Empty state: hide the axes and show a native placeholder (frame + text),
    // which paints reliably before any plot exists.
    sca(ax);
    delete(ax.children);
    ax.visible = "off";
    set(ph(1), "visible", "on"); set(ph(2), "string", msg); set(ph(2), "visible", "on");
endfunction


function restore_axes(ax, ph)
    // Plot mode: hide the placeholder, clear old content, restore margins.
    set(ph(1), "visible", "off"); set(ph(2), "visible", "off");
    sca(ax); delete(ax.children);
    ax.visible = "on";
    ax.margins = [0.11, 0.04, 0.04, 0.17]; ax.box = "on";
    ax.axes_visible = ["on", "on", "on"];
    ax.font_size = 2;
    ax.grid = [color(225, 230, 238), color(225, 230, 238)];
endfunction


function style_last(col, thick, lstyle)
    // Colour/width/style of the polyline created by the last plot() call.
    e = gce();
    p = e.children(1);
    p.foreground = color(col(1), col(2), col(3));
    p.thickness = thick;
    p.line_style = lstyle;
endfunction


function set_date_ticks(ax, dates, x_lo, x_hi)
    // ~6 evenly spaced date labels (yy-mm-dd) along the x axis.
    idx = unique(round(linspace(x_lo, x_hi, 6)));
    idx = idx(idx >= 1 & idx <= size(dates, 1));
    labs = part(dates(idx), 3:10);
    ax.x_ticks = tlist(["ticks", "locations", "labels"], idx(:), labs(:));
endfunction


function t = key_span(col, txt)
    t = "<b style=''color:" + col + "''>" + txt + "</b>";
endfunction


function s = main_key_html(show_ma, r)
    // Colour key matching the plotted lines (HTML label above the chart).
    s = "<html>&nbsp;" + key_span("#64748b", "&#9472; Training close") + "&nbsp;&nbsp; " + ..
        key_span("#0f172a", "&#9472; Actual (test)") + "&nbsp;&nbsp; " + ..
        key_span("#dc2626", "- - Predicted");
    if show_ma then s = s + "&nbsp;&nbsp; " + key_span("#2563eb", "-.- 20-day MA"); end
    s = s + "&nbsp;&nbsp; " + key_span("#d97706", "&#9670; Next forecast (" + interval_label(r) + ")") + "&nbsp;&nbsp; " + ..
        key_span("#475569", "&#124; Train/test split") + "</html>";
endfunction


function draw_main_chart()
    // Test window (actual vs predicted, 20-day MA) with equal-length training
    // context, the train/test divider and the next-day forecast.
    global gui app_state
    ax = gui.ax_main;
    if ~has(app_state.analysis) then
        clear_axes(ax, gui.ph_main, "No analysis yet - click Run Analysis");
        set(gui.key_main, "string", "");
        set(gui.head_main, "string", "  Price and forecast");
        return
    end
    r = app_state.analysis; d = app_state.data; n = d.n;
    restore_axes(ax, gui.ph_main);
    vis_lo = max(1, r.split_cal - r.n_test + 1);
    hist_x = (vis_lo:r.split_cal)'; hist_y = d.close(vis_lo:r.split_cal);
    vis_vals = [hist_y; r.y_true; r.y_pred; r.next_price];
    if isfield(r, "interval_low") & isfield(r, "interval_high") then
        vis_vals = [vis_vals; r.interval_low; r.interval_high];
    end
    pad = 0.08 * (max(vis_vals) - min(vis_vals) + 1e-9);
    ylo = min(vis_vals) - pad; yhi = max(vis_vals) + pad;
    labels = [];   // legend labels in creation order

    plot(hist_x, hist_y); style_last([115 128 150], 2, 1);
    labels = [labels, "Train"];
    plot([r.split_cal + 0.5, r.split_cal + 0.5], [ylo, yhi]); style_last([80 90 105], 1.5, 3);
    labels = [labels, "Split"];
    plot(r.test_idx, r.y_true); style_last([15 23 42], 2.5, 1);
    labels = [labels, "Actual"];
    plot(r.test_idx, r.y_pred); style_last([220 38 38], 2.5, 2);
    labels = [labels, "Predicted"];
    if app_state.show_ma then
        ma = moving_average(r.y_true, 20, r.ma_history);
        plot(r.test_idx, ma); style_last([37 99 235], 2, 4);
        labels = [labels, "20d MA"];
    end
    if isfield(r, "interval_low") & isfield(r, "interval_high") then
        plot([n + 1, n + 1], [r.interval_low, r.interval_high]);
        style_last([217 119 6], 2.5, 1);
        labels = [labels, interval_label(r)];
    end
    plot(n + 1, r.next_price, "d");
    e = gce(); e.children(1).mark_background = color(245, 158, 11);
    e.children(1).mark_foreground = color(146, 64, 14); e.children(1).mark_size = 9;
    labels = [labels, "Next day"];

    ax.data_bounds = [vis_lo, ylo; n + 4, yhi];
    ax.tight_limits = "on";
    set_date_ticks(ax, d.dates, vis_lo, n);
    ax.margins = [0.07, 0.03, 0.09, 0.17];
    ax.title.text = "Test window, with as many training days before it";
    ax.title.font_size = 3;
    ax.font_size = 3;
    cur_unit = "USD";
    if isfield(d, "currency") & d.currency <> "" then cur_unit = d.currency; end
    ax.y_label.text = "Price (" + cur_unit + ")"; ax.x_label.text = "Date (yy-mm-dd)";
    ax.x_label.font_size = 3; ax.y_label.font_size = 3;
    set(gui.key_main, "string", main_key_html(app_state.show_ma, r));
    set(gui.head_main, "string", "  Price and forecast: " + r.name);
endfunction


function draw_comparison_chart()
    // Grouped bars: single-split test RMSE and walk-forward mean RMSE.
    global gui app_state
    ax = gui.ax_cmp;
    if ~has(app_state.cmp) then
        clear_axes(ax, gui.ph_cmp, "No comparison yet - click Compare Models");
        return
    end
    M = app_state.cmp.M; lab = app_state.cmp.labels;
    nm = size(M, 1);
    restore_axes(ax, gui.ph_cmp);
    vals = [M(:, 1), M(:, 6)];
    bar(1:nm, vals, 0.7, "grouped");
    e = gce();
    e.children(2).background = color(43, 108, 176);    // first series: test window (steel blue)
    e.children(1).background = color(221, 107, 32);    // second series: walk-forward (warm amber)
    ymax = max(max(vals) * 1.55, 1e-6);
    ax.data_bounds = [0.4, 0; nm + 0.6, ymax];
    ax.tight_limits = "on";
    ax.font_size = 3;
    ax.x_ticks = tlist(["ticks", "locations", "labels"], (1:nm)', lab(:));
    for i = 1:nm
        y1 = vals(i, 1) + ymax * 0.018;
        y2 = vals(i, 2) + ymax * 0.018;
        if abs(vals(i, 1) - vals(i, 2)) < ymax * 0.065 then
            if vals(i, 2) >= vals(i, 1) then
                y2 = max(y2, y1 + ymax * 0.055);
            else
                y1 = max(y1, y2 + ymax * 0.055);
            end
        end
        xstring(i - 0.36, y1, msprintf("%.2f", vals(i, 1)));
        t = gce(); t.font_size = 3;
        xstring(i + 0.02, y2, msprintf("%.2f", vals(i, 2)));
        t = gce(); t.font_size = 3;
    end
    ax.margins = [0.15, 0.05, 0.10, 0.12];
    ax.title.text = "RMSE by model (lower is better)"; ax.title.font_size = 3;
    lg = legend(["Test window", "Walk-forward mean"], "in_upper_left"); lg.font_size = 3;
    ax.y_label.text = "RMSE"; ax.x_label.text = "";
    ax.y_label.font_size = 3;
endfunction


function draw_equity_chart()
    // Strategy vs buy & hold equity with BUY / SELL execution markers.
    global gui app_state
    ax = gui.ax_eq;
    if ~has(app_state.bt) then
        clear_axes(ax, gui.ph_eq, "No backtest yet - click Run Backtest");
        set(gui.key_eq, "string", "");
        return
    end
    bt = app_state.bt; r = app_state.analysis; d = app_state.data;
    n = size(bt.strategy_value, 1);
    restore_axes(ax, gui.ph_eq);
    x = (1:n)';
    plot(x, bt.buyhold_value); style_last([100 116 139], 2, 1);
    plot(x, bt.strategy_value); style_last([16 149 74], 2.5, 1);
    // Key goes above the plot: a legend inside it hides trades on some datasets.
    key = "<html>&nbsp;" + key_span("#64748b", "&#9472; Buy &amp; hold") + "&nbsp;&nbsp; " + key_span("#10954a", "&#9472; Strategy");
    // position(i) covers close i-1 to close i, so the trade is one day before it changes.
    pos = bt.position; next = [pos(2:$); pos($)];
    buys = find(next == 1 & pos == 0); sells = find(next == 0 & pos == 1);
    if ~isempty(buys) then
        plot(buys, bt.strategy_value(buys), "^");
        e = gce(); e.children(1).mark_background = color(34, 197, 94); e.children(1).mark_foreground = color(20, 83, 45);
        e.children(1).mark_size = 8; key = key + "&nbsp;&nbsp; " + key_span("#16a34a", "&#9650; BUY");
    end
    if ~isempty(sells) then
        plot(sells, bt.strategy_value(sells), "v");
        e = gce(); e.children(1).mark_background = color(239, 68, 68); e.children(1).mark_foreground = color(127, 29, 29);
        e.children(1).mark_size = 8; key = key + "&nbsp;&nbsp; " + key_span("#dc2626", "&#9660; SELL");
    end
    allv = [bt.strategy_value; bt.buyhold_value];
    span = max(allv) - min(allv) + 1e-9;
    ax.data_bounds = [1, min(allv) - 0.08 * span; n, max(allv) + 0.08 * span];
    ax.tight_limits = "on";
    ax.font_size = 3;
    eq_idx = unique(round(linspace(1, n, 4)));
    eq_idx = eq_idx(eq_idx >= 1 & eq_idx <= size(d.dates(r.test_idx), 1));
    eq_dates = d.dates(r.test_idx);
    ax.x_ticks = tlist(["ticks", "locations", "labels"], eq_idx(:), part(eq_dates(eq_idx), 3:10));
    ax.title.text = "Portfolio value on the test window (same period)"; ax.title.font_size = 3;
    cur_unit = "USD";
    if isfield(d, "currency") & d.currency <> "" then cur_unit = d.currency; end
    ax.y_label.text = "Value (" + cur_unit + ")"; ax.x_label.text = "";
    ax.y_label.font_size = 3;
    set(gui.key_eq, "string", key + "</html>");
    ax.margins = [0.12, 0.04, 0.08, 0.10];
endfunction


// ---------------------------------------------------------------------------
// Text panels
// ---------------------------------------------------------------------------
function a = current_assumptions()
    // Assumptions for the info panel; falls back to defaults when an edit
    // box is invalid so the panel never goes blank.
    global app_state
    [ok, p, msg] = read_params();
    if ~ok then
        p = struct("buy", 0.5, "sell", -0.5, "capital", 100000, "cost", 0, "slip", 0);
    end
    cfg = struct("capital", p.capital, "cost", p.cost, "slip", p.slip, "buy", p.buy, ..
                 "sell", p.sell, "split_ratio", app_state.split_ratio);
    a = assumptions_struct(app_state.data, app_state.dq, cfg);
endfunction


function mark_active_tab(tabs, active)
    global GUI_HEAD
    for t = tabs
        set(t, "fontweight", "normal", "backgroundcolor", [0.86 0.89 0.93], "foregroundcolor", [0.27 0.32 0.40]);
    end
    set(active, "fontweight", "bold", "backgroundcolor", GUI_HEAD, "foregroundcolor", [1 1 1]);
endfunction


function show_page(name)
    // Shows one view of the right-hand side and hides the other two. Every
    // panel keeps its content, so switching never recalculates anything.
    global gui app_state
    app_state.page = name;
    names = ["forecast", "compare", "backtest"];
    filled = [has(app_state.analysis), has(app_state.cmp), has(app_state.bt)];
    for k = 1:3
        on = names(k) == name;
        for w = gui.pages(k), set(w, "visible", tf_str(on)); end
        gui.charts(k).visible = tf_str(on & filled(k));
        ph = gui.placeholders(k);
        set(ph(1), "visible", tf_str(on & ~filled(k)));
        set(ph(2), "visible", tf_str(on & ~filled(k)));
    end
    mark_active_tab(gui.page_tabs, gui.page_tabs(find(names == name)));
endfunction


function print_charts(target)
    // The PDF holds all three charts, whichever view is open.
    global gui app_state
    page = app_state.page;
    filled = [has(app_state.analysis), has(app_state.cmp), has(app_state.bt)];
    boxes = [0.02 0.03 0.96 0.44; 0.02 0.52 0.46 0.44; 0.52 0.52 0.46 0.44];
    keys = ["Price: training (grey), actual (black), predicted (red), 20-day average (blue), next day (orange)"; ..
            "RMSE by model (lower is better)"; "Portfolio value: strategy (green), buy and hold (grey)"];
    kept = list(); titles = ["", "", ""];
    for k = 1:3
        kept($ + 1) = gui.charts(k).axes_bounds;
        gui.charts(k).axes_bounds = boxes(k, :);
        titles(k) = gui.charts(k).title.text;
        if filled(k) then gui.charts(k).title.text = keys(k); end
        gui.charts(k).visible = tf_str(filled(k));
    end
    err = "";
    try
        xs2pdf(gui.fig, target);
    catch
        err = lasterror();
    end
    for k = 1:3, gui.charts(k).axes_bounds = kept(k); gui.charts(k).title.text = titles(k); end
    show_page(page);
    if err <> "" then error(err); end
endfunction


function show_info_tab(name)
    // Forecast view: data quality, assumptions, interpretation or explanation.
    global gui app_state
    app_state.info_tab = name;
    if name == "asm" then
        set_list(gui.lb_info, app_state.info_asm); active = gui.tab_asm;
    elseif name == "interp" then
        set_list(gui.lb_info, app_state.info_interp); active = gui.tab_interp;
    elseif name == "ai" | name == "insights" then
        if size(app_state.info_ai, "*") <= 1 & has(app_state.analysis) then
            refresh_ai_insights();
        end
        set_list(gui.lb_info, app_state.info_ai); active = gui.tab_ai;
    else
        app_state.info_tab = "dq";
        set_list(gui.lb_info, app_state.info_dq); active = gui.tab_dq;
    end
    mark_active_tab(list(gui.tab_dq, gui.tab_asm, gui.tab_interp, gui.tab_ai), active);
endfunction


function refresh_dq()
    global gui app_state
    if ~has(app_state.data) then
        app_state.info_dq = ["No dataset loaded."];
    else
        app_state.dq = data_quality_summary(app_state.data, app_state.split_ratio);
        app_state.info_dq = format_data_quality(app_state.dq, dataset_label());
    end
    if app_state.info_tab == "dq" then show_info_tab("dq"); end
endfunction


function s = dataset_label()
    global app_state
    if app_state.custom_path <> "" then
        [folder, name, ext] = fileparts(app_state.custom_path);   // no folder: exports are shared, and it can hold a user name
        s = "Custom: " + name + ext;
    elseif has(app_state.data) & isfield(app_state.data, "source_mode") & app_state.data.source_mode == "MOCK_MARKET" then
        s = "MOCK " + app_state.data.symbol + " (" + app_state.data.exchange + ", synthetic fixture)";
    elseif has(app_state.data) & isfield(app_state.data, "source_mode") & app_state.data.source_mode == "LIVE_MARKET" then
        s = app_state.data.symbol + " (" + app_state.data.exchange + ", " + app_state.data.provider + ")";
    elseif app_state.dataset_idx <= size(app_state.dataset_labels, 2) then
        s = app_state.dataset_labels(app_state.dataset_idx);
    else
        s = "Dataset " + string(app_state.dataset_idx);
    end
endfunction


function refresh_assumptions()
    global gui app_state
    if ~has(app_state.data) then return; end
    app_state.info_asm = format_assumptions(current_assumptions());
    if app_state.info_tab == "asm" then show_info_tab("asm"); end
endfunction


function refresh_interpretation()
    global gui app_state
    if ~has(app_state.data) then
        app_state.info_interp = ["No dataset loaded."];
    else
        app_state.info_interp = format_analytical_interpretation(app_state.cmp, app_state.analysis, app_state.dq, app_state.bt);
    end
    if app_state.info_tab == "interp" then show_info_tab("interp"); end
endfunction


function refresh_ai_insights(allow_ai)
    global gui app_state
    if argn(2) < 1 then allow_ai = %f; end
    if ~has(app_state.data) then
        app_state.info_ai = ["No dataset loaded."];
    elseif ~has(app_state.analysis) then
        app_state.info_ai = ["No analysis yet.", " ", "1. Pick a dataset and model.", "2. Click Run Analysis.", "3. Click Explain Forecast or open the Explanation tab."];
    else
        [ok, p, msg] = read_params();
        if ~ok then p = struct("buy", 0.5, "sell", -0.5); end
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
        run_mode = "offline";
        if allow_ai then run_mode = app_state.ai_mode; end
        lines = ee_explain(app_state.data, app_state.analysis, nv_data, cmp_data, wf_data, bt_data, p, run_mode);
        app_state.info_ai = lines;
        app_state.ai_explanation = lines;
    end
    if app_state.info_tab == "ai" | app_state.info_tab == "insights" then show_info_tab("ai"); end
endfunction


function refresh_results()
    global gui app_state
    if ~has(app_state.analysis) then
        set_list(gui.lb_res, ["No analysis yet.", " ", "1. Pick a dataset and model.", "2. Click Run Analysis."]);
        return
    end
    sig = app_state.signal;
    set_list(gui.lb_res, format_model_results(app_state.analysis, app_state.naive, sig, has(app_state.cmp)));
endfunction


function refresh_comparison()
    global gui app_state
    if ~has(app_state.cmp) then
        set_list(gui.lb_cmp, ["No comparison yet.", " ", "Click Compare Models to evaluate Naive, LR, AR, ES, and Ridge", ..
                              "on the same data, split and test window."]);
        set_list(gui.lb_wf, ["No walk-forward validation yet.", " ", "Click Walk-Forward Validation (or Compare Models)."]);
    else
        c = app_state.cmp;
        set_list(gui.lb_cmp, [format_comparison(c); " "; format_ranking(c)]);
        set_list(gui.lb_wf, format_walk_forward(c.wf));
    end
endfunction


function refresh_backtest()
    global gui app_state
    if ~has(app_state.bt) then
        set_list(gui.lb_bt, ["No backtest yet.", " ", "Run Analysis first, then click Run Backtest."]);
        set(gui.strip, "string", "  Backtest summary: not run yet");
    else
        set_list(gui.lb_bt, format_backtest(app_state.bt, app_state.analysis.name));
        set(gui.strip, "string", "  " + format_backtest_headline(app_state.bt));
    end
endfunction


function refresh_all()
    global gui app_state
    refresh_dq(); refresh_assumptions(); refresh_interpretation(); refresh_ai_insights();
    refresh_results(); refresh_comparison(); refresh_backtest();
    gui.fig.immediate_drawing = "off";
    draw_main_chart(); draw_comparison_chart(); draw_equity_chart();
    show_page(app_state.page);
    gui.fig.immediate_drawing = "on";
    set_button_states();
endfunction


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


// ---------------------------------------------------------------------------
// Layout: all positions are normalized (origin bottom-left) so the dashboard
// scales with the window.
// ---------------------------------------------------------------------------
HEAD_H = 0.032;

function h = mk_text(str, x, y, w, hh, bold, align)
    global gui GUI_BG
    h = uicontrol(gui.fig, "style", "text", "string", str, "units", "normalized", ..
                  "position", [x y w hh], "backgroundcolor", GUI_BG, "fontsize", 12, ..
                  "fontname", "Segoe UI", "foregroundcolor", [0.12 0.18 0.26], ..
                  "horizontalalignment", align);
    if bold then set(h, "fontweight", "bold"); end
endfunction


function h = mk_head(str, x, y, w)
    // Section heading whose top edge is at y + HEAD_H.
    global gui GUI_HEAD HEAD_H
    h = uicontrol(gui.fig, "style", "text", "string", "  " + str, "units", "normalized", ..
                  "position", [x y w HEAD_H], "backgroundcolor", [1 1 1], ..
                  "foregroundcolor", GUI_HEAD, "fontweight", "bold", "fontsize", 15, ..
                  "fontname", "Segoe UI", "horizontalalignment", "left");
endfunction


function h = mk_side_head(str, x, y, w)
    // Heading in the control column: same type, no panel behind it.
    global GUI_BG
    h = mk_head(str, x, y, w);
    set(h, "string", str); set(h, "backgroundcolor", GUI_BG);
endfunction


function h = mk_edit(str, x, y, w, cb, tip)
    global gui
    h = uicontrol(gui.fig, "style", "edit", "string", str, "units", "normalized", ..
                  "position", [x y w 0.026], "backgroundcolor", [1 1 1], "fontsize", 12, ..
                  "fontname", "Segoe UI", "foregroundcolor", [0.08 0.12 0.20], ..
                  "callback", cb, "tooltipstring", tip);
endfunction


function h = mk_button(str, x, y, w, cb, tip, hh)
    global gui
    if argn(2) < 7 then hh = 0.034; end
    h = uicontrol(gui.fig, "style", "pushbutton", "string", str, "units", "normalized", ..
                  "position", [x y w hh], "fontsize", 12, "fontweight", "bold", ..
                  "fontname", "Segoe UI", "callback", cb, "tooltipstring", tip);
endfunction


function [lb, hd] = mk_list_panel(title, x, y, w, hh)
    // Heading + monospaced listbox filling the rest of the panel.
    global gui HEAD_H
    hd = mk_head(title, x, y + hh - HEAD_H, w);
    lb = uicontrol(gui.fig, "style", "listbox", "units", "normalized", ..
                   "position", [x y w hh - HEAD_H], "backgroundcolor", [1 1 1], ..
                   "fontname", "Monospaced", "fontsize", 13);
endfunction


function [ax, hd] = mk_axes_panel(title, x, y, w, hh)
    global HEAD_H
    hd = mk_head(title, x, y + hh - HEAD_H, w);
    ax = make_axes(x, y, w, hh - HEAD_H);
endfunction


// --- figure -----------------------------------------------------------------
scr = get(0, "screensize_px");
fig_w = min(1500, scr(3) - 20); fig_h = min(980, scr(4) - 60);
gui.fig = figure("figure_name", "StockVision V3 -- Stock Forecasting and Backtesting", ..
                 "position", [5, 5, fig_w, fig_h], "dockable", "off");
gui.fig.background = color(240, 242, 247);
gui.wrap_at = max(40, floor(fig_w * [0.350 0.432] / 8) - 4);   // rows in the results and information panels; a character is 8 px wide
toolbar(gui.fig.figure_id, "off");
for nm = ["File", "Tools", "Edit", "?"]
    delmenu(gui.fig.figure_id, nm);
end
for k = size(gui.fig.children, "*"):-1:1
    if gui.fig.children(k).type == "Axes" then delete(gui.fig.children(k)); end
end
gui.fig.immediate_drawing = "off";

m_file = uimenu(gui.fig, "label", "File");
uimenu(m_file, "label", "Fetch Real Market Data...", "callback", "on_fetch_market_data()");
uimenu(m_file, "label", "Load Custom CSV...", "callback", "on_load_custom_csv()");
uimenu(m_file, "label", "Export Results...", "callback", "on_export()");
uimenu(m_file, "label", "Exit", "callback", "close(gui.fig)");
m_analysis = uimenu(gui.fig, "label", "Analysis");
uimenu(m_analysis, "label", "Run Analysis", "callback", "on_run_analysis()");
uimenu(m_analysis, "label", "Compare Models", "callback", "on_compare()");
uimenu(m_analysis, "label", "Run Backtest", "callback", "on_run_backtest()");
uimenu(m_analysis, "label", "Walk-Forward Validation", "callback", "on_walk_forward()");
uimenu(m_analysis, "label", "Explain Forecast", "callback", "on_explain()");
m_help = uimenu(gui.fig, "label", "Help");
uimenu(m_help, "label", "Model Info", "callback", "on_model_info()");
uimenu(m_help, "label", "About", "callback", "on_about()");

// --- title band ---------------------------------------------------------------
gui.title = uicontrol(gui.fig, "style", "text", "string", "  StockVision", "units", "normalized", ..
    "position", [0 0.942 0.204 0.058], "backgroundcolor", GUI_HEAD, "foregroundcolor", [1 1 1], ..
    "fontsize", 24, "fontweight", "bold", "fontname", "Segoe UI", "horizontalalignment", "left");
gui.subtitle = uicontrol(gui.fig, "style", "text", "units", "normalized", ..
    "string", "Four forecasting models, each tested against a naive guess. For research, not financial advice.", ..
    "position", [0.204 0.942 0.796 0.058], "backgroundcolor", GUI_HEAD, "foregroundcolor", [0.82 0.88 0.98], ..
    "fontsize", 13, "fontname", "Segoe UI", "horizontalalignment", "left");

// --- left column: controls ------------------------------------------------------
LX = 0.008; LW = 0.190;
mk_side_head("Data", LX, 0.908, LW);
mk_text("Dataset or market feed", LX, 0.882, LW, 0.020, %f, "left");
gui.dataset_popup = uicontrol(gui.fig, "style", "popupmenu", "string", strcat(app_state.dataset_labels, "|"), ..
    "units", "normalized", "position", [LX 0.854 LW 0.026], "fontsize", 11, "fontname", "Segoe UI", "value", 1, ..
    "callback", "on_dataset_changed()", "tooltipstring", "Bundled synthetic datasets, real market data (Twelve Data), or offline mock");

mk_text("Symbol", LX, 0.826, 0.050, 0.020, %f, "left");
gui.ed_symbol = mk_edit("AAPL", LX + 0.050, 0.824, 0.054, "on_symbol_changed()", "Ticker symbol (e.g. AAPL, MSFT, INFY, RELIANCE)");
gui.btn_fetch = uicontrol(gui.fig, "style", "pushbutton", "string", "Fetch Live", "units", "normalized", ..
    "position", [LX + 0.108 0.822 0.082 0.028], "fontsize", 11, "fontweight", "bold", "fontname", "Segoe UI", ..
    "callback", "on_fetch_market_data()", "tooltipstring", "Fetch live daily market data via Twelve Data");

mk_text("Model", LX, 0.796, LW, 0.020, %f, "left");
gui.model_popup = uicontrol(gui.fig, "style", "popupmenu", ..
    "string", "Linear Regression|AR Time-Series|Exponential Smoothing|Ridge Regression (L2)", ..
    "units", "normalized", "position", [LX 0.768 LW 0.026], "fontsize", 11, "fontname", "Segoe UI", "value", 1, ..
    "callback", "on_model_changed()", "tooltipstring", "Model analysed by Run Analysis and Run Backtest (Compare always runs all 5 models)");

mk_side_head("Model settings", LX, 0.736, LW);
mk_text("Train / test split", LX, 0.712, LW, 0.020, %f, "left");
gui.split_slider = uicontrol(gui.fig, "style", "slider", "min", 0.5, "max", 0.95, "value", 0.8, ..
    "units", "normalized", "position", [LX 0.690 LW 0.020], "callback", "on_split_moved_wrapper()", ..
    "tooltipstring", "Share of rows used for training. The rest is the test window.");
gui.split_label = mk_text("Train/test split: 80% / 20%", LX, 0.668, LW, 0.020, %t, "left");
gui.cb_ma = uicontrol(gui.fig, "style", "checkbox", "string", "Show 20-day moving average", "value", 1, ..
    "units", "normalized", "position", [LX 0.640 LW 0.024], "fontsize", 11, "fontname", "Segoe UI", ..
    "backgroundcolor", GUI_BG, "callback", "on_ma_toggled()");
mk_text("AR lookback (days)", LX, 0.612, 0.125, 0.022, %f, "left");
gui.ed_lookback = mk_edit("10", 0.135, 0.612, 0.063, "on_model_params_changed()", "Past closes used by the AR model (2-60)");
mk_text("Walk-forward folds", LX, 0.584, 0.125, 0.022, %f, "left");
gui.ed_folds = mk_edit("5", 0.135, 0.584, 0.063, "on_model_params_changed()", "Requested folds (1-10); reduced automatically if data is short");
mk_text("Smoothing: alpha 0.30, beta 0.10 (fixed)", LX, 0.558, LW, 0.020, %f, "left");

mk_side_head("Backtest rules and costs", LX, 0.526, LW);
mk_text("Buy if forecast >= (%)", LX, 0.498, 0.125, 0.022, %f, "left");
gui.ed_buy = mk_edit("0.5", 0.135, 0.498, 0.063, "on_strategy_changed()", "BUY when predicted change is at least this percent");
mk_text("Sell if forecast <= (%)", LX, 0.470, 0.125, 0.022, %f, "left");
gui.ed_sell = mk_edit("-0.5", 0.135, 0.470, 0.063, "on_strategy_changed()", "SELL (exit) when predicted change is at most this percent");
mk_text("Starting capital", LX, 0.442, 0.125, 0.022, %f, "left");
gui.ed_capital = mk_edit("100000", 0.135, 0.442, 0.063, "on_strategy_changed()", "Initial portfolio value for the backtest");
mk_text("Transaction cost (%)", LX, 0.414, 0.125, 0.022, %f, "left");
gui.ed_cost = mk_edit("0.1", 0.135, 0.414, 0.063, "on_strategy_changed()", "Percent of portfolio value per executed trade");
mk_text("Slippage (%)", LX, 0.386, 0.125, 0.022, %f, "left");
gui.ed_slip = mk_edit("0.05", 0.135, 0.386, 0.063, "on_strategy_changed()", "Extra percent per executed trade");

mk_side_head("Run", LX, 0.352, LW);
gui.btn_run = mk_button("Run Analysis", LX, 0.306, LW, "on_run_analysis()", "Fit the selected model and evaluate it on the test window", 0.034);
set(gui.btn_run, "backgroundcolor", GUI_HEAD, "foregroundcolor", [1 1 1]);
gui.btn_compare = mk_button("Compare Models", LX, 0.268, LW, "on_compare()", "Naive vs LR vs AR vs ES vs Ridge on the same window, with ranking", 0.034);
gui.btn_backtest = mk_button("Run Backtest", LX, 0.230, LW, "on_run_backtest()", "Trade the model signals vs buy & hold (needs Run Analysis)", 0.034);
gui.btn_wf = mk_button("Walk-Forward Validation", LX, 0.192, LW, "on_walk_forward()", "Expanding-window CV for all 5 models (Naive, LR, AR, ES, Ridge)", 0.034);
mk_text("Explained by", LX, 0.160, 0.062, 0.022, %f, "left");
gui.ai_mode_popup = uicontrol(gui.fig, "style", "popupmenu", ..
    "string", "Offline (rules)|Google Gemini (cloud)", ..
    "units", "normalized", "position", [LX + 0.064, 0.158, LW - 0.064, 0.026], "fontsize", 12, "fontname", "Segoe UI", "value", 1, ..
    "callback", "on_ai_mode_changed()", "tooltipstring", "Offline: fixed rules, no AI. Cloud: text written by Google Gemini, needs your own key");
gui.btn_explain = mk_button("Explain Forecast", LX, 0.118, LW, "on_explain()", "Explain the current forecast in words", 0.034);
gui.btn_export = mk_button("Export Results", LX, 0.078, LW, "on_export()", "Save report (.txt) + CSV tables, a CSV, or chart PDF", 0.034);
gui.btn_info = mk_button("Model Info", LX, 0.040, 0.092, "on_model_info()", "Assumptions and limitations of the selected model", 0.032);
gui.btn_reset = mk_button("Reset", LX + 0.098, 0.040, 0.092, "on_reset()", "Restore default settings and clear results", 0.032);

// --- right area: dashboard panels ----------------------------------------------
RX = 0.204;
RW = 0.788;
function ph = mk_placeholder(x, y, w, hh)
    // White frame + centred grey text shown while a chart has no data yet.
    global gui
    fr = uicontrol(gui.fig, "style", "frame", "units", "normalized", "position", [x y w hh], ..
                   "backgroundcolor", [1 1 1]);
    tx = uicontrol(gui.fig, "style", "text", "string", "", "units", "normalized", ..
                   "position", [x, y + hh/2 - 0.015, w, 0.03], "backgroundcolor", [1 1 1], ..
                   "foregroundcolor", [0.45 0.50 0.58], "fontsize", 13, "fontweight", "bold", ..
                   "fontname", "Segoe UI", "horizontalalignment", "center");
    ph = list(fr, tx);
endfunction


// View tabs
gui.page_tabs = list();
tabs = ["Forecast", "forecast"; "Compare Models", "compare"; "Backtest", "backtest"];
tips = ["Price chart, model results, data quality and explanation"; "All models on the same test window, and walk-forward validation"; "Trading the forecast against buy and hold"];
for k = 1:3
    gui.page_tabs($ + 1) = uicontrol(gui.fig, "style", "pushbutton", "string", tabs(k, 1), "units", "normalized", ..
        "position", [RX + (k - 1) * 0.124, 0.900, 0.120, 0.034], "fontsize", 13, "fontname", "Segoe UI", ..
        "callback", "show_page(""" + tabs(k, 2) + """)", "tooltipstring", tips(k));
end

// Forecast view: price chart above, model results and the information tabs below
gui.head_main = mk_head("Price and forecast", RX, 0.892 - HEAD_H, RW);
gui.key_main = uicontrol(gui.fig, "style", "text", "string", "", "units", "normalized", ..
    "position", [RX 0.892 - HEAD_H - 0.028 RW 0.028], "backgroundcolor", [1 1 1], "fontsize", 13, ..
    "horizontalalignment", "left");
gui.ax_main = make_axes(RX, 0.470, RW, 0.422 - HEAD_H - 0.028);
[gui.lb_res, gui.head_res] = mk_list_panel("Model results", RX, 0.044, 0.350, 0.418);
[gui.lb_info, gui.head_info] = mk_list_panel("", 0.560, 0.044, 0.432, 0.418);
function h = mk_info_tab(str, k, name, tip)
    global gui HEAD_H
    h = uicontrol(gui.fig, "style", "pushbutton", "string", str, "units", "normalized", ..
        "position", [0.562 + (k - 1) * 0.1075, 0.462 - HEAD_H + 0.002, 0.1055, HEAD_H - 0.004], "fontsize", 12, ..
        "fontname", "Segoe UI", "callback", "show_info_tab(""" + name + """)", "tooltipstring", tip);
endfunction
gui.tab_dq = mk_info_tab("Data Quality", 1, "dq", "Rows, date range, missing/duplicate/invalid rows, train/test rows, anomalies");
gui.tab_asm = mk_info_tab("Assumptions", 2, "asm", "Capital, costs, slippage, signal lag, position rule, periods");
gui.tab_interp = mk_info_tab("Interpretation", 3, "interp", "What the results say, and what they do not");
gui.tab_ai = mk_info_tab("Explanation", 4, "ai", "Forecast explained in words, with model disagreement and uncertainty");
gui.ph_main = mk_placeholder(RX, 0.470, RW, 0.422 - HEAD_H);

// Compare view: table and chart above, walk-forward validation below
[gui.lb_cmp, gui.head_cmp] = mk_list_panel("Model comparison and ranking", RX, 0.470, 0.460, 0.422);
[gui.ax_cmp, gui.head_cmpchart] = mk_axes_panel("Error by model", 0.670, 0.470, 0.322, 0.422);
[gui.lb_wf, gui.head_wf] = mk_list_panel("Walk-forward validation", RX, 0.044, RW, 0.418);
gui.ph_cmp = mk_placeholder(0.670, 0.470, 0.322, 0.422 - HEAD_H);

// Backtest view: headline, equity curve, figures against buy and hold
gui.strip = uicontrol(gui.fig, "style", "text", "string", "  Backtest summary: not run yet", "units", "normalized", ..
    "position", [RX 0.852 RW 0.040], "backgroundcolor", GUI_STRIP_BG, "foregroundcolor", GUI_STRIP_FG, ..
    "fontsize", 14, "fontweight", "bold", "fontname", "Segoe UI", "horizontalalignment", "left");
gui.head_eq = mk_head("Portfolio value", RX, 0.844 - HEAD_H, 0.466);
gui.key_eq = uicontrol(gui.fig, "style", "text", "string", "", "units", "normalized", ..
    "position", [RX 0.844 - HEAD_H - 0.028 0.466 0.028], "backgroundcolor", [1 1 1], "fontsize", 13, ..
    "horizontalalignment", "left");
gui.ax_eq = make_axes(RX, 0.044, 0.466, 0.800 - HEAD_H - 0.028);
[gui.lb_bt, gui.head_bt] = mk_list_panel("Strategy against buy and hold", 0.676, 0.044, 0.316, 0.800);
gui.ph_eq = mk_placeholder(RX, 0.044, 0.466, 0.800 - HEAD_H);

gui.pages = list(list(gui.head_main, gui.key_main, gui.lb_res, gui.head_res, gui.lb_info, gui.head_info, ..
                      gui.tab_dq, gui.tab_asm, gui.tab_interp, gui.tab_ai), ..
                 list(gui.lb_cmp, gui.head_cmp, gui.head_cmpchart, gui.lb_wf, gui.head_wf), ..
                 list(gui.strip, gui.head_eq, gui.key_eq, gui.lb_bt, gui.head_bt));
gui.charts = list(gui.ax_main, gui.ax_cmp, gui.ax_eq);
// Scilab adds a default axes to every figure; its white box would show between the panels.
for k = 1:size(gui.fig.children, "*")
    c = gui.fig.children(k);
    if c.type == "Axes" & c <> gui.ax_main & c <> gui.ax_cmp & c <> gui.ax_eq then c.visible = "off"; c.filled = "off"; end
end
gui.placeholders = list(gui.ph_main, gui.ph_cmp, gui.ph_eq);

// --- status bar -------------------------------------------------------------------
gui.status = uicontrol(gui.fig, "style", "text", "string", "  Ready.", "units", "normalized", ..
    "position", [0 0 1 0.036], "backgroundcolor", GUI_STATUS_BG, "foregroundcolor", [0.10 0.16 0.26], ..
    "fontsize", 13, "fontweight", "bold", "fontname", "Segoe UI", "horizontalalignment", "left");


function on_split_moved_wrapper()
    // The slider fires continuously; on_slider_moved ignores unchanged values.
    on_slider_moved();
endfunction


// --- start -----------------------------------------------------------------------
if load_current_dataset() then
    refresh_all();
    show_info_tab("dq");
    set_status("Ready. Choose a model and click Run Analysis (or Compare Models).", "info");
else
    refresh_all();
end
gui.fig.immediate_drawing = "on";
