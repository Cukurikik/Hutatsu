import '../models/video_source.dart';
import 'dart_cast_adapter.dart';

/// Wiring between the declarative Plugin Cast planner surface and the
/// pure-Dart `dart_cast` host adapter ([DartCastAdapter]).
///
/// The plugin side only ever declares target *profiles* (protocol,
/// container/subtitle allowlists, resolution/fps/bitrate caps, HDR).
/// A profile deliberately has NO address, host, URL, or credential
/// field: discovery, session, and transport stay host-owned and run
/// through the adapter seam, and the native cast controller stays the
/// working default next to this path.
///
/// Safety contract (fail-closed): identity not loaded -> incognito
/// -> explicit cast consent missing -> NSFW plugin without the 18+
/// toggle -> NSFW media without the 18+ toggle. The planner seam
/// carries no age gate of its own (siklus114): a child-profile
/// context is refused by the adapter foundation gate before
/// discovery, session, or transport is touched, and the planner
/// maps that verdict and tears down. A gate refusal also tears
/// down any live session and forgets discovered targets, so a
/// profile that becomes gated (or loses consent) mid-session
/// cannot keep control of a target. Discovery never auto-connects: a
/// session only starts from an explicit [startSession] naming a
/// target the planner's own discovery matched to a declared profile.
/// Adult titles/posters never reach the target (the adapter scrubs
/// them even with the toggle on), and result objects / [logSummary]
/// strings never contain titles, URLs, device labels, addresses, or
/// device ids. Unknown discovery is reported as unknown, never as
/// available or empty.

/// Why a planner call did not proceed. Honest reasons, never carrying
/// media or device details.
enum CastPluginBlock {
  identityNotLoaded,
  incognito,
  consentMissing,
  pluginNsfwNeedsAdultToggle,
  nsfwNeedsAdultToggle,
  profileInvalid,
  busy,
  discoveryUnknown,
  discoveryUnavailable,
  targetNotDiscovered,
  containerUnsupported,
  capabilityExceeded,
  adapterBlocked,
}

/// Honest planner status for labels. [sessionActive] is only reached
/// after the adapter confirmed a load; discovery alone never claims a
/// session, and unknown discovery never claims availability.
enum CastPluginStatus {
  idle,
  blocked,
  discoveryUnknown,
  noTargets,
  targetsFound,
  sessionActive,
  sessionFailed,
}

extension CastPluginStatusLabel on CastPluginStatus {
  /// User-facing label, honest about what is actually known.
  String get label => switch (this) {
    CastPluginStatus.idle => 'Cast belum dicari',
    CastPluginStatus.blocked => 'Cast tidak tersedia untuk profil ini',
    CastPluginStatus.discoveryUnknown =>
      'Status perangkat cast tidak diketahui',
    CastPluginStatus.noTargets => 'Tidak ada perangkat cast ditemukan',
    CastPluginStatus.targetsFound => 'Perangkat cast ditemukan',
    CastPluginStatus.sessionActive => 'Cast aktif',
    CastPluginStatus.sessionFailed => 'Cast gagal dimulai',
  };
}

/// One declarative cast target profile from a verified plugin plan.
/// No address/host/URL/credential field exists by design.
class CastPluginTargetProfile {
  const CastPluginTargetProfile({
    required this.id,
    required this.protocol,
    required this.containers,
    this.subtitleFormats = const {'vtt', 'srt'},
    this.maxWidth,
    this.maxHeight,
    this.maxFps,
    this.maxBitrateKbps,
    this.hdr = false,
  });

  /// Identifier declared by the plugin plan (not a device id).
  final String id;
  final DartCastProtocol protocol;

  /// Allowlisted containers; only hls/mp4 can ever be valid.
  final Set<SourceContainer> containers;

  /// Allowlisted subtitle formats; only vtt/srt can ever be valid.
  final Set<String> subtitleFormats;
  final int? maxWidth;
  final int? maxHeight;
  final int? maxFps;
  final int? maxBitrateKbps;
  final bool hdr;
}

