import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import 'package:lpu_notes/domain/models/course_models.dart';
import 'package:lpu_notes/ui/core/widgets/app_dependencies.dart';
import 'package:lpu_notes/ui/core/widgets/interactive_card.dart';
import 'package:lpu_notes/ui/core/widgets/responsive_bento_grid.dart';
import 'package:lpu_notes/ui/core/widgets/school_visuals.dart';
import 'package:lpu_notes/ui/core/widgets/search_shortcut_hint.dart';
import 'package:lpu_notes/ui/core/widgets/sticky_footer_scroll_view.dart';

class MyCoursesScreen extends StatefulWidget {
  const MyCoursesScreen({super.key});

  @override
  State<MyCoursesScreen> createState() => _MyCoursesScreenState();
}

class _MyCoursesScreenState extends State<MyCoursesScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  String _query = '';

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handleKeyEvent);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleKeyEvent);
    _searchFocusNode.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  bool _handleKeyEvent(KeyEvent event) {
    if (!mounted ||
        !isSearchFocusShortcut(event) ||
        !TickerMode.of(context) ||
        !(ModalRoute.of(context)?.isCurrent ?? true)) {
      return false;
    }
    _searchFocusNode.requestFocus();
    _searchCtrl.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _searchCtrl.text.length,
    );
    return true;
  }

  Future<void> _toggleSave(CourseItem course) async {
    final deps = AppScope.of(context);
    final auth = deps.authRepository;
    final added = await deps.catalogRepository.toggleSavedCourse(
      course.code,
      onSyncRemote: auth.user.isGuest ? null : auth.saveMyCourses,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 2),
        content: Text(
          added
              ? 'Added ${course.code} to My Courses'
              : 'Removed ${course.code} from My Courses',
        ),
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
        final saved = catalog.savedCourses;
        final isSearching = _query.trim().isNotEmpty;
        final matches = isSearching
            ? catalog.searchCourses(_query, limit: 12)
            : const <CourseItem>[];
        final starters = catalog.starterHighlights(limit: 6);

        return StickyFooterScrollView(
          maxWidth: 1080,
          onRefresh: catalog.loadCatalog,
          children: [
                  if (saved.isEmpty) ...[
                    _WelcomeIntroCard(
                      courseCount: catalog.visibleCourses.length,
                      onBrowseCurricula: () =>
                          context.go('/explore?view=curricula'),
                      onContribute: () => context.go('/contribute'),
                    ),
                    const SizedBox(height: 18),
                  ] else ...[
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final isWide = constraints.maxWidth >= 680;
                        final heading = Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Semantics(
                              header: true,
                              child: Text(
                                'My Courses',
                                style: theme.textTheme.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            Text(
                              'Tap a course to open its syllabus, notes, slides & PYQs.',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        );
                        final actions = Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            OutlinedButton.icon(
                              onPressed: () =>
                                  context.go('/explore?view=curricula'),
                              icon: const Icon(Icons.explore_outlined, size: 18),
                              label: const Text('Browse Catalog'),
                            ),
                            FilledButton.icon(
                              onPressed: () => context.go('/contribute'),
                              icon: const Icon(
                                Icons.upload_file_rounded,
                                size: 18,
                              ),
                              label: const Text('Contribute'),
                            ),
                          ],
                        );

                        if (isWide) {
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Expanded(child: heading),
                              const SizedBox(width: 16),
                              actions,
                            ],
                          );
                        }
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            heading,
                            const SizedBox(height: 12),
                            actions,
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 14),
                  ],

                  // Instant search to add or jump to any course code
                  TextField(
                    controller: _searchCtrl,
                    focusNode: _searchFocusNode,
                    onChanged: (v) => setState(() => _query = v),
                    decoration: InputDecoration(
                      hintText: saved.isEmpty
                          ? 'Add your first course code (e.g. CSE306, INT108, Python)...'
                          : 'Add another course code (e.g. CSE205, MTH302, PEA305)...',
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: isSearching
                          ? IconButton(
                              tooltip: 'Clear search',
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() => _query = '');
                              },
                              icon: const Icon(Icons.close_rounded),
                            )
                          : const SearchShortcutHint(),
                    ),
                  ),

                  if (isSearching) ...[
                    const SizedBox(height: 12),
                    if (matches.isEmpty)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Wrap(
                            spacing: 12,
                            runSpacing: 8,
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                'No course matched "$_query".',
                                style: theme.textTheme.bodyMedium,
                              ),
                              OutlinedButton.icon(
                                onPressed: () => context.go(
                                  '/contribute?course=${Uri.encodeComponent(_query.trim().toUpperCase())}',
                                ),
                                icon: const Icon(Icons.add_rounded, size: 18),
                                label: const Text('Upload / Request It'),
                              ),
                            ],
                          ),
                        ),
                      )
                    else
                      ...matches.map(
                        (course) => Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: _CourseSearchRow(
                            course: course,
                            isSaved: catalog.isCourseSaved(course.code),
                            onOpen: () => context.push('/course/${course.code}'),
                            onToggleSave: () => _toggleSave(course),
                          ),
                        ),
                      ),
                    const SizedBox(height: 16),
                  ],

                  if (saved.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    ResponsiveBentoGrid(
                      itemCount: saved.length,
                      minItemWidth: 290,
                      spacing: 12,
                      itemBuilder: (context, idx) {
                        final course = saved[idx];
                        return _MyCourseCard(
                          course: course,
                          onOpen: () => context.push('/course/${course.code}'),
                          onRemove: () => _toggleSave(course),
                        );
                      },
                    ),
                  ] else if (!isSearching) ...[
                    const SizedBox(height: 22),
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            'Popular Starter Courses',
                            style: theme.textTheme.titleMedium,
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () => context.go('/explore'),
                          icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                          label: Text('See all ${catalog.visibleCourses.length} courses'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ResponsiveBentoGrid(
                      itemCount: starters.length,
                      minItemWidth: 290,
                      spacing: 12,
                      itemBuilder: (context, idx) {
                        final course = starters[idx];
                        return _StarterCourseCard(
                          course: course,
                          onOpen: () => context.push('/course/${course.code}'),
                          onAdd: () => _toggleSave(course),
                        );
                      },
                    ),
                  ],

                  const SizedBox(height: 24),
                  _ContributeCallout(
                    onContribute: () => context.go('/contribute'),
                  ),
                ],
        );
      },
    );
  }
}

