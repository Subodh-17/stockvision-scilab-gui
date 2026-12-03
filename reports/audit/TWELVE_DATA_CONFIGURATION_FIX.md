# StockVision — Twelve Data Live Fetch Configuration Fix

**Repository:** `E:\Projects\StockVision`  
**Branch / Base Commit:** `main` @ `42b12b6`  
**Runtime Audited:** Windows 11 64-bit, Scilab `2026.1.0` (`WScilex-cli.exe` / `WScilex.exe`)  
**Date:** 2026-12-03  
**Verdict:** **PASS WITH LIMITATIONS**

---

## 1. Phase 1 Diagnosis & Root Causes

### 1.1 Runtime Verification of Local Configuration
- **`config/market_data_config.json`:** Present (`283` bytes, no UTF-8 BOM), valid JSON, `provider = "twelvedata"`, `cache_enabled = true`, `cache_ttl_hours = 4`, `default_outputsize = 120`, and contains a non-empty 32-character `api_key` (not a placeholder; value never printed or altered).
- **Environment & `.env`:** `TWELVE_DATA_API_KEY` is unset in process, HKCU, and HKLM Windows environments. No `.env` file exists at repository root or app folder.
- **Standard Exec Check (`exec(".../gui_app.sce", -1)`):** In both `WScilex-cli.exe` and `WScilex.exe` (tested from `E:\Projects\StockVision`, `01_Source_Code\scilab_gui_app`, and `C:\Windows\Temp`), `APP_DIR`, `MDA_SCRIPT_DIR`, `mda_project_root()`, and `mda_load_config()` resolve `config/market_data_config.json` (`key_len = 32`, `config_error = ""`).

### 1.2 Defects Found in Configuration Resolution & GUI Diagnostics
Even though a standard repo launch reads `config/market_data_config.json`, tracing [`market_data_adapter.sce`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/market_data_adapter.sce) and [`gui_app.sce`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/gui_app.sce) revealed **five real configuration defects**:

