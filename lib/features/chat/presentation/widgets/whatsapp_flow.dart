import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:msu_wellbeing/core/utils/link_launcher.dart';
import 'package:msu_wellbeing/features/chat/domain/whatsapp_link.dart';
import 'package:msu_wellbeing/l10n/l10n.dart';

/// Opens WhatsApp to MSU's counselling number with a generic message only.
/// Shows a snackbar if WhatsApp cannot be opened.
Future<void> openPsychologistWhatsApp(
  BuildContext context,
  WidgetRef ref,
) async {
  final l10n = context.l10n;
  final uri = WhatsAppLink.build(
    number: msuWhatsAppNumber,
    message: l10n.whatsappPrefill,
  );
  final opened = uri != null && await ref.read(linkLauncherProvider).open(uri);
  if (!opened && context.mounted) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(l10n.whatsappFailed)));
  }
}

/// "Chat via WhatsApp" button.
class WhatsAppButton extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SizedBox(
      width: double.infinity,
      child: FilledButton.icon(
        onPressed: () => openPsychologistWhatsApp(context, ref),
        icon: const Icon(Icons.chat_outlined),
        label: Text(context.l10n.psychologistWhatsApp),
      ),
    );
  }
}
