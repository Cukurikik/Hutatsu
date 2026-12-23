# trusted_roots.pem — provenance

`android/app/src/main/res/raw/trusted_roots.pem` supplements the system
trust anchors in `network_security_config.xml` so old Android TVs with
outdated CA stores can still verify current public TLS certificates.
It does not accept arbitrary certificates: every entry is a public root.

## Recorded state (verified 2026-12-22)

- 121 certificates, every one self-signed (subject == issuer), none
  expired at verification time, 188,900 bytes.
- SHA-256 of the file:
  `a41b5d356aea97a529fe27e0f7316d2f9d946d75927476cf9cf1b90637d00505`
- Introduced in commit `581fdb39` ("load extracted libmpv and supplement
  certificate trust"). The original bundle source was not recorded in the
  repo at that time; the contents match the shape of a public Mozilla-style
  root bundle snapshot (COMODO ECC, GlobalSign R3, Go Daddy G2, SECOM
  RootCA2, Actalis, Buypass, NetLock, Microsec, Izenpe, Certum, TWCA, …).
- `test/core/security/network_security_config_test.dart` pins the count
  and SHA-256 above, so any refresh is a conscious, reviewed change.

## Refresh recipe

1. Take a current public root bundle (e.g. Mozilla `cacert.pem` from
   curl.se) — never hand-pick individual roots.
2. Verify: every certificate self-signed, none expired
   (`openssl x509 -noout -subject -issuer -enddate -checkend 0` per cert).
3. Replace the file, update the count + SHA-256 here and in the guard
   test in the same commit, and note the bundle source + date here.
4. Re-test on an old-TV-class device/emulator image if available;
   suite-green alone does not prove TLS on outdated CA stores.

## Cleartext scope (same config file)

Base cleartext stays permitted because content source hosts are arbitrary
(built-in providers, user-added repos/addons, LAN/BDIX servers, http-only
streams via the native player). Narrowing per content domain would break
fresh-install content. Hutatsu's own https-only hosts (Supabase, GitHub
API/release hosts) are refused cleartext via `domain-config`; content
hosts are deliberately not listed.
