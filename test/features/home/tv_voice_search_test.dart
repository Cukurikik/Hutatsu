import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:hutatsu/core/models/home_section.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/playback/search_history.dart';
import 'package:hutatsu/core/playback/search_prefs.dart';
import 'package:hutatsu/core/playback/search_scope.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/core/playback/source_health_store.dart';
import 'package:hutatsu/core/repository/source_repository.dart';
import 'package:hutatsu/core/search/title_suggestion_service.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/home/search_screen_tv.dart';
import 'package:hutatsu/features/search/bloc/search_bloc.dart';
import 'package:hutatsu/features/search/bloc/search_event.dart';
import 'package:hutatsu/features/search/bloc/search_state.dart';

final _voiceChannel = MethodChannel(tvVoiceChannelName);
const _permissions = MethodChannel('flutter.baseflow.com/permissions/methods');
const _micKey = ValueKey('tv-search-voice');

class _StubHistory extends SearchHistory {
  final added = <String>[];
  @override
  List<String> recent() => const [];
  @override
  Future<void> add(String query) async => added.add(query);
  @override
  Future<void> remove(String query) async {}
  @override
  Future<void> clear() async {}
}

class _NewPrefs extends _StubPrefs {
  @override
  String get tvSearchStyle => 'new';
}

class _StubPrefs extends SearchPrefs {
  @override
  String? get contentFilterName => null;
  @override
  String? get audioFilterName => null;
  @override
  String? get statusFilterName => null;
  @override
  String? get sortName => null;
  @override
  String? get genre => null;
  @override
  int? get decade => null;
  @override
  bool get currentSourceOnly => true;
}

class _StubSuggestions extends TitleSuggestionService {
  _StubSuggestions() : super(Dio());
  @override
  Future<List<String>> suggest(
    String query, {
    int limit = 8,
    CancelToken? cancelToken,
  }) async => const [];
}

class _StubRepo implements SourceRepository {
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
  @override
  Future<bool> ensureSourceLoaded(SourceId sourceId) async => true;
  @override
  List<({EntityId id, String name})> get pickableSources => const [];
  @override
  List<({EntityId id, String name})> get loadedSources => const [];
  @override
  SourceId get sourceId => SourceId('stub');
  @override
  String displayName(SourceId id) => id;
  @override
  bool hasSource(SourceId id) => false;
  @override
  Future<List<HomeSection>> home({
    String category = 'sub',
    SourceId? sourceId,
  }) async => const [];
  @override
  Future<({List<MediaItem> items, SourceOutcome outcome})> searchStatus(
    String query, {
    String category = 'sub',
    SourceId? sourceId,
    String? filtersJson,
    bool cache = false,
    int page = 1,
  }) async => (items: const <MediaItem>[], outcome: SourceOutcome.ok);
}

class _FakeBloc extends SearchBloc {
  _FakeBloc()
    : super(
        repo: _StubRepo(),
        history: _StubHistory(),
        prefs: _StubPrefs(),
        suggestions: _StubSuggestions(),
      ) {
    emit(SearchState(status: SearchStatus.idle));
  }

  final submitted = <String?>[];

  @override
  void add(SearchEvent event) {
    if (event is SearchRunRequested) {
      submitted.add(event.query);
      return;
    }
    super.add(event);
  }
}

class _FakeProfiles implements ViewerProfileStore {
  bool loaded = true;
  bool kids = false;
  String owner = 'owner-a';

  @override
  final ValueNotifier<int> revision = ValueNotifier(0);
  @override
  final ValueNotifier<int> contextRevision = ValueNotifier(0);
  @override
  final ValueNotifier<int> identityRevision = ValueNotifier(0);

  @override
  bool get isLoadedForCurrentUser => loaded;
  @override
  ViewerProfile get activeProfile =>
      ViewerProfile(id: EntityId('viewer'), name: 'Viewer', isKids: kids);
  @override
  String get ownerKey => owner;
  @override
  EntityId get activeId => EntityId('viewer');

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  late _FakeBloc bloc;
  late _FakeProfiles profiles;
  late bool recognizer;
  late PermissionStatus micStatus;
  late int listenCalls;
  late int permissionRequests;
  late Future<String?> Function() onListen;

  Widget harness() => BlocProvider<SearchBloc>.value(
    value: bloc,
    child: const MaterialApp(
      home: SearchScreenTv(scope: SearchScope.sources),
    ),
  );