/// Host-known media facts for capability checks. A null fact is
/// unknown: it never proves a capability, it only leaves
/// `capabilityProven` false.
class CastPluginMediaFacts {
  const CastPluginMediaFacts({
    this.width,
    this.height,
    this.fps,
    this.bitrateKbps,
    this.isHdr,
  });

  final int? width;
  final int? height;
  final int? fps;
  final int? bitrateKbps;
  final bool? isHdr;
}

/// A discovered target matched to at least one declared profile.
class CastPluginMatchedTarget {
  const CastPluginMatchedTarget({
    required this.target,
    required this.profileIds,
  });

  final DartCastTarget target;

  /// Declared profiles whose protocol matches this target.
  final List<String> profileIds;
}

class CastPluginDiscoveryResult {
  const CastPluginDiscoveryResult({
    required this.status,
    this.matched = const [],
    this.unmatchedCount = 0,
    this.block,
    this.adapterBlock,
  });

  final DartCastDiscoveryStatus status;
  final List<CastPluginMatchedTarget> matched;

  /// Discovered targets whose protocol no profile declared. Counted
  /// honestly, never offered as castable.
  final int unmatchedCount;
  final CastPluginBlock? block;
  final DartCastBlock? adapterBlock;

  String get statusLabel => switch (status) {
    DartCastDiscoveryStatus.found =>
      matched.isEmpty
          ? 'Perangkat ditemukan, tidak ada yang cocok dengan profil'
          : CastPluginStatus.targetsFound.label,
    DartCastDiscoveryStatus.noneFound => CastPluginStatus.noTargets.label,
    DartCastDiscoveryStatus.unknown =>
      CastPluginStatus.discoveryUnknown.label,
    DartCastDiscoveryStatus.blocked => CastPluginStatus.blocked.label,
  };

  String get logSummary =>
      'cast_plugin discovery status=${status.name} '
      'matched=${matched.length} unmatched=$unmatchedCount'
      '${block == null ? '' : ' block=${block!.name}'}'
      '${adapterBlock == null ? '' : ' adapterBlock=${adapterBlock!.name}'}';
}

class CastPluginSessionResult {
  const CastPluginSessionResult({
    required this.ok,
    this.block,
    this.adapterBlock,
    this.protocol,
    this.profileId,
    this.capabilityProven = false,
    this.droppedSubtitleCount = 0,
  });

  final bool ok;
  final CastPluginBlock? block;
  final DartCastBlock? adapterBlock;
  final DartCastProtocol? protocol;

  /// Declared profile the session was planned against (not a device).
  final String? profileId;

  /// True only when every declared cap was checked against a known
  /// host fact. Unknown facts leave this false, never claimed proven.
  final bool capabilityProven;
  final int droppedSubtitleCount;

  String get statusLabel =>
      ok ? CastPluginStatus.sessionActive.label : 'Cast gagal dimulai';

  String get logSummary =>
      'cast_plugin session ok=$ok'
      '${protocol == null ? '' : ' protocol=${protocol!.name}'}'
      ' capabilityProven=$capabilityProven'
      ' droppedSubtitles=$droppedSubtitleCount'
      '${block == null ? '' : ' block=${block!.name}'}'
      '${adapterBlock == null ? '' : ' adapterBlock=${adapterBlock!.name}'}';
}

class DartCastPluginPlanner {
  DartCastPluginPlanner({required DartCastAdapter adapter})
    : _adapter = adapter;

  static const int maxProfiles = 8;

  final DartCastAdapter _adapter;

  /// Targets from the planner's last successful discovery, by device
  /// id, with the declared profiles that matched their protocol.
  final Map<String, List<CastPluginTargetProfile>> _matched = {};
  CastPluginStatus _status = CastPluginStatus.idle;
  String? _activeProfileId;
  DartCastProtocol? _activeProtocol;
  bool _busy = false;

  /// Bumped on disconnect/dispose/gate teardown so an in-flight call
  /// that finishes late cannot resurrect a torn-down session.
  int _generation = 0;

