# Hutatsu — Architecture Audit (Phase 0)

**Date:** 2026-12-29  
**Repositories Audited:** `Hutatsu`, `Extension`, `hutatsu-extensions`

## 1. Repository Responsibilities

| Repository | Primary Role | Runtime / Format | Current Count |
|---|---|---|---|
| `Cukurikik/Hutatsu` | Host application (Flutter UI, players, reader, extension managers, Binder IPC client, security gates) | Flutter/Dart + Android Kotlin | Host app |
| `Cukurikik/Extension` | Independently buildable secondary APKs (`:extension-api`, `:extensions:manga:xcomic`, and 8 Aniyomi-style Kotlin modules) | Android Kotlin / Gradle multi-module | 1 Hutatsu IPC PoC APK + 8 Kotlin modules |
| `Cukurikik/hutatsu-extensions` | Headless JavaScript providers + video extractors + Node `vm` test harness | QuickJS-compatible ES5 JS | 14 providers, 7 extractors |

## 2. Host Loaders (`Hutatsu/android/app/src/main/kotlin/com/hutatsu/app/`)

- **New Secondary APK IPC (`extension/`):** `HutatsuExtensionDiscovery.kt`, `HutatsuExtensionIpcClient.kt`, `HutatsuExtensionChannel.kt` (AIDL `IHutatsuExtensionService` / `IHutatsuExtensionCallback`, `<queries>` intent `com.hutatsu.extension.BIND_SERVICE`).
- **Existing In-Process Loaders (preserved):**
  - `aniyomi/`: `AniyomiExtensionLoader.kt`, `AniyomiSourceManager.kt`, `AniyomiBridge.kt`, `AniyomiVideoProxy.kt`
  - `mihon/`: `MihonExtensionLoader.kt`, `MihonSourceManager.kt`, `MihonBridge.kt`
  - `dexgate/`: `HutatsuExtDexLoader.kt`, `DexTrust.kt`
  - `cloudstream/`, `kotatsu/`, `ireader/`, `tsundoku/`, `echo/`
- **Note on Security:** Loading DEX code via `DexClassLoader` executes inside the host process and does **not** provide OS sandbox isolation. Only independently installed secondary APKs communicating via Bound Service / AIDL Binder achieve process isolation.

## 3. JavaScript Provider Runtime (`hutatsu-extensions`)

- No duplicate JS runtime exists in `Hutatsu/android/app/src/main/kotlin/com/hutatsu/app/`.
- `hutatsu-extensions/js_harness/host.mjs` emulates the host runtime via Node `vm` with globals: `fetch()`, `extractVideo()`, `htmlText()`, `absUrl()`, `console`.
- Required provider exports: `getInfo()`, `popular(opts)`, `search(query, page, opts)`, `getDetail(url, opts)`, `getVideoSources(episodeUrl)`.
- Baseline verification (2026-12-29):
  - `node scripts/check-manifest.mjs`: **14 providers verified, 7 extractors verified**.
  - `node --test js_harness/contract.test.mjs js_harness/fixtures.test.mjs`: **28 tests, 27 pass, 0 fail, 1 skipped (`jikan`)**.

## 4. Existing Kotlin Modules (`Extension/src/`)

| Module | Class | Base URL | Lang |
|---|---|---|---|
| `src/en/aniwatch` | `AniWatch` | `https://aniwatchtv.ws` | `en` |
| `src/en/nineanime` | `NineAnime` | `https://9anime.ke` | `en` |
| `src/en/yomi` | `Yomi` | `https://yomi.to` (API: `api.tenrai.org/v1`) | `en` |
| `src/id/drakor` | `DrakorID` | `https://drakorid.to` | `id` |
| `src/id/kebioskop` | `Kebioskop` | `https://bioskopkeren.top` | `id` |
| `src/id/muvipro` | `Muvipro` | `https://filmlayarkaca21.xyz` | `id` |
| `src/id/nontonanimeid` | `NontonAnimeID` | `https://nontonanime.id` | `id` |
| `src/id/rebahinlk21` | `RebahinLK21` | `https://rebahinlk21.lol` | `id` |
