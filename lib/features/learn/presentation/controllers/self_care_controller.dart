import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:msu_wellbeing/core/logging/app_logger.dart';
import 'package:msu_wellbeing/core/storage/secure_storage_service.dart';
import 'package:msu_wellbeing/features/auth/presentation/controllers/auth_controller.dart';
import 'package:msu_wellbeing/features/learn/domain/entities/self_care.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'self_care_controller.g.dart';

/// The signed-in user's self-care checklist. Like the gratitude jar it
/// lives only on this device, in encrypted storage under the user's id,
/// and stays after logout (see [SecureKeys.keptOnLogout]). Nothing is sent
/// to the backend.
@riverpod
class SelfCareController extends _$SelfCareController {
  /// Clock for "today"; tests can replace it.
  @visibleForTesting
  static DateTime Function() now = DateTime.now;

  /// The current time, for screens that show "today".
  static DateTime current() => now();

  @override
  Future<SelfCare> build() async {
    // Rebuilds (and resets) when the signed-in user changes.
    ref.watch(currentUserIdProvider);
    final key = _key();
    if (key == null) return const SelfCare();
    final raw = await ref.read(secureStorageProvider).read(key);
    if (raw == null) return const SelfCare();
    try {
      return SelfCare.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } on Object catch (error, stackTrace) {
      // A damaged checklist starts fresh rather than blocking the screen.
      AppLogger.error('self_care.decode', error, stackTrace);
      return const SelfCare();
    }
  }

  /// Marks the item [id] done or not done today. Returns false if it
  /// could not be stored.
  Future<bool> toggle(String id) async {
    final current = state.value ?? await future;
    final saved = await _save(current.toggled(id, now()));
    return saved;
  }

  /// Changes which items are followed ([ids], at most
  /// [SelfCare.maxItems]) and the user's own items ([own], at most
  /// [SelfCare.maxCustom], kept even when not followed). Own items are
  /// trimmed and clipped; at least one item must be followed.
  Future<bool> setHabits(List<String> ids, Map<String, String> own) async {
    final cleaned = <String, String>{
      for (final MapEntry(key: id, value: raw) in own.entries)
        if (raw.trim() case final text when text.isNotEmpty)
          id: text.length > SelfCare.maxCustomLength
              ? text.substring(0, SelfCare.maxCustomLength)
              : text,
    };
    final next = (state.value ?? await future).withHabits(ids, cleaned);
    if (next.habits.isEmpty) return false;
    final saved = await _save(next);
    return saved;
  }

  Future<bool> _save(SelfCare value) async {
    final key = _key();
    if (key == null) return false;
    try {
      await ref
          .read(secureStorageProvider)
          .write(key, jsonEncode(value.toJson()));
      state = AsyncData(value);
      return true;
    } on Object catch (error, stackTrace) {
      AppLogger.error('self_care.save', error, stackTrace);
      return false;
    }
  }

  String? _key() {
    final userId = ref.read(currentUserIdProvider);
    return userId == null ? null : SecureKeys.selfCare(userId);
  }
}
