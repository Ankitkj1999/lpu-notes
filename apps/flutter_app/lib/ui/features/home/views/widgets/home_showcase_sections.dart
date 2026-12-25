import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import 'package:lpu_notes/config/app_config.dart';
import 'package:lpu_notes/data/services/pwa_install_service.dart';
import 'package:lpu_notes/ui/core/widgets/app_footer.dart';
import 'package:lpu_notes/ui/core/widgets/get_app_button.dart';

/// Curated editorial banner promoting offline install (on Web) or laptop web
/// access (inside the native Android app or installed standalone PWA), paired
/// with a responsive 4-column feature strip.
class HomeInstallShowcaseCard extends StatefulWidget {
  const HomeInstallShowcaseCard({
    super.key,
    this.pwaClient = const PlatformPwaInstallClient(),
  });

  final PwaInstallClient pwaClient;

  @override
  State<HomeInstallShowcaseCard> createState() =>
      _HomeInstallShowcaseCardState();
}

class _HomeInstallShowcaseCardState extends State<HomeInstallShowcaseCard> {
  void Function()? _unsubscribe;

  @override
  void initState() {
    super.initState();
    _unsubscribe = widget.pwaClient.subscribe(_onBridgeChange);
  }

  @override
  void didUpdateWidget(covariant HomeInstallShowcaseCard oldWidget) {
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

  Future<void> _copyWebAppLink(BuildContext context) async {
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
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final surfaceBg =
        isDark ? const Color(0xFF141414) : scheme.surfaceContainerLowest;
    final headingColor =
        isDark ? const Color(0xFFFAFAFA) : const Color(0xFF020617);
    final mutedColor = scheme.onSurfaceVariant;

    final installKind = resolveInstallAction(
      isWeb: widget.pwaClient.isWeb,
      isStandalone: widget.pwaClient.isStandalone,
      platform: widget.pwaClient.platform,
      canPromptInstall: widget.pwaClient.canInstall,
    );
    final canInstall = installKind != AppInstallActionKind.none;
    final installMeta = installActionMeta(installKind);

    final ctaLabel = switch (installKind) {
      AppInstallActionKind.installPwa => 'Install app',
      AppInstallActionKind.playStore => 'Get Android app',
      AppInstallActionKind.iosHomeScreenGuide => 'Add to Home Screen',
      AppInstallActionKind.none => 'Copy web link',
    };

    const highlights = <({String title, String body})>[
      (
        title: 'Read without internet',
        body:
            'Save course PDFs locally with AES-256-GCM encryption and read when hostel Wi-Fi drops.',
      ),
      (
        title: 'Dark-mode PDF reader',
        body:
            'Built-in pdfrx viewer with smart color inversion for comfortable late-night revision.',
      ),
      (
        title: 'Instant course search',
        body:
            'Press Ctrl K or ⌘K on desktop to jump straight to any subject code in seconds.',
      ),
      (
        title: 'Synced across devices',
        body:
            'Save your semester subjects once and keep them ready on both phone and laptop.',
      ),
    ];

    return Container(
      decoration: BoxDecoration(
        color: surfaceBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth;
          final isDesktop = w >= 740;
          final isTablet = w >= 480 && w < 860;
          final isFourCol = w >= 860;
          final pad = w < 520 ? 20.0 : 32.0;

          final brandMark = Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: scheme.primary,
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: Text(
              'LN',
              style: TextStyle(
                color: scheme.onPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.4,
              ),
            ),
          );

          final headlineBlock = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(
                  canInstall
                      ? 'Install LPU Notes and study offline'
                      : 'Study on your laptop too',
                  style: (isDesktop
                          ? theme.textTheme.headlineSmall
                          : theme.textTheme.titleLarge)
                      ?.copyWith(
                    color: headingColor,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.6,
                    height: 1.15,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Text(
                  canInstall
                      ? 'Add it to your home screen or grab the Android app. Pin your subjects once and read syllabi, notes, and PYQs in a basement lab, on the bus, or anywhere the campus Wi-Fi gives up.'
                      : 'Open ${AppFooter.webAppHost} in any desktop browser for a full-screen study view. Your pinned courses stay synced with Google Sign-In.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: mutedColor,
                    height: 1.55,
                  ),
                ),
              ),
            ],
          );

          final ctaButton = canInstall
              ? FilledButton.icon(
                  onPressed: () => performInstallAction(
                    context,
                    installKind,
                    client: widget.pwaClient,
                  ),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(168, 48),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 12,
                    ),
                  ),
                  icon: Icon(installMeta.icon, size: 18),
                  label: Text(ctaLabel),
                )
              : FilledButton.icon(
                  onPressed: () => _copyWebAppLink(context),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(168, 48),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 12,
                    ),
                  ),
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  label: Text(ctaLabel),
                );

          final ctaBlock = Column(
            crossAxisAlignment: isDesktop
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.start,
            children: [
              ctaButton,
              const SizedBox(height: 8),
              Text(
                canInstall
                    ? 'Free · encrypted offline · takes seconds'
                    : 'Free · no ads · opens in any browser',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: mutedColor,
                  fontSize: 12,
                ),
              ),
            ],
          );

          Widget featureItem(({String title, String body}) item) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: headingColor,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.15,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  item.body,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: mutedColor,
                    fontSize: 13,
                    height: 1.5,
                  ),
                ),
              ],
            );
          }

          Widget featureStrip;
          if (isFourCol) {
            featureStrip = Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < highlights.length; i++) ...[
                  if (i > 0) const SizedBox(width: 24),
                  Expanded(child: featureItem(highlights[i])),
                ],
              ],
            );
          } else if (isTablet) {
            featureStrip = Column(
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: featureItem(highlights[0])),
                    const SizedBox(width: 24),
                    Expanded(child: featureItem(highlights[1])),
                  ],
                ),
                const SizedBox(height: 22),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: featureItem(highlights[2])),
                    const SizedBox(width: 24),
                    Expanded(child: featureItem(highlights[3])),
                  ],
                ),
              ],
            );
          } else {
            featureStrip = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < highlights.length; i++) ...[
                  if (i > 0) const SizedBox(height: 18),
                  featureItem(highlights[i]),
                ],
              ],
            );
          }

          return Padding(
            padding: EdgeInsets.all(pad),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (isDesktop)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      brandMark,
                      const SizedBox(width: 20),
                      Expanded(child: headlineBlock),
                      const SizedBox(width: 24),
                      ctaBlock,
                    ],
                  )
                else ...[
                  brandMark,
                  const SizedBox(height: 16),
                  headlineBlock,
                  const SizedBox(height: 20),
                  ctaBlock,
                ],
                SizedBox(height: isDesktop ? 32 : 26),
                Divider(height: 1, color: scheme.outlineVariant),
                SizedBox(height: isDesktop ? 26 : 22),
                featureStrip,
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Split editorial section highlighting the LPU Notes workflow with a live
/// preview card on the left and 4 clean clickable cards on the right.
class HomeFeatureShowcaseSection extends StatelessWidget {
  const HomeFeatureShowcaseSection({
    super.key,
    required this.courseCount,
    required this.savedCount,
    required this.cachedCount,
    required this.cachedBytes,
  });

