import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:msu_wellbeing/core/theme/app_colors.dart';
import 'package:msu_wellbeing/core/theme/app_spacing.dart';
import 'package:msu_wellbeing/core/widgets/hero_card.dart';
import 'package:msu_wellbeing/core/widgets/state_views.dart';
import 'package:msu_wellbeing/features/learn/domain/entities/article.dart';
import 'package:msu_wellbeing/features/learn/presentation/controllers/learn_controllers.dart';
import 'package:msu_wellbeing/features/learn/presentation/widgets/article_widgets.dart';
import 'package:msu_wellbeing/features/learn/presentation/widgets/markdown_text.dart';
import 'package:msu_wellbeing/l10n/l10n.dart';

/// Title, topic, reading time, reviewer, body, and source reference.
class ArticleScreen extends ConsumerWidget {
  const new({required this.articleId, super.key});

  final String articleId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final article = ref.watch(articleDetailProvider(articleId));
    return Scaffold(
      appBar: AppBar(),
      body: switch (article) {
        AsyncData(:final value) => _ArticleBody(article: value),
        AsyncError(:final error) => ErrorView(
          error: error,
          onRetry: () => ref.invalidate(articleDetailProvider(articleId)),
        ),
        _ => const LoadingView(),
      },
    );
  }
}

class _ArticleBody extends StatefulWidget {
  const new({required this.article});

  final Article article;

  @override
  State<_ArticleBody> createState() => _ArticleBodyState();
}

class _ArticleBodyState extends State<_ArticleBody> {
  final _scroll = ScrollController();

  /// How far the reader is through the article, 0 → 1.
  final _progress = ValueNotifier<double>(0);

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_update);
  }

  void _update() {
    final position = _scroll.position;
    final max = position.maxScrollExtent;
    _progress.value = max <= 0 ? 1 : (position.pixels / max).clamp(0, 1);
  }

  @override
  void dispose() {
    _scroll.dispose();
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final article = widget.article;
    final reviewer = article.reviewerName;
    final source = article.sourceRef;
    final color = topicColor(context, article.topic);
    final white = context.gradients.onBrand;
    return Column(
      children: [
        // Reading progress under the app bar.
        ValueListenableBuilder(
          valueListenable: _progress,
          builder: (context, value, _) => LinearProgressIndicator(
            value: value,
            minHeight: AppSizes.borderStrong * 2,
            color: context.ink(color),
            backgroundColor: Colors.transparent,
          ),
        ),
        Expanded(
          child: ListView(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.screen,
              AppSpacing.sm,
              AppSpacing.screen,
              AppSpacing.xxl,
            ),
            children: [
              HeroCard(
                gradient: topicFill(color),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${topicLabel(l10n, article.topic)} · '
                            '${l10n.readingTime(article.readingMinutes)}',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: white.withValues(alpha: 0.9),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Semantics(
                            header: true,
                            child: Text(
                              article.title,
                              style: theme.textTheme.headlineSmall?.copyWith(
                                color: white,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    ExcludeSemantics(
                      child: Icon(
                        topicIcon(article.topic),
                        size: AppSizes.iconXl,
                        color: white.withValues(alpha: 0.85),
                      ),
                    ),
                  ],
                ),
              ),
              if (article.reviewed) ...[
                const SizedBox(height: AppSpacing.md),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: reviewer == null
                      ? const ReviewedBadge()
                      : Text(
                          l10n.articleReviewer(reviewer),
                          style: theme.textTheme.bodySmall,
                        ),
                ),
              ],
              const SizedBox(height: AppSpacing.xl),
              MarkdownText(article.body),
              if (source != null) ...[
                const Divider(),
                const SizedBox(height: AppSpacing.md),
                Text(
                  l10n.articleSource(source),
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
