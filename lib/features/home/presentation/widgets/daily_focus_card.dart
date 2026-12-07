import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:msu_wellbeing/core/router/app_routes.dart';
import 'package:msu_wellbeing/core/theme/app_spacing.dart';
import 'package:msu_wellbeing/core/widgets/app_card.dart';
import 'package:msu_wellbeing/core/widgets/hero_card.dart';
import 'package:msu_wellbeing/features/checkin/presentation/controllers/checkin_controller.dart';
import 'package:msu_wellbeing/features/home/presentation/controllers/home_insights.dart';
import 'package:msu_wellbeing/l10n/l10n.dart';

/// "Langkah kecil hari ini": a gentle next step that adapts to today's
/// check-in. Before the check-in the hero is the one thing to do, so the
/// card stays hidden; it slides in as soon as the user says how they feel,
/// so the app visibly responds.
class DailyFocusCard extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final week = ref.watch(checkInControllerProvider);
    final focus = dailyFocusFor(week.value?.today?.mood);
    final visible = week.hasValue && focus != DailyFocus.start;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : AppDurations.long;
    return AnimatedSize(
      duration: duration,
      curve: AppDurations.curve,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: duration,
        switchInCurve: AppDurations.curve,
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween(
              begin: const Offset(0, 0.08),
              end: Offset.zero,
            ).animate(animation),
            child: child,
          ),
        ),
        child: visible
            ? Padding(
                key: ValueKey(focus),
                padding: const EdgeInsets.only(top: AppSpacing.lg),
                child: _FocusContent(focus: focus),
              )
            : const SizedBox(width: double.infinity),
      ),
    );
  }
}

class _FocusContent extends StatelessWidget {
  const new({required this.focus});

  final DailyFocus focus;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final (icon, title, body, actions) = switch (focus) {
      DailyFocus.start => (
        Icons.wb_twilight_outlined,
        l10n.focusStartTitle,
        l10n.focusStartBody,
        [_Action.breathing],
      ),
      DailyFocus.heavy => (
        Icons.favorite_outline,
        l10n.focusHeavyTitle,
        l10n.focusHeavyBody,
        [_Action.breathing, _Action.psychologist],
      ),
      DailyFocus.middle => (
        Icons.cloud_outlined,
        l10n.focusMiddleTitle,
        l10n.focusMiddleBody,
        [_Action.release, _Action.breathing],
      ),
      DailyFocus.good => (
        Icons.wb_sunny_outlined,
        l10n.focusGoodTitle,
        l10n.focusGoodBody,
        [_Action.learn, _Action.breathing],
      ),
    };

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.focusTitle, style: theme.textTheme.labelMedium),
          const SizedBox(height: AppSpacing.md),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GradientIconBadge(icon: icon),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.titleMedium),
                    const SizedBox(height: AppSpacing.xs),
                    Text(body, style: theme.textTheme.bodyMedium),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          // Side by side when they fit, stacked otherwise (large text).
          OverflowBar(
            spacing: AppSpacing.sm,
            overflowSpacing: AppSpacing.sm,
            alignment: MainAxisAlignment.start,
            children: [
              for (final (index, action) in actions.indexed)
                _ActionButton(action: action, primary: index == 0),
            ],
          ),
        ],
      ),
    );
  }
}

enum _Action { breathing, assistant, psychologist, release, learn }

class _ActionButton extends StatelessWidget {
  const new({required this.action, required this.primary});

  final _Action action;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final (icon, label, VoidCallback onTap) = switch (action) {
      _Action.breathing => (
        Icons.air,
        l10n.focusActionBreathing,
        () => context.push(AppRoutes.breathing),
      ),
      _Action.assistant => (
        Icons.smart_toy_outlined,
        l10n.focusActionAssistant,
        () => context.go(AppRoutes.chatAssistant),
      ),
      _Action.psychologist => (
        Icons.support_agent_outlined,
        l10n.focusActionPsychologist,
        () => context.go(AppRoutes.chatPsychologist),
      ),
      _Action.release => (
        Icons.cloud_outlined,
        l10n.focusActionRelease,
        () => context.push(AppRoutes.release),
      ),
      _Action.learn => (
        Icons.menu_book_outlined,
        l10n.focusActionLearn,
        () => context.go(AppRoutes.learn),
      ),
    };
    final iconWidget = Icon(icon, size: AppSizes.iconSm);
    return primary
        ? FilledButton.icon(
            onPressed: onTap,
            icon: iconWidget,
            label: Text(label),
          )
        : OutlinedButton.icon(
            onPressed: onTap,
            icon: iconWidget,
            label: Text(label),
          );
  }
}
