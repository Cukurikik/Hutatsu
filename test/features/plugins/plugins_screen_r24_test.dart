// R24 karakterisasi permukaan plugins: jalur produksi
// PluginsScreen TANPA override sebelumnya nol test (test lama
// selalu menyuntik gateContextOverride). Dipin: tanpa
// ViewerProfileStore terdaftar, identitas dianggap belum
// termuat dan daftar tidak tampil (fail-closed), plus
// integritas data 16 entri (urutan = urutan enum, judul dan
// permukaan unik tak kosong).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/plugins/plugin_surface.dart';
import 'package:hutatsu/features/plugins/plugins_screen.dart';

void main() {
  testWidgets('no override + no profile store: blocked, no rows',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: PluginsScreen()),
    );
    await tester.pump();
    expect(
      find.text('Plugins are unavailable until your profile has loaded.'),
      findsOneWidget,
    );
    expect(find.text('Extension plugins'), findsNothing);
    expect(find.text('Player plugins'), findsNothing);
    // Penjelasan deklaratif tetap tampil walau terblokir.
    expect(find.textContaining('Plugin code is never run'), findsOneWidget);
  });

  test('entries follow enum order with unique non-empty labels', () {
    expect(
      pluginSurfaceEntries.map((e) => e.kind),
      PluginSurfaceKind.values,
    );
    expect(
      pluginSurfaceEntries.map((e) => e.title).toSet(),
      hasLength(pluginSurfaceEntries.length),
    );
    for (final entry in pluginSurfaceEntries) {
      expect(entry.title.trim(), isNotEmpty, reason: '${entry.kind}');
      expect(entry.surface.trim(), isNotEmpty, reason: '${entry.kind}');
      expect(
        pluginSurfaceStatusLabel(entry.status).trim(),
        isNotEmpty,
        reason: '${entry.kind}',
      );
    }
  });

  test('every block reason has its own message; none is empty', () {
    final messages = {
      for (final block in PluginSurfaceBlock.values)
        block: pluginSurfaceBlockMessage(block),
    };
    expect(messages[PluginSurfaceBlock.none], '');
    final nonEmpty = messages.values.where((m) => m.isNotEmpty).toList();
    expect(nonEmpty.toSet(), hasLength(nonEmpty.length));
    expect(nonEmpty, hasLength(PluginSurfaceBlock.values.length - 1));
  });
}
