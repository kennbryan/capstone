import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:msu_wellbeing/core/theme/app_colors.dart';
import 'package:msu_wellbeing/core/theme/app_spacing.dart';
import 'package:msu_wellbeing/core/utils/date_formatter.dart';
import 'package:msu_wellbeing/core/widgets/app_card.dart';
import 'package:msu_wellbeing/core/widgets/hero_card.dart';
import 'package:msu_wellbeing/core/widgets/primary_button.dart';
import 'package:msu_wellbeing/core/widgets/section_header.dart';
import 'package:msu_wellbeing/core/widgets/state_views.dart';
import 'package:msu_wellbeing/features/learn/domain/entities/learn_ref.dart';
import 'package:msu_wellbeing/features/learn/domain/entities/self_care.dart';
import 'package:msu_wellbeing/features/learn/presentation/controllers/learn_controllers.dart';
import 'package:msu_wellbeing/features/learn/presentation/controllers/self_care_controller.dart';
import 'package:msu_wellbeing/features/learn/presentation/widgets/self_care_widgets.dart';
import 'package:msu_wellbeing/l10n/l10n.dart';

/// "Self-care harian": a short checklist of small habits for today, with
/// the last seven days as gently filling rings. No streaks to lose: an
/// empty day simply stays empty. Kept on this device only (see
/// [SelfCareController]).
class SelfCareScreen extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<SelfCareScreen> createState() => _SelfCareScreenState();
}

class _SelfCareScreenState extends ConsumerState<SelfCareScreen> {
  bool _recorded = false;

  Future<void> _toggle(SelfCare care, String id) async {
    final today = SelfCareController.current();
    final wasDone = care.doneOn(today).contains(id);
    final ok = await ref.read(selfCareControllerProvider.notifier).toggle(id);
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(context.l10n.selfCareFailed)));
      return;
    }
    if (wasDone) return;
    if (ref.read(hapticsControllerProvider)) {
      final next = ref.read(selfCareControllerProvider).value;
      final allDone = next != null && next.progressOn(today) >= 1;
      unawaited(
        allDone
            ? HapticFeedback.mediumImpact()
            : HapticFeedback.selectionClick(),
      );
    }
    // One visit grows the garden once, however many habits are ticked.
    if (!_recorded) {
      _recorded = true;
      unawaited(
        ref
            .read(gardenControllerProvider.notifier)
            .recordSession(LearnKind.selfCare),
      );
    }
  }

  Future<void> _edit(SelfCare care) async {
    final chosen = await showModalBottomSheet<_Choice>(
      context: context,
      // Above the tab bar, so the field and button stay clear of it.
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _HabitPicker(care: care),
    );
    if (chosen == null || !mounted) return;
    final ok = await ref
        .read(selfCareControllerProvider.notifier)
        .setHabits(chosen.ids, chosen.own);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(context.l10n.selfCareFailed)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = ref.watch(selfCareControllerProvider);
    final care = state.value;
    final today = SelfCareController.current();

    return Scaffold(
      appBar: AppBar(title: Text(l10n.exerciseSelfCareTitle)),
      body: SafeArea(
        top: false,
        child: care == null
            ? switch (state) {
                AsyncError(:final error) => ErrorView(
                  error: error,
                  onRetry: () => ref.invalidate(selfCareControllerProvider),
                ),
                _ => const LoadingView(),
              }
            : ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.screen,
                  AppSpacing.sm,
                  AppSpacing.screen,
                  AppSpacing.xxl,
                ),
                children: [
                  _Summary(care: care, today: today),
                  const SizedBox(height: AppSpacing.xl),
                  SectionHeader(
                    title: l10n.selfCareTodayTitle,
                    actionLabel: l10n.selfCareEdit,
                    onAction: () => _edit(care),
                  ),
                  for (final id in care.habits) ...[
                    _HabitTile(
                      care: care,
                      id: id,
                      done: care.doneOn(today).contains(id),
                      onTap: () => _toggle(care, id),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                  ],
                  const SizedBox(height: AppSpacing.lg),
                  SectionHeader(title: l10n.selfCareWeekTitle),
                  _Week(care: care, today: today),
                ],
              ),
      ),
    );
  }
}

