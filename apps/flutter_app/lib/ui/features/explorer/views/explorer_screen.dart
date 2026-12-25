import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import 'package:lpu_notes/domain/models/course_models.dart';
import 'package:lpu_notes/domain/models/suggestion_item.dart';
import 'package:lpu_notes/ui/core/widgets/app_dependencies.dart';
import 'package:lpu_notes/ui/core/widgets/auth_gate_sheet.dart';
import 'package:lpu_notes/ui/core/widgets/empty_state.dart';
import 'package:lpu_notes/ui/core/widgets/interactive_card.dart';
import 'package:lpu_notes/ui/core/widgets/school_visuals.dart';
import 'package:lpu_notes/ui/core/widgets/search_shortcut_hint.dart';
import 'package:lpu_notes/ui/core/widgets/sticky_footer_scroll_view.dart';

enum _ExploreMode { courses, curricula }

class ExplorerScreen extends StatefulWidget {
  const ExplorerScreen({super.key, this.initialView});
  final String? initialView;

  @override
  State<ExplorerScreen> createState() => _ExplorerScreenState();
}

class _ExplorerScreenState extends State<ExplorerScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  Timer? _searchDebounce;
  late _ExploreMode _mode;
  String _query = '';
  String? _selectedCategory;
  String? _selectedSchoolId;

  @override
  void initState() {
    super.initState();
    _mode = widget.initialView == 'curricula'
        ? _ExploreMode.curricula
        : _ExploreMode.courses;
    HardwareKeyboard.instance.addHandler(_handleKeyEvent);
  }

  @override
  void didUpdateWidget(covariant ExplorerScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialView != oldWidget.initialView) {
      setState(() {
        _mode = widget.initialView == 'curricula'
            ? _ExploreMode.curricula
            : _ExploreMode.courses;
      });
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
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
    if (_mode != _ExploreMode.courses) {
      setState(() => _mode = _ExploreMode.courses);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _focusSearchField();
      });
    } else {
      _focusSearchField();
    }
    return true;
  }

  void _focusSearchField() {
    _searchFocusNode.requestFocus();
    _searchCtrl.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _searchCtrl.text.length,
    );
  }

  Future<void> _toggleCourse(CourseItem course) async {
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
              ? 'Added ${course.code} to My Courses'
              : 'Removed ${course.code} from My Courses',
        ),
      ),
    );
  }

  Future<void> _addSemesterCourses(
    String label,
    List<String> codes,
  ) async {
    final deps = AppScope.of(context);
    final auth = deps.authRepository;
    await deps.catalogRepository.addSavedCourses(
      codes,
      onSyncRemote: auth.user.isGuest ? null : auth.saveMyCourses,
    );
    unawaited(
      deps.analyticsService.logCurriculumBatchSaved(
        label: label,
        courseCount: codes.length,
      ),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Added ${codes.length} courses from $label to My Courses'),
      ),
    );
  }

  Future<void> _openSuggestionDialog() async {
    final ok = await ensureAuthenticated(
      context,
      actionLabel: 'request a missing course',
    );
    if (!ok || !mounted) return;

    final titleCtrl = TextEditingController(text: _query.trim().toUpperCase());
    final detailsCtrl = TextEditingController();
    var type = SuggestionType.newCourse;
    final messenger = ScaffoldMessenger.of(context);

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: const Text('Request Course or Curriculum Fix'),
          content: SizedBox(
            width: (MediaQuery.sizeOf(ctx).width - 80).clamp(240.0, 420.0),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<SuggestionType>(
                    initialValue: type,
                    decoration: const InputDecoration(labelText: 'Request Type'),
                    items: SuggestionType.values
                        .map(
                          (t) =>
                              DropdownMenuItem(value: t, child: Text(t.label)),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setDialog(() => type = v);
                    },
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: titleCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Course Code / Title *',
                      hintText: 'e.g. INT423 - Machine Learning-II',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: detailsCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Program / Semester / Details (optional)',
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                final title = titleCtrl.text.trim();
                if (title.isEmpty) return;
                final deps = AppScope.of(context);
                await deps.catalogRepository.submitSuggestion(
                  type: type,
                  title: title,
                  details: detailsCtrl.text.trim(),
                  courseCode: type == SuggestionType.newCourse ? title.split(' ').first : null,
                  submitterUid: deps.authRepository.user.uid,
                  submitterName: deps.authRepository.user.displayName,
                );
                if (ctx.mounted) Navigator.of(ctx).pop();
                messenger.showSnackBar(
                  const SnackBar(
                    content: Text('Submitted for review. Thank you!'),
                  ),
                );
              },
              child: const Text('Submit'),
            ),
          ],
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
        final categories = catalog.subjectCategories();
        final filteredCourses = catalog.searchCourses(
          _query,
          categoryFilter: _selectedCategory,
          limit: 160,
        );
        final curricula = catalog.curriculaForSchool(_selectedSchoolId);

        return StickyFooterScrollView(
          maxWidth: 1080,
          onRefresh: catalog.loadCatalog,
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 700;
                final heading = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        'Explore Courses & Curricula',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${catalog.visibleCourses.length} verified LPU courses · Add any subject to My Courses',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                );
                final modeToggle = SegmentedButton<_ExploreMode>(
                  segments: const [
                    ButtonSegment(
                      value: _ExploreMode.courses,
                      icon: Icon(Icons.search_rounded, size: 17),
                      label: Text('By Code'),
                    ),
                    ButtonSegment(
                      value: _ExploreMode.curricula,
                      icon: Icon(Icons.layers_outlined, size: 17),
                      label: Text('Schools & Curricula'),
                    ),
                  ],
                  selected: {_mode},
                  onSelectionChanged: (next) {
                    final selected = next.first;
                    setState(() => _mode = selected);
                    if (GoRouter.maybeOf(context) != null) {
                      context.go(
                        selected == _ExploreMode.curricula
                            ? '/explore?view=curricula'
                            : '/explore',
                      );
                    }
                  },
                );

                if (isWide) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(child: heading),
                      const SizedBox(width: 16),
                      modeToggle,
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    heading,
                    const SizedBox(height: 12),
                    modeToggle,
                  ],
                );
              },
            ),
                  const SizedBox(height: 16),

                  if (_mode == _ExploreMode.courses) ...[
                    TextField(
                      controller: _searchCtrl,
                      focusNode: _searchFocusNode,
                      onChanged: (v) {
                        setState(() => _query = v);
                        _searchDebounce?.cancel();
                        final trimmed = v.trim();
                        if (trimmed.length < 2) return;
                        _searchDebounce = Timer(
                          const Duration(milliseconds: 800),
                          () {
                            if (!mounted) return;
                            final count = catalog
                                .searchCourses(
                                  trimmed,
                                  categoryFilter: _selectedCategory,
                                  limit: 160,
                                )
                                .length;
                            unawaited(
                              deps.analyticsService.logSearch(
                                query: trimmed,
                                resultCount: count,
                                category: _selectedCategory,
                              ),
                            );
                          },
                        );
                      },
                      decoration: InputDecoration(
                        hintText:
                            'Search course code or title (e.g. CSE306, INT108, Python, PEA)...',
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: _query.trim().isNotEmpty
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
                    const SizedBox(height: 12),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          FilterChip(
                            label: const Text('All Subjects'),
                            selected: _selectedCategory == null,
                            onSelected: (_) =>
                                setState(() => _selectedCategory = null),
                          ),
                          const SizedBox(width: 8),
                          ...categories.map(
                            (cat) => Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: FilterChip(
                                label: Text(cat),
                                selected: _selectedCategory == cat,
                                onSelected: (_) => setState(
                                  () => _selectedCategory =
                                      _selectedCategory == cat ? null : cat,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Text(
                          '${filteredCourses.length} course${filteredCourses.length == 1 ? '' : 's'}',
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const Spacer(),
                        TextButton.icon(
                          onPressed: _openSuggestionDialog,
                          icon: const Icon(Icons.add_circle_outline, size: 16),
                          label: const Text('Missing a course?'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (filteredCourses.isEmpty)
                      EmptyStateCard(
                        icon: Icons.search_off_rounded,
                        title: 'No matching courses',
                        message:
                            'We couldn\'t find that course code yet. You can request it or upload its syllabus directly.',
                        actionLabel: 'Request Missing Course',
                        onAction: _openSuggestionDialog,
                      )
                    else
                      ...filteredCourses.map(
                        (course) => Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: _CourseListRow(
                            course: course,
                            isSaved: catalog.isCourseSaved(course.code),
                            onOpen: () => context.push('/course/${course.code}'),
                            onToggleSave: () => _toggleCourse(course),
                          ),
                        ),
                      ),
                  ] else ...[
                    // Schools & Curricula secondary directory
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          FilterChip(
                            label: const Text('All Schools'),
                            selected: _selectedSchoolId == null,
                            onSelected: (_) =>
                                setState(() => _selectedSchoolId = null),
                          ),
                          const SizedBox(width: 8),
                          ...catalog.schools.map(
                            (school) => Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: FilterChip(
                                label: Text(school.shortName),
                                selected: _selectedSchoolId == school.id,
                                onSelected: (_) => setState(
                                  () => _selectedSchoolId =
                                      _selectedSchoolId == school.id
                                          ? null
                                          : school.id,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (curricula.isEmpty)
                      const EmptyStateCard(
                        icon: Icons.layers_clear_outlined,
                        title: 'No curriculum bundle listed for this school yet',
                        message:
                            'Switch to "By Code" to search all 147+ verified course codes directly, or request a curriculum mapping.',
                      )
                    else
                      ...curricula.map(
                        (curr) => Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: _CurriculumCard(
                            curriculum: curr,
                            schoolTitle: catalog.getSchool(curr.schoolId)?.title,
                            courseLookup: catalog.getCourse,
                            isSaved: catalog.isCourseSaved,
                            onOpenCourse: (code) =>
                                context.push('/course/$code'),
                            onToggleCourse: _toggleCourse,
                            onAddSemester: _addSemesterCourses,
                          ),
                        ),
                      ),
                  ],
                ],
        );
      },
    );
  }
}

class _CourseListRow extends StatelessWidget {
  const _CourseListRow({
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

    final metaParts = [
      course.subjectCategory,
      if (course.credits != null) '${course.credits} cr',
      if (course.syllabusPdfCount > 0) 'Syllabus archived',
    ];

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
                            metaParts.join(' · '),
                            maxLines: 2,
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

class _CurriculumCard extends StatelessWidget {
  const _CurriculumCard({
    required this.curriculum,
    required this.schoolTitle,
    required this.courseLookup,
    required this.isSaved,
    required this.onOpenCourse,
    required this.onToggleCourse,
    required this.onAddSemester,
  });

  final CurriculumItem curriculum;
  final String? schoolTitle;
  final CourseItem? Function(String code) courseLookup;
  final bool Function(String code) isSaved;
  final void Function(String code) onOpenCourse;
  final void Function(CourseItem course) onToggleCourse;
  final void Function(String label, List<String> codes) onAddSemester;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = visualStyleForSchoolId(
      curriculum.schoolId,
      fallbackPrimary: theme.colorScheme.primary,
    );

    return Card(
      child: ExpansionTile(
        initiallyExpanded: true,
        shape: const Border(),
        collapsedShape: const Border(),
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: style.accent.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(style.icon, color: style.accent, size: 20),
        ),
        title: Text(
          curriculum.title,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        subtitle: Text(
          [
            if (curriculum.programCode != null) curriculum.programCode!,
            if (schoolTitle != null) schoolTitle!,
            '${curriculum.allCourseCodes.length} courses',
          ].join(' · '),
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: curriculum.semesters.map((sem) {
          return Container(
            width: double.infinity,
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: theme.colorScheme.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      sem.label,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () => onAddSemester(sem.label, sem.courseCodes),
                      icon: const Icon(Icons.playlist_add_rounded, size: 17),
                      label: Text('Add all ${sem.courseCodes.length}'),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final chipMaxWidth =
                        (constraints.maxWidth - 76).clamp(120.0, 420.0);
                    return Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: sem.courseCodes.map((code) {
                        final course = courseLookup(code);
                        final saved = isSaved(code);
                        return InputChip(
                          label: ConstrainedBox(
                            constraints: BoxConstraints(maxWidth: chipMaxWidth),
                            child: Text(
                              course != null ? '$code · ${course.title}' : code,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          selected: saved,
                          onPressed: () => onOpenCourse(code),
                          avatar: Icon(
                            saved
                                ? Icons.check_circle_rounded
                                : Icons.add_circle_outline,
                            size: 16,
                            color: saved
                                ? theme.colorScheme.primary
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                          onDeleted: course == null
                              ? null
                              : () => onToggleCourse(course),
                          deleteIcon: Icon(
                            saved ? Icons.remove_rounded : Icons.add_rounded,
                            size: 16,
                          ),
                          deleteButtonTooltipMessage: saved
                              ? 'Remove $code'
                              : 'Add $code to My Courses',
                        );
                      }).toList(),
                    );
                  },
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }
}
