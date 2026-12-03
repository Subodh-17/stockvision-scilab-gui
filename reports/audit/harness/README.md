# Audit harnesses (BUG-01 to BUG-11)

These are the scripts behind `../CLAUDE_INDEPENDENT_REVIEW_BUG01_BUG11.md`. They only read the application sources. Everything they write goes into Scilab's per-session `TMPDIR`, except that `repro_engine.sce`'s BUG-10 section calls `mda_ensure_cache_dir()`, which creates `cache/market_data/` in the tree under test if it is missing.

| File | Purpose |
|---|---|
| `drive.sce` | Driver: runs `$SV_SCRIPT` inside try/catch and exits 3 on an uncaught error, so `WScilex-cli` does not hang at the prompt |
| `repro_engine.sce` | Engine, adapter and explanation checks for BUG-02/04/05/07/09/10/11 (134 checks) |
| `repro_gui.sce` | GUI callback checks for BUG-01/03/06/07/08/11 (updated for F-2: asserts 0 `host()` calls, empty `HOSTCMDS`, and 1 native `http_post` call with `x-goog-api-key` header on Explain Forecast; stubs `host`, `http_get` and `http_post` so no network I/O is possible) |
| `sens_engine.sce` | Checks whether repo tests 22d, 22e and 22f fail on a given engine |
| `ridge_rank.sce` | 4-model vs 5-model ranking and the Holt row-2 residual effect. Needs `cache/market_data/*_120.json` |
| `run_suite.sh` | Runner: timeout, log capture and exit code. Logs go to `$LOGDIR`, which defaults to `./logs` |

## Safety: always run against an isolated copy

Run the harnesses against a copy of the repo that does **not** contain `config/market_data_config.json`:

```bash
tar --exclude=./.git --exclude=./config/market_data_config.json -cf - . | (cd /tmp/iso/StockVision && tar -xpf -)
```

The repo's own suites rewrite `06_Sample_Outputs/benchmarks/` and `outputs/exports/`, and write into `cache/`. Run them in the copy as well.

To get a baseline tree, overwrite the 8 changed files in a second copy with the old versions: `git show 42b12b6:01_Source_Code/scilab_gui_app/<file> > <copy>/01_Source_Code/scilab_gui_app/<file>`.

## Examples (Git Bash)

```bash
H=$(cygpath -m "$PWD")          # this harness directory
APP=$(cygpath -m /tmp/iso/StockVision/01_Source_Code/scilab_gui_app)/
./run_suite.sh . drive.sce engine_cur SV_SCRIPT="$H/repro_engine.sce" SV_SRC="$APP" SV_TAG=CUR \
    SV_REAL_BOM="<path>/real_bom.csv" SV_REAL_BOM_CRLF="<path>/real_bom_crlf.csv"
./run_suite.sh . drive.sce gui_cur SV_SCRIPT="$H/repro_gui.sce" SV_SRC="$APP" SV_TAG=CUR
```

Always set `LOGDIR` to a folder outside the repo. If it is unset, logs go to `reports/audit/harness/logs/`, inside the repo.

`SV_SRC` must end with `/`. The two BOM files are optional. Without them, `repro_engine.sce` silently leaves out its 2 BOM checks: it reports 132 checks instead of 134 and prints no SKIP line. To create a real byte-level BOM file:

```bash
{ printf '\xEF\xBB\xBFDate,Open,High,Low,Close,Volume\n'; for k in $(seq 1 32); do printf '2025-%02d-%02d,100,101,99,100,1000\n' $((1+(k-1)/28)) $(((k-1)%28+1)); done; } > real_bom.csv
```

## BUG-09 review scripts

These are the scripts behind `../CLAUDE_INDEPENDENT_REVIEW_BUG09.md`. They read the sources under `$SV_SRC` and write only into Scilab's `TMPDIR`. Run them through `drive.sce` and `run_suite.sh`, exactly like the scripts above.

