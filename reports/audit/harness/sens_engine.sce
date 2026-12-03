// Sensitivity: do repo tests 22d/22e/22f fail on the given engine? SV_SRC=<dir>
exec(getenv("SV_SRC","") + "model_engine.sce", -1);
TAG = getenv("SV_TAG","?");
function d = make_data_from_close(c)
    n = size(c, 1); d = struct();
    d.dates = string(1:n)'; d.open = c; d.high = c; d.low = c; d.close = c; d.volume = ones(n,1)*1000;
    d.n = n; d.warnings = [];
endfunction
const_d = make_data_from_close(100 * ones(120, 1));
// 22d BOM exactly as in the repo test
p = TMPDIR + "/sv_bom.csv"; L = [ascii([239 187 191]) + "Date,Open,High,Low,Close,Volume"];
for k = 1:32; m_i = 1 + floor((k-1)/28); d_i = modulo(k-1, 28) + 1; L = [L; msprintf("2025-%02d-%02d,100,101,99,100,1000", m_i, d_i)]; end
mputl(L, p);
try; d = load_dataset(p); mprintf("[%s] 22d BOM test outcome: PASS (n=%d)\n", TAG, d.n); catch; mprintf("[%s] 22d BOM test outcome: FAIL (%s)\n", TAG, lasterror()); end
// 22e flat -Inf
rc = run_model(const_d, "NAIVE", 96, 10, 0.3, 0.1);
rc_lr = run_model(const_d, "LR", 96, 10, 0.3, 0.1);
t = strcat(format_model_results(rc_lr, rc, generate_signal(100, rc_lr.next_price, 0.5, -0.5), %f), " | ");
mprintf("[%s] 22e outcome: %s ; LR rmse=%g naive rmse=%g ; skill line: %s\n", TAG, string(strindex(t, "-Inf") == []), rc_lr.metrics.rmse, rc.metrics.rmse, part(t, strindex(t, "Naive RMSE"):min(length(t), strindex(t, "Naive RMSE")+80)));
// 22f AR underdetermined on const_d
try; r = run_model(const_d, "AR", 15, 10, 0.3, 0.1); mprintf("[%s] 22f outcome: FAIL (accepted; CI=[%g,%g])\n", TAG, r.ci_lo, r.ci_hi); catch; mprintf("[%s] 22f outcome: PASS (rejected: %s)\n", TAG, lasterror()); end
exit(0);
