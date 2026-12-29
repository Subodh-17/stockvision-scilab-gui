// test_gui_workflow.sce -- scripted behavioural test of the integrated dashboard.
// Needs a display (Linux: xvfb-run -a scilab -nw -nb -f test_gui_workflow.sce). Quiet mode: no popups.
_DIR = "";
try
    _DIR = get_absolute_file_path("test_gui_workflow.sce");
catch
    _DIR = pwd() + filesep();
end
global gui_quiet gui app_state nfail; gui_quiet = %t;
exec(_DIR + "gui_app.sce", -1);
global nfail;
nfail = 0;
function ck(c, msg)
    global nfail
    if c then mprintf("OK   : %s\n", msg); else mprintf("FAIL : %s\n", msg); nfail = nfail + 1; end
endfunction
function r = en(h); r = get(h, "enable"); endfunction
function r = first_line(h); s_ = get(h, "string"); r = strsubst(s_(1), "&nbsp;", " "); endfunction

// Initial state
ck(has(app_state.data) & ~has(app_state.analysis), "launch: dataset loaded, no analysis yet");
ck(en(gui.btn_backtest) == "off" & en(gui.btn_export) == "off", "launch: Run Backtest and Export disabled until an analysis exists");
ck(en(gui.btn_run) == "on" & en(gui.btn_compare) == "on" & en(gui.btn_wf) == "on", "launch: Run/Compare/Walk-forward enabled");
ck(strindex(first_line(gui.lb_res), "No analysis yet") <> [], "launch: results panel shows the No-analysis-yet state");
one_fig = size(winsid(), "*");
ck(one_fig == 1, "launch: exactly ONE graphics window exists (found " + string(one_fig) + ")");

// LR / AR / ES each work and fill the integrated panels
for k = 1:3
    set(gui.model_popup, "value", k); on_model_changed();
    ck(~has(app_state.analysis), "model " + string(k) + ": changing model clears the previous analysis");
    on_run_analysis();
    ck(has(app_state.analysis) & app_state.analysis.metrics.rmse > 0, "model " + string(k) + ": Run Analysis -> " + app_state.analysis.name);
    ck(size(gui.ax_main.children, "*") >= 4, "model " + string(k) + ": main chart drawn inside the main figure");
    ck((strindex(get(gui.key_main, "string"), "95% range") <> []) == app_state.analysis.interval_calibrated, "model " + string(k) + ": chart key says 95% only for a calibrated range");
end
ck(size(winsid(), "*") == 1, "after 3 analyses: still exactly one window");
ck(en(gui.btn_backtest) == "on" & en(gui.btn_export) == "on", "after analysis: Run Backtest and Export enabled");

// Compare + walk-forward
on_compare();
ck(has(app_state.cmp) & size(app_state.cmp.M, 1) == 5 & or(app_state.cmp.labels == "Ridge"), "Compare Models: 5-model comparison filled (incl. Ridge)");
ck(size(gui.ax_cmp.children, "*") >= 2, "Compare Models: comparison chart drawn in the main figure");
on_walk_forward();
ck(app_state.cmp.wf.n_used == 5, "Walk Forward: 5 folds used");

// Backtest
on_run_backtest();
ck(has(app_state.bt) & size(gui.ax_eq.children, "*") >= 2, "Run Backtest: equity chart drawn inside the main figure");
ck(abs(app_state.bt.buyhold_final - app_state.bt.starting_capital * (1 - 0.0015) * app_state.analysis.y_true($) / app_state.analysis.y_true(1)) < 1e-6, ..
   "Run Backtest: buy & hold covers the same test window and pays the entry cost");
ck(size(winsid(), "*") == 1, "after backtest: still exactly one window");

// V3 Interpretation Tab & Info Navigation
show_info_tab("interp");
ck(get(gui.tab_interp, "fontweight") == "bold" & get(gui.tab_dq, "fontweight") == "normal" & get(gui.tab_asm, "fontweight") == "normal", "info tabs: Interpretation tab activates and bolds correctly");
ck(size(app_state.info_interp, 1) >= 15, "info tabs: Interpretation tab contains full quantitative commentary");
show_info_tab("asm");
ck(get(gui.tab_asm, "fontweight") == "bold" & get(gui.tab_interp, "fontweight") == "normal", "info tabs: Assumptions tab activates and bolds correctly");
show_info_tab("dq");
ck(get(gui.tab_dq, "fontweight") == "bold" & get(gui.tab_asm, "fontweight") == "normal", "info tabs: Data Quality tab activates and bolds correctly");