| File | Purpose | Result on the reviewed tree |
|---|---|---|
| `b09_probe.sce` | Engine only. Covers the (n, p) reproduction matrix and walk-forward folds one by one, refitting each fold independently. Compares results with a separate raw-price OLS and a QR-leverage PI. Also tests standalone minimum-length boundaries, 16 invalid lookbacks across all AR entry points, degenerate and NaN/Inf data, error-message wording, and the legacy validator. Set `SV_SWEEP=1` to add exhaustive feasibility sweeps (about 2–3 min). | 268 passed / 1 failed with the sweep. The failure is N-3, the `exists()` scope leak. |
| `b09_gui.sce` | Drives the real GUI callbacks (scenarios S1–S7) with `host`, `http_get` and `http_post` stubbed. Covers lookback and fold-count edits not committed with Enter, infeasible AR in the GUI, other models when AR fails, F-10, AR(60) on 300 rows, model switching and invalid lookback text. | 24 / 1. The failure is N-4, a stale fold count. |
| `t23_port.sce` | Faithful copy of repo Test 23 (47 assertions) that keeps going after a failure, so it can run against older engines. | Current 47/0, `42b12b6` 32/15, pre-remediation 28/19. |
| `b09_lev.sce` | Checks `predict_next_ar` leverage and PI width against a QR reference at df = 1, 2 and 119. | Relative error ≤ 9e-11 |
| `dupcol.sce` | Checks that CSVs with duplicate header columns are rejected. | All 4 headers rejected |

```bash
H=$(cygpath -m "$PWD"); export LOGDIR=/tmp/sv_logs
APP=$(cygpath -m /tmp/iso/StockVision/01_Source_Code/scilab_gui_app)/
./run_suite.sh . drive.sce b09_probe SV_SCRIPT="$H/b09_probe.sce" SV_SRC="$APP" SV_TAG=cur SV_SWEEP=1
./run_suite.sh . drive.sce b09_gui   SV_SCRIPT="$H/b09_gui.sce"   SV_SRC="$APP" SV_TAG=cur
./run_suite.sh . drive.sce t23_port  SV_SCRIPT="$H/t23_port.sce"  SV_SRC="$APP" SV_TAG=cur
```

On the pre-remediation GUI, `b09_gui.sce` stops at S6. Scilab's `&` does not short-circuit, so a field read on an empty `cmp` raises an error; `drive.sce` catches it and exits with code 3. Don't run the repo's own suites against old sources through `run_suite.sh` without `drive.sce`. A failing suite calls `error()`, which leaves `WScilex-cli` waiting at the prompt until the 900 s timeout.

## BUG-09 statistical robustness review scripts

These are the scripts behind `../CLAUDE_INDEPENDENT_REVIEW_BUG09_STATISTICAL_ROBUSTNESS.md`. They read `$SV_SRC` and write only into Scilab's `TMPDIR`. Run them through `drive.sce` and `run_suite.sh`, like the scripts above.

| File | Purpose | Result on the reviewed tree |
|---|---|---|
| `stat_probe.sce` | Runs on both engines (the df >= 1 one and the two-tier one). Covers 12 series and 63 (series, lookback) configurations: random walks, trend, AR(1), seasonal, volatility regime, level break, the bundled CSVs and cached AAPL/INFY. For each walk-forward fold it refits AR and prints df, RMSE, MAE, naive RMSE, empirical 95/80/50 % coverage of per-observation t-intervals, and interval widths. Also prints AR's walk-forward rank with and without fold 1, and the full Compare ranking. Prints data only: no PASS/FAIL. | Before vs after pooled 95 % coverage 0.923 / 0.921 |
| `tier2_probe.sce` | Current engine only. Checks the Tier-2 identities, the walk-forward feasibility sweep (364 configs), max-lookback hints, the Compare split boundary at msr−1 / msr, legacy `walk_forward_validate` fold df, and the N-3 scope leak. Also runs the N-2 rank test on 21 series (degenerate, ill-conditioned, rescaled, real). | 35 / 1. The failure is R-3 (Tier-1 share advice). |
| `gui3.sce` | GUI callbacks with `host`, `http_get` and `http_post` stubbed. Covers N-4 fold edits without Enter, invalid fold and lookback inputs, F-10 with invalid or partly invalid strategy boxes, Tier-1-only AR(45) on 120 rows, and recovery after failures. | 24 / 2. Both failures are R-2 (silent fallback thresholds). |
| `parity.sce` | Prints walk-forward `min_train`, fold count and AR RMSE for n = 80, 100, 120, 300 and p = 10–25. Run it on two engines and compare the output. | Results differ for p = 11–14 at n = 80 and 100 (R-9) |

