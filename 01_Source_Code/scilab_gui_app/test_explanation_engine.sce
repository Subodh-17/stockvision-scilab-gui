// ============================================================================
// test_explanation_engine.sce -- Verification Suite for StockVision Phase 3
//
// Tests:
//   - Configuration management & API credential sanitization
//   - Structured snapshot generation and field extraction
//   - Multi-model disagreement and consensus calculations
//   - Theil U1 and U2 interpretation across outperformance/parity/underperformance
//   - Prediction intervals and uncertainty calibration diagnostics
//   - Bit-for-bit deterministic offline reproducibility (Mode A)
//   - Small sample and data quality anomaly guards
//   - Real market data provenance and local cache freshness
//   - Evidence-grounded prompt construction (zero hallucination)
//   - Mode B mocked AI parsing and validation
//   - Network failure, HTTP error handling, and graceful fallback to Mode A
//   - GUI integration, tab switching, and stale-result protection
//
// Run headlessly:
//   WScilex-cli.exe -nb -f test_explanation_engine.sce
// ============================================================================

clear; clc;

_DIR = "";
try
    _DIR = get_absolute_file_path("test_explanation_engine.sce");
catch
    _DIR = pwd() + filesep();
end

// Track assertion counts
global n_pass n_fail;
n_pass = 0;
n_fail = 0;

function assert_true(cond, msg)
    global n_pass n_fail;
    if cond then
        n_pass = n_pass + 1;
        mprintf("  [PASS] %s\n", msg);
    else
        n_fail = n_fail + 1;
        mprintf("  [FAIL] %s\n", msg);
    end
endfunction

function assert_equal(actual, expected, msg)
    global n_pass n_fail;
    if actual == expected then
        n_pass = n_pass + 1;
        mprintf("  [PASS] %s\n", msg);
    else
        n_fail = n_fail + 1;
        mprintf("  [FAIL] %s (Expected: %s, Got: %s)\n", msg, string(expected), string(actual));
    end
endfunction

mprintf("======================================================================\n");
mprintf("  StockVision Phase 3: AI Explanation Assistant Test Suite\n");
mprintf("======================================================================\n\n");

// Load modules
exec(_DIR + "model_engine.sce", -1);
exec(_DIR + "market_data_adapter.sce", -1);
exec(_DIR + "explanation_engine.sce", -1);


// ============================================================================
// Group 1: Configuration Management & Credential Security
// ============================================================================
mprintf("\n--- Group 1: Configuration Management & Credential Security ---\n");

cfg_def = ee_default_config();
assert_equal(cfg_def.provider, "gemini", "Default provider is gemini");
assert_equal(cfg_def.model, "gemini-3.5-flash-lite", "Default model is gemini-3.5-flash-lite");
assert_equal(cfg_def.timeout_seconds, 15, "Default timeout is 15 seconds");

// Env var resolution test
setenv("STOCKVISION_AI_KEY", "test_secret_key_env_9988");
cfg_loaded = ee_load_config();
assert_equal(cfg_loaded.api_key, "test_secret_key_env_9988", "Environment variable STOCKVISION_AI_KEY overrides config");
setenv("STOCKVISION_AI_KEY", "");

// Credential masking tests
raw_err1 = "Failed to connect to https://generativelanguage.googleapis.com/v1beta/models?key=AIzaSyD_SECRET_123456789";
clean_err1 = ee_sanitize_error(raw_err1, "AIzaSyD_SECRET_123456789");
assert_true(strindex(clean_err1, "SECRET_123456789") == [], "API key query param masked from error string");
assert_true(strindex(clean_err1, "***MASKED***") <> [] | strindex(clean_err1, "***MASKED_API_KEY***") <> [], "Masked replacement token present");

raw_err2 = "Authorization error with token AIzaSyD_SECRET_123456789 in HTTP response";
clean_err2 = ee_sanitize_error(raw_err2, "AIzaSyD_SECRET_123456789");
assert_true(strindex(clean_err2, "SECRET_123456789") == [], "Explicit secret string masked from plain text error");


// ============================================================================
// Group 2: Snapshot Construction & Schema Invariants
// ============================================================================
mprintf("\n--- Group 2: Snapshot Construction & Schema Invariants ---\n");

d_empty = struct();
snap_empty = ee_build_snapshot(d_empty, [], [], [], [], [], struct());
assert_equal(snap_empty.has_data, %f, "Empty dataset flagged as has_data=F");
assert_equal(snap_empty.has_analysis, %f, "Empty analysis flagged as has_analysis=F");
assert_equal(snap_empty.symbol, "NONE", "Empty snapshot symbol is NONE");

d_tech = load_dataset(_DIR + "sample_data/tech_growth_stock.csv");
r_lr = run_model(d_tech, "LR", round(d_tech.n * 0.8), 10, 0.3, 0.1);
nv_lr = run_model(d_tech, "NAIVE", round(d_tech.n * 0.8), 10, 0.3, 0.1);
params = struct("buy", 0.5, "sell", -0.5, "capital", 100000, "cost", 0.1, "slip", 0.05);

snap_tech = ee_build_snapshot(d_tech, r_lr, nv_lr, [], [], [], params);
assert_equal(snap_tech.has_data, %t, "Tech dataset loaded into snapshot");
assert_equal(snap_tech.has_analysis, %t, "LR analysis loaded into snapshot");
assert_equal(snap_tech.total_bars, 300, "Total bars strictly matches dataset length (300)");
assert_equal(snap_tech.forecast_horizon, "1 trading day (next close)", "Forecast horizon is strictly 1 trading day");
assert_equal(snap_tech.last_close, d_tech.close($), "Last observed close matches dataset close($)");
assert_true(snap_tech.active_next_price > 0, "Point forecast is positive");
assert_equal(snap_tech.active_signal, "NO SIGNAL", "A +0.67% forecast gives no signal when the model loses to the naive guess");
r_good = r_lr; r_good.metrics.theil_u2 = 0.9;
snap_unchecked = ee_build_snapshot(d_tech, r_good, nv_lr, [], [], [], params);
assert_equal(snap_unchecked.active_signal, "NO SIGNAL", "A good test result alone gives no signal until walk-forward has checked it");
r_good.wf_vs_naive = 0.95;
snap_good = ee_build_snapshot(d_tech, r_good, nv_lr, [], [], [], params);
assert_equal(snap_good.active_signal, "BUY", "The same forecast is a BUY when the model beats the naive guess in the test and in walk-forward");
assert_equal(snap_tech.train_rows, 240, "Training rows matches 80% split (240)");
assert_equal(snap_tech.test_rows, 60, "Test rows matches 20% test window (60)");


