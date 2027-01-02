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

exec(APP_DIR + "gui_display.sce", -1);
exec(APP_DIR + "gui_actions.sce", -1);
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
gui.head_eq = mk_head("Portfolio value on the test window", RX, 0.844 - HEAD_H, 0.466);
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