  final int courseCount;
  final int savedCount;
  final int cachedCount;
  final int cachedBytes;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final headingColor =
        isDark ? const Color(0xFFFAFAFA) : const Color(0xFF020617);
    final mutedColor = scheme.onSurfaceVariant;

    const cards = <({
      String title,
      String description,
      String tags,
      String route,
    })>[
      (
        title: 'Structured catalog',
        description:
            'Browse LPU schools, programs, curriculum schemes, and semesters in one calm hierarchy.',
        tags: 'B.Tech, BCA, MCA, MBA',
        route: '/explore?view=curricula',
      ),
      (
        title: 'Syllabi, notes & PYQs',
        description:
            'Organized study PDFs per course code so you can focus on the units that matter for MTE & ETE.',
        tags: 'Handouts, slides, lab manuals, PYQs',
        route: '/explore',
      ),
      (
        title: 'Offline-first reader',
        description:
            'Pin PDFs once and keep reading smoothly without internet access or heavy data usage.',
        tags: 'AES-256 encrypted, dark-mode invert',
        route: '/library',
      ),
      (
        title: 'Community-curated',
        description:
            'Upload missing notes or request courses — every submission is reviewed before going live.',
        tags: 'Student uploads, zero ads',
        route: '/contribute',
      ),
    ];

    final previewCard = _LiveWorkspacePreviewCard(
      courseCount: courseCount,
      savedCount: savedCount,
      cachedCount: cachedCount,
      cachedBytes: cachedBytes,
    );

