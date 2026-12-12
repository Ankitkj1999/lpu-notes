import 'package:flutter/material.dart';

import 'package:lpu_notes/ui/domain/models/material_item.dart';

class MaterialCard extends StatelessWidget {
  const MaterialCard({
    super.key,
    required this.item,
    required this.isCachedOffline,
    required this.onOpen,
    required this.onUpvote,
  });

  final MaterialItem item;
  final bool isCachedOffline;
  final VoidCallback onOpen;
  final VoidCallback onUpvote;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  _iconForType(item.type),
                  color: theme.colorScheme.primary,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _Badge(label: item.type.label),
                        if (item.courseCode != null)
                          _Badge(
                            label: item.courseCode!,
                            isMono: true,
                          ),
                        if (isCachedOffline)
                          _Badge(
                            label: 'Cached Offline',
                            color: Colors.green.shade700,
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
                            Text(
                              item.uploaderName,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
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
                          '${item.pageCount} pages · ${item.formattedSize}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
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
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  IconData _iconForType(StudyMaterialType type) {
    return switch (type) {
      StudyMaterialType.notes => Icons.description_outlined,
      StudyMaterialType.ppt => Icons.slideshow_outlined,
      StudyMaterialType.pyq => Icons.quiz_outlined,
      StudyMaterialType.lab => Icons.science_outlined,
      StudyMaterialType.syllabus => Icons.menu_book_outlined,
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
