import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:msu_wellbeing/core/theme/app_colors.dart';
import 'package:msu_wellbeing/core/theme/app_spacing.dart';
import 'package:msu_wellbeing/features/learn/domain/entities/learn_ref.dart';
import 'package:msu_wellbeing/features/learn/presentation/controllers/learn_controllers.dart';
import 'package:msu_wellbeing/features/learn/presentation/widgets/session_done_view.dart';
import 'package:msu_wellbeing/l10n/l10n.dart';

/// Grounding 5-4-3-2-1: five things to see, four to touch, three to hear,
/// two to smell, one to taste. The user taps once for each thing they
/// notice; nothing is typed or stored. No timer, no score.
class GroundingScreen extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<GroundingScreen> createState() => _GroundingScreenState();
}

class _GroundingScreenState extends ConsumerState<GroundingScreen> {
  int _step = 0;
  int _found = 0;
  bool _done = false;

  int get _total => _Sense.values[_step].count;

  void _haptic({bool strong = false}) {
    if (!ref.read(hapticsControllerProvider)) return;
    unawaited(
      strong ? HapticFeedback.mediumImpact() : HapticFeedback.selectionClick(),
    );
  }

  void _tap() {
    if (_found >= _total) return;
    _haptic(strong: _found + 1 == _total);
    setState(() => _found++);
    if (_found == _total) _next();
  }

  void _next() {
    if (_step == _Sense.values.length - 1) {
      setState(() => _done = true);
      unawaited(
        ref
            .read(gardenControllerProvider.notifier)
            .recordSession(LearnKind.grounding),
      );
      return;
    }
    setState(() {
      _step++;
      _found = 0;
    });
  }

