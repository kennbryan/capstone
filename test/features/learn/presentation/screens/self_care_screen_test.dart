import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:msu_wellbeing/core/storage/secure_storage_service.dart';
import 'package:msu_wellbeing/features/learn/presentation/controllers/self_care_controller.dart';
import 'package:msu_wellbeing/features/learn/presentation/screens/self_care_screen.dart';

import '../../../../helpers/pump_app.dart';

void main() {
  tearDown(() => SelfCareController.now = DateTime.now);

  testWidgets('ticking a habit fills today and grows the garden', (
    tester,
  ) async {
    final deps = await TestDeps.signedIn();
    await pumpScreen(tester, const SelfCareScreen(), deps);

    expect(find.text('0 dari 5 hari ini'), findsOneWidget);
    await tester.ensureVisible(find.text('Minum air yang cukup'));
    await tester.tap(find.text('Minum air yang cukup'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('1 dari 5 hari ini'), -200);
    expect(find.text('1 dari 5 hari ini'), findsOneWidget);
    expect(
      deps.secureStorage.values[SecureKeys.selfCare('usr_test')],
      contains('water'),
    );
    expect(deps.prefs.gardenSessions, 1);
  });

  testWidgets('the checklist can be changed', (tester) async {
    final deps = await TestDeps.signedIn();
    await pumpScreen(tester, const SelfCareScreen(), deps);

    await tester.tap(find.text('Atur ceklis'));
    await tester.pumpAndSettle();
    // Five are already chosen, so a sixth cannot be ticked.
    final worship = find.widgetWithText(FilterChip, 'Waktu ibadah yang tenang');
    await tester.tap(worship);
    await tester.pump();
    expect(find.text('5/5 dipilih'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilterChip, 'Tidur cukup'));
    await tester.pump();
    await tester.tap(worship);
    await tester.pump();
    await tester.ensureVisible(find.text('Simpan'));
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    expect(find.text('0 dari 5 hari ini'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Waktu ibadah yang tenang'), 200);
    expect(find.text('Waktu ibadah yang tenang'), findsOneWidget);
    expect(find.text('Tidur cukup'), findsNothing);
  });

  testWidgets('own items are saved even when five are already chosen', (
    tester,
  ) async {
    final deps = await TestDeps.signedIn();
    await pumpScreen(tester, const SelfCareScreen(), deps);

    await tester.tap(find.text('Atur ceklis'));
    await tester.pumpAndSettle();
    expect(find.text('5/5 dipilih'), findsOneWidget);
    // Typed but not added with +: saving keeps it anyway.
    await tester.ensureVisible(find.byType(TextField));
    await tester.enterText(find.byType(TextField), 'Baca buku 10 halaman');
    await tester.pump();
    await tester.ensureVisible(find.text('Simpan'));
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    // Saved, but not chosen: five were already chosen.
    expect(find.text('0 dari 5 hari ini'), findsOneWidget);
    expect(
      deps.secureStorage.values[SecureKeys.selfCare('usr_test')],
      contains('Baca buku 10 halaman'),
    );

    await tester.tap(find.text('Atur ceklis'));
    await tester.pumpAndSettle();
    final own = find.widgetWithText(InputChip, 'Baca buku 10 halaman');
    expect(tester.widget<InputChip>(own).selected, isFalse);
    expect(tester.widget<InputChip>(own).onSelected, isNull);
    // Letting one go makes room to choose it.
    await tester.tap(find.widgetWithText(FilterChip, 'Tidur cukup'));
    await tester.pump();
    await tester.tap(own);
    await tester.pump();
    expect(find.text('5/5 dipilih'), findsOneWidget);
    await tester.ensureVisible(find.text('Simpan'));
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('Baca buku 10 halaman'), 200);
    expect(find.text('Tidur cukup'), findsNothing);
  });

  testWidgets('no more than five own items can be written', (tester) async {
    await pumpScreen(tester, const SelfCareScreen(), await TestDeps.signedIn());

    await tester.tap(find.text('Atur ceklis'));
    await tester.pumpAndSettle();
    for (var i = 1; i <= 5; i++) {
      await tester.ensureVisible(find.byType(TextField));
      await tester.enterText(find.byType(TextField), 'Ceklis $i');
      await tester.pump();
      await tester.tap(find.byTooltip('Tambah ceklis'));
      await tester.pump();
    }
    expect(find.text('Tambah ceklis sendiri (5/5)'), findsOneWidget);
    expect(find.byType(InputChip), findsNWidgets(5));
    expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
  });

  testWidgets('Beranda shows today and opens the checklist', (tester) async {
    await pumpApp(tester, await TestDeps.signedIn());

    await tester.scrollUntilVisible(
      find.text('Self-care hari ini'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Mulai dari satu langkah kecil'), findsOneWidget);
    await tester.tap(find.text('Self-care hari ini'));
    await tester.pumpAndSettle();
    expect(find.text('0 dari 5 hari ini'), findsOneWidget);
  });
}
