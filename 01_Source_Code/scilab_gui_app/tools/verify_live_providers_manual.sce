// ============================================================================
// tools/verify_live_providers_manual.sce -- Opt-In Live Provider Verification
//
// OWNER-CONTROLLED MANUAL CHECK ONLY. NEVER run by CI or offline test suites.
//
// Prerequisites (set in your interactive shell using DISPOSABLE keys, then revoke):
//   STOCKVISION_ALLOW_LIVE_CHECK=1   (required explicit opt-in guard)
//   TWELVE_DATA_API_KEY=<disposable> (optional; checks /time_series header auth)
//   GEMINI_API_KEY=<disposable>      (optional; checks :generateContent header auth)
//
// Safety guarantees:
//   - Refuses to make any network request unless STOCKVISION_ALLOW_LIVE_CHECK == "1".
//   - Reads credentials strictly from process environment variables (never files/prompts).
//   - Never prints API keys, Authorization headers, or x-goog-api-key headers.
//   - Disables local cache writes (cache_enabled = %f) for the Twelve Data check.
//   - Uses minimal request sizes (outputsize = 30, maxOutputTokens = 120) to avoid waste.
//
// Usage (PowerShell):
//   $env:STOCKVISION_ALLOW_LIVE_CHECK = "1"
//   $env:TWELVE_DATA_API_KEY = "<disposable_key>"
//   $env:GEMINI_API_KEY = "<disposable_key>"
//   & "C:\Program Files\scilab-2026.1.0\bin\WScilex-cli.exe" -nb -f 01_Source_Code/scilab_gui_app/tools/verify_live_providers_manual.sce
//   Remove-Item Env:STOCKVISION_ALLOW_LIVE_CHECK, Env:TWELVE_DATA_API_KEY, Env:GEMINI_API_KEY -ErrorAction SilentlyContinue
// ============================================================================

clear;
mprintf("======================================================================\n");
mprintf("  StockVision Owner-Controlled Live Provider Verification\n");
mprintf("======================================================================\n\n");

if getenv("STOCKVISION_ALLOW_LIVE_CHECK", "0") <> "1" then
    mprintf("[ABORT] Live checks disabled. Set STOCKVISION_ALLOW_LIVE_CHECK=1 to opt in.\n");
    mprintf("        No network requests were issued.\n");
    exit(2);
end

try
    T_DIR = get_absolute_file_path("verify_live_providers_manual.sce");
catch
    T_DIR = pwd() + filesep();
end
APP_DIR = fullpath(T_DIR + "..") + filesep();
exec(APP_DIR + "model_engine.sce", -1);
exec(APP_DIR + "market_data_adapter.sce", -1);
exec(APP_DIR + "explanation_engine.sce", -1);

td_key = stripblanks(getenv("TWELVE_DATA_API_KEY", ""));
gm_key = stripblanks(getenv("STOCKVISION_AI_KEY", ""));
if gm_key == "" then gm_key = stripblanks(getenv("GEMINI_API_KEY", "")); end

n_fail = 0;

// --- 1. Twelve Data Header-Auth Check (/time_series, outputsize=30, no cache) ---
if td_key == "" then
    mprintf("[SKIP] Twelve Data: TWELVE_DATA_API_KEY not set in environment.\n");
else
    cfg_td = mda_default_config();
    cfg_td.api_key = td_key;
    cfg_td.cache_enabled = %f;
    cfg_td.allow_loopback_base_url = %f;
    cfg_td.base_url = "https://api.twelvedata.com";
    cfg_td.timeout_seconds = 15;
    try
        d_live = mda_fetch_market_data("AAPL", "NASDAQ", 30, %t, cfg_td);
        mprintf("[PASS] Twelve Data: received %d bars for %s (%s, %s, %s).\n", ..
                d_live.n, d_live.symbol, d_live.exchange, d_live.currency, d_live.source_mode);
        mprintf("       Header-only Authorization: apikey auth confirmed on /time_series.\n");
    catch
        err_td = mda_sanitize_error(lasterror(), td_key);
        mprintf("[FAIL] Twelve Data: %s\n", err_td);
        n_fail = n_fail + 1;
    end
end

// --- 2. Google Gemini Header-Auth Check (:generateContent, minimal token cap) ---
if gm_key == "" then
    mprintf("[SKIP] Gemini: GEMINI_API_KEY / STOCKVISION_AI_KEY not set in environment.\n");
else
    sample_data = load_dataset(APP_DIR + "sample_data" + filesep() + "tech_growth_stock.csv");
    snap_live = ee_build_snapshot(sample_data, [], [], [], [], [], ..
        struct("buy", 0.5, "sell", -0.5, "cost", 0.1, "slip", 0.05, "capital", 100000, "split_ratio", 0.8, "ar_lookback", 10, "n_folds", 5));
    cfg_gm = ee_default_config();
    cfg_gm.api_key = gm_key;
    cfg_gm.base_url = "https://generativelanguage.googleapis.com/v1beta/models";
    cfg_gm.allow_loopback_base_url = %f;
    cfg_gm.max_output_tokens = 120;
    cfg_gm.timeout_seconds = 15;
    [gm_lines, gm_status, gm_mode] = ee_generate_ai_explanation(snap_live, cfg_gm);
    gm_status_clean = ee_sanitize_error(gm_status, gm_key);
    if gm_mode == "AI_GEMINI_LIVE" then
        mprintf("[PASS] Gemini: mode=%s status=%s (%d lines).\n", gm_mode, gm_status_clean, size(gm_lines, 1));
        mprintf("       Header-only x-goog-api-key auth confirmed on %s.\n", cfg_gm.model);
    else
        mprintf("[FAIL] Gemini: mode=%s status=%s\n", gm_mode, gm_status_clean);
        n_fail = n_fail + 1;
    end
end

// Clear in-memory key copies before exit
td_key = ""; gm_key = "";
mprintf("\nReminder: revoke your disposable API keys immediately after checking.\n");
if n_fail > 0 then exit(1); end
exit(0);