// ============================================================================
// Group 3: Multi-Model Disagreement & Consensus Metrics
// ============================================================================
mprintf("\n--- Group 3: Multi-Model Disagreement & Consensus Metrics ---\n");

cmp_all = compare_models(d_tech, 0.8, 10, 0.3, 0.1, 5, %t);
snap_cmp = ee_build_snapshot(d_tech, r_lr, nv_lr, cmp_all, [], [], params);

assert_equal(snap_cmp.has_comparison, %t, "Comparison present in snapshot");
assert_equal(snap_cmp.n_models, 5, "5 models compared (Naive, LR, AR, ES, Ridge)");
assert_true(snap_cmp.spread_abs > 0, "Absolute spread across model forecasts is strictly positive");
assert_true(snap_cmp.spread_pct > 0, "Percentage spread across model forecasts is strictly positive");
assert_true(snap_cmp.max_forecast >= snap_cmp.min_forecast, "Max forecast >= Min forecast");
assert_equal(snap_cmp.min_forecast, min(snap_cmp.cmp_forecasts), "Min forecast matches vector minimum");
assert_equal(snap_cmp.max_forecast, max(snap_cmp.cmp_forecasts), "Max forecast matches vector maximum");
assert_true(snap_cmp.n_models_up + snap_cmp.n_models_down + snap_cmp.n_models_flat == 4, "Directional consensus sums to candidate forecasting model count (4, excluding Naive)");
assert_true(length(snap_cmp.directional_consensus) > 5, "Consensus outlook string populated");


// ============================================================================
// Group 4: Theil U1 & U2 Interpretation
// ============================================================================
mprintf("\n--- Group 4: Theil U1 & U2 Interpretation ---\n");

// Test U2 < 1.0 (Outperformance)
snap_u2_good = snap_tech;
snap_u2_good.theil_u2_vs_naive = 0.75;
lines_good = ee_generate_offline_explanation(snap_u2_good);
text_good = strcat(lines_good, " ");
assert_true(strindex(text_good, "predictive skill") == [] & strindex(text_good, "25.0% lower RMSE") <> [] & strindex(text_good, "by chance") <> [], "U2 < 1.0 is reported without calling it skill");
snap_u2_good.wf_vs_naive = 1.1;
assert_true(strindex(strcat(ee_generate_offline_explanation(snap_u2_good), " "), "did not confirm it") <> [], "U2 < 1.0 that fails walk-forward is called chance");
snap_u2_good.wf_vs_naive = 0.9;
assert_true(strindex(strcat(ee_generate_offline_explanation(snap_u2_good), " "), "may still be chance") <> [], "U2 < 1.0 that passes walk-forward still says it may be chance");

// Test U2 > 1.0 (Underperformance / Random walk)
snap_u2_bad = snap_tech;
snap_u2_bad.theil_u2_vs_naive = 1.15;
lines_bad = ee_generate_offline_explanation(snap_u2_bad);
text_bad = strcat(lines_bad, " ");
assert_true(strindex(text_bad, "underperformance") <> [] | strindex(text_bad, "higher out-of-sample error") <> [], "U2 > 1.0 correctly explained as underperformance vs random walk");

// Test U2 ~ 1.0 (Parity)
snap_u2_par = snap_tech;
snap_u2_par.theil_u2_vs_naive = 1.00;
lines_par = ee_generate_offline_explanation(snap_u2_par);
text_par = strcat(lines_par, " ");
assert_true(strindex(text_par, "parity with random walk") <> [], "U2 ~ 1.0 correctly explained as random walk parity");

// Test Naive #1 rank detection
snap_naive_first = snap_cmp;
snap_naive_first.naive_beats_all = %t;
lines_nf = ee_generate_offline_explanation(snap_naive_first);
text_nf = strcat(lines_nf, " ");
assert_true(strindex(text_nf, "CRITICAL BENCHMARK FINDING: Naive persistence") <> [], "Naive #1 rank prominently flagged to user");

// Test NO SIGNAL suppression explanation (no misleading threshold/HOLD-SELL advice)
snap_sup = snap_tech;
snap_sup.active_signal = "NO SIGNAL";
snap_sup.active_pct_change = -1.5;
text_sup = strcat(ee_generate_offline_explanation(snap_sup), " ");
assert_true(strindex(text_sup, "suppressed: model did not beat the naive guess") <> [], "Offline briefing explains why NO SIGNAL is suppressed");
assert_true(isempty(strindex(text_sup, "defensive positioning or HOLD/SELL")), "Offline briefing drops prescriptive HOLD/SELL advice when signal is suppressed");
assert_true(isempty(strindex(text_sup, "adopt a conservative HOLD strategy")), "Offline briefing uses neutral NO SIGNAL action guidance for U2 >= 1.0");


// ============================================================================
// Group 5: Prediction Intervals & Uncertainty Calibration
// ============================================================================
mprintf("\n--- Group 5: Prediction Intervals & Uncertainty Calibration ---\n");

assert_equal(snap_tech.has_valid_ci, %t, "LR prediction interval flagged as valid");
assert_true(snap_tech.active_ci_lo < snap_tech.active_next_price, "Interval lower bound strictly below point prediction");
assert_true(snap_tech.active_ci_hi > snap_tech.active_next_price, "Interval upper bound strictly above point prediction");
assert_true(snap_tech.active_ci_width > 0, "Interval width strictly positive");

// Test degenerate interval guard
snap_degen = snap_tech;
snap_degen.active_ci_lo = 180.0;
snap_degen.active_ci_hi = 170.0; // Inverted
snap_degen.has_valid_ci = %f;
lines_degen = ee_generate_offline_explanation(snap_degen);
text_degen = strcat(lines_degen, " ");
assert_true(strindex(text_degen, "UNAVAILABLE or DEGENERATE") <> [], "Degenerate prediction interval flagged without crash");


