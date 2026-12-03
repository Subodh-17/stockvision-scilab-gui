# StockVision: Independent Review of the Twelve Data Configuration Fix

**Reviewer:** Claude (independent, read-only)
**Date:** 2026-12-03
**Subject:** `reports/audit/TWELVE_DATA_CONFIGURATION_FIX.md` and the working-tree changes behind it
**Repository state:** `main` @ `42b12b6`, nothing staged. Since my F-2 review, exactly four files changed:

- `market_data_adapter.sce` (+323/−97)
- `gui_app.sce` (+54/−10)
- `test_market_data_adapter.sce` (+112)
- `test_gui_workflow.sce` (+43)

The implementation report was added. `config/market_data_config.json` is unchanged (hash identical), and there is no `.env` anywhere in the repo.

**Safety.**

- I confirmed that `TWELVE_DATA_API_KEY`, `STOCKVISION_AI_KEY` and `GEMINI_API_KEY` were unset.
- Every run used scratch copies **without** `config/market_data_config.json`, `config/ai_config.json` or any `.env`.
- Each probe built its own throwaway project tree with dummy keys (`TDJSONKEY111`, `TDDOTENV222`, `TDENVKEY333`, `TDDECOYKEY999`, `TDGUIKEY777`).
- `http_get` was replaced by a recording stub, so **no request could leave the process**.
- The real key was never read, printed or copied.

---

## 1. Verdict

**PASS WITH LIMITATIONS. The configuration task can close.**

All five defects the report describes are fixed, and the GUI now reports the real configuration problem in every broken-configuration state I tried. There are no P0, P1 or P2 findings. The P3 items below are edge cases around the working-directory fallbacks, how environment overrides interact with config errors, and untested guards inside `mda_fetch_market_data`. **Live Twelve Data behaviour is NOT VERIFIED**, because no external call was permitted.

| Reported defect | Verdict | Evidence |
|---|---|---|
| 1. `clearglobal` / uninitialised-global crash in `mda_adapter_dir` | **Fixed** | 20 combinations of working directory × global state: 0 crashes. Mutant M1 (type guard removed) is killed. |
| 2. GUI reported "API key required" for every configuration error; empty Live placeholder claimed an active dataset (F-12) | **Fixed, with limitations** | 15 GUI scenarios using the **real** loader all show the real error. F-12: the harness note changes from "Currently active: …" to "No Dataset Loaded". Limitations TD-3 and TD-4. |
| 3. Missing explicit `custom_path` silently fell back to the repo config | **Fixed, with limitation** | It now returns "Configuration file not found" with no repo fallback. A valid environment key silently clears that error (TD-2). |
| 4. Placeholder, whitespace, CR/LF, delimiter and `.env` handling | **Fixed, with limitations** | 34 key forms and 12 `.env` forms tested. No error echoes the key. Limitation TD-6. |
| 5. `&` vs `&&` guards on partial structs | **Fixed** (by inspection) | The GUI and fetch guards use `&&`. The partial `config_override` in GUI check 8 works. |

---

## 2. Files inspected

- **`market_data_adapter.sce`:**
  - header (sets `MDA_SCRIPT_DIR`)
  - `mda_norm_dir`, `mda_adapter_dir`, `mda_project_root`
  - `mda_default_config`, `mda_trim_key_edges`, `mda_is_placeholder_key`, `mda_validate_key_value`, `mda_read_dotenv_key`, `mda_load_config`
  - `mda_sanitize_error`, `mda_fetch_market_data`
  - error branches of `mda_parse_timeseries_response`
- **`gui_app.sce`:** `on_fetch_market_data`, `on_dataset_changed`, `APP_DIR` initialisation
- **Tests:** `test_market_data_adapter.sce` Group 8 (12a–12f, 14 assertions); `test_gui_workflow.sce` check 8 (5 assertions)
- **Other callers:** `run_reproducible_benchmark.sce` (calls `mda_load_config(custom_path)`)
- **Harness:** `reports/audit/harness/repro_engine.sce` and `repro_gui.sce`

---

## 3. Independently reproduced test results

