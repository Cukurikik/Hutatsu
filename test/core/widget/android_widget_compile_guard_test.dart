import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/widget/home_widget_pin_service.dart';
import 'package:hutatsu/core/widget/home_widget_transport.dart';

/// Static compile-prep guard for the Android Continue widget.
///
/// The merge box compiles Glance/WorkManager/home_widget native
/// code on a machine with an Android SDK; boxes without one can
/// still prove the cross-file contract that compile depends on:
/// manifest receivers, Kotlin provider classes, Dart allowlist
/// names, widget-info XML, layouts and every `R.*`/resource
/// reference must agree. A rename on any one side fails here
/// instead of at merge-time `compileDebugKotlin`/aapt.
void main() {
  String read(String path) => File(path).readAsStringSync();

  final manifest = read('android/app/src/main/AndroidManifest.xml');
  final kotlin = read(
    'android/app/src/main/kotlin/com/hutatsu/app/ContinueWidget.kt',
  );
  final gradle = read('android/app/build.gradle.kts');
  final pubspec = read('pubspec.yaml');

  const providers = {
    'ContinueWidgetWide': 'widget_continue_wide_info',
    'ContinueWidgetSmall': 'widget_continue_small_info',
  };

  test('manifest receivers match Kotlin providers and Dart names', () {
    expect(gradle, contains('namespace = "com.hutatsu.app"'));
    expect(gradle, contains('applicationId = "com.hutatsu.app"'));
    for (final entry in providers.entries) {
      final simple = entry.key;
      // Receiver declared, not exported, with its widget-info XML.
      final receiver = RegExp(
        '<receiver android:name="\\.$simple" android:exported="false"'
        r'[\s\S]*?</receiver>',
      ).firstMatch(manifest);
      expect(receiver, isNotNull, reason: 'receiver .$simple');
      expect(
        receiver!.group(0),
        contains('android.appwidget.action.APPWIDGET_UPDATE'),
      );
      expect(
        receiver.group(0),
        contains('@xml/${entry.value}'),
      );
      // Kotlin class exists and refreshes through the shared object.
      expect(kotlin, contains('class $simple : AppWidgetProvider()'));
      expect(kotlin, contains('$simple::class.java'));
      // Dart allowlists use the same fully qualified name.
      expect(
        HomeWidgetPinTarget.values.map((t) => t.qualifiedAndroidName),
        contains('com.hutatsu.app.$simple'),
      );
      expect(
        HomeWidgetTransport.androidProviders,
        contains('com.hutatsu.app.$simple'),
      );
    }
  });

  test('widget-info XML layouts exist with the ids Kotlin drives', () {
    for (final info in providers.values) {
      final xml = read('android/app/src/main/res/xml/$info.xml');
      expect(xml, contains('android:updatePeriodMillis="0"'));
      for (final attr in ['initialLayout', 'previewLayout']) {
        final layout = RegExp(
          'android:$attr="@layout/([a-z_0-9]+)"',
        ).firstMatch(xml);
        expect(layout, isNotNull, reason: '$info $attr');
        expect(
          File(
            'android/app/src/main/res/layout/${layout!.group(1)}.xml',
          ).existsSync(),
          isTrue,
          reason: layout.group(1),
        );
      }
    }
    for (final layout in [
      'widget_continue_wide',
      'widget_continue_small',
    ]) {
      final xml = read('android/app/src/main/res/layout/$layout.xml');
      for (final id in [
        'widget_root',
        'widget_cover',
        'widget_title',
        'widget_sub',
        'widget_progress',
      ]) {
        expect(xml, contains('@+id/$id'), reason: '$layout $id');
      }
    }
    // The shade is small-only; Kotlin touches it only for small.
    expect(
      read('android/app/src/main/res/layout/widget_continue_small.xml'),
      contains('@+id/widget_shade'),
    );
  });

  test('every R.* and resource reference in widget files resolves', () {
    final resDir = Directory('android/app/src/main/res');
    final defined = <String, Set<String>>{
      'layout': {},
      'drawable': {},
      'xml': {},
      'color': {},
      'dimen': {},
      'string': {},
      'id': {},
    };
    for (final entity in resDir.listSync()) {
      if (entity is! Directory) continue;
      final dir = entity.path.split('/').last;
      for (final file in entity
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.xml'))) {
        final name = file.path.split('/').last.replaceAll('.xml', '');
        if (dir.startsWith('layout')) defined['layout']!.add(name);
        if (dir.startsWith('drawable')) defined['drawable']!.add(name);
        if (dir == 'xml') defined['xml']!.add(name);
        final text = file.readAsStringSync();
        for (final m in RegExp(
          r'<(color|dimen|string) name="([a-z_0-9]+)"',
        ).allMatches(text)) {
          defined[m.group(1)]!.add(m.group(2)!);
        }
        for (final m in RegExp(r'@\+id/([a-z_0-9]+)').allMatches(text)) {
          defined['id']!.add(m.group(1)!);
        }
      }
    }

    void checkRefs(String source, String where) {
      for (final m in RegExp(
        r'R\.(layout|drawable|xml|color|dimen|string|id)\.([a-z_0-9]+)',
      ).allMatches(source)) {
        expect(
          defined[m.group(1)],
          contains(m.group(2)),
          reason: '$where R.${m.group(1)}.${m.group(2)}',
        );
      }
      for (final m in RegExp(
        r'@(layout|drawable|xml|color|dimen|string)/([a-z_0-9]+)',
      ).allMatches(source)) {
        expect(
          defined[m.group(1)],
          contains(m.group(2)),
          reason: '$where @${m.group(1)}/${m.group(2)}',
        );
      }
    }

    checkRefs(kotlin, 'ContinueWidget.kt');
    for (final path in [
      'android/app/src/main/res/xml/widget_continue_wide_info.xml',
      'android/app/src/main/res/xml/widget_continue_small_info.xml',
      'android/app/src/main/res/layout/widget_continue_wide.xml',
      'android/app/src/main/res/layout/widget_continue_small.xml',
      'android/app/src/main/res/layout/widget_continue_wide_preview.xml',
      'android/app/src/main/res/layout/widget_continue_small_preview.xml',
    ]) {
      checkRefs(read(path), path);
    }
    // Widget drawables reference colors/dimens too.
    for (final file
        in Directory('android/app/src/main/res/drawable')
            .listSync()
            .whereType<File>()
            .where((f) => f.path.contains('widget'))) {
      checkRefs(file.readAsStringSync(), file.path);
    }
  });

  test('plugin registration and native deps the widget relies on', () {
    expect(pubspec, contains('home_widget: 0.11.0'));
    expect(
      read(
        'android/app/src/main/java/io/flutter/plugins/'
        'GeneratedPluginRegistrant.java',
      ),
      contains('es.antonborri.home_widget.HomeWidgetPlugin'),
    );
    // WorkManager is declared by the app; home_widget pulls a
    // newer work-runtime transitively and Gradle takes the max.
    expect(gradle, contains('androidx.work:work-runtime-ktx:'));
    // R8 off keeps provider class names exactly as the manifest
    // and Dart allowlists spell them. Turning minify on must
    // revisit keep rules for the receivers first.
    expect(gradle, contains('isMinifyEnabled = false'));
    expect(gradle, contains('isShrinkResources = false'));
  });
}
