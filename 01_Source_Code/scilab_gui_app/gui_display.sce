// ============================================================================
// gui_display.sce -- colours, charts, panels and tables
// Loaded by gui_app.sce; not meant to be run alone.
// ============================================================================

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
    // Characters per row at the current window width: 8 px each, less the scroll bar.
    wrap_at = max(40, floor(gui.fig.axes_size(1) * [0.350 0.432] / 8) - 5);
    if h == gui.lb_res then lines = wrap_lines(lines, wrap_at(1)); end
    if h == gui.lb_info then lines = wrap_lines(lines, wrap_at(2)); end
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
    // ~6 evenly spaced date labels along the x axis.
    idx = unique(round(linspace(x_lo, x_hi, 6)));
    idx = idx(idx >= 1 & idx <= size(dates, 1));
    labs = part(dates(idx), 1:10);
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
    ax.margins = [0.07, 0.04, 0.05, 0.17];
    ax.title.text = "";   // the heading says it: a title here touches the colour key
    ax.font_size = 3;
    cur_unit = "USD";
    if isfield(d, "currency") & d.currency <> "" then cur_unit = d.currency; end
    ax.y_label.text = "Price (" + cur_unit + ")"; ax.x_label.text = "Date";
    ax.x_label.font_size = 3; ax.y_label.font_size = 3;
    set(gui.key_main, "string", main_key_html(app_state.show_ma, r));
    set(gui.head_main, "string", "  Price and forecast: " + r.name + " (test window, with as many training days before it)");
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
    ax.x_ticks = tlist(["ticks", "locations", "labels"], eq_idx(:), part(eq_dates(eq_idx), 1:10));
    ax.title.text = "";
    cur_unit = "USD";
    if isfield(d, "currency") & d.currency <> "" then cur_unit = d.currency; end
    ax.y_label.text = "Value (" + cur_unit + ")"; ax.x_label.text = "";
    ax.y_label.font_size = 3;
    set(gui.key_eq, "string", key + "</html>");
    ax.margins = [0.12, 0.07, 0.04, 0.10];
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