### 3.1 Suites (isolated copy, all exit 0; every reported count reproduces)

| Suite | Result |
|---|---|
| `test_market_data_adapter.sce` | **110 / 0** (Group 8: 14 / 0) |
| `test_gui_workflow.sce` | **79 / 0** (check 8: 5 / 0) |
| `test_model_engine.sce` | 390 / 0 |
| `test_explanation_engine.sce` | 99 / 0 |
| `test_forecasting_phase2.sce` | 93 / 0 |
| `test_statistical_integrity_phase5.sce` | 54 / 0 |
| **Core total** | **825** |
| Cached benchmark | 95 / 0 |
| No-cache benchmark | 91 / 0 |
| E2E cached | 54 / 0 / 0 skipped |
| E2E clean-room | 52 / 0 / 2 skipped |

### 3.2 Do the new tests detect the original defects?

**Current tests on the pre-fix adapter and GUI:**

- **GUI:** 2 of the 5 check-8 assertions fail: the malformed-JSON message, and the false "Currently active" panel. Correct.
- **Adapter:** Group 8 fails the two `clearglobal` checks and the custom-path "not found" check. The suite then stops on `Unknown field : key_state` and hangs at the Scilab prompt until killed (900 s). That is the same runtime-error hang noted in earlier reviews.
- **Vacuous assertion:** "Missing custom_path returns empty api_key (no silent repo fallback)" **passes on the pre-fix code** in a clean copy. With no repo config there is nothing to fall back to, so the assertion is vacuous outside a machine that holds a real config. Only its companion "not found" assertion discriminates.

**Single-change mutants of the current code:**

| ID | Mutation | Result |
|---|---|---|
| M1 | `mda_norm_dir` type guard removed | **Killed** (12a, 2 failures) |
| M2 | Missing custom path treated as "no custom path" (old fallback) | **Killed** (12b) |
| M3 | Placeholder list cut back to the original single token | **Killed** (12c, 2) |
| M4 | Edge trim reverted to spaces only (no TAB/CR/LF) | **Killed** (12c) |
| M5 | URL-delimiter check removed | **Killed** (12c) |
| M6 | `.env` fallback disabled | **Killed** (12e) |
| M7 | Environment applied only when JSON has no key (precedence inverted) | **Killed** (2 assertions) |
| M10 | `(?i)` removed from the `apikey=` mask | **Killed** (12f) |
| M8 | GUI config-error branch removed | **Killed** (check 8, 2 failures) |
| M9 | GUI panel always claims "Currently active" | **Killed** (check 8) |
| M11 | Provider check in `mda_fetch_market_data` removed | **Survives** |
| M12 | Key validation in `mda_fetch_market_data` removed | **Survives** |

The loader-level fixes are well protected. The fetch-time guards are not tested. They matter for any caller that passes `config_override` (the GUI, the benchmark) and for configs whose errors were cleared by an environment key (TD-5).

---

## 4. Configuration precedence

I ran a 13 × 4 × 5 matrix of JSON state × `.env` state × environment state (260 combinations), plus 8 custom-path cases. There were **0 crashes**. For valid values, the documented order holds: **environment > JSON > `.env`**.

| Situation | Result |
|---|---|
| JSON valid, `.env` valid, environment valid | Environment key |
| JSON valid, `.env` valid, environment unset / blank / placeholder | JSON key |
| JSON absent, empty, missing field, null or placeholder; `.env` valid | `.env` key |
| JSON malformed, array root, empty file, invalid key or numeric key; `.env` valid | `.env` **ignored** and the config error is shown (documented: `.env` only when there is no config error) |
| `.env` invalid (e.g. a space in the value) while JSON has no key | Error shown. `.env` is not silently skipped. |
| **Environment invalid** (`a&b`) while JSON key is valid | JSON key used **silently**, with no warning that the higher-precedence variable was rejected (TD-1) |
| Environment valid while JSON is malformed, array root, invalid key, numeric key, or has an invalid provider type | Environment key used and the **config error is cleared**. Only "Unsupported provider" survives and blocks (TD-2). |
| Explicit custom path missing (or a directory), environment unset | "Configuration file not found". No repo fallback. |
| Explicit custom path missing, **environment valid** | Error **cleared**; defaults plus the environment key are used (TD-2). |
| Custom path that is a blank string | Treated as no custom path, so the repo config is used |

