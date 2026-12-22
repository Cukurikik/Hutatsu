import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/backup/backup_payload.dart';
import 'package:hutatsu/core/backup/backup_service.dart';
import 'package:hutatsu/core/backup/encrypted_backup.dart';
import 'package:hutatsu/core/backup/library_backup.dart';
import 'package:hutatsu/core/backup/portable_export.dart';
import 'package:hutatsu/core/backup/settings_backup.dart';
import 'package:hutatsu/core/backup/sources_backup.dart';
import 'package:hutatsu/core/collections/smart_collection_store.dart';

Map<String, dynamic> _payload() => wrapPayload(
  {
    BackupBundle.library: {
      'myList': [
        {
          'id': 'a1',
          'title': 'Judul, "Kutip"\nBaris',
          'status': 'watching',
          'score': -5,
          'api_key': 'RAHASIA-KEY',
          'poster': 'https://user:pass@cdn.example/p.jpg?token=RAHASIA-TOKEN&w=200',
        },
        {'id': 'b2', 'title': '=SUM(A1:A9)', 'extra': {'nested': true}},
      ],
      'listStatus': {'a1': 'watching', 'b2': 'planned'},
      'readPositions': {
        'c3': {'pos': 12, 'total': 40},
      },
    },
    BackupBundle.settings: {
      'theme': 'dark',
      'password': 'RAHASIA-PASS',
    },
  },
  createdAtIso: '2026-12-20T00:00:00Z',
);