// Stale-result protection
set(gui.split_slider, "value", 0.7); on_slider_moved();
ck(~has(app_state.analysis) & ~has(app_state.cmp) & ~has(app_state.bt), "split change clears analysis, comparison and backtest");
ck(strindex(first_line(gui.lb_res), "No analysis yet") <> [], "split change: results panel back to No-analysis-yet");
ck(app_state.dq.train_rows == 210 & app_state.dq.test_rows == 90, "split change: data-quality train/test rows follow the slider (210/90)");
on_run_analysis(); on_compare(); on_run_backtest();
set(gui.dataset_popup, "value", 2); on_dataset_changed();
ck(~has(app_state.analysis) & ~has(app_state.cmp) & ~has(app_state.bt), "dataset change clears everything");
ck(strindex(app_state.dataset_files(2), "blue_chip") <> [] & has(app_state.data), "dataset change: Blue Chip loaded");
on_run_analysis(); on_compare();
set(gui.ed_lookback, "string", "15"); on_model_params_changed();
ck(~has(app_state.analysis) & ~has(app_state.cmp), "AR lookback change clears results");
on_run_analysis(); on_compare(); on_run_backtest();
set(gui.ed_cost, "string", "0.5"); on_strategy_changed();
ck(~has(app_state.bt) & has(app_state.analysis) & has(app_state.cmp), "cost change clears only the backtest");
set(gui.ed_folds, "string", "3"); on_model_params_changed();
ck(~has(app_state.cmp) & has(app_state.analysis), "fold-count change clears only the comparison");

// Input validation
set(gui.ed_buy, "string", "abc"); on_strategy_changed();
ck(strindex(get(gui.status, "string"), "Buy threshold must be a plain number") <> [], "invalid threshold -> clear status-bar error, no popup");
set(gui.ed_buy, "string", "0.5");
set(gui.ed_lookback, "string", "1"); on_model_params_changed();
ck(strindex(get(gui.status, "string"), "AR lookback") <> [], "invalid lookback -> clear status-bar error");
set(gui.ed_lookback, "string", "10"); on_model_params_changed();

// Export
on_run_analysis(); on_compare(); on_run_backtest();
exp_dir = TMPDIR + "/sv_export/"; mkdir(exp_dir);
m1 = export_to(exp_dir + "gui_export.txt");
m2 = export_to(exp_dir + "gui_export.txt");
ck(isfile(exp_dir + "gui_export.txt") & isfile(exp_dir + "gui_export_2.txt"), "Export: TXT written; a second export does not overwrite the first");
files = ls(exp_dir);
ck(size(grep(files, "_predictions.csv"), "*") >= 1 & size(grep(files, "_walkforward.csv"), "*") >= 1 & size(grep(files, "_backtest.csv"), "*") >= 1, "Export: companion CSV tables written");
export_to(exp_dir + "gui_export.csv");
ck(isfile(exp_dir + "gui_export.csv"), "Export: single CSV written");
export_to(exp_dir + "gui_charts.pdf");
ck(isfile(exp_dir + "gui_charts.pdf"), "Export: charts PDF written");
ck(size(winsid(), "*") == 1, "after exports: still exactly one window");
on_model_info(); ck(%t, "Model Info callback runs");

// Reset
on_reset();
ck(~has(app_state.analysis) & ~has(app_state.cmp) & ~has(app_state.bt) & app_state.dataset_idx == 1 & app_state.split_ratio == 0.8 & ..
   get(gui.ed_cost, "string") == "0.1" & app_state.ar_lookback == 10, "Reset: defaults restored and results cleared");
ck(en(gui.btn_backtest) == "off" & en(gui.btn_export) == "off", "Reset: Run Backtest / Export disabled again");
// Bad CSV is reported, not crashed
bad = TMPDIR + "/bad.csv"; mputl(["Date,Open,High,Low,Close,Vol"; "2024-01-01,1,2,1,1,5"], bad);
app_state.custom_path = bad; app_state.dataset_idx = 4;
ok = load_current_dataset();
ck(~ok & ~has(app_state.data), "bad CSV: load fails cleanly with an error, no crash");
// Dropped rows stay visible after loading
part_bad = TMPDIR + "/part_bad.csv"; pb = mgetl(app_state.dataset_files(3)); pb = pb(1:121); pb(9) = "2024-13-45,1,1,1,1,1"; mputl(pb, part_bad);
use_custom_csv(part_bad);
ck(strindex(get(gui.status, "string"), "Dropped 1 of 120 rows") <> [], "own CSV: the status bar keeps the dropped-row count after loading");
ck(max(abs(get(gui.status, "foregroundcolor") - [0.71 0.33 0.04])) < 0.01, "own CSV: data warnings are shown in amber");
// The explanation follows edited thresholds
on_run_analysis();
ck(app_state.signal.action == "NO SIGNAL" | (app_state.analysis.metrics.theil_u2 < 1 & app_state.analysis.wf_vs_naive < 1), "Run Analysis: a signal needs both the test and walk-forward");
app_state.analysis.metrics.theil_u2 = 0.9; app_state.analysis.wf_vs_naive = 0.9;   // only a model that passed shows its thresholds
set(gui.ed_buy, "string", "90"); set(gui.ed_sell, "string", "-90"); on_strategy_changed();
ck(strindex(strcat(app_state.info_ai, " "), app_state.signal.action) <> [] & strindex(strcat(app_state.info_ai, " "), "90.00%") <> [], "strategy change: the explanation is rebuilt with the new thresholds");
set(gui.ed_buy, "string", "0.5"); set(gui.ed_sell, "string", "-0.5"); on_strategy_changed();
// Gemini chosen without a key
key_a = getenv("STOCKVISION_AI_KEY", ""); key_b = getenv("GEMINI_API_KEY", "");
setenv("STOCKVISION_AI_KEY", ""); setenv("GEMINI_API_KEY", "");
set(gui.ai_mode_popup, "value", 2); on_ai_mode_changed(); on_explain();
ck(strindex(get(gui.status, "string"), "Gemini is not set up") <> [], "Explain Forecast: Gemini without a key says so");
set(gui.ai_mode_popup, "value", 1); on_ai_mode_changed();
if key_a <> "" then setenv("STOCKVISION_AI_KEY", key_a); end
if key_b <> "" then setenv("GEMINI_API_KEY", key_b); end
// The user's own CSV is the data in use whenever it is the selected entry
own = TMPDIR + "/own_prices.csv";
own_rows = mgetl(app_state.dataset_files(3)); mputl(own_rows(1:121), own);
use_custom_csv(own);
own_close = app_state.data.close;
ck(size(own_close, "*") == 120, "own CSV: loads its 120 rows");
own_i = get(gui.dataset_popup, "value");
match_ok = %t;
for k = [2, own_i, 1, own_i, 3, own_i, 4, own_i, 5, own_i, 6, own_i, 7, own_i, 8, own_i]
    set(gui.dataset_popup, "value", k); on_dataset_changed();
    if k == own_i then
        good = has(app_state.data) && isequal(app_state.data.close, own_close);
        good = good & dataset_label() == "Custom: own_prices.csv";
    elseif k >= 4 & k <= 6 then
        good = ~has(app_state.data);
    elseif k >= 7 then
        good = has(app_state.data) && app_state.data.n == 65;
        good = good & strindex(dataset_label(), "MOCK") == 1;
    else
        d_k = load_dataset(app_state.dataset_files(k));
        good = has(app_state.data) && isequal(app_state.data.close, d_k.close);
        good = good & dataset_label() == app_state.dataset_labels(k);
    end
    if ~good then match_ok = %f; mprintf("  choice %d: loaded data does not match its name\n", k); end
