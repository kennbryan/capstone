import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:msu_wellbeing/core/router/app_routes.dart';
import 'package:msu_wellbeing/core/theme/app_spacing.dart';
import 'package:msu_wellbeing/core/widgets/app_card.dart';
import 'package:msu_wellbeing/features/learn/domain/entities/self_care.dart';
import 'package:msu_wellbeing/features/learn/presentation/controllers/self_care_controller.dart';
import 'package:msu_wellbeing/l10n/l10n.dart';

/// How a [SelfCareHabit] looks.
extension SelfCareHabitDisplay on SelfCareHabit {
  IconData get icon => switch (this) {
    SelfCareHabit.water => Icons.water_drop_outlined,
    SelfCareHabit.meals => Icons.restaurant_outlined,
    SelfCareHabit.move => Icons.directions_walk,
    SelfCareHabit.sleep => Icons.bedtime_outlined,
    SelfCareHabit.screenBreak => Icons.phonelink_erase_outlined,
    SelfCareHabit.freshAir => Icons.wb_sunny_outlined,
    SelfCareHabit.connect => Icons.chat_bubble_outline,
    SelfCareHabit.tidy => Icons.cleaning_services_outlined,
    SelfCareHabit.worship => Icons.mosque_outlined,
  };

  String title(AppLocalizations l10n) => switch (this) {
    SelfCareHabit.water => l10n.selfCareWater,
    SelfCareHabit.meals => l10n.selfCareMeals,
    SelfCareHabit.move => l10n.selfCareMove,
    SelfCareHabit.sleep => l10n.selfCareSleep,
    SelfCareHabit.screenBreak => l10n.selfCareScreenBreak,
    SelfCareHabit.freshAir => l10n.selfCareFreshAir,
    SelfCareHabit.connect => l10n.selfCareConnect,
    SelfCareHabit.tidy => l10n.selfCareTidy,
    SelfCareHabit.worship => l10n.selfCareWorship,
  };

  String tip(AppLocalizations l10n) => switch (this) {
    SelfCareHabit.water => l10n.selfCareWaterTip,
    SelfCareHabit.meals => l10n.selfCareMealsTip,
    SelfCareHabit.move => l10n.selfCareMoveTip,
    SelfCareHabit.sleep => l10n.selfCareSleepTip,
    SelfCareHabit.screenBreak => l10n.selfCareScreenBreakTip,
    SelfCareHabit.freshAir => l10n.selfCareFreshAirTip,
    SelfCareHabit.connect => l10n.selfCareConnectTip,
    SelfCareHabit.tidy => l10n.selfCareTidyTip,
    SelfCareHabit.worship => l10n.selfCareWorshipTip,
  };
}

/// How an item of a [SelfCare] checklist looks, by id: ready-made habits
/// use their own icon and tip, the user's own a star.
extension SelfCareItemDisplay on SelfCare {
  IconData iconOf(String id) => SelfCare.preset(id)?.icon ?? Icons.star_outline;

  String titleOf(String id, AppLocalizations l10n) =>
      SelfCare.preset(id)?.title(l10n) ?? custom[id] ?? '';

  String tipOf(String id, AppLocalizations l10n) =>
      SelfCare.preset(id)?.tip(l10n) ?? l10n.selfCareOwnTip;
}

/// A ring that fills smoothly with [progress] (0 to 1), with an optional
/// [child] in the middle.
class SelfCareRing extends StatelessWidget {
  const new({
    required this.progress,
    required this.size,
    required this.color,
    required this.track,
    this.child,
    super.key,
  });

  final double progress;
  final double size;
  final Color color;
  final Color track;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : AppDurations.long;
    return SizedBox.square(
      dimension: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: progress.clamp(0, 1)),
              duration: duration,
              curve: AppDurations.curve,
              builder: (context, value, _) => CircularProgressIndicator(
                value: value,
                strokeWidth: size * 0.12,
                strokeCap: StrokeCap.round,
                color: color,
                backgroundColor: track,
              ),
            ),
          ),
          ?child,
        ],
      ),
    );
  }
}

/// Beranda card: today's self-care at a glance, opening the checklist.
class SelfCareHomeCard extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final care = ref.watch(selfCareControllerProvider).value;
    if (care == null) return const SizedBox.shrink();
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final today = SelfCareController.current();
    final done = care.doneOn(today).length;
    return AppCard(
      onTap: () => context.push(AppRoutes.selfCare),
      child: Row(
        children: [
          SelfCareRing(
            progress: care.progressOn(today),
            size: AppSizes.tileIcon,
            color: scheme.primary,
            track: scheme.primaryContainer,
            child: Icon(
              Icons.spa_outlined,
              size: AppSizes.iconSm,
              color: scheme.primary,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.selfCareHomeTitle, style: theme.textTheme.titleSmall),
                Text(
                  done == 0
                      ? l10n.selfCareHomeEmpty
                      : l10n.selfCareProgress(done, care.habits.length),
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right),
        ],
      ),
    );
  }
}
