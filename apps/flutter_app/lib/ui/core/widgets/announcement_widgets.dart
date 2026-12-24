import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:lpu_notes/data/repositories/announcement_repository.dart';
import 'package:lpu_notes/domain/models/app_announcement.dart';
import 'package:lpu_notes/ui/core/widgets/app_dependencies.dart';

const double _desktopBreakpoint = 760;

IconData iconForAnnouncementKind(AnnouncementKind kind) {
  return switch (kind) {
    AnnouncementKind.materials => Icons.library_add_check_outlined,
    AnnouncementKind.update => Icons.new_releases_outlined,
    AnnouncementKind.feedback => Icons.rate_review_outlined,
    AnnouncementKind.info => Icons.campaign_outlined,
  };
}

String _formatRelativeTime(DateTime? timestamp) {
  if (timestamp == null) return '';
  final now = DateTime.now();
  final diff = now.difference(timestamp);
  if (diff.isNegative || diff.inMinutes < 1) return 'Just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  if (diff.inDays < 7) return '${diff.inDays}d ago';
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final month = months[timestamp.month - 1];
  return '$month ${timestamp.day}';
}

class AnnouncementBanner extends StatelessWidget {
  const AnnouncementBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final deps = AppScope.of(context);
    final repo = deps.announcementRepository;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return ListenableBuilder(
      listenable: repo,
      builder: (context, _) {
        final item = repo.latestUnread;
        if (item == null) return const SizedBox.shrink();

        final unreadTotal = repo.unreadCount;
        final barBg = isDark
            ? const Color(0xFF141414)
            : scheme.surfaceContainerLow;
        final isCompact = MediaQuery.sizeOf(context).width < 560;

        return Material(
          color: barBg,
          child: Container(
            width: double.infinity,
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(color: scheme.outlineVariant),
              ),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1080),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        iconForAnnouncementKind(item.kind),
                        size: 16,
                        color: scheme.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 2,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                item.title,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  color: scheme.onSurface,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.15,
                                  height: 1.25,
                                ),
                              ),
                              if (unreadTotal > 1)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 1.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: scheme.primaryContainer,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    '+${unreadTotal - 1} more',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: scheme.onPrimaryContainer,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      height: 1.2,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            item.body,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                              fontSize: 12.5,
                              height: 1.4,
                            ),
                            maxLines: isCompact ? 2 : 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    if (item.hasAction && !isCompact) ...[
                      const SizedBox(width: 12),
                      _InlineActionLink(
                        label: item.actionLabel!,
                        onTap: () {
                          final route = item.actionRoute!;
                          repo.dismiss(item.id);
                          if (route.startsWith('/')) {
                            context.go(route);
                          }
                        },
                      ),
                    ],
                    const SizedBox(width: 4),
                    IconButton(
                      tooltip: 'Dismiss notification',
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      onPressed: () => repo.dismiss(item.id),
                      icon: Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class NotificationsBellButton extends StatelessWidget {
  const NotificationsBellButton({super.key});

  @override
  Widget build(BuildContext context) {
    final deps = AppScope.of(context);
    final repo = deps.announcementRepository;
    final theme = Theme.of(context);

    return ListenableBuilder(
      listenable: repo,
      builder: (context, _) {
        final unread = repo.unreadCount;
        return IconButton(
          tooltip: unread > 0
              ? 'Notifications ($unread unread)'
              : 'Notifications',
          onPressed: () => _openNotificationsPanel(context),
          icon: Badge(
            isLabelVisible: unread > 0,
            label: Text('$unread'),
            backgroundColor: theme.colorScheme.primary,
            textColor: theme.colorScheme.onPrimary,
            child: Icon(
              unread > 0
                  ? Icons.notifications_active_outlined
                  : Icons.notifications_outlined,
            ),
          ),
        );
      },
    );
  }

  Future<void> _openNotificationsPanel(BuildContext context) async {
    final deps = AppScope.of(context);
    final repo = deps.announcementRepository;
    final router = GoRouter.maybeOf(context);
    final width = MediaQuery.sizeOf(context).width;
    final isDesktop = width >= _desktopBreakpoint;

    void handleAction(BuildContext panelContext, AppAnnouncement item) {
      final route = item.actionRoute;
      repo.dismiss(item.id);
      Navigator.of(panelContext).pop();
      if (route != null && route.startsWith('/') && router != null) {
        router.go(route);
      }
    }

    if (isDesktop) {
      final panelWidth = (width * 0.92).clamp(320.0, 420.0);
      await showGeneralDialog<void>(
        context: context,
        barrierDismissible: true,
        barrierLabel: 'Close notifications',
        barrierColor: Colors.black.withValues(alpha: 0.45),
        transitionDuration: const Duration(milliseconds: 220),
        pageBuilder: (dialogContext, _, _) {
          final theme = Theme.of(dialogContext);
          final isDark = theme.brightness == Brightness.dark;
          final panelBg = isDark
              ? const Color(0xFF111111)
              : const Color(0xFFF8FAFC);

          return Align(
            alignment: Alignment.centerRight,
            child: Material(
              color: panelBg,
              elevation: 0,
              child: Container(
                key: const Key('notifications_sidebar_panel'),
                width: panelWidth,
                height: double.infinity,
                decoration: BoxDecoration(
                  color: panelBg,
                  border: Border(
                    left: BorderSide(color: theme.colorScheme.outlineVariant),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(
                        alpha: isDark ? 0.45 : 0.14,
                      ),
                      blurRadius: 28,
                      offset: const Offset(-6, 0),
                    ),
                  ],
                ),
                child: SafeArea(
                  left: false,
                  child: _NotificationsPanelContent(
                    repo: repo,
                    showCloseButton: true,
                    onClose: () => Navigator.of(dialogContext).pop(),
                    onAction: (item) => handleAction(dialogContext, item),
                  ),
                ),
              ),
            ),
          );
        },
        transitionBuilder: (_, animation, _, child) {
          final offset = animation.drive(
            Tween<Offset>(
              begin: const Offset(1, 0),
              end: Offset.zero,
            ).chain(CurveTween(curve: Curves.easeOutCubic)),
          );
          final opacity = animation.drive(
            CurveTween(curve: Curves.easeOutCubic),
          );
          return SlideTransition(
            position: offset,
            child: FadeTransition(
              opacity: opacity,
              child: child,
            ),
          );
        },
      );
      return;
    }

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFF111111)
          : const Color(0xFFF8FAFC),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        final maxHeight = MediaQuery.sizeOf(sheetContext).height * 0.78;
        return SafeArea(
          top: false,
          child: ConstrainedBox(
            key: const Key('notifications_bottom_sheet'),
            constraints: BoxConstraints(maxHeight: maxHeight),
            child: _NotificationsPanelContent(
              repo: repo,
              showCloseButton: false,
              shrinkWrap: true,
              onClose: () => Navigator.of(sheetContext).pop(),
              onAction: (item) => handleAction(sheetContext, item),
            ),
          ),
        );
      },
    );
  }
}

