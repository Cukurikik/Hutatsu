import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/provider/provider_manager.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Runtime proof for the EXT providers tailwind/toroflix against the
/// real APP host (js_bootstrap.dart): fetch resolves to an object
/// whose `text` is a FUNCTION returning a Promise and whose `body`
/// is a string. If getPage returned the function instead of the
/// HTML string, cardsFrom would parse nothing and popular() would
/// come back empty. Fixture JS copies are kept in sync with EXT by
/// tool/check_ext_fixture_sync.py.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const html = '<html><body>'
      '<article class="TPost"><a href="/anime/judul-uji/">'
      '<img src="/cover.jpg"><h3>Judul Uji</h3></a></article>'
      '</body></html>';

  for (final id in ['tailwind', 'toroflix']) {
    test('$id getPage returns HTML string via res.text()', () async {
      final js = File('test/fixtures/providers/$id.js').readAsStringSync();
      final dio = Dio()..httpClientAdapter = _HtmlAdapter(html);
      final manager = ProviderManager(dio: dio);
      addTearDown(manager.disposeAll);
      await manager.load(sourceId: SourceId(id), jsSource: js);
      final provider = manager.get(EntityId(id));
      expect(provider, isNotNull);
      final items = await provider!.popular();
      expect(items, hasLength(1));
      expect(items.single.title, 'Judul Uji');
    });
  }
}

class _HtmlAdapter implements HttpClientAdapter {
  _HtmlAdapter(this.html);
  final String html;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async =>
      ResponseBody.fromString(
        html,
        200,
        headers: {
          Headers.contentTypeHeader: ['text/html'],
        },
      );

  @override
  void close({bool force = false}) {}
}
