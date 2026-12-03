import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:msu_wellbeing/core/theme/app_spacing.dart';
import 'package:msu_wellbeing/core/utils/link_launcher.dart';
import 'package:msu_wellbeing/core/widgets/illustrations/illustration.dart';
import 'package:msu_wellbeing/core/widgets/state_views.dart';
import 'package:msu_wellbeing/features/assessment/presentation/controllers/reports_controller.dart';
import 'package:msu_wellbeing/features/assessment/presentation/widgets/report_widgets.dart';
import 'package:msu_wellbeing/features/remote_config/presentation/controllers/remote_config_controller.dart';
import 'package:msu_wellbeing/l10n/l10n.dart';

/// All reports, newest first.
class ReportListScreen extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final reports = ref.watch(reportsProvider);
    final url = ref.watch(
      remoteConfigProvider.select((c) => c.value?.assessmentWebsiteUrl),
    );
    Future<void> openWebsite() async {
      final opened = await ref.read(linkLauncherProvider).open(Uri.parse(url!));
      if (!opened && context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l10n.linkOpenFailed)));
      }
    }

    return Scaffold(
      appBar: AppBar(title: Text(l10n.reportListTitle)),
      body: switch (reports) {
        AsyncData(:final value) when value.isEmpty => EmptyView(
          illustration: IllustrationKind.noReport,
          title: l10n.reportEmptyTitle,
          actionLabel: url == null || url.isEmpty
              ? null
              : l10n.reportEmptyAction,
          onAction: url == null || url.isEmpty ? null : openWebsite,
        ),
        AsyncData(:final value) => ListView.separated(
          padding: const EdgeInsets.all(AppSpacing.screen),
          itemCount: value.length,
          separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.md),
          itemBuilder: (context, index) =>
              ReportSummaryCard(report: value[index]),
        ),
        AsyncError(:final error) => ErrorView(
          error: error,
          onRetry: () => ref.invalidate(reportsProvider),
        ),
        _ => const LoadingView(),
      },
    );
  }
}