```bash
H=$(cygpath -m "$PWD"); export LOGDIR=/tmp/sv_logs
APP=$(cygpath -m /tmp/iso/StockVision/01_Source_Code/scilab_gui_app)/
./run_suite.sh . drive.sce stat_cur  SV_SCRIPT="$H/stat_probe.sce"  SV_SRC="$APP" SV_TAG=cur
./run_suite.sh . drive.sce tier2_cur SV_SCRIPT="$H/tier2_probe.sce" SV_SRC="$APP" SV_TAG=cur
./run_suite.sh . drive.sce gui3_cur  SV_SCRIPT="$H/gui3.sce"        SV_SRC="$APP" SV_TAG=cur
./run_suite.sh . drive.sce par_cur   SV_SCRIPT="$H/parity.sce"      SV_SRC="$APP"
```

`stat_probe.sce` and `tier2_probe.sce` read `sample_data/*.csv` and `../../cache/market_data/*_120.json` from the tree under test, so the copy needs its `cache/` folder. `tier2_probe.sce` uses fields added by the follow-up (`min_df_reliable`, `is_rank_deficient`, …), so on older engines it stops with exit code 3 at the first such field. `gui3.sce` runs on older GUIs, but its checks assume the follow-up's behaviour, so they will report failures there.

## F-2 Gemini credential review scripts

These are the scripts behind `../INDEPENDENT_REVIEW_F2_GEMINI_CREDENTIAL_SECURITY.md`. They use synthetic `AUDITDUMMY-…` credentials only. No script contacts Gemini or Twelve Data.

| File | Purpose | Result on the reviewed tree |
|---|---|---|
| `loop_server.py` | Fake Gemini endpoint bound to **127.0.0.1 only**. Listens on three ephemeral ports: main, redirect target, and TLS with a self-signed certificate. The model name in the path picks the response: 200/204/30x/4xx/5xx, malformed JSON, key echo, slow, cookie. Logs every request's path and headers. Exits after N seconds or on `GET /__shutdown`. | – |
| `f2_loop.sce` | Calls the **real, unmocked** `http_post` through `ee_http_post_json` and `ee_generate_ai_explanation`. Covers responses, redirects (with a `follow=%t` demonstration), timeout, refused connection, self-signed TLS, a `verbose=%t` demonstration, the base-URL/model/key validation matrix, sanitizer forms, and new `TMPDIR` files. Prints data, not PASS/FAIL. | Key only in the header; 0 redirect forwarding; TLS rejected; `cookies.txt` created |
| `gui_f2.sce` | Real GUI callbacks with a named-argument stub of `http_post` (and `host`). Counts calls and records `follow`, `verbose`, `timeout` and URL/headers for the AI-mode toggle and Explain. | Explain: 0 host, 1 `http_post`, `follow=F`, `verbose=F`, no `cert`. The toggle also makes 1 request (F-13). |
| `t14_port.sce` | Repo Group 14 (`test_explanation_engine.sce` lines 410–512, copied verbatim on 2026-12-03) with minimal setup, so it can run on older engines | Current 12/0, pre-F-2 5/7, `42b12b6` 4/8 |

**Running the server.** `loop_server.py` writes `ports.json` and `requests.jsonl` **next to itself** and needs `cert.pem` / `key.pem` there. So copy it to a scratch folder first; never run it inside the repo. Generate a throwaway certificate there (the certificate and private key are deliberately not kept in the harness):

