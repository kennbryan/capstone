import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:msu_wellbeing/core/storage/secure_storage_service.dart';
import 'package:msu_wellbeing/features/onboarding/data/models/consent_record_dto.dart';

/// Consent history kept in secure storage on the device.
class ConsentLocalSource {
  const new(this._storage);

  final SecureStorageService _storage;

  Future<List<ConsentRecordDto>> load() async {
    final raw = await _storage.read(SecureKeys.consentHistory);
    if (raw == null) return const [];
    final list = jsonDecode(raw) as List<Object?>;
    return [
      for (final item in list)
        ConsentRecordDto.fromJson(item! as Map<String, Object?>),
    ];
  }

  Future<void> save(List<ConsentRecordDto> history) => _storage.write(
    SecureKeys.consentHistory,
    jsonEncode([for (final record in history) record.toJson()]),
  );

  Future<List<ConsentRecordDto>> loadPending() async {
    final raw = await _storage.read(SecureKeys.pendingConsents);
    if (raw == null) return const [];
    final list = jsonDecode(raw) as List<Object?>;
    return [
      for (final item in list)
        ConsentRecordDto.fromJson(item! as Map<String, Object?>),
    ];
  }

  Future<void> savePending(List<ConsentRecordDto> pending) => pending.isEmpty
      ? _storage.delete(SecureKeys.pendingConsents)
      : _storage.write(
          SecureKeys.pendingConsents,
          jsonEncode([for (final record in pending) record.toJson()]),
        );
}

/// Consent records on the server.
///
/// Auth: `Authorization: Bearer <accessToken>`
///
/// - `GET /consents` → 200, array of consent records ordered oldest first.
/// - `PUT /consents` → 200/204, appends one record to the user's history:
/// ```json
/// {
///   "version": 1,
///   "grantedScopes": ["processData", "personalizeWithReport"],
///   "grantedAt": "2026-10-26T08:00:00.000Z"
/// }
/// ```
class ConsentRemoteSource {
  const new(this._dio);

  final Dio _dio;

  Future<List<ConsentRecordDto>> getAll() async {
    final response = await _dio.get<List<Object?>>('/consents');
    return [
      for (final item in response.data!)
        ConsentRecordDto.fromJson(item! as Map<String, Object?>),
    ];
  }

  Future<void> put(ConsentRecordDto record) =>
      _dio.put<void>('/consents', data: record.toJson());
}
