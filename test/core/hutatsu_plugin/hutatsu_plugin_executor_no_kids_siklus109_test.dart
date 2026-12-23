import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

// Siklus109 RB6: seam executor plugin tidak lagi
// memblokir operasi hanya karena konteks isKids
// (lanjutan seam metadata siklus108). Identity/
// incognito/adultToggle18 fail-closed tetap utuh.
// Residual jujur: gate fondasi register + seam
// sync/install/reader masih residual stack.
void main() {
  HutatsuPluginGateContext ctx({
    bool identityLoaded = true,
    bool isKids = false,
    bool isIncognito = false,
    bool adultToggle18 = false,
  }) =>
      HutatsuPluginGateContext(
        identityLoaded: identityLoaded,
        isKids: isKids,
        isIncognito: isIncognito,
        adultToggle18: adultToggle18,
        currentAppVersion: '2.3.7',
        approvedCapabilities: const {
          HutatsuPluginCapability.networkFetch,
        },
      );

  HutatsuPluginExecutor executor(
    Future<List<int>> Function(Uri) fetch, {
    bool nsfw = false,
  }) {
    final spec = hutatsuPluginParseOperations(
      {
        'search': {
          'url': 'https://api.example.com/search?q={query}',
          'items': 'results',
          'fields': {'id': 'slug', 'title': 'name'},
        },
      },
      const [
        HutatsuPluginCapability.searchProvide,
        HutatsuPluginCapability.networkFetch,
      ],
    )!;
    return HutatsuPluginExecutor(
      plan: HutatsuPluginDeclarativePlan(
        pluginId: 'contoh.ekstensi',
        version: '1.2.3',
        kind: HutatsuPluginKind.extension,
        hooks: const {
          HutatsuPluginCapability.searchProvide,
          HutatsuPluginCapability.networkFetch,
        },
        capabilities: const {
          HutatsuPluginCapability.searchProvide,
          HutatsuPluginCapability.networkFetch,
        },
        provides: const {},
        operations: spec,
        nsfw: nsfw,
      ),
      fetch: fetch,
    );
  }

  test('executor isKids jalan, fondasi utuh', () async {
    var fetchCount = 0;
    Future<List<int>> fetch(Uri uri) async {
      fetchCount++;
      return utf8.encode(
        jsonEncode({
          'results': [
            {'slug': 'satu', 'name': 'Judul Satu'},
          ],
        }),
      );
    }

    final exec = executor(fetch);
    addTearDown(exec.dispose);
    final kids = await exec.search(ctx(isKids: true), query: 'x');
    expect(kids.isOk, isTrue, reason: kids.message);
    expect(kids.value, hasLength(1));
    expect(fetchCount, 1);
    expect(
      (await exec.search(
        ctx(isKids: true, isIncognito: true),
        query: 'x',
      ))
          .decision,
      HutatsuPluginExecutorDecision.incognito,
    );
    expect(
      (await exec.search(
        ctx(isKids: true, identityLoaded: false),
        query: 'x',
      ))
          .decision,
      HutatsuPluginExecutorDecision.identityNotLoaded,
    );
    expect(fetchCount, 1);

    final nsfwExec = executor(fetch, nsfw: true);
    addTearDown(nsfwExec.dispose);
    expect(
      (await nsfwExec.search(ctx(isKids: true), query: 'x'))
          .decision,
      HutatsuPluginExecutorDecision.nsfwNeedsAdultToggle,
    );
    expect(fetchCount, 1);
  });
}
