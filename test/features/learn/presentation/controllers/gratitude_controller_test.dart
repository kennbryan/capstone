import 'package:flutter_test/flutter_test.dart';
import 'package:msu_wellbeing/core/storage/secure_storage_service.dart';
import 'package:msu_wellbeing/features/auth/data/sources/demo_accounts.dart';
import 'package:msu_wellbeing/features/auth/presentation/controllers/auth_controller.dart';
import 'package:msu_wellbeing/features/learn/presentation/controllers/gratitude_controller.dart';

import '../../../../helpers/pump_app.dart';

void main() {
  test('the jar survives logout and stays with its own account', () async {
    final deps = await TestDeps.signedIn();
    final container = deps.container();
    addTearDown(container.dispose);
    final auth = container.read(authControllerProvider.notifier);
    await container.read(authControllerProvider.future);
    await container.read(gratitudeJarProvider.future);

    expect(
      await container.read(gratitudeJarProvider.notifier).add('teh hangat'),
      isTrue,
    );
    await auth.logout();

    // Logout wipes the session but keeps this account's jar.
    final jarKey = SecureKeys.gratitudeJar('usr_test');
    expect(deps.secureStorage.values.keys, [jarKey]);
    expect(deps.secureStorage.values[jarKey], contains('teh hangat'));

    // Another account on the same device starts with an empty jar.
    await auth.login(email: demoAccount.email, password: demoPassword);
    expect(await container.read(gratitudeJarProvider.future), isEmpty);
    expect(deps.secureStorage.values[jarKey], contains('teh hangat'));
  });
}
