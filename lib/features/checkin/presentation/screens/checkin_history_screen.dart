import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:msu_wellbeing/core/security/secure_screen.dart';
import 'package:msu_wellbeing/core/theme/app_colors.dart';
import 'package:msu_wellbeing/core/theme/app_spacing.dart';
import 'package:msu_wellbeing/core/utils/date_formatter.dart';
import 'package:msu_wellbeing/core/widgets/app_card.dart';
import 'package:msu_wellbeing/core/widgets/help_button.dart';
import 'package:msu_wellbeing/core/widgets/state_views.dart';
import 'package:msu_wellbeing/features/checkin/domain/entities/check_in.dart';
import 'package:msu_wellbeing/features/checkin/presentation/controllers/checkin_history_controller.dart';
import 'package:msu_wellbeing/features/checkin/presentation/widgets/mood_face.dart';
import 'package:msu_wellbeing/features/checkin/presentation/widgets/mood_style.dart';
import 'package:msu_wellbeing/l10n/l10n.dart';

/// Multi-week check-in history (30 or 90 days) with private notes.
/// Screenshots are blocked while visible.
class CheckInHistoryScreen extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<CheckInHistoryScreen> createState() =>
      _CheckInHistoryScreenState();
}

class _CheckInHistoryScreenState extends ConsumerState<CheckInHistoryScreen> {
  int _days = 30;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final history = ref.watch(checkInHistoryProvider(days: _days));

    Future<void> refresh() async {
      ref.invalidate(checkInHistoryProvider(days: _days));
      try {
        await ref.read(checkInHistoryProvider(days: _days).future);
      } on Object {
        // ErrorView handles the failure state.
      }
    }

    return SecureScreen(
      child: Scaffold(
        appBar: AppBar(
          title: Text(l10n.checkInHistoryTitle),
          actions: const [HelpButton()],
        ),
        body: RefreshIndicator(
          onRefresh: refresh,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.screen,
              AppSpacing.sm,
              AppSpacing.screen,
              AppSpacing.xxl,
            ),
            children: [
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<int>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(
                      value: 30,
                      label: Text(l10n.checkInHistoryRange30),
                    ),
                    ButtonSegment(
                      value: 90,
                      label: Text(l10n.checkInHistoryRange90),
                    ),
                  ],
                  selected: {_days},
                  onSelectionChanged: (selection) =>
                      setState(() => _days = selection.first),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              switch (history) {
                AsyncData(:final value) when value.isEmpty => EmptyView(
                  title: l10n.checkInHistoryEmptyTitle,
                  message: l10n.checkInHistoryEmptyBody,
                ),
                AsyncData(:final value) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _HistorySummaryCard(items: value),
                    const SizedBox(height: AppSpacing.md),
                    for (final item in value) ...[
                      _CheckInEntryCard(item: item),
                      const SizedBox(height: AppSpacing.sm),
                    ],
                  ],
                ),
                AsyncError(:final error) => ErrorView(
                  error: error,
                  onRetry: () =>
                      ref.invalidate(checkInHistoryProvider(days: _days)),
                ),
                _ => const LoadingView(),
              },
            ],
          ),
        ),
      ),
    );
  }
}

class _HistorySummaryCard extends StatelessWidget {
  const new({required this.items});

  final List<CheckIn> items;

  int _mostCommonMood() {
    final counts = <int, int>{};
    for (final item in items) {
      counts[item.mood] = (counts[item.mood] ?? 0) + 1;
    }
    var bestMood = items.first.mood;
    var bestCount = 0;
    counts.forEach((mood, count) {
      if (count > bestCount || (count == bestCount && mood > bestMood)) {
        bestMood = mood;
        bestCount = count;
      }
    });
    return bestMood;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final moods = context.gradients.moods;
    final common = _mostCommonMood();
    final moodColor = moods[(common - 1).clamp(0, moods.length - 1)];

    return AppCard(
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: moodColor.withValues(alpha: 0.16),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: MoodFace(mood: common, color: moodColor, size: 28),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.checkInHistorySummary(items.length),
                  style: theme.textTheme.titleSmall,
                ),
                const SizedBox(height: AppSpacing.xs / 2),
                Text(
                  l10n.checkInHistoryMostCommon(moodLabel(l10n, common)),
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CheckInEntryCard extends StatelessWidget {
  const new({required this.item});

  final CheckIn item;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final moods = context.gradients.moods;
    final moodColor = moods[(item.mood - 1).clamp(0, moods.length - 1)];
    final note = item.note?.trim();

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: moodColor.withValues(alpha: 0.16),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: MoodFace(mood: item.mood, color: moodColor, size: 24),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  DateFormatter.fullDate(item.date),
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs / 2),
                Text(
                  moodLabel(l10n, item.mood),
                  style: theme.textTheme.titleSmall,
                ),
                if (note != null && note.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Text(note, style: theme.textTheme.bodyMedium),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
