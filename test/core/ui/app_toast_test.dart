import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/ui/app_toast.dart';
import 'package:hutatsu/core/ui/global_messenger.dart';

/// The app's toast is drawn into the Overlay, and [showAppToast] finds that
/// overlay with `Overlay.of(context)` — which searches a context's ANCESTORS.
///
/// A global callback (the Z Mode provider-fallback notice) has no screen
/// context, only a navigator key, and neither context a navigator key can hand
/// back works: `currentContext` sits above the overlay, and the overlay's own
/// context cannot find itself. Both threw "Overlay is null", once per session
/// across nine reports, so the warning that exists to stop a silent provider
/// switch never appeared. [showAppToastIn] takes the overlay itself instead.
void main() {
  Widget app() => MaterialApp(
    navigatorKey: rootNavigatorKey,
    home: const Scaffold(body: Text('home')),
  );

  testWidgets('shows the message, then takes it away again', (t) async {
    await t.pumpWidget(app());

    showAppToastIn(
      rootNavigatorKey.currentState!.overlay!,
      'Showing results from AniList',
    );
    await t.pump();
    expect(find.text('Showing results from AniList'), findsOneWidget);

    await t.pump(const Duration(seconds: 3));
    expect(find.text('Showing results from AniList'), findsNothing);
  });

  testWidgets('renders in the app font, not Flutter debug text', (t) async {
    // Without a Material ancestor an overlay entry draws text in monospace
    // with a yellow underline. It shipped looking exactly like that once.
    await t.pumpWidget(app());

    showAppToastIn(rootNavigatorKey.currentState!.overlay!, 'notice');
    await t.pump();

    expect(
      find.ancestor(of: find.text('notice'), matching: find.byType(Material)),
      findsAtLeastNWidgets(1),
    );
    final style = t.widget<Text>(find.text('notice')).style;
    expect(style?.decoration ?? TextDecoration.none, TextDecoration.none);

    await t.pump(const Duration(seconds: 3));
  });

  testWidgets('never swallows a tap while it is up', (t) async {
    await t.pumpWidget(app());

    showAppToastIn(rootNavigatorKey.currentState!.overlay!, 'notice');
    await t.pump();

    expect(
      find.ancestor(
        of: find.text('notice'),
        matching: find.byType(IgnorePointer),
      ),
      findsOneWidget,
    );
    await t.pump(const Duration(seconds: 3));
  });

  testWidgets(
    'toast dismissal is safe after repeated calls or overlay disposal',
    (t) async {
      await t.pumpWidget(app());
      final dismiss = showAppToastIn(
        rootNavigatorKey.currentState!.overlay!,
        'notice',
      );
      await t.pump();

      dismiss();
      dismiss();
      expect(t.takeException(), isNull);

      final dismissAfterDispose = showAppToastIn(
        rootNavigatorKey.currentState!.overlay!,
        'notice',
      );
      await t.pump();
      await t.pumpWidget(const SizedBox.shrink());
      dismissAfterDispose();
      dismissAfterDispose();
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('the ordinary screen toast still works', (t) async {
    // The twelve existing callers all pass a real screen context. This is the
    // path they take, unchanged by showAppToastIn existing.
    late BuildContext screen;
    await t.pumpWidget(
      MaterialApp(
        navigatorKey: rootNavigatorKey,
        home: Scaffold(
          body: Builder(
            builder: (c) {
              screen = c;
              return const Text('home');
            },
          ),
        ),
      ),
    );

    showAppToast(screen, 'from a screen');
    await t.pump();

    expect(find.text('from a screen'), findsOneWidget);
    await t.pump(const Duration(seconds: 3));
  });

  testWidgets('the contexts a navigator key offers cannot host it', (t) async {
    // Why showAppToastIn exists at all. If this ever starts passing, the
    // simpler `showAppToast(ctx, …)` is usable again from a global callback.
    await t.pumpWidget(app());

    expect(
      () => showAppToast(rootNavigatorKey.currentContext!, 'x'),
      throwsA(anything),
      reason: 'the key context is above the overlay',
    );
    expect(
      () => showAppToast(rootNavigatorKey.currentState!.overlay!.context, 'x'),
      throwsA(anything),
      reason: 'the overlay cannot find itself',
    );
  });

  // RB4 siklus47 (jarum review46 #1): FToast queues every
  // showToast for 2s, so repeated taps while the profile
  // loads stacked identical toasts that kept replaying
  // long after it landed. A new toast replaces, never queues.
  testWidgets('repeated toasts replace instead of queueing', (t) async {
    late BuildContext screen;
    await t.pumpWidget(
      MaterialApp(
        navigatorKey: rootNavigatorKey,
        home: Scaffold(
          body: Builder(
            builder: (c) {
              screen = c;
              return const Text('home');
            },
          ),
        ),
      ),
    );
    showAppToast(screen, 'still loading');
    showAppToast(screen, 'still loading');
    showAppToast(screen, 'still loading');
    await t.pump();
    expect(find.text('still loading'), findsOneWidget);
    await t.pump(const Duration(seconds: 3));
    expect(find.text('still loading'), findsNothing,
        reason: 'queued copies must not replay after the first');
    expect(t.takeException(), isNull);
  });

  // RB4 siklus48 (jarum review47 #1): removeQueuedCustomToasts
  // removes the SHOWING entry too (fluttertoast 10 source:
  // _entry?.remove() + queue clear + timers cancel), so a
  // different second toast replaces the first immediately
  // and then lives its own full duration -- an important
  // toast is never replayed late, and the newest is the
  // only one up.
  testWidgets('different toasts replace, newest lives full duration',
      (t) async {
    late BuildContext screen;
    await t.pumpWidget(
      MaterialApp(
        navigatorKey: rootNavigatorKey,
        home: Scaffold(
          body: Builder(
            builder: (c) {
              screen = c;
              return const Text('home');
            },
          ),
        ),
      ),
    );
    showAppToast(screen, 'first notice');
    await t.pump();
    expect(find.text('first notice'), findsOneWidget);
    await t.pump(const Duration(seconds: 1));
    showAppToast(screen, 'second notice');
    await t.pump();
    expect(find.text('first notice'), findsNothing,
        reason: 'showing toast is replaced, not queued behind');
    expect(find.text('second notice'), findsOneWidget);
    await t.pump(const Duration(milliseconds: 1500));
    expect(find.text('second notice'), findsOneWidget,
        reason: 'newest toast gets its own full duration');
    await t.pump(const Duration(seconds: 3));
    expect(find.text('second notice'), findsNothing);
    expect(t.takeException(), isNull);
  });

  // RB4 siklus48 audit: the global-callback toast stacked
  // OverlayEntries at the identical position and never
  // replaced (or was replaced by) the screen toast -- two
  // pills overlapped unreadably. One active toast total,
  // whichever path raised it.
  testWidgets('global toasts replace each other, never stack', (t) async {
    await t.pumpWidget(app());
    final overlay = rootNavigatorKey.currentState!.overlay!;
    showAppToastIn(overlay, 'global one');
    await t.pump();
    showAppToastIn(overlay, 'global two');
    await t.pump();
    expect(find.text('global one'), findsNothing,
        reason: 'second global toast replaces the first');
    expect(find.text('global two'), findsOneWidget);
    await t.pump(const Duration(seconds: 3));
    expect(find.text('global two'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('screen and global toasts replace each other', (t) async {
    late BuildContext screen;
    await t.pumpWidget(
      MaterialApp(
        navigatorKey: rootNavigatorKey,
        home: Scaffold(
          body: Builder(
            builder: (c) {
              screen = c;
              return const Text('home');
            },
          ),
        ),
      ),
    );
    showAppToast(screen, 'screen notice');
    await t.pump(const Duration(seconds: 1));
    expect(find.text('screen notice'), findsOneWidget);
    showAppToastIn(
      rootNavigatorKey.currentState!.overlay!,
      'global notice',
    );
    await t.pump();
    expect(find.text('screen notice'), findsNothing,
        reason: 'global toast replaces the screen toast');
    expect(find.text('global notice'), findsOneWidget);
    showAppToast(screen, 'screen again');
    await t.pump();
    expect(find.text('global notice'), findsNothing,
        reason: 'screen toast replaces the global toast');
    expect(find.text('screen again'), findsOneWidget);
    await t.pump(const Duration(seconds: 3));
    expect(find.text('screen again'), findsNothing);
    expect(t.takeException(), isNull);
  });

  // RB4 siklus49 (jarum review48 #1a/#1b): a stale dismiss
  // callback from a replaced global toast must not dismiss
  // its replacement, and the replaced toast's timer must
  // not kill the replacement early -- the newest toast
  // lives its own full duration.
  testWidgets('stale dismiss and replaced timer spare replacement',
      (t) async {
    await t.pumpWidget(app());
    final overlay = rootNavigatorKey.currentState!.overlay!;
    final staleDismiss = showAppToastIn(overlay, 'global one');
    await t.pump();
    await t.pump(const Duration(milliseconds: 1500));
    showAppToastIn(overlay, 'global two');
    await t.pump();
    expect(find.text('global one'), findsNothing);
    expect(find.text('global two'), findsOneWidget);
    staleDismiss();
    await t.pump();
    expect(find.text('global two'), findsOneWidget,
        reason: 'stale dismiss must not kill the replacement');
    await t.pump(const Duration(milliseconds: 700));
    expect(find.text('global two'), findsOneWidget,
        reason: 'replaced timer (2s from first) must not fire');
    await t.pump(const Duration(milliseconds: 1500));
    expect(find.text('global two'), findsNothing,
        reason: 'replacement expires after its own duration');
    expect(t.takeException(), isNull);
  });

  // RB4 siklus49 (jarum review48 #1b cross-path): the same
  // timer/stale-dismiss rule across screen<->global, both
  // directions.
  testWidgets('cross-path replacement spares newest full duration',
      (t) async {
    late BuildContext screen;
    await t.pumpWidget(
      MaterialApp(
        navigatorKey: rootNavigatorKey,
        home: Scaffold(
          body: Builder(
            builder: (c) {
              screen = c;
              return const Text('home');
            },
          ),
        ),
      ),
    );
    final overlay = rootNavigatorKey.currentState!.overlay!;
    // Global replaced by screen: stale global dismiss and
    // its timer must not kill the screen toast.
    final staleDismiss = showAppToastIn(overlay, 'global first');
    await t.pump();
    await t.pump(const Duration(milliseconds: 1500));
    showAppToast(screen, 'screen second');
    await t.pump();
    staleDismiss();
    await t.pump(const Duration(milliseconds: 700));
    expect(find.text('screen second'), findsOneWidget,
        reason: 'global timer/dismiss must not kill screen toast');
    await t.pump(const Duration(seconds: 2));
    expect(find.text('screen second'), findsNothing);
    // Screen replaced by global: the screen toast's own
    // expiry must not kill the global replacement.
    showAppToast(screen, 'screen first');
    await t.pump();
    await t.pump(const Duration(milliseconds: 1500));
    showAppToastIn(overlay, 'global second');
    await t.pump();
    expect(find.text('screen first'), findsNothing);
    await t.pump(const Duration(milliseconds: 700));
    expect(find.text('global second'), findsOneWidget,
        reason: 'screen expiry must not kill global replacement');
    await t.pump(const Duration(milliseconds: 1500));
    expect(find.text('global second'), findsNothing);
    expect(t.takeException(), isNull);
  });

  // RB4 siklus49 (jarum review48 #1c): disposing the overlay
  // while a global toast is up leaves the registry pointing
  // at a dead entry; its timer firing afterwards and the
  // next toast on a fresh overlay must both be safe no-ops
  // for the dead entry, never a leak or throw.
  testWidgets('overlay disposal then fresh overlay toast is safe',
      (t) async {
    await t.pumpWidget(app());
    showAppToastIn(rootNavigatorKey.currentState!.overlay!, 'doomed');
    await t.pump();
    expect(find.text('doomed'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(const Duration(seconds: 3));
    expect(t.takeException(), isNull,
        reason: 'timer after overlay disposal must not throw');
    await t.pumpWidget(app());
    showAppToastIn(rootNavigatorKey.currentState!.overlay!, 'fresh');
    await t.pump();
    expect(find.text('fresh'), findsOneWidget,
        reason: 'stale registry entry must not block a new toast');
    await t.pump(const Duration(seconds: 3));
    expect(find.text('fresh'), findsNothing);
    expect(t.takeException(), isNull);
  });

  // RB4 siklus50 (jarum review49 #1a-#1d): the screen path
  // returns no dismiss callback (void API), so a stale
  // screen dismiss cannot exist by construction -- global->
  // global and global-replaced-by-screen stale dismiss are
  // pinned siklus49; what remains is the screen stale TIMER
  // in both screen->screen and screen-replaced-by-global,
  // plus the replacement eventually dismissing itself (no
  // leak), plus dispose while a SCREEN toast is up followed
  // by a global toast on the fresh overlay (the cross-path
  // dispose siklus49 only pinned for a global toast).
  testWidgets('screen stale timer spares replacement, dispose cross-path',
      (t) async {
    late BuildContext screen;
    await t.pumpWidget(
      MaterialApp(
        navigatorKey: rootNavigatorKey,
        home: Scaffold(
          body: Builder(
            builder: (c) {
              screen = c;
              return const Text('home');
            },
          ),
        ),
      ),
    );
    // Screen replaced by screen: first timer must not kill
    // the second, and the second dismisses itself.
    showAppToast(screen, 'screen one');
    await t.pump();
    await t.pump(const Duration(milliseconds: 1500));
    showAppToast(screen, 'screen two');
    await t.pump();
    await t.pump(const Duration(milliseconds: 700));
    expect(find.text('screen two'), findsOneWidget,
        reason: 'replaced screen timer must not fire early');
    await t.pump(const Duration(seconds: 3));
    expect(find.text('screen two'), findsNothing,
        reason: 'replacement dismisses itself, never leaks');
    // Dispose while a screen toast is up, then a global
    // toast on the fresh overlay: dead FToast entry must
    // not throw or block the registry.
    showAppToast(screen, 'screen doomed');
    await t.pump();
    expect(find.text('screen doomed'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(const Duration(seconds: 3));
    expect(t.takeException(), isNull,
        reason: 'screen toast timer after dispose is a no-op');
    await t.pumpWidget(app());
    showAppToastIn(rootNavigatorKey.currentState!.overlay!, 'global fresh');
    await t.pump();
    expect(find.text('global fresh'), findsOneWidget,
        reason: 'global toast works after screen-toast dispose');
    await t.pump(const Duration(seconds: 3));
    expect(find.text('global fresh'), findsNothing);
    expect(t.takeException(), isNull);
  });

  // RB4 siklus50 (jarum review49 #1d): live behaviour, not
  // just source classification -- an Undo SnackBar already
  // up stays visible and tappable while a trivial toast
  // shows; the pill neither replaces it nor eats the tap.
  testWidgets('undo snackbar stays tappable under a trivial toast',
      (t) async {
    var undone = false;
    late BuildContext screen;
    await t.pumpWidget(
      MaterialApp(
        navigatorKey: rootNavigatorKey,
        home: Scaffold(
          body: Builder(
            builder: (c) {
              screen = c;
              return const Text('home');
            },
          ),
        ),
      ),
    );
    ScaffoldMessenger.of(screen).showSnackBar(
      SnackBar(
        content: const Text('Deleted'),
        duration: const Duration(seconds: 10),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => undone = true,
        ),
      ),
    );
    // Let the SnackBar entrance finish before tapping
    // (stepwise pumps run the entrance animation frames).
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Undo'), findsOneWidget);
    showAppToast(screen, 'trivial notice');
    await t.pump();
    expect(find.text('trivial notice'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget,
        reason: 'trivial toast must not replace the Undo bar');
    await t.tap(find.text('Undo'));
    await t.pump();
    expect(undone, isTrue,
        reason: 'Undo stays tappable while the pill is up');
    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 11));
  });

  // RB4 siklus51 (jarum review50 #3): reverse cross-path
  // (dispose global overlay, then a SCREEN toast on the
  // fresh app), the screen toast itself after dispose
  // (gone, timer no-op), and Undo at narrow width with a
  // toast during SnackBar entrance + Undo expiry while a
  // toast is up.
  testWidgets('reverse cross-path, narrow undo entrance and expiry',
      (t) async {
    t.view.physicalSize = const Size(360, 640);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    await t.pumpWidget(app());
    showAppToastIn(rootNavigatorKey.currentState!.overlay!, 'global doomed');
    await t.pump();
    expect(find.text('global doomed'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
    expect(find.text('global doomed'), findsNothing,
        reason: 'disposed overlay toast itself is gone, not leaked');
    await t.pump(const Duration(seconds: 3));
    expect(t.takeException(), isNull);
    late BuildContext screen;
    await t.pumpWidget(MaterialApp(
      navigatorKey: rootNavigatorKey,
      home: Scaffold(body: Builder(builder: (c) {
        screen = c;
        return const Text('home');
      })),
    ));
    showAppToast(screen, 'screen fresh');
    await t.pump();
    expect(find.text('screen fresh'), findsOneWidget,
        reason: 'screen toast works after global-overlay dispose');
    await t.pump(const Duration(seconds: 3));
    // Narrow Undo: toast during entrance, tap still lands.
    var undone = false;
    ScaffoldMessenger.of(screen).showSnackBar(SnackBar(
      content: const Text('Deleted'),
      duration: const Duration(seconds: 4),
      action: SnackBarAction(label: 'Undo', onPressed: () => undone = true),
    ));
    await t.pump(const Duration(milliseconds: 100));
    showAppToast(screen, 'entrance toast');
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Undo'), findsOneWidget,
        reason: 'narrow Undo survives toast during entrance');
    await t.tap(find.text('Undo'));
    await t.pump();
    expect(undone, isTrue, reason: 'narrow Undo tappable');
    // Expiry while toast up: bar leaves, toast unaffected.
    ScaffoldMessenger.of(screen).showSnackBar(SnackBar(
      content: const Text('Deleted again'),
      duration: const Duration(seconds: 2),
      action: SnackBarAction(label: 'Undo', onPressed: () {}),
    ));
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    showAppToast(screen, 'expiry toast');
    await t.pump();
    await t.pump(const Duration(seconds: 3));
    // Probed live: an action SnackBar persists past its
    // duration (Flutter persist default for actions), so
    // Undo does NOT expire under a toast -- pinned as-is,
    // not wished away. Explicit hide still works.
    expect(find.text('Undo'), findsOneWidget,
        reason: 'action Undo persists past duration under toast');
    ScaffoldMessenger.of(screen).hideCurrentSnackBar();
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Undo'), findsNothing,
        reason: 'explicit hide dismisses persisted Undo');
    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 3));
  });

  // RB4 siklus52 (jarum review51 #3): the SCREEN toast
  // itself after dispose (app gone: toast gone, timer
  // no-op, fresh screen toast works), route pop (probed:
  // the overlay pill outlives the route but is bounded by
  // its duration, then gone -- pinned as-is, not a leak),
  // and landscape Undo with a second toast while the
  // persisted Undo is up (toast replaces toast, Undo
  // stays tappable). Undo persist itself is a product
  // decision pinned in the needle gate, NOT changed here.
  testWidgets('screen toast dispose, route pop, landscape undo',
      (t) async {
    late BuildContext screen;
    Widget homeApp() => MaterialApp(
          navigatorKey: rootNavigatorKey,
          home: Scaffold(
            body: Builder(builder: (c) {
              screen = c;
              return const Text('home');
            }),
          ),
        );
    await t.pumpWidget(homeApp());
    showAppToast(screen, 'screen doomed');
    await t.pump();
    expect(find.text('screen doomed'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
    expect(find.text('screen doomed'), findsNothing,
        reason: 'screen toast itself gone after app dispose');
    await t.pump(const Duration(seconds: 3));
    expect(t.takeException(), isNull,
        reason: 'disposed screen toast timer is a no-op');
    await t.pumpWidget(homeApp());
    showAppToast(screen, 'screen again');
    await t.pump();
    expect(find.text('screen again'), findsOneWidget,
        reason: 'fresh screen toast after dispose works');
    await t.pump(const Duration(seconds: 3));
    // Route pop: pill is an overlay entry, so it stays over
    // the previous route until its duration ends.
    late BuildContext routeCtx;
    await t.pumpWidget(MaterialApp(
      navigatorKey: rootNavigatorKey,
      home: Scaffold(
        body: Builder(
          builder: (c) => TextButton(
            onPressed: () => Navigator.of(c).push(
              MaterialPageRoute<void>(
                builder: (c2) {
                  routeCtx = c2;
                  return const Scaffold(body: Text('route2'));
                },
              ),
            ),
            child: const Text('go'),
          ),
        ),
      ),
    ));
    await t.tap(find.text('go'));
    await t.pumpAndSettle();
    showAppToast(routeCtx, 'route toast');
    await t.pump();
    expect(find.text('route toast'), findsOneWidget);
    Navigator.of(routeCtx).pop();
    await t.pumpAndSettle();
    expect(find.text('route toast'), findsOneWidget,
        reason: 'overlay pill outlives its route (probed)');
    await t.pump(const Duration(seconds: 3));
    expect(find.text('route toast'), findsNothing,
        reason: 'route toast bounded by duration, not leaked');
    expect(t.takeException(), isNull);
    // Landscape + bottom inset: second toast replaces the
    // first while persisted Undo is up; Undo still tappable.
    t.view.physicalSize = const Size(800, 360);
    t.view.devicePixelRatio = 1.0;
    t.view.viewPadding = const FakeViewPadding(bottom: 24);
    addTearDown(t.view.reset);
    await t.pumpWidget(homeApp());
    var undone = false;
    ScaffoldMessenger.of(screen).showSnackBar(SnackBar(
      content: const Text('Deleted'),
      duration: const Duration(seconds: 4),
      action: SnackBarAction(
          label: 'Undo', onPressed: () => undone = true),
    ));
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    showAppToast(screen, 'toast one');
    await t.pump();
    expect(find.text('toast one'), findsOneWidget);
    showAppToast(screen, 'toast two');
    await t.pump();
    expect(find.text('toast one'), findsNothing,
        reason: 'second toast replaces first under Undo');
    expect(find.text('toast two'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget,
        reason: 'persisted Undo survives second toast');
    await t.tap(find.text('Undo'));
    await t.pump();
    expect(undone, isTrue,
        reason: 'landscape Undo tappable with toast up');
    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 3));
  });

  // RB4 siklus54 audit kategori sendiri: the toast pill
  // carried no Semantics liveRegion (the pattern nine
  // other surfaces use), so a screen reader never
  // announced the notice on either toast path.
  testWidgets('global toast is a live region', (t) async {
    final handle = t.ensureSemantics();
    await t.pumpWidget(app());
    showAppToastIn(rootNavigatorKey.currentState!.overlay!, 'notice');
    await t.pump();
    expect(find.bySemanticsLabel('notice'), findsOneWidget);
    final global = t.widget<Semantics>(
      find.ancestor(
        of: find.text('notice'),
        matching: find.byType(Semantics),
      ).first,
    );
    expect(global.properties.liveRegion, isTrue,
        reason: 'global toast announces to screen readers');
    await t.pump(const Duration(seconds: 3));
    handle.dispose();
  });

  testWidgets('screen toast is a live region', (t) async {
    final handle = t.ensureSemantics();
    late BuildContext screen;
    await t.pumpWidget(
      MaterialApp(
        navigatorKey: rootNavigatorKey,
        home: Scaffold(
          body: Builder(
            builder: (context) {
              screen = context;
              return const Text('home');
            },
          ),
        ),
      ),
    );
    showAppToast(screen, 'screen notice');
    // FToast fades in over 350ms; semantics appear once
    // opacity leaves zero, which needs real frames.
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('screen notice'), findsOneWidget);
    expect(find.bySemanticsLabel('screen notice'), findsOneWidget);
    final screenToast = t.widget<Semantics>(
      find.ancestor(
        of: find.text('screen notice'),
        matching: find.byType(Semantics),
      ).first,
    );
    expect(screenToast.properties.liveRegion, isTrue,
        reason: 'screen toast announces to screen readers');
    await t.pump(const Duration(seconds: 3));
    handle.dispose();
  });

  // RB4 siklus56 (jarum review55 #3, toast pesan sama):
  // a live region re-announces when its semantics node
  // is recreated, not when an identical label merely
  // stays up. Probed: reshow of the SAME message on
  // both paths replaces the pill and the semantics
  // node id changes (global 5->6, screen 5->6, and
  // again after expiry), so a repeated identical
  // notice is announced again instead of swallowed.
  // Pin the node recreation, not just the label.
  testWidgets('same-message global toast re-announces', (t) async {
    final handle = t.ensureSemantics();
    await t.pumpWidget(app());
    final overlay = rootNavigatorKey.currentState!.overlay!;
    showAppToastIn(overlay, 'notice');
    await t.pump();
    final first = t.getSemantics(find.bySemanticsLabel('notice'));
    expect(first.flagsCollection.isLiveRegion, isTrue);
    showAppToastIn(overlay, 'notice');
    await t.pump();
    expect(find.bySemanticsLabel('notice'), findsOneWidget,
        reason: 'same message replaces, never stacks');
    final second = t.getSemantics(find.bySemanticsLabel('notice'));
    expect(second.id, isNot(first.id),
        reason: 'live region node recreated: re-announced');
    await t.pump(const Duration(seconds: 3));
    showAppToastIn(overlay, 'notice');
    await t.pump();
    final third = t.getSemantics(find.bySemanticsLabel('notice'));
    expect(third.id, isNot(second.id),
        reason: 'after expiry the node is recreated again');
    await t.pump(const Duration(seconds: 3));
    handle.dispose();
  });

  testWidgets('same-message screen toast re-announces', (t) async {
    final handle = t.ensureSemantics();
    late BuildContext screen;
    await t.pumpWidget(
      MaterialApp(
        navigatorKey: rootNavigatorKey,
        home: Scaffold(
          body: Builder(
            builder: (context) {
              screen = context;
              return const Text('home');
            },
          ),
        ),
      ),
    );
    Future<int> showAndId() async {
      showAppToast(screen, 'screen notice');
      for (var i = 0; i < 10; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
      final node = t.getSemantics(find.bySemanticsLabel('screen notice'));
      // RB4 siklus57 (jarum review56 #3): the screen pin
      // asserts isLiveRegion like the global pin, on
      // every showing, not just node recreation.
      expect(node.flagsCollection.isLiveRegion, isTrue,
          reason: 'screen toast is a live region');
      return node.id;
    }

    final first = await showAndId();
    final second = await showAndId();
    expect(find.bySemanticsLabel('screen notice'), findsOneWidget,
        reason: 'same message replaces, never stacks');
    expect(second, isNot(first),
        reason: 'live region node recreated: re-announced');
    await t.pump(const Duration(seconds: 3));
    handle.dispose();
  });
  // RB4 siklus58 (jarum review57 #5): re-showing the
  // same message restarts the full duration -- the old
  // expiry must not kill the new node early -- and a
  // fast A-B-A sequence leaves only the last A, alive
  // for its own full duration.
  testWidgets('same-message global re-show resets the timer', (t) async {
    await t.pumpWidget(app());
    final overlay = rootNavigatorKey.currentState!.overlay!;
    showAppToastIn(overlay, 'notice');
    await t.pump();
    await t.pump(const Duration(milliseconds: 1500));
    showAppToastIn(overlay, 'notice');
    await t.pump();
    await t.pump(const Duration(milliseconds: 1500));
    expect(find.text('notice'), findsOneWidget,
        reason: 're-show extends: old expiry spares the new node');
    await t.pump(const Duration(seconds: 1));
    expect(find.text('notice'), findsNothing,
        reason: 'new node still expires on its own timer');
    expect(t.takeException(), isNull);
  });

  testWidgets('same-message screen re-show resets the timer', (t) async {
    late BuildContext screen;
    await t.pumpWidget(
      MaterialApp(
        navigatorKey: rootNavigatorKey,
        home: Scaffold(
          body: Builder(
            builder: (context) {
              screen = context;
              return const Text('home');
            },
          ),
        ),
      ),
    );
    showAppToast(screen, 'screen notice');
    await t.pump();
    await t.pump(const Duration(milliseconds: 1500));
    showAppToast(screen, 'screen notice');
    await t.pump();
    await t.pump(const Duration(milliseconds: 1500));
    expect(find.text('screen notice'), findsOneWidget,
        reason: 're-show extends: old expiry spares the new node');
    await t.pump(const Duration(seconds: 1));
    expect(find.text('screen notice'), findsNothing,
        reason: 'new node still expires on its own timer');
    expect(t.takeException(), isNull);
  });

  testWidgets('fast A-B-A leaves only last A for full duration',
      (t) async {
    await t.pumpWidget(app());
    final overlay = rootNavigatorKey.currentState!.overlay!;
    showAppToastIn(overlay, 'alpha');
    await t.pump(const Duration(milliseconds: 500));
    showAppToastIn(overlay, 'beta');
    await t.pump(const Duration(milliseconds: 500));
    showAppToastIn(overlay, 'alpha');
    await t.pump();
    expect(find.text('alpha'), findsOneWidget);
    expect(find.text('beta'), findsNothing,
        reason: 'only the newest toast is up');
    await t.pump(const Duration(milliseconds: 1500));
    expect(find.text('alpha'), findsOneWidget,
        reason: 'last A lives its own full duration');
    await t.pump(const Duration(seconds: 1));
    expect(find.text('alpha'), findsNothing);
    expect(t.takeException(), isNull);
  });
  // RB4 siklus59 (jarum review58 #5): global+screen
  // same message at once, manual dismiss then immediate
  // re-show, expiry exactly at the duration boundary,
  // screen dispose while the timer runs, and a stale
  // Undo from a replaced SnackBar. Undo persist itself
  // stays the owner's product decision, untouched.
  testWidgets('global and screen same message never stack', (t) async {
    late BuildContext screen;
    await t.pumpWidget(
      MaterialApp(
        navigatorKey: rootNavigatorKey,
        home: Scaffold(
          body: Builder(
            builder: (context) {
              screen = context;
              return const Text('home');
            },
          ),
        ),
      ),
    );
    final overlay = rootNavigatorKey.currentState!.overlay!;
    showAppToastIn(overlay, 'notice');
    await t.pump();
    showAppToast(screen, 'notice');
    await t.pump();
    expect(find.text('notice'), findsOneWidget,
        reason: 'screen replaces global, one pill total');
    await t.pump(const Duration(seconds: 3));
    showAppToast(screen, 'notice');
    await t.pump();
    showAppToastIn(overlay, 'notice');
    await t.pump();
    expect(find.text('notice'), findsOneWidget,
        reason: 'global replaces screen, one pill total');
    await t.pump(const Duration(seconds: 3));
    expect(t.takeException(), isNull);
  });

  testWidgets('manual dismiss then immediate re-show lives full duration',
      (t) async {
    await t.pumpWidget(app());
    final overlay = rootNavigatorKey.currentState!.overlay!;
    final dismiss = showAppToastIn(overlay, 'notice');
    await t.pump();
    await t.pump(const Duration(milliseconds: 1500));
    dismiss();
    await t.pump();
    expect(find.text('notice'), findsNothing);
    showAppToastIn(overlay, 'notice');
    await t.pump();
    await t.pump(const Duration(milliseconds: 1500));
    expect(find.text('notice'), findsOneWidget,
        reason: 're-show after dismiss gets its own full duration');
    await t.pump(const Duration(seconds: 1));
    expect(find.text('notice'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('expiry lands exactly at the duration boundary', (t) async {
    await t.pumpWidget(app());
    showAppToastIn(rootNavigatorKey.currentState!.overlay!, 'notice');
    await t.pump();
    await t.pump(const Duration(milliseconds: 1999));
    expect(find.text('notice'), findsOneWidget,
        reason: 'alive one millisecond before expiry');
    await t.pump(const Duration(milliseconds: 2));
    expect(find.text('notice'), findsNothing,
        reason: 'gone just past the two-second boundary');
    expect(t.takeException(), isNull);
  });

  testWidgets('screen dispose while timer runs is safe, fresh toast works',
      (t) async {
    late BuildContext screen;
    Widget tree() => MaterialApp(
          navigatorKey: rootNavigatorKey,
          home: Scaffold(
            body: Builder(
              builder: (context) {
                screen = context;
                return const Text('home');
              },
            ),
          ),
        );
    await t.pumpWidget(tree());
    showAppToast(screen, 'doomed screen notice');
    await t.pump();
    expect(find.text('doomed screen notice'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(const Duration(seconds: 3));
    expect(t.takeException(), isNull,
        reason: 'screen timer after dispose is a no-op');
    await t.pumpWidget(tree());
    showAppToast(screen, 'fresh screen notice');
    await t.pump();
    expect(find.text('fresh screen notice'), findsOneWidget);
    await t.pump(const Duration(seconds: 3));
    expect(t.takeException(), isNull);
  });

  testWidgets('stale Undo of replaced snackbar is not reachable', (t) async {
    var undoneA = false;
    var undoneB = false;
    late BuildContext screen;
    await t.pumpWidget(
      MaterialApp(
        navigatorKey: rootNavigatorKey,
        home: Scaffold(
          body: Builder(
            builder: (context) {
              screen = context;
              return const Text('home');
            },
          ),
        ),
      ),
    );
    final messenger = ScaffoldMessenger.of(screen);
    messenger.showSnackBar(
      SnackBar(
        content: const Text('Deleted A'),
        duration: const Duration(seconds: 10),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => undoneA = true,
        ),
      ),
    );
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Deleted A'), findsOneWidget);
    // Same message, different action: queued behind A,
    // never stacked, A's Undo stays the live one.
    messenger.showSnackBar(
      SnackBar(
        content: const Text('Deleted A'),
        duration: const Duration(seconds: 10),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => undoneB = true,
        ),
      ),
    );
    await t.pump();
    expect(find.text('Undo'), findsOneWidget,
        reason: 'one Undo at a time, never stacked');
    messenger.hideCurrentSnackBar();
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Undo'), findsOneWidget,
        reason: 'second Undo takes over after the first leaves');
    await t.tap(find.text('Undo'));
    await t.pump();
    expect(undoneB, isTrue, reason: 'live Undo is the newest action');
    expect(undoneA, isFalse,
        reason: 'stale Undo A is unreachable once replaced');
    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 11));
  });

  // RB4 siklus60 (jarum review59 #3): explicit action
  // A-B-A order, re-show at the expiry tick, double-tap
  // Undo, and dismiss landing on expiry. Undo persist
  // stays the owner's product decision, untouched.
  testWidgets('action A-B-A leaves only newest A undo live', (t) async {
    final fired = <String>[];
    late BuildContext screen;
    await t.pumpWidget(
      MaterialApp(
        navigatorKey: rootNavigatorKey,
        home: Scaffold(
          body: Builder(
            builder: (context) {
              screen = context;
              return const Text('home');
            },
          ),
        ),
      ),
    );
    final messenger = ScaffoldMessenger.of(screen);
    void show(String name) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Deleted $name'),
          duration: const Duration(seconds: 10),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () => fired.add(name),
          ),
        ),
      );
    }

    Future<void> settle() async {
      for (var i = 0; i < 10; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    show('A1');
    await settle();
    show('B');
    show('A2');
    await t.pump();
    expect(find.text('Undo'), findsOneWidget,
        reason: 'queued actions never stack');
    messenger.hideCurrentSnackBar();
    await settle();
    expect(find.text('Deleted B'), findsOneWidget);
    messenger.hideCurrentSnackBar();
    await settle();
    expect(find.text('Deleted A2'), findsOneWidget,
        reason: 'newest A is the live snackbar');
    await t.tap(find.text('Undo'));
    await t.pump();
    expect(fired, ['A2'],
        reason: 'only the newest A action can fire');
    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 11));
  });

  testWidgets('re-show at expiry tick lives full duration', (t) async {
    await t.pumpWidget(app());
    final overlay = rootNavigatorKey.currentState!.overlay!;
    showAppToastIn(overlay, 'notice');
    await t.pump();
    await t.pump(const Duration(milliseconds: 1999));
    showAppToastIn(overlay, 'notice');
    await t.pump(const Duration(milliseconds: 2));
    expect(find.text('notice'), findsOneWidget,
        reason: 're-show one tick before expiry resets the timer');
    await t.pump(const Duration(milliseconds: 1997));
    expect(find.text('notice'), findsOneWidget);
    await t.pump(const Duration(milliseconds: 2));
    expect(find.text('notice'), findsNothing,
        reason: 'second showing expires on its own boundary');
    showAppToastIn(overlay, 'notice');
    await t.pump();
    expect(find.text('notice'), findsOneWidget,
        reason: 're-show right after expiry works');
    await t.pump(const Duration(seconds: 3));
    expect(t.takeException(), isNull);
  });

  testWidgets('double tap Undo fires action once', (t) async {
    var fired = 0;
    late BuildContext screen;
    await t.pumpWidget(
      MaterialApp(
        navigatorKey: rootNavigatorKey,
        home: Scaffold(
          body: Builder(
            builder: (context) {
              screen = context;
              return const Text('home');
            },
          ),
        ),
      ),
    );
    ScaffoldMessenger.of(screen).showSnackBar(
      SnackBar(
        content: const Text('Deleted'),
        duration: const Duration(seconds: 10),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => fired++,
        ),
      ),
    );
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    await t.tap(find.text('Undo'));
    await t.tap(find.text('Undo'), warnIfMissed: false);
    await t.pump();
    expect(fired, 1, reason: 'fast double tap fires Undo once');
    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 11));
  });

  // RB4 siklus61 (jarum review60 #3): expiry at the
  // exact tick, Undo tapped during the dismiss
  // animation, action+dismiss together, A-B-A across
  // global/screen paths, queue deeper than two,
  // re-show closure identity, double-tap on a
  // non-Undo action. Undo persist + FCM auto-prompt
  // stay the owner's product decision, untouched.
  testWidgets('global expiry fires at exactly the duration tick',
      (t) async {
    await t.pumpWidget(app());
    showAppToastIn(rootNavigatorKey.currentState!.overlay!, 'notice');
    await t.pump();
    await t.pump(const Duration(milliseconds: 1999));
    expect(find.text('notice'), findsOneWidget,
        reason: 'alive one millisecond before the tick');
    await t.pump(const Duration(milliseconds: 1));
    expect(find.text('notice'), findsNothing,
        reason: 'gone at exactly two seconds, not a tick later');
    expect(t.takeException(), isNull);
  });

  testWidgets('screen expiry fades out after the duration tick',
      (t) async {
    late BuildContext screen;
    await t.pumpWidget(
      MaterialApp(
        navigatorKey: rootNavigatorKey,
        home: Scaffold(
          body: Builder(
            builder: (context) {
              screen = context;
              return const Text('home');
            },
          ),
        ),
      ),
    );
    showAppToast(screen, 'screen notice');
    await t.pump();
    await t.pump(const Duration(milliseconds: 1999));
    expect(find.text('screen notice'), findsOneWidget,
        reason: 'screen toast alive before the tick');
    // Declared asymmetry (probe siklus61): the screen
    // path is FToast, which fades out after the tick --
    // still present at exactly 2000ms, gone by 2400ms.
    // The global path above has no fade and is exact.
    await t.pump(const Duration(milliseconds: 1));
    expect(find.text('screen notice'), findsOneWidget,
        reason: 'screen toast is fading at the tick, not stuck');
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('screen notice'), findsNothing,
        reason: 'screen toast gone once the fade completes');
    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 3));
  });

  testWidgets('undo tapped during dismiss animation still fires once',
      (t) async {
    var fired = 0;
    late BuildContext screen;
    await t.pumpWidget(
      MaterialApp(
        navigatorKey: rootNavigatorKey,
        home: Scaffold(
          body: Builder(
            builder: (context) {
              screen = context;
              return const Text('home');
            },
          ),
        ),
      ),
    );
    final messenger = ScaffoldMessenger.of(screen);
    messenger.showSnackBar(
      SnackBar(
        content: const Text('Deleted'),
        duration: const Duration(seconds: 10),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => fired++,
        ),
      ),
    );
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    messenger.hideCurrentSnackBar();
    await t.pump(const Duration(milliseconds: 100));
    await t.tap(find.text('Undo'), warnIfMissed: false);
    await t.pump();
    expect(fired, 1,
        reason: 'visible Undo during exit animation is still tappable');
    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 11));
  });

  testWidgets('action tap and dismiss together fire once, queue advances',
      (t) async {
    final fired = <String>[];
    late BuildContext screen;
    await t.pumpWidget(
      MaterialApp(
        navigatorKey: rootNavigatorKey,
        home: Scaffold(
          body: Builder(
            builder: (context) {
              screen = context;
              return const Text('home');
            },
          ),
        ),
      ),
    );
    final messenger = ScaffoldMessenger.of(screen);
    void show(String name) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Deleted $name'),
          duration: const Duration(seconds: 10),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () => fired.add(name),
          ),
        ),
      );
    }

    show('A');
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    show('B');
    await t.tap(find.text('Undo'));
    messenger.hideCurrentSnackBar();
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(fired, ['A'], reason: 'tap+dismiss together fire A once');
    expect(find.text('Deleted B'), findsOneWidget,
        reason: 'queued B advances after A leaves');
    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 11));
  });

  testWidgets('A-B-A across global and screen paths never stacks',
      (t) async {
    late BuildContext screen;
    await t.pumpWidget(
      MaterialApp(
        navigatorKey: rootNavigatorKey,
        home: Scaffold(
          body: Builder(
            builder: (context) {
              screen = context;
              return const Text('home');
            },
          ),
        ),
      ),
    );
    final overlay = rootNavigatorKey.currentState!.overlay!;
    showAppToastIn(overlay, 'alpha');
    await t.pump();
    showAppToast(screen, 'beta');
    await t.pump();
    showAppToastIn(overlay, 'alpha');
    await t.pump();
    expect(find.text('alpha'), findsOneWidget,
        reason: 'newest alpha only, across paths');
    expect(find.text('beta'), findsNothing,
        reason: 'screen beta replaced by global alpha');
    await t.pump(const Duration(milliseconds: 1500));
    expect(find.text('alpha'), findsOneWidget,
        reason: 'newest alpha lives its full duration');
    await t.pump(const Duration(seconds: 1));
    expect(find.text('alpha'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('action queue deeper than two leaves only newest live',
      (t) async {
    final fired = <String>[];
    late BuildContext screen;
    await t.pumpWidget(
      MaterialApp(
        navigatorKey: rootNavigatorKey,
        home: Scaffold(
          body: Builder(
            builder: (context) {
              screen = context;
              return const Text('home');
            },
          ),
        ),
      ),
    );
    final messenger = ScaffoldMessenger.of(screen);
    void show(String name) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Deleted $name'),
          duration: const Duration(seconds: 10),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () => fired.add(name),
          ),
        ),
      );
    }

    Future<void> settle() async {
      for (var i = 0; i < 10; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    show('A');
    await settle();
    show('B');
    show('C');
    show('D');
    await t.pump();
    expect(find.text('Undo'), findsOneWidget,
        reason: 'deep queue never stacks actions');
    for (final name in ['B', 'C', 'D']) {
      messenger.hideCurrentSnackBar();
      await settle();
      expect(find.text('Deleted $name'), findsOneWidget,
          reason: 'queue advances in order to $name');
    }
    await t.tap(find.text('Undo'));
    await t.pump();
    expect(fired, ['D'], reason: 'only newest action can fire');
    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 11));
  });

  testWidgets('re-show returns a new dismiss closure, stale one spares',
      (t) async {
    await t.pumpWidget(app());
    final overlay = rootNavigatorKey.currentState!.overlay!;
    final first = showAppToastIn(overlay, 'notice');
    await t.pump();
    final second = showAppToastIn(overlay, 'notice');
    await t.pump();
    expect(identical(first, second), isFalse,
        reason: 'each showing owns its dismiss closure');
    first();
    await t.pump();
    expect(find.text('notice'), findsOneWidget,
        reason: 'stale closure cannot dismiss the re-show');
    second();
    await t.pump();
    expect(find.text('notice'), findsNothing,
        reason: 'live closure dismisses its own showing');
    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 3));
  });

  testWidgets('double tap on a non-Undo action fires once', (t) async {
    var fired = 0;
    late BuildContext screen;
    await t.pumpWidget(
      MaterialApp(
        navigatorKey: rootNavigatorKey,
        home: Scaffold(
          body: Builder(
            builder: (context) {
              screen = context;
              return const Text('home');
            },
          ),
        ),
      ),
    );
    ScaffoldMessenger.of(screen).showSnackBar(
      SnackBar(
        content: const Text('Saved'),
        duration: const Duration(seconds: 10),
        action: SnackBarAction(
          label: 'Open',
          onPressed: () => fired++,
        ),
      ),
    );
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    await t.tap(find.text('Open'));
    await t.tap(find.text('Open'), warnIfMissed: false);
    await t.pump();
    expect(fired, 1, reason: 'fast double tap fires action once');
    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 11));
  });

  // RB4 siklus62 (jarum review61 #3): same action
  // closure re-shown, Undo tapped past the expiry tick,
  // screen fade duration exact, mid-queue dismiss,
  // same-message A-B-A with different actions across
  // paths, and tap-through during the screen fade.
  // Undo persist + FCM auto-prompt stay owner decisions,
  // pinned as-is, not changed.
  testWidgets('same action closure re-shown fires once per showing',
      (t) async {
    var fired = 0;
    void undo() => fired++;
    late BuildContext screen;
    await t.pumpWidget(
      MaterialApp(
        navigatorKey: rootNavigatorKey,
        home: Scaffold(
          body: Builder(
            builder: (context) {
              screen = context;
              return const Text('home');
            },
          ),
        ),
      ),
    );
    final messenger = ScaffoldMessenger.of(screen);
    void show(String name) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Deleted $name'),
          duration: const Duration(seconds: 10),
          action: SnackBarAction(label: 'Undo', onPressed: undo),
        ),
      );
    }

    show('A');
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    messenger.hideCurrentSnackBar();
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    show('B');
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Deleted B'), findsOneWidget);
    await t.tap(find.text('Undo'));
    await t.pump();
    expect(fired, 1,
        reason: 'same closure identity fires once, not per showing');
    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 11));
  });

  testWidgets('undo tapped past expiry tick still fires once',
      (t) async {
    var fired = 0;
    late BuildContext screen;
    await t.pumpWidget(
      MaterialApp(
        navigatorKey: rootNavigatorKey,
        home: Scaffold(
          body: Builder(
            builder: (context) {
              screen = context;
              return const Text('home');
            },
          ),
        ),
      ),
    );
    ScaffoldMessenger.of(screen).showSnackBar(
      SnackBar(
        content: const Text('Deleted'),
        duration: const Duration(seconds: 2),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => fired++,
        ),
      ),
    );
    // Entrance plus the full duration plus half a second:
    // the action default (persist undecided, owner) keeps
    // Undo up past the tick, pinned as-is.
    for (var i = 0; i < 30; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Undo'), findsOneWidget,
        reason: 'Undo survives past the expiry tick as-is');
    await t.tap(find.text('Undo'));
    await t.pump();
    expect(fired, 1);
    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 3));
  });

  testWidgets('screen fade duration is exact', (t) async {
    late BuildContext screen;
    await t.pumpWidget(
      MaterialApp(
        navigatorKey: rootNavigatorKey,
        home: Scaffold(
          body: Builder(
            builder: (context) {
              screen = context;
              return const Text('home');
            },
          ),
        ),
      ),
    );
    showAppToast(screen, 'screen notice');
    await t.pump();
    await t.pump(const Duration(milliseconds: 2349));
    expect(find.text('screen notice'), findsOneWidget,
        reason: 'still fading one millisecond before fade end');
    await t.pump(const Duration(milliseconds: 1));
    expect(find.text('screen notice'), findsNothing,
        reason: 'fade ends exactly 350ms after the tick');
    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 3));
  });

  testWidgets('mid-queue dismiss advances in order, newest fires',
      (t) async {
    final fired = <String>[];
    late BuildContext screen;
    await t.pumpWidget(
      MaterialApp(
        navigatorKey: rootNavigatorKey,
        home: Scaffold(
          body: Builder(
            builder: (context) {
              screen = context;
              return const Text('home');
            },
          ),
        ),
      ),
    );
    final messenger = ScaffoldMessenger.of(screen);
    void show(String name) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Deleted $name'),
          duration: const Duration(seconds: 10),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () => fired.add(name),
          ),
        ),
      );
    }

    Future<void> settle() async {
      for (var i = 0; i < 10; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    show('A');
    await settle();
    show('B');
    show('C');
    messenger.hideCurrentSnackBar();
    await settle();
    expect(find.text('Deleted B'), findsOneWidget,
        reason: 'dismissing A mid-queue advances to B');
    messenger.hideCurrentSnackBar();
    await settle();
    expect(find.text('Deleted C'), findsOneWidget,
        reason: 'dismissing B mid-queue advances to C');
    await t.tap(find.text('Undo'));
    await t.pump();
    expect(fired, ['C'], reason: 'only the live action fires');
    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 11));
  });

  testWidgets('same message A-B-A different actions across paths',
      (t) async {
    final fired = <String>[];
    late BuildContext screen;
    await t.pumpWidget(
      MaterialApp(
        navigatorKey: rootNavigatorKey,
        home: Scaffold(
          body: Builder(
            builder: (context) {
              screen = context;
              return const Text('home');
            },
          ),
        ),
      ),
    );
    final messenger = ScaffoldMessenger.of(screen);
    void show(String name) {
      messenger.showSnackBar(
        SnackBar(
          content: const Text('Deleted'),
          duration: const Duration(seconds: 10),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () => fired.add(name),
          ),
        ),
      );
    }

    show('A');
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    showAppToastIn(
      rootNavigatorKey.currentState!.overlay!,
      'Deleted',
    );
    await t.pump();
    messenger.hideCurrentSnackBar();
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    show('B');
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Undo'), findsOneWidget,
        reason: 'one live Undo after cross-path A-B-A');
    await t.tap(find.text('Undo'));
    await t.pump();
    expect(fired, ['B'],
        reason: 'same message, newest action only fires');
    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 11));
  });

  testWidgets('tap through screen toast during fade reaches button',
      (t) async {
    var tapped = 0;
    late BuildContext screen;
    await t.pumpWidget(
      MaterialApp(
        navigatorKey: rootNavigatorKey,
        home: Scaffold(
          body: Builder(
            builder: (context) {
              screen = context;
              return Align(
                alignment: Alignment.bottomCenter,
                child: ElevatedButton(
                  onPressed: () => tapped++,
                  child: const Text('under'),
                ),
              );
            },
          ),
        ),
      ),
    );
    showAppToast(screen, 'screen notice');
    await t.pump();
    await t.pump(const Duration(milliseconds: 2100));
    expect(find.text('screen notice'), findsOneWidget,
        reason: 'toast is in its fade window');
    await t.tap(find.text('under'), warnIfMissed: false);
    await t.pump();
    expect(tapped, 1,
        reason: 'fading toast never eats the tap');
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('screen notice'), findsNothing);
    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 3));
  });

  testWidgets('dismiss landing on expiry is safe, re-show works',
      (t) async {
    await t.pumpWidget(app());
    final overlay = rootNavigatorKey.currentState!.overlay!;
    final dismiss = showAppToastIn(overlay, 'notice');
    await t.pump();
    await t.pump(const Duration(milliseconds: 1999));
    dismiss();
    await t.pump(const Duration(milliseconds: 2));
    expect(find.text('notice'), findsNothing);
    dismiss();
    await t.pump();
    expect(t.takeException(), isNull,
        reason: 'dismiss after expiry is a no-op');
    showAppToastIn(overlay, 'notice');
    await t.pump();
    expect(find.text('notice'), findsOneWidget);
    await t.pump(const Duration(seconds: 3));
    expect(t.takeException(), isNull);
  });
  // RB4 siklus63 (jarum review62 #3): stale dismiss
  // after re-show, double-tap same closure, semantics
  // action during fade, Undo at the fade boundary.
  // Undo persist + FCM stay owner decisions, unchanged.
  testWidgets('stale dismiss after re-show same message spares live',
      (t) async {
    await t.pumpWidget(app());
    final overlay = rootNavigatorKey.currentState!.overlay!;
    final first = showAppToastIn(overlay, 'notice');
    await t.pump();
    final second = showAppToastIn(overlay, 'notice');
    await t.pump();
    first();
    first();
    await t.pump();
    expect(find.text('notice'), findsOneWidget,
        reason: 'stale dismiss closure cannot kill the re-show');
    second();
    second();
    await t.pump();
    expect(find.text('notice'), findsNothing,
        reason: 'live dismiss closure kills only its showing');
    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 3));
  });

  testWidgets('double tap same undo closure fires once', (t) async {
    var fired = 0;
    void undo() => fired++;
    late BuildContext screen;
    await t.pumpWidget(
      MaterialApp(
        navigatorKey: rootNavigatorKey,
        home: Scaffold(
          body: Builder(
            builder: (context) {
              screen = context;
              return const Text('home');
            },
          ),
        ),
      ),
    );
    ScaffoldMessenger.of(screen).showSnackBar(
      SnackBar(
        content: const Text('Deleted'),
        duration: const Duration(seconds: 10),
        action: SnackBarAction(label: 'Undo', onPressed: undo),
      ),
    );
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    await t.tap(find.text('Undo'));
    await t.tap(find.text('Undo'), warnIfMissed: false);
    await t.pump();
    expect(fired, 1, reason: 'same closure double tap fires once');
    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 11));
  });

  testWidgets('semantics tap action during dismiss fade fires once',
      (t) async {
    var fired = 0;
    late BuildContext screen;
    await t.pumpWidget(
      MaterialApp(
        navigatorKey: rootNavigatorKey,
        home: Scaffold(
          body: Builder(
            builder: (context) {
              screen = context;
              return const Text('home');
            },
          ),
        ),
      ),
    );
    final messenger = ScaffoldMessenger.of(screen);
    messenger.showSnackBar(
      SnackBar(
        content: const Text('Deleted'),
        duration: const Duration(seconds: 10),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => fired++,
        ),
      ),
    );
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    messenger.hideCurrentSnackBar();
    await t.pump(const Duration(milliseconds: 100));
    // TalkBack-style activation while the bar fades out.
    final handle = t.ensureSemantics();
    final node = t.getSemantics(find.text('Undo'));
    node.owner!.performAction(node.id, SemanticsAction.tap);
    handle.dispose();
    await t.pump();
    expect(fired, 1,
        reason: 'accessibility action during fade fires once');
    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 11));
  });

  testWidgets('undo at 2349 and 2350ms boundary fires once each',
      (t) async {
    var fired = 0;
    late BuildContext screen;
    await t.pumpWidget(
      MaterialApp(
        navigatorKey: rootNavigatorKey,
        home: Scaffold(
          body: Builder(
            builder: (context) {
              screen = context;
              return const Text('home');
            },
          ),
        ),
      ),
    );
    final messenger = ScaffoldMessenger.of(screen);
    void show() {
      messenger.showSnackBar(
        SnackBar(
          content: const Text('Deleted'),
          duration: const Duration(seconds: 2),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () => fired++,
          ),
        ),
      );
    }

    show();
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    await t.pump(const Duration(milliseconds: 1349));
    expect(find.text('Undo'), findsOneWidget,
        reason: 'Undo live one millisecond before fade boundary');
    await t.tap(find.text('Undo'));
    await t.pump();
    expect(fired, 1);
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    show();
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    await t.pump(const Duration(milliseconds: 1350));
    expect(find.text('Undo'), findsOneWidget,
        reason: 'Undo persist default keeps it live at boundary');
    await t.tap(find.text('Undo'));
    await t.pump();
    expect(fired, 2, reason: 'each showing fires its Undo once');
    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 3));
  });


  // RB4 siklus65: stale dismiss closure variants -- a
  // closure whose showing expired naturally, and one
  // replaced during its successor's life, must never
  // kill the live showing.
  testWidgets('stale dismiss after natural expiry spares re-show',
      (t) async {
    await t.pumpWidget(app());
    final overlay = rootNavigatorKey.currentState!.overlay!;
    final first = showAppToastIn(overlay, 'notice');
    await t.pump();
    await t.pump(const Duration(seconds: 3));
    expect(find.text('notice'), findsNothing,
        reason: 'first showing expired naturally');
    final second = showAppToastIn(overlay, 'notice');
    await t.pump();
    first();
    first();
    await t.pump();
    expect(find.text('notice'), findsOneWidget,
        reason: 'expired stale closure cannot kill re-show');
    second();
    await t.pump();
    expect(find.text('notice'), findsNothing);
    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 3));
  });

  // RB4 siklus66: a dismiss closure from a disposed overlay
  // must not kill a same-message showing in a fresh app
  // (global live-dismiss state across overlay lifetimes).
  testWidgets('stale dismiss across overlay disposal spares '
      'fresh showing', (t) async {
    await t.pumpWidget(app());
    final stale = showAppToastIn(
      rootNavigatorKey.currentState!.overlay!,
      'notice',
    );
    await t.pump();
    expect(find.text('notice'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
    await t.pumpWidget(app());
    final live = showAppToastIn(
      rootNavigatorKey.currentState!.overlay!,
      'notice',
    );
    await t.pump();
    stale();
    stale();
    await t.pump();
    expect(find.text('notice'), findsOneWidget,
        reason: 'closure from disposed overlay spares fresh '
            'same-message showing');
    live();
    await t.pump();
    expect(find.text('notice'), findsNothing);
    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 3));
  });
}
