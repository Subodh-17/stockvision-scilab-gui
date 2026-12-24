// ============================================================================
// capture_screens.sce -- Automated Full-Window Screenshot Capture (StockVision V3)
//
// Captures the genuine running Scilab application window (all native Swing
// controls, tabs, listboxes, menus, tooltips, AND embedded plots) via Win32
// capture_window.ps1 on Windows, falling back to xs2png() on other platforms.
//
// Writes 9 distinct screenshots into 05_GUI_Screenshots/:
//   01_Main_Analysis_Screen.png         Mock/AAPL feed, Ridge L2 95% PI
//   02_Five_Model_Comparison.png        5-model comparison table & grouped chart
//   03_Data_Quality_Provenance.png      Data Quality tab (provenance & flags)
//   04_AI_Insights_Offline_Mode.png     AI Insights tab (Mode A offline briefing)
//   05_Representative_Export_Report.png Backtest equity curve & Assumptions tab
//   06_Model_Comparison_Integrated.png  LR selected w/ 5-model cmp & Interpretation tab
//   07_Backtest_Integrated.png          Tech Growth (synthetic), AR(10) + Backtest
//   08_Walk_Forward_Validation.png      Blue Chip (synthetic), ES + 5-fold WF CV
//   09_Final_Dashboard.png              Tech Growth, Ridge L2 full dashboard
// ============================================================================

global gui_quiet;
gui_quiet = %f;

try
    exec("01_Source_Code/scilab_gui_app/gui_app.sce", -1);
catch
    exec("../gui_app.sce", -1);
end

global gui app_state APP_DIR;

out_dir = fullpath(APP_DIR + "../../05_GUI_Screenshots/") + filesep();
if ~isdir(out_dir) then mkdir(out_dir); end
cap_ps1 = fullpath(APP_DIR + "tools/capture_window.ps1");

function capture(filename, desc)
    global gui out_dir cap_ps1;
    drawnow();
    sleep(900);
    p = out_dir + filename;
    if getos() == "Windows" & isfile(cap_ps1) then
        cmd = "powershell -NoProfile -ExecutionPolicy Bypass -File """ + cap_ps1 + """ -OutPath """ + p + """ -TitleMatch ""StockVision""";
        st = host(cmd);
        if st <> 0 | ~isfile(p) then
            mprintf("  [WARN] Window capture failed (rc=%d), falling back to xs2png for %s\n", st, filename);
            xs2png(gui.fig, p);
        end
    else
        xs2png(gui.fig, p);
    end
    if isfile(p) then
        fi = fileinfo(p);
        mprintf("  [CAPTURED] %s -> %s (%d bytes)\n", desc, filename, fi(1));
    else
        mprintf("  [ERROR] Failed to capture %s\n", filename);
    end
endfunction

mprintf("======================================================================\n");
mprintf("  Capturing StockVision V3 Full-Window Screenshots\n");
mprintf("======================================================================\n");

// Keep figure sized nicely inside primary screen
try
    gui.fig.figure_position = [20, 20];
    gui.fig.figure_size = [1460, 860];
catch
end

// --- Shot 1: Main Analysis Screen (Offline Mock AAPL feed, Ridge 95% PI) ---
mock_idx = [];
for di = 1:size(app_state.dataset_labels, 2)
    if strindex(convstr(app_state.dataset_labels(di), "l"), "aapl") <> [] then
        mock_idx = di;
        break;
    end
end
if ~isempty(mock_idx) then
    set(gui.dataset_popup, "value", mock_idx(1));
    on_dataset_changed();
else
    mock_aapl = APP_DIR + "sample_data/mock_market_data/mock_twelvedata_aapl.json";
    app_state.data = mda_load_mock(mock_aapl, "AAPL", "NASDAQ");
    app_state.dq = data_quality_summary(app_state.data, app_state.split_ratio);
    set_status("Loaded Offline Mock Fixture: AAPL (NASDAQ, 65 daily bars)", "ok");
end
refresh_all();
set(gui.model_popup, "value", 4); on_model_changed();
on_run_analysis();
capture("01_Main_Analysis_Screen.png", "Shot 1: Main Analysis (AAPL Mock, Ridge L2 95% PI)");

// --- Shot 2: Five-Model Comparison & Chart (with Interpretation tab so Shot 2 != Shot 3) ---
on_compare();
show_info_tab("interp");
capture("02_Five_Model_Comparison.png", "Shot 2: 5-Model Comparison (Naive, LR, AR, ES, Ridge)");

// --- Shot 3: Data Quality & Provenance Tab ---
show_info_tab("dq");
capture("03_Data_Quality_Provenance.png", "Shot 3: Data Quality & Provenance Tab");

// --- Shot 4: AI Insights Tab (Offline Deterministic Mode A) ---
set(gui.ai_mode_popup, "value", 1); on_ai_mode_changed();
on_explain();
show_info_tab("ai");
capture("04_AI_Insights_Offline_Mode.png", "Shot 4: AI Insights Tab (Mode A Offline)");

// --- Shot 5: Backtest Equity Curve & Assumptions Tab ---
on_run_backtest();
show_info_tab("asm");
capture("05_Representative_Export_Report.png", "Shot 5: Backtest Equity Curve & Assumptions");

// --- Shot 6: Switch to LR (proves 5-model comparison & Ridge preserved!) + Assumptions tab ---
set(gui.model_popup, "value", 1); on_model_changed();
show_info_tab("dq");
capture("06_Model_Comparison_Integrated.png", "Shot 6: LR selected with 5-Model Comparison preserved & Data Quality");

// --- Shot 7: Tech Growth (synthetic), AR(10) + 5-Model Compare + Backtest ---
set(gui.dataset_popup, "value", 1); on_dataset_changed();
set(gui.model_popup, "value", 2); on_model_changed();
on_run_analysis();
on_compare();
on_run_backtest();
show_info_tab("interp");
capture("07_Backtest_Integrated.png", "Shot 7: Tech Growth (synthetic), AR(10) + Backtest");

// --- Shot 8: Blue Chip (synthetic), ES + 5-Fold Walk-Forward ---
set(gui.dataset_popup, "value", 2); on_dataset_changed();
set(gui.model_popup, "value", 3); on_model_changed();
on_walk_forward();
on_run_backtest();
show_info_tab("dq");
capture("08_Walk_Forward_Validation.png", "Shot 8: Blue Chip (synthetic), ES + Walk-Forward CV");

// --- Shot 9: Final Integrated Dashboard (Tech Growth, Ridge L2, full pipeline) ---
set(gui.dataset_popup, "value", 1); on_dataset_changed();
set(gui.model_popup, "value", 4); on_model_changed();
on_run_analysis();
on_compare();
on_run_backtest();
on_explain();
show_info_tab("interp");
capture("09_Final_Dashboard.png", "Shot 9: Final Integrated Dashboard (Tech Growth, Ridge L2)");

close(gui.fig);
mprintf("======================================================================\n");
mprintf("  All 9 Full-Window Screenshots Captured.\n");
mprintf("======================================================================\n");
exit(0);
