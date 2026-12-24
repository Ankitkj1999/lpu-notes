import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:lpu_notes/domain/models/app_announcement.dart';
import 'package:lpu_notes/ui/core/widgets/app_dependencies.dart';

IconData iconForAnnouncementKind(AnnouncementKind kind) {
  return switch (kind) {
    AnnouncementKind.materials => Icons.library_add_check_outlined,
    AnnouncementKind.update => Icons.new_releases_outlined,
    AnnouncementKind.feedback => Icons.rate_review_outlined,
    AnnouncementKind.info => Icons.campaign_outlined,
  };
}

class AnnouncementBanner extends StatelessWidget {
  const AnnouncementBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final deps = AppScope.of(context);
    final repo = deps.announcementRepository;
    final theme = Theme.of(context);

    return ListenableBuilder(
      listenable: repo,
      builder: (context, _) {
        final item = repo.latestUnread;
        if (item == null) return const SizedBox.shrink();

        final unreadTotal = repo.unreadCount;
        final isDark = theme.brightness == Brightness.dark;
        final bg = isDark
            ? theme.colorScheme.primaryContainer.withValues(alpha: 0.28)
            : theme.colorScheme.primaryContainer.withValues(alpha: 0.45);

        return Material(
          color: bg,
          child: Container(
            width: double.infinity,
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(color: theme.colorScheme.outlineVariant),
              ),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1020),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Icon(
                      iconForAnnouncementKind(item.kind),
                      size: 20,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  item.title,
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              if (unreadTotal > 1) ...[
                                const SizedBox(width: 8),
                                Text(
                                  '+${unreadTotal - 1} more',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.primary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            item.body,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    if (item.hasAction) ...[
                      const SizedBox(width: 8),
                      TextButton(
                        onPressed: () {
                          final route = item.actionRoute!;
                          repo.dismiss(item.id);
                          if (route.startsWith('/')) {
                            context.go(route);
                          }
                        },
                        child: Text(item.actionLabel!),
                      ),
                    ],
                    IconButton(
                      tooltip: 'Dismiss notification',
                      onPressed: () => repo.dismiss(item.id),
                      icon: const Icon(Icons.close_rounded, size: 18),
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
          onPressed: () => _showNotificationsSheet(context),
          icon: Badge(
            isLabelVisible: unread > 0,
            label: Text('$unread'),
            backgroundColor: theme.colorScheme.primary,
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

  Future<void> _showNotificationsSheet(BuildContext context) async {
    final deps = AppScope.of(context);
    final repo = deps.announcementRepository;

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) {
        return ListenableBuilder(
          listenable: repo,
          builder: (sheetContext, _) {
            final items = repo.activeAnnouncements;
            final theme = Theme.of(sheetContext);

            return SafeArea(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 480),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Text(
                            'Notifications',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const Spacer(),
                          if (repo.unreadCount > 0)
                            TextButton(
                              onPressed: repo.dismissAll,
                              child: const Text('Mark all read'),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (items.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 28),
                          child: Center(
                            child: Text(
                              'No announcements right now.',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        )
                      else
                        Flexible(
                          child: ListView.separated(
                            shrinkWrap: true,
                            itemCount: items.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 8),
                            itemBuilder: (_, index) {
                              final item = items[index];
                              final unread = !repo.isDismissed(item.id);
                              return Card(
                                color: unread
                                    ? theme.colorScheme.primaryContainer
                                        .withValues(alpha: 0.25)
                                    : theme.colorScheme.surfaceContainerLow,
                                child: ListTile(
                                  leading: Icon(
                                    iconForAnnouncementKind(item.kind),
                                    color: unread
                                        ? theme.colorScheme.primary
                                        : theme.colorScheme.onSurfaceVariant,
                                  ),
                                  title: Text(
                                    item.title,
                                    style: TextStyle(
                                      fontWeight: unread
                                          ? FontWeight.w800
                                          : FontWeight.w600,
                                    ),
                                  ),
                                  subtitle: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const SizedBox(height: 2),
                                      Text(item.body),
                                      if (item.hasAction) ...[
                                        const SizedBox(height: 6),
                                        TextButton(
                                          style: TextButton.styleFrom(
                                            padding: EdgeInsets.zero,
                                            minimumSize: const Size(0, 32),
                                            tapTargetSize: MaterialTapTargetSize
                                                .shrinkWrap,
                                          ),
                                          onPressed: () {
                                            final route = item.actionRoute!;
                                            repo.dismiss(item.id);
                                            Navigator.of(sheetContext).pop();
                                            if (route.startsWith('/')) {
                                              context.go(route);
                                            }
                                          },
                                          child: Text(item.actionLabel!),
                                        ),
                                      ],
                                    ],
                                  ),
                                  trailing: unread
                                      ? IconButton(
                                          tooltip: 'Mark as read',
                                          icon: const Icon(
                                            Icons.check_rounded,
                                            size: 18,
                                          ),
                                          onPressed: () =>
                                              repo.dismiss(item.id),
                                        )
                                      : null,
                                ),
                              );
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
