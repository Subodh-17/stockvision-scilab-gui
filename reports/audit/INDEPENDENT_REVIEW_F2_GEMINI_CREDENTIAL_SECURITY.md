# StockVision F-2: Independent Security Review of the Gemini Credential Remediation

**Reviewer:** Claude (independent, adversarial, read-only)
**Date:** 2026-12-03
**Subject:** `reports/audit/F2_GEMINI_CREDENTIAL_SECURITY_REMEDIATION.md` and the working-tree changes behind it
**Repository state:** `main` @ `42b12b6`, nothing staged. F-2 changed three files: `explanation_engine.sce` (+130/−65), `test_explanation_engine.sce` (+104) and `test_gui_workflow.sce` (+38).
**Runtime:** Windows 11, Scilab 2026.1.0 (`WScilex-cli.exe`). Its bundled libcurl reports itself as `Scilab/2026.1.0 (Windows 8 x64)`.

**Safety.**

- All execution used copies in a session scratch directory, made without `.git` and without `config/market_data_config.json`.
- Before running anything I confirmed that `STOCKVISION_AI_KEY`, `GEMINI_API_KEY` and `TWELVE_DATA_API_KEY` were unset.
- Every network test went to a Python server bound to **127.0.0.1 only**, using synthetic credentials (`AUDITDUMMY-…`).
- No Gemini or Twelve Data endpoint was contacted, and no real key was read or printed.

---

## 1. Verdict

**PASS WITH LIMITATIONS. F-2 can close.**

All four exposure paths named in F-2 are eliminated. I checked this on the wire and at the process level, not only through the unit tests:

| F-2 vector | Before (pre-F-2 engine, same loopback test) | After (current engine) |
|---|---|---|
| Key in child-process command line | `cmd.exe` → `curl.exe` children, with the key in the command line (process monitor) | **0 child processes** during the whole probe (timestamped monitor, run alone) |
| Key in the URL query | 46 of 54 requests carried `?key=` | **0 of 64** requests had any query string. The key never appeared in a path or body. |
| Temp request/response files | `sv_ai_req.json` / `sv_ai_resp.txt` | None created. But see L-3: Scilab's cookie jar does appear. |
| Unredacted errors | – | 0 leaks across 23 response types, timeouts, refused connections and TLS failures |

**Not fully verified.**

- Live Google behaviour. Only loopback was tested.
- Behaviour with a proxy enabled in Scilab preferences. Proxy is disabled on this machine.

**What remains.** There is no P0, P1 or P2 issue. These P3 items remain:

1. Three security-critical transport flags (`follow`, `verbose`, `cert`) have **no regression test**. Mutating any of them re-opens a real exposure and the whole suite still passes (§5).
2. `base_url` accepts plaintext `http://` and any host, including `user@host` confusion. The **tracked** `ai_config.json.example` decides the endpoint when `ai_config.json` is absent (§3).
3. The report's "zero temp files" claim is inaccurate: Scilab's default cookie mode writes `TMPDIR/cookies.txt` (§2.4).

---

## 2. Native HTTP transport

### 2.1 Source inspected

- **`explanation_engine.sce`:**
  - `ee_default_config` (102)
  - `ee_load_config` (117–182)
  - `ee_sanitize_error` (184–216)
  - `ee_http_post_json` (888–896)
  - `ee_generate_ai_explanation` (899–1110)
  - `ee_explain`
- **`gui_app.sce`:** `on_explain`, `refresh_ai_insights`
- **`market_data_adapter.sce`:** 660–705 and `mda_sanitize_error`, for scope only
- **Scilab:** `modules/webtools/help/en_US/http_post.xml`, `includes/sciCurl.hxx`, `modules/gui/etc/XConfiguration-web.xml`
- **The user's Scilab preferences:** cookie mode and proxy-enabled flag only, with credentials redacted

### 2.2 The `http_post` call

```
[resp_val, http_code] = http_post(endpoint_url, json_payload, headers=headers_vec,
                                  timeout=timeout_sec, follow=%f, verbose=%f);
```

