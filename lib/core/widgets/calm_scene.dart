import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:msu_wellbeing/core/theme/app_colors.dart';
import 'package:msu_wellbeing/core/widgets/illustrations/sketch.dart';

/// Time of day for the [CalmScene] sky.
enum SceneTime {
  /// 04:00–10:59: warm dawn glow on the horizon.
  morning,

  /// 11:00–14:59: high sun, fresh mint horizon.
  day,

  /// 15:00–17:59: low amber sun.
  evening,

  /// 18:00–03:59: deep green night with a moon and stars.
  night;

  /// Scene for the local [time].
  static SceneTime of(DateTime time) => switch (time.hour) {
    >= 4 && < 11 => morning,
    >= 11 && < 15 => day,
    >= 15 && < 18 => evening,
    _ => night,
  };
}

/// Illustrated landscape in MSU greens: a sky that follows the time of
/// day, a sun or moon, soft clouds, and three layers of rolling hills with
/// a few trees. On open the hills rise and the sun climbs once, then the
/// scene rests (no endless loop); still under reduce motion.
///
/// With a [mood] (1–5) the hills carry flowers: more of them on lighter
/// days, a few quiet ones on heavy days. When the mood changes while the
/// scene is shown, the flowers bloom one by one and a few leaves drift up,
/// so a check-in visibly lands.
///
/// The [child] sits on the sky, so keep text in the top part. The hills
/// fill the bottom [groundHeight] logical pixels, or the bottom 45 % when
/// it is null.
class CalmScene extends StatefulWidget {
  const new({
    required this.child,
    this.time,
    this.borderRadius = BorderRadius.zero,
    this.groundHeight,
    this.mood,
    super.key,
  });

  final Widget child;

  /// Defaults to the current local time.
  final SceneTime? time;
  final BorderRadius borderRadius;

  /// Height of the hills band, measured from the bottom edge.
  final double? groundHeight;

  /// Today's mood from 1 to 5, or null before the check-in.
  final int? mood;

  @override
  State<CalmScene> createState() => _CalmSceneState();
}

