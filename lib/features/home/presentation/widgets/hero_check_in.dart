import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:msu_wellbeing/core/theme/app_colors.dart';
import 'package:msu_wellbeing/core/theme/app_spacing.dart';
import 'package:msu_wellbeing/core/widgets/app_card.dart';
import 'package:msu_wellbeing/core/widgets/error_message.dart';
import 'package:msu_wellbeing/features/checkin/domain/entities/check_in.dart';
import 'package:msu_wellbeing/features/checkin/presentation/controllers/checkin_controller.dart';
import 'package:msu_wellbeing/features/checkin/presentation/widgets/check_in_note_sheet.dart';
import 'package:msu_wellbeing/features/checkin/presentation/widgets/mood_face.dart';
import 'package:msu_wellbeing/features/checkin/presentation/widgets/mood_style.dart';
import 'package:msu_wellbeing/features/learn/presentation/controllers/learn_controllers.dart';
import 'package:msu_wellbeing/l10n/l10n.dart';

/// One-tap mood check-in card that rests on the Beranda landscape.
/// Tapping a colored mood orb saves right away; a note is optional and
/// added from a small sheet.
class HeroCheckIn extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<HeroCheckIn> createState() => _HeroCheckInState();
}

class _HeroCheckInState extends ConsumerState<HeroCheckIn> {
  bool _editing = false;
  int? _saving;

  Future<void> _save(int mood, {String? note}) async {
    final haptics = ref.read(hapticsControllerProvider);
    if (haptics) unawaited(HapticFeedback.selectionClick());
    setState(() => _saving = mood);
    final failure = await ref
        .read(checkInControllerProvider.notifier)
        .save(mood: mood, note: note);
    if (!mounted) return;
    if (failure == null && haptics) {
      // A soft "landed" tap as the flowers bloom.
      unawaited(HapticFeedback.mediumImpact());
    }
    setState(() {
      _saving = null;
      if (failure == null) _editing = false;
    });
    if (failure != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.describeError(failure))),
      );
    }
  }

  Future<void> _editNote(CheckIn today) async {
    final note = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (context) => CheckInNoteSheet(initial: today.note ?? ''),
    );
    if (note != null) await _save(today.mood, note: note);
  }

  @override
  Widget build(BuildContext context) {
    final week = ref.watch(checkInControllerProvider);
    final today = week.value?.today;
    // While the week loads the faces show but wait, so the card (and the
    // landscape above it) keeps its size.
    final loading = week.isLoading && !week.hasValue;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : AppDurations.medium;
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.lg + AppSpacing.xs),
      child: AnimatedSize(
        duration: duration,
        curve: AppDurations.curve,
        alignment: Alignment.topCenter,
        child: AnimatedSwitcher(
          duration: duration,
          child: today != null && !_editing && !loading
              ? _SavedState(
                  key: const ValueKey('saved'),
                  today: today,
                  onChange: () => setState(() => _editing = true),
                  onNote: () => _editNote(today),
                )
              : _Faces(
                  key: const ValueKey('faces'),
                  selected: today?.mood,
                  saving: _saving,
                  // Saving replaces the whole day, so keep today's note
                  // when only the mood changes.
                  onTap: loading
                      ? null
                      : (mood) => _save(mood, note: today?.note),
                ),
        ),
      ),
    );
  }
}

class _Faces extends StatelessWidget {
  const new({
    required this.selected,
    required this.saving,
    required this.onTap,
    super.key,
  });

  final int? selected;
  final int? saving;

  /// Null while today's check-in is still loading.
  final ValueChanged<int>? onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final gradients = context.gradients;
    final onTap = this.onTap;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final tint = theme.brightness == Brightness.dark ? 0.24 : 0.16;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.checkinTitle, style: theme.textTheme.titleMedium),
        const SizedBox(height: AppSpacing.lg),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (
              var mood = CheckInRules.minMood;
              mood <= CheckInRules.maxMood;
              mood++
            )
              Builder(
                builder: (context) {
                  final color = gradients.mood(mood);
                  final active = mood == selected || mood == saving;
                  return Semantics(
                    button: true,
                    selected: mood == selected,
                    label: moodLabel(l10n, mood),
                    excludeSemantics: true,
                    child: Tooltip(
                      message: moodLabel(l10n, mood),
                      child: InkResponse(
                        onTap: saving == null && onTap != null
                            ? () => onTap(mood)
                            : null,
                        radius: AppSizes.minTapTarget / 2 + AppSpacing.xs,
                        child: AnimatedScale(
                          // A gentle "pop" on the tapped orb.
                          scale: mood == saving && !reduceMotion ? 1.14 : 1,
                          duration: AppDurations.medium,
                          curve: Curves.easeOutBack,
                          child: AnimatedContainer(
                            duration: AppDurations.medium,
                            curve: AppDurations.curve,
                            padding: const EdgeInsets.all(AppSpacing.sm),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: active
                                  ? color
                                  : color.withValues(alpha: tint),
                            ),
                            child: mood == saving
                                ? SizedBox.square(
                                    dimension: AppSizes.moodFace,
                                    child: Padding(
                                      padding: const EdgeInsets.all(
                                        AppSpacing.sm,
                                      ),
                                      child: CircularProgressIndicator(
                                        strokeWidth: AppSizes.borderStrong,
                                        color: gradients.onBrand,
                                      ),
                                    ),
                                  )
                                : MoodFace(
                                    mood: mood,
                                    color: active ? gradients.onBrand : color,
                                  ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        Text(
          saving == null ? l10n.checkinTapHint : l10n.checkinSaving,
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }
}

class _SavedState extends StatelessWidget {
  const new({
    required this.today,
    required this.onChange,
    required this.onNote,
    super.key,
  });

  final CheckIn today;
  final VoidCallback onChange;
  final VoidCallback onNote;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final gradients = context.gradients;
    final color = gradients.mood(today.mood);
    final buttonStyle = TextButton.styleFrom(
      foregroundColor: scheme.onPrimaryContainer,
      backgroundColor: scheme.primaryContainer,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      minimumSize: const Size(0, AppSizes.avatar),
      tapTargetSize: MaterialTapTargetSize.padded,
      textStyle: theme.textTheme.labelMedium,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(AppSpacing.sm),
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              child: MoodFace(mood: today.mood, color: gradients.onBrand),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.homeTodayMood(moodLabel(l10n, today.mood)),
                    style: theme.textTheme.titleMedium,
                  ),
                  Text(l10n.checkinThanks, style: theme.textTheme.bodySmall),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            TextButton.icon(
              style: buttonStyle,
              onPressed: onChange,
              icon: const Icon(Icons.refresh, size: AppSizes.iconSm),
              label: Text(l10n.checkinEdit),
            ),
            TextButton.icon(
              style: buttonStyle,
              onPressed: onNote,
              icon: const Icon(Icons.edit_note, size: AppSizes.iconSm),
              label: Text(
                today.note == null ? l10n.checkinAddNote : l10n.checkinEditNote,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
