# Paket 5 closing prep (B5)

Status: signing keystore was generated automatically 2026-12-26 on
owner order and deploy is always allowed by the owner; the owner must
still back up the keystore + password (losing them means updates can
never reuse the same key).

## Split APK per ABI

One APK per ABI (owner decision 2026-12-26, no universal APK):
armeabi-v7a, arm64-v8a, x86_64 (every ABI Flutter runs in release),
plus the AAB for Play. 32-bit x86 has no Flutter release engine, so
`lib/x86/` is excluded on purpose. Prove the artifacts with:

    python3 tool/verify_split_apk.py --mode release \
      --aapt2 <build-tools>/aapt2 --apksigner <build-tools>/apksigner \
      --aab app-release.aab \
      --apk armeabi-v7a=app-armeabi-v7a-release.apk \
      --apk arm64-v8a=app-arm64-v8a-release.apk \
      --apk x86_64=app-x86_64-release.apk

It rejects universal/mixed packages, `lib/x86/`, missing
libapp/libflutter, wrong badging/split versionCode, and (release
mode) debug certificates, signer mismatch or a missing apksigner --
fail-closed. Fingerprints are compared, never printed.

## Force-update

Implemented in the B13 round on its own branch (Remote Config minimum
version, fail-open on any fetch/parse problem, forced dialog only when
a downloadable update exists). B5 does not duplicate it; at merge, keep
one implementation and re-run its tests. Owner step before enabling:
publish the minimum version value only after that release is actually
downloadable.

## Data Safety (Play Console draft -- owner confirms before submit)

- Account data (email, profile/library sync): collected, encrypted in
  transit, user can request deletion (in-app account deletion exists).
- Crash/analytics diagnostics (Firebase): collected, not sold, not
  used for advertising. No Google sign-in is offered.
- Kids profiles: no account data collection paths; verify against the
  final build before declaring. This draft is not a legal declaration.

## R8 decision

R8/minify stays OFF (`isMinifyEnabled = false`,
`isShrinkResources = false`). Reason: externally loaded plugin DEX
links by name against bundled libraries; renaming/stripping breaks
plugin loading, and most of the APK size is native libs + AOT Dart
that R8 cannot shrink. Gate before ever enabling: full keep-rules for
every plugin-linked surface, a release build exercised with real
plugins on device, and the split-APK verifier above passing
on that exact artifact. Do not enable blindly.
