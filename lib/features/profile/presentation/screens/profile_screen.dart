import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:msu_wellbeing/core/router/app_routes.dart';
import 'package:msu_wellbeing/core/theme/app_spacing.dart';
import 'package:msu_wellbeing/core/widgets/app_card.dart';
import 'package:msu_wellbeing/core/widgets/hero_card.dart';
import 'package:msu_wellbeing/core/widgets/section_header.dart';
import 'package:msu_wellbeing/core/widgets/tab_scaffold.dart';
import 'package:msu_wellbeing/features/auth/presentation/controllers/auth_controller.dart';
import 'package:msu_wellbeing/features/learn/presentation/controllers/learn_controllers.dart';
import 'package:msu_wellbeing/features/profile/presentation/controllers/settings_controllers.dart';
import 'package:msu_wellbeing/features/profile/presentation/widgets/profile_widgets.dart';
import 'package:msu_wellbeing/l10n/l10n.dart';

/// Profil: name, privacy (with the consent history inside), assistant
/// memory, app lock, check-in reminder, haptics, theme, help, about, and
/// logout.
class ProfileScreen extends ConsumerWidget {
  const new({super.key});

  Future<void> _toggleLock(
    BuildContext context,
    WidgetRef ref, {
    required bool enabled,
  }) async {
    final l10n = context.l10n;
    final result = await ref
        .read(appLockControllerProvider.notifier)
        .setEnabled(enabled: enabled, reason: l10n.lockReason);
    if (!context.mounted || result == AppLockChange.changed) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result == AppLockChange.unsupported
              ? l10n.profileAppLockUnsupported
              : l10n.profileAppLockFailed,
        ),
      ),
    );
  }

  Future<void> _logout(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.logoutConfirmTitle),
        content: Text(l10n.logoutConfirmBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.logoutConfirm),
          ),
        ],
      ),
    );
    if (confirmed ?? false) {
      await ref.read(authControllerProvider.notifier).logout();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final lock = ref.watch(appLockControllerProvider).value;
    final supported = ref.watch(appLockSupportedProvider).value ?? true;
    final themeMode = ref.watch(themeModeControllerProvider);
    final haptics = ref.watch(hapticsControllerProvider);

    Widget tile({
      required IconData icon,
      required String title,
      String? subtitle,
      VoidCallback? onTap,
    }) => ListTile(
      leading: TonalIconBadge(icon: icon),
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle),
      trailing: onTap == null ? null : const Icon(Icons.chevron_right),
      onTap: onTap,
    );

    return TabScaffold(
      title: l10n.navProfile,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screen,
          AppSpacing.sm,
          AppSpacing.screen,
          AppSpacing.xxl,
        ),
        children: [
          const ProfileHeader(),
          const SizedBox(height: AppSpacing.xl),
          SectionHeader(title: l10n.profileSectionAccount),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                tile(
                  icon: Icons.privacy_tip_outlined,
                  title: l10n.profilePrivacy,
                  subtitle: l10n.profilePrivacySubtitle,
                  onTap: () => context.push(AppRoutes.privacy),
                ),
                tile(
                  icon: Icons.psychology_alt_outlined,
                  title: l10n.memoryTitle,
                  subtitle: l10n.memorySubtitle,
                  onTap: () => context.push(AppRoutes.assistantMemory),
                ),
                SwitchListTile(
                  secondary: const TonalIconBadge(icon: Icons.lock_outline),
                  title: Text(l10n.profileAppLock),
                  subtitle: Text(
                    supported
                        ? l10n.profileAppLockSubtitle
                        : l10n.profileAppLockUnsupported,
                  ),
                  value: lock?.enabled ?? false,
                  onChanged: !supported || lock == null
                      ? null
                      : (value) => _toggleLock(context, ref, enabled: value),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          SectionHeader(title: l10n.profileSectionApp),
          const _ReminderCard(),
          const SizedBox(height: AppSpacing.md),
          AppCard(
            padding: EdgeInsets.zero,
            child: SwitchListTile(
              secondary: const TonalIconBadge(icon: Icons.vibration),
              title: Text(l10n.profileHaptics),
              subtitle: Text(l10n.profileHapticsSubtitle),
              value: haptics,
              onChanged: (value) => ref
                  .read(hapticsControllerProvider.notifier)
                  .toggle(enabled: value),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            l10n.profileTheme,
            style: Theme.of(context).textTheme.labelMedium,
          ),
          const SizedBox(height: AppSpacing.sm),
          SegmentedButton<ThemeMode>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(
                value: ThemeMode.system,
                label: Text(l10n.themeSystem),
              ),
              ButtonSegment(
                value: ThemeMode.light,
                label: Text(l10n.themeLight),
              ),
              ButtonSegment(value: ThemeMode.dark, label: Text(l10n.themeDark)),
            ],
            selected: {themeMode},
            onSelectionChanged: (selection) => ref
                .read(themeModeControllerProvider.notifier)
                .select(selection.first),
          ),
          const SizedBox(height: AppSpacing.lg),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                tile(
                  icon: Icons.support_outlined,
                  title: l10n.profileEmergency,
                  onTap: () => context.push(AppRoutes.crisis),
                ),
                tile(
                  icon: Icons.info_outline,
                  title: l10n.profileAbout,
                  onTap: () => showAboutSheet(context),
                ),
                tile(
                  icon: Icons.logout,
                  title: l10n.profileLogout,
                  onTap: () => _logout(context, ref),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The daily check-in reminder: a switch, and once it is on, the time and a
/// way to see the notification right away.
class _ReminderCard extends ConsumerWidget {
  const new();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final reminder = ref.watch(checkInReminderControllerProvider);
    final controller = ref.read(checkInReminderControllerProvider.notifier);
    final text = (
      title: l10n.reminderTitle,
      body: l10n.reminderBody,
      channel: l10n.reminderChannel,
    );
    final time = MaterialLocalizations.of(context)
        .formatTimeOfDay(reminder.time, alwaysUse24HourFormat: true);

    void report(ReminderChange result) {
      if (!context.mounted || result == ReminderChange.changed) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result == ReminderChange.denied
                ? l10n.profileReminderDenied
                : l10n.profileReminderFailed,
          ),
        ),
      );
    }

    Future<void> pickTime() async {
      final picked = await showTimePicker(
        context: context,
        initialTime: reminder.time,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
          child: child!,
        ),
      );
      if (picked == null) return;
      report(await controller.setTime(picked, text));
    }

    return AppCard(
      padding: EdgeInsets.zero,
      child: AnimatedSize(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : AppDurations.medium,
        curve: AppDurations.curve,
        alignment: Alignment.topCenter,
        child: Column(
          children: [
            SwitchListTile(
              secondary: const TonalIconBadge(
                icon: Icons.notifications_active_outlined,
              ),
              title: Text(l10n.profileReminder),
              subtitle: Text(
                reminder.enabled
                    ? l10n.profileReminderOn(time)
                    : l10n.profileReminderOff,
              ),
              value: reminder.enabled,
              onChanged: (value) async => report(
                await controller.setEnabled(enabled: value, text: text),
              ),
            ),
            if (reminder.enabled) ...[
              ListTile(
                leading: const TonalIconBadge(icon: Icons.schedule),
                title: Text(l10n.profileReminderTime),
                trailing: Text(time),
                onTap: pickTime,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