end
ck(match_ok, "own CSV: loaded rows match the shown name for all 9 choices, going back to the own CSV each time");
on_run_analysis(); on_compare(); on_run_backtest();
own_out = TMPDIR + "/sv_own/"; mkdir(own_out);
export_to(own_out + "own.txt");
own_txt = strcat(mgetl(own_out + "own.txt"), " ");
ck(strindex(own_txt, "Your CSV") <> [] & strindex(own_txt, "unknown currency") <> [] & strindex(own_txt, "USD") == [] & ..
   strindex(convstr(own_txt, "l"), "synth") == [], "own CSV: export names the user file and claims no synthetic source or USD");
own_snap = ee_build_snapshot(app_state.data, app_state.analysis, app_state.naive, app_state.cmp, [], app_state.bt, struct("buy", 0.5, "sell", -0.5));
own_prompt = strcat(ee_build_grounding_prompt(own_snap), " ");
ck(strindex(own_prompt, "Your CSV") <> [] & strindex(own_prompt, "USD") == [] & strindex(convstr(own_prompt, "l"), "synth") == [] & ..
   strindex(own_prompt, "own_prices") == [], "own CSV: Gemini prompt says Your CSV, not synthetic or USD, and leaves out the file name");
ck(strindex(gui.ax_main.y_label.text, "unknown currency") <> [], "own CSV: price axis does not claim USD");
// Market Data GUI Integration Verification
ck(isfield(gui, "ed_symbol") & isfield(gui, "btn_fetch"), "market data GUI: symbol edit box and Fetch button exist");
set(gui.dataset_popup, "value", 7); on_dataset_changed();
ck(has(app_state.data) & app_state.data.n == 65, "market data GUI: AAPL mock fixture loads with 65 bars");
ck(app_state.dq.provider == "StockVision Mock (synthetic)" & app_state.dq.symbol == "AAPL", "market data GUI: Data Quality shows the mock as synthetic");
ck(strindex(dataset_label(), "MOCK AAPL") == 1 & strindex(dataset_label() + strcat(app_state.info_dq, " "), "Twelve Data") == [], "market data GUI: mock data never credits Twelve Data");
on_run_analysis();
ck(has(app_state.analysis) & app_state.analysis.next_price > 0, "market data GUI: Run Analysis executes on AAPL market feed");
ck(strindex(gui.ax_main.y_label.text, "USD") <> [], "market data GUI: Y-axis label displays USD currency for AAPL");

set(gui.dataset_popup, "value", 8); on_dataset_changed();
ck(has(app_state.data) & app_state.data.symbol == "INFY", "market data GUI: INFY mock fixture loads with INFY symbol");
ck(app_state.dq.currency == "INR" & app_state.dq.exchange == "NSE", "market data GUI: INFY metadata reflects NSE exchange and INR currency");
on_run_analysis();
ck(strindex(gui.ax_main.y_label.text, "INR") <> [], "market data GUI: Y-axis label displays INR currency for Indian stock");

// Error handling in GUI (empty symbol)
set(gui.ed_symbol, "string", "");
on_fetch_market_data();
ck(strindex(get(gui.status, "string"), "symbol cannot be empty") <> [] | strindex(get(gui.status, "string"), "enter a ticker") <> [], "market data GUI: empty symbol fetch reports clear status-bar error");

