import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:msu_wellbeing/core/router/app_routes.dart';
import 'package:msu_wellbeing/core/theme/app_colors.dart';
import 'package:msu_wellbeing/core/theme/app_spacing.dart';
import 'package:msu_wellbeing/core/widgets/app_card.dart';
import 'package:msu_wellbeing/core/widgets/hero_card.dart';
import 'package:msu_wellbeing/features/learn/domain/entities/article.dart';
import 'package:msu_wellbeing/l10n/l10n.dart';

/// Display name of a topic.
String topicLabel(AppLocalizations l10n, ArticleTopic topic) => switch (topic) {
  ArticleTopic.stres => l10n.topicStres,
  ArticleTopic.tidur => l10n.topicTidur,
  ArticleTopic.kecemasan => l10n.topicKecemasan,
  ArticleTopic.hubungan => l10n.topicHubungan,
  ArticleTopic.kuliah => l10n.topicKuliah,
};

/// Icon for a topic.
IconData topicIcon(ArticleTopic topic) => switch (topic) {
  ArticleTopic.stres => Icons.self_improvement,
  ArticleTopic.tidur => Icons.bedtime_outlined,
  ArticleTopic.kecemasan => Icons.spa_outlined,
  ArticleTopic.hubungan => Icons.people_outline,
  ArticleTopic.kuliah => Icons.school_outlined,
};

/// Calm color for a topic, so each topic is recognisable at a glance
/// (white icons keep ≥ 4.5:1 on all of them).
Color topicColor(BuildContext context, ArticleTopic topic) {
  final gradients = context.gradients;
  return switch (topic) {
    ArticleTopic.stres => gradients.brand.colors.first,
    ArticleTopic.tidur => gradients.ai.colors.first,
    ArticleTopic.kecemasan => gradients.accent,
    ArticleTopic.hubungan => gradients.honey,
    ArticleTopic.kuliah => gradients.slate,
  };
}

/// Diagonal fill in the topic color.
LinearGradient topicFill(Color color) => LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [color, Color.lerp(color, const Color(0xFF000000), 0.22)!],
);

/// Rounded square in the topic color with a white icon and a soft ring.
class TopicThumbnail extends StatelessWidget {
  const new({required this.topic, this.size = AppSizes.thumbnail, super.key});

  final ArticleTopic topic;
  final double size;

  @override
  Widget build(BuildContext context) {
    final white = context.gradients.onBrand;
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: topicFill(topicColor(context, topic)),
        borderRadius: BorderRadius.circular(size * 0.32),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            right: -size * 0.25,
            bottom: -size * 0.25,
            child: Container(
              width: size * 0.75,
              height: size * 0.75,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: white.withValues(alpha: 0.12),
              ),
            ),
          ),
          Icon(topicIcon(topic), color: white, size: size * 0.45),
        ],
      ),
    );
  }
}

/// Single-select topic filter in one swipeable row, starting with
/// "Semua". The selected pill fills with its topic color.
class TopicChips extends StatelessWidget {
  const new({required this.selected, required this.onChanged, super.key});

  final ArticleTopic? selected;
  final ValueChanged<ArticleTopic?> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final primary = Theme.of(context).colorScheme.primary;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(
        children: [
          _TopicPill(
            label: l10n.learnAllTopics,
            icon: Icons.apps_rounded,
            color: primary,
            selected: selected == null,
            onTap: () => onChanged(null),
          ),
          for (final topic in ArticleTopic.values) ...[
            const SizedBox(width: AppSpacing.sm),
            _TopicPill(
              label: topicLabel(l10n, topic),
              icon: topicIcon(topic),
              color: topicColor(context, topic),
              selected: topic == selected,
              // Tapping the active topic shows all topics again.
              onTap: () => onChanged(topic == selected ? null : topic),
            ),
          ],
        ],
      ),
    );
  }
}

class _TopicPill extends StatelessWidget {
  const new({
    required this.label,
    required this.icon,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final white = context.gradients.onBrand;
    final foreground = selected ? white : theme.colorScheme.onSurface;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : AppDurations.medium;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          customBorder: const StadiumBorder(),
          child: AnimatedContainer(
            duration: duration,
            curve: AppDurations.curve,
            constraints: const BoxConstraints(minHeight: AppSizes.minTapTarget),
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
            decoration: BoxDecoration(
              color: selected ? color : context.appColors.surfaceCard,
              borderRadius: BorderRadius.circular(AppRadius.chip),
              boxShadow: selected
                  ? [
                      BoxShadow(
                        color: color.withValues(alpha: 0.3),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ]
                  : const [],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: AppSizes.iconSm,
                  color: selected ? white : context.ink(color),
                ),
                const SizedBox(width: AppSpacing.sm),
                Text(
                  label,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: foreground,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Large card for the first article of the list: the topic color with a
/// big soft icon, the title, reading time, and a "Baca sekarang" pill.
class FeaturedArticleCard extends StatelessWidget {
  const new({required this.article, super.key});

  final Article article;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final white = context.gradients.onBrand;
    final color = topicColor(context, article.topic);
    return Semantics(
      button: true,
      child: HeroCard(
        gradient: topicFill(color),
        onTap: () => context.push(AppRoutes.article(article.id)),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              right: -AppSpacing.lg,
              top: -AppSpacing.sm,
              child: ExcludeSemantics(
                child: Icon(
                  topicIcon(article.topic),
                  size: AppSizes.illustrationSm,
                  color: white.withValues(alpha: 0.16),
                ),
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(AppRadius.chip),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.xs,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.auto_awesome,
                          size: AppSizes.iconSm,
                          color: white,
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Text(
                          l10n.learnFeatured,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                FractionallySizedBox(
                  widthFactor: 0.85,
                  child: Text(
                    article.title,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      color: white,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  l10n.readingTime(article.readingMinutes),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: white.withValues(alpha: 0.85),
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: white,
                    borderRadius: BorderRadius.circular(AppRadius.chip),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg,
                      vertical: AppSpacing.sm,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          l10n.learnRead,
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: color,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Icon(
                          Icons.arrow_forward_rounded,
                          size: AppSizes.iconSm,
                          color: color,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Topic thumbnail, title, topic and reading time, and the reviewed badge.
class ArticleCard extends StatelessWidget {
  const new({required this.article, super.key});

  final Article article;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      onTap: () => context.push(AppRoutes.article(article.id)),
      child: Row(
        children: [
          TopicThumbnail(topic: article.topic, size: AppSizes.avatarLg),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(article.title, style: theme.textTheme.titleSmall),
                const SizedBox(height: AppSpacing.xs),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '${topicLabel(l10n, article.topic)} · '
                      '${l10n.readingTime(article.readingMinutes)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: context.ink(topicColor(context, article.topic)),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (article.reviewed) const ReviewedBadge(),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          Icon(
            Icons.chevron_right_rounded,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ],
      ),
    );
  }
}

/// "Ditinjau oleh psikolog".
class ReviewedBadge extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(AppRadius.chip),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.xs / 2,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.verified_outlined,
              size: AppSizes.iconSm,
              color: theme.colorScheme.onPrimaryContainer,
            ),
            const SizedBox(width: AppSpacing.xs),
            Text(
              context.l10n.learnReviewedBadge,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onPrimaryContainer,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
