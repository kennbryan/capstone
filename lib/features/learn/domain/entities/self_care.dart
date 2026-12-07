import 'package:flutter/foundation.dart';

/// Ready-made small daily habits the user can choose to look after.
enum SelfCareHabit {
  water,
  meals,
  move,
  sleep,
  screenBreak,
  freshAir,
  connect,
  tidy,
  worship,
}

/// The user's self-care checklist: the items they wrote themselves (up to
/// [maxCustom], kept whether chosen or not), which items they follow
/// (ready-made [SelfCareHabit]s and their own, at most [maxItems] in all),
/// and which were done on each recent day.
///
/// Items are referred to by id: a habit's name for ready-made ones, and a
/// generated `custom-…` id for the user's own, whose text is in [custom].
@immutable
class SelfCare {
  const new({
    this.habits = defaultHabits,
    this.custom = const {},
    this.done = const {},
  });

  factory fromJson(Map<String, dynamic> json) {
    List<String> ids(Object? list) => [
      for (final id in list is List<dynamic> ? list : const <dynamic>[])
        if (id is String) id,
    ];
    final custom = Map.fromEntries(
      [
        if (json['custom'] case final Map<String, dynamic> map)
          for (final MapEntry(:key, :value) in map.entries)
            if (value is String && value.trim().isNotEmpty)
              MapEntry(key, value),
      ].take(maxCustom),
    );
    bool known(String id) => isPreset(id) || custom.containsKey(id);
    final habits = ids(json['habits']).where(known).take(maxItems).toList();
    return SelfCare(
      habits: habits.isEmpty ? defaultHabits : habits,
      custom: custom,
      done: {
        if (json['done'] case final Map<String, dynamic> days)
          for (final MapEntry(:key, :value) in days.entries)
            key: ids(value).where(known).toSet(),
      },
    );
  }

  /// What a new user starts with; they can change it.
  static const List<String> defaultHabits = [
    'water',
    'meals',
    'move',
    'sleep',
    'screenBreak',
  ];

  /// Most items followed at once, ready-made and own together, so the
  /// list stays small enough to feel doable.
  static const maxItems = 5;

  /// Most items of the user's own kept, chosen or not.
  static const maxCustom = 5;

  /// Longest item of the user's own, in characters.
  static const maxCustomLength = 40;

  /// Days of history kept; older days drop out.
  static const keepDays = 14;

  /// Ids of the items followed, in the order shown.
  final List<String> habits;

  /// The user's own items: id to text.
  final Map<String, String> custom;

  /// Ids done, by day (`yyyy-MM-dd`, local time).
  final Map<String, Set<String>> done;

  /// The ready-made habit with this [id], or null for the user's own.
  static SelfCareHabit? preset(String id) =>
      SelfCareHabit.values.asNameMap()[id];

  static bool isPreset(String id) => preset(id) != null;

  /// The storage key for [date].
  static String dayKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  /// Followed items done on [date].
  Set<String> doneOn(DateTime date) =>
      (done[dayKey(date)] ?? const {}).intersection(habits.toSet());

  /// Share of followed items done on [date], from 0 to 1.
  double progressOn(DateTime date) =>
      habits.isEmpty ? 0 : doneOn(date).length / habits.length;

  /// Marks [id] done or not done on [date], dropping days older than
  /// [keepDays].
  SelfCare toggled(String id, DateTime date) {
    final key = dayKey(date);
    final day = {...?done[key]};
    if (!day.remove(id)) day.add(id);
    final oldest = dayKey(date.subtract(const Duration(days: keepDays - 1)));
    return SelfCare(
      habits: habits,
      custom: custom,
      done: {
        for (final MapEntry(key: k, :value) in done.entries)
          if (k != key && k.compareTo(oldest) >= 0) k: value,
        if (day.isNotEmpty) key: day,
      },
    );
  }

  /// Keeps [own] as the user's own items (the first [maxCustom]) and
  /// follows the first [maxItems] of [list] (ids).
  SelfCare withHabits(List<String> list, Map<String, String> own) {
    final kept = Map.fromEntries(own.entries.take(maxCustom));
    return SelfCare(
      habits: [
        for (final id in list)
          if (isPreset(id) || kept.containsKey(id)) id,
      ].take(maxItems).toList(),
      custom: kept,
      done: done,
    );
  }

  Map<String, dynamic> toJson() => {
    'v': 2,
    'habits': habits,
    'custom': custom,
    'done': {
      for (final MapEntry(:key, :value) in done.entries) key: value.toList(),
    },
  };
}
