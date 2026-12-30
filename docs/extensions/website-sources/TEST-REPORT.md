# Test Report

**Date:** 2026-12-29

## `hutatsu-extensions` (Latest Run)
- `node scripts/check-manifest.mjs`: **PASS** (`17 providers verified, 7 extractors verified`)
- `node --test js_harness/contract.test.mjs js_harness/fixtures.test.mjs`:
  - `tests`: **31**
  - `pass`: **30**
  - `fail`: **0**
  - `skipped`: **1** (`jikan` — upstream timeout in VM)
  - `duration_ms`: `163.7ms`

## `Extension` Local Gradle Build
- Blocked in remote VM due to Maven Central `HTTP 429 Too Many Requests` (and plugins absent from offline cache).
- Confirmed green in GitHub Actions after pushing `feat/secondary-apk-extension-poc` (`c748566`).
