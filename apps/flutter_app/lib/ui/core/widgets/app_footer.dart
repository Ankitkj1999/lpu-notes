import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import 'package:lpu_notes/data/services/pwa_install_service.dart';
import 'package:lpu_notes/ui/core/theme/app_theme.dart';
import 'package:lpu_notes/ui/core/widgets/get_app_button.dart';

class AppFooter extends StatefulWidget {
  const AppFooter({
    super.key,
    this.availableWidth,
    this.pwaClient = const PlatformPwaInstallClient(),
  });

  final double? availableWidth;
  final PwaInstallClient pwaClient;

  static const String contactEmail = 'appatankit@gmail.com';
  static const String webAppUrl = 'https://lpunotes.web.app';
  static const String webAppHost = 'lpunotes.web.app';

  @override
  State<AppFooter> createState() => _AppFooterState();
}

class _AppFooterState extends State<AppFooter> {
  void Function()? _unsubscribe;

  @override
  void initState() {
    super.initState();
    _unsubscribe = widget.pwaClient.subscribe(_onBridgeChange);
  }

  @override
  void didUpdateWidget(covariant AppFooter oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pwaClient != widget.pwaClient) {
      _unsubscribe?.call();
      _unsubscribe = widget.pwaClient.subscribe(_onBridgeChange);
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

  Future<void> _copyEmail(BuildContext context) async {
    await Clipboard.setData(const ClipboardData(text: AppFooter.contactEmail));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Copied ${AppFooter.contactEmail} to clipboard'),
      ),
    );
  }

  Future<void> _copyWebAppUrl(BuildContext context) async {
    await Clipboard.setData(const ClipboardData(text: AppFooter.webAppUrl));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Copied ${AppFooter.webAppHost} — open on your laptop'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bgColor = isDark ? const Color(0xFF111111) : const Color(0xFFF1F5F9);
    final dividerColor =
        isDark ? const Color(0xFF262626) : const Color(0xFFE2E8F0);
    final headingColor =
        isDark ? const Color(0xFFFAFAFA) : const Color(0xFF020617);
    final mutedColor =
        isDark ? const Color(0xFFA3A3A3) : const Color(0xFF475569);
    final watermarkColor = isDark
        ? Colors.white.withValues(alpha: 0.05)
        : const Color(0xFFE2E8F0);
    final underlineColor =
        isDark ? AppTheme.brandOrange : AppTheme.brandOrangeAccessible;

    // Avoid LayoutBuilder inside AppFooter so SliverFillRemaining(hasScrollBody: false)
    // can safely query intrinsic height for sticky bottom placement.
    final fullWidth = widget.availableWidth ?? MediaQuery.sizeOf(context).width;
    final contentWidth = fullWidth.clamp(280.0, 1080.0);
    final isDesktop = contentWidth >= 760;
    final hPad = contentWidth < 520 ? 18.0 : 24.0;
    final topPad = isDesktop ? 56.0 : 40.0;
    final watermarkFontSize = (fullWidth * 0.19).clamp(52.0, 280.0);
    final isWeb = widget.pwaClient.isWeb;
    final installKind = resolveInstallAction(
      isWeb: isWeb,
      isStandalone: widget.pwaClient.isStandalone,
      platform: widget.pwaClient.platform,
      canPromptInstall: widget.pwaClient.canInstall,
    );

    final inviteSection = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            'Built for Vertos,\nby students.',
            style: (isDesktop
                    ? theme.textTheme.headlineMedium
                    : theme.textTheme.headlineSmall)
                ?.copyWith(
              color: headingColor,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.9,
              height: 1.08,
            ),
          ),
        ),
        const SizedBox(height: 14),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Text(
            'Open-source LPU study notes, syllabi, PPTs, and PYQs. '
            'No ads, no tracking walls — reach out anytime for '
            'updates or takedowns.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: mutedColor,
              height: 1.55,
            ),
          ),
        ),
        const SizedBox(height: 16),
        _UnderlinedFooterAction(
          label: 'Contribute material',
          color: headingColor,
          underlineColor: underlineColor,
          onTap: () => context.go('/contribute'),
        ),
      ],
    );

    final linkGroups = [
      _FooterLinkColumn(
        title: 'Study',
        headingColor: headingColor,
        mutedColor: mutedColor,
        links: [
          _FooterLinkItem(
            label: 'Home',
            onTap: () => context.go('/home'),
          ),
          _FooterLinkItem(
            label: 'Explore Catalog',
            onTap: () => context.go('/explore'),
          ),
          _FooterLinkItem(
            label: 'Curricula',
            onTap: () => context.go('/explore?view=curricula'),
          ),
          _FooterLinkItem(
            label: 'Offline Library',
            onTap: () => context.go('/library'),
          ),
        ],
      ),
      _FooterLinkColumn(
        title: 'LPU Notes',
        headingColor: headingColor,
        mutedColor: mutedColor,
        links: [
          _FooterLinkItem(
            label: 'About',
            onTap: () => context.go('/about'),
          ),
          _FooterLinkItem(
            label: 'Upload Notes',
            onTap: () => context.go('/contribute'),
          ),
          _FooterLinkItem(
            label: 'Privacy Policy',
            onTap: () => context.go('/privacy'),
          ),
          _FooterLinkItem(
            label: 'Terms of Use',
            onTap: () => context.go('/terms'),
          ),
        ],
      ),
      _FooterLinkColumn(
        title: 'Connect',
        headingColor: headingColor,
        mutedColor: mutedColor,
        links: [
          _FooterLinkItem(
            label: AppFooter.contactEmail,
            tooltip: 'Copy contact email',
            onTap: () => _copyEmail(context),
          ),
          if (!isWeb)
            _FooterLinkItem(
              label: AppFooter.webAppHost,
              tooltip: 'Copy web app link for laptops',
              onTap: () => _copyWebAppUrl(context),
            ),
          if (isWeb)
            _FooterLinkItem(
              label: 'Android App',
              tooltip: 'Get LPU Notes on Google Play',
              onTap: () => openPlayStoreLink(
                context,
                client: widget.pwaClient,
              ),
            ),
          if (installKind == AppInstallActionKind.installPwa)
            _FooterLinkItem(
              label: 'Install Web App',
              tooltip: 'Add LPU Notes to this device',
              onTap: () => performInstallAction(
                context,
                AppInstallActionKind.installPwa,
                client: widget.pwaClient,
              ),
            ),
          if (installKind == AppInstallActionKind.iosHomeScreenGuide)
            _FooterLinkItem(
              label: 'Add to Home Screen',
              tooltip: 'How to install on iPhone or iPad',
              onTap: () => performInstallAction(
                context,
                AppInstallActionKind.iosHomeScreenGuide,
                client: widget.pwaClient,
              ),
            ),
        ],
      ),
    ];

    final linksGrid = contentWidth >= 540
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < linkGroups.length; i++) ...[
                if (i > 0) const SizedBox(width: 24),
                Expanded(child: linkGroups[i]),
              ],
            ],
          )
        : Wrap(
            spacing: 28,
            runSpacing: 20,
            children: linkGroups
                .map(
                  (group) => SizedBox(
                    width: ((contentWidth - hPad * 2 - 28) / 2)
                        .clamp(120.0, 260.0),
                    child: group,
                  ),
                )
                .toList(),
          );

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: bgColor,
        border: Border(
          top: BorderSide(color: dividerColor),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1080),
              child: Padding(
                padding: EdgeInsets.fromLTRB(hPad, topPad, hPad, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (isDesktop)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 5, child: inviteSection),
                          const SizedBox(width: 36),
                          Expanded(flex: 7, child: linksGrid),
                        ],
                      )
                    else ...[
                      inviteSection,
                      const SizedBox(height: 36),
                      linksGrid,
                    ],
                    SizedBox(height: isDesktop ? 52 : 36),
                    Divider(height: 1, color: dividerColor),
                    const SizedBox(height: 18),
                    Wrap(
                      spacing: 16,
                      runSpacing: 8,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Wrap(
                          spacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              '© 2026',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: mutedColor,
                              ),
                            ),
                            _UnderlinedInlineLink(
                              label: 'LPU Notes',
                              color: headingColor,
                              underlineColor: underlineColor,
                              onTap: () => context.go('/about'),
                            ),
                            Text(
                              '· Independent student project for LPU.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: mutedColor,
                              ),
                            ),
                          ],
                        ),
                        Text(
                          'Made for Vertos, by Vertos.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: mutedColor,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),
          // Decorative oversized watermark showing the top 75% and clipping
          // the bottom 25% against the footer edge.
          ExcludeSemantics(
            child: IgnorePointer(
              child: ClipRect(
                child: Align(
                  alignment: Alignment.topCenter,
                  heightFactor: 0.75,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.topCenter,
                      child: Text(
                        'LPU NOTES',
                        maxLines: 1,
                        softWrap: false,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontFamilyFallback: const [
                            'Segoe UI',
                            'Roboto',
                            'sans-serif',
                          ],
                          fontSize: watermarkFontSize,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -watermarkFontSize * 0.045,
                          height: 0.84,
                          color: watermarkColor,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FooterLinkItem {
  const _FooterLinkItem({
    required this.label,
    required this.onTap,
    this.tooltip,
  });

  final String label;
  final VoidCallback onTap;
  final String? tooltip;
}

class _FooterLinkColumn extends StatelessWidget {
  const _FooterLinkColumn({
    required this.title,
    required this.headingColor,
    required this.mutedColor,
    required this.links,
  });

  final String title;
  final Color headingColor;
  final Color mutedColor;
  final List<_FooterLinkItem> links;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(
              color: headingColor,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: 6),
        for (final link in links)
          _FooterNavButton(
            item: link,
            color: mutedColor,
            hoverColor: headingColor,
          ),
      ],
    );
  }
}

class _FooterNavButton extends StatefulWidget {
  const _FooterNavButton({
    required this.item,
    required this.color,
    required this.hoverColor,
  });

  final _FooterLinkItem item;
  final Color color;
  final Color hoverColor;

  @override
  State<_FooterNavButton> createState() => _FooterNavButtonState();
}

class _FooterNavButtonState extends State<_FooterNavButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final button = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: widget.item.onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(
                widget.item.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: _hovered ? widget.hoverColor : widget.color,
                  fontWeight: _hovered ? FontWeight.w500 : FontWeight.w400,
                ),
              ),
            ),
          ),
        ),
      ),
    );

    if (widget.item.tooltip != null) {
      return Tooltip(message: widget.item.tooltip!, child: button);
    }
    return button;
  }
}

class _UnderlinedFooterAction extends StatelessWidget {
  const _UnderlinedFooterAction({
    required this.label,
    required this.color,
    required this.underlineColor,
    required this.onTap,
  });

  final String label;
  final Color color;
  final Color underlineColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Align(
          alignment: Alignment.centerLeft,
          widthFactor: 1,
          child: Container(
            padding: const EdgeInsets.only(bottom: 4),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(color: underlineColor, width: 2),
              ),
            ),
            child: Text(
              label,
              style: theme.textTheme.titleSmall?.copyWith(
                color: color,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _UnderlinedInlineLink extends StatelessWidget {
  const _UnderlinedInlineLink({
    required this.label,
    required this.color,
    required this.underlineColor,
    required this.onTap,
  });

  final String label;
  final Color color;
  final Color underlineColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(4),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
        child: Center(
          widthFactor: 1,
          child: Container(
            padding: const EdgeInsets.only(bottom: 2),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(color: underlineColor, width: 2),
              ),
            ),
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: color,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
