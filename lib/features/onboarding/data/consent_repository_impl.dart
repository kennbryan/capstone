import 'package:msu_wellbeing/core/logging/app_logger.dart';
import 'package:msu_wellbeing/core/network/dio_client.dart';
import 'package:msu_wellbeing/core/storage/secure_storage_service.dart';
import 'package:msu_wellbeing/core/utils/result.dart';
import 'package:msu_wellbeing/features/onboarding/data/models/consent_record_dto.dart';
import 'package:msu_wellbeing/features/onboarding/data/sources/consent_sources.dart';
import 'package:msu_wellbeing/features/onboarding/domain/consent_repository.dart';
import 'package:msu_wellbeing/features/onboarding/domain/entities/consent_record.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'consent_repository_impl.g.dart';

/// Consent is stored on the device first, then synced with the server when
/// signed in. Failed uploads are queued locally and retried automatically
/// on the next authenticated load, so offline mode never blocks the user.
class ConsentRepositoryImpl implements ConsentRepository {
  const new(this._local, [this._remote]);

  final ConsentLocalSource _local;

  /// Null in tests: consent then stays on the device only.
  final ConsentRemoteSource? _remote;

  @override
  Future<Result<List<ConsentRecord>>> loadHistory({bool syncRemote = false}) {
    return Result.guard('consent.load', () async {
      var local = await _local.load();
      final remote = _remote;
      if (syncRemote && remote != null) {
        await _flushPending(remote);
        try {
          final server = await remote.getAll();
          if (server.isNotEmpty) {
            local = _merge(local, server);
            await _local.save(local);
          }
        } on Object catch (error, stackTrace) {
          AppLogger.error('consent.fetch', error, stackTrace);
        }
      }
      return [for (final dto in local) dto.toEntity()];
    });
  }

  @override
  Future<Result<ConsentRecord>> record(ConsentRecord record) {
    return Result.guard('consent.record', () async {
      final dto = ConsentRecordDto.fromEntity(record);
      await _local.save([...await _local.load(), dto]);
      final remote = _remote;
      if (remote != null) {
        try {
          await remote.put(dto);
        } on Object catch (error, stackTrace) {
          // Offline or not signed in yet: keep in pending queue for retry.
          final pending = await _local.loadPending();
          await _local.savePending([...pending, dto]);
          AppLogger.error('consent.sync', error, stackTrace);
        }
      }
      return record;
    });
  }

  Future<void> _flushPending(ConsentRemoteSource remote) async {
    final pending = await _local.loadPending();
    if (pending.isEmpty) return;
    final remaining = <ConsentRecordDto>[];
    for (final dto in pending) {
      try {
        await remote.put(dto);
      } on Object catch (error, stackTrace) {
        remaining.add(dto);
        AppLogger.error('consent.sync.retry', error, stackTrace);
      }
    }
    await _local.savePending(remaining);
  }

  static List<ConsentRecordDto> _merge(
    List<ConsentRecordDto> local,
    List<ConsentRecordDto> server,
  ) {
    final seen = <String, ConsentRecordDto>{};
    for (final dto in [...server, ...local]) {
      final scopes = [...dto.grantedScopes]..sort();
      final key =
          '${dto.version}|${dto.grantedAt.toUtc().millisecondsSinceEpoch}'
          '|${scopes.join(',')}';
      seen[key] = dto;
    }
    final merged = seen.values.toList()
      ..sort((a, b) => a.grantedAt.compareTo(b.grantedAt));
    return merged;
  }
}

@Riverpod(keepAlive: true)
ConsentRepository consentRepository(Ref ref) {
  return ConsentRepositoryImpl(
    ConsentLocalSource(ref.watch(secureStorageProvider)),
    ConsentRemoteSource(ref.watch(dioProvider)),
  );
}