- The signature matches the Scilab 2026.1 documentation: `[result, status, headers] = http_post(url, data, <opt_args>)`. The named options are `headers`, `cookies`, `cert`, `follow`, `auth`, `verbose`, `timeout` and `format`.
- `data` is the `toJSON` string. Content-Type is supplied explicitly as a header.
- A named-argument stub of `http_post` in the real GUI path received 6 arguments: url, data, headers, `timeout=15`, `follow=F`, `verbose=F`. No `cert` argument was passed.
- If `exists("http_post") == 0`, the wrapper raises an error. There is **no fallback** to `host`, `unix_*`, `dos` or `curl`. A grep of `explanation_engine.sce` finds no remaining `host(`, `mputl` or `mopen` on the AI path.

### 2.3 Loopback results (real `http_post`, current engine)

| Check | Result |
|---|---|
| Where the key travels | Only in the `x-goog-api-key` header. 0 occurrences in path, query, body or any other header. |
| Redirects (307 to another port, 302 to `localhost`) | **Not followed**: the status is returned and the app falls back with "HTTP 30x Unexpected Provider Response". The redirect target received **0** requests from app code. |
| Same redirects with `follow=%t` (shown only to prove the flag matters) | libcurl **forwards `x-goog-api-key` to the new host and port** |
| TLS with an untrusted self-signed certificate | **Rejected:** "SSL peer certificate or SSH remote key was not OK". The default `cert` setting verifies peers, so the docs are confirmed. |
| Timeout (server delays 4 s) | `timeout_seconds` 0.5 is clamped to 1 s and fails after 1.0 s. 3 fails after 3.0 s. 0, −1, NaN and Inf fall back to the 15 s default. 1e6 is clamped to 120. No key in any message. |
| Connection refused | "Could not connect to server". No key. |
| `verbose=%t` (demonstration only) | libcurl prints `x-goog-api-key: <key>` to the console. The app's `verbose=%f` prevents this. |

### 2.4 Temporary and cookie files (claim inaccurate)

`http_post` uses the Scilab **Web → Cookies** preference. Scilab's shipped default (`XConfiguration-web.xml`) and this machine's setting are both `mode="2"`, which is **Private**: cookies are kept in `TMPDIR/cookies.txt`.

The first real `http_post` call created `TMPDIR/cookies.txt`. A server-set cookie was then replayed on 60 later requests to that host. The file never contained the key; it holds only what servers set.

The report says the file appears only "if a user manually sets Scilab Web Preferences → Cookies = Private" and that there are "0 temp files". Both statements are wrong. This is not a credential leak, but it is a temp file and should be documented, or prevented with an explicit cookies policy.

Group 14 and GUI check 7 can't see this, because they mock the transport and only look for the two old filenames.

---

## 3. Credential leakage and input validation

### 3.1 Exposure vectors tested

| Vector | Result |
|---|---|
| URL query | None (0 / 64 requests) |
| Process arguments | None. 0 children of Scilab, and no command line contained the key during the run. |
| Environment | The key can come from `STOCKVISION_AI_KEY` / `GEMINI_API_KEY`. It is then visible in the Scilab process environment to same-user processes. This is inherent to environment configuration, and no child processes now inherit it. |
| Logs / console | None with `verbose=%f` |
| Status bar / AI panel | None, across 23 response types, plus a 403 body echoing the key and fully or partially malformed JSON containing it. The fixed fail strings never include response bodies. `fromJSON` error snippets include only about 10 characters of the body. |
| Temp files | None containing the key. `cookies.txt` appears (§2.4). |
| Header injection | CR, LF, TAB, DEL and all codes below 32 in the key are rejected before transport. In the model, raw control characters are rejected, and `%0d%0a` is sent literally in the path (harmless). |
| Success path | **Not sanitized.** If the endpoint echoes the key in the generated text (my `m_echo200` case), it is displayed as-is. That only matters when the endpoint itself is untrusted, which is L-2. |
| Uncaught errors | `on_explain` shows a raw `lasterror()` without sanitizing it. I found no path where that string contains the key. Info only. |

### 3.2 Validation matrix (`ee_generate_ai_explanation`)

