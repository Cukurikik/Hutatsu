import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/ui/motion_system.dart';

void main() {
  void registerTv(bool isTv) {
    if (sl.isRegistered<AppMode>()) sl.unregister<AppMode>();
    sl.registerSingleton<AppMode>(AppMode(isTv: isTv));
  }

  tearDown(() {
    if (sl.isRegistered<AppMode>()) sl.unregister<AppMode>();
  });

  testWidgets('siklus144 AppMode TV reduces plan and mounts no PosterHero',
      (tester) async {
    registerTv(true);
    late MotionPlan plan;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            plan = hutatsuMotionPlan(context);
            return const PosterHero(tag: 'poster:x:1', child: Text('a'));
          },
        ),
      ),
    );
    expect(plan, MotionPlan.reduced);
    expect(find.byType(Hero), findsNothing);
    expect(find.text('a'), findsOneWidget);
  });

  testWidgets('siklus144 phone AppMode keeps full plan and Hero',
      (tester) async {
    registerTv(false);
    late MotionPlan plan;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            plan = hutatsuMotionPlan(context);
            return const PosterHero(tag: 'poster:x:1', child: Text('a'));
          },
        ),
      ),
    );
    expect(plan, MotionPlan.full);
    expect(find.byType(Hero), findsOneWidget);
  });
}
