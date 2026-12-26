import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import 'package:lpu_notes/config/app_config.dart';
import 'package:lpu_notes/domain/models/course_models.dart';
import 'package:lpu_notes/domain/models/material_item.dart';
import 'package:lpu_notes/ui/core/widgets/app_dependencies.dart';
import 'package:lpu_notes/ui/core/widgets/assign_folder_dialog.dart';
import 'package:lpu_notes/ui/core/widgets/auth_gate_sheet.dart';
import 'package:lpu_notes/ui/core/widgets/empty_state.dart';
import 'package:lpu_notes/ui/core/widgets/school_visuals.dart';
import 'package:lpu_notes/ui/core/widgets/sticky_footer_scroll_view.dart';
import 'package:lpu_notes/ui/features/explorer/views/widgets/material_card.dart';

class CourseDetailScreen extends StatefulWidget {
  const CourseDetailScreen({super.key, required this.courseCode});
  final String courseCode;

  @override
  State<CourseDetailScreen> createState() => _CourseDetailScreenState();
}

class _CourseDetailScreenState extends State<CourseDetailScreen> {
  bool _loading = true;
  String? _error;
  List<MaterialItem> _materials = const [];
  final Map<String, bool> _cachedFlags = {};
  final Map<String, bool> _folderExpandedOverrides = {};
  StudyMaterialType? _typeFilter;

