# Video Extraction Report

## Registered Extractors (`hutatsu-extensions/extractors.json`)

| Extractor | Version | Supported Hosts | Format | Fixture Test |
|---|---|---|---|---|
| `idmuvi` | `1.2.0` | `lk21layarkaca21film.live`, `lk21layarkacafilm.net`, `klikxxi.stream`, `klikxxi.media`, `klikxxi.app`, `indoxxidlix.global`, `indoxxidlix.tech`, `idlix.casa`, `animeplay.org` | Recursive embed / HLS | Pass |
| `okru` | `1.0.0` | `ok.ru`, `m.ok.ru`, `odnoklassniki.ru` | HLS + MP4 | Pass |
| `dailymotion` | `1.0.0` | `www.dailymotion.com`, `dailymotion.com`, `geo.dailymotion.com`, `dai.ly` | HLS | Pass |
| `odysee` | `1.0.0` | `odysee.com` | MP4 | Pass |
| `mp4upload` | `1.0.0` | `www.mp4upload.com`, `mp4upload.com` | MP4 | Pass |
| `xtwap` | `1.0.0` | `play.xtwap.top` | HLS (`.m3u8`) | Pass |
| `morencius` | `1.0.0` | `morencius.com`, `www.morencius.com` | `p,a,c,k,e,d` → HLS | Pass |

Note: Fixture extraction tests confirm parsing/resolution logic offline; live end-to-end video playback must be verified on a real Android device.