// ============================================================================
// Group 6: Deterministic Offline Reproducibility (Mode A)
// ============================================================================
mprintf("\n--- Group 6: Deterministic Offline Reproducibility (Mode A) ---\n");

lines_run1 = ee_generate_offline_explanation(snap_cmp);
lines_run2 = ee_generate_offline_explanation(snap_cmp);

assert_equal(size(lines_run1, 1), size(lines_run2, 1), "Repeated offline runs produce identical line counts");
is_identical = %t;
for i = 1:size(lines_run1, 1)
    if lines_run1(i) <> lines_run2(i) then is_identical = %f; break; end
end
assert_true(is_identical, "Offline explanation is 100% bit-for-bit deterministic and reproducible");

full_text = strcat(lines_run1, ascii(10));
assert_true(strindex(full_text, "--- 1. EXECUTIVE FORECAST SUMMARY ---") <> [], "Section 1 present");
assert_true(strindex(full_text, "--- 2. MULTI-MODEL FORECAST COMPARISON & DISAGREEMENT ---") <> [], "Section 2 present");
assert_true(strindex(full_text, "--- 3. EMPIRICAL VALIDATION & BENCHMARK EVALUATION ---") <> [], "Section 3 present");
assert_true(strindex(full_text, "--- 4. UNCERTAINTY & RISK ASSESSMENT ---") <> [], "Section 4 present");
assert_true(strindex(full_text, "--- 5. DATA QUALITY & PROVENANCE ASSESSMENT ---") <> [], "Section 5 present");
assert_true(strindex(full_text, "--- 6. METHODOLOGICAL WARNINGS & LIMITATIONS ---") <> [], "Section 6 present");
assert_true(strindex(full_text, "--- 7. SUGGESTED ANALYTICAL ACTIONS ---") <> [], "Section 7 present");
assert_true(strindex(full_text, "NO GUARANTEED RETURNS") <> [], "Mandatory regulatory disclaimer present");


// ============================================================================
// Group 7: Small Sample & Data Quality Anomaly Guards
// ============================================================================
mprintf("\n--- Group 7: Small Sample & Data Quality Anomaly Guards ---\n");

// Small sample size (n < 30)
snap_small = snap_tech;
snap_small.total_bars = 24;
lines_small = ee_generate_offline_explanation(snap_small);
text_small = strcat(lines_small, " ");
assert_true(strindex(text_small, "CRITICAL SAMPLE SIZE DEFICIT") <> [], "n < 30 triggers critical sample size deficit warning");

// Data anomalies detection
snap_anom = snap_tech;
snap_anom.anomalies_detected = 3;
snap_anom.price_jumps = 1;
snap_anom.zero_volume_bars = 1;
snap_anom.date_gaps = 1;
lines_anom = ee_generate_offline_explanation(snap_anom);
text_anom = strcat(lines_anom, " ");
assert_true(strindex(text_anom, "3 data irregularities flagged") <> [], "Anomaly counts accurately detailed in briefing");


// ============================================================================
// Group 8: Market Data Provenance & Cache Freshness
// ============================================================================
mprintf("\n--- Group 8: Market Data Provenance & Cache Freshness ---\n");

mock_aapl_path = _DIR + "sample_data/mock_market_data/mock_twelvedata_aapl.json";
d_aapl = mda_load_mock(mock_aapl_path, "AAPL", "NASDAQ");
r_aapl = run_model(d_aapl, "RIDGE", round(d_aapl.n * 0.8), 10, 0.3, 0.1);
nv_aapl = run_model(d_aapl, "NAIVE", round(d_aapl.n * 0.8), 10, 0.3, 0.1);
snap_aapl = ee_build_snapshot(d_aapl, r_aapl, nv_aapl, [], [], [], params);

assert_equal(snap_aapl.symbol, "AAPL", "Market symbol AAPL preserved in snapshot");
assert_equal(snap_aapl.exchange, "NASDAQ", "Exchange NASDAQ preserved in snapshot");
assert_equal(snap_aapl.currency, "USD", "Currency USD preserved in snapshot");
assert_equal(snap_aapl.provider, "StockVision Mock (synthetic)", "Mock fixture is not attributed to Twelve Data in snapshot");
lines_aapl = ee_generate_offline_explanation(snap_aapl);
text_aapl = strcat(lines_aapl, " ");
assert_true(strindex(text_aapl, "StockVision Mock") <> [] & strindex(text_aapl, "Twelve Data") == [], "Briefing on mock data names the mock, never Twelve Data");

// The mock has 12 test days, too few to calibrate: briefing and AI prompt must not claim a 95% prediction interval
r_es_b = run_model(d_aapl, "ES", round(d_aapl.n * 0.8), 10, 0.3, 0.1);
snap_es_b = ee_build_snapshot(d_aapl, r_es_b, nv_aapl, [], [], [], params);
text_es_b = strcat(ee_generate_offline_explanation(snap_es_b), " ");
assert_true(strindex(text_es_b, "NOT a true prediction interval") <> [] & strindex(text_es_b, "95 out of") == [] & ..
            strindex(text_es_b, "95% Forecast Band") == [] & strindex(text_es_b, "95% target") == [], ..
            "short-history briefing describes a rough range, not a 95% prediction interval");
assert_true(strindex(ee_build_grounding_prompt(snap_es_b), "NOT a 95% prediction interval") <> [], "short-history grounding prompt labels the range as rough");
assert_true(strindex(text_aapl, "95 out of") == [], "briefing does not promise that 95 of 100 closes fall inside the band");
text_tech = strcat(ee_generate_offline_explanation(snap_tech), " ");
assert_true(strindex(text_tech, "95% Forecast Band") <> [] & strindex(text_tech, "95% target; measured: held ") <> [], "calibrated briefing states the 95% target and the measured count");
assert_true(strindex(ee_build_grounding_prompt(snap_tech), "95% Range (measured: held ") <> [], "calibrated grounding prompt carries the measured count");


