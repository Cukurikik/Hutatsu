# Security Report

- **Process Isolation:** Secondary APKs run in their own Linux process (`android:process=":ext"`). In-process `DexClassLoader` loaders do **not** provide OS sandbox isolation.
- **IPC Authentication:** `HutatsuExtensionService.isCallerAllowed()` checks `Binder.getCallingUid()` on every IPC request.
- **Signing Verification:** `HutatsuExtensionDiscovery` extracts SHA-256 signing certificates via `PackageManager` (`GET_SIGNATURES` + `GET_SIGNING_CERTIFICATES`).
- **Access Rules:** No DRM bypass, paywall circumvention, CAPTCHA evasion, or credential harvesting implemented. `animeindo.cloud` (`HTTP 403`) is marked `RESTRICTED`.
