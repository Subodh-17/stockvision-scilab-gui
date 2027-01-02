// ============================================================================
// model_engine.sce -- StockVision modelling engine (no GUI code).
//
// Pure functions: plain data in, plain data out, so everything here runs
// headless (see test_model_engine.sce). gui_app.sce only calls these.
// Load with: exec("model_engine.sce", -1);
//
// Sections: 1 CSV parsing/validation, 2 shared metrics, 3 models (LR, AR,
// Holt ES, naive), 4 common-window runner + comparison + ranking,
// 5 walk-forward, 6 signals + backtest, 7 text reports, 8 export.
//
// Evaluation protocol (all models):
//   * chronological split on calendar rows: train targets <= split_cal,
//     test targets = split_cal+1 .. n (identical window for every model);
//   * scaling/fit parameters come from training rows only;
//   * forecast for day t uses data up to day t-1 only.
// ============================================================================

// Load shared pure helpers when model_engine.sce is executed directly
_me_dir = pwd() + filesep();
try
    _me_dir = get_absolute_file_path("model_engine.sce");
catch
    disp("The folder of model_engine.sce was not found; using the current folder.");
end
if ~exists("sv_fmt_num") then exec(_me_dir + "shared_utils.sce", -1); end


exec(_me_dir + "engine_data.sce", -1);
exec(_me_dir + "engine_models.sce", -1);
exec(_me_dir + "engine_comparison.sce", -1);
exec(_me_dir + "engine_backtest.sce", -1);
exec(_me_dir + "engine_text.sce", -1);
exec(_me_dir + "engine_export.sce", -1);
clear _me_dir;
