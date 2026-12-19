import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/extensions/managed_index_publish_policy.dart';

void main() {
  final now = DateTime.utc(2026, 12, 20, 5);
  final pin = 'a' * 64;
  final sha = 'b' * 64;

  ManagedIndexPublishConfig config({
    String origin = 'https://hutatsu-ext.workers.dev',
    String bucket = 'hutatsu-ext-packages',
    String kv = 'HUTATSU_EXT_INDEX',
    Set<String> secrets = managedIndexPublishSecretNames,
    String keyId = 'ext-index-2026',
    List<String>? pins,
  }) =>
      ManagedIndexPublishConfig(
        origin: origin,
        bucket: bucket,
        kvNamespace: kv,
        secretNames: secrets,
        keyId: keyId,
        publicPinsHex: pins ?? [pin],
      );

  ManagedIndexPublishEntry entry({
    ManagedIndexChannel channel = ManagedIndexChannel.official,
    String siteId = 'site-a',
    String version = '1.2.3',
    bool verified = true,
    DateTime? quarantineUntil,
  }) =>
      ManagedIndexPublishEntry(
        channel: channel,
        siteId: siteId,
        version: version,
        fileName: 'site-a.apk',
        sha256: sha,
        size: 1024,
        verified: verified,
        quarantineUntil: quarantineUntil,
      );

  ManagedIndexPublishManifest manifest({
    ManagedIndexChannel channel = ManagedIndexChannel.official,
    DateTime? generatedAt,
    List<ManagedIndexPublishEntry>? entries,
    String manifestSha256 = '',
  }) =>
      ManagedIndexPublishManifest(
        channel: channel,
        generatedAt: generatedAt ?? now,
        entries: entries ?? [entry(channel: channel)],
        manifestSha256: manifestSha256.isEmpty ? sha : manifestSha256,
      );

  ManagedIndexPublishPlan plan({
    bool gateOpen = true,
    ManagedIndexPublishConfig? cfg,
    ManagedIndexPublishManifest? mf,
    ManagedIndexPublishManifest? previous,
    ManagedIndexPublishMode mode = ManagedIndexPublishMode.execute,
    List<ManagedIndexPublishStep> steps = ManagedIndexPublishStep.values,
  }) =>
      planManagedIndexPublish(
        gateOpen: gateOpen,
        config: cfg ?? config(),
        manifest: mf ?? manifest(),
        now: now,
        previous: previous,
        mode: mode,
        steps: steps,
      );

  test('gate closed dry-run is bundled only, execute refused', () {
    final dry = plan(
      gateOpen: false,
      mode: ManagedIndexPublishMode.dryRun,
    );
    expect(dry.bundledOnly, isTrue);
    expect(dry.mayExecute, isFalse);
    final exec = plan(gateOpen: false);
    expect(exec.refusal, ManagedIndexPublishRefusal.gateClosedExecute);
  });

  test('no configuration registered by default', () {
    expect(managedIndexPublishDefaultConfig, isNull);
    final p = planManagedIndexPublish(
      gateOpen: true,
      config: managedIndexPublishDefaultConfig,
      manifest: manifest(),
      now: now,
    );
    expect(p.bundledOnly, isTrue);
  });

  test('admissible config and manifest may execute in fixed order', () {
    final p = plan();
    expect(p.refused, isFalse);
    expect(p.mayExecute, isTrue);
    expect(p.steps, ManagedIndexPublishStep.values);
  });

  test('custom domain, wildcard, IP and path origins refused', () {
    for (final origin in [
      'https://ext.example.com',
      'https://*.workers.dev',
      'https://127.0.0.1',
      'https://hutatsu-ext.workers.dev/index',
      'http://hutatsu-ext.workers.dev',
      'https://user@hutatsu-ext.workers.dev',
    ]) {
      expect(
        plan(cfg: config(origin: origin)).refusal,
        ManagedIndexPublishRefusal.badOrigin,
        reason: origin,
      );
    }
  });

  test('secret names are a closed allowlist, all required', () {
    expect(
      plan(cfg: config(secrets: {'CLOUDFLARE_API_TOKEN'})).refusal,
      ManagedIndexPublishRefusal.missingSecretName,
    );
    expect(
      plan(
        cfg: config(
          secrets: {...managedIndexPublishSecretNames, 'MY_SECRET'},
        ),
      ).refusal,
      ManagedIndexPublishRefusal.badSecretName,
    );
  });

  test('empty pin registry refuses an open gate', () {
    expect(
      plan(cfg: config(pins: const [])).refusal,
      ManagedIndexPublishRefusal.emptyPinRegistry,
    );
    expect(
      plan(cfg: config(pins: const ['xyz'])).refusal,
      ManagedIndexPublishRefusal.badPublicPin,
    );
  });

  test('bad bucket, kv namespace and key id refused', () {
    expect(
      plan(cfg: config(bucket: 'Bad_Bucket')).refusal,
      ManagedIndexPublishRefusal.badBucket,
    );
    expect(
      plan(cfg: config(kv: 'lower')).refusal,
      ManagedIndexPublishRefusal.badKvNamespace,
    );
    expect(
      plan(cfg: config(keyId: 'Key 1')).refusal,
      ManagedIndexPublishRefusal.badKeyId,
    );
  });

  test('empty, duplicate and blacklisted entries refused', () {
    expect(
      plan(mf: manifest(entries: const [])).refusal,
      ManagedIndexPublishRefusal.emptyManifest,
    );
    expect(
      plan(mf: manifest(entries: [entry(), entry()])).refusal,
      ManagedIndexPublishRefusal.duplicateSite,
    );
    expect(
      plan(mf: manifest(entries: [entry(siteId: 'myanimeku')])).refusal,
      ManagedIndexPublishRefusal.blacklistedSite,
    );
  });

  test('official quarantined and community unquarantined refused', () {
    expect(
      plan(
        mf: manifest(
          entries: [
            entry(quarantineUntil: now.add(const Duration(days: 30))),
          ],
        ),
      ).refusal,
      ManagedIndexPublishRefusal.officialQuarantined,
    );
    final community = manifest(
      channel: ManagedIndexChannel.community,
      entries: [
        entry(
          channel: ManagedIndexChannel.community,
          verified: false,
          quarantineUntil: now.add(const Duration(days: 1)),
        ),
      ],
    );
    expect(
      plan(mf: community).refusal,
      ManagedIndexPublishRefusal.communityNotQuarantined,
    );
    final okCommunity = manifest(
      channel: ManagedIndexChannel.community,
      entries: [
        entry(
          channel: ManagedIndexChannel.community,
          verified: false,
          quarantineUntil: now.add(const Duration(days: 14)),
        ),
      ],
    );
    expect(plan(mf: okCommunity).refused, isFalse);
  });

  test('channel mismatch refused', () {
    expect(
      plan(
        mf: manifest(
          entries: [
            entry(
              channel: ManagedIndexChannel.community,
              verified: false,
              quarantineUntil: now.add(const Duration(days: 14)),
            ),
          ],
        ),
      ).refusal,
      ManagedIndexPublishRefusal.channelMismatch,
    );
  });

  test('future and stale manifests refused', () {
    expect(
      plan(
        mf: manifest(generatedAt: now.add(const Duration(hours: 1))),
      ).refusal,
      ManagedIndexPublishRefusal.generatedAtFuture,
    );
    expect(
      plan(
        mf: manifest(
          generatedAt: now.subtract(const Duration(days: 31)),
        ),
      ).refusal,
      ManagedIndexPublishRefusal.generatedAtStale,
    );
  });

  test('publish must be monotonic and never downgrade a version', () {
    final previous = manifest(
      generatedAt: now.subtract(const Duration(days: 1)),
      entries: [entry(version: '2.0.0')],
    );
    expect(
      plan(mf: manifest(), previous: previous).refusal,
      ManagedIndexPublishRefusal.versionDowngrade,
    );
    final sameTime = manifest(
      generatedAt: now.subtract(const Duration(days: 1)),
    );
    expect(
      plan(mf: sameTime, previous: previous).refusal,
      ManagedIndexPublishRefusal.notMonotonic,
    );
    final newer = manifest(entries: [entry(version: '2.0.1')]);
    expect(plan(mf: newer, previous: previous).refused, isFalse);
  });

  test('step order is fixed: index after packages, KV after index', () {
    final reordered = [
      ManagedIndexPublishStep.validate,
      ManagedIndexPublishStep.uploadIndex,
      ManagedIndexPublishStep.uploadPackages,
      ManagedIndexPublishStep.invalidateKv,
      ManagedIndexPublishStep.verifyFetch,
    ];
    expect(
      plan(steps: reordered).refusal,
      ManagedIndexPublishRefusal.badStepOrder,
    );
    expect(
      plan(steps: const [ManagedIndexPublishStep.validate]).refusal,
      ManagedIndexPublishRefusal.badStepOrder,
    );
  });

  test('republish falls due before hard expiry', () {
    final window = managedIndexRepublishWindow(now);
    expect(window.expiresAt, now.add(const Duration(days: 30)));
    expect(window.republishDueAt, now.add(const Duration(days: 23)));
    expect(managedIndexRepublishDue(now, now), isFalse);
    expect(
      managedIndexRepublishDue(
        now,
        now.add(const Duration(days: 23)),
      ),
      isTrue,
    );
  });

  test('rollback needs exact previous hash and a reason', () {
    final current = manifest();
    final target = manifest(manifestSha256: 'c' * 64);
    expect(
      checkManagedIndexRollback(
        current: current,
        target: target,
        targetSha256: 'c' * 64,
        reason: 'index rusak',
      ),
      isNull,
    );
    expect(
      checkManagedIndexRollback(
        current: current,
        target: target,
        targetSha256: sha,
        reason: 'index rusak',
      ),
      ManagedIndexPublishRefusal.rollbackHashMismatch,
    );
    expect(
      checkManagedIndexRollback(
        current: current,
        target: target,
        targetSha256: 'c' * 64,
        reason: '  ',
      ),
      ManagedIndexPublishRefusal.rollbackNoReason,
    );
  });

  test('rollback cannot promote community into official', () {
    final current = manifest();
    final target = manifest(
      channel: ManagedIndexChannel.community,
      manifestSha256: 'c' * 64,
      entries: [
        entry(
          channel: ManagedIndexChannel.community,
          verified: false,
          quarantineUntil: now.add(const Duration(days: 14)),
        ),
      ],
    );
    expect(
      checkManagedIndexRollback(
        current: current,
        target: target,
        targetSha256: 'c' * 64,
        reason: 'promosi',
      ),
      ManagedIndexPublishRefusal.rollbackPromotesCommunity,
    );
  });
}
