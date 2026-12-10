import 'package:msu_wellbeing/core/utils/date_formatter.dart';
import 'package:msu_wellbeing/features/auth/presentation/controllers/auth_controller.dart';
import 'package:msu_wellbeing/features/checkin/data/checkin_repository_impl.dart';
import 'package:msu_wellbeing/features/checkin/domain/entities/check_in.dart';
import 'package:msu_wellbeing/features/checkin/presentation/controllers/checkin_controller.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'checkin_history_controller.g.dart';

/// Past check-ins for the last [days] calendar days (newest first).
@riverpod
Future<List<CheckIn>> checkInHistory(Ref ref, {required int days}) async {
  // Refresh automatically on account change or when today's check-in updates.
  ref
    ..watch(currentUserIdProvider)
    ..watch(checkInControllerProvider);
  final today = DateFormatter.dateOnly(DateTime.now());
  final from = today.subtract(Duration(days: days - 1));
  final result = await ref
      .watch(checkInRepositoryProvider)
      .getCheckIns(from: from, to: today);
  final items = result.unwrap();
  return [...items]..sort((a, b) => b.date.compareTo(a.date));
}