// Missing API key non-disruptive handling
set(gui.ed_symbol, "string", "AAPL");
orig_env_key = getenv("TWELVE_DATA_API_KEY", "");
setenv("TWELVE_DATA_API_KEY", "");
function dummy_cfg = mda_load_config(p)
    dummy_cfg = mda_default_config();
endfunction
prev_data_n = app_state.data.n;
on_fetch_market_data();
ck(strindex(get(gui.status, "string"), "Twelve Data API key required") <> [], "market data GUI: missing API key reports clear status-bar error without modal crash");
ck(app_state.data.n == prev_data_n, "market data GUI: missing key fetch preserves existing dataset intact");
ck(strindex(app_state.info_dq(1), "MARKET DATA CONFIGURATION REQUIRED") <> [], "market data GUI: missing key displays setup instructions in Info panel");
use_custom_csv(own);
fetch_ok = %t;
try
    on_fetch_market_data();
catch
    fetch_ok = %f;
end
ck(fetch_ok & strindex(strcat(app_state.info_dq, " "), "own_prices.csv") <> [], "market data GUI: missing key with the own CSV loaded names that file, no crash");
clear mda_load_config;
global APP_DIR;
exec(APP_DIR + "market_data_adapter.sce", -1);
if orig_env_key <> "" then setenv("TWELVE_DATA_API_KEY", orig_env_key); end

on_reset();
ck(app_state.dataset_idx == 1 & has(app_state.data), "market data GUI: Reset restores synthetic baseline dataset");

// Audit Sprint Regression Checks
// 1. Live dataset dropdown selection clears stale synthetic data/analysis
on_run_analysis();
set(gui.dataset_popup, "value", 4); on_dataset_changed();
ck(~has(app_state.data) & ~has(app_state.analysis), "live dropdown: clears stale synthetic data and analysis until Fetch Live");

// 2. Compare ALWAYS evaluates all 5 models (Naive, LR, AR, ES, Ridge) regardless of selected model;
//    switching models preserves app_state.cmp AND adopts valid analysis for the selected model.
set(gui.dataset_popup, "value", 1); on_dataset_changed();
set(gui.model_popup, "value", 1); on_model_changed();
on_compare();
ck(has(app_state.cmp) & size(app_state.cmp.M, 1) == 5 & or(app_state.cmp.labels == "Ridge"), ..
   "5-model compare: selecting LR still evaluates all 5 models including Ridge");
switch_ok = %t;
exp_keys = ["LR", "AR", "ES", "RIDGE"];
for mk_i = [2, 3, 4, 1]
    set(gui.model_popup, "value", mk_i); on_model_changed();
    if ~has(app_state.cmp) | size(app_state.cmp.M, 1) <> 5 | ~has(app_state.analysis) | app_state.analysis.model_type <> exp_keys(mk_i) then
        switch_ok = %f;
    end
end
ck(switch_ok, "5-model switch: LR->AR->ES->RIDGE->LR preserves 5-model comparison and valid selected analysis");
set(gui.model_popup, "value", 4); on_model_changed();
wf_ridge_ok = %t;
try
    on_walk_forward();
catch
    wf_ridge_ok = %f;
end
ck(wf_ridge_ok & has(app_state.cmp) & size(app_state.cmp.M, 1) == 5, "model switch -> Ridge Walk Forward: no crash, keeps all 5 models");

// 3. Invalid edit field causes build_rep() to fail with clear validation message (not Unknown field)
set(gui.ed_buy, "string", "not_a_number");
bad_rep_msg = "";
try
    build_rep();
catch
    bad_rep_msg = strcat(lasterror(), " ");
end
ck(strindex(bad_rep_msg, "plain number") <> [] & strindex(bad_rep_msg, "Unknown field") == [], "build_rep(): reports validation error on invalid edit field");
set(gui.ed_buy, "string", "0.5");

// 4. BUG-09 alignment in GUI: Tech Growth (300 rows) + AR lookback=60 succeeds in Run Analysis, Compare & Walk Forward
set(gui.dataset_popup, "value", 1); on_dataset_changed();
set(gui.model_popup, "value", 2); on_model_changed();
set(gui.ed_lookback, "string", "60"); on_model_params_changed();
on_run_analysis();
ar60_an_ok = %f;
if has(app_state.analysis) then ar60_an_ok = (app_state.analysis.model_type == "AR" & app_state.analysis.n_train == 180); end
ck(ar60_an_ok, "BUG-09 GUI: Tech Growth n=300 AR(60) Run Analysis succeeds");
on_walk_forward();
ar60_wf_ok = %f;
if has(app_state.cmp) then ar60_wf_ok = (app_state.cmp.wf.n_used == 5 & app_state.cmp.wf.min_train == 137); end
ck(ar60_wf_ok, "BUG-09 GUI: Tech Growth n=300 AR(60) Walk Forward completes 5 folds (min_train=137, df>=16)");