---

## 5. Cross-working-directory behaviour

I built a throwaway tree, `TREE/01_Source_Code/scilab_gui_app/` with `TREE/config/market_data_config.json` holding a dummy key. I also made an unrelated directory and a **decoy** directory that has its own `config/market_data_config.json` with a different key and `base_url: http://decoy.invalid`.

| Working dir | Globals as the app sets them | After `clearglobal` (or a bogus or numeric `APP_DIR`) | `clearglobal` + re-`exec` |
|---|---|---|---|
| Project root | TREE config ✔ | TREE config ✔ | ✔ |
| App folder | TREE config ✔ | TREE config ✔ | ✔ |
| Unrelated folder | TREE config ✔ | **adapter dir = cwd, no config, state `missing`** | ✔ |
| Decoy folder | TREE config ✔ | **decoy config used: decoy key, `http://` base URL** | ✔ |

The normal launch, which execs `gui_app.sce` from any directory, resolves correctly everywhere. In the GUI, after `clearglobal` with an unrelated working directory, a **valid** config produces "Twelve Data API key required…". That is the original misdiagnosis, in this rare state (TD-3).

Independently of the globals:

- When the repo has **no** `market_data_config.json`, the loader also takes `config/market_data_config.json` or `market_data_config.json` from the **current working directory**. This existed before.
- It now also takes `.env` from the current working directory, which is new.

I verified both: the decoy's key and plaintext `base_url` were loaded, and an unrelated folder's `.env` key was used (TD-7).

---

## 6. Validation

| Input | Result |
|---|---|
| Leading/trailing spaces, TAB, CR/LF; matching `"…"` / `'…'` quotes | Trimmed and accepted |
| Inner space, TAB, CR or LF; DEL (127); `&` `?` `#` `=` | Rejected. No message echoes the key. |
| Non-ASCII (`é`) | Rejected, but with the message "whitespace or control characters" |
| `%26…%3D…`, `/`, `+`, `;`, `\` | Accepted. In a query value these are data, not delimiters, so the risk is low. |
| 1-character key, 10,000-character key, `<YOUR_KEY>`, `xxxxxxxx` | Accepted as **valid** (no length, charset or pattern check) |
| 9 documented placeholders, in any case, quoted or padded | Rejected as `placeholder` |
| Numeric, boolean or vector `api_key` | `invalid` ("expected a single JSON string") |
| JSON `null` | `empty` |
| `.env`: `export`, spaces around `=`, quotes, CRLF, UTF-8 BOM, other variables first | Parsed correctly |
| `.env` value with an inline `# comment` | **Rejected** with the "whitespace" message, although this is common `.env` syntax (TD-6) |
| `.env` with a lowercase variable name, or an empty value | Ignored or treated as empty |
| `.env` duplicate key | First occurrence wins |
| Unsupported provider, invalid provider type, array root, empty file, malformed JSON | Each produces its own specific `config_error` |
| `base_url` | **Not validated:** `http://`, another host, `https://api.twelvedata.com@evil.invalid` and `…?y=1#` are all used as given (TD-8, part of the URL-key follow-up) |

---

## 7. GUI diagnostics (real `mda_load_config`, stubbed `http_get`)

