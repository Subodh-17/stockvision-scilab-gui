S = getenv("SV_SRC","");
exec(S + "model_engine.sce", -1); exec(S + "market_data_adapter.sce", -1);
dsets = list();
dsets($+1) = list("tech", load_dataset(S + "sample_data/tech_growth_stock.csv"));
dsets($+1) = list("bluechip", load_dataset(S + "sample_data/blue_chip_stock.csv"));
dsets($+1) = list("volatile", load_dataset(S + "sample_data/volatile_stock.csv"));
dsets($+1) = list("cachedAAPL", mda_load_mock(S + "../../cache/market_data/AAPL_NASDAQ_120.json", "AAPL", "NASDAQ"));
dsets($+1) = list("cachedINFY", mda_load_mock(S + "../../cache/market_data/INFY_NSE_120.json", "INFY", "NSE"));
for i = 1:size(dsets)
    nm = dsets(i)(1); d = dsets(i)(2);
    c4 = compare_models(d, 0.8, 10, 0.3, 0.1, 5, %f);
    c5 = compare_models(d, 0.8, 10, 0.3, 0.1, 5, %t);
    mprintf("%s | 4-model: best=%s order=%s meanrank(LR,AR,ES)=%s | 5-model: best=%s order=%s meanrank(LR,AR,ES)=%s\n", nm, ..
        c4.labels(c4.rank.best_idx), strcat(c4.labels(c4.rank.order)', ">"), strcat(string(c4.rank.mean_rank(2:4)'), ","), ..
        c5.labels(c5.rank.best_idx), strcat(c5.labels(c5.rank.order)', ">"), strcat(string(c5.rank.mean_rank(2:4)'), ","));
end
// Holt row-2 effect
d = dsets(1)(2); m = fit_es_at(d, 240, 0.3, 0.1);
[L, T, f] = holt_recursion(d.close, 0.3, 0.1);
r = d.close(2:240) - f(2:240);
mprintf("Holt: fcst(2)-close(2)=%g ; resid sd incl row2=%.6f excl row2=%.6f (ratio %.5f)\n", f(2)-d.close(2), sqrt(sum(r.^2)/(size(r,1)-2)), sqrt(sum(r(2:$).^2)/(size(r,1)-3)), sqrt(sum(r.^2)/(size(r,1)-2))/sqrt(sum(r(2:$).^2)/(size(r,1)-3)));
exit(0);
