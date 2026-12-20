import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/echo/just_audio_spike_policy.dart';

const _openGate = JustAudioAdoptionGate(
  pinnedVersion: '0.10.5',
  resolveProven: true,
  licenceVerified: true,
  abiUniversalProven: true,
  spikeVerdictProven: true,
  mergeDecisionTaken: true,
  exclusivePlaybackProven: true,
);

EqProfile _profile() => EqProfile.tryCreate(const [
  EqBand(frequencyHz: 60, gainMillibels: 300),
  EqBand(frequencyHz: 230, gainMillibels: 0),
  EqBand(frequencyHz: 910, gainMillibels: -200),
  EqBand(frequencyHz: 3600, gainMillibels: 150),
  EqBand(frequencyHz: 14000, gainMillibels: 400),
])!;

WaveformData _waveform() => WaveformData.tryCreate(
  amplitudes: List.generate(100, (i) => i == 50 ? 1.0 : 0.1),
  duration: const Duration(minutes: 3),
)!;

const _safeHandoff = PlaybackHandoff(
  mediaKitState: MediaKitPlaybackState.paused,
  sameTrack: true,
  positionDeltaMs: 120,
);

void main() {
  group('adoption gate', () {
    test('default gate is closed and falls back to media_kit', () {
      final decision = decideJustAudioSpike(
        gate: const JustAudioAdoptionGate(),
        feature: JustAudioSpikeFeature.equalizer,
        platform: JustAudioSpikePlatform.android,
        eqProfile: _profile(),
        handoff: _safeHandoff,
      );
      expect(decision.route, JustAudioSpikeRoute.mediaKitFallback);
      expect(decision.reason, JustAudioSpikeReason.pinMissing);
      expect(decision.usesSpikeEngine, isFalse);
    });

    test('caret pin is not an exact pin', () {
      const gate = JustAudioAdoptionGate(
        pinnedVersion: '^0.10.5',
        resolveProven: true,
        licenceVerified: true,
        abiUniversalProven: true,
        spikeVerdictProven: true,
        mergeDecisionTaken: true,
        exclusivePlaybackProven: true,
      );
      expect(gate.blocker, JustAudioSpikeReason.pinMissing);
    });

    test('blockers surface in proof order', () {
      const base = JustAudioAdoptionGate(pinnedVersion: '0.10.5');
      expect(base.blocker, JustAudioSpikeReason.resolveUnproven);
      const resolved = JustAudioAdoptionGate(
        pinnedVersion: '0.10.5',
        resolveProven: true,
      );
      expect(resolved.blocker, JustAudioSpikeReason.licenceUnverified);
      const licensed = JustAudioAdoptionGate(
        pinnedVersion: '0.10.5',
        resolveProven: true,
        licenceVerified: true,
      );
      expect(licensed.blocker, JustAudioSpikeReason.abiUnproven);
      const abi = JustAudioAdoptionGate(
        pinnedVersion: '0.10.5',
        resolveProven: true,
        licenceVerified: true,
        abiUniversalProven: true,
      );
      expect(abi.blocker, JustAudioSpikeReason.spikeVerdictMissing);
      const spike = JustAudioAdoptionGate(
        pinnedVersion: '0.10.5',
        resolveProven: true,
        licenceVerified: true,
        abiUniversalProven: true,
        spikeVerdictProven: true,
      );
      expect(spike.blocker, JustAudioSpikeReason.mergeDecisionMissing);
      const merged = JustAudioAdoptionGate(
        pinnedVersion: '0.10.5',
        resolveProven: true,
        licenceVerified: true,
        abiUniversalProven: true,
        spikeVerdictProven: true,
        mergeDecisionTaken: true,
      );
      expect(
        merged.blocker,
        JustAudioSpikeReason.exclusivePlaybackUnproven,
      );
      expect(_openGate.blocker, isNull);
    });
  });

  group('equalizer profile', () {
    test('valid profile keeps bands, flat and boost are honest', () {
      final profile = _profile();
      expect(profile.bands, hasLength(5));
      expect(profile.isFlat, isFalse);
      expect(profile.totalBoostMillibels, 850);
      final flat = EqProfile.tryCreate(const [
        EqBand(frequencyHz: 60, gainMillibels: 0),
        EqBand(frequencyHz: 910, gainMillibels: 0),
        EqBand(frequencyHz: 14000, gainMillibels: 0),
      ])!;
      expect(flat.isFlat, isTrue);
    });

    test('band count outside bounds is rejected whole', () {
      expect(
        EqProfile.tryCreate(const [
          EqBand(frequencyHz: 60, gainMillibels: 0),
          EqBand(frequencyHz: 910, gainMillibels: 0),
        ]),
        isNull,
      );
      expect(
        EqProfile.tryCreate(
          List.generate(
            eqMaxBands + 1,
            (i) => EqBand(frequencyHz: 30 * (i + 1), gainMillibels: 0),
          ),
        ),
        isNull,
      );
    });

    test('non-rising or out-of-range centres are rejected', () {
      expect(
        EqProfile.tryCreate(const [
          EqBand(frequencyHz: 910, gainMillibels: 0),
          EqBand(frequencyHz: 910, gainMillibels: 0),
          EqBand(frequencyHz: 14000, gainMillibels: 0),
        ]),
        isNull,
      );
      expect(
        EqProfile.tryCreate(const [
          EqBand(frequencyHz: 10, gainMillibels: 0),
          EqBand(frequencyHz: 910, gainMillibels: 0),
          EqBand(frequencyHz: 14000, gainMillibels: 0),
        ]),
        isNull,
      );
      expect(
        EqProfile.tryCreate(const [
          EqBand(frequencyHz: 60, gainMillibels: 0),
          EqBand(frequencyHz: 910, gainMillibels: 0),
          EqBand(frequencyHz: 25000, gainMillibels: 0),
        ]),
        isNull,
      );
    });

    test('excess gain is rejected, never clamped', () {
      expect(
        EqProfile.tryCreate(const [
          EqBand(frequencyHz: 60, gainMillibels: eqMaxGainMillibels + 1),
          EqBand(frequencyHz: 910, gainMillibels: 0),
          EqBand(frequencyHz: 14000, gainMillibels: 0),
        ]),
        isNull,
      );
      // Each band legal alone, summed boost a clipping hazard.
      expect(
        EqProfile.tryCreate(const [
          EqBand(frequencyHz: 60, gainMillibels: 1000),
          EqBand(frequencyHz: 230, gainMillibels: 1000),
          EqBand(frequencyHz: 910, gainMillibels: 1000),
        ]),
        isNull,
      );
    });
  });

  group('waveform', () {
    test('valid waveform reports peak and silence honestly', () {
      final waveform = _waveform();
      expect(waveform.peak, 1.0);
      expect(waveform.isSilent, isFalse);
      final silent = WaveformData.tryCreate(
        amplitudes: List.filled(waveformMinBuckets, 0.0),
        duration: const Duration(minutes: 1),
      )!;
      expect(silent.isSilent, isTrue);
    });

    test('corrupt samples and durations are rejected whole', () {
      for (final bad in [double.nan, double.infinity, -0.1, 1.1]) {
        expect(
          WaveformData.tryCreate(
            amplitudes: [...List.filled(20, 0.5), bad],
            duration: const Duration(minutes: 1),
          ),
          isNull,
          reason: 'sample $bad must reject the waveform',
        );
      }
      expect(
        WaveformData.tryCreate(
          amplitudes: List.filled(20, 0.5),
          duration: Duration.zero,
        ),
        isNull,
      );
      expect(
        WaveformData.tryCreate(
          amplitudes: List.filled(20, 0.5),
          duration: waveformMaxDuration + const Duration(seconds: 1),
        ),
        isNull,
      );
      expect(
        WaveformData.tryCreate(
          amplitudes: List.filled(waveformMaxBuckets + 1, 0.5),
          duration: const Duration(minutes: 1),
        ),
        isNull,
      );
    });

    test('downsample max-pools peaks and rejects illegal targets', () {
      final down = _waveform().downsample(20)!;
      expect(down, hasLength(20));
      expect(down.reduce((a, b) => a > b ? a : b), 1.0);
      expect(_waveform().downsample(waveformMinBuckets - 1), isNull);
      expect(_waveform().downsample(101), isNull);
      expect(_waveform().downsample(100), hasLength(100));
    });

    test('cache key must be an opaque hash, never a title or URL', () {
      expect(isValidWaveformCacheKey('a' * 32), isTrue);
      expect(isValidWaveformCacheKey('0123456789abcdef' * 4), isTrue);
      expect(isValidWaveformCacheKey(null), isFalse);
      expect(isValidWaveformCacheKey('My Favourite Song'), isFalse);
      expect(
        isValidWaveformCacheKey('https://example.invalid/track.mp3'),
        isFalse,
      );
      expect(isValidWaveformCacheKey('A' * 32), isFalse);
      expect(isValidWaveformCacheKey('a' * 31), isFalse);
    });
  });

  group('decision', () {
    test('adopted EQ on Android with safe handoff uses spike only', () {
      final decision = decideJustAudioSpike(
        gate: _openGate,
        feature: JustAudioSpikeFeature.equalizer,
        platform: JustAudioSpikePlatform.android,
        eqProfile: _profile(),
        handoff: _safeHandoff,
      );
      expect(decision.route, JustAudioSpikeRoute.spikeEqualizer);
      expect(decision.reason, JustAudioSpikeReason.adoptedSpikeOnly);
    });

    test('EQ is Android-only, other platforms fall back honestly', () {
      for (final platform in [
        JustAudioSpikePlatform.ios,
        JustAudioSpikePlatform.tvos,
        JustAudioSpikePlatform.desktop,
        JustAudioSpikePlatform.unknown,
      ]) {
        final decision = decideJustAudioSpike(
          gate: _openGate,
          feature: JustAudioSpikeFeature.equalizer,
          platform: platform,
          eqProfile: _profile(),
          handoff: _safeHandoff,
        );
        expect(decision.route, JustAudioSpikeRoute.mediaKitFallback);
        expect(decision.reason, JustAudioSpikeReason.eqAndroidOnly);
      }
    });

    test('unsafe handoff never opens a second audible engine', () {
      for (final handoff in [
        const PlaybackHandoff(
          mediaKitState: MediaKitPlaybackState.playing,
          sameTrack: true,
          positionDeltaMs: 0,
        ),
        const PlaybackHandoff(
          mediaKitState: MediaKitPlaybackState.unknown,
          sameTrack: true,
          positionDeltaMs: 0,
        ),
        const PlaybackHandoff(
          mediaKitState: MediaKitPlaybackState.paused,
          sameTrack: false,
          positionDeltaMs: 0,
        ),
        const PlaybackHandoff(
          mediaKitState: MediaKitPlaybackState.stopped,
          sameTrack: true,
          positionDeltaMs: handoffMaxPositionDeltaMs + 1,
        ),
      ]) {
        final decision = decideJustAudioSpike(
          gate: _openGate,
          feature: JustAudioSpikeFeature.equalizer,
          platform: JustAudioSpikePlatform.android,
          eqProfile: _profile(),
          handoff: handoff,
        );
        expect(decision.reason, JustAudioSpikeReason.handoffUnsafe);
      }
      final missing = decideJustAudioSpike(
        gate: _openGate,
        feature: JustAudioSpikeFeature.equalizer,
        platform: JustAudioSpikePlatform.android,
        eqProfile: _profile(),
      );
      expect(missing.reason, JustAudioSpikeReason.handoffUnsafe);
    });

    test('missing profile falls back instead of inventing flat EQ', () {
      final decision = decideJustAudioSpike(
        gate: _openGate,
        feature: JustAudioSpikeFeature.equalizer,
        platform: JustAudioSpikePlatform.android,
        handoff: _safeHandoff,
      );
      expect(decision.reason, JustAudioSpikeReason.invalidEqProfile);
    });

    test('ephemeral waveform needs no persistence consent', () {
      final decision = decideJustAudioSpike(
        gate: _openGate,
        feature: JustAudioSpikeFeature.waveform,
        platform: JustAudioSpikePlatform.ios,
        waveform: _waveform(),
      );
      expect(decision.route, JustAudioSpikeRoute.spikeWaveform);
    });

    test('persisting a waveform is privacy-gated in order', () {
      JustAudioSpikeDecision persist({
        bool identityLoaded = true,
        bool incognito = false,
        bool persistOptedIn = true,
        String? key,
      }) => decideJustAudioSpike(
        gate: _openGate,
        feature: JustAudioSpikeFeature.waveform,
        platform: JustAudioSpikePlatform.android,
        identityLoaded: identityLoaded,
        incognito: incognito,
        persistOptedIn: persistOptedIn,
        persistRequested: true,
        waveform: _waveform(),
        waveformCacheKey: key ?? 'b' * 40,
      );
      expect(
        persist(identityLoaded: false).reason,
        JustAudioSpikeReason.identityNotLoaded,
      );
      expect(
        persist(incognito: true).reason,
        JustAudioSpikeReason.incognito,
      );
      expect(
        persist(persistOptedIn: false).reason,
        JustAudioSpikeReason.persistNotOptedIn,
      );
      expect(
        persist(key: 'song title').reason,
        JustAudioSpikeReason.invalidCacheKey,
      );
      expect(persist().route, JustAudioSpikeRoute.spikeWaveform);
    });

    test('missing waveform falls back, gate still wins over privacy', () {
      final missing = decideJustAudioSpike(
        gate: _openGate,
        feature: JustAudioSpikeFeature.waveform,
        platform: JustAudioSpikePlatform.android,
      );
      expect(missing.reason, JustAudioSpikeReason.invalidWaveform);
      final gated = decideJustAudioSpike(
        gate: const JustAudioAdoptionGate(),
        feature: JustAudioSpikeFeature.waveform,
        platform: JustAudioSpikePlatform.android,
        incognito: true,
        persistRequested: true,
        waveform: _waveform(),
      );
      expect(gated.reason, JustAudioSpikeReason.pinMissing);
    });
  });
}
