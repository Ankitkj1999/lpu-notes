import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:lpu_notes/domain/models/academic_node.dart';
import 'package:lpu_notes/ui/core/widgets/interactive_card.dart';
import 'package:lpu_notes/ui/core/widgets/responsive_bento_grid.dart';
import 'package:lpu_notes/ui/core/widgets/school_visuals.dart';

class ExploreHeroBanner extends StatelessWidget {
  const ExploreHeroBanner({
    super.key,
    required this.schoolCount,
    required this.programCount,
    required this.courseCount,
    required this.primaryFeaturedNode,
    required this.onQuickJump,
    required this.onContribute,
  });

  final int schoolCount;
  final int programCount;
  final int courseCount;
  final AcademicNode? primaryFeaturedNode;
  final void Function(String nodeId) onQuickJump;
  final VoidCallback onContribute;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? const [
                  Color(0xFF1A222D),
                  Color(0xFF151C24),
                  Color(0xFF231813),
                ]
              : const [
                  Color(0xFFFFF3E8),
                  Color(0xFFFFFAF5),
                  Color(0xFFF6F2EB),
                ],
        ),
        border: Border.all(
          color: theme.colorScheme.primary.withValues(alpha: isDark ? 0.28 : 0.22),
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 780;

          final leftCopy = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: theme.colorScheme.primary.withValues(alpha: 0.25),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.verified_rounded,
                      size: 14,
                      color: theme.colorScheme.onPrimaryContainer,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'COMMUNITY ACADEMIC HUB · LPU CAMPUS',
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onPrimaryContainer,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Semantics(
                header: true,
                child: Text(
                  'Notes, unit syllabi & PYQs — structured for your LPU stream.',
                  style: theme.textTheme.headlineMedium,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Skip scattered group links. Browse across schemes and semesters freely as a guest, '
                'pin compressed PDFs for offline exam prep, and contribute syllabus updates with peers.',
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 18),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  if (primaryFeaturedNode != null)
                    FilledButton.icon(
                      onPressed: () => onQuickJump(primaryFeaturedNode!.id),
                      icon: const Icon(Icons.menu_book_rounded, size: 18),
                      label: Text(
                        primaryFeaturedNode!.code != null
                            ? 'Preview ${primaryFeaturedNode!.code} Syllabus'
                            : 'Explore Featured Course',
                      ),
                    ),
                  OutlinedButton.icon(
                    onPressed: onContribute,
                    icon: const Icon(Icons.upload_file_rounded, size: 18),
                    label: const Text('Contribute Notes'),
                  ),
                  TextButton.icon(
                    onPressed: () => context.go('/about'),
                    icon: const Icon(Icons.info_outline_rounded, size: 18),
                    label: const Text('How It Works'),
                  ),
                ],
              ),
            ],
          );

          final rightStats = _HeroMetricsGrid(
            schoolCount: schoolCount,
            programCount: programCount,
            courseCount: courseCount,
          );

          if (!wide) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                leftCopy,
                const SizedBox(height: 20),
                rightStats,
              ],
            );
          }

          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(flex: 6, child: leftCopy),
              const SizedBox(width: 24),
              Expanded(flex: 4, child: rightStats),
            ],
          );
        },
      ),
    );
  }
}

class _HeroMetricsGrid extends StatelessWidget {
  const _HeroMetricsGrid({
    required this.schoolCount,
    required this.programCount,
    required this.courseCount,
  });

  final int schoolCount;
  final int programCount;
  final int courseCount;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _StatTile(
                  icon: Icons.account_balance_outlined,
                  value: '$schoolCount',
                  label: 'LPU Schools',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _StatTile(
                  icon: Icons.school_outlined,
                  value: '$programCount+',
                  label: 'Indexed Streams',
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Expanded(
                child: _StatTile(
                  icon: Icons.shield_outlined,
                  value: 'AES-256',
                  label: 'Offline Exam Cache',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _StatTile(
                  icon: Icons.auto_awesome_outlined,
                  value: '$courseCount+ Core',
                  label: 'Free & Open Access',
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.icon,
    required this.value,
    required this.label,
  });

  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return MergeSemantics(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerLowest.withValues(alpha: 0.94),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: theme.colorScheme.outlineVariant),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(
              child: Icon(icon, size: 18, color: theme.colorScheme.primary),
            ),
            const SizedBox(height: 8),
            Text(
              value,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class FeaturedQuickJumpSection extends StatelessWidget {
  const FeaturedQuickJumpSection({
    super.key,
    required this.featuredNodes,
    required this.onSelect,
  });

  final List<AcademicNode> featuredNodes;
  final void Function(AcademicNode node) onSelect;

  @override
  Widget build(BuildContext context) {
    if (featuredNodes.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            ExcludeSemantics(
              child: Icon(
                Icons.bolt_rounded,
                size: 19,
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  'Quick Start · Featured Streams & Courses',
                  style: theme.textTheme.titleMedium,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        ResponsiveBentoGrid(
          itemCount: featuredNodes.length,
          maxItemWidth: 340,
          spacing: 10,
          itemBuilder: (context, index) {
            final node = featuredNodes[index];
            final style = visualStyleForNode(
              node,
              fallbackPrimary: theme.colorScheme.primary,
            );
            final hasSyllabus = node.blocks.syllabus?.hasContent ?? false;
            final tag = hasSyllabus
                ? '${node.blocks.syllabus!.units.length}-Unit Syllabus'
                : (node.code ?? node.kind.label);

            return InteractiveCard(
              accentColor: style.accent,
              onTap: () => onSelect(node),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: style.accent.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(7),
                            border: Border.all(
                              color: style.accent.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ExcludeSemantics(
                                child: Container(
                                  width: 7,
                                  height: 7,
                                  decoration: BoxDecoration(
                                    color: style.accent,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                tag,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.onSurface,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Spacer(),
                        ExcludeSemantics(
                          child: Icon(
                            Icons.north_east_rounded,
                            size: 16,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          node.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${node.kind.label}${node.code != null ? ' · ${node.code}' : ''}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

class TrustPillarsSection extends StatelessWidget {
  const TrustPillarsSection({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const items = [
      (
        icon: Icons.explore_outlined,
        title: 'Zero-Friction Guest Browse',
        body:
            'Explore every school, scheme, semester, and unit syllabus cleanly before ever signing in.',
      ),
      (
        icon: Icons.compress_rounded,
        title: 'Smart Upload Compression',
        body:
            'Turns handwritten note photos into lightweight PDFs and downsamples bloated scans locally.',
      ),
      (
        icon: Icons.verified_user_outlined,
        title: 'Moderated & Ad-Free',
        body:
            'Peer moderators review uploads for clarity and accuracy — zero popup ads or spam links.',
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            'Designed for Focus & Campus Trust',
            style: theme.textTheme.titleMedium,
          ),
        ),
        const SizedBox(height: 10),
        ResponsiveBentoGrid(
          itemCount: items.length,
          maxItemWidth: 360,
          spacing: 12,
          itemBuilder: (context, i) {
            final item = items[i];
            return Card(
              color: theme.colorScheme.surfaceContainerLow.withValues(alpha: 0.7),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        ExcludeSemantics(
                          child: Icon(
                            item.icon,
                            size: 18,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            item.title,
                            style: theme.textTheme.titleSmall,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      item.body,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}