  CastPluginStatus get status => _status;
  String get statusLabel => _status.label;
  String? get activeProfileId => _activeProfileId;
  DartCastProtocol? get activeProtocol => _activeProtocol;

  /// Seam gate order: identity, incognito, consent, adult toggle.
  /// Age refusal lives in the adapter foundation gate only.
  /// [mediaIsNsfw] is the only media fact read before the gate,
  /// because the gate needs it.
  CastPluginBlock? _gate(
    DartCastGateContext context, {
    required bool consentApproved,
    required bool pluginIsNsfw,
    required bool mediaIsNsfw,
  }) {
    if (!context.identityLoaded) return CastPluginBlock.identityNotLoaded;
    if (context.isIncognito) return CastPluginBlock.incognito;
    if (!consentApproved) return CastPluginBlock.consentMissing;
    if (pluginIsNsfw && !context.adultToggle18) {
      return CastPluginBlock.pluginNsfwNeedsAdultToggle;
    }
    if (mediaIsNsfw && !context.adultToggle18) {
      return CastPluginBlock.nsfwNeedsAdultToggle;
    }
    return null;
  }

  /// Map an adapter foundation gate verdict to the planner block
  /// of the same name; other adapter blocks stay adapterBlocked.
  CastPluginBlock? _adapterGateBlock(DartCastBlock? block) =>
      switch (block) {
        DartCastBlock.identityNotLoaded =>
          CastPluginBlock.identityNotLoaded,
        DartCastBlock.incognito => CastPluginBlock.incognito,
        _ => null,
      };

  bool _profilesValid(List<CastPluginTargetProfile> profiles) {
    if (profiles.isEmpty || profiles.length > maxProfiles) return false;
    final ids = <String>{};
    final idPattern = RegExp(r'^[a-z][a-z0-9_-]{0,63}$');
    for (final profile in profiles) {
      if (!idPattern.hasMatch(profile.id)) return false;
      if (!ids.add(profile.id)) return false;
      if (profile.containers.isEmpty) return false;
      for (final container in profile.containers) {
        if (container != SourceContainer.hls &&
            container != SourceContainer.mp4) {
          return false;
        }
      }
      for (final format in profile.subtitleFormats) {
        if (format != 'vtt' && format != 'srt') return false;
      }
      if (!_capValid(profile.maxWidth, 7680) ||
          !_capValid(profile.maxHeight, 4320) ||
          !_capValid(profile.maxFps, 240) ||
          !_capValid(profile.maxBitrateKbps, 200000)) {
        return false;
      }
    }
    return true;
  }

  bool _capValid(int? cap, int ceiling) =>
      cap == null || (cap > 0 && cap <= ceiling);

  /// Fail-closed teardown: forget targets, drop any live session.
  Future<void> _teardown() async {
    _generation++;
    _matched.clear();
    _activeProfileId = null;
    _activeProtocol = null;
    await _adapter.disconnect();
  }