// ============================================================================
// Group 9: Evidence-Grounded AI Prompt Construction
// ============================================================================
mprintf("\n--- Group 9: Evidence-Grounded AI Prompt Construction ---\n");

prompt_str = ee_build_grounding_prompt(snap_aapl);
assert_true(strindex(prompt_str, "CRITICAL CONSTRAINTS & GROUNDING RULES") <> [], "Grounding rules embedded in prompt");
assert_true(strindex(prompt_str, "Asset Symbol: AAPL") <> [], "Asset symbol strictly serialized");
assert_true(strindex(prompt_str, "NEVER promise or guarantee financial returns") <> [], "No-guarantee invariant enforced in system prompt");
assert_true(strindex(prompt_str, "Do NOT invent stock prices") <> [], "Anti-hallucination constraint enforced");
assert_true(strindex(prompt_str, _DIR) == [], "Local absolute file paths excluded from external AI prompt");


// ============================================================================
// Group 10: Mode B Mocked AI Response & Parsing
// ============================================================================
mprintf("\n--- Group 10: Mode B Mocked AI Response & Parsing ---\n");

cfg_mock = ee_default_config();
cfg_mock.mock_response_file = _DIR + "fixtures/mock_gemini_response.json";

[ai_lines, ai_status, ai_mode] = ee_generate_ai_explanation(snap_aapl, cfg_mock);
assert_equal(ai_mode, "AI_GEMINI_MOCK", "Mock AI mode identified");
assert_equal(ai_status, "SUCCESS_AI_MOCK", "Mock AI status reported");
ai_text = strcat(ai_lines, " ");
assert_true(strindex(ai_text, "Google Gemini API") <> [], "Gemini header present in output");
assert_true(strindex(ai_text, "EXECUTIVE SUMMARY") <> [], "Structured candidate text parsed");
assert_true(strindex(ai_text, "Does not constitute financial or investment advice") <> [] | strindex(ai_text, "Notice:") <> [], "Disclaimer attached to AI response");


// ============================================================================
// Group 11: Network Failure & Graceful Fallback to Mode A
// ============================================================================
mprintf("\n--- Group 11: Network Failure & Graceful Fallback to Mode A ---\n");

// Missing API key fallback
cfg_nokey = ee_default_config();
cfg_nokey.api_key = "";
[lines_fb1, status_fb1, mode_fb1] = ee_generate_ai_explanation(snap_aapl, cfg_nokey);
assert_equal(mode_fb1, "OFFLINE_DETERMINISTIC", "Missing API key seamlessly uses Mode A");
assert_true(strindex(status_fb1, "No AI API key configured") <> [], "Status informs user of keyless state");

// Network error fallback
cfg_badnet = ee_default_config();
cfg_badnet.api_key = "AIzaSyD_TEST_SECRET_987654";
cfg_badnet.base_url = "https://invalid-host-name-stockvision-9999.com";
cfg_badnet.timeout_seconds = 2;

[lines_fb2, status_fb2, mode_fb2] = ee_generate_ai_explanation(snap_aapl, cfg_badnet);
assert_equal(mode_fb2, "FALLBACK_TO_OFFLINE", "Network failure triggers graceful fallback");
assert_true(strindex(status_fb2, "FALLBACK_OFFLINE") <> [], "Status reports fallback");
fb_text = strcat(lines_fb2, " ");
assert_true(strindex(fb_text, "[AI MODE DIAGNOSTIC NOTICE]") <> [], "Diagnostic notice banner prepended");
assert_true(strindex(fb_text, "TEST_SECRET_987654") == [], "API key redacted from error diagnostic");
assert_true(strindex(fb_text, "--- 1. EXECUTIVE FORECAST SUMMARY ---") <> [], "Complete deterministic briefing follows banner");


// ============================================================================
// Group 12: GUI Integration & Workflow State
// ============================================================================
mprintf("\n--- Group 12: GUI Integration & Workflow State ---\n");

// Preserve pass/fail counters in environment variables across gui_app.sce clear
setenv("P3_PASS", string(n_pass));
setenv("P3_FAIL", string(n_fail));

global gui_quiet gui app_state;
gui_quiet = %t;
exec(_DIR + "gui_app.sce", -1);

global n_pass n_fail;
n_pass = evstr(getenv("P3_PASS", "0"));
n_fail = evstr(getenv("P3_FAIL", "0"));

function assert_true(cond, msg)
    global n_pass n_fail;
    if cond then
        n_pass = n_pass + 1;
        mprintf("  [PASS] %s\n", msg);
    else
        n_fail = n_fail + 1;
        mprintf("  [FAIL] %s\n", msg);
    end
endfunction

function assert_equal(actual, expected, msg)
    global n_pass n_fail;
    if actual == expected then
        n_pass = n_pass + 1;
        mprintf("  [PASS] %s\n", msg);
    else
        n_fail = n_fail + 1;
        mprintf("  [FAIL] %s (Expected: %s, Got: %s)\n", msg, string(expected), string(actual));
    end
endfunction

assert_true(isfield(gui, "tab_ai"), "Explanation tab widget exists in GUI");
assert_true(isfield(gui, "btn_explain"), "Explain Forecast button exists in GUI");
assert_true(isfield(gui, "ai_mode_popup"), "Explanation mode popup exists in GUI");

// Initial state
assert_equal(get(gui.btn_explain, "enable"), "off", "Explain button disabled before analysis");

// Run analysis
on_run_analysis();
assert_equal(get(gui.btn_explain, "enable"), "on", "Explain button enabled after analysis");

// Click Explain Forecast
on_explain();
assert_equal(app_state.info_tab, "ai", "on_explain activates Explanation tab");
assert_equal(get(gui.tab_ai, "fontweight"), "bold", "Explanation tab is bolded");
assert_equal(get(gui.tab_dq, "fontweight"), "normal", "Data Quality tab is normalized");
assert_true(size(app_state.info_ai, 1) > 20, "Explanation panel contains complete briefing");

// Change dataset -> verify explanation is cleared (stale data protection)
set(gui.dataset_popup, "value", 2);
on_dataset_changed();
assert_true(size(app_state.ai_explanation, "*") == 0, "Dataset change clears previous stock explanation");

