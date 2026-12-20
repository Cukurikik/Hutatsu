import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/reading/epub_view_policy.dart';

const openGate = EpubViewAdoptionGate(
  resolveProven: true,
  licenceVerified: true,
  wiringReviewed: true,
  cfiRoundTripProven: true,
);

EpubSpineItem item({
  String mediaType = 'application/xhtml+xml',
  int byteLength = 1024,
  bool scripted = false,
  List<String> remoteResources = const [],
}) =>
    EpubSpineItem(
      mediaType: mediaType,
      byteLength: byteLength,
      scripted: scripted,
      remoteResources: remoteResources,
    );

void main() {
  group('adoption gate', () {
    test('closed by default: HTML fallback, never the new renderer', () {
      final d = decideEpubRender(
        gate: const EpubViewAdoptionGate(),
        spine: [item()],
        chapterIndex: 0,
      );
      expect(d.usesEpubView, isFalse);
      expect(d.reason, EpubDecisionReason.resolveUnproven);
    });

    test('each unmet proof blocks in order; wrong pin blocks first', () {
      expect(
        const EpubViewAdoptionGate(version: '3.3.1').blocker,
        EpubDecisionReason.pinMismatch,
      );
      expect(
        const EpubViewAdoptionGate(resolveProven: true).blocker,
        EpubDecisionReason.licenceUnverified,
      );
      expect(
        const EpubViewAdoptionGate(
          resolveProven: true,
          licenceVerified: true,
        ).blocker,
        EpubDecisionReason.wiringUnreviewed,
      );
      expect(
        const EpubViewAdoptionGate(
          resolveProven: true,
          licenceVerified: true,
          wiringReviewed: true,
        ).blocker,
        EpubDecisionReason.cfiRoundTripUnproven,
      );
      expect(openGate.isOpen, isTrue);
    });
  });

  group('CFI validation', () {
    test('accepts a structural resume CFI with assertion and offset', () {
      final cfi = EpubCfi.tryParse('epubcfi(/6/4[chap01]!/4/2/1:42)');
      expect(cfi, isNotNull);
      expect(cfi!.spineStep, 4);
      expect(cfi.characterOffset, 42);
    });

    test('rejects hostile or corrupt CFIs whole', () {
      for (final bad in [
        '',
        'epubcfi()',
        '/6/4!/4/2',
        'epubcfi(/6/4/4/2)', // no indirection
        'epubcfi(/6/4!/4/2:)', // empty offset
        'epubcfi(/6/4!/4/2:-1)',
        'epubcfi(/6/0!/4/2)', // zero step
        'epubcfi(/6/../etc/passwd)',
        'epubcfi(/6/4[chap 01]!/4/2)', // whitespace in assertion
        'epubcfi(/6/4!/4/2)extra',
        'https://example.invalid/book.epub',
        'epubcfi(/6/4!/4/${'2' * 600})', // over length cap
      ]) {
        expect(EpubCfi.tryParse(bad), isNull, reason: bad);
      }
      expect(EpubCfi.tryParse(null), isNull);
    });
  });

  group('render decision', () {
    test('open gate + clean spine + valid CFI selects epubView', () {
      final d = decideEpubRender(
        gate: openGate,
        spine: [item(), item(mediaType: 'text/html')],
        chapterIndex: 1,
        resumeCfi: 'epubcfi(/6/4!/4/2/1:7)',
        progress: 0.5,
      );
      expect(d.usesEpubView, isTrue);
      expect(d.cfi!.characterOffset, 7);
    });

    test('invalid resume CFI falls back instead of losing the book', () {
      final d = decideEpubRender(
        gate: openGate,
        spine: [item()],
        chapterIndex: 0,
        resumeCfi: 'not-a-cfi',
      );
      expect(d.route, EpubRenderRoute.htmlFallback);
      expect(d.reason, EpubDecisionReason.invalidCfi);
      expect(d.cfi, isNull);
    });

    test('scripted, remote, oversized, unsupported spine falls back', () {
      final cases = <(List<EpubSpineItem>, EpubDecisionReason)>[
        ([item(scripted: true)], EpubDecisionReason.scriptedSpineItem),
        (
          [item(remoteResources: ['https://example.invalid/x.css'])],
          EpubDecisionReason.remoteResource,
        ),
        (
          [item(byteLength: epubMaxSpineItemBytes + 1)],
          EpubDecisionReason.spineTooLarge,
        ),
        (
          [item(mediaType: 'image/png')],
          EpubDecisionReason.unsupportedMediaType,
        ),
        (<EpubSpineItem>[], EpubDecisionReason.spineTooLarge),
      ];
      for (final (spine, reason) in cases) {
        final d = decideEpubRender(
          gate: openGate,
          spine: spine,
          chapterIndex: 0,
        );
        expect(d.usesEpubView, isFalse, reason: '$reason');
        expect(d.reason, reason);
      }
    });

    test('chapter and progress bounds fail closed', () {
      expect(
        decideEpubRender(gate: openGate, spine: [item()], chapterIndex: 1)
            .reason,
        EpubDecisionReason.chapterOutOfRange,
      );
      for (final p in [-0.1, 1.1, double.nan, double.infinity]) {
        expect(
          decideEpubRender(
            gate: openGate,
            spine: [item()],
            chapterIndex: 0,
            progress: p,
          ).reason,
          EpubDecisionReason.invalidProgress,
        );
      }
    });
  });

  group('position persistence privacy', () {
    test('incognito or unloaded identity never persists position', () {
      expect(
        epubPositionMayPersist(incognito: true, identityLoaded: true),
        isFalse,
      );
      expect(
        epubPositionMayPersist(incognito: false, identityLoaded: false),
        isFalse,
      );
      expect(
        epubPositionMayPersist(incognito: false, identityLoaded: true),
        isTrue,
      );
    });
  });
}
