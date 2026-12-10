import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:msu_wellbeing/features/onboarding/data/consent_repository_impl.dart';
import 'package:msu_wellbeing/features/onboarding/data/sources/consent_sources.dart';
import 'package:msu_wellbeing/features/onboarding/domain/entities/consent_record.dart';

import '../../../helpers/in_memory_secure_storage.dart';

class _ConsentHttpAdapter implements HttpClientAdapter {
  bool failPut = false;
  final List<Map<String, Object?>> putPayloads = [];
  List<Map<String, Object?>> serverRecords = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.method == 'PUT' && options.path == '/consents') {
      if (failPut) {
        return ResponseBody.fromString(
          '{"error":"CONSENTS_UNAVAILABLE"}',
          503,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      }
      final map = Map<String, Object?>.from(
        options.data! as Map<Object?, Object?>,
      );
      putPayloads.add(map);
      serverRecords.add(map);
      return ResponseBody.fromString(
        jsonEncode(map),
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }
    if (options.method == 'GET' && options.path == '/consents') {
      return ResponseBody.fromString(
        jsonEncode(serverRecords),
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }
    return ResponseBody.fromString('{}', 404);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test(
    'queues offline consent record and flushes it on authenticated load',
    () async {
      final storage = InMemorySecureStorage();
      final adapter = _ConsentHttpAdapter()..failPut = true;
      final dio = Dio()..httpClientAdapter = adapter;
      final repo = ConsentRepositoryImpl(
        ConsentLocalSource(storage),
        ConsentRemoteSource(dio),
      );

      final first = ConsentRecord(
        version: 1,
        grantedScopes: const {
          ConsentScope.processData,
          ConsentScope.personalizeWithReport,
        },
        grantedAt: DateTime.utc(2026, 12, 10, 8),
      );
      await repo.record(first);
      expect(adapter.putPayloads, isEmpty);

      // Server becomes reachable after login; loadHistory flushes pending.
      adapter.failPut = false;
      final loaded = (await repo.loadHistory(syncRemote: true)).unwrap();
      expect(adapter.putPayloads, hasLength(1));
      expect(loaded, hasLength(1));
      expect(loaded.first.grantedScopes, first.grantedScopes);

      // Second load does not re-upload already flushed record.
      await repo.loadHistory(syncRemote: true);
      expect(adapter.putPayloads, hasLength(1));
    },
  );

  test(
    'merges server consent history on a fresh device without duplicates',
    () async {
      final storage = InMemorySecureStorage();
      final adapter = _ConsentHttpAdapter()
        ..serverRecords = [
          {
            'version': 1,
            'grantedScopes': ['processData'],
            'grantedAt': '2026-12-01T08:00:00.000Z',
          },
          {
            'version': 1,
            'grantedScopes': ['processData', 'personalizeWithReport'],
            'grantedAt': '2026-12-05T08:00:00.000Z',
          },
        ];
      final dio = Dio()..httpClientAdapter = adapter;
      final repo = ConsentRepositoryImpl(
        ConsentLocalSource(storage),
        ConsentRemoteSource(dio),
      );

      final loaded = (await repo.loadHistory(syncRemote: true)).unwrap();
      expect(loaded, hasLength(2));
      expect(
        loaded.last.grantedScopes,
        contains(ConsentScope.personalizeWithReport),
      );
    },
  );
}
