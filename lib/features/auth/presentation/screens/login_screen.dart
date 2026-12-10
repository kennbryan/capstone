import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:msu_wellbeing/core/config/app_config.dart';
import 'package:msu_wellbeing/core/network/api_exception.dart';
import 'package:msu_wellbeing/core/theme/app_colors.dart';
import 'package:msu_wellbeing/core/theme/app_spacing.dart';
import 'package:msu_wellbeing/core/utils/link_launcher.dart';
import 'package:msu_wellbeing/core/widgets/app_card.dart';
import 'package:msu_wellbeing/core/widgets/calm_scene.dart';
import 'package:msu_wellbeing/core/widgets/error_message.dart';
import 'package:msu_wellbeing/core/widgets/fade_slide_in.dart';
import 'package:msu_wellbeing/core/widgets/help_button.dart';
import 'package:msu_wellbeing/core/widgets/msu_logo.dart';
import 'package:msu_wellbeing/core/widgets/primary_button.dart';
import 'package:msu_wellbeing/features/auth/presentation/controllers/auth_controller.dart';
import 'package:msu_wellbeing/features/auth/presentation/widgets/demo_accounts_sheet.dart';
import 'package:msu_wellbeing/features/remote_config/presentation/controllers/remote_config_controller.dart';
import 'package:msu_wellbeing/l10n/l10n.dart';

