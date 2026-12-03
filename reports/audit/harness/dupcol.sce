exec(getenv("SV_SRC","") + "model_engine.sce", -1);
hdrs = ["Date,Open,High,Low,Close,Close"; "Date,Open,High,Low,Close,Volume,Close"; "Date,Close,High,Low,Close,Volume"; "Date,Date,High,Low,Close,Volume"];
for h = 1:size(hdrs, 1)
    L = [hdrs(h)];
    for k = 1:40; L = [L; msprintf("2025-%02d-%02d,100,101,99,100,1000", 1 + floor((k-1)/28), modulo(k-1, 28) + 1)]; end
    p = TMPDIR + "/dup" + string(h) + ".csv"; mputl(L, p);
    try
        d = load_dataset(p); mprintf("DUP header [%s]: ACCEPTED n=%d\n", hdrs(h), d.n);
    catch
        mprintf("DUP header [%s]: REJECTED %s\n", hdrs(h), part(strcat(lasterror(), " "), 1:110));
    end
end