```bash
S=/tmp/f2srv; mkdir -p $S; cp loop_server.py $S/; cd $S
printf '[req]\ndistinguished_name=dn\n[dn]\n' > min.cnf
OPENSSL_CONF=$S/min.cnf MSYS_NO_PATHCONV=1 openssl req -x509 -newkey rsa:2048 -nodes \
    -keyout key.pem -out cert.pem -days 1 -subj "/CN=127.0.0.1" -config min.cnf
python -I loop_server.py 900 &        # prints READY {...ports...}
```

Then, from this harness folder:

```bash
H=$(cygpath -m "$PWD"); export LOGDIR=/tmp/sv_logs
APP=$(cygpath -m /tmp/iso/StockVision/01_Source_Code/scilab_gui_app)/
./run_suite.sh . drive.sce f2_loop SV_SCRIPT="$H/f2_loop.sce" SV_SRC="$APP" SV_PORTS="$(cygpath -m /tmp/f2srv/ports.json)" SV_TAG=cur
./run_suite.sh . drive.sce gui_f2  SV_SCRIPT="$H/gui_f2.sce"  SV_SRC="$APP"
./run_suite.sh . drive.sce t14     SV_SCRIPT="$H/t14_port.sce" SV_SRC="$APP"
curl -s "http://127.0.0.1:<main port>/__shutdown"
```

Before running, confirm `STOCKVISION_AI_KEY`, `GEMINI_API_KEY` and `TWELVE_DATA_API_KEY` are unset and that the copy has no real `config/*.json`. `f2_loop.sce` overrides `base_url`, but other code paths read the environment.

On the pre-F-2 engine, `f2_loop.sce` runs `curl.exe` against the loopback server; this is how the before/after comparison was made. `t14_port.sce` on `42b12b6` reproduces 4/8. The full repo `test_explanation_engine.sce` stops at line 405 on that engine.

## Twelve Data configuration review scripts

These are the scripts behind `../INDEPENDENT_REVIEW_TWELVE_DATA_CONFIGURATION.md`. They use dummy keys only (`TDJSONKEY111`, `TDDOTENV222`, `TDENVKEY333`, `TDDECOYKEY999`, `TDGUIKEY777`). `http_get` is replaced by a recording stub, so no request can leave the process.

| File | Purpose | Result on the reviewed tree |
|---|---|---|
| `td_probe.sce` | Engine only. Builds a throwaway project tree, an unrelated folder and a decoy folder (with its own `config/market_data_config.json`) **inside Scilab's `TMPDIR`**. Tests path resolution (4 working dirs × 5 global states), the precedence matrix (13 JSON × 4 `.env` × 5 environment states, plus custom paths), 34 key forms, 12 `.env` forms, fetch guards with base-URL variants and key-echoing errors, cache contents, and the sanitizer. Prints data, no PASS/FAIL. | 0 crashes; see review §4–§8 |
| `td_gui.sce` | Real GUI callbacks with the **real** `mda_load_config` (only `http_get`, `host` and `http_post` stubbed). Runs 15 configuration states, plus `clearglobal` with an unrelated working directory. Prints status bar and Info panel text and checks for key leaks. | No leaks; TD-2/3/4 visible |

**Warning: run `td_gui.sce` only against a scratch copy.** It writes and deletes `config/market_data_config.json` in the tree under test (`<SV_SRC>/../../config/`). Against the real repo it would overwrite and then delete your real configuration file. `td_probe.sce` writes only inside `TMPDIR`.

```bash
H=$(cygpath -m "$PWD"); export LOGDIR=/tmp/sv_logs
APP=$(cygpath -m /tmp/iso/StockVision/01_Source_Code/scilab_gui_app)/     # scratch copy WITHOUT config/market_data_config.json
./run_suite.sh . drive.sce td_probe SV_SCRIPT="$H/td_probe.sce" SV_SRC="$APP" SV_TAG=cur
./run_suite.sh . drive.sce td_gui   SV_SCRIPT="$H/td_gui.sce"   SV_SRC="$APP" SV_TAG=cur
```

Before running, confirm `TWELVE_DATA_API_KEY` is unset, and that the copy has no real `config/market_data_config.json` and no `.env`. On the pre-fix adapter, `td_probe.sce` stops at the first missing field (`key_state`) with exit code 3.
