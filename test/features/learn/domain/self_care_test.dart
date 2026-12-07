import 'package:flutter_test/flutter_test.dart';
import 'package:msu_wellbeing/features/learn/domain/entities/self_care.dart';

void main() {
  final today = DateTime(2026, 12, 7, 9);

  test('an item is ticked and unticked for the day', () {
    final ticked = const SelfCare().toggled('water', today);
    expect(ticked.doneOn(today), {'water'});
    expect(ticked.progressOn(today), 1 / 5);
    expect(ticked.doneOn(today.add(const Duration(days: 1))), isEmpty);

    final unticked = ticked.toggled('water', today);
    expect(unticked.doneOn(today), isEmpty);
    expect(unticked.done, isEmpty);
  });

  test('only followed items count and old days drop out', () {
    var care = const SelfCare()
        .toggled('water', today.subtract(const Duration(days: 20)))
        .toggled('tidy', today);
    // Tidying is not followed by default, so it does not count today.
    expect(care.progressOn(today), 0);
    care = care.withHabits(['tidy'], const {});
    expect(care.progressOn(today), 1);
    expect(care.done.keys, ['2026-12-07']);
  });

  test('own items are kept even when not followed, up to five', () {
    final care = const SelfCare().withHabits(
      ['sleep', 'custom-1'],
      {for (var i = 1; i <= 7; i++) 'custom-$i': 'ceklis $i'},
    );
    expect(care.habits, ['sleep', 'custom-1']);
    expect(care.custom.keys, [for (var i = 1; i <= 5; i++) 'custom-$i']);
  });

  test('no more than five items are followed', () {
    final care = const SelfCare().withHabits([
      for (final habit in SelfCareHabit.values) habit.name,
    ], const {});
    expect(care.habits, hasLength(SelfCare.maxItems));
  });

  test('round-trips through JSON and skips unknown items', () {
    final care = const SelfCare()
        .withHabits(['sleep', 'custom-1'], {'custom-1': 'baca buku'})
        .toggled('custom-1', today);
    final json = care.toJson();
    json['habits'] = [...care.habits, 'flying', 'custom-9'];
    final back = SelfCare.fromJson(json);
    expect(back.habits, ['sleep', 'custom-1']);
    expect(back.custom, {'custom-1': 'baca buku'});
    expect(back.doneOn(today), {'custom-1'});
  });

  test('a checklist saved before own items still loads', () {
    final back = SelfCare.fromJson(const {
      'v': 1,
      'habits': ['water', 'worship'],
      'done': {
        '2026-12-07': ['worship'],
      },
    });
    expect(back.habits, ['water', 'worship']);
    expect(back.doneOn(today), {'worship'});
  });
}