// N-4: Uncommitted ed_folds edit invalidates stale cmp when Run Analysis runs
set(gui.ed_folds, "string", "3");
on_run_analysis();
ck(~has(app_state.cmp) & strindex(strcat(get(gui.lb_res, "string"), " "), "WALK-FORWARD&nbsp;DONE") == [], ..
   "N-4 GUI: uncommitted fold-count change clears stale WALK-FORWARD DONE comparison on Run Analysis");
set(gui.ed_folds, "string", "5"); on_model_params_changed();

// Result colours follow the action word, not the BUY threshold printed on the same line
thr_txt = "  (BUY >= 0.50%, SELL <= -0.50%)";
ck(strindex(to_html_lines("Signal:           BUY" + thr_txt), "color:#057a28") <> [], "signal colour: BUY is green");
ck(strindex(to_html_lines("Signal:           SELL" + thr_txt), "color:#c52222") <> [], "signal colour: SELL is red");
ck(strindex(to_html_lines("Signal:           HOLD" + thr_txt), "color:#b45309") <> [], "signal colour: HOLD is amber");
ck(strindex(to_html_lines("Signal:"), "color:#b45309") <> [] & strindex(to_html_lines("Signal:   "), "color:#b45309") <> [], "signal colour: bare Signal: line does not crash and uses amber");
ck(strindex(to_html_lines("Model status:     WALK-FORWARD DONE"), "color:") == [], "model status is not coloured as a success");

// 5. BUG-09 GUI: Impossible AR(60) on 120-row dataset fails cleanly without crashing or false WALK-FORWARD DONE label or LR contamination
csv120 = TMPDIR + "/gui_120_bug09.csv";
l120 = ["Date,Open,High,Low,Close,Volume"];
for kk = 1:120
    cc = 100 + 2 * sin(kk * 0.25) + 0.05 * kk;
    mm_k = 1 + floor((kk - 1) / 28); dd_k = modulo(kk - 1, 28) + 1;
    l120 = [l120; msprintf("2024-%02d-%02d,%.4f,%.4f,%.4f,%.4f,1000", mm_k, dd_k, cc, cc+1, cc-1, cc)];
end
mputl(l120, csv120);
use_custom_csv(csv120);
set(gui.model_popup, "value", 2); on_model_changed();
set(gui.ed_lookback, "string", "10"); on_model_params_changed();
on_walk_forward();
ck(has(app_state.cmp) & strindex(strcat(get(gui.lb_res, "string"), " "), "WALK-FORWARD&nbsp;DONE") <> [], "BUG-09 GUI: valid 120-bar AR(10) establishes WALK-FORWARD DONE baseline");
// Edit lookback to 60 without pressing Enter and trigger Walk Forward -> must invalidate old cmp & not show WALK-FORWARD DONE
set(gui.ed_lookback, "string", "60");
on_walk_forward();
ck(~has(app_state.cmp) & strindex(strcat(get(gui.lb_res, "string"), " "), "WALK-FORWARD&nbsp;DONE") == [] & ..
   strindex(get(gui.status, "string"), "Walk-forward failed:") <> [], ..
   "BUG-09 GUI: invalid AR(60) Walk Forward clears old WALK-FORWARD DONE state and reports error cleanly");

// Run LR at lb=60 -> LR succeeds independently, Compare fails without corrupting LR
set(gui.model_popup, "value", 1); on_model_changed();
on_run_analysis();
lr_indep_ok = %f;
if has(app_state.analysis) then lr_indep_ok = (app_state.analysis.model_type == "LR"); end
ck(lr_indep_ok, "BUG-09 GUI: LR Run Analysis unaffected by AR(60)");
on_compare();
lr_kept_ok = %f;
if has(app_state.analysis) then lr_kept_ok = (app_state.analysis.model_type == "LR"); end
ck(~has(app_state.cmp) & lr_kept_ok & ..
   strindex(strcat(get(gui.lb_res, "string"), " "), "WALK-FORWARD&nbsp;DONE") == [], ..
   "BUG-09 GUI: failing AR(60) Compare keeps LR READY without WALK-FORWARD DONE contamination");

// 6. F-10 fix: invalid unused strategy field (Buy threshold="abc") does NOT block Compare or Walk Forward
set(gui.dataset_popup, "value", 1); on_dataset_changed();
set(gui.ed_lookback, "string", "10"); on_model_params_changed();
invalidate("all");
set(gui.ed_buy, "string", "abc");
on_compare();
ck(has(app_state.cmp) & strindex(strcat(get(gui.lb_cmp, "string"), " "), "No comparison yet") == [], ..
   "F-10 GUI: invalid unused strategy field does not block Compare Models when no analysis exists");
invalidate("all");
on_walk_forward();
ck(has(app_state.cmp) & has(app_state.analysis), ..
   "F-10 GUI: invalid unused strategy field does not block Walk Forward when no analysis exists");
set(gui.ed_buy, "string", "0.5");

