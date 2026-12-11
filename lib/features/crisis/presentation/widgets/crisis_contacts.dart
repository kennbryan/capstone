import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:msu_wellbeing/core/theme/app_colors.dart';
import 'package:msu_wellbeing/core/theme/app_spacing.dart';
import 'package:msu_wellbeing/core/utils/link_launcher.dart';
import 'package:msu_wellbeing/core/widgets/state_views.dart';
import 'package:msu_wellbeing/features/chat/domain/whatsapp_link.dart';
import 'package:msu_wellbeing/features/chat/presentation/widgets/whatsapp_flow.dart';
import 'package:msu_wellbeing/features/remote_config/domain/entities/remote_config.dart';
import 'package:msu_wellbeing/features/remote_config/domain/national_contacts.dart';
import 'package:msu_wellbeing/features/remote_config/presentation/controllers/remote_config_controller.dart';
import 'package:msu_wellbeing/l10n/l10n.dart';

/// Crisis contacts: MSU's counselling unit first (opens WhatsApp), then the
/// help lines from remote config (each opens the phone dialer). If the
/// config cannot be loaded, the verified national help lines are shown
/// instead: this list must never be empty or an error.
/// Uses crisis tokens, so it may only appear on crisis UI.
class CrisisContacts extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final config = ref.watch(remoteConfigProvider);
    if (config.isLoading && !config.hasValue) {
      return const LoadingView(compact: true);
    }
    final contacts = config.value?.crisisContacts ?? nationalCrisisContacts;
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ContactTile(
          label: l10n.crisisMsuLabel,
          subtitle: '$msuWhatsAppDisplay · ${l10n.crisisMsuDescription}',
          icon: Icons.chat_outlined,
          tooltip: l10n.crisisPsychologist,
          onTap: () => openPsychologistWhatsApp(context, ref),
        ),
        const SizedBox(height: AppSpacing.sm),
        for (final contact in contacts) ...[
          _PhoneTile(contact: contact),
          const SizedBox(height: AppSpacing.sm),
        ],
      ],
    );
  }
}

/// A help line that opens the phone dialer.
class _PhoneTile extends ConsumerWidget {
  const new({required this.contact});

  final CrisisContact contact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final description = contact.description;

    Future<void> call() async {
      final opened = await ref.read(linkLauncherProvider).dial(contact.phone);
      if (!opened && context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l10n.linkOpenFailed)));
      }
    }

    return _ContactTile(
      label: contact.label,
      subtitle: description == null
          ? contact.phone
          : '${contact.phone} · $description',
      icon: Icons.call_outlined,
      tooltip: l10n.crisisCall(contact.label),
      onTap: call,
    );
  }
}

class _ContactTile extends StatelessWidget {
  const new({
    required this.label,
    required this.subtitle,
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final String label;
  final String subtitle;
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final theme = Theme.of(context);

    return Material(
      color: colors.crisisContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.button),
      ),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        onTap: onTap,
        leading: Icon(icon, color: colors.crisis),
        title: Text(
          label,
          style: theme.textTheme.titleSmall?.copyWith(
            color: colors.onCrisisContainer,
          ),
        ),
        subtitle: Text(
          subtitle,
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onCrisisContainer,
          ),
        ),
        trailing: Tooltip(
          message: tooltip,
          child: Icon(Icons.chevron_right, color: colors.crisis),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      ),
    );
  }
}