  setUp(() {
    bloc = _FakeBloc();
    profiles = _FakeProfiles();
    GetIt.I.registerSingleton<ViewerProfileStore>(profiles);
    recognizer = true;
    micStatus = PermissionStatus.granted;
    listenCalls = 0;
    permissionRequests = 0;
    onListen = () async => 'Naruto';
    IncognitoMode.notifier.value = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_permissions, (call) async {
          if (call.method == 'requestPermissions') {
            permissionRequests++;
            return {Permission.microphone.value: micStatus.index};
          }
          return micStatus.index;
        });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_voiceChannel, (call) async {
          switch (call.method) {
            case 'isAvailable':
              return recognizer;
            case 'listen':
              listenCalls++;
              return onListen();
          }
          return null;
        });
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_voiceChannel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_permissions, null);
    IncognitoMode.notifier.value = false;
    await bloc.close();
    await GetIt.I.reset();
  });

  testWidgets('mic shows and a phrase fills the field and searches once', (
    tester,
  ) async {
    await tester.pumpWidget(harness());
    await tester.pumpAndSettle();
    expect(find.byKey(_micKey), findsOneWidget);

    await tester.tap(find.byKey(_micKey));
    await tester.pumpAndSettle();

    expect(listenCalls, 1);
    expect(bloc.submitted, ['Naruto']);
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, 'Naruto');
  });

  testWidgets('no recogniser means no mic (honest platform seam)', (
    tester,
  ) async {
    recognizer = false;
    await tester.pumpWidget(harness());
    await tester.pumpAndSettle();
    expect(find.byKey(_micKey), findsNothing);
  });

  testWidgets('Kids profile never sees the mic or a permission prompt', (
    tester,
  ) async {
    profiles.kids = true;
    await tester.pumpWidget(harness());
    await tester.pumpAndSettle();
    expect(find.byKey(_micKey), findsNothing);
    expect(permissionRequests, 0);
    expect(listenCalls, 0);
  });

  testWidgets('incognito hides the mic, toggling it live updates the gate', (
    tester,
  ) async {
    await tester.pumpWidget(harness());
    await tester.pumpAndSettle();
    expect(find.byKey(_micKey), findsOneWidget);

    IncognitoMode.notifier.value = true;
    await tester.pumpAndSettle();
    expect(find.byKey(_micKey), findsNothing);
    expect(listenCalls, 0);
  });

  testWidgets('unloaded identity hides the mic', (tester) async {
    profiles.loaded = false;
    await tester.pumpWidget(harness());
    await tester.pumpAndSettle();
    expect(find.byKey(_micKey), findsNothing);
  });

  testWidgets('denied microphone never opens the recogniser dialog', (
    tester,
  ) async {
    micStatus = PermissionStatus.denied;
    await tester.pumpWidget(harness());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(_micKey));
    await tester.pumpAndSettle();

    expect(permissionRequests, 1);
    expect(listenCalls, 0);
    expect(bloc.submitted, isEmpty);
    expect(
      find.textContaining('Allow microphone access'),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
  });

  testWidgets('a result after a profile switch is discarded', (
    tester,
  ) async {
    final pending = Completer<String?>();
    onListen = () => pending.future;
    await tester.pumpWidget(harness());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(_micKey));
    await tester.pump();
    expect(listenCalls, 1);
    // Second tap while listening must not stack another dialog.
    await tester.tap(find.byKey(_micKey));
    await tester.pump();
    expect(listenCalls, 1);

    profiles.owner = 'owner-b';
    pending.complete('Naruto');
    await tester.pumpAndSettle();
    expect(bloc.submitted, isEmpty);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      isEmpty,
    );
  });

  testWidgets('New style mic pill adopts the phrase as submitted query', (
    tester,
  ) async {
    GetIt.I.registerSingleton<SearchPrefs>(_NewPrefs());
    final history = _StubHistory();
    await tester.pumpWidget(
      BlocProvider<SearchBloc>.value(
        value: bloc,
        child: MaterialApp(
          home: SearchScreenTv(scope: SearchScope.sources, history: history),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(_micKey), findsOneWidget);
    await tester.tap(find.byKey(_micKey));
    await tester.pumpAndSettle();
    expect(listenCalls, 1);
    expect(bloc.submitted, ['Naruto']);
    expect(history.added, ['Naruto']);
    expect(find.text('Naruto'), findsWidgets);
  });

  testWidgets('cancel is silent and leaves the query untouched', (
    tester,
  ) async {
    onListen = () async => null;
    await tester.pumpWidget(harness());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(_micKey));
    await tester.pumpAndSettle();
    expect(bloc.submitted, isEmpty);
    expect(find.textContaining('Voice search failed'), findsNothing);
  });
}
