SRC = getenv("SV_SRC", "");
exec(SRC + "model_engine.sce", -1);
funcprot(0);
function c = rw(n, seed)
    x = seed; c = zeros(n, 1); lvl = 100;
    for k = 1:n
        x = modulo(1103515245 * x + 12345, 2147483648);
        u = x / 2147483648 - 0.5;
        lvl = lvl + 1.6 * u + 0.03;
        c(k) = lvl;
    end
endfunction
function d = mk(c)
    n = size(c, "*"); c = c(:);
    d = struct(); d.close = c; d.open = c; d.high = c + 1; d.low = c - 1;
    d.volume = 1000 * ones(n, 1); d.dates = string((1:n)'); d.n = n; d.warnings = repmat("", 0, 1);
endfunction
c300 = rw(300, 777); d300 = mk(c300); c120 = rw(120, 12345); d120 = mk(c120);
cases = [300 60 122; 300 60 123; 300 100 202; 300 120 242; 300 60 240; 120 20 42; 120 30 62; 120 10 22];
for i = 1:size(cases, 1)
    n = cases(i,1); p = cases(i,2); sc = cases(i,3);
    if n == 300 then c = c300; d = d300; else c = c120; d = d120; end
    r = run_model(d, "AR", sc, p, 0.3, 0.1, 1.0);
    m = sc - p;
    X = zeros(m, p + 1); y = zeros(m, 1);
    for k = 1:m
        X(k, :) = [1, c(k:k+p-1)']; y(k) = c(k+p);
    end
    x0 = [1, c(n-p+1:n)'];
    [Q, R] = qr(X, "e");
    b = R \ (Q' * y);
    h_qr = norm(R' \ x0')^2;
    // scaled design exactly as model
    pmin = r.model.price_min; prng = r.model.price_max - r.model.price_min;
    Xs = [ones(m,1), (X(:,2:$) - pmin) / prng]; x0s = [1, (x0(2:$) - pmin) / prng];
    [Qs, Rs] = qr(Xs, "e");
    h_qrs = norm(Rs' \ x0s')^2;
    h_model = x0s * r.model.XtX_inv * x0s';
    XtX = Xs' * Xs;
    se = r.model.train_residual_std;
    tc = student_t_crit(r.model.df, 0.05);
    w_model = r.ci_hi - r.ci_lo;
    w_qr = 2 * tc * se * sqrt(1 + h_qr);
    mprintf("n=%d p=%d sc=%d df=%d rcond(XtX_scaled)=%.2e cond(Xs)=%.2e t=%.3f se=%.4f | h_model(inv XtX)=%.6g h_QR(raw)=%.6g h_QR(scaled)=%.6g | width model=%.4f width QR=%.4f rel.err=%.2e\n", ..
        n, p, sc, r.model.df, rcond(XtX), cond(Xs), tc, se, h_model, h_qr, h_qrs, w_model, w_qr, abs(w_model - w_qr) / w_qr);
end