| Configuration state | Status bar | Info panel |
|---|---|---|
| No config (only `.example`) | "Twelve Data API key required…" (correct) | "No Twelve Data API key found…", "No Dataset Loaded" |
| Malformed JSON / array root / unsupported provider / numeric key / invalid key | "Configuration error: <specific reason and path>" | Same reason, "No Dataset Loaded" |
| Placeholder / empty key in JSON | "Placeholder API key found in <path>…" / "Empty api_key field in <path>" | Same |
| Invalid environment variable | "Configuration error: TWELVE_DATA_API_KEY environment variable: …" | Same |
| **Placeholder environment variable**, no JSON | "Placeholder API key found in **…market_data_config.json.example**" | Wrong source named (TD-4) |
| Malformed JSON with Blue Chip already loaded | Config error | "Active Dataset Preserved: Currently active: Blue Chip" (correct, because data exists) |
| **Invalid provider type with a key present** | Fetch proceeds and "Market data loaded" | The config error is ignored (TD-2) |
| Valid key, successful fetch | "Market data loaded: INFY (NSE, 65 bars…)" | – |
| Valid key, `http_get` throws an error containing the URL | "…apikey=\*\*\*MASKED\*\*\*…" | – |
| Valid key, provider message echoes the key | "…apikey \*\*\*MASKED_API_KEY\*\*\* is invalid…" | – |

The key never appeared in the status bar or panel in any scenario. The panels show full local file paths, including the Windows user folder. That isn't a secret, but it is worth knowing before sharing screenshots.

---

## 8. Credential sanitization

**Masked correctly by `mda_sanitize_error`:**

- `apikey=` in any case
- `api_key=`
- `Authorization: …`
- the exact key
- a percent-encoded `apikey%3D<key>` (via the literal-key replacement)

**Not masked:** the key in lowercase, or a partial key. This is exact matching only; Twelve Data keys are case-sensitive hex.

**Where sanitization happens.** The GUI sanitizes every fetch error. `mda_fetch_market_data` itself sanitizes only network and JSON-parse errors. **Provider error messages from `mda_parse_timeseries_response` are raised raw.** With a stub that echoes the key, the exception from `mda_fetch_market_data` contains the key in clear (TD-5), and only the GUI masks it. Real Twelve Data messages do not echo the key, so this is defence in depth for non-GUI callers such as the benchmark tools.

**Not exposures:**

- Cache files contain no key (checked after a fetch with caching on).
- No request URL is logged.
- The configuration errors never contain the key.

---

## 9. Findings

| ID | Severity | Finding |
|---|---|---|
| TD-1 | P3 | An invalid `TWELVE_DATA_API_KEY` is silently ignored when the JSON key is valid. The user isn't told that the highest-precedence source was rejected. |
| TD-2 | P3 | A valid environment key clears these errors: malformed or array JSON, invalid JSON key, invalid provider type, and missing explicit `custom_path`. With a JSON key present, an "Invalid provider field" error is set but never blocks the fetch. Only "Unsupported provider" survives. Whether this is acceptable is a design choice, but it isn't documented, and it weakens the "explicit custom path never falls back" guarantee. |
| TD-3 | P3 | After `clearglobal` (or a bogus `APP_DIR`) with an unrelated working directory, resolution falls back to that directory. A valid config is then reported as "API key required", or a decoy config is used. "No crash" is fixed, but "correct root" isn't. Test 12a asserts only `isdir(root)`, which also passes when the root is `TMPDIR`. |
| TD-4 | P3 | A placeholder in `TWELVE_DATA_API_KEY` is reported as "Placeholder API key found in …market_data_config.json.example". The message names the wrong source. |
| TD-5 | P3 | The fetch-time provider and key guards are untested (M11 and M12 survive). Provider error messages are raised unsanitized by `mda_fetch_market_data`; only the GUI masks them. |
| TD-6 | P3 | No key length, charset or pattern check: 1-character and 10,000-character keys and `<YOUR_KEY>` are accepted. Non-ASCII keys are rejected with a "whitespace or control characters" message. `.env` inline comments are rejected with the same misleading message. |
| TD-7 | P3 | Working-directory fallbacks: if the repo has no config, `config/market_data_config.json`, `market_data_config.json` and (new) `.env` from the **current working directory** are used. Combined with TD-8, launching from a folder that contains another project's config can send a key to that config's `base_url`. |
| TD-8 | P3 (part of the follow-up in §11) | `base_url` is unvalidated: plaintext `http://`, other hosts, `user@host` confusion and query strings are accepted, and the key travels in that URL's query. |
| TD-9 | P3 (tests) | One 12b assertion passes vacuously in clean copies. GUI check 8 replaces `mda_load_config`, so the real resolution through the GUI is untested. A runtime error still hangs the suite (pre-fix run: 900 s). |
| Info | – | Report accuracy. The five defect descriptions, file list, precedence order, counts and the mocked cross-working-directory claim all match. The report doesn't mention TD-1/2/3/7. Its statement "never calls `isdir([])` after `clearglobal`" is true, but it doesn't mean the root is found. |

