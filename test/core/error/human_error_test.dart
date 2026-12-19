import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/error/exceptions.dart';
import 'package:hutatsu/core/error/failure.dart';
import 'package:hutatsu/core/error/human_error.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

void main() {
  group('classifyHumanError typed', () {
    test('Failure subtypes map, UnknownFailure recurses into cause', () {
      expect(
        classifyHumanError(const OfflineFailure(cause: 'x')),
        HumanErrorKind.offline,
      );
      expect(
        classifyHumanError(const TimeoutFailure(cause: 'x')),
        HumanErrorKind.timeout,
      );
      expect(
        classifyHumanError(const RateLimitedFailure(seconds: 30, cause: 'x')),
        HumanErrorKind.rateLimited,
      );
      expect(
        classifyHumanError(
          const CloudflareFailure(
            url: WebUrl('https://s.example/cf'),
            cause: 'x',
          ),
        ),
        HumanErrorKind.blocked,
      );
      expect(
        classifyHumanError(
          UnknownFailure(cause: NetworkException('boom', statusCode: 503)),
        ),
        HumanErrorKind.server,
      );
    });

    test('exception types', () {
      expect(
        classifyHumanError(
          const CloudflareRequiredException(WebUrl('https://s.example')),
        ),
        HumanErrorKind.blocked,
      );
      expect(
        classifyHumanError(TimeoutException('slow')),
        HumanErrorKind.timeout,
      );
      expect(
        classifyHumanError(const SocketException('Failed host lookup')),
        HumanErrorKind.offline,
      );
      expect(
        classifyHumanError(const FileSystemException('write failed')),
        HumanErrorKind.storage,
      );
      expect(
        classifyHumanError(const FormatException('bad json')),
        HumanErrorKind.invalid,
      );
      expect(classifyHumanError(null), HumanErrorKind.unknown);
      expect(classifyHumanError(StateError('weird')), HumanErrorKind.unknown);
    });

    test('status codes via NetworkException and Dio', () {
      for (final (status, kind) in [
        (401, HumanErrorKind.blocked),
        (403, HumanErrorKind.blocked),
        (404, HumanErrorKind.notFound),
        (408, HumanErrorKind.timeout),
        (429, HumanErrorKind.rateLimited),
        (500, HumanErrorKind.server),
        (503, HumanErrorKind.server),
      ]) {
        expect(
          classifyHumanError(NetworkException('x', statusCode: status)),
          kind,
          reason: '$status',
        );
        final req = RequestOptions(path: 'https://s.example');
        expect(
          classifyHumanError(
            DioException(
              requestOptions: req,
              response: Response(requestOptions: req, statusCode: status),
              type: DioExceptionType.badResponse,
            ),
          ),
          kind,
          reason: 'dio $status',
        );
      }
      final req = RequestOptions(path: 'https://s.example');
      expect(
        classifyHumanError(
          DioException(
            requestOptions: req,
            type: DioExceptionType.receiveTimeout,
          ),
        ),
        HumanErrorKind.timeout,
      );
    });
  });

  group('classifyHumanError string signatures', () {
    test('anchored status classifies, bare numbers do not', () {
      expect(
        classifyHumanError(Exception('HTTP 429 from source')),
        HumanErrorKind.rateLimited,
      );
      expect(
        classifyHumanError(Exception('status code: 404')),
        HumanErrorKind.notFound,
      );
      // A 503 inside a URL/token is not a server error.
      expect(
        classifyHumanError(
          Exception('fetch https://s.example/503/token-4040 failed'),
        ),
        HumanErrorKind.unknown,
      );
    });

    test('narrow signatures', () {
      expect(
        classifyHumanError(Exception('Cloudflare challenge')),
        HumanErrorKind.blocked,
      );
      expect(
        classifyHumanError(Exception('the lookup timed out')),
        HumanErrorKind.timeout,
      );
      expect(
        classifyHumanError(Exception('network error')),
        HumanErrorKind.offline,
      );
      expect(
        classifyHumanError(Exception('repo not found')),
        HumanErrorKind.notFound,
      );
      expect(
        classifyHumanError(Exception('Permission denied')),
        HumanErrorKind.storage,
      );
      expect(
        classifyHumanError(Exception('malformed index')),
        HumanErrorKind.invalid,
      );
    });
  });

  group('humanErrorMessage', () {
    final en = lookupAppLocalizations(const Locale('en'));

    test('never leaks raw error text, URL or token', () {
      const secret = 'tok_live_SECRET123';
      final msg = humanErrorMessage(
        en,
        Exception('GET https://s.example/x?key=$secret failed\n#0 stack'),
      );
      expect(msg, en.humanErrorUnknown);
      expect(msg, isNot(contains(secret)));
      expect(msg, isNot(contains('https://')));
      expect(msg, isNot(contains('Exception')));
    });

    test('every kind has a sentence with a recovery action, all 12 locales',
        () {
      const locales = [
        Locale('en'),
        Locale('id'),
        Locale('de'),
        Locale('es'),
        Locale('fr'),
        Locale('it'),
        Locale('ja'),
        Locale('pt'),
        Locale('tr'),
        Locale('ar'),
        Locale('zh'),
        Locale.fromSubtags(languageCode: 'zh', countryCode: 'TW'),
      ];
      for (final locale in locales) {
        final l10n = lookupAppLocalizations(locale);
        for (final kind in HumanErrorKind.values) {
          final msg = humanErrorMessageForKind(l10n, kind);
          expect(msg.trim(), isNotEmpty, reason: '$locale $kind');
          expect(msg, isNot(contains('{')), reason: '$locale $kind');
          expect(msg, isNot(contains(r'$')), reason: '$locale $kind');
        }
        if (locale.languageCode != 'en') {
          expect(
            humanErrorMessageForKind(l10n, HumanErrorKind.offline),
            isNot(en.humanErrorOffline),
            reason: '$locale must be translated, not English fallback',
          );
        }
      }
    });
  });

  test('P7 surface gate: CloudStream phone shows no raw \$e', () {
    final src = File(
      'lib/features/sources/cloudstream_sources_screen_phone.dart',
    ).readAsStringSync();
    expect(src, isNot(contains(r"'$e'")));
    expect(src, contains('humanErrorMessage'));
  });

  test('P7 surface gate: repo-tab/lnreader/mangayomi show no raw error', () {
    const surfaces = [
      'lib/features/sources/aniyomi_repo_tab.dart',
      'lib/features/sources/ireader_repo_tab.dart',
      'lib/features/sources/mihon_repo_tab.dart',
      'lib/features/sources/tsundoku_repo_tab.dart',
      'lib/features/sources/kotatsu_repo_tab.dart',
      'lib/features/sources/lnreader_sources_screen.dart',
      'lib/features/sources/mangayomi_sources_screen.dart',
      'lib/features/sources/mangayomi_sources_screen_tv.dart',
    ];
    for (final path in surfaces) {
      final src = File(path).readAsStringSync();
      expect(src, contains('humanErrorMessage'), reason: path);
      expect(src, isNot(contains(r"'$e'")), reason: path);
      expect(src, isNot(contains(r"'$error'")), reason: path);
      expect(src, isNot(contains('error.toString()')), reason: path);
      expect(src, isNot(contains('e.toString()')), reason: path);
      expect(src, isNot(contains('_fetchError =')), reason: path);
      expect(src, isNot(contains(r'repository: $')), reason: path);
      expect(src, isNot(contains(r'failed: $')), reason: path);
    }
    // Repo tabs store the kind, never the raw string, so the sentence
    // re-renders in the current locale.
    for (final path in surfaces.take(4)) {
      final src = File(path).readAsStringSync();
      expect(src, contains('HumanErrorKind? _fetchErrorKind'), reason: path);
      expect(src, contains('classifyHumanError(e)'), reason: path);
      expect(src, contains('humanErrorMessageForKind'), reason: path);
    }
  });
  test('P7 surface gate: sources/backup/my-list show no raw error', () {
    const surfaces = [
      'lib/features/sources/sources_screen.dart',
      'lib/features/sources/sources_ui.dart',
      'lib/features/backup/backup_screen.dart',
      'lib/features/home/my_list_screen.dart',
    ];
    for (final path in surfaces) {
      final src = File(path).readAsStringSync();
      expect(src, contains('humanErrorMessage'), reason: path);
      expect(src, isNot(contains(r"'$e'")), reason: path);
      expect(src, isNot(contains(r"'$error'")), reason: path);
      // Paren form: backup formats dates via minute.toString(),
      // which contains the bare e.toString() substring.
      expect(src, isNot(contains('(e.toString())')), reason: path);
      expect(src, isNot(contains('(error.toString())')), reason: path);
      expect(
        src,
        isNot(contains('restoreFailed(context.l10n.somethingWentWrong)')),
        reason: path,
      );
    }
    final ui = File(
      'lib/features/sources/sources_ui.dart',
    ).readAsStringSync();
    expect(ui, contains('l10n.updatedName(name)'));
    expect(ui, isNot(contains(r"'Updated $name'")));
  });

  test('P7 surface gate: watch-party/player-sheets/sources-bloc no raw', () {
    // Watch party: the log line may keep the raw error; the
    // snackbar must be the localized wrapper + human sentence.
    final lobby = File(
      'lib/features/watch_together/ui/watch_party_lobby_screen.dart',
    ).readAsStringSync();
    expect(lobby, contains('couldnTCreateParty(humanErrorMessage'));
    expect(lobby, isNot(contains('Text("Couldn\'t create party')));

    // Player online-subtitle sheet: generic failures go through
    // human_error; the specific SubtitleSearchException messages
    // stay, so the service must never embed a raw error in them.
    final sheet = File(
      'lib/features/player/player_sheets_online.dart',
    ).readAsStringSync();
    expect(sheet, contains('humanErrorMessage'));
    expect(sheet, isNot(contains(r"('$e')")));
    final service = File(
      'lib/core/playback/subtitle_search_service.dart',
    ).readAsStringSync();
    expect(service, isNot(contains(r"'Subtitle search failed: $e'")));
    expect(service, isNot(contains(r"'Could not save subtitle: $e'")));

    // Sources bloc: structured notices only — no raw interpolation,
    // no exception message/toString rendered as a notice, and
    // addRepo returns a kind, not a string.
    final bloc = File(
      'lib/features/sources/bloc/sources_bloc.dart',
    ).readAsStringSync();
    expect(bloc, contains('_emitErrorNotice'));
    expect(bloc, contains('classifyHumanError'));
    expect(bloc, isNot(contains(r"Couldn't install")));
    expect(bloc, isNot(contains(r"Couldn't update")));
    expect(bloc, isNot(contains('_emitNotice(emit, e.message)')));
    expect(bloc, isNot(contains('_emitNotice(emit, e.toString())')));
    expect(bloc, isNot(contains('return e.message')));
    expect(bloc, isNot(contains('return e.toString()')));
    final state = File(
      'lib/features/sources/bloc/sources_state.dart',
    ).readAsStringSync();
    expect(state, contains('noticeErrorKind'));
    expect(state, contains('SourcesNoticeErrorAction'));
    // Phone + TV render through the shared structured helper.
    for (final path in [
      'lib/features/sources/hutatsu_sources_screen_phone.dart',
      'lib/features/sources/hutatsu_sources_screen_tv.dart',
    ]) {
      final src = File(path).readAsStringSync();
      expect(src, contains('sourcesNoticeText'), reason: path);
      expect(src, contains('humanErrorMessageForKind'), reason: path);
      expect(src, isNot(contains('Text(state.notice!)')), reason: path);
    }
  });

  test('classifyHumanError: repo-url phrasing is invalid', () {
    expect(
      classifyHumanError(Exception('Repo URL is not valid')),
      HumanErrorKind.invalid,
    );
    expect(
      classifyHumanError(
        Exception('Manifest is not valid JSON: Unexpected character'),
      ),
      HumanErrorKind.invalid,
    );
  });
}
