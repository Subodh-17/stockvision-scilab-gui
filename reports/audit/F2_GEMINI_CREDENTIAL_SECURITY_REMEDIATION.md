# StockVision — F-2: Gemini API Credential Exposure Remediation

**Repository:** `E:\Projects\StockVision`  
**Branch / Base Commit:** `main` @ `42b12b6`  
**Runtime Audited:** Windows 11 64-bit, Scilab `2026.1.0` (`WScilex-cli.exe`)  
**Remediation Date:** 2026-12-03  
**Related Audit Finding:** F-2 (P2) in [`CLAUDE_INDEPENDENT_REVIEW_BUG01_BUG11.md`](file:///E:/Projects/StockVision/reports/audit/CLAUDE_INDEPENDENT_REVIEW_BUG01_BUG11.md) and [`CLAUDE_INDEPENDENT_REVIEW_BUG09.md`](file:///E:/Projects/StockVision/reports/audit/CLAUDE_INDEPENDENT_REVIEW_BUG09.md)

---

## 1. Threat Model

In Mode B (Cloud AI Forecast Intelligence via Google Gemini), StockVision transmits a grounded quantitative snapshot prompt using a user-supplied credential (`config/ai_config.json`, `STOCKVISION_AI_KEY`, or `GEMINI_API_KEY`). Prior to this fix, local and network observers could intercept or leak the API credential across four attack surfaces:

1. **OS Process Command-Line Inspection (Local Multi-User / EDR / Process Tools):** Any process listing (`Get-CimInstance Win32_Process`, Process Explorer, Task Manager details, Sysmon Event ID 1) could read arguments passed to spawned child processes (`cmd.exe` / `curl.exe`). Moving `?key=` from the URL into `curl -H "x-goog-api-key: <KEY>"` on the command line **would still expose the secret in process `argv`** (and would risk shell meta-character escaping issues via `host()`).
2. **URL Query Parameters (`?key=<SECRET>`):** Placing the secret in the URI exposes the key in corporate proxy logs, HTTP server access logs, diagnostic exceptions, and `ee_generate_ai_explanation` network error strings.
3. **Temporary Files (`TMPDIR`):** Serializing request payloads and HTTP responses to `sv_ai_req.json` and `sv_ai_resp.txt` on disk wrote confidential prompt context and HTTP error bodies to shared temp storage, risking leakage on aborted calls or filesystem indexing.
4. **Exception Messages & UI Diagnostics:** Unredacted error bodies, HTTP status echoes, or `x-goog-api-key` headers echoed in exceptions/responses could surface in `gui.status`, `app_state.info_ai`, or exported `.txt` reports.

---

## 2. Before vs. After Credential Exposure Paths

| Exposure Vector | Before Remediation (`42b12b6` & Pre-F2) | After Remediation |
|---|---|---|
| **Child Shell Process / `argv`** | `host("curl.exe ... \"" + endpoint_url + "\" > ...")` spawned `cmd.exe` + `curl.exe` with `?key=<SECRET>` visible in process `CommandLine` for up to 15s | **Eliminated:** Native Scilab C++ `http_post` runs in-process; **0 child processes spawned** |
| **URL Query String** | `.../models/<model>:generateContent?key=<SECRET>` | **Eliminated:** `.../models/<model>:generateContent` (`0` query params); credential sent in `x-goog-api-key` header |
| **Temporary Disk Files** | `TMPDIR/sv_ai_req.json` + `TMPDIR/sv_ai_resp.txt` written on every Mode B request | **Eliminated for requests/keys:** Payload and response bodies stay in memory (`0` `sv_ai_*` files). *(Note: Scilab's default `XConfiguration-web.xml` `mode="2"` Private cookie policy writes server-set cookies—never API keys—to `TMPDIR/cookies.txt` on real `http_post` calls.)* |
| **Header & Config Validation** | `cfg.api_key`, `cfg.model`, `cfg.base_url` unvalidated against CRLF / scheme injection before shell string formatting | **Hardened:** Rejects ASCII control characters (`< 32`, `127`), non-`http(s)://` URLs, whitespace, `?`, `#`, and `..` before transport |
| **Error & UI Sanitization** | `ee_sanitize_error` masked `key=`, `api_key=`, `Bearer `, and exact key literal | **Extended:** Also redacts `x-goog-api-key:`, `x-api-key:`, and `Authorization:` headers case-insensitively across all errors |

---

## 3. Transport Choice & Engineering Rationale

We evaluated three candidate transports in Scilab `2026.1.0`:
1. **Option A — Scilab Native `http_post` (Selected):**
   - Verified `exists("http_post") == 1` (`typeof == "fptr"`, Webtools libcurl C++ gateway documented in `http_post.xml`).
   - Supports `http_post(endpoint_url, json_payload, headers=["Content-Type: application/json", "x-goog-api-key: " + api_key], timeout=timeout_sec, follow=%f, verbose=%f)` directly in memory.
   - Zero OS shell invocation (`host()` removed completely), zero command-line exposure, zero URL key parameter, zero temporary disk files, works across Windows and Linux Scilab installations identically, and returns decoded JSON (`typeof == "st"` or `"string"`) plus exact numeric HTTP status code.
2. **Option B — `curl.exe` via `@configfile` (`-K`) / Stdin Header File (Rejected):**
   - Although `-K -` or header config files avoid argv exposure on `curl`, it still spawns external OS processes (`cmd.exe` + `curl.exe`), still depends on Windows `curl.exe` flag compatibility, and writing `-K` temp config files leaves disk credential exposure unless piped carefully. Inferior to Scilab's native in-process `http_post`.
3. **Option C — Third-party ATOMS / Python subprocess (Rejected):**
   - Violates Scilab standalone zero-dependency architecture and reintroduces subprocess management overhead.

---

## 4. Implementation Details

### 4.1 [`explanation_engine.sce`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/explanation_engine.sce)
- **[`ee_sanitize_error`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/explanation_engine.sce#L184-L216):** Added case-insensitive PCRE redaction for `x-goog-api-key`, `x-api-key`, and `Authorization` header patterns alongside URL `key=`/`api_key=`, `Bearer`, and raw secret string replacement.
- **[`ee_http_post_json`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/explanation_engine.sce#L891-L899):** Extracted clean, unit-mockable transport wrapper calling built-in `http_post(endpoint_url, json_payload, headers=headers_vec, timeout=timeout_sec, follow=%f, verbose=%f)`. Fails explicitly if `exists("http_post") == 0` (never falling back to insecure shell `curl.exe`).
- **[`ee_generate_ai_explanation`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/explanation_engine.sce#L902-L1081):**
  - Validates single scalar string `cfg.api_key` (rejects placeholder or ASCII control characters `< 32` / `127` to block CRLF header injection).
  - Validates `cfg.base_url` (`http://` or `https://`, strips trailing `/`) and `cfg.model` (rejects whitespace, control characters, `?`, `#`, `..`) and clamps `cfg.timeout_seconds` into `[1, 120]`.
  - Sends JSON payload strictly in memory to `base_u + "/" + model_u + ":generateContent"` with header vector `["Content-Type: application/json", "x-goog-api-key: " + api_key_str]`.
  - Handles both auto-parsed `st` struct and raw `string` JSON responses on HTTP `200`, preserves HTTP `400 / 401 / 403 / 429 / 500 / 503` status diagnostics without echoing response bodies/secrets, and degrades cleanly to Mode A (`FALLBACK_TO_OFFLINE`) with `ee_sanitize_error`.

### 4.2 Adversarial Tests Added
- **[`test_explanation_engine.sce`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/test_explanation_engine.sce#L409-L545) (Group 14, `14a`?`14f`, non-vacuous, `101` total):**
  - Header/Bearer/URL sanitization (`14a`), mocked `ee_http_post_json` + `host()` spy enforcing explicit `spy_post_calls == 1` & `0` `host()` calls on every check (`14b`?`14d`), pre-transport blocking of CRLF header injection and `file://` URLs with explicit error checks (`14e`), and **direct `http_post` named-argument spy verification (`14f`)** restoring real `ee_http_post_json` and asserting `argn(2) == 6`, `follow == %f`, `verbose == %f`, `timeout == 15`, zero `cert` override, zero `?key=`, and `x-goog-api-key` header delivery.
- **[`test_gui_workflow.sce`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/test_gui_workflow.sce#L251-L290) (Check 7, +4 assertions):**
  - Verifies ordinary actions (`on_run_analysis`, `on_compare`, `on_walk_forward`, `on_run_backtest`, `on_strategy_changed`, `show_info_tab`) under GUI Mode B (`STOCKVISION_AI_KEY` set) invoke **0 `host()` and 0 `ee_http_post_json` calls**; verifies `on_explain()` invokes **0 `host()`** and **1 `ee_http_post_json`** with zero key in URL, status bar, `info_ai`, or `sv_ai_*` `TMPDIR` files.

---

## 5. Adversarial & Loopback Evidence

1. **Controlled Loopback HTTP Server + OS Child-Process Monitor (`127.0.0.1` Ephemeral Port, Unmocked `explanation_engine.sce`):**
   - Python local HTTP server (`127.0.0.1:53129`) served a real Scilab `WScilex-cli.exe` process executing unmocked `ee_generate_ai_explanation(snap, cfg)` twice (HTTP `200` JSON, then HTTP `403` echoing the dummy key) while a concurrent thread polled `Win32_Process` (`ParentProcessId = <Scilab PID>`):
     - **`CHILD_PROCESSES_SEEN: []`** (zero child processes spawned).
     - **`WIRE_REQUESTS`:** Both requests hit path `"/v1beta/models/gemini-1.5-flash:generateContent"` (**zero `?key=` query params**) with `"x-goog-api-key": "AIzaSy_E2E_LOOPBACK_DUMMY_42"` in HTTP headers.
     - **`LOOP_RESULT`:** `m1=AI_GEMINI_LIVE`, `m2=FALLBACK_TO_OFFLINE`, `s2=[FALLBACK_OFFLINE: HTTP 403 Forbidden (Invalid or unauthorized API key)]`, `leak1=F`, `leak2=F`, `tmp1=F`, `tmp2=F` (`LOOPBACK_RC=0`).
2. **Baseline Mutation Test (`Group 14` against `42b12b6` `explanation_engine.sce`):**
   - After strengthening Group 14 against vacuous passes (`14b`–`14f`), running Group 14 directly against `42b12b6` yields **`1 passed, 13 failed`** (`14a` sanitizer check legitimately passes; all `13` transport, fallback, header, and flag assertions fail cleanly).
3. **Secret Scan:**
   - Scanned all modified and untracked working-tree files (excluding untracked `config/market_data_config.json`): **`REAL_SECRET_HITS=0`**.

---

## 6. Full Regression Verification (Isolated Copy, Scilab `2026.1.0`)

| Suite / Gate | Passed | Failed | Skipped | Exit Code |
|---|---:|---:|---:|---:|
| `test_explanation_engine.sce` | **101** | 0 | — | **0** |
| `test_gui_workflow.sce` | **79** | 0 | — | **0** |
| `test_model_engine.sce` | **390** | 0 | — | **0** |
| `test_market_data_adapter.sce` | **110** | 0 | — | **0** |
| `test_forecasting_phase2.sce` | **93** | 0 | — | **0** |
| `test_statistical_integrity_phase5.sce` | **54** | 0 | — | **0** |
| **Core Unit Total** | **827** | **0** | — | **All 0** |
| `run_reproducible_benchmark.sce` (cached) | **95** | 0 | 0 | **0** |
| `tools/test_benchmark_nocache.sce` | **91** | 0 | 0 | **0** |
| `tools/verify_e2e_release.sce` (cached) | **54** | 0 | 0 | **0** |
| `tools/verify_e2e_release.sce` (`STOCKVISION_NO_CACHE=1`) | **52** | 0 | **2** | **0** |
| Permanent harness `repro_engine.sce` (`reports/audit/harness/`) | `128` | `4` *(F-6 BUG-04)* | `2` *(no `SV_REAL_BOM`)* | `0` |
| Permanent harness `repro_gui.sce` (`reports/audit/harness/`) | **85** | **0** | — | **0** |

*Note on `repro_gui.sce`:* Updated per independent review §6 to assert `HOSTCALLS == 0`, `size(HOSTCMDS, "*") == 0`, `HTTPPOSTCALLS == 1`, zero key in URL, and `x-goog-api-key` header delivery on `on_explain()`.

---

## 7. Remaining Risks, Independent Review Notes & Git State

- **Independent Review Alignment ([`INDEPENDENT_REVIEW_F2_GEMINI_CREDENTIAL_SECURITY.md`](file:///E:/Projects/StockVision/reports/audit/INDEPENDENT_REVIEW_F2_GEMINI_CREDENTIAL_SECURITY.md)):**
  1. **Endpoint Trust & Allowlist Limitation (`L-2`):** `cfg.base_url` validates `http://` or `https://` scheme without pinning `https://` or an allowlisted host (`generativelanguage.googleapis.com`), allowing plaintext `http://` or `user@host` overrides if configured locally (including via `config/ai_config.json.example` when `ai_config.json` is absent). Follow-up hardening recommended.
  2. **Cookie Storage Correction (`L-3`):** Scilab's default `XConfiguration-web.xml` ships with `mode="2"` (Private cookies), so real `http_post` calls write `TMPDIR/cookies.txt` for server-set cookies even without manual preference changes. No API keys are written there (`0` `sv_ai_req.json` / `sv_ai_resp.txt` temp files).
  3. **Transport Regression Coverage (`14f` Fix):** Prior Group 14 mocked only `ee_http_post_json` and included 3 assertions that passed vacuously when `spy_post_calls == 0` on `42b12b6`; updated Group 14 now enforces explicit transport call counts and adds direct `http_post` named-argument spy verification (`14f` for `follow=%f`, `verbose=%f`, `timeout=15`, default peer-verifying `cert`). Still open: arbitrary non-empty charset acceptance (`L-7`), dropdown trigger while AI tab visible (`L-6`/F-13), and exact-match redaction only for >=4 chars (`L-4`).
  4. **Twelve Data `http_get` query parameter (`?apikey=`):** In [`market_data_adapter.sce`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/market_data_adapter.sce#L906-L914), Twelve Data requests still pass `&apikey=` via in-process `http_get(url)` (open security follow-up; excluded from F-2).
  5. **Live External Gemini Verification:** **NOT VERIFIED** — only Scilab transport stubs and `127.0.0.1` loopback HTTP/TLS tests were executed (zero live external Gemini requests made).
- **Git State:** Branch `main` @ `42b12b6`; `git diff --cached --name-only` is **empty**; `git diff --check` exited `0`; nothing staged, committed, pushed, or deployed.
