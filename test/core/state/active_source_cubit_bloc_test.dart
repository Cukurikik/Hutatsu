// Pembuktian adopsi pub.dev ronde 1: mocktail 1.0.4 + bloc_test 10.0.0
// (pin exact, dev_dependencies saja, lisensi MIT keduanya).
//
// Memakai cubit produksi nyata (ActiveSourceCubit) dengan Hive Box
// di-mock mocktail — tanpa codegen, tanpa membuka Hive sungguhan.
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/state/active_source_cubit.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:mocktail/mocktail.dart';

class _MockBox extends Mock implements Box {}

void main() {
  group('ActiveSourceCubit (bloc_test + mocktail)', () {
    late _MockBox box;

    setUp(() {
      box = _MockBox();
      when(() => box.get(any())).thenReturn(null);
      when(() => box.put(any(), any())).thenAnswer((_) async {});
    });

    blocTest<ActiveSourceCubit, String>(
      'setSource emits the new source and persists it to the box',
      build: () => ActiveSourceCubit(box: box),
      act: (cubit) => cubit.setSource(const EntityId('netmirror_pv')),
      expect: () => ['netmirror_pv'],
      verify: (_) {
        verify(() => box.put('active_source', 'netmirror_pv')).called(1);
      },
    );

    blocTest<ActiveSourceCubit, String>(
      'setSource with the current source emits nothing',
      build: () => ActiveSourceCubit(box: box),
      act: (cubit) => cubit.setSource(const EntityId('allanime')),
      expect: () => <String>[],
      verify: (_) {
        verifyNever(() => box.put(any(), any()));
      },
    );

    test('restores the persisted source from the mocked box', () {
      when(() => box.get('active_source')).thenReturn('ani:example');
      final cubit = ActiveSourceCubit(box: box);
      addTearDown(cubit.close);
      expect(cubit.state, 'ani:example');
    });

    test('invalid persisted source falls back honestly', () {
      when(() => box.get('active_source')).thenReturn('gone_source');
      final cubit = ActiveSourceCubit(
        box: box,
        valid: const {'allanime', 'netmirror_pv'},
      );
      addTearDown(cubit.close);
      expect(cubit.state, 'allanime');
    });
  });
}
