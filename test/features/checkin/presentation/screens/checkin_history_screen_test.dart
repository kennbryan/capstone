import 'package:flutter_test/flutter_test.dart';
import 'package:msu_wellbeing/features/checkin/presentation/screens/checkin_history_screen.dart';

import '../../../../helpers/fakes.dart';
import '../../../../helpers/pump_app.dart';

void main() {
  setUp(CheckInMockSource.reset);

  testWidgets('shows seeded check-in history and switches 30/90 day ranges', (
    tester,
  ) async {
    final deps = await TestDeps.signedIn();
    await pumpScreen(tester, const CheckInHistoryScreen(), deps);

    expect(find.text('Riwayat suasana hati'), findsOneWidget);
    expect(find.text('5 hari tercatat'), findsOneWidget);
    expect(find.text('30 hari'), findsOneWidget);
    expect(find.text('90 hari'), findsOneWidget);

    await tester.tap(find.text('90 hari'));
    await tester.pumpAndSettle();

    expect(find.text('5 hari tercatat'), findsOneWidget);
  });

  testWidgets('shows calm empty state when no check-ins exist', (tester) async {
    final deps = await TestDeps.signedIn(
      mockSettings: const MockSettings(
        checkins: MockScenario.empty,
        instant: true,
      ),
    );
    await pumpScreen(tester, const CheckInHistoryScreen(), deps);

    expect(find.text('Belum ada catatan di rentang ini'), findsOneWidget);
  });
}
