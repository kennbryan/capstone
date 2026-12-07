import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:msu_wellbeing/core/logging/app_logger.dart';
import 'package:msu_wellbeing/core/storage/secure_storage_service.dart';
import 'package:msu_wellbeing/features/auth/presentation/controllers/auth_controller.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'gratitude_controller.g.dart';

/// One thing the user is grateful for, kept in the jar.
@immutable
class GratitudeEntry {
  const new({required this.text, required this.at});

  factory fromJson(Map<String, dynamic> json) => GratitudeEntry(
    text: json['t'] as String,
    at: DateTime.parse(json['at'] as String),
  );

  final String text;
  final DateTime at;

  Map<String, dynamic> toJson() => {'t': text, 'at': at.toIso8601String()};
}

/// The gratitude jar, oldest first. It lives only on this device, in
/// encrypted storage under the signed-in user's id. Logout keeps it (see
/// [SecureKeys.keptOnLogout]), so the same account finds it again after
/// signing back in; other accounts never read it. Nothing is sent to the
/// backend.
@riverpod
class GratitudeJar extends _$GratitudeJar {
  /// Oldest entries drop out past this many.
  static const capacity = 60;

  @override
  Future<List<GratitudeEntry>> build() async {
    // Rebuilds (and empties) when the signed-in user changes.
    ref.watch(currentUserIdProvider);
    final key = _key();
    if (key == null) return const [];
    final raw = await ref.read(secureStorageProvider).read(key);
    if (raw == null) return const [];
    try {
      return [
        for (final item in jsonDecode(raw) as List<dynamic>)
          GratitudeEntry.fromJson(item as Map<String, dynamic>),
      ];
    } on Object catch (error, stackTrace) {
      // A damaged jar starts empty rather than blocking the screen.
      AppLogger.error('gratitude.decode', error, stackTrace);
      return const [];
    }
  }

  /// Adds [text]; returns false if it could not be stored.
  Future<bool> add(String text) async {
    final key = _key();
    final value = text.trim();
    if (key == null || value.isEmpty) return false;
    final current = state.value ?? await future;
    final next = [...current, GratitudeEntry(text: value, at: DateTime.now())];
    final saved = await _save(
      key,
      next.length > capacity ? next.sublist(1) : next,
    );
    return saved;
  }

  /// Takes [entry] out of the jar.
  Future<bool> remove(GratitudeEntry entry) {
    final key = _key();
    if (key == null) return Future.value(false);
    final current = state.value ?? const <GratitudeEntry>[];
    return _save(key, [
      for (final item in current)
        if (!identical(item, entry)) item,
    ]);
  }

  Future<bool> _save(String key, List<GratitudeEntry> entries) async {
    try {
      await ref
          .read(secureStorageProvider)
          .write(key, jsonEncode([for (final e in entries) e.toJson()]));
      state = AsyncData(entries);
      return true;
    } on Object catch (error, stackTrace) {
      AppLogger.error('gratitude.save', error, stackTrace);
      return false;
    }
  }

  String? _key() {
    final userId = ref.read(currentUserIdProvider);
    return userId == null ? null : SecureKeys.gratitudeJar(userId);
  }
}