/// Today's ring and a kind line that follows how much is done.
class _Summary extends StatelessWidget {
  const new({required this.care, required this.today});

  final SelfCare care;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final onBrand = context.gradients.onBrand;
    final done = care.doneOn(today).length;
    final total = care.habits.length;
    final message = switch (done) {
      0 => l10n.selfCareNoneDone,
      _ when done >= total => l10n.selfCareAllDone,
      _ => l10n.selfCareSomeDone,
    };
    return HeroCard(
      padding: const EdgeInsets.all(AppSpacing.lg + AppSpacing.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SelfCareRing(
                progress: care.progressOn(today),
                size: AppSizes.avatarLg + AppSpacing.xl,
                color: onBrand,
                track: onBrand.withValues(alpha: 0.24),
                child: Text(
                  '$done/$total',
                  style: theme.textTheme.titleMedium?.copyWith(color: onBrand),
                ),
              ),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.selfCareProgress(done, total),
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: onBrand,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      message,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: onBrand.withValues(alpha: 0.9),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            l10n.selfCareIntro,
            style: theme.textTheme.bodySmall?.copyWith(
              color: onBrand.withValues(alpha: 0.88),
            ),
          ),
        ],
      ),
    );
  }
}

class _HabitTile extends StatelessWidget {
  const new({
    required this.care,
    required this.id,
    required this.done,
    required this.onTap,
  });

