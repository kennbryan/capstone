import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:msu_wellbeing/core/config/app_config.dart';
import 'package:msu_wellbeing/features/auth/data/sources/demo_accounts.dart';
import 'package:msu_wellbeing/l10n/l10n.dart';

/// "Masuk dengan akun demo": fills the form with the demo account. Shown
/// only when `DEMO_LOGIN` is on, never in `prod`.
class DemoAccountsButton extends ConsumerWidget {
  const new({required this.onPick, super.key});

  /// Called with the demo account.
  final ValueChanged<DemoAccount> onPick;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Compile-time guard, so builds with DEMO_LOGIN=false drop this.
    if (!AppConfig.demoLoginEnabled) return const SizedBox.shrink();
    if (ref.watch(appConfigProvider).environment.isProd) {
      return const SizedBox.shrink();
    }
    return TextButton.icon(
      icon: const Icon(Icons.person_outline),
      label: Text(context.l10n.loginDemo),
      onPressed: () => onPick(demoAccount),
    );
  }
}
