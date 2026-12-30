# Known Limitations

1. **`https://animeindo.cloud`** returns `HTTP 403` (`RESTRICTED`) from the probe network; not circumvented.
2. **`https://animesub.web.id`** serves client-side SPA `skeleton-card` placeholders in SSR HTML; requires public API discovery before implementing a QuickJS provider.
3. **`jikan`** offline fixture test is skipped (`api.jikan.moe` timed out from the probe VM).
4. **Live Playback Verification:** Offline fixture and contract tests verify parsing/extraction logic only; real Android device playback testing is still required for `VERIFIED` status.
5. **VM Maven Central Rate Limit:** Local `./gradlew` builds in this VM hit `HTTP 429`; APK builds run in GitHub Actions.
