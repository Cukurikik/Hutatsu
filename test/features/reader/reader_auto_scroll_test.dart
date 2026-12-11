import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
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
}
