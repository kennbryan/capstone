import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:msu_wellbeing/core/config/app_config.dart';
import 'package:msu_wellbeing/core/config/environment.dart';
import 'package:msu_wellbeing/core/network/api_exception.dart';
import 'package:msu_wellbeing/core/widgets/primary_button.dart';
import 'package:msu_wellbeing/features/assessment/data/sources/assessment_sources.dart';
import 'package:msu_wellbeing/features/assessment/presentation/controllers/reports_controller.dart';
import 'package:msu_wellbeing/features/assessment/presentation/screens/report_list_screen.dart';
import 'package:msu_wellbeing/features/auth/data/auth_repository_impl.dart';
import 'package:msu_wellbeing/features/auth/data/sources/demo_accounts.dart';
import 'package:msu_wellbeing/features/auth/presentation/screens/login_screen.dart';
import 'package:msu_wellbeing/features/chat/presentation/controllers/chat_controller.dart';
import 'package:msu_wellbeing/features/onboarding/domain/entities/consent_record.dart';
import 'package:msu_wellbeing/features/onboarding/presentation/controllers/onboarding_controllers.dart';

import '../../helpers/fakes.dart';
import '../../helpers/pump_app.dart';

class _UnconfirmedEmailAuthSource extends FakeAuthSource {
  const new();

  @override
  Future<Never> login({required String email, required String password}) {
    throw const ApiException(
      ApiExceptionKind.forbidden,
      statusCode: 400,
      emailNotConfirmed: true,
    );
  }
}

class _FakeHttpAdapter implements HttpClientAdapter {
  new(this.statusCode, this.body);

  final int statusCode;
  final String body;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return ResponseBody.fromString(
      body,
      statusCode,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  group('Website-only login enforcement & unconfirmed email UX', () {
    testWidgets(
      'hides demo button and rejects demo account when demoLogin is false',
      (tester) async {
        final deps = await TestDeps.create();
        deps.authRepository = AuthRepositoryImpl(
          const FakeAuthSource(),
          deps.secureStorage,
        );
        await pumpScreen(
          tester,
          const LoginScreen(),
          deps,
          overrides: [
            appConfigProvider.overrideWithValue(
              const AppConfig(
                apiBaseUrl: 'http://127.0.0.1:8001',
                chatbotBaseUrl: 'http://127.0.0.1:8000',
                supabaseUrl: 'https://auth.msu.example',
                supabasePublishableKey: 'sb_publishable_test',
                demoLogin: false,
                environment: Environment.dev,
              ),
            ),
          ],
        );

        expect(find.text('Masuk dengan akun demo'), findsNothing);

        final fields = find.byType(EditableText);
        await tester.enterText(fields.at(0), demoAccounts.first.email);
        await tester.enterText(fields.at(1), demoPassword);
        final submit = find.widgetWithText(PrimaryButton, 'Masuk');
        await tester.ensureVisible(submit);
        await tester.tap(submit);
        await tester.pumpAndSettle();

        expect(
          find.text('Email atau kata sandi belum sesuai.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'shows Indonesian guidance when website signup email is unconfirmed',
      (tester) async {
        final deps = await TestDeps.create();
        deps.authRepository = AuthRepositoryImpl(
          const _UnconfirmedEmailAuthSource(),
          deps.secureStorage,
        );
        await pumpScreen(
          tester,
          const LoginScreen(),
          deps,
          overrides: [
            appConfigProvider.overrideWithValue(
              const AppConfig(
                apiBaseUrl: 'http://127.0.0.1:8001',
                supabaseUrl: 'https://auth.msu.example',
                supabasePublishableKey: 'sb_publishable_test',
                demoLogin: false,
                environment: Environment.dev,
              ),
            ),
          ],
        );

        final fields = find.byType(EditableText);
        await tester.enterText(fields.at(0), 'mhs@student.telkomuniversity.id');
        await tester.enterText(fields.at(1), 'PasswordKuat123!');
        final submit = find.widgetWithText(PrimaryButton, 'Masuk');
        await tester.ensureVisible(submit);
        await tester.tap(submit);
        await tester.pumpAndSettle();

        expect(
          find.textContaining('Email akunmu belum dikonfirmasi'),
          findsOneWidget,
        );
      },
    );
  });

  group('Mobile report personalization consent sync to Chatbot', () {
    test('sends allowReportContext matching personalizeWithReport', () async {
      ChatMockSource.reset();
      final deps = await TestDeps.signedIn();
      final container = deps.container();

      await container.read(consentControllerProvider.future);
      await container.read(chatControllerProvider.future);

      await container.read(consentControllerProvider.notifier).grant({
        ConsentScope.processData,
        ConsentScope.personalizeWithReport,
      });
      await container.read(chatControllerProvider.notifier).send('Halo teman');
      expect(ChatMockSource.sentAllowReportContext.last, isTrue);

      await container.read(consentControllerProvider.notifier).grant({
        ConsentScope.processData,
      });
      await container.read(chatControllerProvider.notifier).send('Pesan kedua');
      expect(ChatMockSource.sentAllowReportContext.last, isFalse);
    });
  });

  group('Assessment reports empty/website fallback', () {
    test('treats HTTP 404 as empty list and rethrows HTTP 500', () async {
      final dio404 = Dio()
        ..httpClientAdapter = _FakeHttpAdapter(404, '{"detail":"Not Found"}');
      expect(await AssessmentRemoteSource(dio404).getReports(), isEmpty);

      final dio500 = Dio()
        ..httpClientAdapter = _FakeHttpAdapter(500, '{"detail":"Error"}');
      expect(
        AssessmentRemoteSource(dio500).getReports(),
        throwsA(isA<DioException>()),
      );
    });

    testWidgets(
      'ReportListScreen shows website button when reports list is empty',
      (tester) async {
        final deps = await TestDeps.signedIn();
        await pumpScreen(
          tester,
          const ReportListScreen(),
          deps,
          overrides: [reportsProvider.overrideWith((ref) async => const [])],
        );

        expect(find.text('Kamu belum mengikuti asesmen'), findsOneWidget);
        expect(find.text('Mulai asesmen di website'), findsOneWidget);
      },
    );
  });
}
