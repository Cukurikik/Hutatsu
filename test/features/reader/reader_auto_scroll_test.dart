import 'package:flutter/scheduler.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/reader/reader_auto_scroll.dart';

/// A ticker provider whose tickers never fire without a pumped frame, so the
/// test controls exactly what runs: only the delayed resume callback.
class _FakeVSync implements TickerProvider {
  @override
  Ticker createTicker(TickerCallback onTick) => Ticker(onTick);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('dispose cancels a pending resume so it cannot write to a disposed '
      'notifier', () async {
    final auto = ReaderAutoScroll(vsync: _FakeVSync());
    auto.start(controller: ScrollController());
    auto.pauseForTouch();
    auto.resumeAfterTouch();
    auto.dispose();
    // The resume grace is 400ms; waiting past it fires the delayed callback.
    // Old code: the callback still sees its token + running==true and writes
    // paused.value on the disposed notifier, which throws (unhandled async
    // error). New code: dispose stops first, clearing the token, so the
    // callback is a no-op.
    await Future<void>.delayed(const Duration(milliseconds: 500));
  });

  testWidgets('paged auto-scroll stops when advance reports no next page',
      (tester) async {
    late ReaderAutoScroll auto;
    await tester.pumpWidget(
      MaterialApp(
        home: _VsyncHost(
          onReady: (vsync) => auto = ReaderAutoScroll(vsync: vsync),
        ),
      ),
    );
    var calls = 0;
    auto.speed = 10; // fastest dwell, 1.5s per page
    auto.start(advancePage: () {
      calls++;
      return calls < 2; // one real turn, then the end of the chapter
    });
    expect(auto.running.value, isTrue);
    // Drive frames until both advances have had their dwell. dt is clamped
    // per tick, so this needs many small pumps, not one long one.
    for (var i = 0; i < 200 && auto.running.value; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(calls, 2);
    expect(auto.running.value, isFalse);
    auto.dispose();
  });
}

class _VsyncHost extends StatefulWidget {
  const _VsyncHost({required this.onReady});
  final void Function(TickerProvider vsync) onReady;
  @override
  State<_VsyncHost> createState() => _VsyncHostState();
}

class _VsyncHostState extends State<_VsyncHost>
    with SingleTickerProviderStateMixin {
  @override
  void initState() {
    super.initState();
    widget.onReady(this);
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
