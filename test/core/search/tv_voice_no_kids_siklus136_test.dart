import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/search/tv_voice_search_gate.dart';

// Siklus136: leg Kids gate pencarian suara TV dicabut.
// Identity/incognito/recognizer/microphone fail-closed tetap utuh.
void main() {
  test('pin136 tv voice gate tanpa leg Kids, fail-closed lain utuh', () {
    for (final path in [
      'lib/core/search/tv_voice_search_gate.dart',
      'lib/features/home/search_screen_tv.dart',
    ]) {
      final src = File(path).readAsStringSync();
      expect(src.contains('isKids'), isFalse, reason: path);
      expect(src.contains('kidsProfile'), isFalse, reason: path);
      expect(src.contains('TvVoiceBlock.kids'), isFalse, reason: path);
    }
  });

  test('loaded identity alone allows voice when device facts pass', () {
    const f = TvVoiceGateFacts(
      identityLoaded: true,
      incognito: false,
      recognizerAvailable: true,
      microphoneGranted: true,
      contextKey: 'owner/viewer',
    );
    expect(f.allowed, isTrue);
    expect(f.affordanceVisible, isTrue);
    expect(f.block, isNull);
  });

  test('identity and incognito still fail closed', () {
    const unloaded = TvVoiceGateFacts(
      identityLoaded: false,
      incognito: false,
      recognizerAvailable: true,
      microphoneGranted: true,
      contextKey: 'owner/viewer',
    );
    expect(unloaded.allowed, isFalse);
    expect(unloaded.affordanceVisible, isFalse);
    expect(unloaded.block, TvVoiceBlock.identityNotLoaded);
    const incognito = TvVoiceGateFacts(
      identityLoaded: true,
      incognito: true,
      recognizerAvailable: true,
      microphoneGranted: true,
      contextKey: 'owner/viewer',
    );
    expect(incognito.allowed, isFalse);
    expect(incognito.affordanceVisible, isFalse);
    expect(incognito.block, TvVoiceBlock.incognito);
  });

  test('recognizer and microphone still fail closed', () {
    const noRecognizer = TvVoiceGateFacts(
      identityLoaded: true,
      incognito: false,
      recognizerAvailable: false,
      microphoneGranted: true,
      contextKey: 'owner/viewer',
    );
    expect(noRecognizer.affordanceVisible, isFalse);
    expect(noRecognizer.block, TvVoiceBlock.recognizerUnavailable);
    const denied = TvVoiceGateFacts(
      identityLoaded: true,
      incognito: false,
      recognizerAvailable: true,
      microphoneGranted: false,
      contextKey: 'owner/viewer',
    );
    expect(denied.affordanceVisible, isTrue);
    expect(denied.allowed, isFalse);
    expect(denied.block, TvVoiceBlock.microphoneDenied);
  });
}