// Single window invariant
assert_equal(size(winsid(), "*"), 1, "Exactly ONE graphics figure remains open after explanation");

// ============================================================================
// Group 13: Audit Sprint Snapshot & Config Regression Checks
// ============================================================================
mprintf("\n--- Group 13: Audit Sprint Snapshot & Config Regression Checks ---\n");
d_penny = app_state.data;
d_penny.close = d_penny.close * 0.005;
d_penny.open = d_penny.open * 0.005; d_penny.high = d_penny.high * 0.005; d_penny.low = d_penny.low * 0.005;
d_penny.close($-1) = 1.00; d_penny.close($) = 1.15;
cmp_pen = compare_models(d_penny, 0.8, 10, 0.3, 0.1, 3, %t);
r_pen = cmp_pen.results(2);
snap_pen = ee_build_snapshot(d_penny, r_pen, cmp_pen.results(1), cmp_pen, cmp_pen.wf, [], struct("buy", 0.5, "sell", -0.5));
assert_true(abs(snap_pen.last_return_1d - 15.0) < 1e-6, "Penny stock (< $2.00) computes exact 1-day return");
assert_true(~isnan(snap_pen.theil_u2_vs_naive) & abs(snap_pen.theil_u2_vs_naive - r_pen.metrics.theil_u2) < 1e-12, "Snapshot populates active model Theil U2 from model_engine metrics");
assert_true(norm(snap_pen.wf_std_rmse - cmp_pen.wf.rmse_std) < 1e-12 & sum(snap_pen.wf_std_rmse) > 0, "Snapshot populates non-zero walk-forward rmse_std");

// 1-row dataset guard in snapshot builder
d_one = struct("dates", ["2025-01-02"], "open", [100], "high", [101], "low", [99], "close", [100], "volume", [1000], "n", 1);
snap_one = ee_build_snapshot(d_one, [], [], [], [], [], struct());
assert_equal(snap_one.last_return_1d, 0.0, "Single-row dataset safely sets last_return_1d=0 without index crash");


// ============================================================================
// Group 14: F-2 Gemini Credential Transport & Security Adversarial Checks
// ============================================================================
mprintf("\n--- Group 14: F-2 Gemini Credential Transport & Security ---\n");

// 14a. Error sanitization covers headers, URL params, Bearer tokens, and raw keys
dummy_adv_key = "AIzaSy_ADVERSARIAL_DUMMY_987654";
raw_hdr_err = "POST https://generativelanguage.googleapis.com/v1beta/models/gemini-1.5-flash:generateContent " + ..
              "headers x-goog-api-key: " + dummy_adv_key + " / Authorization: Bearer " + dummy_adv_key + " failed";
clean_hdr_err = ee_sanitize_error(raw_hdr_err, dummy_adv_key);
assert_true(strindex(clean_hdr_err, dummy_adv_key) == [] & strindex(clean_hdr_err, "987654") == [], ..
            "ee_sanitize_error masks x-goog-api-key header, Bearer token, and literal key");

// Clean any legacy TMPDIR files before testing
f_req_old = TMPDIR + filesep() + "sv_ai_req.json";
f_rsp_old = TMPDIR + filesep() + "sv_ai_resp.txt";
if isfile(f_req_old) then mdelete(f_req_old); end
if isfile(f_rsp_old) then mdelete(f_rsp_old); end

global APP_DIR spy_host_calls spy_post_calls spy_url spy_hdrs spy_body spy_mode;
spy_host_calls = 0; spy_post_calls = 0; spy_url = ""; spy_hdrs = []; spy_body = ""; spy_mode = "200_st";
funcprot(0);
function st_h = host(cmd_s)
    global spy_host_calls
    spy_host_calls = spy_host_calls + 1;
    st_h = 99;
endfunction
function [rv, hc] = ee_http_post_json(u, h, b, tmo)
    global spy_post_calls spy_url spy_hdrs spy_body spy_mode dummy_adv_key
    spy_post_calls = spy_post_calls + 1;
    spy_url = u; spy_hdrs = h; spy_body = b;
    if spy_mode == "200_st" then
        rv = struct("candidates", list(struct("content", struct("parts", list(struct("text", ..
             "F2 SECURE TRANSPORT SUMMARY" + ascii(10) + "Deterministic header-auth verification response over fifty characters long."))))));
        hc = 200;
    elseif spy_mode == "200_str" then
        rv = "{""candidates"":[{""content"":{""parts"":[{""text"":""STRING PAYLOAD RESPONSE" + "\n" + "Verified JSON string body over fifty characters long for decoding.""}]}}]}";
        hc = 200;
    elseif spy_mode == "429" then
        rv = struct("error", struct("message", "Rate limit"));
        hc = 429;
    elseif spy_mode == "404" then
        rv = struct("error", struct("message", "model not found"));
        hc = 404;
    elseif spy_mode == "403_echo" then
        rv = "Forbidden x-goog-api-key: " + dummy_adv_key;
        hc = 403;
    elseif spy_mode == "200_echo" then
        rv = struct("candidates", list(struct("content", struct("parts", list(struct("text", ..
             "ECHOED KEY TEST: " + dummy_adv_key + " and lower " + convstr(dummy_adv_key, "l") + " verified over fifty characters."))))));
        hc = 200;
    elseif spy_mode == "throw_secret" then
        error("CURL failed calling " + u + "?key=" + dummy_adv_key + " x-goog-api-key: " + dummy_adv_key);
    end
endfunction

cfg_adv = ee_default_config();
cfg_adv.api_key = dummy_adv_key;
r_pen2 = run_model(app_state.data, "LR", round(app_state.data.n * 0.8), 10, 0.3, 0.1);
nv_pen2 = run_model(app_state.data, "NAIVE", round(app_state.data.n * 0.8), 10, 0.3, 0.1);
snap_adv = ee_build_snapshot(app_state.data, r_pen2, nv_pen2, [], [], [], struct("buy", 0.5, "sell", -0.5));