// 6b. P2-7 & P3-6: model switch clears stale backtest & invalid strategy field reports error cleanly
set(gui.dataset_popup, "value", 1); on_dataset_changed();
set(gui.model_popup, "value", 1); on_model_changed();
on_run_analysis(); on_compare(); on_run_backtest();
ck(has(app_state.bt), "P2-7 setup: backtest populated before model switch");
eq_types = []; for eq_c = gui.ax_eq.children, eq_types = [eq_types, eq_c.type]; end
eq_b = gui.ax_eq.data_bounds; eq_v = [app_state.bt.strategy_value; app_state.bt.buyhold_value];
ck(~or(eq_types == "Legend") & strindex(get(gui.key_eq, "string"), "Strategy") <> [] & min(eq_v) > eq_b(1, 2) & max(eq_v) < eq_b(2, 2), ..
   "Equity chart: key sits above the plot, so no legend can hide curves or trades");
set(gui.model_popup, "value", 4); on_model_changed();
ck(~has(app_state.bt) & has(app_state.cmp) & has(app_state.analysis) & app_state.analysis.model_type == "RIDGE", ..
   "P2-7 GUI: switching models after comparison clears stale backtest while preserving 5-model cmp");
set(gui.ed_buy, "string", "abc");
set(gui.model_popup, "value", 2); on_model_changed();
ck(strindex(get(gui.status, "string"), "Invalid strategy parameter") <> [] & ~has(app_state.analysis), ..
   "P3-6 GUI: invalid strategy field on model switch shows validation error instead of silently using defaults");
set(gui.ed_buy, "string", "0.5");

// 7. F-2 + BUG-08 GUI: Gemini cloud mode triggers zero host/http calls on ordinary actions and zero URL/temp/status leak on Explain
setenv("STOCKVISION_AI_KEY", "AIzaSy_GUI_ADVERSARIAL_777");
global g_host_cnt g_post_cnt g_post_url g_post_hdrs;
g_host_cnt = 0; g_post_cnt = 0; g_post_url = ""; g_post_hdrs = [];
funcprot(0);
function st_gh = host(c_gh)
    global g_host_cnt; g_host_cnt = g_host_cnt + 1; st_gh = 99;
endfunction
function [rv_g, hc_g] = ee_http_post_json(u_g, h_g, b_g, t_g)
    global g_post_cnt g_post_url g_post_hdrs
    g_post_cnt = g_post_cnt + 1; g_post_url = u_g; g_post_hdrs = h_g;
    rv_g = struct("error", struct("message", "Mocked GUI failure with key=AIzaSy_GUI_ADVERSARIAL_777"));
    hc_g = 403;
endfunction

show_info_tab("ai");
set(gui.ai_mode_popup, "value", 2); on_ai_mode_changed();
ck(g_host_cnt == 0 & g_post_cnt == 0, "F-7 GUI privacy: switching to AI mode on AI tab makes 0 HTTP/host calls");
on_run_analysis(); on_compare(); on_walk_forward(); on_run_backtest();
set(gui.ed_buy, "string", "0.6"); on_strategy_changed();
set(gui.ed_buy, "string", "0.5");
show_info_tab("ai"); show_info_tab("dq");
ck(g_host_cnt == 0 & g_post_cnt == 0, "F-2 GUI isolation: ordinary actions in AI mode make 0 host and 0 HTTP calls");
ck(isfield(gui, "key_eq"), "F-7 GUI equity chart: uses header key strip above the plot");

on_explain();
f_tmp1 = TMPDIR + filesep() + "sv_ai_req.json";
f_tmp2 = TMPDIR + filesep() + "sv_ai_resp.txt";
ck(g_host_cnt == 0 & g_post_cnt == 1, "F-2 GUI Explain: uses single native http_post call with 0 host calls");
ck(strindex(g_post_url, "AIzaSy_GUI_ADVERSARIAL_777") == [] & strindex(g_post_url, "key=") == [] & ..
   or(g_post_hdrs == "x-goog-api-key: AIzaSy_GUI_ADVERSARIAL_777"), ..
   "F-2 GUI Explain: omits key from URL and authenticates via x-goog-api-key header");
ck(strindex(get(gui.status, "string"), "ADVERSARIAL_777") == [] & ..
   strindex(strcat(app_state.info_ai, " "), "ADVERSARIAL_777") == [] & ~isfile(f_tmp1) & ~isfile(f_tmp2), ..
   "F-2 GUI Explain: failure fallback leaks zero secrets in status/panel and leaves zero TMPDIR files");

setenv("STOCKVISION_AI_KEY", "");
clear host ee_http_post_json;
global APP_DIR;
exec(APP_DIR + "explanation_engine.sce", -1);

on_reset();

// 8. Twelve Data configuration diagnostics & mocked live India NSE (INFY) fetch in GUI
set(gui.dataset_popup, "value", 5); on_dataset_changed();
ck(app_state.symbol == "INFY" & app_state.exchange == "NSE" & ~has(app_state.data), "TD GUI config: Live NSE selects INFY placeholder without stale data");

// 8a. Malformed JSON config shows configuration error (NOT misleading missing-key message)
funcprot(0);
function dummy_cfg = mda_load_config(p)
    dummy_cfg = mda_default_config();
    dummy_cfg.config_source = "C:/fake/config/market_data_config.json";
    dummy_cfg.config_error = "Malformed JSON config at: C:/fake/config/market_data_config.json";
