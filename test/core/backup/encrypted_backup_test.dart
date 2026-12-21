import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/backup/encrypted_backup.dart';

const _open = EncryptedBackupContext(
  identityLoaded: true,
  incognito: false,
  userConfirmed: true,
);
const _password = 'correct horse battery';
const _payload = <String, dynamic>{
  'app': 'hutatsu',
  'bundles': {
    'library': {'titles': ['A', 'B'], 'count': 2},
  },
};

Future<EncryptedBackupReject> _rejectOf(Future<Object?> Function() run) async {
  try {
    await run();
  } on EncryptedBackupException catch (e) {
    return e.reason;
  }
  fail('expected EncryptedBackupException');
}

void main() {
  const backup = EncryptedBackup();

  test('round trip: export then import candidate, apply needs pin', () async {
    final bytes = await backup.export(
      _payload,
      password: _password,
      context: _open,
    );
    final text = utf8.decode(bytes);
    expect(text.contains('correct horse'), isFalse);
    expect(text.contains('titles'), isFalse);
    final candidate = await backup.importCandidate(
      bytes,
      password: _password,
      context: _open,
    );
    expect(candidate.payload, _payload);
    expect(candidate.sha256Hex.length, 64);
    expect(
      () => backup.authorizeApply(
        candidate,
        freshContext: _open,
        userConfirmedSha256Hex: '0' * 64,
      ),
      throwsA(isA<EncryptedBackupException>()),
    );
    expect(
      backup.authorizeApply(
        candidate,
        freshContext: _open,
        userConfirmedSha256Hex: candidate.sha256Hex,
      ),
      _payload,
    );
  });

  test('fresh salt and nonce: two exports differ', () async {
    final a = await backup.export(_payload, password: _password, context: _open);
    final b = await backup.export(_payload, password: _password, context: _open);
    expect(a, isNot(b));
    final ea = jsonDecode(utf8.decode(a)) as Map<String, dynamic>;
    final eb = jsonDecode(utf8.decode(b)) as Map<String, dynamic>;
    expect(ea['salt'], isNot(eb['salt']));
    expect(ea['nonce'], isNot(eb['nonce']));
  });

  test('gate defaults closed and each gate rejects', () async {
    expect(
      await _rejectOf(() => backup.export(
            _payload,
            password: _password,
            context: const EncryptedBackupContext(),
          )),
      EncryptedBackupReject.identityNotLoaded,
    );
    expect(
      await _rejectOf(() => backup.export(
            _payload,
            password: _password,
            context: const EncryptedBackupContext(
              identityLoaded: true,
              userConfirmed: true,
            ),
          )),
      EncryptedBackupReject.incognito,
    );
    expect(
      await _rejectOf(() => backup.export(
            _payload,
            password: _password,
            context: const EncryptedBackupContext(
              identityLoaded: true,
              incognito: false,
            ),
          )),
      EncryptedBackupReject.notConfirmed,
    );
  });

  test('weak and overlong passwords rejected, error leaks nothing', () async {
    expect(
      await _rejectOf(
          () => backup.export(_payload, password: 'short', context: _open)),
      EncryptedBackupReject.weakPassword,
    );
    expect(
      await _rejectOf(() => backup.export(
            _payload,
            password: 'x' * 2000,
            context: _open,
          )),
      EncryptedBackupReject.passwordTooLong,
    );
  });

  test('credential-shaped keys rejected at any depth and spelling', () async {
    for (final payload in <Map<String, dynamic>>[
      {'api_key': 'v'},
      {'nested': [{'refreshToken': 'v'}]},
      {'deep': {'inner': {'Authorization': 'v'}}},
      {'session-id': 'v'},
    ]) {
      expect(
        await _rejectOf(
            () => backup.export(payload, password: _password, context: _open)),
        EncryptedBackupReject.credentialField,
      );
    }
  });

  test('wrong password and tampering both fail authentication', () async {
    final bytes = await backup.export(
      _payload,
      password: _password,
      context: _open,
    );
    expect(
      await _rejectOf(() => backup.importCandidate(
            bytes,
            password: 'wrong password here',
            context: _open,
          )),
      EncryptedBackupReject.authenticationFailed,
    );
    final envelope = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
    final tampered = Map<String, dynamic>.from(envelope);
    final ct = base64Decode(tampered['ciphertext'] as String);
    ct[0] ^= 1;
    tampered['ciphertext'] = base64Encode(ct);
    expect(
      await _rejectOf(() => backup.importCandidate(
            utf8.encode(jsonEncode(tampered)),
            password: _password,
            context: _open,
          )),
      EncryptedBackupReject.authenticationFailed,
    );
    // Header tamper (KDF iterations) is AAD-bound and also fails.
    final headerTampered = Map<String, dynamic>.from(envelope);
    headerTampered['kdf'] = <String, dynamic>{
      ...(envelope['kdf'] as Map<String, dynamic>),
      'iterations': 3,
    };
    expect(
      await _rejectOf(() => backup.importCandidate(
            utf8.encode(jsonEncode(headerTampered)),
            password: _password,
            context: _open,
          )),
      EncryptedBackupReject.authenticationFailed,
    );
  });

  test('malformed, foreign format/version and extra fields rejected',
      () async {
    expect(
      await _rejectOf(() => backup.importCandidate(
            utf8.encode('not json'),
            password: _password,
            context: _open,
          )),
      EncryptedBackupReject.malformedEnvelope,
    );
    final bytes = await backup.export(
      _payload,
      password: _password,
      context: _open,
    );
    final envelope = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
    for (final mutation in <Map<String, dynamic>>[
      {...envelope, 'format': 'other'},
      {...envelope, 'version': 2},
      {...envelope, 'extra': true},
      {...envelope, 'cipher': 'aes-gcm'},
    ]) {
      final reason = await _rejectOf(() => backup.importCandidate(
            utf8.encode(jsonEncode(mutation)),
            password: _password,
            context: _open,
          ));
      expect(
        reason,
        isIn([
          EncryptedBackupReject.unsupportedFormat,
          EncryptedBackupReject.unsupportedVersion,
          EncryptedBackupReject.malformedEnvelope,
        ]),
      );
    }
  });

  test('weak or excessive KDF parameters refused before deriving', () async {
    final bytes = await backup.export(
      _payload,
      password: _password,
      context: _open,
    );
    final envelope = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
    Map<String, dynamic> withKdf(Map<String, dynamic> kdf) =>
        {...envelope, 'kdf': kdf};
    final base = envelope['kdf'] as Map<String, dynamic>;
    expect(
      await _rejectOf(() => backup.importCandidate(
            utf8.encode(jsonEncode(withKdf({...base, 'memoryKiB': 1024}))),
            password: _password,
            context: _open,
          )),
      EncryptedBackupReject.weakKdfParameters,
    );
    expect(
      await _rejectOf(() => backup.importCandidate(
            utf8.encode(
                jsonEncode(withKdf({...base, 'memoryKiB': 999999999}))),
            password: _password,
            context: _open,
          )),
      EncryptedBackupReject.excessiveKdfParameters,
    );
  });

  test('apply re-gates on fresh context (incognito flip holds)', () async {
    final bytes = await backup.export(
      _payload,
      password: _password,
      context: _open,
    );
    final candidate = await backup.importCandidate(
      bytes,
      password: _password,
      context: _open,
    );
    expect(
      () => backup.authorizeApply(
        candidate,
        freshContext: const EncryptedBackupContext(
          identityLoaded: true,
          incognito: true,
          userConfirmed: true,
        ),
        userConfirmedSha256Hex: candidate.sha256Hex,
      ),
      throwsA(
        isA<EncryptedBackupException>().having(
          (e) => e.reason,
          'reason',
          EncryptedBackupReject.incognito,
        ),
      ),
    );
  });

  test('UTF-16/BOM re-save still routes and decrypts (isi ulang 23)',
      () async {
    final bytes = await backup.export(
      _payload,
      password: _password,
      context: _open,
    );
    final text = utf8.decode(bytes);
    List<int> utf16(bool littleEndian) => [
          if (littleEndian) ...[0xFF, 0xFE] else ...[0xFE, 0xFF],
          for (final unit in text.codeUnits)
            if (littleEndian) ...[unit & 0xFF, unit >> 8]
            else ...[unit >> 8, unit & 0xFF],
        ];
    // Sniff must route every re-save encoding to the
    // encrypted flow, never the legacy plaintext restore.
    expect(
      EncryptedBackup.looksLikeEncryptedEnvelope(utf16(true)),
      isTrue,
    );
    expect(
      EncryptedBackup.looksLikeEncryptedEnvelope(utf16(false)),
      isTrue,
    );
    expect(
      EncryptedBackup.looksLikeEncryptedEnvelope(
        [0xEF, 0xBB, 0xBF, ...bytes],
      ),
      isTrue,
    );
    // Real file chain: write the UTF-16LE re-save (Notepad
    // "Unicode"), read it back, decrypt, pin is over the
    // exact re-saved bytes, then delete and verify gone.
    final dir = await Directory.systemTemp.createTemp('hutatsu-enc23');
    try {
      final file = File('${dir.path}/hutatsu-backup-encrypted.json');
      await file.writeAsBytes(utf16(true), flush: true);
      final readBack = await file.readAsBytes();
      final candidate = await backup.importCandidate(
        readBack,
        password: _password,
        context: _open,
      );
      expect(candidate.payload, _payload);
      expect(
        candidate.sha256Hex,
        EncryptedBackup.sha256Hex(readBack),
      );
      expect(
        backup.authorizeApply(
          candidate,
          freshContext: _open,
          userConfirmedSha256Hex: candidate.sha256Hex,
        ),
        _payload,
      );
      await file.delete();
      expect(await file.exists(), isFalse);
    } finally {
      if (await dir.exists()) await dir.delete(recursive: true);
    }
  });
}