| Input | Outcome |
|---|---|
| Key empty, blank or placeholder | Offline mode |
| Key numeric, vector or boolean | Offline mode |
| Key with CR/LF, LF, TAB or DEL | Rejected: "control characters rejected" |
| Key with inner space, `:` or non-ASCII (`é`) | **Accepted and sent verbatim.** Not injectable, but nothing enforces a charset such as `[A-Za-z0-9_-]`. |
| Key of 2 characters | Accepted. The sanitizer skips keys shorter than 4 characters. |
| Base URL `ftp://`, `file://`, `javascript:`, `https://` with no host, `http:/x`, empty, numeric or vector | Rejected |
| Base URL containing `?` or `#` | Rejected |
| Base URL with a backslash | Reaches curl, which rejects it as a malformed URL |
| **Base URL `http://` (plaintext)** | **Accepted.** The key would cross the network in clear text. |
| **Base URL `http://generativelanguage.googleapis.com@127.0.0.1:…`** | **Accepted.** The request (and key) went to the loopback host, and curl also added a Basic `Authorization` header. |
| Base URL with `/x/../` or `%2e%2e` | Accepted (no `..` check on the base URL) |
| Model with `../`, space, `?` or TAB | Rejected |
| Model with `%2e%2e`, `@` or `%0d%0a` | Accepted. These only affect the path, not the host. |

**Trust model (L-2).** The endpoint comes only from `config/ai_config.json`. If that file is missing, it comes from the **tracked** `config/ai_config.json.example`. A key supplied by environment variable is then sent to whatever endpoint that tracked file names. Pinning `https://` and an allow-listed host (`generativelanguage.googleapis.com`), or warning loudly when the host differs, would close this.

### 3.3 Sanitizer (`ee_sanitize_error`)

Masked correctly:

- the exact key
- `x-goog-api-key:` / `X-GOOG-API-KEY:` (case-insensitive, with or without a space)
- `key=` and `api_key=`
- `Authorization:` and `Bearer`
- a JSON `-`-escaped key (Scilab normalises it)

**Not masked:**

- a 13-character prefix of the key
- the key upper-cased
- the key split by a newline
- the key percent-encoded

No current code path produces any of these forms, so this is defence in depth only. The sanitizer also over-masks: `monkey=5` becomes `monkey=***MASKED***`. That is harmless.

---

## 4. Fallback behaviour

| Response | Result |
|---|---|
| 200 with valid JSON, as a struct or as `text/plain` | `AI_GEMINI_LIVE` |
| 200 with `candidates[0].content.parts[0].text` numeric | `AI_GEMINI_LIVE` (number coerced) |
| 200 with short text, no `candidates`, `candidates` as a string, HTML, or broken JSON | `FALLBACK_TO_OFFLINE` with a fixed or sanitized reason |
| 204, 302, 307, 400, 401, 403, 404, 418, 429, 500, 502, 503 | `FALLBACK_TO_OFFLINE` with a status-specific fixed message |
| Timeout, refused connection, TLS failure | `FALLBACK_TO_OFFLINE` with the curl reason (no URL, no key) |
| `http_post` missing | Raises an error, which is caught and leads to fallback. There is no shell path. (Checked by source inspection; I did not remove the builtin at runtime.) |

No case echoed a response body or the key.

---

## 5. Regression tests and mutation analysis

### 5.1 Suites (isolated copy, all exit 0)

| Suite | Result |
|---|---|
| `test_explanation_engine.sce` | **99 / 0** (Group 14: 12 / 0) |
| `test_gui_workflow.sce` | **74 / 0** (check 7: 4 / 0) |
| `test_model_engine.sce` | 390 / 0 |
| `test_market_data_adapter.sce` | 96 / 0 |
| `test_forecasting_phase2.sce` | 93 / 0 |
| `test_statistical_integrity_phase5.sce` | 54 / 0 |
| **Core total** | **806** |
| Cached benchmark | 95 / 0 |
| No-cache benchmark | 91 / 0 |
| E2E cached | 54 / 0 / 0 skipped |
| E2E clean-room | 52 / 0 / 2 skipped |

Every reported count reproduces.

### 5.2 The reported "Group 14 against `42b12b6`: 4 passed, 8 failed"

**Reproduced exactly** using a standalone copy of Group 14. The full current test file cannot run on the baseline engine: it stops with "Invalid index" at line 405 in an earlier group and hangs until the timeout.

On the pre-F-2 engine, the result is 5 passed / 7 failed.

The four assertions that **survive on baseline**:

| Assertion | Why it passes on baseline | Real defect? |
|---|---|---|
| Sanitizer masks header, Bearer and literal key | The baseline sanitizer already replaced the literal key | No. A legitimate pass. |
| "Endpoint URL contains zero API keys" | **Vacuous.** The baseline never calls the mocked transport, so `spy_url` stays `""`. In reality the baseline put the key in the URL. | Test weakness |
| "HTTP 403 echoing secret falls back without leaking" | **Vacuous.** The baseline's `host` stub returned 99, so no 403 was ever produced | Test weakness |
| "CRLF injection and non-HTTP scheme rejected before transport" | **Vacuous.** `spy_post_calls == 0` because the baseline used `host`, not the spy | Test weakness |

The pre-F-2 engine also passes "zero temp files". It created those files and then deleted them, so the end-of-call check can't see them.

**Fix:** each assertion should also require `spy_post_calls == 1` (or `== 0` where rejection is expected). Without that, these assertions can't distinguish "the code is safe" from "the code bypassed the spy".

### 5.3 Single-change mutants of the current engine (full explanation suite)

| ID | Mutation | Group 14 | Suite | Verdict |
|---|---|---|---|---|
| K1 | Key appended to the URL as `?key=` | 11 / 1 | exit 1 | **Killed** (URL assertion) |
| K2 | Control-character check disabled | 11 / 1 | exit 1 | **Killed** (14e) |
| K3 | Scheme check disabled | 11 / 1 | exit 1 | **Killed** (14e, `file://`) |
| K7 | Literal-key redaction removed | 12 / 0 | exit 1 | Killed by an older group ("Explicit secret string masked"), not by Group 14 |
| K8 | `x-goog-api-key` regex removed | 12 / 0 | exit 0 | Survives. Literal-key redaction still masks the key. **Equivalent, not a defect.** |
| K4 | `follow=%t` | 12 / 0 | exit 0 | **Survives. Real exposure:** on loopback the key was forwarded to a different port and host in 4 app requests, and the app reported `AI_GEMINI_LIVE`. |
| K5 | `verbose=%t` | 12 / 0 | exit 0 | **Survives. Real exposure:** the key was printed to the console 58 times |
| K6 | `cert="none"` | 12 / 0 | exit 0 | **Survives. Real exposure:** the self-signed impostor was accepted and received the key |
| K9 | Payload written to a new temp file | 12 / 0 | exit 0 | **Survives.** The temp-file check only looks for the two old filenames. |

**Conclusion.** The current code is correct, but nothing tests its three most important transport properties: no redirects, no verbose output, certificate verification on. All repo transport tests replace `ee_http_post_json`, so the real `http_post` call is never exercised.

A named-argument stub of `http_post` itself, as I used for the GUI probe, can assert `follow=F`, `verbose=F` and no `cert` argument. A check that `TMPDIR` is unchanged would catch K9.

### 5.4 GUI check 7

All four checks pass and test sensible things:

- 0 calls on ordinary actions
- 1 call on Explain
- the key in the header, not the URL
- no leak into the status bar or panel

They share the mock's limitations above.

---

## 6. Permanent harness (`reports/audit/harness/repro_gui.sce`)

**Reproduced:** 81 passed / 1 failed. The failure is "Explain Forecast in AI mode issues exactly one host call (0)". `repro_engine.sce` gives 128 / 4, where the 4 failures are open F-6 adapter errors, not F-2. The repo's `git status` was identical before and after.

**Diagnosis.** The assertion is stale. With F-2, `on_explain()` makes **0 `host()` calls and 1 `http_post` call**. My stub of `http_post` with named arguments recorded `follow=F`, `verbose=F`, `timeout=15`, no `cert`, and the key only in the header. The harness's own `http_post` stub already counts this call in `HTTPCALLS`.

The old "API key NOT present in curl command line" check sits inside `if size(HOSTCMDS, "*") > 0`. It now **silently does not run**, which is why the total fell from 83 to 82.

**Correct fix.** Do not delete the check; replace it:

1. Assert `HOSTCALLS` delta == 0 **and** `HTTPCALLS` delta == 1 for `on_explain()`.
2. Make the stub record the URL and headers. Assert that the key is absent from the URL and present only as `x-goog-api-key: …`. Ideally also assert `follow=%f`, `verbose=%f` and no `cert`.
3. Make the argument-list check unconditional (`HOSTCMDS` must be empty), so it can't be skipped.

I have not edited the harness.