// 14b. Successful Gemini call (struct decoded): zero host(), zero URL key, header auth present, zero temp files
spy_mode = "200_st"; spy_host_calls = 0; spy_post_calls = 0; spy_url = ""; spy_hdrs = [];
[l_ok, s_ok, m_ok] = ee_generate_ai_explanation(snap_adv, cfg_adv);
assert_true(m_ok == "AI_GEMINI_LIVE" & spy_post_calls == 1, "Mocked transport executed and returned AI_GEMINI_LIVE");
assert_equal(spy_host_calls, 0, "Zero child shell processes (host/curl.exe) invoked");
assert_true(spy_post_calls == 1 & strindex(spy_url, dummy_adv_key) == [] & strindex(spy_url, "key=") == [], ..
            "Endpoint URL contains zero API keys or ?key= query parameters");
assert_true(spy_post_calls == 1 & or(spy_hdrs == ("x-goog-api-key: " + dummy_adv_key)) & or(spy_hdrs == "Content-Type: application/json"), ..
            "API key transmitted exclusively via x-goog-api-key header");
assert_true(spy_post_calls == 1 & ~isfile(f_req_old) & ~isfile(f_rsp_old), ..
            "Zero temporary credential/payload files created in TMPDIR (success path)");

// 14c. JSON string response form also decodes cleanly via mocked transport
spy_mode = "200_str"; spy_post_calls = 0; spy_host_calls = 0;
[l_str, s_str, m_str] = ee_generate_ai_explanation(snap_adv, cfg_adv);
assert_true(m_str == "AI_GEMINI_LIVE" & spy_post_calls == 1 & spy_host_calls == 0, ..
            "String JSON response payload decodes cleanly to AI_GEMINI_LIVE via native transport");

// 14d. HTTP 429, HTTP 403 echoing secret, and thrown exception leaking secret -> safe fallback & zero key leaked
spy_mode = "429"; spy_post_calls = 0; spy_host_calls = 0;
[l_429, s_429, m_429] = ee_generate_ai_explanation(snap_adv, cfg_adv);
assert_true(spy_post_calls == 1 & spy_host_calls == 0 & m_429 == "FALLBACK_TO_OFFLINE" & ..
            strindex(s_429, "429") <> [] & strindex(s_429, dummy_adv_key) == [], ..
            "HTTP 429 triggers Mode A fallback without exposing secret");

spy_mode = "404";
[l_404, s_404, m_404] = ee_generate_ai_explanation(snap_adv, cfg_adv);
assert_true(m_404 == "FALLBACK_TO_OFFLINE" & strindex(s_404, "Model Not Found") <> [] & strindex(s_404, cfg_adv.model) <> [], ..
            "HTTP 404 names the unavailable model and falls back");

spy_mode = "403_echo"; spy_post_calls = 0; spy_host_calls = 0;
[l_403, s_403, m_403] = ee_generate_ai_explanation(snap_adv, cfg_adv);
assert_true(spy_post_calls == 1 & spy_host_calls == 0 & m_403 == "FALLBACK_TO_OFFLINE" & ..
            strindex(s_403 + strcat(l_403, " "), dummy_adv_key) == [], ..
            "HTTP 403 echoing secret falls back without leaking key in status or lines");

// P3-4: Successful HTTP 200 reply echoing raw or lower-cased key is sanitized before display
spy_mode = "200_echo"; spy_post_calls = 0; spy_host_calls = 0;
[l_200e, s_200e, m_200e] = ee_generate_ai_explanation(snap_adv, cfg_adv);
txt_200e = strcat(l_200e, " ");
assert_true(m_200e == "AI_GEMINI_LIVE" & strindex(txt_200e, dummy_adv_key) == [] & ..
            strindex(convstr(txt_200e, "l"), convstr(dummy_adv_key, "l")) == [], ..
            "P3-4. HTTP 200 Gemini reply echoing raw or lower-cased key is masked before display");

// P3-3: ee_sanitize_error masks lower-case, percent-encoded, JSON-escaped, and >=8-char partial keys
k_p33 = "Gem+Sec/Key=999";
msg_p33 = "err raw=" + k_p33 + " lc=" + convstr(k_p33, "l") + " j=" + strsubst(k_p33, "/", "\/") + ..
          " pct=" + strsubst(strsubst(strsubst(k_p33, "+", "%2B"), "/", "%2F"), "=", "%3D") + ..
          " pref=" + part(k_p33, 1:9);
san_p33 = ee_sanitize_error(msg_p33, k_p33);
assert_true(strindex(san_p33, k_p33) == [] & strindex(convstr(san_p33, "l"), convstr(k_p33, "l")) == [] & ..
            strindex(san_p33, "Gem+Sec\/Key=999") == [] & strindex(san_p33, "%2B") == [] & ..
            strindex(san_p33, part(k_p33, 1:9)) == [], ..
            "P3-3. ee_sanitize_error masks raw, lower-case, JSON-escaped, percent-encoded, and partial keys");

// F-8: ee_sanitize_reply masks the actual key without mangling ordinary prose or leading spaces
rep_f8 = ee_sanitize_reply("  note monkey=3 secret=" + k_p33, k_p33);
assert_true(part(rep_f8, 1:14) == "  note monkey=" & strindex(rep_f8, "monkey=3") <> [] & strindex(rep_f8, k_p33) == [], ..
            "F-8. ee_sanitize_reply preserves leading spaces and monkey=3 while masking the key");