class _NotificationsPanelContent extends StatelessWidget {
  const _NotificationsPanelContent({
    required this.repo,
    required this.showCloseButton,
    required this.onClose,
    required this.onAction,
    this.shrinkWrap = false,
  });

  final AnnouncementRepository repo;
  final bool showCloseButton;
  final VoidCallback onClose;
  final void Function(AppAnnouncement item) onAction;
  final bool shrinkWrap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return ListenableBuilder(
      listenable: repo,
      builder: (context, _) {
        final items = repo.activeAnnouncements;
        final unreadCount = repo.unreadCount;

        final listView = items.isEmpty
            ? Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 48,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerLowest,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: scheme.outlineVariant),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        Icons.notifications_none_rounded,
                        size: 24,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'All caught up',
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: scheme.onSurface,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'New materials, updates, and notices will appear here.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontSize: 13.5,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              )
            : ListView.separated(
                shrinkWrap: shrinkWrap,
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                itemCount: items.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (_, index) {
                  final item = items[index];
                  final unread = !repo.isDismissed(item.id);
                  return _AnnouncementCard(
                    item: item,
                    unread: unread,
                    onMarkRead: () => repo.dismiss(item.id),
                    onAction: () => onAction(item),
                  );
                },
              );

        return Column(
          mainAxisSize: shrinkWrap ? MainAxisSize.min : MainAxisSize.max,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                showCloseButton ? 14 : 4,
                showCloseButton ? 10 : 12,
                12,
              ),
              child: Row(
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      'Notifications',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: scheme.onSurface,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ),
                  if (unreadCount > 0) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '$unreadCount new',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onPrimaryContainer,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                  const Spacer(),
                  if (unreadCount > 0)
                    TextButton(
                      onPressed: repo.dismissAll,
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 40),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        textStyle: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      child: const Text('Mark all read'),
                    ),
                  if (showCloseButton)
                    IconButton(
                      tooltip: 'Close notifications',
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      onPressed: onClose,
                      icon: Icon(
                        Icons.close_rounded,
                        size: 20,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
            Divider(height: 1, color: scheme.outlineVariant),
            if (shrinkWrap)
              Flexible(child: listView)
            else
              Expanded(child: listView),
          ],
        );
      },
    );
  }
}

