import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:msu_wellbeing/core/router/app_routes.dart';
import 'package:msu_wellbeing/core/theme/app_colors.dart';
import 'package:msu_wellbeing/core/theme/app_spacing.dart';
import 'package:msu_wellbeing/core/utils/date_formatter.dart';
import 'package:msu_wellbeing/core/widgets/app_card.dart';
import 'package:msu_wellbeing/core/widgets/calm_scene.dart';
import 'package:msu_wellbeing/core/widgets/fade_slide_in.dart';
import 'package:msu_wellbeing/core/widgets/help_button.dart';
import 'package:msu_wellbeing/core/widgets/hero_card.dart';
import 'package:msu_wellbeing/core/widgets/msu_logo.dart';
import 'package:msu_wellbeing/core/widgets/section_header.dart';
import 'package:msu_wellbeing/core/widgets/state_views.dart';
import 'package:msu_wellbeing/features/auth/presentation/controllers/auth_controller.dart';
import 'package:msu_wellbeing/features/chat/presentation/widgets/assistant_avatar.dart';
import 'package:msu_wellbeing/features/checkin/presentation/controllers/checkin_controller.dart';
import 'package:msu_wellbeing/features/home/presentation/controllers/home_controllers.dart';
import 'package:msu_wellbeing/features/home/presentation/widgets/hero_check_in.dart';
import 'package:msu_wellbeing/features/learn/domain/entities/article.dart';
import 'package:msu_wellbeing/features/learn/presentation/widgets/article_widgets.dart';
import 'package:msu_wellbeing/l10n/l10n.dart';

/// Top of Beranda: an illustrated landscape for the time of day behind
/// the app name, the help button, and "Halo, {displayName}", with the
/// one-tap check-in card resting on the hills.
class HomeHeader extends ConsumerWidget {
  const new({super.key});

  /// How far the check-in card reaches below the landscape.
  static const double _overlap = 72;

  /// Open sky between the greeting and the check-in card.
  static const double _gap = 112;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final onBrand = context.gradients.onBrand;
    final name = ref.watch(
      authControllerProvider.select((s) => s.value?.displayName ?? ''),
    );
    final mood = ref.watch(
      checkInControllerProvider.select((s) => s.value?.today?.mood),
    );
    final now = DateTime.now();
    final top = MediaQuery.paddingOf(context).top;

    return Stack(
      children: [
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          bottom: _overlap,
          child: CalmScene(
            mood: mood,
            borderRadius: const BorderRadius.vertical(
              bottom: Radius.circular(AppRadius.hero),
            ),
            // The gap plus the part of the card that rests on the hills.
            groundHeight: 180,
            child: const SizedBox.expand(),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.screen,
            top + AppSpacing.sm,
            AppSpacing.screen,
            0,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const MsuLogo(size: AppSizes.logoXs, onBrand: true),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      l10n.appTitle,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: onBrand,
                      ),
                    ),
                  ),
                  const HelpButton(onBrand: true),
                ],
              ),
              const SizedBox(height: AppSpacing.xl),
              FadeSlideIn(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      DateFormatter.heroDate(now),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: onBrand.withValues(alpha: 0.85),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Semantics(
                      header: true,
                      child: Text(
                        l10n.homeGreeting(name),
                        style: theme.textTheme.headlineMedium?.copyWith(
                          color: onBrand,
                          fontSize: 32,
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    FractionallySizedBox(
                      widthFactor: 0.72,
                      child: Text(
                        l10n.homeGreetingLine,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: onBrand.withValues(alpha: 0.88),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              // Room for the hills to show above the card.
              const SizedBox(height: _gap),
              const FadeSlideIn(index: 1, child: HeroCheckIn()),
            ],
          ),
        ),
      ],
    );
  }
}

/// Two entry points, right under the hero so support is never more than
/// one tap away: the AI assistant on a cool blue tile with its own avatar,
/// and the psychologist on a green tile, so they are never confused. Two
/// side-by-side bento tiles.
class QuickActions extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final gradients = context.gradients;
    final colors = context.appColors;
    final scheme = Theme.of(context).colorScheme;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _QuickAction(
              badge: const AssistantAvatar(size: AppSizes.tileIcon),
              label: l10n.quickActionAssistant,
              hint: l10n.quickActionAssistantHint,
              color: colors.assistant,
              onColor: colors.onAssistant,
              onTap: () => context.go(AppRoutes.chatAssistant),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: _QuickAction(
              badge: GradientIconBadge(
                icon: Icons.support_agent_outlined,
                gradient: gradients.brand,
              ),
              label: l10n.quickActionPsychologist,
              hint: l10n.quickActionPsychologistHint,
              color: scheme.primaryContainer,
              onColor: scheme.onPrimaryContainer,
              onTap: () => context.go(AppRoutes.chatPsychologist),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  const new({
    required this.badge,
    required this.label,
    required this.hint,
    required this.color,
    required this.onColor,
    required this.onTap,
  });

  final Widget badge;
  final String label;
  final String hint;
  final Color color;
  final Color onColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final radius = BorderRadius.circular(AppRadius.tile);
    return Semantics(
      button: true,
      child: Material(
        color: color,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    badge,
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.xs + 2),
                      decoration: BoxDecoration(
                        color: onColor.withValues(alpha: 0.08),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.arrow_outward_rounded,
                        size: AppSizes.iconSm,
                        color: onColor,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  label,
                  style: theme.textTheme.titleSmall?.copyWith(color: onColor),
                ),
                const SizedBox(height: AppSpacing.xs / 2),
                Text(
                  hint,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: onColor.withValues(alpha: 0.72),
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

/// "Rekomendasi untukmu": articles matched to today's mood.
class RecommendationsSection extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final items = ref.watch(homeRecommendationsProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(title: l10n.recommendationsTitle),
        Text(l10n.recommendationsCaption, style: theme.textTheme.bodySmall),
        const SizedBox(height: AppSpacing.md),
        switch (items) {
          AsyncData(:final value) when value.isEmpty => const SizedBox.shrink(),
          AsyncData(:final value) => SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final article in value) ...[
                    _RecommendationCard(article: article),
                    const SizedBox(width: AppSpacing.md),
                  ],
                ],
              ),
            ),
          ),
          AsyncError() => const SizedBox.shrink(),
          _ => const LoadingView(compact: true),
        },
      ],
    );
  }
}

class _RecommendationCard extends StatelessWidget {
  const new({required this.article});

  final Article article;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return SizedBox(
      width: AppSizes.carouselCard,
      child: AppCard(
        padding: const EdgeInsets.all(AppSpacing.md),
        onTap: () => context.push(AppRoutes.article(article.id)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TopicThumbnail(topic: article.topic),
            const SizedBox(height: AppSpacing.md),
            Text(
              topicLabel(l10n, article.topic),
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              article.title,
              style: theme.textTheme.titleSmall,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const Spacer(),
            const SizedBox(height: AppSpacing.sm),
            Text(
              l10n.readingTime(article.readingMinutes),
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