class _WelcomeIntroCard extends StatelessWidget {
  const _WelcomeIntroCard({
    required this.courseCount,
    required this.onBrowseCurricula,
    required this.onContribute,
  });

  final int courseCount;
  final VoidCallback onBrowseCurricula;
  final VoidCallback onContribute;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? const [Color(0xFF171717), Color(0xFF21180F)]
              : const [Color(0xFFFFF7ED), Color(0xFFF1F5F9)],
        ),
        border: Border.all(
          color: isDark
              ? const Color(0xFF38240F)
              : theme.colorScheme.primary.withValues(alpha: 0.24),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              'Pin your semester courses once. Study effortlessly.',
              style: theme.textTheme.headlineMedium,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Search any LPU course code across $courseCount verified subjects to add it to '
            'your home screen. Next time you open LPU Notes, your syllabi, notes, PPTs, '
            'and PYQs are right in front of you.',
            style: theme.textTheme.bodyLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              FilledButton.icon(
                onPressed: onBrowseCurricula,
                icon: const Icon(Icons.layers_outlined, size: 18),
                label: const Text('Browse Schools & Curricula'),
              ),
              OutlinedButton.icon(
                onPressed: onContribute,
                icon: const Icon(Icons.upload_file_rounded, size: 18),
                label: const Text('Contribute Notes / PPTs'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MyCourseCard extends StatelessWidget {
  const _MyCourseCard({
    required this.course,
    required this.onOpen,
    required this.onRemove,
  });

  final CourseItem course;
  final VoidCallback onOpen;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = visualStyleForCourse(
      course,
      fallbackPrimary: theme.colorScheme.primary,
    );

    return InteractiveCard(
      accentColor: style.accent,
      onTap: onOpen,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: style.accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Text(
                      course.code,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w800,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                  ),
                ),
                if (course.credits != null) ...[
                  const SizedBox(width: 8),
                  Text(
                    '${course.credits} cr',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
                const Spacer(),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Remove ${course.code} from My Courses',
                  onPressed: onRemove,
                  icon: const Icon(Icons.bookmark_remove_outlined, size: 18),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              course.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    course.subjectCategory,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  fit: FlexFit.loose,
                  child: Text(
                    'Open Syllabus →',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StarterCourseCard extends StatelessWidget {
  const _StarterCourseCard({
    required this.course,
    required this.onOpen,
    required this.onAdd,
  });

  final CourseItem course;
  final VoidCallback onOpen;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = visualStyleForCourse(
      course,
      fallbackPrimary: theme.colorScheme.primary,
    );

    return InteractiveCard(
      accentColor: style.accent,
      onTap: onOpen,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: style.accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Text(
                    course.code,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.w800,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: onAdd,
                  icon: const Icon(Icons.add_rounded, size: 16),
                  label: const Text('Add'),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              course.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              course.subjectCategory,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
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

class _CourseSearchRow extends StatelessWidget {
  const _CourseSearchRow({
    required this.course,
    required this.isSaved,
    required this.onOpen,
    required this.onToggleSave,
  });

  final CourseItem course;
  final bool isSaved;
  final VoidCallback onOpen;
  final VoidCallback onToggleSave;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = visualStyleForCourse(
      course,
      fallbackPrimary: theme.colorScheme.primary,
    );
    return InteractiveCard(
      accentColor: style.accent,
      onTap: onOpen,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isCompact = constraints.maxWidth < 460;
          final actionButton = isSaved
              ? FilledButton.tonalIcon(
                  onPressed: onToggleSave,
                  icon: const Icon(Icons.check_rounded, size: 16),
                  label: const Text('Added'),
                )
              : OutlinedButton.icon(
                  onPressed: onToggleSave,
                  icon: const Icon(Icons.add_rounded, size: 16),
                  label: const Text('Add'),
                );

          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: style.accent.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(style.icon, color: style.accent, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${course.code} · ${course.title}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            course.subjectCategory,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (!isCompact) ...[
                      const SizedBox(width: 12),
                      actionButton,
                    ],
                  ],
                ),
                if (isCompact) ...[
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerRight,
                    child: actionButton,
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _ContributeCallout extends StatelessWidget {
  const _ContributeCallout({required this.onContribute});
  final VoidCallback onContribute;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      color: theme.colorScheme.surfaceContainerLow,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 560;
          final infoRow = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.volunteer_activism_outlined,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Have PDFs, faculty PPTs, handwritten notes, or PYQs? Upload directly from your device to help classmates.',
                  style: theme.textTheme.bodyMedium,
                ),
              ),
            ],
          );
          final cta = FilledButton.tonalIcon(
            onPressed: onContribute,
            icon: const Icon(Icons.upload_file_rounded, size: 18),
            label: const Text('Upload Material'),
          );

          return Padding(
            padding: const EdgeInsets.all(16),
            child: isWide
                ? Row(
                    children: [
                      Expanded(child: infoRow),
                      const SizedBox(width: 16),
                      cta,
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      infoRow,
                      const SizedBox(height: 12),
                      cta,
                    ],
                  ),
          );
        },
      ),
    );
  }
}