**Related (pre-existing F-13).** Toggling the AI-mode dropdown while the AI tab is visible makes **one credential-bearing `http_post` request**. The harness note still says "host calls=0" because it counts the wrong primitive. This is not an exposure, but a request the user didn't explicitly ask for.

---

## 7. Remaining risks and unverified behaviour

| ID | Severity | Item |
|---|---|---|
| L-1 | P3 | No test guards `follow=%f`, `verbose=%f` or the default `cert`. Mutants K4/K5/K6 re-open real exposures undetected. Three Group 14 assertions are vacuous when the spy isn't called. The temp-file check looks only for old filenames. |
| L-2 | P3 | `base_url` is not pinned: plaintext `http://`, arbitrary hosts and `user@host` confusion are accepted. The tracked `ai_config.json.example` controls the endpoint for environment-supplied keys when `ai_config.json` is absent. |
| L-3 | P3 (report accuracy) | Scilab's default Private cookie mode writes `TMPDIR/cookies.txt` on the first call and replays server cookies. The key is not stored there. The report's "0 temp files" and "only if manually set" claims are wrong. |
| L-4 | P3 | The sanitizer is exact-match only: prefixes, case changes, split or percent-encoded forms are unmasked, and keys under 4 characters are skipped. No current path triggers this. |
| L-5 | P3 | The AI success text is displayed unsanitized. It matters only if the endpoint is hostile (L-2). |
| L-6 | P3 (carried F-13) | The AI-mode dropdown triggers a Gemini request |
| L-7 | Info | No key charset validation (space, `:` and non-ASCII are sent). `on_explain` shows a raw `lasterror()`. An environment key is visible to same-user processes. |
| Unverified | – | Live Gemini (TLS chain, real error bodies, whether Google sets cookies). A Scilab proxy configuration. Linux/macOS builds. |

---

## 8. Can F-2 close?

**Yes.** The finding as defined is fixed and independently verified:

- The credential no longer appears in process arguments, URLs, temp files or error text.
- Redirects are not followed.
- TLS peers are verified.
- Every failure degrades to offline mode without echoing bodies or secrets.

L-1 should be fixed soon, because the safety of F-2 now rests on three flags that no test protects. L-2 is a sensible hardening step. Neither blocks closure.

---

## 9. Separate follow-up: Twelve Data `apikey=` (not part of F-2)

`market_data_adapter.sce:678–686` builds:

```
cfg.base_url + "/time_series?symbol=…&interval=1day&outputsize=…&apikey=" + cfg.api_key
```

and calls `http_get(url)`. This is in-process, so there is no argument-list exposure. However:

- The key sits in the **URL query**, so it reaches HTTP access and proxy logs, and any error text that `mda_sanitize_error` misses.
- `base_url` (from config) is not validated, so plaintext `http://` and arbitrary hosts are accepted.
- The key is not validated: `&` or `#` in a key would alter the query, and control characters are not rejected.
- The symbol and exchange are validated by BUG-10's deny-list; the key is not.
- It uses the same unguarded `http_get` defaults: cookies, and redirects, which are off by default.

**Recommendation:** a separate ticket.

- Send the key as an HTTP header. Twelve Data supports `Authorization: apikey <key>`.
- Validate `base_url` (`https://` and an allow-listed host) and the key charset.
- Pass `follow=%f` explicitly.
- Add the same named-argument stub tests recommended in L-1.

This review does not change it.

---

## 10. Confirmation

- **Repository.** No source, test, documentation, harness, report or configuration file was modified. The only new file is this review. Nothing was staged, committed, pushed or deployed, and HEAD is still `42b12b6`.
- **Credentials.** The real API keys were never read or printed, and the private market-data config was excluded from every copy.
- **Network.** All HTTP traffic went to 127.0.0.1 with synthetic credentials.
- **Secret scan.** No Google-key-shaped string (`AIza` + 35 characters) exists in the working tree. Only three labelled dummies are present (`…ADVERSARIAL_DUMMY…`, `…E2E_LOOPBACK_DUMMY…`, `…GUI_ADVERSARIAL…`).
- **Scratch files.** Mutant copies, logs and the throwaway TLS key are in the session scratch directory, not in the repository. After this review, `f2_loop.sce`, `gui_f2.sce`, `t14_port.sce` and `loop_server.py` were copied unchanged into `reports/audit/harness/` at the user's request; see the README there. The TLS key was deliberately not copied.
