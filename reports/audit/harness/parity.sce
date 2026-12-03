exec(getenv("SV_SRC","") + "model_engine.sce", -1);
function c = rw(n, seed)
    x = seed; c = zeros(n, 1); lvl = 100;
    for k = 1:n
        x = modulo(1103515245 * x + 12345, 2147483648); lvl = lvl + 1.6 * (x / 2147483648 - 0.5) + 0.03; c(k) = lvl;
    end
endfunction
for n = [80, 100, 120, 300]
    c = rw(n, 31 + n); d = struct(); d.close = c; d.open = c; d.high = c + 1; d.low = c - 1; d.volume = ones(n,1); d.dates = string((1:n)'); d.n = n; d.warnings = repmat("", 0, 1);
    for p = [10 11 12 13 14 18 20 25]
        try
            w = walk_forward_all(d, 5, p, 0.3, 0.1, %f, 1.0);
            mprintf("PAR n=%d p=%d min_train=%d folds=%d ARwf=%.6f\n", n, p, w.min_train, w.n_used, w.mean_rmse(3));
        catch
            mprintf("PAR n=%d p=%d REJECT\n", n, p);
        end
    end
end
