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

    test('siklus38 refresh_keys family, Basic auth noun, slug 6', () {
      final payload = wrapPayload(
        {
          BackupBundle.library: {
            'myList': [
              {
                'id': 'w3',
                'f0': 'refresh_keys: RAHASIA41',
                'f1': 'refresh_key: RAHASIA42',
                'f2': 'refreshkey: RAHASIA43',
                'f3': 'license_keys: RAHASIA44',
                'f4': 'ssh_keys: RAHASIA45',
                'f5': 'service_key: RAHASIA46',
                'f6': 'webhook_keys: RAHASIA47',
                'f7': 'recovery_key: RAHASIA48',
                'f8': 'app_keys: RAHASIA49',
                'f9': 'public_key: bebas',
                'f10': 'sort_key: judul',
                'f11': 'primary_key: id',
                'f12': 'cache_key: sampul',
                'f13': 'Basic token training',
                'f14': 'Basic skills training',
                'f15': 'the Basic skills',
                'f16': 'Basic token of the realm',
                'f18': 'https://x.example/auth/abcdef/cb',
                'f17': 'https://x.example/auth/abc123/cb',
                'f20': '[token] abcdef',
                'f19': '[token] failed',
                'f21': 'https://x.example/auth/verify/cb',
                'f22': 'https://x.example/auth/discord/cb',
                'f23': 'https://x.example/auth/github/cb',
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
      expect(all, isNot(contains('/auth/abcdef/')));
      expect(all, isNot(contains('/auth/abc123/')));
      expect(all, isNot(contains('[token] abcdef')));
      expect(all, isNot(contains('Basic token training')));
      expect(all, contains('public_key: bebas'));
      expect(all, contains('sort_key: judul'));
      expect(all, contains('primary_key: id'));
      expect(all, contains('cache_key: sampul'));
      expect(all, contains('Basic skills training'));
      expect(all, contains('the Basic skills'));
      expect(all, contains('Basic token of the realm'));
      expect(all, contains('[token] failed'));
      expect(all, contains('/auth/verify/cb'));
      expect(all, contains('/auth/discord/cb'));
      expect(all, contains('/auth/github/cb'));
    });

    test('siklus41 fused key family, hmac/tls, slug6 shelter', () {
      final payload = wrapPayload(
        {
          BackupBundle.library: {
            'myList': [
              {
                'id': 'w4',
                'f0': 'licensekey: RAHASIA51',
                'f1': 'sshkey: RAHASIA52',
                'f2': 'servicekey: RAHASIA53',
                'f3': 'webhookkey: RAHASIA54',
                'f4': 'vaultkey: RAHASIA55',
                'f5': 'serverkey: RAHASIA56',
                'f6': 'appkey: RAHASIA57',
                'f7': 'devicekey: RAHASIA58',
                'f8': 'adminkey: RAHASIA59',
                'f9': 'gpgkey: RAHASIA60',
                'f10': 'masterkey: RAHASIA61',
                'f11': 'clientkey: RAHASIA62',
                'f12': 'signingkey: RAHASIA63',
                'f13': 'encryptionkey: RAHASIA64',
                'f14': 'hmackey: RAHASIA65',
                'f15': 'tlskey: RAHASIA66',
                'f16': 'hmac_key: RAHASIA67',
                'f17': 'tls_key: RAHASIA68',
                'f18': 'hmac_keys: RAHASIA69',
                'f19': 'licensekeys: RAHASIA70',
                'licensekey': 'RAHASIA-MAP1',
                'hmac_key': 'RAHASIA-MAP2',
                'monkey': 'pisang-map',
                'i0': 'monkey: pisang',
                'i1': 'donkey: keledai',
                'i2': 'hockey: es',
                'i3': 'keyboard: qwerty',
                'i4': 'public_key: bebas',
                's0': 'https://x.example/auth/tiktok/cb',
                's1': 'https://x.example/auth/status/cb',
                's2': 'https://x.example/auth/health/cb',
                's3': 'https://x.example/oauth/status/cb',
                's4': 'https://x.example/auth/public/cb',
                's5': '[token] monkey',
                's6': '[token] banana',
                's7': '[token] tiktok',
                's8': '[token] status',
                's9': 'https://x.example/auth/abcdef/cb',
                's10': '[token] abcdef',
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
      expect(all, contains('pisang-map'));
      expect(all, contains('monkey: pisang'));
      expect(all, contains('donkey: keledai'));
      expect(all, contains('hockey: es'));
      expect(all, contains('keyboard: qwerty'));
      expect(all, contains('public_key: bebas'));
      expect(all, contains('/auth/tiktok/cb'));
      expect(all, contains('/auth/status/cb'));
      expect(all, contains('/auth/health/cb'));
      expect(all, contains('/oauth/status/cb'));
      expect(all, contains('/auth/public/cb'));
      expect(all, contains('[token] monkey'));
      expect(all, contains('[token] banana'));
      expect(all, contains('[token] tiktok'));
      expect(all, contains('[token] status'));
      expect(all, isNot(contains('/auth/abcdef/')));
      expect(all, isNot(contains('[token] abcdef')));
    });

    test('siklus42 fused secret/access/auth/session key, camelCase', () {
      // Review silang 41 jarum: prove the remaining fused
      // heads, camelCase and plural spellings scrub, and the
      // innocent `appkeyboard` stands.
      final payload = wrapPayload(
        {
          BackupBundle.library: {
            'myList': [
              {
                'id': 'w5',
                'f0': 'secretkey: RAHASIA71',
                'f1': 'accesskey: RAHASIA72',
                'f2': 'authkey: RAHASIA73',
                'f3': 'sessionkey: RAHASIA74',
                'f4': 'licenseKey: RAHASIA75',
                'f5': 'licensekeys: RAHASIA76',
                'authkey': 'RAHASIA-MAP3',
                'sessionkey': 'RAHASIA-MAP4',
                'appkeyboard': 'layout-map',
                'i0': 'appkeyboard: layout',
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
      expect(all, contains('layout-map'));
      expect(all, contains('appkeyboard: layout'));
    });

    test('siklus43 single-letter fused key variants scrub', () {
      // Review silang 42 jarum 1: `apikeyx`-class names and
      // camelCase/segmented map keys; innocent layout and
      // non-credential key pairs stand.
      final payload = wrapPayload(
        {
          BackupBundle.library: {
            'myList': [
              {
                'id': 'w6',
                'f0': 'apikeyx: RAHASIA81',
                'f1': 'authkeyx: RAHASIA82',
                'f2': 'sessionkeyx: RAHASIA83',
                'f3': 'xapikeyx: RAHASIA84',
                'apikeyx': 'RAHASIA-MAP5',
                'authKey': 'RAHASIA-MAP6',
                'sessionKey': 'RAHASIA-MAP7',
                'auth_key': 'RAHASIA-MAP8',
                'session_key': 'RAHASIA-MAP9',
                'appkeyboard': 'layout-map',
                'i0': 'appkeyboard: layout',
                'i1': 'public_key: bebas',
                'i2': 'sort_key: urut',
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
      expect(all, contains('layout-map'));
      expect(all, contains('appkeyboard: layout'));
      expect(all, contains('public_key: bebas'));
      expect(all, contains('sort_key: urut'));
    });

    test('siklus43 audit: single-letter non-key heads scrub', () {
      // Same variant class, non-key heads: encrypted
      // backup already judges these by substring needle,
      // portable segment judging must not leak them.
      // Innocent head-prefix words stand.
      final payload = wrapPayload(
        {
          BackupBundle.library: {
            'myList': [
              {
                'id': 'w7',
                'f0': 'tokenx: RAHASIA91',
                'f1': 'passwordx: RAHASIA92',
                'f2': 'secretx: RAHASIA93',
                'tokenx': 'RAHASIA-MAP10',
                'i0': 'sign: tanda',
                'i1': 'design: desain',
                'i2': 'author: penulis',
                'i3': 'secretary: sekretaris',
                'i4': 'tokenize: pisah',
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
      expect(all, contains('sign: tanda'));
      expect(all, contains('design: desain'));
      expect(all, contains('author: penulis'));
      expect(all, contains('secretary: sekretaris'));
      expect(all, contains('tokenize: pisah'));
    });

    test('siklus44 two-letter remainder + id tails scrub', () {
      // Review silang 43 jarum 1: boundary decided
      // consciously - a 1-2 letter remainder on a
      // credential head is a variant (`apikeyxy`,
      // `tokenxy`, `secretxy`, `authxy`) and the `id`
      // tail is credential-shaped (`apikeyid`,
      // `tokenid`, `secretid`); whole-word remainders
      // stand, including the two-letter innocent words
      // `author` (auth+or) and `secretly` (secret+ly).
      final payload = wrapPayload(
        {
          BackupBundle.library: {
            'myList': [
              {
                'id': 'w8',
                'f0': 'apikeyxy: RAHASIA101',
                'f1': 'tokenxy: RAHASIA102',
                'f2': 'secretxy: RAHASIA103',
                'f3': 'authxy: RAHASIA104',
                'f4': 'apikeyid: RAHASIA105',
                'f5': 'tokenid: RAHASIA106',
                'f6': 'secretid: RAHASIA107',
                'f7': 'xyapikeyxy: RAHASIA108',
                'f8': 'sessionxy: RAHASIA109',
                // Audit siklus44 cross-layer: encrypted
                // judges exact `pin`; portable judged
                // neither `pin` nor short `pin`/`otp`
                // variants.
                'f9': 'pin: RAHASIA110',
                'g0': 'pinxy: RAHASIA111',
                'g1': 'otpxy: RAHASIA112',
                'apikeyxy': 'RAHASIA-MAP11',
                'tokenxy': 'RAHASIA-MAP12',
                'secretxy': 'RAHASIA-MAP13',
                'authxy': 'RAHASIA-MAP14',
                'apikeyid': 'RAHASIA-MAP15',
                'tokenid': 'RAHASIA-MAP16',
                'secretid': 'RAHASIA-MAP17',
                'xyapikeyxy': 'RAHASIA-MAP18',
                'sessionxy': 'RAHASIA-MAP19',
                'pin': 'RAHASIA-MAP20',
                'pinxy': 'RAHASIA-MAP21',
                'otpxy': 'RAHASIA-MAP22',
                'author': 'penulis-map',
                // No `secretly` map key here: map stripping
                // goes through the encrypted layer, whose
                // substring needles judge it - the string
                // form below is where it stands.
                'i0': 'author: penulis',
                'i1': 'secretly: diam',
                'i2': 'secretary: sekretaris',
                'i3': 'tokenize: pisah',
                'i4': 'appkeyboard: layout',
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
      expect(all, contains('penulis-map'));
      expect(all, contains('author: penulis'));
      expect(all, contains('secretly: diam'));
      expect(all, contains('secretary: sekretaris'));
      expect(all, contains('tokenize: pisah'));
      expect(all, contains('appkeyboard: layout'));
    });


    test('siklus45 three-letter remainder, plurals, pine stands', () {
      // Review silang 44 jarum 1: probe the boundary
      // shapes - plural credential names, innocent
      // pin-words, a 3-letter non-word remainder, and
      // camel/segment spellings. `author`/`secretly`
      // stand by explicit exception (auth+or,
      // secret+ly), not by remainder length.
      final payload = wrapPayload(
        {
          BackupBundle.library: {
            'myList': [
              {
                'id': 'w9',
                'f0': 'apikeyxyz: RAHASIA201',
                'f1': 'tokenxyz: RAHASIA202',
                'f2': 'secretxyz: RAHASIA203',
                'f3': 'authxyz: RAHASIA204',
                'f4': 'sessionxyz: RAHASIA205',
                'f5': 'tokens: RAHASIA206',
                'f6': 'secrets: RAHASIA207',
                'f7': 'passwords: RAHASIA208',
                'f8': 'sessions: RAHASIA209',
                'f9': 'pins: RAHASIA210',
                'g0': 'apiKeyXy: RAHASIA211',
                'g1': 'token_xy: RAHASIA212',
                'g2': 'my_token_xy: RAHASIA213',
                'g3': 'xyzapikeyxyz: RAHASIA214',
                'apikeyxyz': 'RAHASIA-MAP31',
                'tokenxyz': 'RAHASIA-MAP32',
                'secretxyz': 'RAHASIA-MAP33',
                'sessions': 'RAHASIA-MAP34',
                'pins': 'RAHASIA-MAP35',
                'apiKeyXy': 'RAHASIA-MAP36',
                'token_xy': 'RAHASIA-MAP37',
                'my_token_xy': 'RAHASIA-MAP38',
                'pine': 'pinus-map',
                'pined': 'merindu-map',
                'pinboard': 'papan-map',
                'author': 'penulis-map',
                'secretly': 'diam-map',
                'secretary': 'sekretaris-map',
                'tokenize': 'pisah-map',
                'authors': 'penulis2-map',
                'pines': 'pinus2-map',
                'i0': 'pine: pinus',
                'i1': 'pined: merindu',
                'i2': 'pinboard: papan',
                'i3': 'author: penulis',
                'i4': 'secretly: diam',
                'i5': 'secretary: sekretaris',
                'i6': 'tokenize: pisah',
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
      expect(all, contains('pinus-map'));
      expect(all, contains('merindu-map'));
      expect(all, contains('papan-map'));
      expect(all, contains('penulis-map'));
      expect(all, contains('diam-map'));
      expect(all, contains('sekretaris-map'));
      expect(all, contains('pisah-map'));
      expect(all, contains('penulis2-map'));
      expect(all, contains('pinus2-map'));
      expect(all, contains('pine: pinus'));
      expect(all, contains('pined: merindu'));
      expect(all, contains('pinboard: papan'));
      expect(all, contains('author: penulis'));
      expect(all, contains('secretly: diam'));
      expect(all, contains('secretary: sekretaris'));
      expect(all, contains('tokenize: pisah'));
    });

    test('siklus46 prefix/plural-tail scrub, innocent derivatives', () {
      // Review silang 45 jarum 1: prefix-saja sebelum fused-key
      // head, plural+ekor (sessionsxyz/tokensxyz), dan turunan
      // innocent dari pengecualian eksak. Keputusan: pengecualian
      // EKSAK kata utuh, bukan awalan - turunan sah ditambah satu
      // per satu, varian kredensial tetap ter-judge.
      final payload = wrapPayload(
        {
          BackupBundle.library: {
            'myList': [
              {
                'id': 'w10',
                'f0': 'xyzapikey: RAHASIA301',
                'f1': 'xapikey: RAHASIA302',
                'f2': 'xyzlicensekey: RAHASIA303',
                'f3': 'sessionsxyz: RAHASIA304',
                'f4': 'tokensxyz: RAHASIA305',
                'f5': 'tokensxy: RAHASIA306',
                'f6': 'apikeysxyz: RAHASIA307',
                'f7': 'secretsxyz: RAHASIA308',
                'f8': 'pinsxyz: RAHASIA309',
                'xyzapikey': 'RAHASIA-MAP41',
                'xapikey': 'RAHASIA-MAP42',
                'sessionsxyz': 'RAHASIA-MAP43',
                'tokensxyz': 'RAHASIA-MAP44',
                'apikeysxyz': 'RAHASIA-MAP45',
                'tokenized': 'terpisah-map',
                'tokenizer': 'pemilah-map',
                'tokenizers': 'pemilah2-map',
                'tokenization': 'tokenisasi-map',
                'secretaries': 'sekretaris2-map',
                'authorship': 'kepengarangan-map',
                'pineapple': 'nanas-map',
                'pinhead': 'kepalajarum-map',
                'sessional': 'sesional-map',
                'i0': 'tokenized: terpisah',
                'i1': 'tokenizer: pemilah',
                'i2': 'secretaries: sekretaris2',
                'i3': 'authorship: kepengarangan',
                'i4': 'pineapple: nanas',
                'i5': 'pinhead: kepalajarum',
                'i6': 'sessional: sesional',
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
      for (final word in [
        'terpisah-map', 'pemilah-map', 'pemilah2-map',
        'tokenisasi-map', 'sekretaris2-map',
        'kepengarangan-map', 'nanas-map', 'kepalajarum-map',
        'sesional-map', 'tokenized: terpisah',
        'tokenizer: pemilah', 'secretaries: sekretaris2',
        'authorship: kepengarangan', 'pineapple: nanas',
        'pinhead: kepalajarum', 'sessional: sesional',
      ]) {
        expect(all, contains(word), reason: word);
      }
    });

    test('siklus47 prefix4/plural-tail4 scrub, turunan eksak', () {
      // Review silang 46 jarum 1: prefix 4 huruf sebelum
      // fused-key head (wxyzapikey), plural+ekor 4 huruf
      // (sessionsxyzz), prefix+plural (xyztokens), simetri
      // tokenisation portable, turunan eksak berikutnya.
      // Keputusan eksak kata utuh dipertahankan.
      final payload = wrapPayload(
        {
          BackupBundle.library: {
            'myList': [
              {
                'id': 'w11',
                'g0': 'wxyzapikey: RAHASIA401',
                'g1': 'wxyzlicensekey: RAHASIA402',
                'g2': 'sessionsxyzz: RAHASIA403',
                'g3': 'tokensxyzz: RAHASIA404',
                'g4': 'apikeysxyzz: RAHASIA405',
                'g5': 'secretsxyzz: RAHASIA406',
                'g6': 'xyztokens: RAHASIA407',
                'wxyzapikey': 'RAHASIA-MAP51',
                'sessionsxyzz': 'RAHASIA-MAP52',
                'tokensxyzz': 'RAHASIA-MAP53',
                'tokenisation': 'tokenisasi2-map',
                'secretary': 'sekretaris-map',
                'tokenizations': 'tokenisasi3-map',
                'authorships': 'kepengarangan2-map',
                'sessionally': 'sesional2-map',
                'tokeniser': 'pemilah3-map',
                'tokenisers': 'pemilah4-map',
                'j0': 'tokenisation: tokenisasi2',
                'j1': 'secretary: sekretaris',
                'j2': 'tokenizations: tokenisasi3',
                'j3': 'authorships: kepengarangan2',
                'j4': 'sessionally: sesional2',
                'j5': 'tokeniser: pemilah3',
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
      for (final word in [
        'tokenisasi2-map', 'sekretaris-map', 'tokenisasi3-map',
        'kepengarangan2-map', 'sesional2-map', 'pemilah3-map',
        'pemilah4-map', 'tokenisation: tokenisasi2',
        'secretary: sekretaris', 'tokenizations: tokenisasi3',
        'authorships: kepengarangan2', 'sessionally: sesional2',
        'tokeniser: pemilah3',
      ]) {
        expect(all, contains(word), reason: word);
      }
    });

    test('siklus48 prefix5/plural-tail5/head-pendek scrub', () {
      // Review silang 47 jarum 1: prefix 5 huruf sebelum
      // fused-key head (vwxyzapikey), plural+ekor 5 huruf
      // (sessionsxyzzz), prefix+plural+ekor (xyztokenszz),
      // plural-tail4 head pendek non-pin (otpsxyzz -
      // alasan pinscher hanya menaungi pin), turunan
      // eksak berikutnya. Keputusan eksak dipertahankan.
      final payload = wrapPayload(
        {
          BackupBundle.library: {
            'myList': [
              {
                'id': 'w12',
                'g0': 'vwxyzapikey: RAHASIA501',
                'g1': 'vwxyzlicensekey: RAHASIA502',
                'g2': 'sessionsxyzzz: RAHASIA503',
                'g3': 'tokensxyzzz: RAHASIA504',
                'g4': 'apikeysxyzzz: RAHASIA505',
                'g5': 'xyztokenszz: RAHASIA506',
                'g6': 'otpsxyzz: RAHASIA507',
                'g7': 'jwtsxyzz: RAHASIA508',
                'g8': 'pwdsxyzz: RAHASIA509',
                'vwxyzapikey': 'RAHASIA-MAP61',
                'sessionsxyzzz': 'RAHASIA-MAP62',
                'xyztokenszz': 'RAHASIA-MAP63',
                'otpsxyzz': 'RAHASIA-MAP64',
                'tokenisations': 'tokenisasi4-map',
                'secretaryship': 'sekretariat-map',
                'sessionalities': 'sesional3-map',
                'pinscher': 'anjing-map',
                'j0': 'tokenisations: tokenisasi4',
                'j1': 'secretaryship: sekretariat',
                'j2': 'sessionalities: sesional3',
                'j3': 'pinscher: anjing',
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
      for (final word in [
        'tokenisasi4-map', 'sekretariat-map', 'sesional3-map',
        'anjing-map', 'tokenisations: tokenisasi4',
        'secretaryship: sekretariat',
        'sessionalities: sesional3', 'pinscher: anjing',
      ]) {
        expect(all, contains(word), reason: word);
      }
    });

    test('siklus49 wrap/plural-tail/prefix-head scrub', () {
      // Review silang 48 jarum 1: wrap suffix>=1 prefix 5+
      // (vwxyzapikeyz), prefix+head+ekor (vwxyztokenzz),
      // plural+ekor 6+ (sessionsxyzzzz), head pendek s+6
      // (otpsxyzzz), prefix+head pendek (xyzotpzz/
      // xyotpszz), turunan eksak berikutnya, pemisah/
      // kapital fused. Audit: pinsxyzz ditutup pengecualian
      // eksak pinscher/pinstripe. Keputusan eksak tetap.
      final payload = wrapPayload(
        {
          BackupBundle.library: {
            'myList': [
              {
                'id': 'w13',
                'g0': 'vwxyzapikeyz: RAHASIA601',
                'g1': 'vwxyztokenzz: RAHASIA602',
                'g2': 'vwxyztokenszz: RAHASIA603',
                'g3': 'sessionsxyzzzz: RAHASIA604',
                'g4': 'otpsxyzzz: RAHASIA605',
                'g5': 'xyzotpzz: RAHASIA606',
                'g6': 'xyotpszz: RAHASIA607',
                'g7': 'pinsxyzz: RAHASIA608',
                'g8': 'my_api_key: RAHASIA609',
                'g9': 'api-key: RAHASIA610',
                'ga': 'myApiKey: RAHASIA611',
                'gb': 'vwxyzauthzz: RAHASIA612',
                'gc': 'vwxyzsessionzz: RAHASIA613',
                'vwxyzapikeyz': 'RAHASIA-MAP71',
                'sessionsxyzzzz': 'RAHASIA-MAP72',
                'otpsxyzzz': 'RAHASIA-MAP73',
                'xyzotpzz': 'RAHASIA-MAP74',
                'pinsxyzz': 'RAHASIA-MAP75',
                'my_api_key': 'RAHASIA-MAP76',
                'sessionality': 'sesional4-map',
                'secretaryships': 'sekretariat2-map',
                'pinschers': 'anjing2-map',
                'pinstripe': 'garis-map',
                'footpath': 'jalan-map',
                'hotplate': 'kompor-map',
                'inauthentic': 'palsu-map',
                'procession': 'arak-map',
                'j0': 'sessionality: sesional4',
                'j1': 'secretaryships: sekretariat2',
                'j2': 'pinschers: anjing2',
                'j3': 'pinstripe: garis',
                'j4': 'footpath: jalan',
                'j5': 'hotplate: kompor',
                'j6': 'inauthentic: palsu',
                'j7': 'procession: arak',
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
      for (final word in [
        'sesional4-map', 'sekretariat2-map', 'anjing2-map',
        'garis-map', 'jalan-map', 'kompor-map', 'palsu-map',
        'sessionality: sesional4',
        'secretaryships: sekretariat2',
        'pinschers: anjing2', 'pinstripe: garis',
        'footpath: jalan', 'hotplate: kompor',
        'inauthentic: palsu',
        'arak-map', 'procession: arak',
      ]) {
        expect(all, contains(word), reason: word);
      }
    });

    test('siklus50 head-pendek tanpa batas/pin-tail/turunan', () {
      // Review silang 49 jarum 1: prefix+head-pendek di
      // luar 4/4 (vwxyzotpzz), prefix+pin (vwxyzpin/
      // userpin), over-scrub turunan innocent
      // (authenticity/authority/secretarial/tokenistic),
      // varian pemisah (my.api.key/my api key/API_KEY/
      // ApiKey). Audit: footprint/shotput/footpad/
      // potpourri mengandung otp, intersession, tokenism,
      // hairpin/kingpin/shipping kata pin innocent,
      // private key spasi. Keputusan eksak tetap.
      final payload = wrapPayload(
        {
          BackupBundle.library: {
            'myList': [
              {
                'id': 'w14',
                'g0': 'vwxyzotpzz: RAHASIA701',
                'g1': 'vwxyzotpszz: RAHASIA702',
                'g2': 'vwxyzjwtzz: RAHASIA703',
                'g3': 'vwxyzpwdzz: RAHASIA704',
                'g4': 'vwxyzpin: RAHASIA705',
                'g5': 'userpin: RAHASIA706',
                'g6': 'my.api.key: RAHASIA707',
                'g7': 'my api key: RAHASIA708',
                'g8': 'API_KEY: RAHASIA709',
                'g9': 'ApiKey: RAHASIA710',
                'ga': 'private key: RAHASIA711',
                'gb': '"my api key": "RAHASIA712"',
                'vwxyzotp': 'RAHASIA-MAP81',
                'vwxyzjwt': 'RAHASIA-MAP82',
                'vwxyzpin': 'RAHASIA-MAP83',
                'vwxyzotpzz': 'RAHASIA-MAP84',
                'my.api.key': 'RAHASIA-MAP85',
                'my api key': 'RAHASIA-MAP86',
                'authenticity': 'asli-map',
                'authority': 'wewenang-map',
                'secretarial': 'sekretarial-map',
                'tokenistic': 'simbolik-map',
                'tokenism': 'simbolisme-map',
                'footprint': 'jejak-map',
                'shotput': 'peluru-map',
                'footpad': 'alas-map',
                'potpourri': 'campuran-map',
                'intersession': 'antarsesi-map',
                'hairpin': 'jepit-map',
                'kingpin': 'gembong-map',
                'shipping': 'kirim-map',
                'j0': 'authenticity: asli',
                'j1': 'authority: wewenang',
                'j2': 'secretarial: sekretarial',
                'j3': 'tokenistic: simbolik',
                'j4': 'tokenism: simbolisme',
                'j5': 'footprint: jejak',
                'j6': 'shotput: peluru',
                'j7': 'footpad: alas',
                'j8': 'potpourri: campuran',
                'j9': 'intersession: antarsesi',
                'ja': 'hairpin: jepit',
                'jb': 'kingpin: gembong',
                'jc': 'shipping: kirim',
                'jd': 'public key: publik',
                'je': 'sort key: urut',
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
      for (final word in [
        'asli-map', 'wewenang-map', 'sekretarial-map',
        'simbolik-map', 'simbolisme-map', 'jejak-map',
        'peluru-map', 'alas-map', 'campuran-map',
        'antarsesi-map', 'jepit-map', 'gembong-map',
        'kirim-map', 'authenticity: asli',
        'authority: wewenang', 'secretarial: sekretarial',
        'tokenistic: simbolik', 'tokenism: simbolisme',
        'footprint: jejak', 'shotput: peluru',
        'footpad: alas', 'potpourri: campuran',
        'intersession: antarsesi', 'hairpin: jepit',
        'kingpin: gembong', 'shipping: kirim',
        'public key: publik', 'sort key: urut',
      ]) {
        expect(all, contains(word), reason: word);
      }
    });

    test('siklus51 wrap pin/nama spasi keluarga/turunan', () {
      // Review silang 50 jarum 1: wrap prefix+pin+ekor
      // non-s, nama majemuk ber-spasi + varian pemisah
      // spasi, turunan innocent berikutnya. Keluarga
      // innocent wrap (happiness/spindle/opinion/
      // pineapple) + terrapin/sculpin berdiri eksak.
      final payload = wrapPayload(
        {
          BackupBundle.library: {
            'myList': [
              {
                'id': 'w15',
                'g0': 'vwxyzpinzz: RAHASIA801',
                'g1': 'userpin123: RAHASIA802',
                'g2': 'mypin1234: RAHASIA803',
                'g3': 'access token: RAHASIA804',
                'g4': 'refresh token: RAHASIA805',
                'g5': 'client secret: RAHASIA806',
                'g6': 'session id: RAHASIA807',
                'g7': 'user pin: RAHASIA808',
                'g8': 'my  api  key: RAHASIA809',
                'g9': 'my\tapi\tkey: RAHASIA810',
                'ga': '"private key" : "RAHASIA811"',
                'gb': "'private key': 'RAHASIA812'",
                'vwxyzpinzz': 'RAHASIA-MAP91',
                'userpin123': 'RAHASIA-MAP92',
                'mypin1234': 'RAHASIA-MAP93',
                'access token': 'RAHASIA-MAP94',
                'refresh token': 'RAHASIA-MAP95',
                'client secret': 'RAHASIA-MAP96',
                'session id': 'RAHASIA-MAP97',
                'user pin': 'RAHASIA-MAP98',
                'author': 'penulis-map',
                'authenticities': 'keaslian-map',
                'authorities': 'wewenang2-map',
                'secretarially': 'sekretarial2-map',
                'tokenistically': 'simbolik2-map',
                'terrapin': 'kura-map',
                'terrapins': 'kura2-map',
                'sculpin': 'ikan-map',
                'sculpins': 'ikan2-map',
                'happiness': 'bahagia-map',
                'spindle': 'gelendong-map',
                'opinion': 'pendapat-map',
                'pineapple': 'nanas-map',
                'j0': 'author: penulis',
                'j1': 'authenticities: keaslian',
                'j2': 'authorities: wewenang2',
                'j3': 'secretarially: sekretarial2',
                'j4': 'tokenistically: simbolik2',
                'j5': 'terrapin: kura',
                'j6': 'sculpin: ikan',
                'j7': 'happiness: bahagia',
                'j8': 'spindle: gelendong',
                'j9': 'opinion: pendapat',
                'ja': 'pineapple: nanas',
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
      for (final word in [
        'penulis-map', 'keaslian-map', 'wewenang2-map',
        'sekretarial2-map', 'simbolik2-map', 'kura-map',
        'kura2-map', 'ikan-map', 'ikan2-map',
        'bahagia-map', 'gelendong-map', 'pendapat-map',
        'nanas-map', 'author: penulis',
        'authenticities: keaslian',
        'authorities: wewenang2',
        'secretarially: sekretarial2',
        'tokenistically: simbolik2', 'terrapin: kura',
        'sculpin: ikan', 'happiness: bahagia',
        'spindle: gelendong', 'opinion: pendapat',
        'pineapple: nanas',
      ]) {
        expect(all, contains(word), reason: word);
      }
    });

    test('siklus52 wrap-pin camel/underscore/digit/pemisah', () {
      // Review silang 51 jarum 1: innocent wrap-pin di
      // luar daftar eksak, wrap bocor camel/underscore/
      // digit, pemisah newline/NBSP/tab-kolon/hyphen/dot,
      // turunan innocent berikutnya.
      final payload = wrapPayload(
        {
          BackupBundle.library: {
            'myList': [
              {
                'id': 'w16',
                'g0': 'user_pin123: RAHASIA901',
                'g1': 'myPin1234: RAHASIA902',
                'g2': 'pin123zz: RAHASIA903',
                'g3': 'user123pinzz: RAHASIA904',
                'g4': 'private\nkey: RAHASIA905',
                'g5': 'my\napi\nkey: RAHASIA906',
                'g6': 'private\u00A0key: RAHASIA907',
                'g7': '"private key"\t: "RAHASIA908"',
                'g8': '"private key"  : "RAHASIA909"',
                'g9': 'access-token: RAHASIA910',
                'ga': 'access.token: RAHASIA911',
                'gb': '"private\nkey": "RAHASIA912"',
                'gc': '"private\u00A0key": "RAHASIA913"',
                'gd': 'token123zz: RAHASIA914',
                'ge': 'user123tokenzz: RAHASIA915',
                'gf': 'apikey123zz: RAHASIA916',
                'user_pin123': 'RAHASIA-MAP01',
                'myPin1234': 'RAHASIA-MAP02',
                'pin123zz': 'RAHASIA-MAP03',
                'user123pinzz': 'RAHASIA-MAP04',
                'access-token': 'RAHASIA-MAP05',
                'access.token': 'RAHASIA-MAP06',
                'token123zz': 'RAHASIA-MAP07',
                'apikey123zz': 'RAHASIA-MAP08',
                'spinal': 'tulang-map',
                'opinionated': 'pendapat2-map',
                'pinpoint': 'tepat-map',
                'pinstripe': 'garis-map',
                'shippings': 'kirim2-map',
                'spindles': 'gelendong2-map',
                'opinions': 'pendapat3-map',
                'spinning': 'putar-map',
                'spinner': 'pemutar-map',
                'spinach': 'bayam-map',
                'secretaries': 'sekretaris-map',
                'tokenizer': 'pemilah-map',
                'tokenization': 'tokenisasi-map',
                'authorship': 'kepengarangan-map',
                'sessional': 'sesional-map',
                'j0': 'spinal: tulang',
                'j1': 'opinionated: pendapat2',
                'j2': 'pinpoint: tepat',
                'j3': 'pinstripe: garis',
                'j4': 'shippings: kirim2',
                'j5': 'spindles: gelendong2',
                'j6': 'opinions: pendapat3',
                'j7': 'spinning: putar',
                'j8': 'spinner: pemutar',
                'j9': 'spinach: bayam',
                'ja': 'secretaries: sekretaris',
                'jb': 'tokenizer: pemilah',
                'jc': 'tokenization: tokenisasi',
                'jd': 'authorship: kepengarangan',
                'je': 'sessional: sesional',
                'jf': 'public\nkey: publik2',
                'jg': 'sort\u00A0key: urut2',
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
      for (final word in [
        'tulang-map', 'pendapat2-map', 'tepat-map',
        'garis-map', 'kirim2-map', 'gelendong2-map',
        'pendapat3-map', 'putar-map', 'pemutar-map',
        'bayam-map', 'sekretaris-map', 'pemilah-map',
        'tokenisasi-map', 'kepengarangan-map',
        'sesional-map', 'spinal: tulang',
        'opinionated: pendapat2', 'pinpoint: tepat',
        'pinstripe: garis', 'shippings: kirim2',
        'spindles: gelendong2', 'opinions: pendapat3',
        'spinning: putar', 'spinner: pemutar',
        'spinach: bayam', 'secretaries: sekretaris',
        'tokenizer: pemilah', 'tokenization: tokenisasi',
        'authorship: kepengarangan', 'sessional: sesional',
        'public', 'publik2', 'urut2',
      ]) {
        expect(all, contains(word), reason: word);
      }
    });

    test('siklus53 digit-head camel pemisah-whitespace kolon', () {
      // Review silang 52 jarum 1: head+digit+ekor head
      // lain, camel+digit+ekor, innocent berdigit,
      // pemisah whitespace lain + zero-width, kolon
      // fullwidth, newline/NBSP sebelum kolon, innocent
      // spin/pin berikutnya.
      final payload = wrapPayload(
        {
          BackupBundle.library: {
            'myList': [
              {
                'id': 'w17',
                'g0': 'secret123zz: RAHASIA1001',
                'g1': 'auth123zz: RAHASIA1002',
                'g2': 'session123zz: RAHASIA1003',
                'g3': 'passwd123zz: RAHASIA1004',
                'g4': 'credential123zz: RAHASIA1005',
                'g5': 'myPin123zz: RAHASIA1006',
                'g6': 'userToken123zz: RAHASIA1007',
                'g7': 'apiKey123zz: RAHASIA1008',
                'g8': 'PIN123ZZ: RAHASIA1009',
                'g9': 'api_key123zz: RAHASIA1010',
                'ga': 'accessKey123zz: RAHASIA1011',
                'gb': 'private\vkey: RAHASIA1012',
                'gc': 'private\fkey: RAHASIA1013',
                'gd': 'private\u2003key: RAHASIA1014',
                'ge': 'private\u202Fkey: RAHASIA1015',
                'gf': 'private\u200Bkey: RAHASIA1016',
                'gg': 'my\u2003api\u2003key: RAHASIA1017',
                'gh': 'token\uFF1A RAHASIA1018',
                'gi': 'private key\uFF1A RAHASIA1019',
                'gj': '"private key"\uFF1A "RAHASIA1020"',
                'gk': '"private key"\n: "RAHASIA1021"',
                'gl': '"private key"\u00A0: "RAHASIA1022"',
                'gm': '"private\vkey": "RAHASIA1023"',
                'gn': '"private\u2003key": "RAHASIA1024"',
                'go': 'token\uFF1DRAHASIA1025',
                'secret123zz': 'RAHASIA-MAP11',
                'auth123zz': 'RAHASIA-MAP12',
                'session123zz': 'RAHASIA-MAP13',
                'passwd123zz': 'RAHASIA-MAP14',
                'credential123zz': 'RAHASIA-MAP15',
                'myPin123zz': 'RAHASIA-MAP16',
                'userToken123zz': 'RAHASIA-MAP17',
                'apiKey123zz': 'RAHASIA-MAP18',
                'PIN123ZZ': 'RAHASIA-MAP19',
                'api_key123zz': 'RAHASIA-MAP20',
                'accessKey123zz': 'RAHASIA-MAP21',
                'spinal1': 'tulang1-map',
                'shipping2': 'kirim3-map',
                'author123': 'penulis3-map',
                'spinster': 'perawan-map',
                'spinsters': 'perawan2-map',
                'spinnaker': 'layar-map',
                'spinnakers': 'layar2-map',
                'pincushion': 'bantalan-map',
                'pincushions': 'bantalan2-map',
                'pincer': 'capit-map',
                'pincers': 'capit2-map',
                'opinionatedly': 'pendapat4-map',
                'j0': 'spinal1: tulang1',
                'j1': 'shipping2: kirim3',
                'j2': 'author123: penulis3',
                'j3': 'spinster: perawan',
                'j4': 'spinnaker: layar',
                'j5': 'pincushion: bantalan',
                'j6': 'pincer: capit',
                'j7': 'opinionatedly: pendapat4',
                'j8': 'public\vkey: publik3',
                'j9': 'sort\u2003key: urut3',
                'ja': 'theme\uFF1Adark3',
                'jb': 'public\u200Bkey: publik4',
                'jc': 'theme\uFF1Ddark4',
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
      for (final word in [
        'tulang1-map', 'kirim3-map', 'penulis3-map',
        'perawan-map', 'perawan2-map', 'layar-map',
        'layar2-map', 'bantalan-map', 'bantalan2-map',
        'capit-map', 'capit2-map', 'pendapat4-map',
        'spinal1: tulang1', 'shipping2: kirim3',
        'author123: penulis3', 'spinster: perawan',
        'spinnaker: layar', 'pincushion: bantalan',
        'pincer: capit', 'opinionatedly: pendapat4',
        'publik3', 'urut3', 'dark3', 'publik4', 'dark4',
      ]) {
        expect(all, contains(word), reason: word);
      }
    });

    test('siklus54 pair-digit fullwidth format kolon-varian', () {
      // Review silang 53 jarum 1: pair head lain + digit,
      // plural/pemisah sebelum digit, digit+huruf
      // fullwidth, zero-width di dalam head, format lain
      // antar segmen + sebelum kolon, kolon varian,
      // equals JSON fullwidth, passkey (keputusan:
      // kredensial, judge), innocent pair/berdigit/spin.
      final payload = wrapPayload(
        {
          BackupBundle.library: {
            'myList': [
              {
                'id': 'w18',
                'g0': 'privateKey123zz: RAHASIA2001',
                'g1': 'secretKey123zz: RAHASIA2002',
                'g2': 'masterKey123zz: RAHASIA2003',
                'g3': 'signingKey123zz: RAHASIA2004',
                'g4': 'clientSecret123zz: RAHASIA2005',
                'g5': 'accessToken123zz: RAHASIA2006',
                'g6': 'refreshToken123zz: RAHASIA2007',
                'g7': 'apiSecret123zz: RAHASIA2008',
                'g8': 'apiKeys123zz: RAHASIA2009',
                'g9': 'apiKey_123zz: RAHASIA2010',
                'ga': 'apiKey-123zz: RAHASIA2011',
                'gb': 'token\uFF11\uFF12\uFF13zz: RAHASIA2012',
                'gc': '\uFF54\uFF4F\uFF4B\uFF45\uFF4E\uFF1A RAHASIA2013',
                'gd': 'tok\u200Ben: RAHASIA2014',
                'ge': 'priv\u200Bate key: RAHASIA2015',
                'gf': 'private\u2060key: RAHASIA2016',
                'gg': 'private\uFEFFkey: RAHASIA2017',
                'gh': 'private\u00ADkey: RAHASIA2018',
                'gi': 'private\u3000key: RAHASIA2019',
                'gj': 'private\u205Fkey: RAHASIA2020',
                'gk': 'private\u1680key: RAHASIA2021',
                'gl': '"private key"\u2060: "RAHASIA2022"',
                'gm': '"private key"\u00AD: "RAHASIA2023"',
                'gn': '"private key"\u3000: "RAHASIA2024"',
                'go': 'token\uFE55 RAHASIA2025',
                'gp': 'token\u02D0 RAHASIA2026',
                'gq': '"token"\uFF1D"RAHASIA2027"',
                'gr': 'passkey123: RAHASIA2028',
                'gs': '"tok\u200Ben": "RAHASIA2029"',
                'gt': '"private\u2060key": "RAHASIA2030"',
                'privateKey123zz': 'RAHASIA-MAP31',
                'secretKey123zz': 'RAHASIA-MAP32',
                'masterKey123zz': 'RAHASIA-MAP33',
                'signingKey123zz': 'RAHASIA-MAP34',
                'clientSecret123zz': 'RAHASIA-MAP35',
                'accessToken123zz': 'RAHASIA-MAP36',
                'refreshToken123zz': 'RAHASIA-MAP37',
                'apiSecret123zz': 'RAHASIA-MAP38',
                'apiKeys123zz': 'RAHASIA-MAP39',
                'apiKey_123zz': 'RAHASIA-MAP40',
                'token\uFF11\uFF12\uFF13zz': 'RAHASIA-MAP41',
                '\uFF54\uFF4F\uFF4B\uFF45\uFF4E': 'RAHASIA-MAP42',
                'tok\u200Ben': 'RAHASIA-MAP43',
                'passkey123': 'RAHASIA-MAP44',
                'passkey': 'RAHASIA-MAP45',
                'monkey123': 'monyet-map',
                'donkey123': 'keledai-map',
                'keyboard123': 'papan-map',
                'keystone123': 'batu-map',
                'hotkey123': 'pintasan-map',
                'publicKeys123': 'publik5-map',
                'spinal1zz': 'tulang1zz-map',
                'author123zz': 'penulis3zz-map',
                'secretary123': 'sekretaris3-map',
                'secretary123zz': 'sekretaris3zz-map',
                'spindrift': 'buis-map',
                'spineless': 'lembek-map',
                'spinet': 'harpsikord-map',
                'pinpointed': 'tepat2-map',
                'j0': 'monkey123: monyet',
                'j1': 'donkey123: keledai',
                'j2': 'keyboard123: papan',
                'j3': 'keystone123: batu',
                'j4': 'hotkey123: pintasan',
                'j5': 'publicKeys123: publik5',
                'j6': 'spinal1zz: tulang1zz',
                'j7': 'author123zz: penulis3zz',
                'j8': 'secretary123: sekretaris3',
                'j9': 'secretary123zz: sekretaris3zz',
                'ja': 'spindrift: buis',
                'jb': 'spineless: lembek',
                'jc': 'spinet: harpsikord',
                'jd': 'pinpointed: tepat2',
                'je': 'theme\uFE55dark5',
                'jf': 'theme\u02D0dark6',
                'jg': 'public\u2060key: publik6',
                'jh': 'sort\u3000key: urut4',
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
      for (final word in [
        'monyet-map', 'keledai-map', 'papan-map',
        'batu-map', 'pintasan-map', 'publik5-map',
        'tulang1zz-map', 'penulis3zz-map',
        'sekretaris3-map', 'sekretaris3zz-map',
        'buis-map', 'lembek-map', 'harpsikord-map',
        'tepat2-map',
        'monkey123: monyet', 'donkey123: keledai',
        'keyboard123: papan', 'keystone123: batu',
        'hotkey123: pintasan', 'publicKeys123: publik5',
        'spinal1zz: tulang1zz', 'author123zz: penulis3zz',
        'secretary123: sekretaris3',
        'secretary123zz: sekretaris3zz',
        'spindrift: buis', 'spineless: lembek',
        'spinet: harpsikord', 'pinpointed: tepat2',
        'dark5', 'dark6', 'publik6', 'urut4',
      ]) {
        expect(all, contains(word), reason: word);
      }
    });


    test('siklus55 format bidi vs tag confusable escape-json', () {
      // Review silang 54 jarum 1: format belum di kelas
      // (ZWNJ/ZWJ/bidi/VS/tag/combining) di dalam head +
      // antar segmen + sebelum kolon, confusable
      // non-fullwidth (Cyrillic/Greek/mathematical/
      // circled/superscript), escape JSON unicode;
      // innocent ter-fold tetap berdiri.
      final payload = wrapPayload(
        {
          BackupBundle.library: {
            'myList': [
              {
                'id': 'w19',
                'h0': 'tok\u200Cen: RAHASIA3001',
                'h1': 'tok\u200Den: RAHASIA3002',
                'h2': 'tok\u061Cen: RAHASIA3003',
                'h3': 'tok\u200Een: RAHASIA3004',
                'h4': 'tok\u200Fen: RAHASIA3005',
                'h5': 'tok\u202Aen: RAHASIA3006',
                'h6': 'tok\u202Ben: RAHASIA3007',
                'h7': 'tok\u202Cen: RAHASIA3008',
                'h8': 'tok\u202Den: RAHASIA3009',
                'h9': 'tok\u202Een: RAHASIA3010',
                'ha': 'tok\u2066en: RAHASIA3011',
                'hb': 'tok\u2067en: RAHASIA3012',
                'hc': 'tok\u2068en: RAHASIA3013',
                'hd': 'tok\u2069en: RAHASIA3014',
                'he': 'tok\u180Een: RAHASIA3015',
                'hf': 'tok\uFE0Fen: RAHASIA3016',
                'hg': 'tok\u{E0001}en: RAHASIA3017',
                'hh': 'tok\u{E007F}en: RAHASIA3018',
                'hi': 'tok\u0301en: RAHASIA3019',
                'hj': 'private\u200Ckey: RAHASIA3020',
                'hk': 'private\u202Ekey: RAHASIA3021',
                'hl': 'token\u200C: RAHASIA3022',
                'hm': 'token\uFE0F: RAHASIA3023',
                'hn': '"tok\u200Den": "RAHASIA3024"',
                'ho': 't\u043Eken: RAHASIA3025',
                'hp': 't\u03BFken: RAHASIA3026',
                'hq': 'p\u0430ssword: RAHASIA3027',
                'hr': 's\u0435cret: RAHASIA3028',
                'hs': '\u{1D42D}\u{1D428}\u{1D424}\u{1D41E}\u{1D427}: RAHASIA3029',
                'ht': '\u24E3\u24DE\u24DA\u24D4\u24DD: RAHASIA3030',
                'hu': 'token\u2460\u2461\u2462zz: RAHASIA3031',
                'hv': 'token\u00B9\u00B2\u00B3zz: RAHASIA3032',
                'hw': '"\\u0074oken":"RAHASIA3033"',
                'hx': '"tok\\u0065n":"RAHASIA3034"',
                'hy': '\\u0074oken: RAHASIA3035',
                'hz': '?tok\\u0065n=RAHASIA3036&w=1',
                'tok\u200Cen': 'RAHASIA-MAP51',
                'tok\u202Een': 'RAHASIA-MAP52',
                'tok\uFE0Fen': 'RAHASIA-MAP53',
                'tok\u{E0001}en': 'RAHASIA-MAP54',
                'tok\u0301en': 'RAHASIA-MAP55',
                't\u043Eken': 'RAHASIA-MAP56',
                't\u03BFken': 'RAHASIA-MAP57',
                '\u{1D42D}\u{1D428}\u{1D424}\u{1D41E}\u{1D427}': 'RAHASIA-MAP58',
                '\u24E3\u24DE\u24DA\u24D4\u24DD': 'RAHASIA-MAP59',
                'token\u2460\u2461\u2462zz': 'RAHASIA-MAP60',
                'tok\\u0065n': 'RAHASIA-MAP61',
                'public\u200Ckey': 'publik7-map',
                'mon\u200Ckey123': 'monyet7-map',
                '\u0430uthor123zz': 'penulis7-map',
                's\u0435cretary123zz': 'sekretaris7-map',
                'j0': 'public\u200Ckey: publik7',
                'j1': 'sort\u202Ekey: urut7',
                'j2': 'theme\uFE0F: gelap7',
                'j3': 'mon\u200Ckey123: monyet7',
                'j4': '\u0430uthor123zz: penulis7',
                'j5': 's\u0435cretary123zz: sekretaris7',
                'j6': '"\\u0061uthor":"penulis7-json"',
                'j7': 'keyboard\u200C123: papan7',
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
      for (final word in [
        'publik7-map', 'monyet7-map', 'penulis7-map',
        'sekretaris7-map', 'publik7', 'urut7', 'gelap7',
        'monyet7', 'penulis7', 'sekretaris7',
        'penulis7-json', 'papan7',
      ]) {
        expect(all, contains(word), reason: word);
      }
    });


    test('siklus56 kolon equals passkey plural vs escape', () {
      // Review silang 55 jarum 1: kolon/equals varian,
      // kunci tak-terkutip/kutip-tunggal, passkey varian
      // + plural head, innocent turkey/keylime + ekor
      // >3 huruf, keputusan keychain123 judge, VS
      // supplement/small caps/escape lain.
      final payload = wrapPayload(
        {
          BackupBundle.library: {
            'myList': [
              {
                'id': 'w20',
                'h0': 'token\u2236 RAHASIA4001',
                'h1': 'token\u02F8 RAHASIA4002',
                'h2': 'token:= RAHASIA4003',
                'h3': 'token=> RAHASIA4004',
                'h4': 'token\uFF1DRAHASIA4005',
                'h5': 'apiKey\uFF3F123zz: RAHASIA4006',
                'h6': 'apiKey\uFF0D123zz: RAHASIA4007',
                'h7': 'apiKey.123zz: RAHASIA4008',
                'h8': 'apiKey/123zz: RAHASIA4009',
                'h9': 'apiKey#123zz: RAHASIA4010',
                'ha': '{token: RAHASIA4011}',
                'hb': "{'token': 'RAHASIA4012'}",
                'hc': 'passkeys123zz: RAHASIA4013',
                'hd': 'passKey123zz: RAHASIA4014',
                'he': 'pass-key: RAHASIA4015',
                'hf': 'pass_key: RAHASIA4016',
                'hg': 'tokens123zz: RAHASIA4017',
                'hh': 'passwords123zz: RAHASIA4018',
                'hi': 'secrets123zz: RAHASIA4019',
                'hj': 'tok\u{E0100}en: RAHASIA4020',
                'hk': 'tok\u180Ben: RAHASIA4021',
                'hl': 'tok\u034Fen: RAHASIA4022',
                'hm': 'tok\uFFF9en: RAHASIA4023',
                'hn': 'tok\u{E0020}en: RAHASIA4024',
                'ho': '\u1D1Boken: RAHASIA4025',
                'hp': '\u13D6oken: RAHASIA4026',
                'hq': 't\u0585ken: RAHASIA4027',
                'hr': 'token1\uFE0F\u20E3zz: RAHASIA4028',
                'hs': 'token\u{1D7CF}zz: RAHASIA4029',
                'ht': r'\U00000074oken: RAHASIA4030',
                'hu': r'\u{74}oken: RAHASIA4031',
                'hv': r'\uD835\uDC2Doken: RAHASIA4032',
                'hw': r'token\u003a RAHASIA4033',
                'hx': '&#116;oken: RAHASIA4034',
                'hy': '%74oken: RAHASIA4035',
                'hz': 'keychain123: RAHASIA4036',
                'i0': 'keychain123zz: RAHASIA4037',
                'passkeys123zz': 'RAHASIA-MAP71',
                'tokens123zz': 'RAHASIA-MAP72',
                'tok\u{E0100}en': 'RAHASIA-MAP73',
                '\u1D1Boken': 'RAHASIA-MAP74',
                'keychain123': 'RAHASIA-MAP75',
                '&#116;oken': 'RAHASIA-MAP76',
                r'\u{74}oken': 'RAHASIA-MAP77',
                'apiKey\uFF3F123zz': 'RAHASIA-MAP78',
                'turkey123': 'kalkun8-map',
                'keylime123': 'jeruk8-map',
                'j0': 'turkey123: kalkun8',
                'j1': 'donkeys123: keledai8',
                'j2': 'keyboards123: papan8',
                'j3': 'keylime123: jeruk8',
                'j4': 'secretaries123: sekretaris8',
                'j5': 'spinal1zzzz: tulang8',
                'j6': 'secretary123zzzz: sekretaris8zz',
                'j7': 'a\u0301uthor123zz: penulis8',
                'j8': 'tokenizer123zz: pemilah8',
                'j9': 'secretariat123zz: sekretariat8',
                'ja': 'theme\u2236 gelap8',
                'jb': 'public\uFF3Fkey123: publik8',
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
      for (final word in [
        'kalkun8-map', 'jeruk8-map', 'kalkun8',
        'keledai8', 'papan8', 'jeruk8', 'sekretaris8',
        'tulang8', 'sekretaris8zz', 'penulis8',
        'pemilah8', 'sekretariat8', 'gelap8', 'publik8',
      ]) {
        expect(all, contains(word), reason: word);
      }
    });

    test('siklus57 kolon format head innocent escape', () {
      // Review silang 56 jarum 1: kolon/equals lain,
      // format env/INI/TOML/XML/fragment, head lain,
      // innocent keystone/authority/passwordless nol
      // over-scrub, format/confusable/escape lain.
      // Keputusan tertulis: passcode/passphrase/totp/
      // sessionid/authorization-digit/bearer-digit/
      // keys+digit judge; bare keys + passwordless +
      // secretive innocent (deskriptor, bukan materi).
      final payload = wrapPayload(
        {
          BackupBundle.library: {
            'myList': [
              {
                'id': 'w21',
                'h0': 'token\uA789 RAHASIA5001',
                'h1': 'token\uFE13 RAHASIA5002',
                'h2': 'token\u02D0 RAHASIA5003',
                'h3': 'token\uFF1A RAHASIA5004',
                'h4': 'token=: RAHASIA5005',
                'h5': 'token\u21D2 RAHASIA5006',
                'h6': 'token\u2248 RAHASIA5007',
                'h7': 'token\u2192 RAHASIA5008',
                'h8': 'token ;: RAHASIA5009',
                'h9': 'token |: RAHASIA5010',
                'ha': 'token\t: RAHASIA5011',
                'hb': 'token : RAHASIA5012',
                'hc': 'export TOKEN=RAHASIA5013',
                'hd': 'export TOKEN = RAHASIA5014',
                'he': 'token = RAHASIA5015',
                'hf': 'token= RAHASIA5016',
                'hg': 'token =RAHASIA5017',
                'hh': '[auth]\ntoken = "RAHASIA5018"',
                'hi': 'auth.token = "RAHASIA5019"',
                'hj': '<token>RAHASIA5020</token>',
                'hk': '<x token="RAHASIA5021"/>',
                'hl': '#token=RAHASIA5022',
                'hm': 'passcode123zz: RAHASIA5023',
                'hn': 'passphrase123zz: RAHASIA5024',
                'ho': 'otp123zz: RAHASIA5025',
                'hp': 'totp123zz: RAHASIA5026',
                'hq': 'privatekey123zz: RAHASIA5027',
                'hr': 'accesstoken123zz: RAHASIA5028',
                'hs': 'refreshtoken123zz: RAHASIA5029',
                'ht': 'sessionid123zz: RAHASIA5030',
                'hu': 'cookie123zz: RAHASIA5031',
                'hv': 'credentials123zz: RAHASIA5032',
                'hw': 'authorization123zz: RAHASIA5033',
                'hx': 'bearer123zz: RAHASIA5034',
                'hy': 'keys123zz: RAHASIA5035',
                'hz': 'turkey123tokenzz: RAHASIA5036',
                'i0': 'secretary123passwordzz: RAHASIA5037',
                'i1': 'tok\u2061en: RAHASIA5038',
                'i2': 'tok\u206Aen: RAHASIA5039',
                'i3': 'tok\uFE00en: RAHASIA5040',
                'i4': 'tok\u00ADen: RAHASIA5041',
                'i5': 'tok\u2060en: RAHASIA5042',
                'i6': '\u1D57oken: RAHASIA5043',
                'i7': '\u{1F183}oken: RAHASIA5044',
                'i8': '\u{1F1F9}oken: RAHASIA5045',
                'i9': '\u24AFoken: RAHASIA5046',
                'ia': '\u017Fecret: RAHASIA5047',
                'ib': r'\x74oken: RAHASIA5048',
                'ic': r'\164oken: RAHASIA5049',
                'ik': r'&#x74;oken: RAHASIA5050',
                'il': 'token%3a RAHASIA5051',
                'im': '%2574oken: RAHASIA5052',
                'ig': r'\\u0074oken: RAHASIA5053',
                'ih': r'\74 oken: RAHASIA5054',
                'passcode123zz': 'RAHASIA-MAP91',
                'passphrase123zz': 'RAHASIA-MAP92',
                'sessionid123zz': 'RAHASIA-MAP93',
                'bearer123zz': 'RAHASIA-MAP94',
                'keys123zz': 'RAHASIA-MAP95',
                'tok\u2061en': 'RAHASIA-MAP96',
                '\u1D57oken': 'RAHASIA-MAP97',
                '\u{1F183}oken': 'RAHASIA-MAP98',
                r'\x74oken': 'RAHASIA-MAP99',
                r'\164oken': 'RAHASIA-MAP9a',
                r'\74 oken': 'RAHASIA-MAP9b',
                'secretive123': 'diam9-map',
                'passwordless123': 'tanpa9-map',
                'authority123': 'wewenang9-map',
                'keystone123zz': 'batu9zz-map',
                'keyword123zz': 'kata9zz-map',
                'j0': 'keystone123: batu9',
                'j1': 'keynote123: pidato9',
                'j2': 'keyword123: kata9',
                'j3': 'authority123: wewenang9',
                'j4': 'authentic123: asli9',
                'j5': 'secretive123: diam9',
                'j6': 'passwordless123: tanpa9',
                'j7': 'keystone123zz: batu9zz',
                'j8': 'authority123zz: wewenang9zz',
                'j9': 'secretive123zz: diam9zz',
                'ja': 'passwordless123zz: tanpa9zz',
                'jb': 'keys: kunci9',
                'jc': 'theme = gelap9',
                'jd': 'public_key = publik9',
                'je': '<theme>gelap9xml</theme>',
                'jf': '<author>penulis9xml</author>',
                'jg': 'theme\uA789 gelap9kolon',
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
      for (final word in [
        'diam9-map', 'tanpa9-map', 'wewenang9-map',
        'batu9zz-map', 'kata9zz-map', 'batu9',
        'pidato9', 'kata9', 'wewenang9', 'asli9',
        'diam9', 'tanpa9', 'batu9zz', 'wewenang9zz',
        'diam9zz', 'tanpa9zz', 'kunci9', 'gelap9',
        'publik9', 'gelap9xml', 'penulis9xml',
        'gelap9kolon',
      ]) {
        expect(all, contains(word), reason: word);
      }
    });

    test('siklus58 newline format confusable XML head escape', () {
      // Review silang 57 jarum 1: newline sebelum
      // kolon, format U+2062-2064/U+206B-206F +
      // U+180E/U+061C/bidi isolate, confusable
      // Deseret/Osage/Georgian + ligatur + fullwidth,
      // spaced-equals nama ter-fold/terkutip/YAML,
      // equals fullwidth berjarak, INI section,
      // komentar ekor, XML atribut kutip tunggal/
      // tanpa kutip/namespace/CDATA, head varian
      // pemisah + plural baru, bare authorization/
      // bearer, innocent digit-di-tengah sisa +
      // frasa innocent, escape &colon;/persen
      // equals/CSS ganda. Keputusan tertulis:
      // pass+code/pass+phrase pasangan segmen
      // kredensial seperti passcode/passphrase;
      // bare authorization judge, bearer + nilai
      // berbentuk token judge, bearer + kata prosa
      // pendek berdiri; passwordless auth adalah
      // frasa deskriptor innocent (auth di belakang
      // passwordless bukan materi), authority
      // figure innocent.
      final payload = wrapPayload(
        {
          BackupBundle.library: {
            'myList': [
              {
                'id': 'w22',
                'h0': 'token\n: RAHASIA6001',
                'h1': 'tok\u2062en: RAHASIA6002',
                'h2': 'tok\u2063en: RAHASIA6003',
                'h3': 'tok\u2064en: RAHASIA6004',
                'h4': 'tok\u206Ben: RAHASIA6005',
                'h5': 'tok\u206Fen: RAHASIA6006',
                'h6': 'tok\u180Een: RAHASIA6007',
                'h7': 'tok\u061Cen: RAHASIA6008',
                'h8': 'tok\u2066en: RAHASIA6009',
                'h9': 'tok\u2069en: RAHASIA6010',
                'ha': '\u{1043B}\u{10432}\u{1043F}\u{1042F}\u{1044C}: RAHASIA6011',
                'hb': '\u{104F0}\u{104EA}\u{104E4}\u{104DF}\u{104E9}: RAHASIA6012',
                'hc': '\u10D7\u10DD\u10D9\u10D4\u10DC: RAHASIA6013',
                'hd': 'pa\u00DFword: RAHASIA6014',
                'he': '\uFF54\uFF4F\uFF4B\uFF45\uFF4E: RAHASIA6015',
                'hf': '\u1D57oken = RAHASIA6016',
                'hg': 't\u043Eken = RAHASIA6017',
                'hh': '"token" = RAHASIA6018',
                'hi': "'token': RAHASIA6019",
                'hj': 'token \uFF1D RAHASIA6020',
                'hk': '[auth]\ntoken=RAHASIA6021',
                'hl': '[auth]\ntoken = RAHASIA6022',
                'hm': 'token = RAHASIA6023 # komentar6',
                'hn': "<x token='RAHASIA6024'/>",
                'ho': '<x token=RAHASIA6025/>',
                'hp': '<x:token>RAHASIA6026</x:token>',
                'hq': '<token><![CDATA[RAHASIA6027]]></token>',
                'hr': '<x:token lang="en">RAHASIA6028</x:token>',
                'hs': 'pass_code123zz: RAHASIA6029',
                'ht': 'pass-code123zz: RAHASIA6030',
                'hu': 'pass_phrase123zz: RAHASIA6031',
                'hv': 'session_id123zz: RAHASIA6032',
                'hw': 'access_token123zz: RAHASIA6033',
                'hx': 'passcodes123zz: RAHASIA6034',
                'hy': 'totps123zz: RAHASIA6035',
                'hz': 'passphrases123zz: RAHASIA6036',
                'i0': 'sessionids123zz: RAHASIA6037',
                'i1': 'authorization: RAHASIA6038',
                'i2': 'bearer RAHASIA6039x9',
                'i3': 'token&colon; RAHASIA6040',
                'i4': 'token%3DRAHASIA6041',
                'i5': 'token%3dRAHASIA6042',
                'i6': r'\74 \6f ken: RAHASIA6043',
                'i7': r'\000074oken: RAHASIA6044',
                'pass_code123zz': 'RAHASIA-MAP61',
                'pass_phrase123zz': 'RAHASIA-MAP62',
                'session_id123zz': 'RAHASIA-MAP63',
                'access_token123zz': 'RAHASIA-MAP64',
                'passcodes123zz': 'RAHASIA-MAP65',
                'totps123zz': 'RAHASIA-MAP66',
                'tok\u2062en': 'RAHASIA-MAP67',
                '\u{1043B}oken': 'RAHASIA-MAP68',
                '\u{104F0}oken': 'RAHASIA-MAP69',
                '\u10D7oken': 'RAHASIA-MAP6a',
                'pa\u00DFword': 'RAHASIA-MAP6b',
                '\uFF54\uFF4F\uFF4B\uFF45\uFF4E': 'RAHASIA-MAP6c',
                'keynote123zz': 'pidato6zz-map',
                'keyword123zz': 'kata6zz-map',
                'authentic123zz': 'asli6zz-map',
                'passwordless auth': 'tanpa6auth-map',
                'authority figure': 'wewenang6-map',
                'j0': 'keynote123zz: pidato6zz',
                'j1': 'keyword123zz: kata6zz',
                'j2': 'authentic123zz: asli6zz',
                'j3': 'passwordless auth: tanpa6auth',
                'j4': 'authority figure: wewenang6',
                'j5': 'theme\n: gelap6nl',
                'j6': 'keynote = pidato6eq',
                'j7': '<x:theme>gelap6ns</x:theme>',
                'j8': '<theme><![CDATA[gelap6cd]]></theme>',
                'j9': 'public_key = publik6 # komentar6b',
                'ja': 'bearer of6',
                'jb': 'pro\uFB01le123: profil6',
                'jc': 'pa\uFB06a123: pasta6',
                'jd': '\u10D7\u10D4\u10DB\u10D0123: tema6',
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
      for (final word in [
        'komentar6', 'pidato6zz-map', 'kata6zz-map',
        'asli6zz-map', 'tanpa6auth-map', 'wewenang6-map',
        'pidato6zz', 'kata6zz', 'asli6zz', 'tanpa6auth',
        'wewenang6', 'gelap6nl', 'pidato6eq', 'gelap6ns',
        'gelap6cd', 'publik6', 'komentar6b', 'of6',
        'profil6', 'pasta6', 'tema6',
      ]) {
        expect(all, contains(word), reason: word);
      }
    });


    test('siklus58 jarum59 escape ganda XML kapital bare', () {
      // Jarum59 belum terprobe di siklus58: persen
      // equals bare ganda, CSS dua lapis + pendek
      // tanpa terminator + 6 digit ganda, entity
      // colon rapat, XML atribut/namespace-CDATA/
      // kapital, confusable kapital Deseret/Osage/
      // Georgian, pass code/phrase berjarak, bare
      // authorization nilai token, kapital sharp-s.
      // Innocent: persen equals innocent, entity
      // colon innocent, XML theme namespace, pass
      // grade, authorization required, passwordless
      // authentication, bearer/basic prosa berdigit,
      // ligatur ffi, Georgian kapital tema.
      // Keputusan tertulis: bare authorization hanya
      // judge nilai berbentuk token (kapital+digit/
      // simbol/campur); kata prosa berdigit berdiri.
      final payload = wrapPayload(
        {
          BackupBundle.library: {
            'myList': [
              {
                'id': 'w23',
                'a0': 'token%253DRAHASIA7001',
                'a1': r'\5c 74oken: RAHASIA7002',
                'a2': r'\74oken: RAHASIA7003',
                'a3': 'token&colon;RAHASIA7004',
                'a4': '<token lang="en">RAHASIA7005</token>',
                'a5': '<x:token><![CDATA[RAHASIA7006]]></x:token>',
                'a6': '\u{10413}\u{1040A}\u{10417}\u{10407}\u{10424}: RAHASIA7007',
                'a7': '\u{104C8}\u{104C2}\u{104BC}\u{104B7}\u{104C1}: RAHASIA7008',
                'a8': '\u10A7\u10AD\u10A9\u10A4\u10AC: RAHASIA7009',
                'a9': 'pass code123zz: RAHASIA7010',
                'aa': 'pass phrase123zz: RAHASIA7011',
                'ab': 'authorization RAHASIA7012',
                'ac': '<TOKEN>RAHASIA7013</TOKEN>',
                'ad': 'pa\u1E9Eword: RAHASIA7014',
                'ae': r'\000074\00006fken: RAHASIA7015',
                'af': 'token%3DRAHASIA7016 # komentar7',
                'ag': 'pass code123zz = RAHASIA7017',
                'ah': 'pass grade7 = lulus7b',
                r'\5c 74oken': 'RAHASIA-MAP71',
                r'\74oken': 'RAHASIA-MAP72',
                'pass code123zz': 'RAHASIA-MAP73',
                '\u{10413}oken': 'RAHASIA-MAP74',
                'pa\u1E9Eword': 'RAHASIA-MAP75',
                'passwordless authentication': 'tanpa7auth-map',
                'b0': 'genre%3Daksi7',
                'b1': 'theme%253Dgelap7',
                'b2': 'theme&colon; gelap7b',
                'b3': '<x:theme lang="en">gelap7c</x:theme>',
                'b4': 'pass grade7: lulus7',
                'b5': 'authorization required7',
                'b6': 'passwordless authentication: tanpa7auth',
                'b7': 'bearer the7',
                'b8': 'basic law7',
                'b9': 'o\uFB03ce123: kantor7',
                'ba': '\u10A7\u10A4\u10AB\u10A0123: tema7',
                'bb': 'passwordless auth=tanpa7eq',
                'bc': 'passwordless auth = tanpa7eq2',
                'bd': 'passwordless auth&#58; tanpa7ent',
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
      for (final word in [
        'aksi7', 'gelap7', 'gelap7b', 'gelap7c', 'lulus7',
        'required7', 'tanpa7auth', 'tanpa7auth-map', 'the7',
        'law7', 'kantor7', 'tema7', 'komentar7', 'lulus7b',
        'tanpa7eq', 'tanpa7eq2', 'tanpa7ent',
      ]) {
        expect(all, contains(word), reason: word);
      }
    });

    test('siklus67 jarum67 equals-scheme proxy skema-asing map yaml', () {
      final payload = wrapPayload(
        {
          BackupBundle.library: {
            'myList': [
              {
                'id': 'w67',
                'a0': 'proxy-authorization = Bearer RAHASIA6701',
                'a1': 'x-authorization = Bearer RAHASIA6702',
                'a2': 'proxy-authorization=FooScheme RAHASIA6703',
                'a3': 'x-authorization:=FooScheme RAHASIA6704',
                'a4': 'authorization=FooScheme RAHASIA6705',
                'a5': 'authorization = FooScheme RAHASIA6706',
                'a6': 'token = Bearer RAHASIA6707',
                'a7': 'secret:="Bearer RAHASIA6708"',
                'a8': "secret:='q7z67'",
                'a9': '{authorization=Bearer RAHASIA6709, theme=dark6709}',
                'b0': 'authorization: Bearer RAHASIA6710\ntheme: dark6710',
                'b1': "{'authorization': 'Bearer RAHASIA6711'}",
                'b2': 'authorization: FooScheme RAHASIA6712',
                'b3': '{token: Bearer RAHASIA6713}',
                'b4': 'proxy-authorization: FooScheme RAHASIA6714',
                'b5': 'authorization="FooScheme RAHASIA6715"',
                'b6': 'token="Bearer RAHASIA6716"',
                'c0': 'authorization required6717',
                'c1': 'token economy6718',
                'c2': 'basic law6719',
                'c3': '{theme: dark6720}',
                'c4': 'theme: dark6721',
                'c5': 'note: token economy6722',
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
      expect(all, isNot(contains('RAHASIA67')));
      expect(all, isNot(contains('q7z67')));
      for (final word in [
        'dark6709', 'dark6710', 'required6717', 'economy6718',
        'law6719', 'dark6720', 'dark6721', 'economy6722',
      ]) {
        expect(all, contains(word), reason: word);
      }
    });

    test('probe siklus69 jarum69 equals-scheme underscore skema-aneh', () {
      final payload = wrapPayload(
        {
          BackupBundle.library: {
            'myList': [
              {
                'id': 'w69',
                'a0': 'proxy_authorization=Bearer RAHASIA6901',
                'a1': 'x_authorization = Bearer RAHASIA6902',
                'a2': 'api_key=Bearer RAHASIA6903',
                'a3': 'authorization=X RAHASIA6904',
                'a4': 'authorization=My.Scheme RAHASIA6905',
                'a5': 'authorization=Bearer\nRAHASIA6906',
                'c0': 'authorization required6907',
                'c1': 'token economy6908',
                'c2': 'theme: dark6909',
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
      expect(all, isNot(contains('RAHASIA69')));
      for (final word in ['required6907', 'economy6908', 'dark6909']) {
        expect(all, contains(word), reason: word);
      }
    });

    test('probe siklus70 jarum70 equals-scheme CRLF camel NBSP', () {
      final payload = wrapPayload(
        {
          BackupBundle.library: {
            'myList': [
              {
                'id': 'w70',
                'a0': 'authorization = Bearer\r\nRAHASIA70a',
                'a1': 'proxyAuthorization: Bearer RAHASIA70b',
                'a2': 'xAuthorization = Bearer RAHASIA70c',
                'a3': 'xApiKey = Bearer RAHASIA70d',
                'a4': 'authorization = Bearer\u00A0RAHASIA70e',
                'a5': 'authorization = Bearer\rRAHASIA70f',
                'a6': 'apiKey = Bearer RAHASIA70g',
                'c0': 'apiKey rotation policy7007',
                'c1': 'theme: dark7008',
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
      expect(all, isNot(contains('RAHASIA70')));
      for (final word in ['policy7007', 'dark7008']) {
        expect(all, contains(word), reason: word);
      }
    });

test('probe siklus71 jarum71 equals-scheme whitespace lain', () {
      final payload = wrapPayload(
        {
          BackupBundle.library: {
            'myList': [
              {
                'id': 'w71',
                'a0': 'authorization = Bearer\u000CRAHASIA71a',
                'a1': 'authorization = Bearer\u000BRAHASIA71b',
                'a2': 'authorization = Bearer\u2009RAHASIA71c',
                'a3': 'authorization = Bearer\u3000RAHASIA71d',
                'a4': 'authorization\u2009=\u2009Bearer RAHASIA71e',
                'c0': 'token economy7107',
                'c1': 'theme: dark7108',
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
      expect(all, isNot(contains('RAHASIA71')));
      for (final word in ['economy7107', 'dark7108']) {
        expect(all, contains(word), reason: word);
      }
    });


test('probe siklus72 jarum72 equals-scheme nama bertitik', () {
      final payload = wrapPayload(
        {
          BackupBundle.library: {
            'myList': [
              {
                'id': 'w72',
                'a0': 'proxy.authorization = Bearer RAHASIA72a',
                'a1': 'x.api.key = Bearer RAHASIA72b',
                'a2': 'api.key = Bearer RAHASIA72c',
                'c0': 'token economy7207',
                'c1': 'theme: dark7208',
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
      expect(all, isNot(contains('RAHASIA72')));
      for (final word in ['economy7207', 'dark7208']) {
        expect(all, contains(word), reason: word);
      }
    });


test('probe siklus76 jarum75 equals-scheme double/%u/utf8', () {
      final payload = wrapPayload({
        BackupBundle.library: {
          'myList': [
            {
              'id': 'w76',
              'a0': '%2561uthorization=Bearer RAHASIA76a0',
              'a1': '%u0061uthorization=Bearer RAHASIA76a1',
              'a2': 'authorization=%u0042earer RAHASIA76a2',
              'a3': 'authorization=Bearer %u0052AHASIA76a3',
              'a4': '%EF%BD%81uthorization=Bearer RAHASIA76a4',
              'a5': 'authorization=Bearer %2552AHASIA76a5',
              'c0': '%2574heme=dark7601',
              'c1': '%u0074heme=dark7602',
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
      expect(all, isNot(contains('RAHASIA76')));
      expect(all, contains('dark7601'));
      expect(all, contains('dark7602'));
    });

test('probe siklus75 jarum74 equals-scheme nama/skema/nilai ter-encode', () {
      final payload = wrapPayload({
        BackupBundle.library: {
          'myList': [
            {
              'id': 'w75',
              'a0': '%61uthorization=Bearer RAHASIA75a0',
              'a1': 'auth%6Frization=Bearer RAHASIA75a1',
              'a2': 'authorization%20=Bearer RAHASIA75a2',
              'a3': 'authorization=%42earer RAHASIA75a3',
              'a4': 'authorization=Bearer %52AHASIA75a4',
              'a5': 'authorization%3D%42%65%61%72%65%72%20RAHASIA75a5',
              'a6': '%61ccessToken=Bearer RAHASIA75a6',
              'a7': 'authorization=Bearer %52%41%48%41%53%49%41%37%35%61%37',
              'c0': '%74heme=dark7501',
              'c1': 'theme%20=dark7502',
              'c2': 'token%20economy7503',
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
      expect(all, isNot(contains('RAHASIA75')));
      expect(all, isNot(contains('%52%41')));
      expect(all, contains('dark7501'));
      expect(all, contains('dark7502'));
      expect(all, contains('economy7503'));
    });

test('probe siklus74 jarum73 equals-scheme URL-encoded+baris-berikut', () {
      final payload = wrapPayload(
        {
          BackupBundle.library: {
            'myList': [
              {
                'id': 'w74',
                'a0': 'Authorization%3DBearer%20RAHASIA74a0',
                'a1': 'authorization%3dBearer RAHASIA74a1',
                'a2': 'authorization=Bearer%20RAHASIA74a2',
                'a3': 'authorization=\n  Bearer RAHASIA74a3',
                'a4': 'authorization=Bearer\n  RAHASIA74a4',
                'a5': 'accessToken%3DBearer%20RAHASIA74a5',
                'a6': 'authorization%3ABearer%20RAHASIA74a6',
                'a7': 'authorization%3DBearer+RAHASIA74a7',
                'c0': 'token%20economy7408',
                'c1': 'theme%3A dark7409',
                'c2': 'authorization=\n  theme: dark7410',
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
      expect(all, isNot(contains('RAHASIA74')));
      for (final word in ['economy7408', 'dark7409', 'dark7410']) {
        expect(all, contains(word), reason: word);
      }
    });

test('probe siklus73 jarum72 equals-scheme nama tetangga+tak-terlihat', () {
      final payload = wrapPayload(
        {
          BackupBundle.library: {
            'myList': [
              {
                'id': 'w73',
                'a0': 'accessToken = Bearer RAHASIA73a1',
                'a1': 'apiSecret = Bearer RAHASIA73a2',
                'a2': 'xAuthToken = Bearer RAHASIA73a3',
                'a3': 'authorization\u200B=\uFEFFBearer RAHASIA73a4',
                'a4': 'authorization = Bearer\u200CRAHASIA73a5',
                'b0': '"authorization": "Bearer RAHASIA73b1"',
                'c0': 'xApiKeyRotation: weekly7307',
                'c1': 'token economy7308',
                'c2': 'theme: dark7309',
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
      expect(all, isNot(contains('RAHASIA73')));
      for (final word in ['weekly7307', 'economy7308', 'dark7309']) {
        expect(all, contains(word), reason: word);
      }
    });

        test('siklus66 skema lain equals pendek', () {
      final payload = wrapPayload(
        {
          BackupBundle.library: {
            'myList': [
              {
                'id': 'w66',
                'a0': 'authorization=Negotiate RAHASIA9001',
                'a1': 'authorization=NTLM RAHASIA9002',
                'a2': 'apikey=Bearer RAHASIA9003',
                'a3': 'authorization==Bearer RAHASIA9004',
                'a4': 'proxy-authorization=Bearer x9y8z7q',
                'a5': 'authorization:=Bearer RAHASIA9006',
                'a6': 'authorization=Bearer "RAHASIA9007"',
                'a7': 'x-api-key=token RAHASIA9008',
                'b0': 'negotiate peace9',
                'b1': 'authorization required9',
                'b2': 'bearer of news9',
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
      expect(all, isNot(contains('x9y8z7q')));
      for (final word in ['peace9', 'required9', 'news9']) {
        expect(all, contains(word), reason: word);
      }
    });

    test('siklus66 jarum66 spasi authentication innocent', () {
      final payload = wrapPayload(
        {
          BackupBundle.library: {
            'myList': [
              {
                'id': 'w66b',
                'a0': 'authorization = Bearer RAHASIA9101',
                'a1': 'authentication=Basic dTpw9102',
                'a2': 'authorization=Bearer prosa9103',
                'b0': 'authorization required9104',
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
      expect(all, isNot(contains('RAHASIA9101')));
      expect(all, isNot(contains('dTpw9102')));
      expect(all, contains('required9104'));
    });

    test('siklus65 bare authorization bearer skema proxy', () {
      // Lapis berikut sesudah jarum59: bare
      // authorization/bearer pin bentuk skema +
      // proxy/x-authorization, bearer-token,
      // auth-bearer, equals bearer, nilai dikutip
      // berjarak. Innocent: bearer prosa,
      // authorization required, redacted tertulis,
      // basic law, token economy, authenticity.
      // Keputusan tertulis: nama skema saja bukan
      // rahasia; nilai sesudah skema yang dibuang,
      // redacted tertulis berdiri.
      final payload = wrapPayload(
        {
          BackupBundle.library: {
            'myList': [
              {
                'id': 'w65',
                'a0': 'proxy-authorization: Basic RAHASIA8001',
                'a1': 'authorization=Bearer RAHASIA8002',
                'a2': 'Authorization Bearer RAHASIA8003',
                'a3': 'bearer=RAHASIA8004',
                'a4': 'auth-bearer: RAHASIA8005',
                'a5': 'bearer-token: RAHASIA8006',
                'a6': 'authorization: token RAHASIA8007',
                'a7': 'x-authorization: RAHASIA8008',
                'a8': 'authorization :  "RAHASIA8009"',
                'a9': 'bearertoken: RAHASIA8010',
                'aa': 'proxy_authorization: RAHASIA8011',
                'ab': 'Authorization: Digest RAHASIA8012',
                'ac': 'token=Bearer RAHASIA8013',
                'ad': 'authorization=Bearer x9y8z7',
                'proxy-authorization': 'RAHASIA-MAP81',
                'bearer-token': 'RAHASIA-MAP82',
                'x-authorization': 'RAHASIA-MAP83',
                'b0': 'bearer of8 news8',
                'b1': 'authorization required8',
                'b2': 'authorization: <redacted>',
                'b3': 'basic law8',
                'b4': 'token economy8',
                'b5': 'authenticity8: asli8',
                'b6': 'bearer <redacted> tertulis8',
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
      expect(all, isNot(contains('x9y8z7')));
      for (final word in [
        'news8', 'required8', 'redacted', 'law8',
        'economy8', 'asli8', 'tertulis8',
      ]) {
        expect(all, contains(word), reason: word);
      }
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
