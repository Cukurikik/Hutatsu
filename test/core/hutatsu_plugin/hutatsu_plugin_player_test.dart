import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

final fixtureBytes = utf8.encode('artefak-plugin-player-fixture');
final fixtureHash = hutatsuPluginSha256Hex(fixtureBytes);

HutatsuPluginManifest manifest({
  String id = 'contoh.player',
  HutatsuPluginKind kind = HutatsuPluginKind.player,
  bool nsfw = false,
  List<HutatsuPluginCapability> capabilities = const [
    HutatsuPluginCapability.playbackProvide,
    HutatsuPluginCapability.subtitleProvide,
  ],
}) {
  return HutatsuPluginManifest(
    schemaVersion: 1,
    id: id,
    name: 'Contoh Player',
    version: '1.2.3',
    kind: kind,
    capabilities: capabilities,
    entryUrl: 'https://plugins.example.com/player/entry.json',
    artifactUrl: 'https://cdn.example.com/player.zip',
    sha256: fixtureHash,
    entrySha256: fixtureHash,
    nsfw: nsfw,
    minAppVersion: '2.3.0',
  );
}

HutatsuPluginGateContext context({
  bool identityLoaded = true,
  bool isKids = false,
  bool isIncognito = false,
  bool adultToggle18 = false,
  Set<HutatsuPluginCapability> approved = const {},
}) {
  return HutatsuPluginGateContext(
    identityLoaded: identityLoaded,
    isKids: isKids,
    isIncognito: isIncognito,
    adultToggle18: adultToggle18,
    currentAppVersion: '2.3.7',
    approvedCapabilities: approved,
  );
}

HutatsuPluginGateRequest gateRequest(
  HutatsuPluginManifest plugin, {
  HutatsuPluginGateAction action =
      HutatsuPluginGateAction.activate,
  HutatsuPluginSource source = HutatsuPluginSource.officialIndex,
  bool warning = false,
  bool consent = false,
  String? sideloadHash,
  bool useBinding = true,
}) {
  final needsBinding = plugin.sensitiveCapabilities.isNotEmpty ||
      action == HutatsuPluginGateAction.sideload ||
      source == HutatsuPluginSource.manualSideload;
  return HutatsuPluginGateRequest(
    manifest: plugin,
    action: action,
    source: source,
    artifactBytes: fixtureBytes,
    consentBinding: useBinding && needsBinding
        ? HutatsuPluginConsentBinding.fromManifest(plugin)
        : null,
    sideloadWarningAcknowledged: warning,
    sideloadExplicitConsent: consent,
    sideloadExpectedSha256: sideloadHash,
  );
}

HutatsuPlayerPluginHooks skipHooks(
  List<HutatsuPlayerSkipSegment> segments,
) {
  return HutatsuPlayerPluginHooks(
    skipSegments: (_) => HutatsuPlayerSkipResult(segments),
  );
}

const intro = HutatsuPlayerSkipSegment(
  kind: HutatsuPlayerSkipKind.intro,
  startMs: 10000,
  endMs: 70000,
);
const credits = HutatsuPlayerSkipSegment(
  kind: HutatsuPlayerSkipKind.credits,
  startMs: 1300000,
  endMs: 1380000,
);

Future<HutatsuPlayerPluginRegistry> registryWith(
  HutatsuPlayerPluginHooks hooks, {
  HutatsuPluginManifest? plugin,
  int priority = 0,
  Duration timeout = hutatsuPlayerPluginDefaultHookTimeout,
}) async {
  final registry = HutatsuPlayerPluginRegistry();
  final result = registry.register(
    context: context(),
    gateRequest: gateRequest(plugin ?? manifest()),
    hooks: hooks,
    priority: priority,
    timeout: timeout,
  );
  expect(result.isOk, isTrue, reason: '${result.reject}');
  return registry;
}

