// ============================================================================
// measure_real_prices.sce -- how the forecasts and 95% ranges do on real daily prices
//
// Put one CSV per stock (Date,Open,High,Low,Close,Volume; at least 300 rows) in a folder, then:
//   set SV_PRICES=C:\prices      (folder with the CSV files)
//   set SV_OUT=C:\result.csv     (file to write)
//   scilab-cli -nb -quit -f tools/measure_real_prices.sce
// SV_ONLY=AAPL.csv,KO.csv measures only those files, so several runs can share the work.
//
// For each of the last 150 days every model is fitted again on the first 80% of the rows known by then, exactly as the
// app does, and its forecast and range for the next day are compared with the close that followed.
// Prices are not kept in this repository; 06_Sample_Outputs/benchmarks/real_price_check.csv holds the results.
// ============================================================================
T_DIR = get_absolute_file_path("measure_real_prices.sce");
exec(T_DIR + "../model_engine.sce", -1);

DAYS = 150;
keys = ["NAIVE", "LR", "AR", "ES", "RIDGE"];
folder = getenv("SV_PRICES"); out_path = getenv("SV_OUT");
only = getenv("SV_ONLY", "");
if only == "" then
    names = gsort(basename(ls(fullfile(folder, "*.csv"))) + ".csv", "g", "i");
else
    names = strsplit(only, ",");
end

lines = "Series,First_day_checked,Last_day_checked,Days,Model,RMSE,RMSE_vs_naive,Range_held_pct,Mean_range_width_pct,Direction_days,Direction_right_pct";
for f = 1:size(names, "*")
    data = load_dataset(fullfile(folder, names(f)));
    n = data.n;
    if n < DAYS + 150 then error(names(f) + ": needs at least " + string(DAYS + 150) + " rows"); end
    err = zeros(DAYS, 5); held = zeros(DAYS, 5); wid = zeros(DAYS, 5); way = zeros(DAYS, 5);
    for i = 1:DAYS
        t = n - DAYS + i - 1;                    // last row known when the forecast is made
        known = slice_data(data, t); actual = data.close(t + 1); today = data.close(t);
        for k = 1:5
            r = run_model(known, keys(k), floor(0.8 * t), 10, 0.3, 0.1, 1.0);
            err(i, k) = r.next_price - actual;
            held(i, k) = bool2s(actual >= r.ci_lo & actual <= r.ci_hi);
            wid(i, k) = 100 * (r.ci_hi - r.ci_lo) / today;
            way(i, k) = sign(r.next_price - today) * sign(actual - today);   // 1 right, -1 wrong, 0 no call or no move
        end
    end
    rmse = sqrt(mean(err .^ 2, "r"));
    for k = 1:5
        calls = sum(way(:, k) <> 0); right = "";
        if calls > 0 then right = msprintf("%.1f", 100 * sum(way(:, k) == 1) / calls); end
        lines($+1) = msprintf("%s,%s,%s,%d,%s,%.4f,%.4f,%.1f,%.2f,%d,%s", strsubst(names(f), ".csv", ""), ..
            data.dates(n - DAYS + 1), data.dates(n), DAYS, keys(k), rmse(k), rmse(k) / rmse(1), ..
            100 * mean(held(:, k)), mean(wid(:, k)), calls, right);
    end
    mprintf("%s done\n", names(f));
end
mputl(lines, out_path);