endfunction
on_fetch_market_data();
st_mal = get(gui.status, "string");
dq_mal = strcat(app_state.info_dq, " ");
ck(strindex(st_mal, "Malformed JSON config") <> [] & strindex(st_mal, "API key required") == [], ..
   "TD GUI config: malformed JSON displays real config error (not misleading missing-key message)");
ck(strindex(dq_mal, "MARKET DATA CONFIGURATION ERROR") <> [] & strindex(dq_mal, "No Dataset Loaded") <> [], ..
   "TD GUI config: empty Live placeholder Info panel avoids false active-dataset claim");

// 8b. Mocked valid config + mocked http_get on Live India NSE (INFY) uses header auth & zero key leakage
function dummy_cfg = mda_load_config(p)
    dummy_cfg = mda_default_config();
    dummy_cfg.api_key = "TD_GUI_DUMMY_SECRET_42";
    dummy_cfg.cache_enabled = %f;
    dummy_cfg.config_source = "mocked_test_config";
endfunction
global g_td_http_url g_td_http_hdrs g_td_http_tmo g_td_http_fol g_td_http_verb g_td_http_nargs g_td_http_mode;
g_td_http_url = ""; g_td_http_hdrs = []; g_td_http_tmo = -1; g_td_http_fol = %t; g_td_http_verb = %t; g_td_http_nargs = 0; g_td_http_mode = "ok";
function [r_td, hc_td] = http_get(u_td, headers, timeout, follow, verbose)
    global g_td_http_url g_td_http_hdrs g_td_http_tmo g_td_http_fol g_td_http_verb g_td_http_nargs g_td_http_mode APP_DIR;
    g_td_http_nargs = argn(2);
    g_td_http_url = u_td;
    g_td_http_hdrs = headers;
    g_td_http_tmo = timeout;
    g_td_http_fol = follow;
    g_td_http_verb = verbose;
    if g_td_http_mode == "auth401" then
        hc_td = 401;
        r_td = "{""status"":""error"",""code"":401,""message"":""prefix=TD_GUI_DU... suffix=...secret_42""}";
        return;
    elseif g_td_http_mode == "redir302" then
        hc_td = 302;
        r_td = strcat(mgetl(APP_DIR + "sample_data/mock_market_data/mock_twelvedata_infy_nse.json"), "");
        return;
    end
    hc_td = 200;
    if g_td_http_mode == "nyse" then
        r_td = strcat(mgetl(APP_DIR + "sample_data/mock_market_data/mock_twelvedata_aapl.json"), "");
        r_td = strsubst(strsubst(r_td, """AAPL""", """JPM"""), """NASDAQ""", """NYSE""");
        return;
    end
    r_td = strcat(mgetl(APP_DIR + "sample_data/mock_market_data/mock_twelvedata_infy_nse.json"), "");
endfunction
on_fetch_market_data();
ck(has(app_state.data) & app_state.data.symbol == "INFY" & app_state.data.exchange == "NSE" & ..
   app_state.data.source_mode == "LIVE_MARKET", "TD GUI fetch: INFY NSE live fetch succeeds with resolved config");
ck(g_td_http_nargs == 5 & g_td_http_fol == %f & g_td_http_verb == %f & g_td_http_tmo == 15 & ..
   strindex(g_td_http_url, "https://api.twelvedata.com/time_series") == 1 & ..
   strindex(g_td_http_url, "exchange=NSE") <> [] & strindex(convstr(g_td_http_url, "l"), "apikey") == [] & ..
   strindex(g_td_http_url, "TD_GUI_DUMMY_SECRET_42") == [] & or(g_td_http_hdrs == "Authorization: apikey TD_GUI_DUMMY_SECRET_42") & ..
   strindex(get(gui.status, "string"), "TD_GUI_DUMMY_SECRET_42") == [] & ..
   strindex(strcat(app_state.info_dq, " "), "TD_GUI_DUMMY_SECRET_42") == [], ..
   "TD GUI fetch: enforces follow=%f, verbose=%f, timeout=15, HTTPS api.twelvedata.com, header auth, and zero secret leakage");

// 8c. Provider 401 echoing standalone prefix & lowercase suffix (not covered by Authorization regex), and 302 redirect fail gracefully
g_td_http_mode = "auth401";
on_fetch_market_data();
ck(strindex(get(gui.status, "string"), "Fetch failed:") <> [] & ..
   strindex(get(gui.status, "string"), "TD_GUI_DUMMY_SECRET_42") == [] & ..
   strindex(get(gui.status, "string"), "TD_GUI_DU") == [] & ..
   strindex(convstr(get(gui.status, "string"), "l"), "secret_42") == [] & ..
   strindex(strcat(app_state.info_dq, " "), "TD_GUI_DUMMY_SECRET_42") == [], ..
   "TD GUI fetch: 401 provider auth error masks >=8-char prefix and lowercase suffix outside Authorization line");
g_td_http_mode = "redir302";
on_fetch_market_data();
ck(strindex(get(gui.status, "string"), "Fetch failed:") <> [] & strindex(get(gui.status, "string"), "302") <> [], ..
   "TD GUI fetch: 302 redirect is blocked cleanly in GUI workflow");

