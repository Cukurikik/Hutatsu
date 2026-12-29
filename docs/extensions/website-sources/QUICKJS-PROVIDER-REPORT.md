# QuickJS Provider Report

- **Repository:** `Cukurikik/hutatsu-extensions` (branch `feat/new-website-sources`, commit `2a13806`)
- **Total Registered Providers:** 17 (14 pre-existing + 3 newly added: `nontonanimeid-my`, `kitanonton`, `donghuanation`)
- **Mirrors Added:** `https://myanimeku.com` added to `providers/animestream.js`
- **Format:** ES5-compatible global functions (`getInfo`, `popular`, `search`, `getDetail`, `getVideoSources`)
- **Bridge Globals:** `fetch()`, `extractVideo()`, `htmlText()`, `absUrl()`, `console`
- **Validation:** `node scripts/check-manifest.mjs` passes (17 providers, 7 extractors).