  void _again() => setState(() {
    _step = 0;
    _found = 0;
    _done = false;
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.exerciseGroundingTitle)),
      body: SafeArea(
        top: false,
        child: _done
            ? SessionDoneView(
                title: l10n.groundingDone,
                repeatLabel: l10n.groundingAgain,
                onRepeat: _again,
              )
            : _stepView(context),
      ),
    );
  }

  Widget _stepView(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final sense = _Sense.values[_step];
    final color = sense.color(context);
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : AppDurations.long;

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screen,
        AppSpacing.sm,
        AppSpacing.screen,
        AppSpacing.xxl,
      ),
      children: [
        Text(l10n.groundingIntro, style: theme.textTheme.bodyMedium),
        const SizedBox(height: AppSpacing.lg),
        _StepBar(step: _step, color: color),
        const SizedBox(height: AppSpacing.xl),
        AnimatedSwitcher(
          duration: duration,
          switchInCurve: AppDurations.curve,
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween(
                begin: const Offset(0.08, 0),
                end: Offset.zero,
              ).animate(animation),
              child: child,
            ),
          ),
          child: Column(
            key: ValueKey(_step),
            children: [
              Text(
                l10n.groundingStep(_step + 1),
                style: theme.textTheme.labelMedium?.copyWith(
                  color: context.ink(color),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Semantics(
                header: true,
                child: Text(
                  sense.title(l10n),
                  style: theme.textTheme.headlineSmall,
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                sense.hint(l10n),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xxl),
        Center(
          child: _TapOrb(
            icon: sense.icon,
            color: color,
            remaining: _total - _found,
            label: l10n.groundingTap,
            onTap: _tap,
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        _Dots(total: _total, found: _found, color: color),
        const SizedBox(height: AppSpacing.sm),
        Text(
          l10n.groundingProgress(_found, _total),
          style: theme.textTheme.bodySmall,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: AppSpacing.lg),
        Center(
          child: TextButton(onPressed: _next, child: Text(l10n.groundingSkip)),
        ),
      ],
    );
  }
}

enum _Sense {
  see(5, Icons.visibility_outlined),
  touch(4, Icons.back_hand_outlined),
  hear(3, Icons.hearing_outlined),
  smell(2, Icons.local_florist_outlined),
  taste(1, Icons.emoji_food_beverage_outlined);

  new(this.count, this.icon);

  final int count;
  final IconData icon;

  String title(AppLocalizations l10n) => switch (this) {
    see => l10n.groundingSee,
    touch => l10n.groundingTouch,
    hear => l10n.groundingHear,
    smell => l10n.groundingSmell,
    taste => l10n.groundingTaste,
  };

  String hint(AppLocalizations l10n) => switch (this) {
    see => l10n.groundingSeeHint,
    touch => l10n.groundingTouchHint,
    hear => l10n.groundingHearHint,
    smell => l10n.groundingSmellHint,
    taste => l10n.groundingTasteHint,
  };

  /// One calm color per sense (white icons stay readable on each).
  Color color(BuildContext context) {
    final gradients = context.gradients;
    return switch (this) {
      see => gradients.slate,
      touch => gradients.brand.colors.first,
      hear => gradients.ai.colors.first,
      smell => gradients.accent,
      taste => gradients.honey,
    };
  }
}

/// Five segments; the current one stretches.
class _StepBar extends StatelessWidget {
  const new({required this.step, required this.color});

  final int step;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final track = Theme.of(context).colorScheme.primaryContainer;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : AppDurations.medium;
    return ExcludeSemantics(
      child: Row(
        children: [
          for (var i = 0; i < _Sense.values.length; i++) ...[
            Expanded(
              flex: i == step ? 3 : 1,
              child: AnimatedContainer(
                duration: duration,
                curve: AppDurations.curve,
                height: AppSizes.pageDot,
                decoration: BoxDecoration(
                  color: i <= step ? color : track,
                  borderRadius: BorderRadius.circular(AppRadius.chip),
                ),
              ),
            ),
            if (i < _Sense.values.length - 1)
              const SizedBox(width: AppSpacing.xs),
          ],
        ],
      ),
    );
  }
}

/// Big round button with the sense icon and how many are left; it gives a
/// small press and a ripple ring on every tap.
class _TapOrb extends StatefulWidget {
  const new({
    required this.icon,
    required this.color,
    required this.remaining,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final int remaining;
  final String label;
  final VoidCallback onTap;

  @override
  State<_TapOrb> createState() => _TapOrbState();
}

class _TapOrbState extends State<_TapOrb> with SingleTickerProviderStateMixin {
  late final AnimationController _ring = AnimationController(
    vsync: this,
    duration: AppDurations.long * 2,
    value: 1,
  );
  bool _pressed = false;

  @override
  void dispose() {
    _ring.dispose();
    super.dispose();
  }

  void _handleTap() {
    if (!MediaQuery.disableAnimationsOf(context)) _ring.forward(from: 0);
    widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final white = context.gradients.onBrand;
    const size = AppSizes.breathingMin * 1.5;
    return Semantics(
      button: true,
      label: '${widget.label}. ${widget.remaining}',
      excludeSemantics: true,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapCancel: () => setState(() => _pressed = false),
        onTapUp: (_) => setState(() => _pressed = false),
        onTap: _handleTap,
        child: SizedBox.square(
          dimension: size * 1.4,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Expanding ring on each tap.
              AnimatedBuilder(
                animation: _ring,
                builder: (context, _) => Opacity(
                  opacity: (1 - _ring.value) * 0.5,
                  child: Container(
                    width: size * (1 + 0.4 * _ring.value),
                    height: size * (1 + 0.4 * _ring.value),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: widget.color,
                        width: AppSizes.borderStrong * 2,
                      ),
                    ),
                  ),
                ),
              ),
              Container(
                width: size * 1.18,
                height: size * 1.18,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: widget.color.withValues(alpha: 0.12),
                ),
              ),
              AnimatedScale(
                scale: _pressed ? 0.92 : 1,
                duration: AppDurations.short,
                curve: AppDurations.curve,
                child: Container(
                  width: size,
                  height: size,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        widget.color,
                        Color.lerp(widget.color, const Color(0xFF000000), 0.2)!,
                      ],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: widget.color.withValues(alpha: 0.35),
                        blurRadius: 24,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(widget.icon, color: white, size: AppSizes.iconLg),
                      const SizedBox(height: AppSpacing.xs),
                      AnimatedSwitcher(
                        duration: AppDurations.short,
                        transitionBuilder: (child, animation) =>
                            ScaleTransition(scale: animation, child: child),
                        child: Text(
                          '${widget.remaining}',
                          key: ValueKey(widget.remaining),
                          style: theme.textTheme.displaySmall?.copyWith(
                            color: white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One dot per thing to find; found dots fill with a small pop.
class _Dots extends StatelessWidget {
  const new({required this.total, required this.found, required this.color});

  final int total;
  final int found;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final track = Theme.of(context).colorScheme.primaryContainer;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return ExcludeSemantics(
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < total; i++)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
              child: AnimatedScale(
                scale: i < found && !reduceMotion ? 1.15 : 1,
                duration: AppDurations.medium,
                curve: Curves.easeOutBack,
                child: AnimatedContainer(
                  duration: AppDurations.medium,
                  width: AppSpacing.lg,
                  height: AppSpacing.lg,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: i < found ? color : track,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
