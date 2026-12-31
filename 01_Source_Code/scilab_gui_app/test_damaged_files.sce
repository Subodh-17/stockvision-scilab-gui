// ============================================================================
// test_damaged_files.sce -- 400 price files damaged at random (fixed seed)
//
// Each file must either load with clean numbers and give finite forecasts, or be refused by one of the loader's own messages.
// An internal Scilab error, or a NaN shown as a forecast, is a failure.
// ============================================================================
clear; clc;
D_DIR = get_absolute_file_path("test_damaged_files.sce");
exec(D_DIR + "model_engine.sce", -1);

FILES = 400;
grand("setsd", 20261231);
source = mgetl(D_DIR + "sample_data/tech_growth_stock.csv");
junk = ["", "abc", "-5", "0", "1e400", "NaN", "Inf", "-Inf", "12..3", "$100", """", """1,234""", "%pi", "2024-13-45", "31/12/2024", ..
        "999999999999999999999", "1e-320", " 100 ", "--", "1;2", "exit", "[1 2]", "''", "0x1F", "1,5"];
headers = ["Date,Open,High,Low,Close", "Date;Open;High;Low;Close;Volume", "", "Close,Date,Open,High,Low,Volume", "DATE,OPEN,HIGH,LOW,CLOSE,VOLUME"];
keys = ["NAIVE", "LR", "AR", "ES", "RIDGE"];

function k = pick(n)
    k = grand(1, 1, "uin", 1, n);
endfunction

function rows = damage(rows, junk, headers)
    kind = pick(9); n = size(rows, "*"); i = 1 + pick(n - 1);
    select kind
    case 1 then rows(1) = headers(pick(size(headers, "*")));
    case 2 then rows = rows(1:pick(n));                                   // cut short
    case 3 then rows = [rows(1:i); rows(i:n)];                            // repeated row
    case 4 then j = 1 + pick(n - 1); rows([i j]) = rows([j i]);           // wrong order
    case 5 then rows(i) = "";
    case 6 then rows(i) = part(rows(i), 1:pick(length(rows(i))));         // row cut in half
    case 7 then rows(i) = rows(i) + "," + junk(pick(size(junk, "*")));    // one field too many
    else                                                                  // wrong value, in one row or in a whole column
        c = pick(6); bad = junk(pick(size(junk, "*"))); which = i;
        if kind == 9 & pick(4) == 1 then which = 2:n; end
        for w = which
            f = strsplit(rows(w), ",");
            if size(f, "*") >= c then f(c) = bad; rows(w) = strcat(f, ","); end
        end
    end
endfunction

path = fullfile(TMPDIR, "damaged.csv");
loaded = 0; refused = 0; forecasts = 0; problems = [];
for t = 1:FILES
    first = 1 + pick(200);
    rows = [source(1); source(first:first + 28 + pick(60))];
    for d = 1:pick(4)
        if size(rows, "*") > 2 then rows = damage(rows, junk, headers); end
    end
    mputl(rows, path);
    try
        data = load_dataset(path);
    catch
        msg = strcat(lasterror(), " ");
        // load_dataset puts its own "CSV error:" in front; a second one shows that the loader refused the file on purpose.
        if size(strindex(msg, "CSV error:"), "*") >= 2 then
            refused = refused + 1;
        else
            problems($+1) = "file " + string(t) + ": loader broke: " + msg;
        end
        continue;
    end
    loaded = loaded + 1;
    prices = [data.open; data.high; data.low; data.close];
    if or(isnan(prices)) | or(isinf(prices)) | min(prices) <= 0 | data.n < 30 then
        problems($+1) = "file " + string(t) + ": loaded with unusable prices";
        continue;
    end
    for k = 1:5
        try
            r = run_model(data, keys(k), floor(0.8 * data.n), 5, 0.3, 0.1, 1.0);
            v = [r.next_price, r.ci_lo, r.ci_hi, r.metrics.rmse];
            if or(isnan(v)) | or(isinf(v)) then problems($+1) = "file " + string(t) + " " + keys(k) + ": forecast is not a number"; end
            forecasts = forecasts + 1;
        catch
            msg = strcat(lasterror(), " ");
            if grep(msg, "/need|only|too few/", "r") == [] then problems($+1) = "file " + string(t) + " " + keys(k) + ": " + msg; end
        end
    end
end
mdelete(path);

mprintf("%d damaged files: %d loaded after cleaning, %d refused with a reason, %d forecasts, %d problems\n", ..
        FILES, loaded, refused, forecasts, size(problems, "*"));
for i = 1:min(size(problems, "*"), 15) mprintf("  %s\n", part(problems(i), 1:300)); end
if size(problems, "*") > 0 | loaded < 50 | refused < 50 then
    mprintf("FAIL: damaged files are not handled cleanly.\n");
    exit(1);
end
mprintf("ALL DAMAGED FILE TESTS PASSED\n");
exit(0);