/// Email + password sign-in with the assessment website account.
class LoginScreen extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _obscure = true;
  bool _busy = false;
  bool _resending = false;
  bool _emailUnconfirmed = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
      _emailUnconfirmed = false;
    });
    final failure = await ref
        .read(authControllerProvider.notifier)
        .login(email: _email.text, password: _password.text);
    if (!mounted) return;
    final l10n = context.l10n;
    setState(() {
      _busy = false;
      _emailUnconfirmed = failure?.emailNotConfirmed ?? false;
      _error = switch (failure) {
        null => null,
        ApiException(emailNotConfirmed: true) => l10n.loginEmailUnconfirmed,
        ApiException(kind: ApiExceptionKind.unauthorized) => l10n.loginInvalid,
        _ => l10n.describeError(failure),
      };
    });
  }

  Future<void> _resendConfirmation() async {
    final email = _email.text.trim();
    if (email.isEmpty || _resending) return;
    setState(() => _resending = true);
    final failure = await ref
        .read(authControllerProvider.notifier)
        .resendConfirmationEmail(email);
    if (!mounted) return;
    setState(() => _resending = false);
    final l10n = context.l10n;
    final message = failure == null
        ? l10n.loginResendSent
        : l10n.describeError(failure);
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _showForgotPasswordDialog() async {
    final l10n = context.l10n;
    final submitted = await showDialog<String>(
      context: context,
      builder: (_) => _ForgotPasswordDialog(initialEmail: _email.text.trim()),
    );
    if (submitted == null || submitted.isEmpty || !mounted) return;
    final failure = await ref
        .read(authControllerProvider.notifier)
        .resetPassword(submitted);
    if (!mounted) return;
    final message = failure == null
        ? l10n.loginForgotSent
        : l10n.describeError(failure);
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openWebsite(String url) async {
    final opened = await ref.read(linkLauncherProvider).open(Uri.parse(url));
    if (!opened && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(context.l10n.linkOpenFailed)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final websiteUrl = ref.watch(
      remoteConfigProvider.select(
        (config) => config.value?.assessmentWebsiteUrl,
      ),
    );
    final allowDemo =
        AppConfig.demoLoginEnabled &&
        ref.watch(appConfigProvider.select((config) => config.demoLogin));
    final hasSupabase = ref.watch(
      appConfigProvider.select((config) => config.hasSupabase),
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: SingleChildScrollView(
          child: Column(
            children: [
              const _LoginHeader(),
              Transform.translate(
                offset: const Offset(0, -AppSpacing.xxl),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.screen,
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: AppSizes.maxContentWidth,
                    ),
                    child: Column(
                      children: [
                        FadeSlideIn(
                          index: 1,
                          child: AppCard(
                            padding: const EdgeInsets.all(AppSpacing.xl),
                            child: _form(l10n, theme, hasSupabase: hasSupabase),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        TextButton(
                          onPressed: websiteUrl == null || websiteUrl.isEmpty
                              ? null
                              : () => _openWebsite(websiteUrl),
                          child: Text(
                            l10n.loginRegister,
                            textAlign: TextAlign.center,
                          ),
                        ),
                        if (allowDemo)
                          DemoAccountsButton(
                            onPick: (account) => setState(() {
                              _email.text = account.email;
                              _password.text = account.password;
                              _error = null;
                            }),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _form(
    AppLocalizations l10n,
    ThemeData theme, {
    required bool hasSupabase,
  }) {
    return Form(
      key: _formKey,
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              controller: _email,
              enabled: !_busy,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.email],
              autocorrect: false,
              decoration: InputDecoration(
                labelText: l10n.loginEmail,
                prefixIcon: const Icon(Icons.mail_outline),
              ),
              validator: (value) =>
                  (value ?? '').trim().isEmpty ? l10n.loginEmailRequired : null,
            ),
            const SizedBox(height: AppSpacing.lg),
            TextFormField(
              controller: _password,
              enabled: !_busy,
              obscureText: _obscure,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.password],
              onFieldSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                labelText: l10n.loginPassword,
                prefixIcon: const Icon(Icons.lock_outline),
                suffixIcon: IconButton(
                  tooltip: _obscure
                      ? l10n.loginShowPassword
                      : l10n.loginHidePassword,
                  icon: Icon(
                    _obscure
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
              ),
              validator: (value) =>
                  (value ?? '').isEmpty ? l10n.loginPasswordRequired : null,
            ),
            if (hasSupabase) ...[
              const SizedBox(height: AppSpacing.xs),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: _busy ? null : _showForgotPasswordDialog,
                  child: Text(l10n.loginForgotPassword),
                ),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: AppSpacing.md),
              Semantics(
                liveRegion: true,
                child: Text(
                  _error!,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              if (_emailUnconfirmed && hasSupabase) ...[
                const SizedBox(height: AppSpacing.xs),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _resending ? null : _resendConfirmation,
                    icon: const Icon(Icons.mark_email_read_outlined),
                    label: Text(l10n.loginResendConfirmation),
                  ),
                ),
              ],
            ],
            const SizedBox(height: AppSpacing.xl),
            PrimaryButton(
              label: l10n.loginSubmit,
              busy: _busy,
              onPressed: _submit,
            ),
          ],
        ),
      ),
    );
  }
}

/// Modal dialog that owns and safely disposes its email controller.
class _ForgotPasswordDialog extends StatefulWidget {
  const new({required this.initialEmail});

  final String initialEmail;

  @override
  State<_ForgotPasswordDialog> createState() => _ForgotPasswordDialogState();
}

class _ForgotPasswordDialogState extends State<_ForgotPasswordDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialEmail,
  );
  final _formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(l10n.loginForgotTitle),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.loginForgotBody),
            const SizedBox(height: AppSpacing.md),
            TextFormField(
              controller: _controller,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              autofocus: true,
              decoration: InputDecoration(
                labelText: l10n.loginEmail,
                prefixIcon: const Icon(Icons.mail_outline),
              ),
              validator: (value) =>
                  (value ?? '').trim().isEmpty ? l10n.loginEmailRequired : null,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.of(context).pop(_controller.text.trim());
          },
          child: Text(l10n.loginForgotSend),
        ),
      ],
    );
  }
}

/// Landscape header for the time of day with the MSU logo, the help
/// button, and the title; the form card rests on its hills.
class _LoginHeader extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final onBrand = context.gradients.onBrand;
    return CalmScene(
      borderRadius: const BorderRadius.vertical(
        bottom: Radius.circular(AppRadius.hero),
      ),
      groundHeight: AppSpacing.xxl * 4,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.screen,
            AppSpacing.sm,
            AppSpacing.md,
            // Room for the hills below the text.
            AppSpacing.xxl * 4,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  MsuLogo(size: AppSizes.avatarLg, onBrand: true),
                  Spacer(),
                  HelpButton(onBrand: true),
                ],
              ),
              const SizedBox(height: AppSpacing.xl),
              FadeSlideIn(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.loginTitle,
                      style: theme.textTheme.headlineMedium?.copyWith(
                        color: onBrand,
                        fontSize: 32,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    FractionallySizedBox(
                      widthFactor: 0.8,
                      child: Text(
                        l10n.loginSubtitle,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: onBrand.withValues(alpha: 0.88),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
