# StockVision Scilab GUI — Current Project Status

**Repository:** `Subodh-17/stockvision-scilab-gui`
**Tagged Release (`origin/main`):** `v3.0.0` at `7201d842e44da029f59a825384ad36fe2729be95` (PR `#6`, merged `2026-12-24`)
**Active Follow-Up Stack:** PR `#7` (`fix/honest-core` @ `2464d1f`) → PR `#8` (`feat/calibrated-ranges` @ `f3dbc75`) → local `fix/phase-b-audit`
**Last Updated:** `2026-12-25` (Phase B Controlled Audit Fixes)
**Active Environment:** Windows 11 64-bit & Linux CI, Scilab `2026.1.0` (zero external toolboxes required)

---

## 1. Current Status Overview

- **Release `v3.0.0` (`7201d84`):** Merged PR `#6` onto `main` after PR `#5` (`a9ebc14`), resolving review findings (`F-2`, `F-4`..`F-11`), regenerating V3 PDFs at release time, and adding `CHANGELOG.md`.
- **PR `#7` (`fix/honest-core`, `2464d1f`):** Truthful signal colours, status labels, baseline comparison wording, and interval coverage reporting.
- **PR `#8` (`feat/calibrated-ranges`, `f3dbc75`):** Split-conformal 95% prediction ranges sized from out-of-sample test-window errors across all 5 models (uncalibrated rough range below 19 test days), updated sample outputs, screenshots, and docs.
- **Phase B Audit Fixes (`fix/phase-b-audit`, local):** Guarded bare `"Signal:"` formatting in `gui_app.sce` (STV-01), filtered non-finite entries in `calibrated_interval` in `model_engine.sce` (STV-02), and updated active docs branding (`README.md`, `02_Documentation/source/problem.md`, `CURRENT_STATUS.md`). Historical `PHASE*` docs are intentionally preserved.
- **PDF Regeneration:** **PENDING / BLOCKED LOCALLY.** `02_Documentation/source/build_pdfs.sh` requires `pandoc`, `wkhtmltopdf`, and `sh` (none installed locally; `pdflatex` is also absent), so the committed PDFs under `02_Documentation/` and `04_Problem_Statement/` still need regeneration in an environment with those tools after merging `README.md` and `problem.md` changes.
- **Recovery Branches Preserved:** `backup/local-main-ade0db5`, `backup/origin-main-86c5555`, `backup/local-main-205eeef`.

## 2. Verification & Evidence

See [`README.md`](../../README.md) Section 15 and [`CHANGELOG.md`](../../CHANGELOG.md) for current verification details and release history; historical audit snapshots live under `reports/audit/`.
