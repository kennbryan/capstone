import 'package:msu_wellbeing/core/utils/result.dart';
import 'package:msu_wellbeing/features/onboarding/domain/entities/consent_record.dart';

/// Stores consent decisions (oldest first).
abstract interface class ConsentRepository {
  /// When [syncRemote] is true (after sign-in), pending local records are
  /// uploaded and merged with server history.
  Future<Result<List<ConsentRecord>>> loadHistory({bool syncRemote = false});

  /// Appends [record] to the history.
  Future<Result<ConsentRecord>> record(ConsentRecord record);
}
