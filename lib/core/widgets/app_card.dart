import 'package:flutter/material.dart';
import 'package:msu_wellbeing/core/theme/app_shadows.dart';
import 'package:msu_wellbeing/core/theme/app_spacing.dart';

/// Soft card: borderless and lifted by a faint shadow (hairline border in
/// dark mode), with optional tap handling.
class AppCard extends StatelessWidget {
  const new({
    required this.child,
    this.onTap,
    this.color,
    this.padding = const EdgeInsets.all(AppSpacing.lg),
    super.key,
  });

  final Widget child;
  final VoidCallback? onTap;
  final Color? color;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadius.card);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: AppShadows.card(context),
      ),
      child: Card(
        color: color,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}