// 8c-2. US option sends no exchange, so NYSE tickers load; a non-US listing is refused
set(gui.dataset_popup, "value", 4); on_dataset_changed();
set(gui.ed_symbol, "string", "JPM"); g_td_http_mode = "nyse";
on_fetch_market_data();
ck(strindex(g_td_http_url, "symbol=JPM") <> [] & strindex(g_td_http_url, "exchange=") == [] && has(app_state.data) && ..
   app_state.data.exchange == "NYSE" & strindex(get(gui.status, "string"), "NYSE") <> [], "TD GUI fetch: US option loads a NYSE ticker");
set(gui.dataset_popup, "value", 4); on_dataset_changed();
set(gui.ed_symbol, "string", "INFY"); g_td_http_mode = "ok";
on_fetch_market_data();
ck(~has(app_state.data) & strindex(get(gui.status, "string"), "not a US exchange") <> [], "TD GUI fetch: US option refuses a non-US listing");
set(gui.dataset_popup, "value", 5); on_dataset_changed();
clear mda_load_config http_get g_td_http_url g_td_http_hdrs g_td_http_tmo g_td_http_fol g_td_http_verb g_td_http_nargs g_td_http_mode;
global APP_DIR;
exec(APP_DIR + "market_data_adapter.sce", -1);

// 8d. Real mda_load_config() in GUI ignores JSON allow_loopback_base_url:true with 0 HTTP calls to 127.0.0.1
iso_8d = TMPDIR + filesep() + "sv_gui_iso_8d" + filesep();
mkdir(iso_8d);
mkdir(iso_8d + "config");
mputl("{""provider"":""twelvedata"",""api_key"":""TD_GUI_DUMMY_SECRET_42"",""base_url"":""http://127.0.0.1:18080"",""allow_loopback_base_url"":true}", iso_8d + "config" + filesep() + "market_data_config.json");
funcprot(0);
function p8d = mda_project_root(); global iso_8d; p8d = iso_8d; endfunction
global g_8d_calls iso_8d; g_8d_calls = 0;
function [r8d, h8d] = http_get(u, h, t, f, v); global g_8d_calls; g_8d_calls = g_8d_calls + 1; r8d = ""; h8d = 200; endfunction
on_fetch_market_data();
ck(g_8d_calls == 0 & strindex(get(gui.status, "string"), "Fetch failed:") <> [] & ..
   strindex(get(gui.status, "string"), "TD_GUI_DUMMY_SECRET_42") == [], ..
   "TD GUI boundary: real mda_load_config ignores allow_loopback_base_url=true with 0 loopback HTTP calls");
mdelete(iso_8d + "config" + filesep() + "market_data_config.json");
rmdir(iso_8d + "config");
rmdir(iso_8d);
clear mda_project_root http_get g_8d_calls iso_8d;
exec(APP_DIR + "market_data_adapter.sce", -1);
on_reset();

// 9. Views: one visible at a time, actions open their own, switching keeps results
ck(app_state.page == "backtest" | app_state.page == "forecast" | app_state.page == "compare", "views: one is always open");
set(gui.dataset_popup, "value", 1); on_dataset_changed();
on_run_analysis();
ck(get(gui.lb_res, "visible") == "on" & get(gui.lb_cmp, "visible") == "off" & get(gui.lb_bt, "visible") == "off" & gui.ax_main.visible == "on", "views: Run Analysis opens Forecast and hides the others");
on_compare();
ck(get(gui.lb_cmp, "visible") == "on" & get(gui.lb_res, "visible") == "off" & gui.ax_cmp.visible == "on" & gui.ax_main.visible == "off", "views: Compare Models opens its view");
show_page("backtest");
ck(gui.ax_eq.visible == "off" & get(gui.ph_eq(2), "visible") == "on", "views: Backtest without a run shows its empty message");
on_run_backtest();
ck(gui.ax_eq.visible == "on" & get(gui.ph_eq(2), "visible") == "off" & get(gui.strip, "visible") == "on", "views: Run Backtest shows the equity chart");
n_kids = size(gui.ax_main.children, "*"); box = gui.ax_eq.axes_bounds;
pdf_msg = export_to(TMPDIR + "/sv_views.pdf");
ck(isfile(TMPDIR + "/sv_views.pdf") & app_state.page == "backtest" & and(gui.ax_eq.axes_bounds == box) & gui.ax_main.visible == "off", "views: the PDF export leaves the open view as it was");
mdelete(TMPDIR + "/sv_views.pdf");
show_page("forecast");
ck(size(gui.ax_main.children, "*") == n_kids & has(app_state.bt) & has(app_state.cmp), "views: switching keeps every result");
w = wrap_lines(["Signal:         NO SIGNAL  (not shown to beat the naive guess in both the test and walk-forward)"; "short"], 60);
ck(max(length(w)) <= 60 & w($) == "short" & part(w(2), 1:16) == blanks(16) & strindex(strcat(w, " "), "walk-forward)") <> [], "text panels: long rows wrap under their text and lose no words");
on_reset();

mprintf("\nGUI VERIFICATION: %d failure(s)\n", nfail);
if nfail > 0 then
    mprintf("FAIL: GUI workflow verification failed with %d failure(s).\n", nfail);
    exit(1);
else
    exit(0);
end