void main() {
  group('PortableExporter', () {
    test('JSON manifest + CSV tables, credentials never carried', () {
      final out = const PortableExporter().build(
        _payload(),
        createdAtIso: '2026-12-20T01:00:00Z',
      );
      expect(out.files.first.name, 'hutatsu-export.json');
      final names = out.files.map((f) => f.name).toList();
      expect(names, contains('library_myList.csv'));
      expect(names, contains('library_listStatus.csv'));
      expect(names, contains('library_readPositions.csv'));
      expect(out.tableRows['library_myList'], 2);
      expect(out.excludedCredentialFields, greaterThanOrEqualTo(3));
      final all = out.files.map((f) => f.contents).join('\n');
      expect(all, isNot(contains('RAHASIA')));
      expect(all, isNot(contains('user:pass')));
      final manifest =
          jsonDecode(out.files.first.contents) as Map<String, dynamic>;
      expect(manifest['format'], PortableExporter.format);
      expect(manifest['bundles'], ['library', 'settings']);
    });

    test('fragment, suffixed and header credentials never carried', () {
      // OAuth implicit flow puts the token first after '#';
      // access_token/refresh_token/client_secret carry the
      // credential word as a suffix. Both shapes used to
      // leak verbatim into the open export, as did a saved
      // Authorization header inside a string value.
      final payload = wrapPayload(
        {
          BackupBundle.library: {
            'myList': [
              {
                'id': 'x1',
                'redirect':
                    'https://app.example/cb#access_token=RAHASIA-FRAG'
                    '&token_type=bearer',
                'poster':
                    'https://cdn.example/p.jpg?refresh_token=RAHASIA-REF'
                    ';client_secret=RAHASIA-SEC&w=200',
                'note': 'Authorization: Bearer RAHASIA-HEADER-TOKEN',
              },
            ],
          },
        },
        createdAtIso: 'x',
      );
      final out = const PortableExporter().build(
        payload,
        createdAtIso: '2026-12-21T01:00:00Z',
      );
      final all = out.files.map((f) => f.contents).join('\n');
      expect(all, isNot(contains('RAHASIA')));
      expect(all, contains('w=200'));
      expect(out.excludedCredentialFields, greaterThanOrEqualTo(4));
    });

    test('dotted, cookie, form, JSON and sig credentials scrubbed, '
        'innocent names survive', () {
      // Review probe 2026-12-21: every RAHASIA below used to
      // leak (dot in the parameter name, Cookie header, form
      // body with no separator, JSON inside a string, signed
      // URL sig), while author=/secretary= were eaten by the
      // substring match. Repo URLs and provider settings are
      // real payload strings, so these shapes are in scope.
      final payload = wrapPayload(
        {
          BackupBundle.library: {
            'myList': [
              {
                'id': 'y1',
                'repo': 'https://repo.example/i.json?access.token=RAHASIA1'
                    '&author=budi&secretary=ani&design=wide&w=200',
                'signed': 'https://cdn.example/v.mp4?sig=RAHASIA2&w=200',
                'note': 'Cookie: session=RAHASIA3; theme=dark',
                'form': 'access_token=RAHASIA4&grant_type=code',
                'settings': '{"accessToken": "RAHASIA5", "theme": "dark"}',
                'auth': 'Authorization: Token RAHASIA6',
              },
            ],
          },
        },
        createdAtIso: 'x',
      );
      final out = const PortableExporter().build(
        payload,
        createdAtIso: '2026-12-21T02:00:00Z',
      );
      final all = out.files.map((f) => f.contents).join('\n');
      expect(all, isNot(contains('RAHASIA')));
      expect(all, contains('author=budi'));
      expect(all, contains('secretary=ani'));
      expect(all, contains('design=wide'));
      expect(all, contains('w=200'));
      expect(out.excludedCredentialFields, greaterThanOrEqualTo(6));
    });

    test('review31 regression and pra-ada scrub shapes never carried', () {
      // Review silang 31 probe: exact-segment judging let
      // _token/token2/jsessionid/mytoken leak again after the
      // substring scrubber had caught them, and header/YAML/
      // single-quote/encoded/bare/connect.sid shapes were
      // still open. Innocent author/secretary/design/tokenize
      // and w=200 must survive; an empty token= is not a
      // credential and must not be counted.
      final payload = wrapPayload(
        {
          BackupBundle.library: {
            'myList': [
              {
                'id': 'z1',
                'repo': 'https://repo.example/i.json?_token=RAHASIA1'
                    '&token2=RAHASIA2;mytoken=RAHASIA3'
                    ';jsessionid=RAHASIA4;connect.sid=RAHASIA5'
                    '&access%5Ftoken=RAHASIA6'
                    '&author=budi&secretary=ani&design=wide'
                    '&tokenize=on&token=&w=200',
                'header': 'X-Api-Key: RAHASIA7',
                'yaml': 'access_token: RAHASIA8\ntheme: dark',
                'settings': "{'access_token': 'RAHASIA9'}",
                'bare': '{access_token=RAHASIA10}',
                'redirect': 'https://app.example/cb'
                    '?redirect=https://x.example/in?token=RAHASIA11'
                    '&w=200',
              },
            ],
          },
        },
        createdAtIso: 'x',
      );
      final out = const PortableExporter().build(
        payload,
        createdAtIso: '2026-12-21T03:00:00Z',
      );
      final all = out.files.map((f) => f.contents).join('\n');
      expect(all, isNot(contains('RAHASIA')));
      expect(all, contains('author=budi'));
      expect(all, contains('secretary=ani'));
      expect(all, contains('design=wide'));
      expect(all, contains('tokenize=on'));
      expect(all, contains('token=&w=200'));
      expect(all, contains('theme: dark'));
      expect(out.excludedCredentialFields, greaterThanOrEqualTo(11));
    });

    test('path-segment credential assignments never carried', () {
      // Audit siklus 32: the offline-cache sanitiser drops a
      // `/token=<value>/` path segment as a credential
      // assignment, but the export scrub only knew `?&#;`/bare
      // separators, so user repo/provider URLs carrying the
      // shape leaked. Innocent path segments stand, and the
      // rest of the path survives the scrub.
      final payload = wrapPayload(
        {
          BackupBundle.library: {
            'myList': [
              {
                'id': 'z2',
                'repo': 'https://repo.example/watch/token=RAHASIA1/ep1',
                'mirror': 'https://cdn.example/access_token=RAHASIA2',
                'nested': 'https://app.example/cb'
                    '?next=/watch/api_key=RAHASIA3/ep2&w=200',
                'innocent': 'https://repo.example/genre=action'
                    '/author=budi/design=wide/token=/ep3',
              },
            ],
          },
        },
        createdAtIso: 'x',
      );
      final out = const PortableExporter().build(
        payload,
        createdAtIso: '2026-12-21T03:00:00Z',
      );
      final all = out.files.map((f) => f.contents).join('\n');
      expect(all, isNot(contains('RAHASIA')));
      expect(all, contains('/watch/token=/ep1'));
      expect(all, contains('genre=action'));
      expect(all, contains('author=budi'));
      expect(all, contains('design=wide'));
      expect(all, contains('w=200'));
      expect(out.excludedCredentialFields, greaterThanOrEqualTo(3));
    });

    test('plural and encoded credential shapes never carried', () {
      // Review silang 32: plural `tokens=`/`secrets=`/
      // `passwords=` leaked (the pre-segment substring scrub
      // caught credential word + `s`), plus same-family
      // shapes: YAML `_token:`, percent-encoded first letter
      // `%74oken=`, encoded equals `token%3D`, short names
      // `pwd`/`jwt`/`otp`. Innocent plurals and encoded pairs
      // stand.
      final payload = wrapPayload(
        {
          BackupBundle.library: {
            'myList': [
              {
                'id': 'p1',
                'cb': 'https://x.example/cb?tokens=RAHASIA1'
                    '&secrets=RAHASIA2&passwords=RAHASIA3'
                    '&authors=budi&designs=wide&w=200',
                'fused': 'https://x.example/cb?mytokens=RAHASIA4'
                    '&sessionids=RAHASIA5',
                'yaml': '_token: RAHASIA6\n'
                    '_access_token: RAHASIA7\ntheme: dark',
                'pct': 'https://x.example/cb?%74oken=RAHASIA8&w=200',
                'pctPath': 'https://x.example/watch/%74oken=RAHASIA9/ep1',
                'encEq': 'https://x.example/watch/token%3DRAHASIA10/ep1'
                    '?genre%3Daction',
                'encEqQ': 'https://x.example/cb?token%3DRAHASIA11&w=200',
                'short': 'https://x.example/cb?pwd=RAHASIA12'
                    '&jwt=RAHASIA13&otp=RAHASIA14',
              },
            ],
          },
        },
        createdAtIso: 'x',
      );
      final out = const PortableExporter().build(
        payload,
        createdAtIso: '2026-12-21T04:00:00Z',
      );
      final all = out.files.map((f) => f.contents).join('\n');
      expect(all, isNot(contains('RAHASIA')));
      expect(all, contains('authors=budi'));
      expect(all, contains('designs=wide'));
      expect(all, contains('genre%3Daction'));
      expect(all, contains('theme: dark'));
      expect(all, contains('w=200'));
      expect(all, contains('/ep1'));
      expect(out.excludedCredentialFields, greaterThanOrEqualTo(14));
    });

    test('path value and short Bearer/Basic shapes never carried', () {
      // Sisa papan siklus 32: `/token/<nilai>/` with no `=`
      // and Bearer/Basic values under 8 chars outside a
      // whole header line leaked. Narrow rules: value
      // segment must look like a value, short auth value
      // must be token-shaped; endpoint URLs and prose stand.
      final payload = wrapPayload(
        {
          BackupBundle.library: {
            'myList': [
              {
                'id': 'v1',
                'watch': 'https://x.example/watch/token/RAHASIA12345/ep1',
                'tail': 'https://x.example/access_token/AbCdEfGhIj',
                'sess': 'https://x.example/session/rah-Asia_99x/home',
                'nested': 'https://x.example/cb?next=/watch/api_key/'
                    'RAHASIA67890/ep2',
                'note': 'Bearer abc123 dan Bearer 123456',
                'basic': 'Basic dTpw dan Basic YTpi',
                'endpoint': 'https://x.example/auth/oauth2/token',
                'callback': 'https://x.example/auth/callback',
                'expired': 'https://x.example/session/expired',
                'genre': 'https://x.example/genre/action/author/budi/',
                'prose': 'Bearer token of Basic skills',
              },
            ],
          },
        },
        createdAtIso: 'x',
      );
      final out = const PortableExporter().build(
        payload,
        createdAtIso: '2026-12-21T05:00:00Z',
      );
      final all = out.files.map((f) => f.contents).join('\n');
      expect(all, isNot(contains('RAHASIA')));
      expect(all, isNot(contains('AbCdEfGhIj')));
      expect(all, isNot(contains('rah-Asia_99x')));
      expect(all, isNot(contains('abc123')));
      expect(all, isNot(contains('123456')));
      expect(all, isNot(contains('dTpw')));
      expect(all, isNot(contains('YTpi')));
      expect(all, contains('/ep1'));
      expect(all, contains('/home'));
      expect(all, contains('/auth/oauth2/token'));
      expect(all, contains('/auth/callback'));
      expect(all, contains('/session/expired'));
      expect(all, contains('/genre/action/author/budi/'));
      expect(all, contains('Bearer token of Basic skills'));
      expect(out.excludedCredentialFields, greaterThanOrEqualTo(8));
    });

    test('letters-only auth, encoded colon and plain path '
        'values never carried', () {
      // Review silang 33 jarum: Bearer/Basic 4-7
      // letters-only values leaked (mixed-case Bearer
      // too), a percent-encoded colon name (`%74oken:`)
      // had no word boundary for the colon scan, and a
      // plain lowercase path value (`/token/abcdefgh`)
      // was not judged a value. Prose followers, auth
      // endpoints and innocent names stand.
      final payload = wrapPayload(
        {
          BackupBundle.library: {
            'myList': [
              {
                'id': 'w1',
                'note': 'Bearer abcdefg dan Basic qwerty',
                'mixed': 'Bearer AbCdEf',
                'upper': 'Basic ABCDEF',
                'colon': '%74oken: RAHASIA1\ntheme: dark',
                'colon2': 'x %61ccess_token: RAHASIA2',
                'colon3': '%2574oken: RAHASIA3',
                'dbl': 'https://x.example/cb?%2574oken=RAHASIA4&w=200',
                'path': 'https://x.example/watch/token/abcdefgh/ep1',
                'pathUpper': 'https://x.example/token/ABCDEFGH/ep2',
                'pathSess': 'https://x.example/session/qwertyuiop/home',
                'prose': 'Bearer token of Basic skills',
                'prose2': 'Basic scan passed, Basic library, '
                    'Basic needs',
                'endpoint': 'https://x.example/auth/oauth2/token',
                'callback': 'https://x.example/auth/callback',
                'provider': 'hutatsu://auth/betaseries',
                'settings': 'https://x.example/session/settings',
                'validate': 'https://x.example/token/validate',
                'genre': 'https://x.example/genre/action/author/budi/',
              },
            ],
          },
        },
        createdAtIso: 'x',
      );
      final out = const PortableExporter().build(
        payload,
        createdAtIso: '2026-12-21T06:00:00Z',
      );
      final all = out.files.map((f) => f.contents).join('\n');
      expect(all, isNot(contains('RAHASIA')));
      expect(all, isNot(contains('abcdefg')));
      expect(all, isNot(contains('qwerty')));
      expect(all, isNot(contains('AbCdEf')));
      expect(all, isNot(contains('ABCDEF')));
      expect(all, isNot(contains('abcdefgh')));
      expect(all, isNot(contains('ABCDEFGH')));
      expect(all, contains('theme: dark'));
      expect(all, contains('w=200'));
      expect(all, contains('/ep1'));
      expect(all, contains('/home'));
      expect(all, contains('Bearer token of Basic skills'));
      expect(all, contains('Basic scan passed'));
      expect(all, contains('Basic library'));
      expect(all, contains('Basic needs'));
      expect(all, contains('/auth/oauth2/token'));
      expect(all, contains('/auth/callback'));
      expect(all, contains('hutatsu://auth/betaseries'));
      expect(all, contains('/session/settings'));
      expect(all, contains('/token/validate'));
      expect(all, contains('/genre/action/author/budi/'));
      expect(out.excludedCredentialFields, greaterThanOrEqualTo(10));
    });

    test('encoded colon prefixes, Bearer prose word, auth '
        'slug and short auth never carried', () {
      // Review silang 34 jarum: encoded colon name after
      // `-`/`=`/`:` or quoted with unquoted value, and
      // encoded colon itself (`token%3A`), leaked; sisa
      // penulis: stoplist prosa (`Bearer skills`), slug
      // auth 8-15, auth <4 char.
      final payload = wrapPayload(
        {
          BackupBundle.library: {
            'myList': [
              {
                'id': 'w1',
                'dash': '-%74oken: RAHASIA1',
                'eq': 'x=%74oken: RAHASIA2',
                'colon': 'x:%74oken: RAHASIA3',
                'quoted': '"%74oken": RAHASIA4',
                'quoted2': "'token': RAHASIA5",
                'encColon': 'token%3A RAHASIA6',
                'encColon2': 'access_token%253A RAHASIA7',
                'encNameColon': '%74oken%3A RAHASIA8',
                'bearerProse': 'Bearer skills',
                'slug': 'https://x.example/auth/abcdefghijkl/cb',
                'slugOauth': 'https://x.example/oauth/qwertyuiopas/cb',
                'short1': 'Bearer a1 dan Basic AbC',
                'short2': 'Bearer x.y',
                'prose': 'Bearer token of Basic skills',
                'prose2': 'Basic scan passed, Basic library, '
                    'Basic needs',
                'prose3': 'Bearer of the realm, Basic law',
                'endpoint': 'https://x.example/auth/oauth2/token',
                'callback': 'https://x.example/auth/callback',
                'provider': 'hutatsu://auth/betaseries',
                'longWord': 'https://x.example/auth/authentication',
                'innocent': 'genre%3Aaction time%3A12 theme: dark',
              },
            ],
          },
        },
        createdAtIso: 'x',
      );
      final out = const PortableExporter().build(
        payload,
        createdAtIso: '2026-12-21T06:00:00Z',
      );
      final all = out.files.map((f) => f.contents).join('\n');
      expect(all, isNot(contains('RAHASIA')));
      expect(all, isNot(contains('Bearer skills')));
      expect(all, isNot(contains('abcdefghijkl')));
      expect(all, isNot(contains('qwertyuiopas')));
      expect(all, isNot(contains('a1 dan')));
      expect(all, isNot(contains('AbC')));
      expect(all, isNot(contains('x.y')));
      expect(all, contains('Bearer token of Basic skills'));
      expect(all, contains('Basic scan passed'));
      expect(all, contains('Basic library'));
      expect(all, contains('Basic needs'));
      expect(all, contains('Bearer of the realm'));
      expect(all, contains('Basic law'));
      expect(all, contains('/auth/oauth2/token'));
      expect(all, contains('/auth/callback'));
      expect(all, contains('hutatsu://auth/betaseries'));
      expect(all, contains('/auth/authentication'));
      expect(all, contains('genre%3Aaction'));
      expect(all, contains('time%3A12'));
      expect(all, contains('theme: dark'));
      expect(out.excludedCredentialFields, greaterThanOrEqualTo(12));
    });

    test('plural underscore, bracket names, entity colon, '
        'Bearer line, auth slug never carried', () {
      // Review silang 35 jarum: plural underscore
      // (`api_keys:`), bracket/backtick names, space
      // before encoded colon + HTML entities + arrow,
      // Bearer stoplist across lines, slug auth 8-11,
      // auth 2-3 single-case letters.
      final payload = wrapPayload(
        {
          BackupBundle.library: {
            'myList': [
              {
                'id': 'w1',
                'plural1': 'api_keys: RAHASIA1',
                'plural2': 'private_keys: RAHASIA2',
                'plural3': 'bearers: RAHASIA3',
                'bracket1': '[token]: RAHASIA4',
                'bracket2': '(token): RAHASIA5',
                'bracket3': '`token`: RAHASIA6',
                'bracket4': '[%74oken]: RAHASIA7',
                'bracket5': '[token] RAHASIA8',
                'bracket6': '[token]=RAHASIA9 w=200',
                'spaceColon': 'token %3A RAHASIA10',
                'entity1': 'token&#58; RAHASIA11',
                'entity2': 'token&#x3A; RAHASIA12',
                'entity3': 'token&colon; RAHASIA13',
                'arrow': 'token -> RAHASIA14',
                'entityEq': 'token&#61;RAHASIA15',
                'bracketPlain': '[token] abcdefgh',
                'bearerLine': 'Bearer skills\nbaris berikut utuh',
                'bearerY': 'x Bearer skills y',
                'basicAlone': 'Basic skills',
                'basicWord': 'Basic token',
                'slug8': 'https://x.example/auth/abcdefgh/cb',
                'slug11': 'https://x.example/oauth/qwertyuiopa/cb',
                'short1': 'Bearer XY dan Bearer xy',
                'short2': 'Bearer xyz',
                'prose': 'Bearer token of Basic skills',
                'prose2': 'Basic scan passed, Basic library, '
                    'Basic needs',
                'prose3': 'Bearer of the realm, Basic law',
                'prose4': '[password] reset instructions',
                'prose5': '[token] expired',
                'endpoint': 'https://x.example/auth/oauth2/token',
                'callback': 'https://x.example/auth/callback',
                'provider': 'hutatsu://auth/betaseries',
                'facebook': 'https://x.example/auth/facebook/cb',
                'innocent': 'genre %3A action theme -> dark '
                    '[genre]: action',
              },
            ],
          },
        },
        createdAtIso: 'x',
      );
      final out = const PortableExporter().build(
        payload,
        createdAtIso: '2026-12-21T06:00:00Z',
      );
      final all = out.files.map((f) => f.contents).join('\n');
      expect(all, isNot(contains('RAHASIA')));
      expect(all, isNot(contains('Bearer skills')));
      expect(all, contains('baris berikut utuh'));
      final manifest =
          jsonDecode(out.files.first.contents) as Map<String, dynamic>;
      final row = (((manifest['data'] as Map)['library'] as Map)['myList']
          as List)
          .first as Map;
      expect(row['basicAlone'], 'Basic');
      expect(row['basicWord'], 'Basic');
      expect(all, isNot(contains('abcdefgh')));
      expect(all, isNot(contains('qwertyuiopa')));
      expect(all, isNot(contains('Bearer XY')));
      expect(all, isNot(contains('Bearer xy')));
      expect(all, isNot(contains('Bearer xyz')));
      expect(all, contains('w=200'));
      expect(all, contains('Bearer token of Basic skills'));
      expect(all, contains('Basic scan passed'));
      expect(all, contains('Basic library'));
      expect(all, contains('Basic needs'));
      expect(all, contains('Bearer of the realm'));
      expect(all, contains('Basic law'));
      expect(all, contains('[password] reset instructions'));
      expect(all, contains('[token] expired'));
      expect(all, contains('/auth/oauth2/token'));
      expect(all, contains('/auth/callback'));
      expect(all, contains('hutatsu://auth/betaseries'));
      expect(all, contains('/auth/facebook/cb'));
      expect(all, contains('genre %3A action'));
      expect(all, contains('theme -> dark'));
      expect(all, contains('[genre]: action'));
      expect(out.excludedCredentialFields, greaterThanOrEqualTo(20));
    });

    test('brace angle double bracket, entity no semicolon, '
        'fat arrow, access_keys, slug 7, Basic fragment', () {
      // Review silang 36 jarum: `{token}:`/`<token>:`/
      // `[[token]]:`, `token&#58` without `;`,
      // `token =>`, `access_keys:`, slug auth 7
      // letters, Basic stoplist in a fragment - with
      // legitimate sentences/endpoints standing.
      final payload = wrapPayload(
        {
          BackupBundle.library: {
            'myList': [
              {
                'id': 'w2',
                'brace': '{token}: RAHASIA21',
                'angle': '<token>: RAHASIA22',
                'double': '[[token]]: RAHASIA23',
                'braceEq': '{token}=RAHASIA24 w=200',
                'angleEq': '<token>=RAHASIA25',
                'doubleEq': '[[token]]=RAHASIA26',
                'braceSpace': '{token} RAHASIA27',
                'entityNoSemi': 'token&#58 RAHASIA28',
                'entityHexNoSemi': 'token&#x3A RAHASIA29',
                'entityEqNoSemi': 'token&#61RAHASIA30',
                'fatArrow': 'token => RAHASIA31',
                'accessKeys': 'access_keys: RAHASIA32',
                'accessKey': 'access_key: RAHASIA33',
                'accessFused': 'accesskey: RAHASIA34',
                'masterKeys': 'master_keys: RAHASIA35',
                'clientKeys': 'client_keys: RAHASIA36',
                'publicKey': 'public_key: bebas',
                'slug7': 'https://x.example/auth/abcdefg/cb',
                'slug7digit': 'https://x.example/auth/abc1234/cb',
                'bracket7': '[token] abcdefg',
                'basicFragment': 'x Basic token y',
                'prose': 'Bearer token of Basic skills',
                'prose2': 'Basic scan passed, Basic library, '
                    'Basic needs',
                'prose3': 'Basic skills training',
                'prose4': '[token] expired',
                'prose5': '[password] reset instructions',
                'pairing': 'https://x.example/auth/pairing/cb',
                'profile': 'https://x.example/auth/profile/cb',
                'discord': 'https://x.example/auth/discord/cb',
                'verify': 'https://x.example/auth/verify/cb',
                'innocent': 'genre => action {genre}: action '
                    '<genre>: action [[genre]]: action',
              },
            ],
          },
        },
        createdAtIso: 'x',
      );
      final out = const PortableExporter().build(
        payload,
        createdAtIso: '2026-12-22T00:00:00Z',
      );
      final all = out.files.map((f) => f.contents).join('\n');
      expect(all, isNot(contains('RAHASIA')));
      expect(all, isNot(contains('abcdefg')));
      expect(all, isNot(contains('abc1234')));
      final manifest =
          jsonDecode(out.files.first.contents) as Map<String, dynamic>;
      final row = (((manifest['data'] as Map)['library'] as Map)['myList']
          as List)
          .first as Map;
      expect(row['basicFragment'], 'x Basic y');
      expect(all, contains('w=200'));
      expect(all, contains('Bearer token of Basic skills'));
      expect(all, contains('Basic scan passed'));
      expect(all, contains('Basic library'));
      expect(all, contains('Basic needs'));
      expect(all, contains('Basic skills training'));
      expect(all, contains('[token] expired'));
      expect(all, contains('[password] reset instructions'));
      expect(all, contains('/auth/pairing/cb'));
      expect(all, contains('/auth/profile/cb'));
      expect(all, contains('/auth/discord/cb'));
      expect(all, contains('/auth/verify/cb'));
      expect(all, contains('public_key: bebas'));
      expect(all, contains('genre => action'));
      expect(all, contains('{genre}: action'));
      expect(all, contains('<genre>: action'));
      expect(all, contains('[[genre]]: action'));
      expect(out.excludedCredentialFields, greaterThanOrEqualTo(16));
    });

    test('CSV quoting, formula guard, numbers stay numbers', () {
      final out = const PortableExporter().build(
        _payload(),
        createdAtIso: '2026-12-20T01:00:00Z',
      );
      final csv = out.files
          .firstWhere((f) => f.name == 'library_myList.csv')
          .contents;
      expect(csv, contains('"Judul, ""Kutip""\nBaris"'));
      expect(csv, contains("'=SUM(A1:A9)"));
      expect(csv, contains(',-5'));
      expect(csv, isNot(contains("'-5")));
      // Nested values are JSON in the cell, quoted.
      expect(csv, contains('"{""nested"":true}"'));
      final status = out.files
          .firstWhere((f) => f.name == 'library_listStatus.csv')
          .contents;
      expect(status, startsWith('_key,value\n'));
      expect(status, contains('a1,watching'));
    });

    test('malformed payload and oversized tables fail closed', () {
      expect(
        () => const PortableExporter()
            .build({'nope': 1}, createdAtIso: 'x'),
        throwsA(isA<PortableExportException>()),
      );
      final huge = wrapPayload(
        {
          BackupBundle.library: {
            'myList': [
              for (var i = 0; i <= PortableExporter.maxRows; i++) {'id': '$i'},
            ],
          },
        },
        createdAtIso: 'x',
      );
      expect(
        () => const PortableExporter().build(huge, createdAtIso: 'x'),
        throwsA(
          isA<PortableExportException>().having(
            (e) => e.code,
            'code',
            PortableExportException.tooLarge,
          ),
        ),
      );
    });

    test('empty bundles export a manifest only', () {
      final out = const PortableExporter().build(
        wrapPayload({BackupBundle.library: {'myList': []}},
            createdAtIso: 'x'),
        createdAtIso: 'x',
      );
      expect(out.files, hasLength(1));
      expect(out.tableRows, isEmpty);
    });
  });

  group('BackupService.exportPortable', () {
    BackupService service() => BackupService(
      _FakeSources(),
      _FakeLibrary(),
      _FakeSettings(),
      authorize: () async {},
    );

    test('closed gate touches no payload', () async {
      final s = service();
      await s.authorize();
      expect(
        () => s.exportPortable(
          {BackupBundle.library},
          context: const EncryptedBackupContext(
            identityLoaded: true,
            incognito: true,
            userConfirmed: true,
          ),
        ),
        throwsA(isA<EncryptedBackupException>()),
      );
    });

    test('open gate exports cleaned tables', () async {
      final s = service();
      await s.authorize();
      final out = s.exportPortable(
        {BackupBundle.library},
        context: const EncryptedBackupContext(
          identityLoaded: true,
          incognito: false,
          userConfirmed: true,
        ),
      );
      expect(out.files.map((f) => f.name), contains('library_myList.csv'));
      expect(
        out.files.map((f) => f.contents).join(),
        isNot(contains('RAHASIA')),
      );
    });
  });
}

class _FakeSources implements SourcesBackup {
  @override
  Map<String, dynamic> build() => {};
  @override
  Future<List<String>> merge(Map<String, dynamic> data) async => [];
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _FakeLibrary implements LibraryBackup {
  @override
  Map<String, dynamic> build() => {
    'myList': [
      {'id': 'a1', 'title': 'X', 'token': 'RAHASIA'},
    ],
  };
  @override
  Future<SmartImportReport> merge(Map<String, dynamic> data) async =>
      const SmartImportReport();
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _FakeSettings implements SettingsBackup {
  @override
  Map<String, dynamic> build() => {};
  @override
  Future<int> merge(Map<String, dynamic> data) async => 0;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}
