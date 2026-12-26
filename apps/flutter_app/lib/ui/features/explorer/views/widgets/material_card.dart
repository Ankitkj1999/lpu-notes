import 'package:flutter/material.dart';

import 'package:lpu_notes/domain/models/material_item.dart';
import 'package:lpu_notes/ui/core/widgets/interactive_card.dart';

class MaterialCard extends StatelessWidget {
  const MaterialCard({
    super.key,
    required this.item,
    required this.isCachedOffline,
    required this.onOpen,
    required this.onUpvote,
    this.onMoveFolder,
  });

  final MaterialItem item;
  final bool isCachedOffline;
  final VoidCallback onOpen;
  final VoidCallback onUpvote;
  final VoidCallback? onMoveFolder;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = _accentForFormat(item.format, theme.colorScheme.primary);

    return InteractiveCard(
      accentColor: accent,
      onTap: onOpen,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isCompact = constraints.maxWidth < 430;
          final iconSize = isCompact ? 38.0 : 44.0;
          final hGap = isCompact ? 10.0 : 14.0;
          final pad = isCompact ? 13.0 : 16.0;

          final upvoteWidget = isCompact
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton.outlined(
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints(
                        minWidth: 40,
                        minHeight: 40,
                      ),
                      onPressed: onUpvote,
                      icon: const Icon(Icons.arrow_upward_rounded, size: 17),
                      tooltip: 'Helpful',
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${item.upvotes}',
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (onMoveFolder != null) ...[
                      const SizedBox(width: 4),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: onMoveFolder,
                        icon: const Icon(Icons.drive_file_move_outlined, size: 17),
                        tooltip: 'Assign Folder / Unit',
                      ),
                    ],
                  ],
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton.outlined(
                      onPressed: onUpvote,
                      icon: const Icon(Icons.arrow_upward_rounded, size: 18),
                      tooltip: 'Helpful',
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${item.upvotes}',
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (onMoveFolder != null)
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: onMoveFolder,
                        icon: const Icon(Icons.drive_file_move_outlined, size: 18),
                        tooltip: 'Assign Folder / Unit',
                      ),
                  ],
                );

          return Padding(
            padding: EdgeInsets.all(pad),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: iconSize,
                  height: iconSize,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    _iconForItem(item),
                    color: accent,
                    size: isCompact ? 20 : 22,
                  ),
                ),
                SizedBox(width: hGap),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _Badge(label: item.type.label),
                          _Badge(
                            label: item.formatBadgeLabel,
                            isMono: true,
                            color: accent,
                          ),
                          if (item.term != null && item.term!.isNotEmpty)
                            _Badge(label: item.term!),
                          if (isCachedOffline)
                            _Badge(
                              label: 'Offline Ready',
                              color: theme.brightness == Brightness.dark
                                  ? const Color(0xFF4ADE80)
                                  : Colors.green.shade700,
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        item.title,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (item.description != null &&
                          item.description!.trim().isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          item.description!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 12,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  item.uploaderName,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                              if (item.uploaderIsLpuVerified) ...[
                                const SizedBox(width: 4),
                                Icon(
                                  Icons.verified_rounded,
                                  size: 14,
                                  color: theme.colorScheme.primary,
                                ),
                              ],
                            ],
                          ),
                          Text(
                            item.format == MaterialFormat.pdf &&
                                    item.pageCount > 0
                                ? '${item.pageCount} pages · ${item.formattedSize}'
                                : item.formattedSize,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          Text(
                            item.isInlineViewable
                                ? 'View / Download'
                                : 'Download',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      if (isCompact) ...[
                        const SizedBox(height: 10),
                        upvoteWidget,
                      ],
                    ],
                  ),
                ),
                if (!isCompact) ...[
                  const SizedBox(width: 10),
                  upvoteWidget,
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Color _accentForFormat(MaterialFormat format, Color primary) {
    return switch (format) {
      MaterialFormat.pdf => primary,
      MaterialFormat.image => const Color(0xFF0891B2),
      MaterialFormat.office => const Color(0xFF4F46E5),
      MaterialFormat.text => const Color(0xFF059669),
    };
  }

  IconData _iconForItem(MaterialItem item) {
    if (item.format == MaterialFormat.image) return Icons.image_outlined;
    if (item.format == MaterialFormat.office) {
      return item.fileExt.startsWith('ppt')
          ? Icons.slideshow_outlined
          : Icons.article_outlined;
    }
    if (item.format == MaterialFormat.text) return Icons.notes_rounded;
    return switch (item.type) {
      StudyMaterialType.syllabus => Icons.menu_book_outlined,
      StudyMaterialType.notes => Icons.description_outlined,
      StudyMaterialType.ppt => Icons.slideshow_outlined,
      StudyMaterialType.pyq => Icons.quiz_outlined,
      StudyMaterialType.lab => Icons.science_outlined,
      StudyMaterialType.cheatsheet => Icons.bolt_outlined,
    };
  }
}

class _Badge extends StatelessWidget {
  const _Badge({
    required this.label,
    this.isMono = false,
    this.color,
  });

  final String label;
  final bool isMono;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fg = color ?? theme.colorScheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: fg.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          color: fg,
          fontWeight: FontWeight.w700,
          fontFamily: isMono ? 'monospace' : null,
        ),
      ),
    );
  }
}
