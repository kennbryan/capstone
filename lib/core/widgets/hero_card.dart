import 'package:flutter/material.dart';
import 'package:msu_wellbeing/core/theme/app_colors.dart';
import 'package:msu_wellbeing/core/theme/app_shadows.dart';
import 'package:msu_wellbeing/core/theme/app_spacing.dart';

/// Brand card for hero content: a deep diagonal fill with a soft light in
/// the top corner (a radial highlight, not a blur), resting on a tinted
/// glow.
class HeroCard extends StatelessWidget {
  const new({
    required this.child,
    this.gradient,
    this.padding = const EdgeInsets.all(AppSpacing.xl),
    this.radius = AppRadius.hero,
    this.onTap,
    super.key,
  });

  final Widget child;

  /// Defaults to the brand gradient.
  final Gradient? gradient;
  final EdgeInsetsGeometry padding;
  final double radius;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final gradients = context.gradients;
    final fill = gradient ?? gradients.brand;
    final borderRadius = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: fill,
        borderRadius: borderRadius,
        boxShadow: AppShadows.glow(context, fill.colors.first),
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            child: Stack(
              children: [
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: const Alignment(0.9, -1.1),
                          radius: 1.1,
                          colors: [
                            gradients.onBrand.withValues(alpha: 0.18),
                            gradients.onBrand.withValues(alpha: 0),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(padding: padding, child: child),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Rounded square with a solid brand fill and a white icon.
class GradientIconBadge extends StatelessWidget {
  const new({
    required this.icon,
    this.gradient,
    this.size = AppSizes.tileIcon,
    super.key,
  });

  final IconData icon;
  final Gradient? gradient;
  final double size;

  @override
  Widget build(BuildContext context) {
    final gradients = context.gradients;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: gradient ?? gradients.brand,
        borderRadius: BorderRadius.circular(size * 0.36),
      ),
      child: Icon(icon, color: gradients.onBrand, size: size * 0.55),
    );
  }
}

/// Rounded square with a light tonal fill and a colored icon, for list
/// rows and settings.
class TonalIconBadge extends StatelessWidget {
  const new({required this.icon, this.size = AppSizes.avatar, super.key});

  final IconData icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(size * 0.36),
      ),
      child: Icon(icon, color: scheme.onPrimaryContainer, size: size * 0.5),
    );
  }
}