class _CalmSceneState extends State<CalmScene> with TickerProviderStateMixin {
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  /// Flowers bloom and leaves drift; rests at 1 (bloomed, no leaves).
  late final AnimationController _bloom = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
    value: 1,
  );

  @override
  void didUpdateWidget(CalmScene oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.mood != null && widget.mood != oldWidget.mood) {
      if (MediaQuery.disableAnimationsOf(context)) {
        _bloom.value = 1;
      } else {
        _bloom.forward(from: 0);
      }
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _intro.value = 1;
    } else if (_intro.isDismissed) {
      _intro.forward();
    }
  }

  @override
  void dispose() {
    _intro.dispose();
    _bloom.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final gradients = context.gradients;
    final colors = _SceneColors.of(
      widget.time ?? SceneTime.of(DateTime.now()),
      base: gradients.brand.colors.first,
      deep: gradients.brand.colors.last,
      sun: gradients.sun,
      dark: Theme.of(context).brightness == Brightness.dark,
    );
    return ClipRRect(
      borderRadius: widget.borderRadius,
      child: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: RepaintBoundary(
                  child: AnimatedBuilder(
                    animation: Listenable.merge([_intro, _bloom]),
                    builder: (context, _) => CustomPaint(
                      painter: _ScenePainter(
                        colors: colors,
                        t: Curves.easeOutCubic.transform(_intro.value),
                        groundHeight: widget.groundHeight,
                        mood: widget.mood,
                        bloom: _bloom.value,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          widget.child,
        ],
      ),
    );
  }
}

/// Top color of the scene's sky, for a matching status-bar strip.
Color calmSceneTop(BuildContext context) =>
    _SceneColors.skyTopFor(context.gradients.brand.colors.last);

@immutable
class _SceneColors {
  const new({
    required this.time,
    required this.skyTop,
    required this.skyMid,
    required this.horizon,
    required this.hillBack,
    required this.hillMid,
    required this.hillFront,
    required this.tree,
    required this.sun,
  });

  factory of(
    SceneTime time, {
    required Color base,
    required Color deep,
    required Color sun,
    required bool dark,
  }) {
    // Horizon glow and how far it reaches into the sky; the green stays
    // dominant, only the light changes through the day.
    final (glow, reach, sky) = switch (time) {
      SceneTime.morning => (const Color(0xFFF8D9A0), 0.78, 0.10),
      SceneTime.day => (const Color(0xFFB8EBCF), 0.72, 0.18),
      SceneTime.evening => (const Color(0xFFF2A66E), 0.8, 0.12),
      SceneTime.night => (const Color(0xFF3F9A6E), 0.35, 0.0),
    };
    final night = time == SceneTime.night;
    final shade = dark || night ? 0.25 : 0.0;
    Color dim(Color c) => Color.lerp(c, const Color(0xFF000000), shade)!;
    return _SceneColors(
      time: time,
      skyTop: skyTopFor(deep),
      skyMid: dim(Color.lerp(base, glow, sky)!),
      horizon: dim(Color.lerp(base, glow, reach)!),
      hillBack: dim(Color.lerp(base, glow, reach * 0.42)!),
      hillMid: dim(Color.lerp(base, deep, 0.45)!),
      hillFront: dim(Color.lerp(base, deep, 0.85)!),
      tree: dim(Color.lerp(deep, const Color(0xFF000000), 0.3)!),
      sun: sun,
    );
  }

  static Color skyTopFor(Color deep) =>
      Color.lerp(deep, const Color(0xFF000000), 0.18)!;

  final SceneTime time;
  final Color skyTop;
  final Color skyMid;
  final Color horizon;
  final Color hillBack;
  final Color hillMid;
  final Color hillFront;
  final Color tree;
  final Color sun;

  @override
  bool operator ==(Object other) =>
      other is _SceneColors &&
      other.time == time &&
      other.skyTop == skyTop &&
      other.skyMid == skyMid &&
      other.hillFront == hillFront;

  @override
  int get hashCode => Object.hash(time, skyTop, skyMid, hillFront);
}

class _ScenePainter extends CustomPainter {
  const new({
    required this.colors,
    required this.t,
    this.groundHeight,
    this.mood,
    this.bloom = 1,
  });

  final _SceneColors colors;
  final double? groundHeight;
  final int? mood;

  /// Bloom progress, 0 → 1; leaves drift while it is below 1.
  final double bloom;

  static const _midHill = [(0.0, 0.74), (0.4, 0.70), (0.72, 0.62), (1.0, 0.70)];

  /// Flower spots on the middle hill: x, depth below the crest, size.
  static const _flowers = [
    (0.47, 0.035, 1.0),
    (0.58, 0.05, 0.85),
    (0.9, 0.03, 0.95),
    (0.33, 0.045, 0.8),
    (0.64, 0.025, 1.1),
    (0.97, 0.05, 0.75),
    (0.22, 0.04, 0.9),
    (0.52, 0.06, 0.7),
    (0.84, 0.055, 0.8),
  ];

  /// Intro progress, 0 → 1.
  final double t;

  static const _white = Color(0xFFFFFFFF);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final rect = Offset.zero & size;
    final rise = 1 - t;

    // Top of the hills band. Shapes below are designed on a scene whose
    // band spans 0.55–1.0 of the height; [gy] and [sy] map them onto the
    // real band and sky.
    final ground = groundHeight == null
        ? h * 0.55
        : (h - groundHeight!).clamp(h * 0.3, h * 0.8);
    final band = h - ground;
    double gy(double f) => ground + (f - 0.55) / 0.45 * band;
    double sy(double f) => f / 0.55 * ground;

    // Sky.
    final g = ground / h;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [colors.skyTop, colors.skyMid, colors.horizon],
          stops: [0, g * 0.6, math.min(1, g + 0.12)],
        ).createShader(rect),
    );

    final night = colors.time == SceneTime.night;
    if (night) _stars(canvas, Size(w, ground));

    // Sun or moon with a soft halo, right of the text and below the top
    // bar's buttons.
    final r = math.min(w * 0.075, ground * 0.11);
    final sunY = switch (colors.time) {
      SceneTime.morning => sy(0.42),
      SceneTime.day => sy(0.3),
      SceneTime.evening => sy(0.44),
      SceneTime.night => sy(0.32),
    };
    final c = Offset(w * 0.82, sunY + rise * ground * 0.15);
    canvas.drawCircle(
      c,
      r * 4.2,
      Paint()
        ..shader = RadialGradient(
          colors: [
            colors.sun.withValues(alpha: night ? 0.22 : 0.42),
            colors.sun.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: c, radius: r * 4.2)),
    );
    if (night) {
      final moon = Path.combine(
        PathOperation.difference,
        Path()..addOval(Rect.fromCircle(center: c, radius: r)),
        Path()..addOval(
          Rect.fromCircle(center: c + Offset(r * 0.55, -r * 0.4), radius: r),
        ),
      );
      canvas.drawPath(moon, Paint()..color = colors.sun);
    } else {
      canvas.drawCircle(c, r, Paint()..color = colors.sun);
    }

    // Clouds drift in at the edges, clear of the text.
    final cloud = _white.withValues(alpha: night ? 0.07 : 0.2);
    _cloud(canvas, Offset(w * (0.96 + rise * 0.06), sy(0.5)), w * 0.2, cloud);
    _cloud(canvas, Offset(w * (0.5 - rise * 0.06), gy(0.58)), w * 0.13, cloud);

    // Hills, back to front, each rising a little more (parallax).
    _hill(
      canvas,
      size,
      gy,
      colors.hillBack,
      lift: rise * band * 0.11,
      points: const [(0, 0.66), (0.28, 0.56), (0.62, 0.64), (1, 0.55)],
    );
    _hill(
      canvas,
      size,
      gy,
      colors.hillMid,
      lift: rise * band * 0.18,
      points: _midHill,
    );
    // Trees on the middle hill.
    final treeLift = rise * band * 0.18;
    final tree = band * 0.19;
    _tree(canvas, Offset(w * 0.72, gy(0.635) + treeLift), tree);
    _tree(canvas, Offset(w * 0.79, gy(0.645) + treeLift), tree * 0.7);
    _tree(canvas, Offset(w * 0.12, gy(0.73) + treeLift), tree * 0.6);
    final mood = this.mood;
    if (mood != null) _bloomFlowers(canvas, w, gy, band, treeLift, mood);
    _hill(
      canvas,
      size,
      gy,
      colors.hillFront,
      lift: rise * band * 0.26,
      points: const [(0, 0.80), (0.3, 0.76), (0.66, 0.84), (1, 0.79)],
    );
    if (mood != null && bloom < 1) _leaves(canvas, size, band);
  }

  /// Height (as a scene fraction) of the hill through [points] at [x].
  static double _hillAt(List<(double, double)> points, double x) {
    for (var i = 1; i < points.length; i++) {
      final (ax, ay) = points[i - 1];
      final (bx, by) = points[i];
      if (x > bx) continue;
      // Same smooth step the hill path uses between two points.
      final u = ((x - ax) / (bx - ax)).clamp(0.0, 1.0);
      final eased = u * u * (3 - 2 * u);
      return ay + (by - ay) * eased;
    }
    return points.last.$2;
  }

  void _bloomFlowers(
    Canvas canvas,
    double w,
    double Function(double) gy,
    double band,
    double lift,
    int mood,
  ) {
    // Lighter days, more flowers; heavy days keep a few gentle ones.
    final count = switch (mood) {
      1 || 2 => 3,
      3 => 5,
      4 => 7,
      _ => _flowers.length,
    };
    final petals = mood <= 2
        ? const [_white]
        : [
            _white,
            colors.sun,
            const Color(0xFFF6C1CC),
            const Color(0xFFD8F1E2),
          ];
    for (var i = 0; i < count; i++) {
      final (x, depth, size) = _flowers[i];
      // Each flower opens a little after the previous one.
      final p = ((bloom - i * 0.06) / 0.5).clamp(0.0, 1.0);
      if (p == 0) continue;
      final grow = Curves.easeOutBack.transform(p);
      final base = Offset(w * x, gy(_hillAt(_midHill, x) + depth) + lift);
      _flower(
        canvas,
        base,
        band * 0.05 * size * grow,
        petals[i % petals.length],
      );
    }
  }

  void _flower(Canvas canvas, Offset base, double r, Color petal) {
    if (r <= 0) return;
    final head = base - Offset(0, r * 1.8);
    canvas.drawLine(
      base,
      head,
      Paint()
        ..color = colors.tree
        ..strokeWidth = math.max(1, r * 0.25)
        ..strokeCap = StrokeCap.round,
    );
    final paint = Paint()..color = petal;
    for (var k = 0; k < 5; k++) {
      final a = k * 2 * math.pi / 5 - math.pi / 2;
      canvas.drawCircle(
        head + Offset(math.cos(a), math.sin(a)) * r * 0.62,
        r * 0.5,
        paint,
      );
    }
    canvas.drawCircle(head, r * 0.42, Paint()..color = colors.sun);
  }

  /// A few leaves rise from the bottom centre and fade out.
  void _leaves(Canvas canvas, Size size, double band) {
    final p = Curves.easeOutCubic.transform(bloom);
    final fade = (1 - bloom).clamp(0.0, 1.0);
    final origin = Offset(size.width * 0.5, size.height - band * 0.2);
    const angles = [-160, -140, -118, -100, -80, -62, -40, -20];
    for (final (i, deg) in angles.indexed) {
      final a = deg * math.pi / 180;
      final reach = band * (0.9 + 0.25 * (i % 3));
      final pos =
          origin +
          Offset(math.cos(a), math.sin(a)) * reach * p +
          Offset(0, band * 0.3 * p * p);
      canvas.leaf(
        pos,
        band * 0.09,
        a + p * math.pi * (i.isEven ? 1 : -1),
        (i.isEven ? _white : colors.sun).withValues(alpha: 0.9 * fade),
      );
    }
  }

  void _hill(
    Canvas canvas,
    Size size,
    double Function(double) gy,
    Color color, {
    required double lift,
    required List<(double, double)> points,
  }) {
    final w = size.width;
    final h = size.height;
    Offset at((double, double) p) => Offset(p.$1 * w, gy(p.$2) + lift);
    final path = Path()..moveTo(0, h);
    final first = at(points.first);
    path.lineTo(first.dx, first.dy);
    for (var i = 1; i < points.length; i++) {
      final a = at(points[i - 1]);
      final b = at(points[i]);
      final mid = (b.dx - a.dx) / 2;
      path.cubicTo(a.dx + mid, a.dy, b.dx - mid, b.dy, b.dx, b.dy);
    }
    path
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  void _tree(Canvas canvas, Offset base, double height) {
    canvas
      ..drawLine(
        base,
        base - Offset(0, height * 0.45),
        Paint()
          ..color = colors.tree
          ..strokeWidth = math.max(1.5, height * 0.08)
          ..strokeCap = StrokeCap.round,
      )
      ..blob(
        base - Offset(0, height * 0.7),
        height * 0.32,
        colors.tree,
        wobble: 0.06,
        phase: base.dx,
      );
  }

  void _cloud(Canvas canvas, Offset c, double width, Color color) {
    final paint = Paint()..color = color;
    final u = width / 4;
    canvas
      ..drawCircle(c + Offset(-u * 0.9, 0), u * 0.8, paint)
      ..drawCircle(c + Offset(u * 0.2, -u * 0.45), u * 1.05, paint)
      ..drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(c.dx - u * 1.8, c.dy - u * 0.1, u * 3.6, u * 0.9),
          Radius.circular(u * 0.45),
        ),
        paint,
      );
  }

  void _stars(Canvas canvas, Size size) {
    // Right side of the sky only, so they never sit on the text.
    const stars = [
      (0.6, 0.36, 1.2),
      (0.66, 0.56, 0.9),
      (0.56, 0.44, 1.0),
      (0.93, 0.46, 1.3),
      (0.97, 0.56, 0.9),
      (0.62, 0.7, 0.8),
      (0.9, 0.74, 1.0),
    ];
    for (final (i, (x, y, s)) in stars.indexed) {
      final alpha = (0.35 + 0.5 * ((i * 37) % 10) / 10) * t;
      canvas.drawCircle(
        Offset(x * size.width, y * size.height),
        s * 1.4,
        Paint()..color = _white.withValues(alpha: alpha),
      );
    }
    canvas.sparkle(
      Offset(size.width * 0.64, size.height * 0.46),
      size.width * 0.018,
      _white.withValues(alpha: 0.8 * t),
    );
  }

  @override
  bool shouldRepaint(_ScenePainter oldDelegate) =>
      oldDelegate.t != t ||
      oldDelegate.colors != colors ||
      oldDelegate.groundHeight != groundHeight ||
      oldDelegate.mood != mood ||
      oldDelegate.bloom != bloom;
}
