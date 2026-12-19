# Paket 5 closing prep (B5)

Status: preparation only. The owner keystore does not exist yet; no
keystore or secret was created by this round. Release signing stays an
owner gate: create + back up the keystore (losing it means updates can
never reuse the same key), fill the GitHub secrets named in
`.github/workflows/release.yml`, decide Play Store vs direct APK.

## Universal APK

One package, no ABI splits: armeabi-v7a + arm64-v8a + x86_64 (every ABI
Flutter runs in release). 32-bit x86 has no Flutter release engine, so
`lib/x86/` is excluded on purpose. Prove any artifact with:

    python3 tool/verify_universal_apk.py [--expect-release] app-release.apk app-release.aab

It rejects splits, arm64-only packages, `lib/x86/`, missing
libapp/libflutter per ABI, and (release mode) debug certificates or a
missing apksigner -- fail-closed. Fingerprints are compared, never
printed.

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
plugins on device, and the universal-artifact verifier above passing
on that exact artifact. Do not enable blindly.