  /// Bounded discovery through the adapter, matched against the
  /// declared [profiles]. Never connects to anything.
  Future<CastPluginDiscoveryResult> discover(
    DartCastGateContext context, {
    required List<CastPluginTargetProfile> profiles,
    required bool consentApproved,
    bool pluginIsNsfw = false,
    bool mediaIsNsfw = false,
    Duration timeout = const Duration(seconds: 10),
  }) async {
    final block = _gate(
      context,
      consentApproved: consentApproved,
      pluginIsNsfw: pluginIsNsfw,
      mediaIsNsfw: mediaIsNsfw,
    );
    if (block != null) {
      await _teardown();
      _status = CastPluginStatus.blocked;
      return CastPluginDiscoveryResult(
        status: DartCastDiscoveryStatus.blocked,
        block: block,
      );
    }
    if (!_profilesValid(profiles)) {
      _matched.clear();
      _status = CastPluginStatus.blocked;
      return const CastPluginDiscoveryResult(
        status: DartCastDiscoveryStatus.blocked,
        block: CastPluginBlock.profileInvalid,
      );
    }
    if (_busy) {
      return const CastPluginDiscoveryResult(
        status: DartCastDiscoveryStatus.blocked,
        block: CastPluginBlock.busy,
      );
    }
    _busy = true;
    final generation = _generation;
    try {
      final result = await _adapter.discover(
        context,
        protocols: profiles.map((p) => p.protocol).toSet(),
        timeout: timeout,
        mediaIsNsfw: mediaIsNsfw,
      );
      if (generation != _generation) {
        return const CastPluginDiscoveryResult(
          status: DartCastDiscoveryStatus.blocked,
          block: CastPluginBlock.adapterBlocked,
          adapterBlock: DartCastBlock.disposed,
        );
      }
      final gateBlock = _adapterGateBlock(result.block);
      if (gateBlock != null) {
        await _teardown();
        _status = CastPluginStatus.blocked;
        return CastPluginDiscoveryResult(
          status: DartCastDiscoveryStatus.blocked,
          block: gateBlock,
          adapterBlock: result.block,
        );
      }
      // A fresh discovery replaces the matched set wholesale: targets
      // from an older scan are stale and must not stay castable.
      _matched.clear();
      if (result.status != DartCastDiscoveryStatus.found) {
        _status = _activeProfileId != null
            ? CastPluginStatus.sessionActive
            : switch (result.status) {
          DartCastDiscoveryStatus.noneFound => CastPluginStatus.noTargets,
                DartCastDiscoveryStatus.unknown =>
                  CastPluginStatus.discoveryUnknown,
                _ => CastPluginStatus.blocked,
              };
        return CastPluginDiscoveryResult(
          status: result.status,
          block: switch (result.status) {
            DartCastDiscoveryStatus.unknown =>
              CastPluginBlock.discoveryUnknown,
            DartCastDiscoveryStatus.noneFound =>
              CastPluginBlock.discoveryUnavailable,
            _ => CastPluginBlock.adapterBlocked,
          },
          adapterBlock: result.block,
        );
      }
      final matched = <CastPluginMatchedTarget>[];
      var unmatched = 0;
      for (final target in result.targets) {
        final candidates = [
          for (final profile in profiles)
            if (profile.protocol == target.protocol) profile,
        ];
        if (candidates.isEmpty) {
          unmatched++;
          continue;
        }
        _matched[target.id] = candidates;
        matched.add(
          CastPluginMatchedTarget(
            target: target,
            profileIds: List.unmodifiable(candidates.map((p) => p.id)),
          ),
        );
      }
      _status = _activeProfileId != null
          ? CastPluginStatus.sessionActive
          : (matched.isEmpty
                ? CastPluginStatus.noTargets
                : CastPluginStatus.targetsFound);
      return CastPluginDiscoveryResult(
        status: result.status,
        matched: List.unmodifiable(matched),
        unmatchedCount: unmatched,
      );
    } finally {
      _busy = false;
    }
  }

