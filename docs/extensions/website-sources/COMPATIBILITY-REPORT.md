# Compatibility Report

- **Android SDK (`Extension`):** `compileSdk 34`, `minSdk 23`, `targetSdk 34`.
- **Package Visibility:** Uses `<queries>` intent filter for `com.hutatsu.extension.BIND_SERVICE` (Android 11+ compatible).
- **QuickJS Contract:** ES5 syntax (`var`, `function`, Promise chains) verified against Node `vm` sandbox in `js_harness/host.mjs`.
- **Filename Rule:** `contract.test.mjs` enforces that each provider's filename stem matches its `id` in `index.json`.