class _AnnouncementCard extends StatelessWidget {
  const _AnnouncementCard({
    required this.item,
    required this.unread,
    required this.onMarkRead,
    required this.onAction,
  });

  final AppAnnouncement item;
  final bool unread;
  final VoidCallback onMarkRead;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final relativeTime = _formatRelativeTime(item.createdAt);

    final cardColor = unread
        ? (isDark ? const Color(0xFF171717) : scheme.surfaceContainerLowest)
        : (isDark ? const Color(0xFF141414) : scheme.surfaceContainerLow);
    final borderColor = unread
        ? scheme.primary.withValues(alpha: isDark ? 0.38 : 0.3)
        : scheme.outlineVariant;

    return Container(
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: unread
                      ? scheme.primaryContainer
                      : scheme.surfaceContainer,
                  borderRadius: BorderRadius.circular(7),
                ),
                alignment: Alignment.center,
                child: Icon(
                  iconForAnnouncementKind(item.kind),
                  size: 15,
                  color: unread
                      ? scheme.onPrimaryContainer
                      : scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 9),
              Text(
                item.kind.label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: unread
                      ? scheme.primary
                      : scheme.onSurfaceVariant,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.1,
                ),
              ),
              if (unread) ...[
                const SizedBox(width: 6),
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: scheme.primary,
                    shape: BoxShape.circle,
                  ),
                ),
              ],
              if (relativeTime.isNotEmpty) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '· $relativeTime',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontSize: 11.5,
                    ),
                  ),
                ),
              ] else
                const Spacer(),
              if (unread)
                IconButton(
                  tooltip: 'Mark as read',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 36,
                    minHeight: 36,
                  ),
                  iconSize: 16,
                  onPressed: onMarkRead,
                  icon: Icon(
                    Icons.check_rounded,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            item.title,
            style: theme.textTheme.titleSmall?.copyWith(
              color: scheme.onSurface,
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.2,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            item.body,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
              fontSize: 13.5,
              height: 1.5,
            ),
          ),
          if (item.hasAction) ...[
            const SizedBox(height: 8),
            _InlineActionLink(
              label: item.actionLabel!,
              onTap: onAction,
            ),
          ],
        ],
      ),
    );
  }
}

class _InlineActionLink extends StatefulWidget {
  const _InlineActionLink({
    required this.label,
    required this.onTap,
  });

  final String label;
  final VoidCallback onTap;

  @override
  State<_InlineActionLink> createState() => _InlineActionLinkState();
}

class _InlineActionLinkState extends State<_InlineActionLink> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final color = scheme.primary;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: widget.onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 36),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widget.label,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: color,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    decoration: _hovered
                        ? TextDecoration.underline
                        : TextDecoration.none,
                    decorationColor: color,
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  Icons.arrow_forward_rounded,
                  size: 14,
                  color: color,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