  /// Explicitly starts a session on [targetId], which must come from
  /// this planner's last matched discovery. Capability caps are
  /// enforced before the adapter is asked to connect; unknown facts
  /// leave `capabilityProven` false instead of claiming a fit.
  Future<CastPluginSessionResult> startSession(
    DartCastGateContext context, {
    required String targetId,
    required DartCastMediaRequest media,
    required bool consentApproved,
    bool pluginIsNsfw = false,
    CastPluginMediaFacts facts = const CastPluginMediaFacts(),
  }) async {
    final block = _gate(
      context,
      consentApproved: consentApproved,
      pluginIsNsfw: pluginIsNsfw,
      mediaIsNsfw: media.isNsfw,
    );
    if (block != null) {
      await _teardown();
      _status = CastPluginStatus.blocked;
      return CastPluginSessionResult(ok: false, block: block);
    }
    final candidates = _matched[targetId];
    if (candidates == null) {
      return const CastPluginSessionResult(
        ok: false,
        block: CastPluginBlock.targetNotDiscovered,
      );
    }
    if (_busy) {
      return const CastPluginSessionResult(
        ok: false,
        block: CastPluginBlock.busy,
      );
    }
    // Container fit first: an unknown container is inferred from the
    // URL shape exactly like the adapter, but never counts as proven.
    final inferred = media.container == SourceContainer.unknown
        ? ((Uri.tryParse(media.url)?.path ?? '').contains('.m3u8')
              ? SourceContainer.hls
              : SourceContainer.mp4)
        : media.container;
    final containerFit = [
      for (final profile in candidates)
        if (profile.containers.contains(inferred)) profile,
    ];
    if (containerFit.isEmpty) {
      return const CastPluginSessionResult(
        ok: false,
        block: CastPluginBlock.containerUnsupported,
      );
    }
    CastPluginTargetProfile? chosen;
    var chosenProven = false;
    for (final profile in containerFit) {
      if (_exceeds(profile, facts)) continue;
      final proven =
          media.container != SourceContainer.unknown &&
          _proven(profile, facts);
      // Prefer a proven fit over an unproven one.
      if (chosen == null || (proven && !chosenProven)) {
        chosen = profile;
        chosenProven = proven;
      }
      if (chosenProven) break;
    }
    if (chosen == null) {
      return const CastPluginSessionResult(
        ok: false,
        block: CastPluginBlock.capabilityExceeded,
      );
    }
    final profile = chosen;
    // Subtitles are filtered to the declared allowlist before the
    // adapter sees them; the adapter still drops anything dirty.
    var plannerDropped = 0;
    final subtitles = <DartCastSubtitleRequest>[];
    for (final subtitle in media.subtitles) {
      final format = _subtitleFormat(subtitle);
      if (format == null || !profile.subtitleFormats.contains(format)) {
        plannerDropped++;
      } else {
        subtitles.add(subtitle);
      }
    }
    _busy = true;
    final generation = _generation;
    try {
      final result = await _adapter.load(
        context,
        targetId: targetId,
        media: DartCastMediaRequest(
          url: media.url,
          container: media.container,
          title: media.title,
          posterUrl: media.posterUrl,
          subtitles: subtitles,
          startAt: media.startAt,
          duration: media.duration,
          isNsfw: media.isNsfw,
        ),
      );
      if (generation != _generation) {
        return const CastPluginSessionResult(
          ok: false,
          block: CastPluginBlock.adapterBlocked,
          adapterBlock: DartCastBlock.disposed,
        );
      }
      final gateBlock = _adapterGateBlock(result.block);
      if (gateBlock != null) {
        await _teardown();
        _status = CastPluginStatus.blocked;
        return CastPluginSessionResult(
          ok: false,
          block: gateBlock,
          adapterBlock: result.block,
          protocol: result.protocol,
          profileId: profile.id,
          droppedSubtitleCount:
              plannerDropped + result.droppedSubtitleCount,
        );
      }
      if (result.ok) {
        _status = CastPluginStatus.sessionActive;
        _activeProfileId = profile.id;
        _activeProtocol = result.protocol;
      } else {
        _status = CastPluginStatus.sessionFailed;
        _activeProfileId = null;
        _activeProtocol = null;
      }
      return CastPluginSessionResult(
        ok: result.ok,
        block: result.ok ? null : CastPluginBlock.adapterBlocked,
        adapterBlock: result.block,
        protocol: result.protocol,
        profileId: profile.id,
        capabilityProven: chosenProven,
        droppedSubtitleCount: plannerDropped + result.droppedSubtitleCount,
      );
    } finally {
      _busy = false;
    }
  }

  bool _exceeds(CastPluginTargetProfile profile, CastPluginMediaFacts facts) {
    bool over(int? fact, int? cap) =>
        fact != null && fact > 0 && cap != null && fact > cap;
    if (over(facts.width, profile.maxWidth)) return true;
    if (over(facts.height, profile.maxHeight)) return true;
    if (over(facts.fps, profile.maxFps)) return true;
    if (over(facts.bitrateKbps, profile.maxBitrateKbps)) return true;
    if (facts.isHdr == true && !profile.hdr) return true;
    return false;
  }

