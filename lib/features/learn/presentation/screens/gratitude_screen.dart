import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:msu_wellbeing/core/security/secure_screen.dart';
import 'package:msu_wellbeing/core/theme/app_colors.dart';
import 'package:msu_wellbeing/core/theme/app_spacing.dart';
import 'package:msu_wellbeing/core/utils/date_formatter.dart';
import 'package:msu_wellbeing/core/widgets/app_card.dart';
import 'package:msu_wellbeing/core/widgets/illustrations/sketch.dart';
import 'package:msu_wellbeing/core/widgets/primary_button.dart';
import 'package:msu_wellbeing/features/learn/domain/entities/learn_ref.dart';
import 'package:msu_wellbeing/features/learn/presentation/controllers/gratitude_controller.dart';
import 'package:msu_wellbeing/features/learn/presentation/controllers/learn_controllers.dart';
import 'package:msu_wellbeing/l10n/l10n.dart';

/// "Toples syukur": write one small thing you are grateful for and drop it
/// into a jar as a glowing pebble. Tap a pebble to read it again. Entries
/// stay on this device only (see [GratitudeJar]); screenshots are blocked
/// like every screen with the user's own writing.
class GratitudeScreen extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<GratitudeScreen> createState() => _GratitudeScreenState();
}

class _GratitudeScreenState extends ConsumerState<GratitudeScreen>
    with SingleTickerProviderStateMixin {
  final _text = TextEditingController();
  late final AnimationController _drop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
    value: 1,
  );
  bool _saving = false;
  bool _recorded = false;

  @override
  void dispose() {
    _text.dispose();
    _drop.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    if (_text.text.trim().isEmpty || _saving) return;
    setState(() => _saving = true);
    final ok = await ref.read(gratitudeJarProvider.notifier).add(_text.text);
    if (!mounted) return;
    setState(() => _saving = false);
    if (!ok) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(context.l10n.gratitudeFailed)));
      return;
    }
    _text.clear();
    FocusScope.of(context).unfocus();
    if (ref.read(hapticsControllerProvider)) {
      unawaited(HapticFeedback.lightImpact());
    }
    if (MediaQuery.disableAnimationsOf(context)) {
      _drop.value = 1;
    } else {
      _drop.forward(from: 0);
    }
    // One visit grows the garden once, however many pebbles go in.
    if (!_recorded) {
      _recorded = true;
      unawaited(
        ref
            .read(gardenControllerProvider.notifier)
            .recordSession(LearnKind.gratitude),
      );
    }
  }

  Future<void> _open(GratitudeEntry entry) async {
    final l10n = context.l10n;
    await showModalBottomSheet<void>(
      context: context,
      builder: (context) {
        final theme = Theme.of(context);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.screen,
              0,
              AppSpacing.screen,
              AppSpacing.lg,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.auto_awesome,
                  color: context.gradients.honey,
                  size: AppSizes.iconLg,
                ),
                const SizedBox(height: AppSpacing.md),
                Text(entry.text, style: theme.textTheme.titleMedium),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  DateFormatter.fullDate(entry.at),
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: AppSpacing.lg),
                TextButton.icon(
                  onPressed: () async {
                    Navigator.of(context).pop();
                    await ref.read(gratitudeJarProvider.notifier).remove(entry);
                  },
                  icon: const Icon(Icons.remove_circle_outline),
                  label: Text(l10n.gratitudeRemove),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final entries = ref.watch(gratitudeJarProvider).value ?? const [];

    return SecureScreen(
      child: Scaffold(
        appBar: AppBar(title: Text(l10n.exerciseGratitudeTitle)),
        body: SafeArea(
          top: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.screen,
              AppSpacing.sm,
              AppSpacing.screen,
              AppSpacing.xxl,
            ),
            children: [
              Center(
                child: _Jar(
                  entries: entries,
                  drop: _drop,
                  onOpen: _open,
                  label: l10n.gratitudeJarLabel(entries.length),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                l10n.gratitudeCount(entries.length),
                style: theme.textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.xl),
              AppCard(
                padding: const EdgeInsets.all(AppSpacing.lg + AppSpacing.xs),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      l10n.gratitudePrompt,
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TextField(
                      controller: _text,
                      minLines: 2,
                      maxLines: 4,
                      maxLength: 140,
                      enableIMEPersonalizedLearning: false,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(hintText: l10n.gratitudeHint),
                      onChanged: (_) => setState(() {}),
                    ),
                    Text(
                      l10n.gratitudePrivacy,
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    PrimaryButton(
                      label: l10n.gratitudeAdd,
                      icon: Icons.auto_awesome_outlined,
                      busy: _saving,
                      onPressed: _text.text.trim().isEmpty ? null : _add,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The glass jar with one pebble per entry; the newest one drops in.
class _Jar extends StatelessWidget {
  const new({
    required this.entries,
    required this.drop,
    required this.onOpen,
    required this.label,
  });

  final List<GratitudeEntry> entries;
  final Animation<double> drop;
  final ValueChanged<GratitudeEntry> onOpen;
  final String label;

  static const _width = 240.0;
  static const _size = Size(_width, _width * 1.15);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final gradients = context.gradients;
    final colors = _JarColors(
      glass: theme.colorScheme.primaryContainer.withValues(alpha: 0.45),
      edge: theme.colorScheme.primary.withValues(alpha: 0.35),
      lid: gradients.honey,
      shine: gradients.onBrand,
      pebbles: [
        gradients.sun,
        const Color(0xFFF6C1CC),
        const Color(0xFFBFE8D0),
        const Color(0xFFCFE0F5),
        const Color(0xFFE6D6F2),
        const Color(0xFFF8D9A0),
      ],
    );
    final layout = _JarLayout.of(_size, entries.length);
    return Semantics(
      label: label,
      child: GestureDetector(
        onTapUp: (details) {
          final index = layout.hit(details.localPosition);
          if (index != null) onOpen(entries[index]);
        },
        child: RepaintBoundary(
          child: AnimatedBuilder(
            animation: drop,
            builder: (context, _) => CustomPaint(
              size: _size,
              painter: _JarPainter(
                layout: layout,
                colors: colors,
                drop: Curves.bounceOut.transform(drop.value),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

@immutable
class _JarColors {
  const new({
    required this.glass,
    required this.edge,
    required this.lid,
    required this.shine,
    required this.pebbles,
  });

  final Color glass;
  final Color edge;
  final Color lid;
  final Color shine;
  final List<Color> pebbles;
}

/// Where the jar and its pebbles sit. Pebbles stack from the bottom in
/// offset rows; when the jar is full only the newest ones show.
class _JarLayout {
  new _(this.size, this.body, this.radius, this.centers, this.first);

  factory of(Size size, int count) {
    final w = size.width;
    final h = size.height;
    final body = RRect.fromRectAndRadius(
      Rect.fromLTRB(w * 0.1, h * 0.2, w * 0.9, h * 0.98),
      Radius.circular(w * 0.16),
    );
    final inner = body.outerRect.deflate(w * 0.05);
    final r = inner.width / 10.5;
    final perRow = (inner.width / (r * 2)).floor();
    final rows = ((inner.height - r) / (r * 1.7)).floor();
    final fits = perRow * rows;
    final shown = math.min(count, fits);
    final centers = <Offset>[];
    for (var i = 0; i < shown; i++) {
      final row = i ~/ perRow;
      final col = i % perRow;
      final shift = row.isOdd ? r * 0.5 : 0.0;
      // Small fixed wobble so the pile looks natural.
      final jx = math.sin(i * 12.9898) * r * 0.18;
      final jy = math.cos(i * 78.233) * r * 0.12;
      centers.add(
        Offset(
          inner.left + r + shift + col * r * 2 * 0.97 + jx,
          inner.bottom - r - row * r * 1.7 + jy,
        ),
      );
    }
    return _JarLayout._(size, body, r, centers, count - shown);
  }

  final Size size;
  final RRect body;
  final double radius;

  /// Centres of the visible pebbles, oldest visible first.
  final List<Offset> centers;

  /// Index of the entry drawn as the first visible pebble.
  final int first;

  /// Entry index under [point], if any.
  int? hit(Offset point) {
    for (var i = centers.length - 1; i >= 0; i--) {
      if ((centers[i] - point).distance <= radius * 1.1) return first + i;
    }
    return null;
  }
}

class _JarPainter extends CustomPainter {
  const new({required this.layout, required this.colors, required this.drop});

  final _JarLayout layout;
  final _JarColors colors;

  /// Fall of the newest pebble, 0 (above the jar) → 1 (resting).
  final double drop;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final body = layout.body;

    // Glass.
    canvas
      ..drawRRect(body, Paint()..color = colors.glass)
      ..save()
      ..clipRRect(body);

    // Pebbles; the newest falls in from the top.
    final r = layout.radius;
    for (var i = 0; i < layout.centers.length; i++) {
      final index = layout.first + i;
      var c = layout.centers[i];
      final newest = i == layout.centers.length - 1;
      if (newest && drop < 1) {
        c = Offset(c.dx, -r + (c.dy + r) * drop);
      }
      final color = colors.pebbles[index % colors.pebbles.length];
      canvas
        ..blob(c, r, color, wobble: 0.06, phase: index.toDouble())
        ..drawCircle(
          c + Offset(-r * 0.35, -r * 0.35),
          r * 0.22,
          Paint()..color = colors.shine.withValues(alpha: 0.6),
        );
    }
    // Glass edge and a soft highlight stripe.
    canvas
      ..restore()
      ..drawRRect(
        body,
        Paint()
          ..color = colors.edge
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * 0.018,
      )
      ..drawLine(
        Offset(body.left + w * 0.08, body.top + h * 0.1),
        Offset(body.left + w * 0.08, body.top + h * 0.38),
        Paint()
          ..color = colors.shine.withValues(alpha: 0.55)
          ..strokeWidth = w * 0.03
          ..strokeCap = StrokeCap.round,
      )
      // Neck and wooden lid.
      ..soft(
        Rect.fromLTRB(w * 0.22, h * 0.12, w * 0.78, h * 0.22),
        w * 0.04,
        colors.edge.withValues(alpha: 0.5),
      )
      ..soft(
        Rect.fromLTRB(w * 0.18, h * 0.02, w * 0.82, h * 0.13),
        w * 0.05,
        colors.lid,
      )
      ..soft(
        Rect.fromLTRB(w * 0.24, h * 0.045, w * 0.76, h * 0.065),
        w * 0.02,
        colors.shine.withValues(alpha: 0.25),
      );
  }

  @override
  bool shouldRepaint(_JarPainter oldDelegate) =>
      oldDelegate.drop != drop ||
      oldDelegate.layout.centers.length != layout.centers.length ||
      oldDelegate.layout.first != layout.first ||
      oldDelegate.colors.glass != colors.glass;
}