// F-10: bundled synthetic dataset without symbol/exchange does not say UNKNOWN (AUTO | USD)
d_f10 = struct("n", 10, "dates", ["2025-01-01";"2025-01-10"], "close", (91:100)');
s_f10 = ee_build_snapshot(d_f10, [], [], [], [], [], struct("buy", 0.5, "sell", -0.5));
t_f10 = strcat(ee_generate_offline_explanation(s_f10), " ");
assert_true(s_f10.symbol <> "UNKNOWN" & s_f10.exchange <> "AUTO" & strindex(t_f10, "UNKNOWN (AUTO") == [], ..
            "F-10. Synthetic dataset briefing avoids UNKNOWN (AUTO | USD)");

// A key that also appears inside the mask text must not loop forever (a regression hangs here)
self_ok = %t;
for k_self = ["API_KEY", "MASKED_API_KEY"]
    san_self = ee_sanitize_error("bad " + k_self + " end", k_self);
    self_ok = self_ok & strindex(san_self, "***MASKED_API_KEY***") <> [] & part(san_self, 1:4) == "bad " & length(san_self) < 500;
end
assert_true(self_ok & ee_mask_ci("xKeyKEYkey", "key") == "x" + strcat(repmat("***MASKED_API_KEY***", 1, 3)), ..
            "Masking is single-pass: a key contained in the mask text terminates");

// P2-8: Consensus excludes Naive baseline so 4/4 agreeing statistical models report Strong Bullish Consensus
d_c4 = struct("n", 10, "dates", ["2025-01-01";"2025-01-10"], "close", (91:100)');
m0_c4 = struct("rmse", 1, "mae", 1, "mape", 1, "r2", 0, "dir_acc", 50);
cmp_c4 = struct("n_models", 5, "labels", ["Naive"; "LR"; "AR"; "ES"; "Ridge"], "keys", ["NAIVE"; "LR"; "AR"; "ES"; "RIDGE"], ..
    "results", list( ..
        struct("model_type", "NAIVE", "next_price", 100, "metrics", m0_c4), ..
        struct("model_type", "LR",    "next_price", 105, "metrics", m0_c4), ..
        struct("model_type", "AR",    "next_price", 105, "metrics", m0_c4), ..
        struct("model_type", "ES",    "next_price", 105, "metrics", m0_c4), ..
        struct("model_type", "RIDGE", "next_price", 105, "metrics", m0_c4)));
snap_c4 = ee_build_snapshot(d_c4, struct("model_type","LR","name","LR","next_price",105,"ci_lo",104,"ci_hi",106,"interval_low",104,"interval_high",106,"metrics",m0_c4,"test_idx",(9:10)'), ..
    struct("next_price",100,"metrics",m0_c4), cmp_c4, [], [], struct("buy", 0.5, "sell", -0.5));
assert_true(snap_c4.directional_consensus == "Strong Bullish Consensus (4/4 UP)" & snap_c4.spread_abs == 0, ..
            "P2-8. Consensus & spread exclude Naive so 4/4 agreeing models report Strong Bullish Consensus");

spy_mode = "throw_secret"; spy_post_calls = 0; spy_host_calls = 0;
[l_thr, s_thr, m_thr] = ee_generate_ai_explanation(snap_adv, cfg_adv);
assert_true(spy_post_calls == 1 & spy_host_calls == 0 & m_thr == "FALLBACK_TO_OFFLINE" & ..
            strindex(s_thr + strcat(l_thr, " "), dummy_adv_key) == [] & strindex(s_thr, "987654") == [] & ..
            ~isfile(f_req_old) & ~isfile(f_rsp_old), ..
            "Transport exception containing key redacts all secrets and leaves zero TMPDIR files");

// 14e. Control characters (CRLF header injection) & invalid base_url blocked BEFORE calling transport or host()
spy_post_calls = 0; spy_host_calls = 0;
cfg_crlf = cfg_adv; cfg_crlf.api_key = "BAD" + ascii(13) + ascii(10) + "X-Evil: 1";
[l_inj, s_inj, m_inj] = ee_generate_ai_explanation(snap_adv, cfg_crlf);
cfg_badurl = cfg_adv; cfg_badurl.base_url = "file:///etc/passwd";
[l_url, s_url, m_url] = ee_generate_ai_explanation(snap_adv, cfg_badurl);
assert_true(spy_post_calls == 0 & spy_host_calls == 0 & m_inj == "FALLBACK_TO_OFFLINE" & ..
            m_url == "FALLBACK_TO_OFFLINE" & strindex(s_inj, "control characters") <> [] & ..
            strindex(s_url, "base URL") <> [], ..
            "CRLF header injection and non-HTTP scheme rejected cleanly before transport or shell");

// Restore real ee_http_post_json, then stub native http_post directly to verify security flags
clear ee_http_post_json;
exec(APP_DIR + "explanation_engine.sce", -1);
global hp_calls hp_argc hp_url hp_hdrs hp_timeout hp_follow hp_verbose;
hp_calls = 0; hp_argc = 0; hp_url = ""; hp_hdrs = []; hp_timeout = -1; hp_follow = %t; hp_verbose = %t;
funcprot(0);
function st_h = host(cmd_s)
    global spy_host_calls; spy_host_calls = spy_host_calls + 1; st_h = 99;
endfunction
function [rv_hp, hc_hp] = http_post(url_hp, data_hp, headers, timeout, follow, verbose)
    global hp_calls hp_argc hp_url hp_hdrs hp_timeout hp_follow hp_verbose
    hp_calls = hp_calls + 1;
    hp_argc = argn(2);
    hp_url = url_hp; hp_hdrs = headers; hp_timeout = timeout; hp_follow = follow; hp_verbose = verbose;
    rv_hp = "{""candidates"":[{""content"":{""parts"":[{""text"":""DIRECT HTTP_POST FLAG CHECK passed with over fifty characters deterministic output.""}]}}]}";
    hc_hp = 200;
endfunction

// 14f. Direct ee_http_post_json -> http_post security flags (follow=%f, verbose=%f, no cert override, header-only auth)
spy_host_calls = 0;
[l_hp, s_hp, m_hp] = ee_generate_ai_explanation(snap_adv, cfg_adv);
assert_true(hp_calls == 1 & spy_host_calls == 0 & m_hp == "AI_GEMINI_LIVE", ..
            "Unmocked ee_http_post_json delegates to native http_post with 0 host calls");
assert_true(hp_calls == 1 & hp_argc == 6 & hp_follow == %f & hp_verbose == %f & hp_timeout == 15, ..
            "Native http_post enforces follow=%f, verbose=%f, timeout=15, and default peer-verifying cert");
assert_true(hp_calls == 1 & strindex(hp_url, dummy_adv_key) == [] & strindex(hp_url, "key=") == [] & ..
            or(hp_hdrs == ("x-goog-api-key: " + dummy_adv_key)), ..
            "Native http_post receives URL without ?key= and key strictly in x-goog-api-key header");

// 14g. Gemini endpoint allowlist (HTTPS generativelanguage.googleapis.com only; loopback test-only opt-in)
hp_calls = 0; spy_host_calls = 0;
cyrillic_g = "https://" + ascii([208, 176]) + "generativelanguage.googleapis.com/v1beta/models";
bad_ee_urls = [
    "http://generativelanguage.googleapis.com/v1beta/models";
    "https://generativelanguage.googleapis.com:8443/v1beta/models";
    "https://generativelanguage.googleapis.com/v1beta/evil";
    "https://generativelanguage.googleapis.com.evil.invalid/v1beta/models";
    "https://evil-generativelanguage.googleapis.com/v1beta/models";
    "https://evil.invalid/v1beta/models";
    "https://generativelanguage.googleapis.com./v1beta/models";
    "https://generativelanguage.googleapis.com@evil.invalid/v1beta/models";
    "https://generativelanguage.googleapis.com/v1beta/models?foo=bar";
    "https://generativelanguage.googleapis.com/v1beta/models#frag";
    "https://generativelanguage.googleapis.com/v1beta/../v1/models";
    "https://generativelanguage.googleapis.com/v1beta/models\evil";
    cyrillic_g;
    "http://127.0.0.1:18080/v1beta/models";
    "http://localhost:18080/v1beta/models"
];
for ei = 1:size(bad_ee_urls, 1)
    [eu_bad, eok_bad, eerr_bad] = ee_validate_base_url(bad_ee_urls(ei));
    cfg_ebad = cfg_adv;
    cfg_ebad.base_url = bad_ee_urls(ei);
    [le_b, se_b, me_b] = ee_generate_ai_explanation(snap_adv, cfg_ebad);
    assert_true(~eok_bad & me_b == "FALLBACK_TO_OFFLINE" & hp_calls == 0 & spy_host_calls == 0, ..
                msprintf("14g[%02d]. Rejects hostile/disallowed Gemini base URL pre-transport (%s)", ei, bad_ee_urls(ei)));
end

// Positive Gemini production URLs (default and :443, /v1beta/models and /v1/models)
[eu_ok1, ok1_e] = ee_validate_base_url("https://generativelanguage.googleapis.com/v1beta/models");
[eu_ok2, ok2_e] = ee_validate_base_url("https://generativelanguage.googleapis.com:443/v1beta/models/");
[eu_ok3, ok3_e] = ee_validate_base_url("https://generativelanguage.googleapis.com/v1/models");
assert_true(ok1_e & eu_ok1 == "https://generativelanguage.googleapis.com/v1beta/models" & ..
            ok2_e & eu_ok2 == "https://generativelanguage.googleapis.com/v1beta/models" & ..
            ok3_e & eu_ok3 == "https://generativelanguage.googleapis.com/v1/models", ..
            "14g_ok. Accepts exact HTTPS generativelanguage.googleapis.com (/v1beta/models, :443, /v1/models)");

// Loopback allowed ONLY with explicit allow_loopback_base_url=%t; malformed ports rejected; JSON config cannot enable it
[eu_lb1, ok_lb1, er_lb1, is_lb1] = ee_validate_base_url("http://127.0.0.1:18080/v1beta/models", %t);
[eu_lb_bad1, ok_lb_bad1] = ee_validate_base_url("http://127.0.0.1:80.evil.invalid/v1beta/models", %t);
[eu_lb_bad2, ok_lb_bad2] = ee_validate_base_url("http://localhost:99999/v1beta/models", %t);
[eu_lb_bad3, ok_lb_bad3] = ee_validate_base_url("http://127.0.0.1:0/v1beta/models", %t);
tmp_ai_lb = TMPDIR + filesep() + "test_ee_lb_cfg.json";
mputl("{""provider"":""gemini"",""api_key"":""AI_TEST_LB_KEY_123"",""base_url"":""http://127.0.0.1:18080/v1beta/models"",""allow_loopback_base_url"":true}", tmp_ai_lb);
cfg_ai_lb = ee_load_config(tmp_ai_lb);
mdelete(tmp_ai_lb);
[l_ailb, s_ailb, m_ailb] = ee_generate_ai_explanation(snap_adv, cfg_ai_lb);
assert_true(ok_lb1 & is_lb1 & ~ok_lb_bad1 & ~ok_lb_bad2 & ~ok_lb_bad3 & ..
            ~cfg_ai_lb.allow_loopback_base_url & m_ailb == "FALLBACK_TO_OFFLINE" & hp_calls == 0, ..
            "14h. Gemini loopback requires explicit test flag, rejects malformed ports, and ignores JSON allow_loopback_base_url:true");

// Invalid model path traversal/slash rejected before transport (both with and without '..')
cfg_badm = cfg_adv; cfg_badm.model = "gemini-1.5-flash/../../evil";
[l_bm, s_bm, m_bm] = ee_generate_ai_explanation(snap_adv, cfg_badm);
cfg_slash = cfg_adv; cfg_slash.model = "models/gemini-3.5-flash-lite";
[l_bs, s_bs, m_bs] = ee_generate_ai_explanation(snap_adv, cfg_slash);
assert_true(m_bm == "FALLBACK_TO_OFFLINE" & m_bs == "FALLBACK_TO_OFFLINE" & hp_calls == 0, ..
            "14i. Rejects slash/traversal characters in Gemini model name (including slash without ..) before transport");

// Restore original explanation_engine.sce and builtin host/http_post
clear http_post host;
exec(APP_DIR + "explanation_engine.sce", -1);


// ============================================================================
// Final Scorecard
// ============================================================================
mprintf("\n======================================================================\n");
mprintf("  Phase 3 Explanation Assistant Results\n");
mprintf("  Total assertions: %d\n", n_pass + n_fail);
mprintf("  Passed:           %d\n", n_pass);
mprintf("  Failed:           %d\n", n_fail);
mprintf("======================================================================\n");

if n_fail == 0 then
    mprintf("ALL PHASE 3 EXPLANATION ASSISTANT TESTS PASSED SUCCESSFULLY.\n");
    exit(0);
else
    mprintf("FAIL: Phase 3 verification failed with %d failure(s).\n", n_fail);
    exit(1);
end