---

## 10. Permanent harness

Run from `reports/audit/harness/` against the current copy, with `LOGDIR` outside the repo. `git status` was identical before and after.

| Script | Result | Classification |
|---|---|---|
| `repro_engine.sce` | **128 / 4** | The 4 failures are F-6, still open: raw `isfield` / `convstr` / `%c_a_s` errors on malformed `values` / `status` / `message` payloads. These are real adapter defects in the response parser, not in configuration. Not hidden and not regressions. |
| `repro_gui.sce` | **81 / 1** | The failure is the stale pre-F-2 "exactly one host call" check. The fix (0 host calls + 1 `http_post`, and an unconditional argument-list check) is described in `INDEPENDENT_REVIEW_F2_GEMINI_CREDENTIAL_SECURITY.md` §6. |

Both PASS/FAIL sets are **identical line for line** to my F-2 run, so the configuration change neither fixed nor broke any harness assertion. The F-12 improvement is visible only in the NOTE line ("Fetch Live without key on empty Live placeholder"): before, it said "Currently active: …"; now it says "No Dataset Loaded". The harness has no PASS/FAIL assertion for it.

---

## 11. Separate follow-up: Twelve Data key in the URL (not part of this task)

`mda_fetch_market_data` still builds:

```
<base_url>/time_series?symbol=…&interval=1day&outputsize=…&apikey=<key>[&exchange=…]
```

and calls `http_get(url)`. The request is in-process, so the key never appears in a process argument list. But it is in the URL query: HTTP access logs, proxies, and any error text that `mda_sanitize_error` misses. Combined with TD-7 and TD-8, it can reach any host a config file names, including over plaintext.

**Recommendation, as its own ticket:**

1. Send `Authorization: apikey <key>` as a header via `http_get(url, headers=…, follow=%f)`.
2. Require `https://` and an allow-listed host (`api.twelvedata.com`) for `base_url`, or warn loudly.
3. Sanitize provider messages inside `mda_fetch_market_data`.
4. Add named-argument stub tests of `http_get`, as recommended for Gemini in F-2.

---

## 12. Live API limitation

**NOT VERIFIED:** real Twelve Data responses (success, 401, 429, symbol errors, exchange handling for NSE/BSE), TLS and redirects against `api.twelvedata.com`, and the rate-limit behaviour. All fetches used a stub that returned the bundled `mock_twelvedata_infy_nse.json` or synthetic error payloads.

---

## 13. Can this configuration task close?

**Yes.** The configuration resolution and GUI diagnostics now work as described: no crash in any global state, correct precedence for valid sources, and specific, non-leaking messages for every broken-configuration state. The mutant runs show the new tests protect the important fixes.

TD-1 to TD-9 are P3 refinements. TD-2/TD-3/TD-7 are worth tightening in a small follow-up: report rejected higher-precedence sources, don't let an environment key mask an explicit custom-path error, and drop the working-directory `.env`. The URL-key exposure stays a separate security ticket (§11).

---

## 14. Confirmation

- **Repository files.** No source, test, configuration, documentation or harness file was modified. The only new file is this review.
- **Git.** Nothing was staged, committed, pushed or deployed, and HEAD is still `42b12b6`.
- **Real key.** `config/market_data_config.json` was excluded from every copy and never read; only its hash was compared.
- **Network.** No live Twelve Data or Gemini request was made.
- **Scratch files.** Mutant copies and logs are in the session scratch directory, not in the repository. After this review, the probe scripts `td_probe.sce` and `td_gui.sce` were copied unchanged into `reports/audit/harness/` at the user's request. See the README there, including its warning that `td_gui.sce` must only run against a scratch copy.