  final SelfCare care;
  final String id;
  final bool done;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : AppDurations.medium;
    return Semantics(
      checked: done,
      child: AppCard(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md,
        ),
        child: Row(
          children: [
            TonalIconBadge(icon: care.iconOf(id)),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    care.titleOf(id, l10n),
                    style: theme.textTheme.titleSmall,
                  ),
                  Text(care.tipOf(id, l10n), style: theme.textTheme.bodySmall),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            ExcludeSemantics(
              child: AnimatedContainer(
                duration: duration,
                curve: AppDurations.curve,
                width: AppSizes.iconLg,
                height: AppSizes.iconLg,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: done ? scheme.primary : Colors.transparent,
                  border: Border.all(
                    color: done ? scheme.primary : scheme.outline,
                    width: AppSizes.borderStrong,
                  ),
                ),
                child: AnimatedSwitcher(
                  duration: duration,
                  transitionBuilder: (child, animation) =>
                      ScaleTransition(scale: animation, child: child),
                  child: done
                      ? Icon(
                          Icons.check,
                          key: const ValueKey(true),
                          size: AppSizes.iconSm,
                          color: scheme.onPrimary,
                        )
                      : const SizedBox.shrink(key: ValueKey(false)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The last seven days, oldest first, each as a ring that fills with the
/// share of habits done that day.
class _Week extends StatelessWidget {
  const new({required this.care, required this.today});

  final SelfCare care;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final day = DateFormatter.dateOnly(today);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (var i = 6; i >= 0; i--)
                _DayRing(
                  date: day.subtract(Duration(days: i)),
                  care: care,
                  isToday: i == 0,
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            l10n.selfCareWeekCaption,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _DayRing extends StatelessWidget {
  const new({required this.date, required this.care, required this.isToday});

  final DateTime date;
  final SelfCare care;
  final bool isToday;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final weekday = DateFormatter.weekdayShort(date);
    return Semantics(
      label: l10n.selfCareDayLabel(
        DateFormatter.weekdayLong(date),
        care.doneOn(date).length,
        care.habits.length,
      ),
      child: ExcludeSemantics(
        child: Column(
          children: [
            SelfCareRing(
              progress: care.progressOn(date),
              size: AppSizes.avatar - AppSpacing.xs,
              color: scheme.primary,
              track: scheme.primaryContainer,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              weekday,
              style: theme.textTheme.labelSmall?.copyWith(
                color: isToday ? scheme.primary : scheme.onSurfaceVariant,
                fontWeight: isToday ? FontWeight.w700 : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// What the picker returns: ids to follow, and all of the user's own.
typedef _Choice = ({List<String> ids, Map<String, String> own});

/// Bottom sheet to choose up to [SelfCare.maxItems] items and to write up
/// to [SelfCare.maxCustom] of the user's own. Own items stay even when not
/// chosen; once five are chosen, new ones are still saved but start
/// unchosen. Text still in the field when saving is added too.
class _HabitPicker extends StatefulWidget {
  const new({required this.care});

  final SelfCare care;

  @override
  State<_HabitPicker> createState() => _HabitPickerState();
}

class _HabitPickerState extends State<_HabitPicker> {
  late final Set<String> _chosen = {...widget.care.habits};
  late final Map<String, String> _own = {...widget.care.custom};
  final _text = TextEditingController();

  String get _pending => _text.text.trim();

  /// Five chosen: the rest can be seen but not chosen.
  bool get _full => _chosen.length >= SelfCare.maxItems;

  /// Five of the user's own written: no more can be added.
  bool get _ownFull => _own.length >= SelfCare.maxCustom;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _add() {
    final text = _pending;
    if (text.isEmpty || _ownFull) return;
    setState(() {
      final id = 'custom-${DateTime.now().microsecondsSinceEpoch}';
      _own[id] = text;
      if (!_full) _chosen.add(id);
      _text.clear();
    });
  }

  void _toggle(String id, {required bool selected}) =>
      setState(() => selected ? _chosen.add(id) : _chosen.remove(id));

  void _save() {
    _add();
    Navigator.of(context).pop((
      ids: [
        for (final habit in SelfCareHabit.values)
          if (_chosen.contains(habit.name)) habit.name,
        for (final id in _own.keys)
          if (_chosen.contains(id)) id,
      ],
      own: _own,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    // At least one item must stay chosen, counting text about to be added.
    final canSave =
        _chosen.isNotEmpty || (_pending.isNotEmpty && !_ownFull && !_full);
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.screen,
          0,
          AppSpacing.screen,
          AppSpacing.lg + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.selfCareEditTitle, style: theme.textTheme.titleMedium),
            const SizedBox(height: AppSpacing.xs),
            Text(
              l10n.selfCareEditHint(SelfCare.maxItems),
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              l10n.selfCareChosen(_chosen.length, SelfCare.maxItems),
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (final habit in SelfCareHabit.values)
                  FilterChip(
                    avatar: _chosen.contains(habit.name)
                        ? null
                        : Icon(habit.icon, size: AppSizes.iconSm),
                    label: Text(habit.title(l10n)),
                    selected: _chosen.contains(habit.name),
                    // Once five are chosen, only unticking is possible.
                    onSelected: _full && !_chosen.contains(habit.name)
                        ? null
                        : (selected) => _toggle(habit.name, selected: selected),
                  ),
                // The user's own sit with the rest; ✕ removes one for good.
                for (final MapEntry(key: id, value: text) in _own.entries)
                  InputChip(
                    showCheckmark: false,
                    avatar: Icon(
                      _chosen.contains(id) ? Icons.star : Icons.star_outline,
                      size: AppSizes.iconSm,
                    ),
                    label: Text(text),
                    selected: _chosen.contains(id),
                    onSelected: _full && !_chosen.contains(id)
                        ? null
                        : (selected) => _toggle(id, selected: selected),
                    deleteButtonTooltipMessage: l10n.selfCareOwnRemove,
                    onDeleted: () => setState(() {
                      _own.remove(id);
                      _chosen.remove(id);
                    }),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.xl),
            Text(
              l10n.selfCareOwnTitle(_own.length, SelfCare.maxCustom),
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: AppSpacing.sm),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    controller: _text,
                    // Off once five of the user's own are written.
                    enabled: !_ownFull,
                    maxLength: SelfCare.maxCustomLength,
                    enableIMEPersonalizedLearning: false,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.done,
                    decoration: InputDecoration(hintText: l10n.selfCareOwnHint),
                    onChanged: (_) => setState(() {}),
                    onSubmitted: (_) => _add(),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                IconButton.filledTonal(
                  tooltip: l10n.selfCareOwnAdd,
                  onPressed: _ownFull || _pending.isEmpty ? null : _add,
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            PrimaryButton(
              label: l10n.selfCareSave,
              onPressed: canSave ? _save : null,
            ),
          ],
        ),
      ),
    );
  }
}
