import 'package:flutter_test/flutter_test.dart';
import 'package:msu_wellbeing/core/storage/secure_storage_service.dart';
import 'package:msu_wellbeing/features/auth/data/sources/demo_accounts.dart';
import 'package:msu_wellbeing/features/auth/presentation/controllers/auth_controller.dart';
import 'package:msu_wellbeing/features/learn/domain/entities/self_care.dart';
import 'package:msu_wellbeing/features/learn/presentation/controllers/self_care_controller.dart';

import '../../../../helpers/pump_app.dart';

void main() {
  tearDown(() => SelfCareController.now = DateTime.now);

  test('the checklist survives logout and stays with its account', () async {
    SelfCareController.now = () => DateTime(2026, 12, 7, 9);
    final deps = await TestDeps.signedIn();
    final container = deps.container();
    addTearDown(container.dispose);
    final auth = container.read(authControllerProvider.notifier);
    await container.read(authControllerProvider.future);
    await container.read(selfCareControllerProvider.future);

    final notifier = container.read(selfCareControllerProvider.notifier);
    expect(await notifier.toggle('water'), isTrue);
    expect(await notifier.setHabits(const [], const {}), isFalse);
    // Own items are trimmed and clipped; five are followed and five kept.
    final own = {
      for (var i = 0; i < 7; i++) 'custom-$i': '  ceklis $i${'x' * 50}  ',
    };
    expect(await notifier.setHabits(['water', ...own.keys], own), isTrue);
    final saved = container.read(selfCareControllerProvider).value!;
    expect(saved.habits, hasLength(SelfCare.maxItems));
    expect(saved.habits.first, 'water');
    expect(saved.custom, hasLength(SelfCare.maxCustom));
    expect(
      saved.custom.values.every((t) => t.length == SelfCare.maxCustomLength),
      isTrue,
    );
    await auth.logout();

    final key = SecureKeys.selfCare('usr_test');
    expect(deps.secureStorage.values.keys, [key]);
    expect(deps.secureStorage.values[key], contains('water'));

    // Another account on the same device starts fresh.
    await auth.login(email: demoAccount.email, password: demoPassword);
    final other = await container.read(selfCareControllerProvider.future);
    expect(other.done, isEmpty);
    expect(other.habits, SelfCare.defaultHabits);
  });
}