1. **Cleared/Uninitialized Global Crash in [`mda_adapter_dir`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/market_data_adapter.sce#L63-L97):**
   `global MDA_SCRIPT_DIR APP_DIR;` creates `[]` (`typeof == "constant"`) whenever globals are cleared (`clearglobal`) or uninitialized, while `exists(...)` still returns `1`. Evaluating `exists("MDA_SCRIPT_DIR") & MDA_SCRIPT_DIR <> "" & isdir(MDA_SCRIPT_DIR)` outside `try` threw `isdir: Wrong type for input argument #1: Matrix of strings expected.` at runtime. Additionally, [`mda_project_root`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/market_data_adapter.sce#L100-L118) did not normalize paths or check `pwd()/../`.
2. **Misleading Missing-Key Error in [`on_fetch_market_data`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/gui_app.sce#L823-L876):**
   `gui_app.sce` ignored `cfg.config_error` and unsupported `cfg.provider` values whenever `cfg.api_key == ""`. Malformed JSON, non-object JSON roots, unsupported providers, or invalid key types all displayed the generic `"Twelve Data API key required for live fetch..."` message. In addition, the empty Live Market placeholder (`dataset_idx = 5`, `INFY`) falsely displayed `"Currently active: Live Market: India NSE (Twelve Data) ... Click Run Analysis"` while `app_state.data` was empty (F-12).
3. **Silent Repo Fallback on Missing `custom_path` in [`mda_load_config`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/market_data_adapter.sce#L271-L420):**
   Calling `mda_load_config(custom_path)` when `custom_path` did not exist silently fell through to repository `cand1..cand5` paths (returning the real repo config instead of failing explicitly).
4. **Incomplete Placeholder, Whitespace & `.env` Handling:**
   - Only `"YOUR_TWELVE_DATA_API_KEY_HERE"` was rejected; documented placeholders `"YOUR_ACTUAL_TWELVE_DATA_API_KEY"` (`README.md`) and `"YOUR_KEY_HERE"` (`gui_app.sce`) were accepted as live keys.
   - Scilab `stripblanks()` left `\t`, `\r`, and `\n` attached to `TWELVE_DATA_API_KEY`, and HTTP delimiter/control characters in keys were not rejected before request construction.
   - Optional `.env` (`*.env` in `.gitignore`) had no safe fallback parser.
5. **Short-Circuit Guard Safety (`&` vs `&&`):**
   Unguarded `isfield(cfg, ...) & cfg.<field>` patterns in Scilab evaluate both sides when a partial `config_override` struct omits optional fields.

---

## 2. Exact Files Changed

1. **[`01_Source_Code/scilab_gui_app/market_data_adapter.sce`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/market_data_adapter.sce):**
   - [`mda_norm_dir`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/market_data_adapter.sce#L45-L60), [`mda_adapter_dir`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/market_data_adapter.sce#L63-L97), [`mda_project_root`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/market_data_adapter.sce#L100-L118): Type-safe directory resolution using `fullpath()` normalization and multi-depth CWD fallback (never calls `isdir([])` after `clearglobal`).
   - [`mda_trim_key_edges`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/market_data_adapter.sce#L141-L176), [`mda_is_placeholder_key`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/market_data_adapter.sce#L179-L195), [`mda_validate_key_value`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/market_data_adapter.sce#L198-L236), [`mda_read_dotenv_key`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/market_data_adapter.sce#L239-L268): Trims space/tab/CR/LF and matching quotes, rejects all documented placeholders case-insensitively, blocks control characters/whitespace/URL delimiters (`&`, `?`, `#`, `=`) without echoing the key, and safely parses optional `.env`.
   - [`mda_load_config`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/market_data_adapter.sce#L271-L420): Deterministic path resolution, explicit `custom_path` non-fallback error, JSON root/provider/key validation, `cfg.key_state` tracking (`"valid" | "missing" | "empty" | "placeholder" | "invalid"`), and precedence handling.
   - [`mda_sanitize_error`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/market_data_adapter.sce#L529-L555): Added case-insensitive `(?i)` regex masking for `apikey=`, `api_key=`, and `Authorization:` headers plus trimmed raw key replacement.
   - [`mda_fetch_market_data`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/market_data_adapter.sce#L844-L936): Validates provider (`twelvedata`), `cfg.config_error`, and key validity before constructing any request URL.
2. **[`01_Source_Code/scilab_gui_app/gui_app.sce`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/gui_app.sce#L823-L876):**
   - Updated `on_fetch_market_data()` to surface `cfg.config_error`, unsupported provider, placeholder key, and empty key diagnostics accurately in the status bar and Info panel without modal crashes or secret disclosure, and aligned placeholder Info panel copy with `has(app_state.data)` (using `&&` guards and consistent `YOUR_ACTUAL_TWELVE_DATA_API_KEY` documentation).
3. **[`01_Source_Code/scilab_gui_app/test_market_data_adapter.sce`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/test_market_data_adapter.sce#L462-L573):**
   - Added Group 8 (`12a`–`12f`, `+14` assertions $\to$ `110` total) covering cleared globals + `TMPDIR` CWD, missing explicit `custom_path`, documented placeholders, tab/CRLF env trimming, invalid delimiter rejection without secret leak, unsupported provider, non-object JSON, `.env < JSON < process env` precedence, and case-insensitive `APIKEY`/`Authorization` redaction.
4. **[`01_Source_Code/scilab_gui_app/test_gui_workflow.sce`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/test_gui_workflow.sce#L291-L333):**
   - Added Check 8 (`+5` assertions $\to$ `79` total) verifying `Live Market: India NSE (Twelve Data)` / `INFY` placeholder isolation, malformed JSON diagnostics in GUI (without `"API key required"` misdirection), and mocked live `INFY` `NSE` fetch with zero credential leakage in status bar or `info_dq`.

*(Unchanged: [`model_engine.sce`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/model_engine.sce), [`explanation_engine.sce`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/explanation_engine.sce), `config/market_data_config.json`, and all prior uncommitted fixes/audit reports were preserved.)*

---

## 3. Configuration Precedence (Deterministic)

[`mda_load_config`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/market_data_adapter.sce#L271-L420) resolves configuration in strict, deterministic order:

1. **Highest — Process Environment Variable (`TWELVE_DATA_API_KEY`):** Overrides file sources when non-empty and not a known placeholder; empty/whitespace/placeholder values never overwrite a valid file key.
2. **Middle — JSON Configuration File:**
   - When `custom_path` is provided: reads ONLY `custom_path` (missing `custom_path` sets `cfg.config_error` and does not fall back to repository files).
   - Otherwise checks: `<project_root>/config/market_data_config.json`, `<project_root>/market_data_config.json`, `<adapter_dir>/../../config/market_data_config.json`, `<pwd>/config/market_data_config.json`, `<pwd>/market_data_config.json`, and finally `.example` files strictly for non-key defaults (`cfg.api_key` stays `""`).
3. **Lowest — Optional `.env` File:** Checked only when `custom_path` is omitted, no valid JSON key is present, and `cfg.config_error == ""` (`<project_root>/.env`, then `<pwd>/.env` for `TWELVE_DATA_API_KEY=...`).

---

## 4. Verification Results (Isolated Copy, Scilab `2026.1.0`)

All checks ran after the final edit inside an isolated temporary copy (excluding `.git`, private `config/market_data_config.json`, and `config/ai_config.json`) with live environment keys unset and zero live network calls:

| Check / Suite | Passed | Failed | Skipped | Exit Code |
|---|---:|---:|---:|---:|
| `test_market_data_adapter.sce` | **110** | 0 | — | **0** |
| `test_gui_workflow.sce` | **79** | 0 | — | **0** |
| `test_model_engine.sce` | **390** | 0 | — | **0** |
| `test_explanation_engine.sce` | **99** | 0 | — | **0** |
| `test_forecasting_phase2.sce` | **93** | 0 | — | **0** |
| `test_statistical_integrity_phase5.sce` | **54** | 0 | — | **0** |
| **Core Unit Total** | **825** | **0** | — | **All 0** |
| `run_reproducible_benchmark.sce` (cached) | **95** | 0 | 0 | **0** |
| `tools/test_benchmark_nocache.sce` | **91** | 0 | 0 | **0** |
| `tools/verify_e2e_release.sce` (cached) | **54** | 0 | 0 | **0** |
| `tools/verify_e2e_release.sce` (`STOCKVISION_NO_CACHE=1`) | **52** | 0 | **2** | **0** |
| Cross-CWD GUI Check (`cd("C:/Windows/Temp")`, dummy config, NSE `INFY`, mocked `http_get`) | **`data_n=65` (`INFY`, `NSE`, `LIVE_MARKET`)** | 0 | — | **0** |
| Permanent harness `repro_engine.sce` (`reports/audit/harness/`) | `128` | `4` *(pre-existing F-6 BUG-04 residue)* | `2` *(no `SV_REAL_BOM`)* | `0` |
| Permanent harness `repro_gui.sce` (`reports/audit/harness/`) | `81` | `1` *(frozen pre-F2 `HOSTCALLS==1` check)* | — | `0` |

---

## 5. Security Assessment & Remaining URL-Key Exposure

- **No Real Credential Exposed or Modified:** `config/market_data_config.json` still has its original `283`-byte timestamp (`25-10-2026 09:42:01 PM`) and remains untracked and `.gitignore`d. Its real API key was never printed, logged, echoed in tests/reports, or staged. Repository secret scans confirmed zero leaked keys in working-tree source, docs, or tests (only dummy test fixtures).
- **Safe Error Reporting:** Configuration validation errors (`mda_validate_key_value`, `mda_load_config`, `on_fetch_market_data`) never echo raw keys, and `mda_sanitize_error` masks `apikey=`, `api_key=`, `Authorization:` headers, and trimmed raw keys case-insensitively. Complete request URLs are never logged.
- **Remaining Security Follow-Up (Out of Scope per Phase 3):** In [`mda_fetch_market_data`](file:///E:/Projects/StockVision/01_Source_Code/scilab_gui_app/market_data_adapter.sce#L906-L914), Twelve Data requests still pass the credential in the `?apikey=` query parameter of native in-process `http_get(url)` (no OS child process / shell command line). Migrating Twelve Data authentication from `?apikey=` query string to an HTTP `Authorization: apikey <KEY>` header remains a separate follow-up outside this configuration fix.
- **Independent Review Limitations ([`INDEPENDENT_REVIEW_TWELVE_DATA_CONFIGURATION.md`](file:///E:/Projects/StockVision/reports/audit/INDEPENDENT_REVIEW_TWELVE_DATA_CONFIGURATION.md)):**
  - `TD-1` / `TD-2`: An invalid `TWELVE_DATA_API_KEY` env var falls back silently when a JSON key is valid, and a valid env key clears malformed-JSON or missing-`custom_path` errors (`Unsupported market data provider` still blocks).
  - `TD-3` / `TD-7`: After `clearglobal` with an unrelated CWD (not normal GUI launch), fallback resolves to CWD (which may miss repo config or read a local CWD `.env`/config if repo config is absent).
  - `TD-4` / `TD-6` / `TD-8` / `TD-9`: Placeholder env var with no JSON blames the `.example` path; `.env` inline comments trigger the whitespace error; `base_url` lacks HTTPS/host allowlisting; fetch-time `config_override` provider/key guards and direct `mda_parse_timeseries_response` exceptions lack dedicated unit assertions (GUI sanitizes them); clean-copy missing-`custom_path` key-empty check relies on its companion `not found` assertion to discriminate.
- **Verification Scope Distinction (Configuration Resolution vs Live API):**
  - **Verified:** Cross-directory path discovery, deterministic precedence (`env > JSON > .env`), JSON/env/placeholder/error diagnostics, GUI Info/status behavior, error redaction, and mocked `INFY` `NSE` flow (`825` unit checks + benchmarks + E2E).
  - **NOT VERIFIED:** Live external HTTP requests to `api.twelvedata.com` (TLS/redirects/live 401/429/NSE/BSE responses) were excluded per safety constraints; all fetches used `mock_twelvedata_infy_nse.json` or synthetic payloads.

---

## 6. Final Git Status

- **Branch / HEAD:** `main` @ `42b12b6`
- **Staged Files (`git diff --cached --name-only`):** empty (`0` files staged; nothing committed, pushed, or deployed)
- **`git diff --check`:** exited `0`
- **Untracked / Modified:** Preserves all prior uncommitted audit/bug-fix work plus this task's narrow updates to `market_data_adapter.sce`, `gui_app.sce`, `test_market_data_adapter.sce`, `test_gui_workflow.sce`, and `reports/audit/TWELVE_DATA_CONFIGURATION_FIX.md` (`config/market_data_config.json` remains untracked and ignored).
