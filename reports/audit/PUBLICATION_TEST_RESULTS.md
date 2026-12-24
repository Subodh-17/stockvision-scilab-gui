> **HISTORICAL SNAPSHOT (2026-12-03):** This file records pre-Phase-2 baseline results (`42b12b6` + patch). Current verified V3 results live in `README.md` Section 15 and `reports/audit/STOCKVISION_FINAL_PROJECT_CLOSURE.md`.

# StockVision — Publication Bundle Verification & Test Results

**Reconstructed Target:** Fresh clone of `42b12b6` (`origin/main`) + `tracked_changes.patch` + `new_files/`  
**Runtime:** Windows 11 64-bit, Scilab `2026.1.0` (`WScilex-cli.exe -nb -f`)  
**Isolation:** No `.git` mutations, no `config/market_data_config.json`, no `config/ai_config.json`, no `.env`, `TWELVE_DATA_API_KEY` / `STOCKVISION_AI_KEY` / `GEMINI_API_KEY` unset, zero external network requests.  
**Audit Date:** 2026-12-03

---

## 1. Clean-Room Reconstructed Clone Results (No Local Cache)

In a pure GitHub clone (`cache/` excluded per `.gitignore`):

| Suite / Check | Passed | Failed | Skipped | Exit Code | Notes |
|---|---:|---:|---:|---:|---|
| `test_model_engine.sce` | **390** | 0 | — | **0** | Core statistical & engine unit suite |
| `test_market_data_adapter.sce` | **110** | 0 | — | **0** | Group 8 config resolution, precedence & redaction (mocked HTTP) |
| `test_explanation_engine.sce` | **101** | 0 | — | **0** | Group 14 `14a`–`14f` non-vacuous + `http_post` flags (`follow=%f`, `verbose=%f`) |
| `test_forecasting_phase2.sce` | **93** | 0 | — | **0** | Ridge L2 & 13-feature validation |
| `test_gui_workflow.sce` | **79** | 0 | — | **0** | Live `uicontrol` callbacks, AI isolation, mocked INFY NSE fetch |
| `test_statistical_integrity_phase5.sce` | **52** | 0 | **2** | **0** | `2` real-AAPL cache checks cleanly skipped when `cache/` absent (`L301-L316`) |
| **Clean-Room Core Total** | **825** | **0** | **2** | **All 0** | |
| `tools/test_benchmark_nocache.sce` | **91** | 0 | 0 | **0** | 5 offline datasets |
| `tools/verify_e2e_release.sce` (`STOCKVISION_NO_CACHE=1`) | **52** | 0 | **2** | **0** | Explicit skip accounting for absent local cache |
| `reports/audit/harness/repro_gui.sce` | **85** | **0** | — | **0** | Verifies `0` `host()` calls & `1` `http_post` header-auth call on Explain |
| `reports/audit/harness/repro_engine.sce` | **128** | **4** | **2** | **0** | Open pre-existing F-6 failures preserved honestly (see §3); `2` BOM checks omitted (`SV_REAL_BOM` unset) |

---

## 2. Reconstructed Clone + Local `cache/` Overlay Results

When local cached market payloads (`cache/market_data/*`) are additionally present:

| Suite / Gate | Passed | Failed | Skipped | Exit Code |
|---|---:|---:|---:|---:|
| Core Total (including `test_statistical_integrity_phase5.sce` `54 / 0`) | **827** | 0 | 0 | **0** |
| `run_reproducible_benchmark.sce` | **95** | 0 | 0 | **0** |
| `tools/verify_e2e_release.sce` | **54** | 0 | 0 | **0** |

*Clarification:* `README.md`, `CURRENT_STATUS.md`, and `TEST_SUMMARY.md` quote the **`827`** cached total (`54` in Phase 5); on a freshly cloned cacheless GitHub checkout, Phase 5 executes **`52`** checks (`2` cache checks skipped at runtime, **`825`** core total, `0` failures).

---

## 3. Known Open Failures & Explicitly Unverified Behavior (Retained)

1. **Twelve Data Live API Behavior (`NOT VERIFIED`):** Live HTTP requests to `api.twelvedata.com` (real auth, 401/429 handling, NSE/BSE symbol payloads, live TLS) were never executed; mocked `http_get` fixtures and synthetic payloads were used.
2. **Gemini Live API Behavior (`NOT VERIFIED`):** Live HTTP requests to `generativelanguage.googleapis.com` were never executed; mocked `http_post` stubs and a `127.0.0.1` loopback HTTP/TLS harness were used.
3. **Twelve Data URL Query-Parameter Exposure (Open Security Follow-Up):** `mda_fetch_market_data` in [`01_Source_Code/scilab_gui_app/market_data_adapter.sce`](../../01_Source_Code/scilab_gui_app/market_data_adapter.sce) still sends `&apikey=` in the URL query string via `http_get(url)` without `https://`/host pinning (`TD-8`).
4. **F-2 Endpoint Allowlist (`L-2` Open):** `ee_generate_ai_explanation` in [`01_Source_Code/scilab_gui_app/explanation_engine.sce`](../../01_Source_Code/scilab_gui_app/explanation_engine.sce) permits `http://` and arbitrary hosts via `base_url` (including `config/ai_config.json.example` fallback when `ai_config.json` is absent), rather than pinning `https://generativelanguage.googleapis.com`.
5. **Permanent Harness F-6 / BUG-04 Failures (`4` Failures Preserved in `repro_engine.sce`):**
   - `adapter: values = string -> UNCLEAN error: isfield: Wrong type...`
   - `adapter: values = number -> UNCLEAN error: isfield: Wrong type...`
   - `adapter error payload: status=error message numeric -> Undefined operation... %c_a_s`
   - `adapter error payload: status numeric -> convstr: Wrong type...`
   *(GUI callers catch and sanitize these raw adapter errors safely, while direct engine callers observe raw Scilab error strings.)*
