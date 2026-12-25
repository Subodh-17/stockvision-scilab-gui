# StockVision: architecture review

Scilab program: model engine, data adapter, explanation text and window.

**Good:** the engine has no window code, so it can be tested without a screen.

**Weak:** three files have 1,600 to 2,800 lines, and some helper functions exist twice.

## Findings

### V8. Long files and duplicated helpers (Low, open)

- **Files:** model_engine.sce (2,843 lines), market_data_adapter.sce, gui_app.sce
- **Cause:** Grew over time.
- **Status:** Not changed: no fault comes from it.

## Evidence and limits

Work of 26 December 2026, on the branch `fix/engineering-excellence`, starting from commit `7fab087` and checked at `fa99d7a`. Nothing was deployed.
