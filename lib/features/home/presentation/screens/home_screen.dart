import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:msu_wellbeing/core/theme/app_spacing.dart';
import 'package:msu_wellbeing/core/widgets/calm_scene.dart';
import 'package:msu_wellbeing/core/widgets/fade_slide_in.dart';
import 'package:msu_wellbeing/features/assessment/presentation/controllers/reports_controller.dart';
import 'package:msu_wellbeing/features/assessment/presentation/widgets/report_widgets.dart';
import 'package:msu_wellbeing/features/checkin/presentation/controllers/checkin_controller.dart';
import 'package:msu_wellbeing/features/home/presentation/controllers/home_controllers.dart';
import 'package:msu_wellbeing/features/home/presentation/widgets/daily_focus_card.dart';
import 'package:msu_wellbeing/features/home/presentation/widgets/home_sections.dart';
import 'package:msu_wellbeing/features/home/presentation/widgets/mood_insight_card.dart';
import 'package:msu_wellbeing/features/learn/presentation/widgets/self_care_widgets.dart';

/// Beranda, short and in order of need: a landscape greeting with the
/// one-tap check-in, the two ways to talk, a next step once today is
/// checked in, the weekly mood, today's self-care, the latest report, and
/// recommendations.
class HomeScreen extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Future<void> refresh() async {
      ref
        ..invalidate(checkInControllerProvider)
        ..invalidate(reportsProvider)
        ..invalidate(homeRecommendationsProvider);
      try {
        await ref.read(reportsProvider.future);
      } on Object {
        // The report section shows its own error state.
      }
    }

    Widget pad(Widget child) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screen),
      child: child,
    );

    final top = MediaQuery.paddingOf(context).top;
    // Light status-bar icons over the landscape; a strip in the sky color
    // keeps them readable once the page scrolls.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: Stack(
          children: [
            RefreshIndicator(
              onRefresh: refresh,
              edgeOffset: top,
              child: ListView(
                padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
                children: [
                  const HomeHeader(),
                  const SizedBox(height: AppSpacing.lg),
                  pad(const FadeSlideIn(index: 2, child: QuickActions())),
                  pad(const FadeSlideIn(index: 3, child: DailyFocusCard())),
                  const SizedBox(height: AppSpacing.xl),
                  pad(const FadeSlideIn(index: 4, child: MoodInsightCard())),
                  const SizedBox(height: AppSpacing.lg),
                  pad(const FadeSlideIn(index: 5, child: SelfCareHomeCard())),
                  const SizedBox(height: AppSpacing.xl),
                  pad(
                    const FadeSlideIn(
                      index: 6,
                      child: LatestReportSection(compact: true),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  pad(
                    const FadeSlideIn(
                      index: 7,
                      child: RecommendationsSection(),
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: top,
              child: ColoredBox(color: calmSceneTop(context)),
            ),
          ],
        ),
      ),
    );
  }
}
