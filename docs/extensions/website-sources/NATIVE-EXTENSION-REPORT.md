# Native Extension Report

- **Secondary APK Architecture (`Cukurikik/Extension`, branch `feat/secondary-apk-extension-poc`, commit `c748566`):**
  - `:extension-api` — AIDL IPC contract (`IHutatsuExtensionService`, `IHutatsuExtensionCallback`), separate source contracts (`AnimeSource`, `MangaSource`, `NovelSource`, `MusicSource`, `MovieSource`, `DramaSource`), base `HutatsuExtensionService`.
  - `:extensions:manga:xcomic` — Standalone headless PoC APK (`com.hutatsu.extension.manga.xcomic`) running in isolated `:ext` process.
- **Host Integration (`Cukurikik/Hutatsu`, branch `feat/secondary-apk-extension-poc`, commit `b1bd153`):**
  - `HutatsuExtensionDiscovery.kt` (`<queries>` intent `com.hutatsu.extension.BIND_SERVICE`)
  - `HutatsuExtensionIpcClient.kt` (explicit component binding, timeouts, cancellation, `DeathRecipient`)
  - `HutatsuExtensionChannel.kt` (`MethodChannel`: `hutatsu/secondary_ext`)
- **Existing Kotlin Modules Preserved:** 8 modules under `Extension/src/` (`aniwatch`, `nineanime`, `yomi`, `drakor`, `kebioskop`, `muvipro`, `nontonanimeid`, `rebahinlk21`).
