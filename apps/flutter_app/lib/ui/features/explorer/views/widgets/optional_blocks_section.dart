import 'package:flutter/material.dart';

import 'package:lpu_notes/domain/models/academic_node.dart';

/// Conditionally renders optional blocks (Notice, Info, Syllabus) ONLY when
/// populated on the node. Missing blocks are omitted instead of cluttering UI.
class OptionalBlocksSection extends StatelessWidget {
  const OptionalBlocksSection({
    super.key,
    required this.node,
    this.onContributeSyllabus,
  });

  final AcademicNode node;
  final VoidCallback? onContributeSyllabus;

  @override
  Widget build(BuildContext context) {
    final blocks = node.blocks;
    final hasNotice = blocks.notice?.hasContent ?? false;
    final hasInfo = blocks.info?.hasContent ?? false;
    final hasSyllabus = blocks.syllabus?.hasContent ?? false;

    final showContributeSyllabus =
        node.kind == AcademicNodeKind.course && !hasSyllabus;

    if (!hasNotice && !hasInfo && !hasSyllabus && !showContributeSyllabus) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hasInfo) ...[
          _InfoCard(info: blocks.info!),
          const SizedBox(height: 12),
        ],
        if (hasNotice) ...[
          _NoticeCard(notice: blocks.notice!),
          const SizedBox(height: 12),
        ],
        if (hasSyllabus) ...[
          _SyllabusAccordion(syllabus: blocks.syllabus!),
          const SizedBox(height: 12),
        ] else if (showContributeSyllabus && onContributeSyllabus != null) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: ActionChip(
              avatar: Icon(
                Icons.menu_book_outlined,
                size: 16,
                color: theme.colorScheme.primary,
              ),
              label: const Text('Syllabus not added yet · Contribute Syllabus'),
              onPressed: onContributeSyllabus,
            ),
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.info});
  final NodeInfoBlock info;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      color: theme.colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (info.degreeLevel != null)
              _MetaPill(icon: Icons.school_outlined, label: info.degreeLevel!),
            if (info.duration != null)
              _MetaPill(icon: Icons.schedule_outlined, label: info.duration!),
            if (info.credits != null)
              _MetaPill(
                icon: Icons.star_outline_rounded,
                label: '${info.credits} Credits',
              ),
            if (info.category != null)
              _MetaPill(icon: Icons.label_outline, label: info.category!),
            if (info.summary != null && info.summary!.isNotEmpty)
              Text(
                info.summary!,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _MetaPill extends StatelessWidget {
  const _MetaPill({required this.icon, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: theme.colorScheme.primary),
          const SizedBox(width: 6),
          Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _NoticeCard extends StatelessWidget {
  const _NoticeCard({required this.notice});
  final NoticeBlock notice;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      color: theme.colorScheme.primaryContainer.withValues(alpha: 0.35),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.lightbulb_outline, color: theme.colorScheme.primary),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (notice.title.isNotEmpty)
                    Text(
                      notice.title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  if (notice.body.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(notice.body, style: theme.textTheme.bodyMedium),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SyllabusAccordion extends StatelessWidget {
  const _SyllabusAccordion({required this.syllabus});
  final SyllabusBlock syllabus;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: ExpansionTile(
        shape: const Border(),
        collapsedShape: const Border(),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        expandedAlignment: Alignment.centerLeft,
        leading: Icon(
          Icons.menu_book_rounded,
          color: theme.colorScheme.primary,
        ),
        title: const Text(
          'Course Syllabus',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          '${syllabus.units.length} units'
          '${syllabus.version != null ? ' · ${syllabus.version}' : ''}',
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: syllabus.units.map((unit) {
          return SizedBox(
            width: double.infinity,
            child: Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Unit ${unit.unit}: ${unit.title}',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (unit.topics.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: unit.topics
                          .map(
                            (topic) => Chip(
                              label: Text(topic),
                              visualDensity: VisualDensity.compact,
                            ),
                          )
                          .toList(),
                    ),
                  ],
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}
