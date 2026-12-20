import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:lpu_notes/config/app_config.dart';
import 'package:lpu_notes/data/services/pwa_install_service.dart';

/// Opens the Google Play listing in a new tab/intent on web, falling back to
/// copying the Play Store URL if the browser blocks opening it.
Future<void> openPlayStoreLink(
  BuildContext context, {
  PwaInstallClient client = const PlatformPwaInstallClient(),
}) async {
  final opened = client.openExternalUrl(AppConfig.playStoreUrl);
  if (opened) return;
  await Clipboard.setData(const ClipboardData(text: AppConfig.playStoreUrl));
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    const SnackBar(
      content: Text('Copied Google Play link for LPU Notes'),
    ),
  );
}

/// Shows a minimal two-step guide for installing LPU Notes on iOS Safari,
/// where browsers do not expose `beforeinstallprompt`.
Future<void> showIosHomeScreenGuide(BuildContext context) async {
  await showDialog<void>(
    context: context,
    builder: (ctx) {
      final theme = Theme.of(ctx);
      return AlertDialog(
        title: const Text('Add LPU Notes to Home Screen'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Install the web app on your iPhone or iPad in two quick steps:',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            const _GuideStepRow(
              step: '1',
              icon: Icons.ios_share_rounded,
              text: 'Tap the Share button in Safari.',
            ),
            const SizedBox(height: 10),
            const _GuideStepRow(
              step: '2',
              icon: Icons.add_box_outlined,
              text: 'Scroll down and tap "Add to Home Screen".',
            ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Got it'),
          ),
        ],
      );
    },
  );
}

/// Executes the platform-appropriate install/download action.
Future<void> performInstallAction(
  BuildContext context,
  AppInstallActionKind kind, {
  PwaInstallClient client = const PlatformPwaInstallClient(),
}) async {
  switch (kind) {
    case AppInstallActionKind.playStore:
      await openPlayStoreLink(context, client: client);
    case AppInstallActionKind.installPwa:
      final accepted = await client.promptInstall();
      if (!context.mounted || !accepted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('LPU Notes added to your device!'),
        ),
      );
    case AppInstallActionKind.iosHomeScreenGuide:
      await showIosHomeScreenGuide(context);
    case AppInstallActionKind.none:
      return;
  }
}

/// Returns concise copy for each install action kind.
({String label, IconData icon}) installActionMeta(AppInstallActionKind kind) {
  return switch (kind) {
    AppInstallActionKind.playStore => (
        label: 'Get App',
        icon: Icons.android_rounded,
      ),
    AppInstallActionKind.installPwa => (
        label: 'Install App',
        icon: Icons.install_desktop_rounded,
      ),
    AppInstallActionKind.iosHomeScreenGuide => (
        label: 'Add to Home',
        icon: Icons.add_to_home_screen_rounded,
      ),
    AppInstallActionKind.none => (
        label: '',
        icon: Icons.download_rounded,
      ),
  };
}

/// Compact header action button that hides itself inside native apps,
/// installed standalone PWAs, and desktop browsers without an install prompt.
class AppInstallActionButton extends StatefulWidget {
  const AppInstallActionButton({
    super.key,
    this.client = const PlatformPwaInstallClient(),
  });

  final PwaInstallClient client;

  @override
  State<AppInstallActionButton> createState() => _AppInstallActionButtonState();
}

class _AppInstallActionButtonState extends State<AppInstallActionButton> {
  void Function()? _unsubscribe;

  @override
  void initState() {
    super.initState();
    _unsubscribe = widget.client.subscribe(_onBridgeChange);
  }

  @override
  void didUpdateWidget(covariant AppInstallActionButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.client != widget.client) {
      _unsubscribe?.call();
      _unsubscribe = widget.client.subscribe(_onBridgeChange);
    }
  }

  void _onBridgeChange() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _unsubscribe?.call();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final kind = resolveInstallAction(
      isWeb: widget.client.isWeb,
      isStandalone: widget.client.isStandalone,
      platform: widget.client.platform,
      canPromptInstall: widget.client.canInstall,
    );
    if (kind == AppInstallActionKind.none) {
      return const SizedBox.shrink();
    }
    final meta = installActionMeta(kind);

    return OutlinedButton.icon(
      onPressed: () => performInstallAction(
        context,
        kind,
        client: widget.client,
      ),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 12),
      ),
      icon: Icon(meta.icon, size: 17),
      label: Text(meta.label),
    );
  }
}

class _GuideStepRow extends StatelessWidget {
  const _GuideStepRow({
    required this.step,
    required this.icon,
    required this.text,
  });

  final String step;
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 26,
          height: 26,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: theme.colorScheme.primaryContainer,
            shape: BoxShape.circle,
          ),
          child: Text(
            step,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onPrimaryContainer,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Icon(icon, size: 18, color: theme.colorScheme.primary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: theme.textTheme.bodyMedium,
          ),
        ),
      ],
    );
  }
}