  String get _code => widget.courseCode.trim().toUpperCase();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void didUpdateWidget(covariant CourseDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.courseCode != widget.courseCode) {
      _typeFilter = null;
      _folderExpandedOverrides.clear();
      _load();
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final repo = AppScope.of(context).materialRepository;
    try {
      final list = await repo.listPublishedForCourse(_code);
      final flags = <String, bool>{};
      for (final m in list) {
        flags[m.id] = await repo.cacheService.isCached(m.id, m.sha256);
      }
      if (!mounted) return;
      unawaited(
        AppScope.of(context).analyticsService.logCourseViewed(
          courseCode: _code,
          materialCount: list.length,
        ),
      );
      setState(() {
        _materials = list;
        _cachedFlags
          ..clear()
          ..addAll(flags);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Could not load study materials yet: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openMaterial(MaterialItem item) async {
    if (AppConfig.requireAuthToRead) {
      final ok = await ensureAuthenticated(context, actionLabel: 'view notes');
      if (!ok || !mounted) return;
    }
    if (!mounted) return;
    context.push('/reader/${item.id}', extra: item);
  }

  Future<void> _toggleSave(CourseItem course) async {
    final deps = AppScope.of(context);
    final auth = deps.authRepository;
    final added = await deps.catalogRepository.toggleSavedCourse(
      course.code,
      onSyncRemote: auth.user.isGuest ? null : auth.saveMyCourses,
    );
    unawaited(
      deps.analyticsService.logCourseSaved(
        courseCode: course.code,
        saved: added,
      ),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 2),
        content: Text(
          added
              ? 'Pinned ${course.code} to My Courses'
              : 'Removed ${course.code} from My Courses',
        ),
      ),
    );
  }

  Future<void> _copyShareLink() async {
    final url = 'https://lpunotes.web.app/course/$_code';
    await Clipboard.setData(ClipboardData(text: url));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Copied web link for $_code — opens on laptops at lpunotes.web.app',
        ),
      ),
    );
  }

  Future<void> _assignFolder(MaterialItem item) async {
    final deps = AppScope.of(context);
    final existingFolders = _materials
        .map((m) => m.folderLabel)
        .whereType<String>()
        .toSet()
        .toList()
      ..sort();
    final result = await showAssignFolderDialog(
      context,
      item: item,
      existingFolders: existingFolders,
    );
    if (result == null || !mounted) return;

    await deps.materialRepository.updateMaterialFolder(
      materialId: item.id,
      reviewerUid: deps.authRepository.user.uid,
      folder: result.folder,
      unit: result.unit,
      unitTitle: result.unitTitle,
    );
    if (!mounted) return;
    setState(() {
      _materials = _materials.map((m) {
        if (m.id != item.id) return m;
        return m.copyWith(
          folder: result.folder,
          clearFolder: result.folder == null,
          unit: result.unit,
          clearUnit: result.unit == null,
          unitTitle: result.unitTitle,
          clearUnitTitle: result.unitTitle == null,
        );
      }).toList();
    });
  }

  bool _isFolderExpanded(
    MaterialFolderGroup group,
    int index,
    List<MaterialFolderGroup> allGroups,
    int totalItems,
  ) {
    final override = _folderExpandedOverrides[group.key];
    if (override != null) return override;
    return allGroups.length == 1 || totalItems <= 12 || index == 0;
  }

  Widget _buildMaterialCard(
    BuildContext context,
    AppDependencies deps,
    MaterialItem m,
    bool canModerate,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: MaterialCard(
        item: m,
        isCachedOffline: _cachedFlags[m.id] ?? false,
        onOpen: () => _openMaterial(m),
        onMoveFolder: canModerate ? () => _assignFolder(m) : null,
        onUpvote: () async {
          final ok = await ensureAuthenticated(
            context,
            actionLabel: 'upvote notes',
          );
          if (!ok || !context.mounted) return;
          final upvoted = await deps.materialRepository
              .toggleUpvote(m.id, deps.authRepository.user.uid);
          unawaited(
            deps.analyticsService.logMaterialUpvoted(
              m,
              upvoted: upvoted,
            ),
          );
          if (!mounted) return;
          setState(() {
            _materials = _materials.map((item) {
              if (item.id != m.id) return item;
              return item.copyWith(
                upvotes: (item.upvotes + (upvoted ? 1 : -1)).clamp(0, 999999),
              );
            }).toList();
          });
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final deps = AppScope.of(context);
    final catalog = deps.catalogRepository;
    final theme = Theme.of(context);

    return ListenableBuilder(
      listenable: Listenable.merge([catalog, deps.authRepository]),
      builder: (context, _) {
        final course = catalog.getCourse(_code) ??
            CourseItem(
              code: _code,
              title: _code,
              prefix: _code.replaceAll(RegExp(r'\d.*$'), ''),
              subjectCategory: 'Course',
            );
        final isSaved = catalog.isCourseSaved(course.code);
        final style = visualStyleForCourse(
          course,
          fallbackPrimary: theme.colorScheme.primary,
        );

        final syllabi = _materials
            .where((m) => m.type == StudyMaterialType.syllabus)
            .toList();
        final primarySyllabus = syllabi.isNotEmpty ? syllabi.first : null;
        final filtered = _typeFilter == null
            ? _materials
            : _materials.where((m) => m.type == _typeFilter).toList();
        final folderGroups = MaterialItem.groupByFolder(filtered);
        final canModerate = deps.authRepository.user.role.canModerate;
        final allFoldersExpanded = folderGroups.isNotEmpty &&
            List.generate(
              folderGroups.length,
              (i) => _isFolderExpanded(
                folderGroups[i],
                i,
                folderGroups,
                filtered.length,
              ),
            ).every((e) => e);

        final typeCounts = <StudyMaterialType, int>{};
        for (final m in _materials) {
          typeCounts[m.type] = (typeCounts[m.type] ?? 0) + 1;
        }

        return StickyFooterScrollView(
          maxWidth: 1020,
          onRefresh: _load,
          children: [
                  // Back links for direct deep-link visitors
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Wrap(
                      spacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        TextButton.icon(
                          onPressed: () {
                            if (context.canPop()) {
                              context.pop();
                            } else {
                              context.go('/home');
                            }
                          },
                          icon: const Icon(Icons.arrow_back_rounded, size: 17),
                          label: const Text('Back'),
                        ),
                        TextButton(
                          onPressed: () => context.go('/explore'),
                          child: const Text('Explore Catalog'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  // Course header
                  Card(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final isWide = constraints.maxWidth >= 740;
                        final headerInfo = Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                color: style.accent.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                style.icon,
                                color: style.accent,
                                size: 24,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Semantics(
                                    header: true,
                                    child: Text(
                                      course.title,
                                      style: theme.textTheme.headlineSmall,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: [
                                      _Pill(
                                        label: course.code,
                                        mono: true,
                                        color: style.accent,
                                      ),
                                      _Pill(
                                        label: course.subjectCategory,
                                        color:
                                            theme.colorScheme.onSurfaceVariant,
                                      ),
                                      if (course.credits != null)
                                        _Pill(
                                          label: '${course.credits} Credits',
                                          color: theme.colorScheme.primary,
                                        ),
                                      if (course.ltp != null)
                                        _Pill(
                                          label: 'L-T-P ${course.ltp}',
                                          color: theme
                                              .colorScheme.onSurfaceVariant,
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        );

                        final actionBar = Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            IconButton.outlined(
                              tooltip: 'Copy share link',
                              onPressed: _copyShareLink,
                              icon:
                                  const Icon(Icons.share_outlined, size: 18),
                            ),
                            isSaved
                                ? FilledButton.tonalIcon(
                                    onPressed: () => _toggleSave(course),
                                    icon: const Icon(
                                      Icons.bookmark_added_rounded,
                                      size: 18,
                                    ),
                                    label: const Text('In My Courses'),
                                  )
                                : OutlinedButton.icon(
                                    onPressed: () => _toggleSave(course),
                                    icon: const Icon(
                                      Icons.bookmark_add_outlined,
                                      size: 18,
                                    ),
                                    label: const Text('Add to My Courses'),
                                  ),
                            FilledButton.icon(
                              onPressed: () => context.push(
                                '/upload?course=${course.code}',
                              ),
                              icon: const Icon(
                                Icons.upload_file_rounded,
                                size: 18,
                              ),
                              label: const Text('Upload Material'),
                            ),
                          ],
                        );

                        return Padding(
                          padding: const EdgeInsets.all(18),
                          child: isWide
                              ? Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    Expanded(child: headerInfo),
                                    const SizedBox(width: 16),
                                    actionBar,
                                  ],
                                )
                              : Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    headerInfo,
                                    const SizedBox(height: 14),
                                    actionBar,
                                  ],
                                ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Syllabus document pinned at top
                  if (primarySyllabus != null)
                    _SyllabusHighlightCard(
                      item: primarySyllabus,
                      extraVersions: syllabi.length - 1,
                      onOpen: () => _openMaterial(primarySyllabus),
                      onShowAll: () =>
                          setState(() => _typeFilter = StudyMaterialType.syllabus),
                    )
                  else if (!_loading)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: ActionChip(
                        avatar: Icon(
                          Icons.menu_book_outlined,
                          size: 16,
                          color: theme.colorScheme.primary,
                        ),
                        label: const Text(
                          'Syllabus PDF not uploaded yet · Upload Syllabus',
                        ),
                        onPressed: () => context.push(
                          '/upload?course=${course.code}&type=syllabus',
                        ),
                      ),
                    ),

                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Text(
                            'Study Materials (${_materials.length})',
                            style: theme.textTheme.titleMedium,
                          ),
                        ),
                      ),
                      if (folderGroups.length > 1)
                        TextButton(
                          onPressed: () {
                            setState(() {
                              final next = !allFoldersExpanded;
                              for (final g in folderGroups) {
                                _folderExpandedOverrides[g.key] = next;
                              }
                            });
                          },
                          child: Text(
                            allFoldersExpanded ? 'Collapse all' : 'Expand all',
                          ),
                        ),
                      if (_loading)
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        FilterChip(
                          label: Text('All (${_materials.length})'),
                          selected: _typeFilter == null,
                          onSelected: (_) {
                            setState(() => _typeFilter = null);
                            unawaited(
                              deps.analyticsService.logMaterialFilterChanged(
                                courseCode: _code,
                                filterType: 'all',
                              ),
                            );
                          },
                        ),
                        const SizedBox(width: 8),
                        ...StudyMaterialType.values.map((t) {
                          final count = typeCounts[t] ?? 0;
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: FilterChip(
                              label: Text(count > 0 ? '${t.label} ($count)' : t.label),
                              selected: _typeFilter == t,
                              onSelected: (_) {
                                final next = _typeFilter == t ? null : t;
                                setState(() => _typeFilter = next);
                                unawaited(
                                  deps.analyticsService.logMaterialFilterChanged(
                                    courseCode: _code,
                                    filterType: next?.value ?? 'all',
                                  ),
                                );
                              },
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  if (_error != null && !_loading)
                    EmptyStateCard(
                      icon: Icons.cloud_off_outlined,
                      title: 'Materials service still warming up',
                      message:
                          'Could not load live documents right now. Tap Retry to check again.',
                      actionLabel: 'Retry',
                      onAction: _load,
                    )
                  else if (filtered.isEmpty && !_loading)
                    EmptyStateCard(
                      icon: Icons.upload_file_outlined,
                      title: _typeFilter == null
                          ? 'No study materials uploaded for $_code yet'
                          : 'No ${_typeFilter!.label} uploaded yet',
                      message:
                          'Share a PDF, PowerPoint, handwritten photo, or PYQ directly from your device.',
                      actionLabel: 'Upload First Material',
                      onAction: () => context.push(
                        '/upload?course=${course.code}'
                        '${_typeFilter != null ? '&type=${_typeFilter!.value}' : ''}',
                      ),
                    )
                  else if (folderGroups.isEmpty)
                    ...filtered.map(
                      (m) => _buildMaterialCard(context, deps, m, canModerate),
                    )
                  else
                    for (var i = 0; i < folderGroups.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _MaterialFolderSection(
                          group: folderGroups[i],
                          expanded: _isFolderExpanded(
                            folderGroups[i],
                            i,
                            folderGroups,
                            filtered.length,
                          ),
                          onToggle: () {
                            final cur = _isFolderExpanded(
                              folderGroups[i],
                              i,
                              folderGroups,
                              filtered.length,
                            );
                            setState(() {
                              _folderExpandedOverrides[folderGroups[i].key] =
                                  !cur;
                            });
                          },
                          children: [
                            for (final m in folderGroups[i].items)
                              _buildMaterialCard(context, deps, m, canModerate),
                          ],
                        ),
                      ),
                ],
        );
      },
    );
  }
}

class _SyllabusHighlightCard extends StatelessWidget {
  const _SyllabusHighlightCard({
    required this.item,
    required this.extraVersions,
    required this.onOpen,
    required this.onShowAll,
  });

  final MaterialItem item;
  final int extraVersions;
  final VoidCallback onOpen;
  final VoidCallback onShowAll;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF21180F) : const Color(0xFFFFF7ED),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: theme.colorScheme.primary.withValues(alpha: 0.35),
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 620;
          final info = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.menu_book_rounded,
                  color: theme.colorScheme.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Course Syllabus (${item.formatBadgeLabel}'
                      '${item.term != null ? ' · ${item.term}' : ''})',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      item.title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      item.pageCount > 0
                          ? '${item.pageCount} pages · ${item.formattedSize}'
                          : item.formattedSize,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
          final actions = Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (extraVersions > 0)
                TextButton(
                  onPressed: onShowAll,
                  child: Text('+$extraVersions older'),
                ),
              FilledButton.icon(
                onPressed: onOpen,
                icon: const Icon(Icons.visibility_outlined, size: 18),
                label: const Text('Open Syllabus'),
              ),
            ],
          );

          if (isWide) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(child: info),
                const SizedBox(width: 14),
                actions,
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              info,
              const SizedBox(height: 12),
              actions,
            ],
          );
        },
      ),
    );
  }
}

class _MaterialFolderSection extends StatelessWidget {
  const _MaterialFolderSection({
    required this.group,
    required this.expanded,
    required this.onToggle,
    required this.children,
  });

  final MaterialFolderGroup group;
  final bool expanded;
  final VoidCallback onToggle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final unitNum = group.unitNumber;

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  if (unitNum != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primaryContainer,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        unitNum.toString().padLeft(2, '0'),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onPrimaryContainer,
                          fontWeight: FontWeight.w800,
                          fontFamily: 'monospace',
                        ),
                      ),
                    )
                  else
                    Icon(
                      Icons.folder_outlined,
                      size: 20,
                      color: theme.colorScheme.primary,
                    ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      group.label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '${group.items.length}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    expanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
          if (expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 2, 12, 2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              ),
            ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    required this.color,
    this.mono = false,
  });

  final String label;
  final Color color;
  final bool mono;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: color.withValues(alpha: 0.32)),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onSurface,
          fontWeight: FontWeight.w700,
          fontFamily: mono ? 'monospace' : null,
        ),
      ),
    );
  }
}