  bool _proven(CastPluginTargetProfile profile, CastPluginMediaFacts facts) {
    bool known(int? fact, int? cap) =>
        cap == null || (fact != null && fact > 0);
    if (!known(facts.width, profile.maxWidth)) return false;
    if (!known(facts.height, profile.maxHeight)) return false;
    if (!known(facts.fps, profile.maxFps)) return false;
    if (!known(facts.bitrateKbps, profile.maxBitrateKbps)) return false;
    // Without HDR support, only a known non-HDR fact proves the fit.
    if (!profile.hdr && facts.isHdr != false) return false;
    return true;
  }

  String? _subtitleFormat(DartCastSubtitleRequest subtitle) {
    final declared = subtitle.format?.toLowerCase();
    if (declared != null && declared.isNotEmpty) return declared;
    final path = (Uri.tryParse(subtitle.url)?.path ?? '').toLowerCase();
    if (path.endsWith('.vtt')) return 'vtt';
    if (path.endsWith('.srt')) return 'srt';
    return null;
  }

  Future<CastPluginBlock?> play(
    DartCastGateContext context, {
    required bool consentApproved,
    bool pluginIsNsfw = false,
  }) => _transport(
    context,
    consentApproved: consentApproved,
    pluginIsNsfw: pluginIsNsfw,
    action: () => _adapter.play(context),
  );

  Future<CastPluginBlock?> pause(
    DartCastGateContext context, {
    required bool consentApproved,
    bool pluginIsNsfw = false,
  }) => _transport(
    context,
    consentApproved: consentApproved,
    pluginIsNsfw: pluginIsNsfw,
    action: () => _adapter.pause(context),
  );

  Future<CastPluginBlock?> stop(
    DartCastGateContext context, {
    required bool consentApproved,
    bool pluginIsNsfw = false,
  }) => _transport(
    context,
    consentApproved: consentApproved,
    pluginIsNsfw: pluginIsNsfw,
    action: () => _adapter.stop(context),
  );

  Future<CastPluginBlock?> seek(
    DartCastGateContext context,
    Duration position, {
    required bool consentApproved,
    bool pluginIsNsfw = false,
  }) => _transport(
    context,
    consentApproved: consentApproved,
    pluginIsNsfw: pluginIsNsfw,
    action: () => _adapter.seek(context, position),
  );

  /// Transport is gated like discovery/session. A gate refusal (or
  /// revoked consent) tears the session down instead of leaving the
  /// target under control of a profile that may no longer cast.
  Future<CastPluginBlock?> _transport(
    DartCastGateContext context, {
    required bool consentApproved,
    required bool pluginIsNsfw,
    required Future<DartCastBlock?> Function() action,
  }) async {
    final block = _gate(
      context,
      consentApproved: consentApproved,
      pluginIsNsfw: pluginIsNsfw,
      mediaIsNsfw: false,
    );
    if (block != null) {
      await _teardown();
      _status = CastPluginStatus.blocked;
      return block;
    }
    final adapterBlock = await action();
    if (adapterBlock != null) {
      final gateBlock = _adapterGateBlock(adapterBlock);
      if (gateBlock != null) {
        await _teardown();
        _status = CastPluginStatus.blocked;
        return gateBlock;
      }
      return CastPluginBlock.adapterBlocked;
    }
    return null;
  }

  /// Always allowed, even from a gated profile: tearing a session
  /// down must never be blocked. Discovered targets stay matched so
  /// the user can explicitly reconnect without a new scan.
  Future<void> disconnect() async {
    _generation++;
    _activeProfileId = null;
    _activeProtocol = null;
    if (_status == CastPluginStatus.sessionActive) {
      _status = _matched.isEmpty
          ? CastPluginStatus.idle
          : CastPluginStatus.targetsFound;
    }
    await _adapter.disconnect();
  }

  Future<void> dispose() async {
    _generation++;
    _matched.clear();
    _activeProfileId = null;
    _activeProtocol = null;
    _status = CastPluginStatus.idle;
    await _adapter.dispose();
  }
}
