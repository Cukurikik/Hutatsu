/// Transport HTTP produksi untuk fetch index R2.
///
/// GET tanpa kredensial/cookie, tanpa mengikuti redirect:
/// 3xx dikembalikan apa adanya agar rantai fetch
/// memperlakukannya sebagai kegagalan kandidat, bukan
/// diam-diam pindah ke host lain (termasuk host
/// blacklist/privat). Body diteruskan sebagai aliran
/// agar cap 2 MiB ditegakkan selama membaca.
///
/// Client wajib disuntikkan pemanggil (mis. client
/// bersama dari DI) karena body aliran hidup sesudah
/// transport kembali; kepemilikan/penutupan client
/// tetap di pemanggil.
library;

import 'package:http/http.dart' as http;

import 'hutatsu_plugin_index_fetch.dart';

HutatsuPluginIndexTransport hutatsuPluginIndexHttpTransport(
  http.Client client,
) {
  return (url, headers) async {
    final request = http.Request('GET', url)
      ..followRedirects = false
      ..headers.addAll(headers);
    final streamed = await client.send(request);
    return HutatsuPluginIndexHttpResponse(
      statusCode: streamed.statusCode,
      headers: streamed.headers,
      body: streamed.stream,
    );
  };
}