    final rightColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < cards.length; i++) ...[
          if (i > 0) const SizedBox(height: 14),
          _EditorialFeatureCard(
            title: cards[i].title,
            description: cards[i].description,
            tags: cards[i].tags,
            onTap: () => context.go(cards[i].route),
          ),
        ],
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth >= 820;

        final narrative = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(
                'Pin it once,\nstudy anywhere',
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
                'Every subject stays neatly organized: syllabus first, then lecture notes, slides, and PYQs — ready online or offline.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: mutedColor,
                  height: 1.55,
                ),
              ),
            ),
            const SizedBox(height: 14),
            _UnderlinedAccentLink(
              label: 'Explore the catalog',
              color: headingColor,
              underlineColor: scheme.primary,
              onTap: () => context.go('/explore'),
            ),
          ],
        );

        if (isDesktop) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 5,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      narrative,
                      const SizedBox(height: 64),
                      previewCard,
                    ],
                  ),
                ),
                const SizedBox(width: 40),
                Expanded(
                  flex: 7,
                  child: rightColumn,
                ),
              ],
            ),
          );
        }

        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              narrative,
              const SizedBox(height: 22),
              previewCard,
              const SizedBox(height: 20),
              rightColumn,
            ],
          ),
        );
      },
    );
  }
}

class _LiveWorkspacePreviewCard extends StatelessWidget {
  const _LiveWorkspacePreviewCard({
    required this.courseCount,
    required this.savedCount,
    required this.cachedCount,
    required this.cachedBytes,
  });

  final int courseCount;
  final int savedCount;
  final int cachedCount;
  final int cachedBytes;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final cardBg =
        isDark ? const Color(0xFF141414) : scheme.surfaceContainerLowest;
    final headingColor =
        isDark ? const Color(0xFFFAFAFA) : const Color(0xFF020617);
    final mutedColor = scheme.onSurfaceVariant;

    final hasCache = cachedCount > 0;
    const quotaMb = AppConfig.defaultCacheQuotaMb;
    final cachedMb = cachedBytes / (1024 * 1024);
    final mbText = cachedMb < 0.1
        ? '${(cachedBytes / 1024).toStringAsFixed(0)} KB'
        : '${cachedMb.toStringAsFixed(1)} MB';

    final topLabel = hasCache
        ? 'Offline library · $cachedCount ${cachedCount == 1 ? 'PDF' : 'PDFs'}'
        : 'Live catalog · $courseCount courses';
    final metricText = hasCache ? mbText : '$savedCount pinned';
    final cardTitle =
        hasCache ? 'Encrypted device cache' : 'Build your semester shelf';
    final progress = hasCache
        ? (cachedMb / quotaMb).clamp(0.04, 1.0)
        : (savedCount / 6).clamp(0.08, 1.0);
    final footLeft = hasCache
        ? '$quotaMb MB local quota'
        : 'Syllabi, notes, PPTs & PYQs';
    final footRight = hasCache ? 'AES-256-GCM' : 'Free · no ads';

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  topLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: mutedColor,
                    fontSize: 12,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                metricText,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: scheme.primary,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            cardTitle,
            style: theme.textTheme.titleSmall?.copyWith(
              color: headingColor,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 6,
              backgroundColor: scheme.surfaceContainer,
              color: scheme.primary,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  footLeft,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: mutedColor,
                    fontSize: 12,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                footRight,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: mutedColor,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _EditorialFeatureCard extends StatefulWidget {
  const _EditorialFeatureCard({
    required this.title,
    required this.description,
    required this.tags,
    required this.onTap,
  });

  final String title;
  final String description;
  final String tags;
  final VoidCallback onTap;

  @override
  State<_EditorialFeatureCard> createState() => _EditorialFeatureCardState();
}

class _EditorialFeatureCardState extends State<_EditorialFeatureCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final cardBg =
        isDark ? const Color(0xFF141414) : scheme.surfaceContainerLowest;
    final borderColor = _hovered
        ? scheme.primary.withValues(alpha: 0.45)
        : scheme.outlineVariant;
    final headingColor =
        isDark ? const Color(0xFFFAFAFA) : const Color(0xFF020617);
    final mutedColor = scheme.onSurfaceVariant;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Material(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderColor),
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 460;
                final titleWidget = Text(
                  widget.title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: headingColor,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                  ),
                );
                final bodyWidget = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.description,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: headingColor.withValues(alpha: 0.88),
                        fontSize: 13.5,
                        height: 1.48,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      widget.tags,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: mutedColor,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                );

                if (isWide) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 4, child: titleWidget),
                      const SizedBox(width: 20),
                      Expanded(flex: 7, child: bodyWidget),
                    ],
                  );
                }

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    titleWidget,
                    const SizedBox(height: 6),
                    bodyWidget,
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _UnderlinedAccentLink extends StatelessWidget {
  const _UnderlinedAccentLink({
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