void main() {
  group('registry plugin player', () {
    test('plugin player sah terdaftar dan hook skip jalan',
        () async {
      final registry = await registryWith(skipHooks([intro, credits]));
      expect(registry.pluginIds, ['contoh.player']);
      final result = await registry.dispatchSkipSegments(
        context(),
        const HutatsuPlayerSkipRequest(
          positionMs: 0,
          durationMs: 1400000,
        ),
      );
      expect(result.isBlocked, isFalse);
      expect(result.value?.segments, [intro, credits]);
      expect(result.contributingPluginIds, ['contoh.player']);
      expect(result.diagnostics, isEmpty);
    });

    test('kind bukan player ditolak', () async {
      final registry = HutatsuPlayerPluginRegistry();
      final plugin = manifest(
        kind: HutatsuPluginKind.reader,
        capabilities: const [
          HutatsuPluginCapability.chapterProvide,
        ],
      );
      final result = registry.register(
        context: context(),
        gateRequest: gateRequest(plugin),
        hooks: skipHooks([intro]),
      );
      expect(
        result.reject,
        HutatsuPlayerRegisterReject.notPlayerKind,
      );
      expect(registry.length, 0);
    });

    test('aksi install bukan aktivasi ditolak', () async {
      final registry = HutatsuPlayerPluginRegistry();
      final result = registry.register(
        context: context(),
        gateRequest: gateRequest(
          manifest(),
          action: HutatsuPluginGateAction.install,
        ),
        hooks: skipHooks([intro]),
      );
      expect(
        result.reject,
        HutatsuPlayerRegisterReject.installActionNotActivation,
      );
    });

    test('hook tanpa capability manifest ditolak fail-closed',
        () async {
      final registry = HutatsuPlayerPluginRegistry();
      final noSubtitle = manifest(
        capabilities: const [
          HutatsuPluginCapability.playbackProvide,
        ],
      );
      final subtitleResult = registry.register(
        context: context(),
        gateRequest: gateRequest(noSubtitle),
        hooks: HutatsuPlayerPluginHooks(
          subtitle: (_) => HutatsuPlayerSubtitleResult(const []),
        ),
      );
      expect(
        subtitleResult.reject,
        HutatsuPlayerRegisterReject.hookWithoutCapability,
      );
      final noPlayback = manifest(
        id: 'contoh.subsaja',
        capabilities: const [
          HutatsuPluginCapability.subtitleProvide,
        ],
      );
      final eqResult = registry.register(
        context: context(),
        gateRequest: gateRequest(noPlayback),
        hooks: HutatsuPlayerPluginHooks(
          equalizer: (_) => HutatsuPlayerEqResult(
            bandGainsDb: List.filled(10, 0),
            preampDb: 0,
          ),
        ),
      );
      expect(
        eqResult.reject,
        HutatsuPlayerRegisterReject.hookWithoutCapability,
      );
      expect(registry.length, 0);
    });

    test('tanpa hook, prioritas dan timeout rusak ditolak',
        () async {
      final registry = HutatsuPlayerPluginRegistry();
      expect(
        registry
            .register(
              context: context(),
              gateRequest: gateRequest(manifest()),
              hooks: const HutatsuPlayerPluginHooks(),
            )
            .reject,
        HutatsuPlayerRegisterReject.noHooks,
      );
      expect(
        registry
            .register(
              context: context(),
              gateRequest: gateRequest(manifest()),
              hooks: skipHooks([intro]),
              priority: 101,
            )
            .reject,
        HutatsuPlayerRegisterReject.badPriority,
      );
      expect(
        registry
            .register(
              context: context(),
              gateRequest: gateRequest(manifest()),
              hooks: skipHooks([intro]),
              timeout: Duration.zero,
            )
            .reject,
        HutatsuPlayerRegisterReject.badTimeout,
      );
      expect(
        registry
            .register(
              context: context(),
              gateRequest: gateRequest(manifest()),
              hooks: skipHooks([intro]),
              timeout: const Duration(seconds: 3),
            )
            .reject,
        HutatsuPlayerRegisterReject.badTimeout,
      );
    });

    test('id duplikat ditolak, unregister membuka slot',
        () async {
      final registry = await registryWith(skipHooks([intro]));
      final duplicate = registry.register(
        context: context(),
        gateRequest: gateRequest(manifest()),
        hooks: skipHooks([credits]),
      );
      expect(
        duplicate.reject,
        HutatsuPlayerRegisterReject.duplicatePluginId,
      );
      expect(registry.unregister('contoh.player'), isTrue);
      expect(registry.unregister('contoh.player'), isFalse);
      final again = registry.register(
        context: context(),
        gateRequest: gateRequest(manifest()),
        hooks: skipHooks([credits]),
      );
      expect(again.isOk, isTrue);
    });
  });

  group('gate fondasi di registry', () {
    Future<void> expectGateDenied(
      HutatsuPluginGateContext ctx,
      HutatsuPluginGateRequest request,
      HutatsuPluginGateDecision decision,
    ) async {
      final registry = HutatsuPlayerPluginRegistry();
      final result = registry.register(
        context: ctx,
        gateRequest: request,
        hooks: skipHooks([intro]),
      );
      expect(
        result.reject,
        HutatsuPlayerRegisterReject.gateDenied,
      );
      expect(result.gateDecision, decision);
      expect(registry.length, 0);
    }

    test('identitas belum termuat, Kids, incognito ditolak',
        () async {
      await expectGateDenied(
        context(identityLoaded: false),
        gateRequest(manifest()),
        HutatsuPluginGateDecision.identityNotLoaded,
      );
      await expectGateDenied(
        context(isKids: true),
        gateRequest(manifest()),
        HutatsuPluginGateDecision.kidsProfile,
      );
      await expectGateDenied(
        context(isIncognito: true),
        gateRequest(manifest()),
        HutatsuPluginGateDecision.incognito,
      );
    });

    test('NSFW tanpa toggle 18+ ditolak, dengan toggle lolos',
        () async {
      final plugin = manifest(nsfw: true);
      await expectGateDenied(
        context(),
        gateRequest(plugin),
        HutatsuPluginGateDecision.nsfwNeedsAdultToggle,
      );
      final registry = HutatsuPlayerPluginRegistry();
      final ok = registry.register(
        context: context(adultToggle18: true),
        gateRequest: gateRequest(plugin),
        hooks: skipHooks([intro]),
      );
      expect(ok.isOk, isTrue);
    });

    test('capability sensitif tanpa persetujuan ditolak',
        () async {
      final plugin = manifest(
        capabilities: const [
          HutatsuPluginCapability.playbackProvide,
          HutatsuPluginCapability.networkFetch,
        ],
      );
      await expectGateDenied(
        context(),
        gateRequest(plugin),
        HutatsuPluginGateDecision.sensitiveCapabilityNotApproved,
      );
      final registry = HutatsuPlayerPluginRegistry();
      final ok = registry.register(
        context: context(
          approved: const {
            HutatsuPluginCapability.networkFetch,
          },
        ),
        gateRequest: gateRequest(plugin),
        hooks: skipHooks([intro]),
      );
      expect(ok.isOk, isTrue);
    });

    test('sideload wajib peringatan, persetujuan, dan hash',
        () async {
      final plugin = manifest();
      HutatsuPluginGateRequest sideload({
        bool warning = false,
        bool consent = false,
        String? hash,
      }) {
        return gateRequest(
          plugin,
          action: HutatsuPluginGateAction.sideload,
          source: HutatsuPluginSource.manualSideload,
          warning: warning,
          consent: consent,
          sideloadHash: hash,
        );
      }

      await expectGateDenied(
        context(),
        sideload(),
        HutatsuPluginGateDecision.sideloadWarningNotAcknowledged,
      );
      await expectGateDenied(
        context(),
        sideload(warning: true),
        HutatsuPluginGateDecision.sideloadConsentMissing,
      );
      await expectGateDenied(
        context(),
        sideload(warning: true, consent: true),
        HutatsuPluginGateDecision.sideloadHashMissing,
      );
      final registry = HutatsuPlayerPluginRegistry();
      final ok = registry.register(
        context: context(),
        gateRequest: sideload(
          warning: true,
          consent: true,
          hash: fixtureHash,
        ),
        hooks: skipHooks([intro]),
      );
      expect(ok.isOk, isTrue);
    });
  });

  group('konteks runtime dispatch', () {
    test('pindah Kids/incognito/identitas lepas mematikan hook',
        () async {
      var calls = 0;
      final registry = await registryWith(
        HutatsuPlayerPluginHooks(
          skipSegments: (_) {
            calls++;
            return HutatsuPlayerSkipResult([intro]);
          },
        ),
      );
      const request = HutatsuPlayerSkipRequest(
        positionMs: 0,
        durationMs: 1400000,
      );
      final kids = await registry.dispatchSkipSegments(
        context(isKids: true),
        request,
      );
      expect(kids.block, HutatsuPlayerDispatchBlock.kidsProfile);
      final incognito = await registry.dispatchSkipSegments(
        context(isIncognito: true),
        request,
      );
      expect(
        incognito.block,
        HutatsuPlayerDispatchBlock.incognito,
      );
      final noIdentity = await registry.dispatchSkipSegments(
        context(identityLoaded: false),
        request,
      );
      expect(
        noIdentity.block,
        HutatsuPlayerDispatchBlock.identityNotLoaded,
      );
      expect(calls, 0);
    });

    test('toggle 18+ mati atau persetujuan dicabut: plugin diam',
        () async {
      final nsfwRegistry = HutatsuPlayerPluginRegistry();
      final nsfwPlugin = manifest(nsfw: true);
      expect(
        nsfwRegistry
            .register(
              context: context(adultToggle18: true),
              gateRequest: gateRequest(nsfwPlugin),
              hooks: skipHooks([intro]),
            )
            .isOk,
        isTrue,
      );
      const request = HutatsuPlayerSkipRequest(
        positionMs: 0,
        durationMs: 1400000,
      );
      final off = await nsfwRegistry.dispatchSkipSegments(
        context(),
        request,
      );
      expect(off.value, isNull);
      expect(off.isBlocked, isFalse);

      final sensitive = manifest(
        id: 'contoh.sensitif',
        capabilities: const [
          HutatsuPluginCapability.playbackProvide,
          HutatsuPluginCapability.networkFetch,
        ],
      );
      final registry = HutatsuPlayerPluginRegistry();
      expect(
        registry
            .register(
              context: context(
                approved: const {
                  HutatsuPluginCapability.networkFetch,
                },
              ),
              gateRequest: gateRequest(sensitive),
              hooks: skipHooks([intro]),
            )
            .isOk,
        isTrue,
      );
      final revoked = await registry.dispatchSkipSegments(
        context(),
        request,
      );
      expect(revoked.value, isNull);
      final approved = await registry.dispatchSkipSegments(
        context(
          approved: const {
            HutatsuPluginCapability.networkFetch,
          },
        ),
        request,
      );
      expect(approved.value?.segments, [intro]);
    });

    test('input dispatch rusak ditolak tanpa memanggil hook',
        () async {
      var calls = 0;
      final registry = await registryWith(
        HutatsuPlayerPluginHooks(
          skipSegments: (_) {
            calls++;
            return HutatsuPlayerSkipResult([intro]);
          },
          subtitle: (_) {
            calls++;
            return HutatsuPlayerSubtitleResult(const []);
          },
          equalizer: (_) {
            calls++;
            return HutatsuPlayerEqResult(
              bandGainsDb: List.filled(10, 0),
              preampDb: 0,
            );
          },
        ),
      );
      final badSkip = await registry.dispatchSkipSegments(
        context(),
        const HutatsuPlayerSkipRequest(
          positionMs: 2000,
          durationMs: 1000,
        ),
      );
      expect(
        badSkip.block,
        HutatsuPlayerDispatchBlock.invalidInput,
      );
      final badLanguage = await registry.dispatchSubtitle(
        context(),
        const HutatsuPlayerSubtitleRequest(
          positionMs: 0,
          durationMs: 1000,
          languageTag: 'id;drop',
        ),
      );
      expect(
        badLanguage.block,
        HutatsuPlayerDispatchBlock.invalidInput,
      );
      final badEq = await registry.dispatchEqualizer(
        context(),
        HutatsuPlayerEqRequest(List.filled(9, 0)),
      );
      expect(badEq.block, HutatsuPlayerDispatchBlock.invalidInput);
      expect(calls, 0);
    });
  });

  group('validasi hasil hook', () {
    test('segmen skip rusak dibuang, plugin berikutnya jalan',
        () async {
      final registry = HutatsuPlayerPluginRegistry();
      final bad = manifest(id: 'aaa.rusak');
      final good = manifest(id: 'bbb.baik');
      expect(
        registry
            .register(
              context: context(),
              gateRequest: gateRequest(bad),
              hooks: skipHooks([
                const HutatsuPlayerSkipSegment(
                  kind: HutatsuPlayerSkipKind.intro,
                  startMs: 5000,
                  endMs: 5000,
                ),
              ]),
              priority: -1,
            )
            .isOk,
        isTrue,
      );
      expect(
        registry
            .register(
              context: context(),
              gateRequest: gateRequest(good),
              hooks: skipHooks([intro]),
            )
            .isOk,
        isTrue,
      );
      final result = await registry.dispatchSkipSegments(
        context(),
        const HutatsuPlayerSkipRequest(
          positionMs: 0,
          durationMs: 1400000,
        ),
      );
      expect(result.value?.segments, [intro]);
      expect(result.diagnostics.single.pluginId, 'aaa.rusak');
      expect(
        result.diagnostics.single.failure,
        HutatsuPlayerHookFailure.invalidResult,
      );
    });

    test('segmen skip lewat durasi, terlalu panjang, tumpang '
        'tindih internal ditolak', () async {
      Future<bool> rejected(
        List<HutatsuPlayerSkipSegment> segments,
      ) async {
        final registry = await registryWith(skipHooks(segments));
        final result = await registry.dispatchSkipSegments(
          context(),
          const HutatsuPlayerSkipRequest(
            positionMs: 0,
            durationMs: 1400000,
          ),
        );
        return result.value == null &&
            result.diagnostics.single.failure ==
                HutatsuPlayerHookFailure.invalidResult;
      }

      expect(
        await rejected([
          const HutatsuPlayerSkipSegment(
            kind: HutatsuPlayerSkipKind.credits,
            startMs: 1390000,
            endMs: 1500000,
          ),
        ]),
        isTrue,
      );
      expect(
        await rejected([
          const HutatsuPlayerSkipSegment(
            kind: HutatsuPlayerSkipKind.intro,
            startMs: 0,
            endMs: 700000,
          ),
        ]),
        isTrue,
      );
      expect(
        await rejected([
          intro,
          const HutatsuPlayerSkipSegment(
            kind: HutatsuPlayerSkipKind.recap,
            startMs: 60000,
            endMs: 90000,
          ),
        ]),
        isTrue,
      );
      expect(
        await rejected(
          List.generate(
            9,
            (i) => HutatsuPlayerSkipSegment(
              kind: HutatsuPlayerSkipKind.intro,
              startMs: i * 10000,
              endMs: i * 10000 + 5000,
            ),
          ),
        ),
        isTrue,
      );
    });

    test('subtitle sah menang utuh, cue rusak/bidi/terlalu '
        'panjang dibuang', () async {
      Future<HutatsuPlayerDispatchResult<
              HutatsuPlayerSubtitleResult>>
          run(List<HutatsuPlayerSubtitleCue> cues) async {
        final registry = await registryWith(
          HutatsuPlayerPluginHooks(
            subtitle: (_) => HutatsuPlayerSubtitleResult(cues),
          ),
        );
        return registry.dispatchSubtitle(
          context(),
          const HutatsuPlayerSubtitleRequest(
            positionMs: 1000,
            durationMs: 1400000,
            languageTag: 'id',
            currentCue: HutatsuPlayerSubtitleCue(
              startMs: 1000,
              endMs: 3000,
              text: 'Halo.',
            ),
          ),
        );
      }

      final ok = await run([
        const HutatsuPlayerSubtitleCue(
          startMs: 1000,
          endMs: 3000,
          text: 'Halo dunia.',
        ),
      ]);
      expect(ok.value?.cues.single.text, 'Halo dunia.');

      final bidi = await run([
        const HutatsuPlayerSubtitleCue(
          startMs: 1000,
          endMs: 3000,
          text: 'Halo\u202edunia',
        ),
      ]);
      expect(bidi.value, isNull);
      expect(
        bidi.diagnostics.single.failure,
        HutatsuPlayerHookFailure.invalidResult,
      );

      final long = await run([
        HutatsuPlayerSubtitleCue(
          startMs: 1000,
          endMs: 3000,
          text: 'a' * 501,
        ),
      ]);
      expect(long.value, isNull);

      final overlap = await run([
        const HutatsuPlayerSubtitleCue(
          startMs: 1000,
          endMs: 3000,
          text: 'Satu',
        ),
        const HutatsuPlayerSubtitleCue(
          startMs: 2000,
          endMs: 4000,
          text: 'Dua',
        ),
      ]);
      expect(overlap.value, isNull);
    });

    test('EQ di luar batas aman atau NaN dibuang', () async {
      Future<bool> rejected(HutatsuPlayerEqResult eq) async {
        final registry = await registryWith(
          HutatsuPlayerPluginHooks(equalizer: (_) => eq),
        );
        final result = await registry.dispatchEqualizer(
          context(),
          HutatsuPlayerEqRequest(List.filled(10, 0)),
        );
        return result.value == null &&
            result.diagnostics.single.failure ==
                HutatsuPlayerHookFailure.invalidResult;
      }

      expect(
        await rejected(
          HutatsuPlayerEqResult(
            bandGainsDb: List.filled(10, 13),
            preampDb: 0,
          ),
        ),
        isTrue,
      );
      expect(
        await rejected(
          HutatsuPlayerEqResult(
            bandGainsDb: List.filled(10, double.nan),
            preampDb: 0,
          ),
        ),
        isTrue,
      );
      expect(
        await rejected(
          HutatsuPlayerEqResult(
            bandGainsDb: List.filled(10, 0),
            preampDb: 7,
          ),
        ),
        isTrue,
      );
      final registry = await registryWith(
        HutatsuPlayerPluginHooks(
          equalizer: (_) => HutatsuPlayerEqResult(
            bandGainsDb: List.filled(10, 3),
            preampDb: -2,
          ),
        ),
      );
      final ok = await registry.dispatchEqualizer(
        context(),
        HutatsuPlayerEqRequest(List.filled(10, 0)),
      );
      expect(ok.value?.bandGainsDb, List.filled(10, 3.0));
      expect(ok.value?.preampDb, -2);
    });
  });

  group('determinisme dan isolasi error', () {
    test('urutan prioritas lalu id, bebas urutan pendaftaran',
        () async {
      Future<List<String>> order(bool reversed) async {
        final registry = HutatsuPlayerPluginRegistry();
        final entries = <(String, int)>[
          ('zzz.sama', 0),
          ('aaa.sama', 0),
          ('mmm.dulu', -5),
        ];
        final list = reversed ? entries.reversed : entries;
        for (final (id, priority) in list) {
          expect(
            registry
                .register(
                  context: context(),
                  gateRequest: gateRequest(manifest(id: id)),
                  hooks: skipHooks([intro]),
                  priority: priority,
                )
                .isOk,
            isTrue,
          );
        }
        return registry.pluginIds;
      }

      expect(
        await order(false),
        ['mmm.dulu', 'aaa.sama', 'zzz.sama'],
      );
      expect(await order(true), await order(false));
    });

    test('segmen tumpang tindih antarplugin: prioritas menang',
        () async {
      final registry = HutatsuPlayerPluginRegistry();
      expect(
        registry
            .register(
              context: context(),
              gateRequest: gateRequest(manifest(id: 'bbb.kalah')),
              hooks: skipHooks([
                const HutatsuPlayerSkipSegment(
                  kind: HutatsuPlayerSkipKind.intro,
                  startMs: 20000,
                  endMs: 80000,
                ),
                credits,
              ]),
              priority: 5,
            )
            .isOk,
        isTrue,
      );
      expect(
        registry
            .register(
              context: context(),
              gateRequest: gateRequest(manifest(id: 'aaa.menang')),
              hooks: skipHooks([intro]),
              priority: -5,
            )
            .isOk,
        isTrue,
      );
      final result = await registry.dispatchSkipSegments(
        context(),
        const HutatsuPlayerSkipRequest(
          positionMs: 0,
          durationMs: 1400000,
        ),
      );
      expect(result.value?.segments, [intro, credits]);
      expect(
        result.contributingPluginIds,
        ['aaa.menang', 'bbb.kalah'],
      );
    });

    test('hook throw tidak menjatuhkan plugin berikutnya',
        () async {
      final registry = HutatsuPlayerPluginRegistry();
      expect(
        registry
            .register(
              context: context(),
              gateRequest: gateRequest(manifest(id: 'aaa.throw')),
              hooks: HutatsuPlayerPluginHooks(
                skipSegments: (_) =>
                    throw StateError('rahasia plugin'),
              ),
              priority: -1,
            )
            .isOk,
        isTrue,
      );
      expect(
        registry
            .register(
              context: context(),
              gateRequest: gateRequest(manifest(id: 'bbb.baik')),
              hooks: skipHooks([intro]),
            )
            .isOk,
        isTrue,
      );
      final result = await registry.dispatchSkipSegments(
        context(),
        const HutatsuPlayerSkipRequest(
          positionMs: 0,
          durationMs: 1400000,
        ),
      );
      expect(result.value?.segments, [intro]);
      expect(
        result.diagnostics.single.failure,
        HutatsuPlayerHookFailure.threw,
      );
    });

    test('hook async error dan timeout terisolasi', () async {
      final registry = HutatsuPlayerPluginRegistry();
      expect(
        registry
            .register(
              context: context(),
              gateRequest: gateRequest(manifest(id: 'aaa.lambat')),
              hooks: HutatsuPlayerPluginHooks(
                skipSegments: (_) async {
                  await Future<void>.delayed(
                    const Duration(milliseconds: 200),
                  );
                  // Error telat sesudah timeout tidak boleh
                  // jadi unhandled error.
                  throw StateError('telat sesudah timeout');
                },
              ),
              priority: -2,
              timeout: const Duration(milliseconds: 20),
            )
            .isOk,
        isTrue,
      );
      expect(
        registry
            .register(
              context: context(),
              gateRequest: gateRequest(manifest(id: 'bbb.error')),
              hooks: HutatsuPlayerPluginHooks(
                skipSegments: (_) async =>
                    throw StateError('async rusak'),
              ),
              priority: -1,
            )
            .isOk,
        isTrue,
      );
      expect(
        registry
            .register(
              context: context(),
              gateRequest: gateRequest(manifest(id: 'ccc.baik')),
              hooks: skipHooks([intro]),
            )
            .isOk,
        isTrue,
      );
      final result = await registry.dispatchSkipSegments(
        context(),
        const HutatsuPlayerSkipRequest(
          positionMs: 0,
          durationMs: 1400000,
        ),
      );
      expect(result.value?.segments, [intro]);
      expect(
        result.diagnostics.map((d) => d.failure),
        [
          HutatsuPlayerHookFailure.timedOut,
          HutatsuPlayerHookFailure.threw,
        ],
      );
      await Future<void>.delayed(
        const Duration(milliseconds: 300),
      );
    });

    test('hasil kosong/null bukan kegagalan', () async {
      final registry = await registryWith(
        HutatsuPlayerPluginHooks(
          subtitle: (_) => null,
          skipSegments: (_) => HutatsuPlayerSkipResult(const []),
          equalizer: (_) => null,
        ),
      );
      final subtitle = await registry.dispatchSubtitle(
        context(),
        const HutatsuPlayerSubtitleRequest(
          positionMs: 0,
          durationMs: 1000,
          languageTag: 'en',
        ),
      );
      expect(subtitle.value, isNull);
      expect(subtitle.diagnostics, isEmpty);
      final skip = await registry.dispatchSkipSegments(
        context(),
        const HutatsuPlayerSkipRequest(
          positionMs: 0,
          durationMs: 1000,
        ),
      );
      expect(skip.value, isNull);
      expect(skip.diagnostics, isEmpty);
    });

    test('registry penuh pada 32 plugin', () async {
      final registry = HutatsuPlayerPluginRegistry();
      for (var i = 0; i < hutatsuPlayerPluginMaxPlugins; i++) {
        final result = registry.register(
          context: context(),
          gateRequest: gateRequest(
            manifest(id: 'contoh.p${i.toString().padLeft(2, '0')}'),
          ),
          hooks: skipHooks([intro]),
        );
        expect(result.isOk, isTrue, reason: 'plugin $i');
      }
      final overflow = registry.register(
        context: context(),
        gateRequest: gateRequest(manifest(id: 'contoh.lebih')),
        hooks: skipHooks([intro]),
      );
      expect(
        overflow.reject,
        HutatsuPlayerRegisterReject.registryFull,
      );
    });
  });

    test('capability tak kompatibel kind ditolak gate', () async {
      final registry = HutatsuPlayerPluginRegistry();
      final plugin = manifest(
        capabilities: const [
          HutatsuPluginCapability.playbackProvide,
          HutatsuPluginCapability.chapterProvide,
        ],
      );
      final result = registry.register(
        context: context(),
        gateRequest: gateRequest(plugin),
        hooks: skipHooks([intro]),
      );
      expect(
        result.reject,
        HutatsuPlayerRegisterReject.gateDenied,
      );
      expect(
        result.gateDecision,
        HutatsuPluginGateDecision.manifestInvalid,
      );
    });

    test('cue multi-baris dan ZWNJ sah, karakter tag ditolak',
        () async {
      Future<bool> accepted(String text) async {
        final registry = await registryWith(
          HutatsuPlayerPluginHooks(
            subtitle: (_) => HutatsuPlayerSubtitleResult([
              HutatsuPlayerSubtitleCue(
                startMs: 0,
                endMs: 2000,
                text: text,
              ),
            ]),
          ),
        );
        final result = await registry.dispatchSubtitle(
          context(),
          const HutatsuPlayerSubtitleRequest(
            positionMs: 0,
            durationMs: 10000,
            languageTag: 'fa',
          ),
        );
        return result.value != null;
      }

      expect(await accepted('Baris satu\nBaris dua'), isTrue);
      expect(await accepted('mi\u200cshavad'), isTrue);
      expect(await accepted('halo\u{e0041}'), isFalse);
      expect(await accepted('halo\rjahat'), isFalse);
    });

    test('versi aplikasi turun di bawah minAppVersion: diam',
        () async {
      final registry = await registryWith(skipHooks([intro]));
      final result = await registry.dispatchSkipSegments(
        HutatsuPluginGateContext(
          identityLoaded: true,
          isKids: false,
          isIncognito: false,
          adultToggle18: false,
          currentAppVersion: '2.2.0',
        ),
        const HutatsuPlayerSkipRequest(
          positionMs: 0,
          durationMs: 1400000,
        ),
      );
      expect(result.value, isNull);
      expect(result.isBlocked, isFalse);
    });
}
