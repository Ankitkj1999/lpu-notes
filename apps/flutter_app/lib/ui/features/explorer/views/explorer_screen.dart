import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import 'package:lpu_notes/config/app_config.dart';
import 'package:lpu_notes/domain/models/academic_node.dart';
import 'package:lpu_notes/domain/models/material_item.dart';
import 'package:lpu_notes/domain/models/suggestion_item.dart';
import 'package:lpu_notes/ui/core/widgets/app_dependencies.dart';
import 'package:lpu_notes/ui/core/widgets/app_footer.dart';
import 'package:lpu_notes/ui/core/widgets/auth_gate_sheet.dart';
import 'package:lpu_notes/ui/core/widgets/empty_state.dart';
import 'package:lpu_notes/ui/core/widgets/interactive_card.dart';
import 'package:lpu_notes/ui/core/widgets/responsive_bento_grid.dart';
import 'package:lpu_notes/ui/core/widgets/school_visuals.dart';
import 'package:lpu_notes/ui/features/explorer/view_models/explorer_view_model.dart';
import 'widgets/explore_hero.dart';
import 'widgets/material_card.dart';
import 'widgets/optional_blocks_section.dart';

class ExplorerScreen extends StatefulWidget {
  const ExplorerScreen({super.key, this.initialNodeId});
  final String? initialNodeId;

  @override
  State<ExplorerScreen> createState() => _ExplorerScreenState();
}

class _ExplorerScreenState extends State<ExplorerScreen> {
  ExplorerViewModel? _vm;
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_vm == null) {
      final deps = AppScope.of(context);
      _vm = ExplorerViewModel(
        catalogRepo: deps.catalogRepository,
        materialRepo: deps.materialRepository,
      );
      _vm!.openNode(widget.initialNodeId);
    } else if (widget.initialNodeId != _vm!.currentNodeId) {
      _vm!.openNode(widget.initialNodeId);
    }
  }

  @override
  void didUpdateWidget(covariant ExplorerScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialNodeId != _vm?.currentNodeId) {
      _vm?.openNode(widget.initialNodeId);
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _vm?.dispose();
    super.dispose();
  }

  Future<void> _openMaterial(MaterialItem item) async {
    if (AppConfig.requireAuthToRead) {
      final ok = await ensureAuthenticated(context, actionLabel: 'read notes');
      if (!ok || !mounted) return;
    }
    if (!mounted) return;
    context.push('/reader/${item.id}', extra: item);
  }

  Future<void> _copyShareLink(AcademicNode node) async {
    final shareUrl = 'https://lpunotes.web.app/explore?node=${node.id}';
    await Clipboard.setData(ClipboardData(text: shareUrl));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Copied link for ${node.code ?? node.title}'),
      ),
    );
  }

  Future<void> _openContributeFlow(AcademicNode? targetNode) async {
    final ok = await ensureAuthenticated(
      context,
      actionLabel: 'upload or contribute notes',
    );
    if (!ok || !mounted) return;
    if (targetNode != null &&
        (targetNode.kind == AcademicNodeKind.course ||
            targetNode.kind == AcademicNodeKind.folder)) {
      context.push('/upload?node=${targetNode.id}');
    } else {
      await _openSuggestionDialog(SuggestionType.newFolder);
    }
  }

  Future<void> _openSuggestionDialog(SuggestionType defaultType) async {
    final ok = await ensureAuthenticated(
      context,
      actionLabel: 'suggest curriculum updates',
    );
    if (!ok || !mounted) return;

    final titleCtrl = TextEditingController();
    final detailsCtrl = TextEditingController();
    final syllabusCtrl = TextEditingController();
    var selectedType = defaultType;
    String? titleError;
    final messenger = ScaffoldMessenger.of(context);

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setStateDialog) => AlertDialog(
          title: const Text('Suggest Folder or Syllabus'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<SuggestionType>(
                    initialValue: selectedType,
                    decoration: const InputDecoration(
                      labelText: 'Contribution Type',
                    ),
                    items: SuggestionType.values
                        .map(
                          (t) => DropdownMenuItem(value: t, child: Text(t.label)),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setStateDialog(() => selectedType = v);
                    },
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: titleCtrl,
                    onChanged: (_) {
                      if (titleError != null) {
                        setStateDialog(() => titleError = null);
                      }
                    },
                    decoration: InputDecoration(
                      labelText: 'Title (e.g. Semester 5 / INT404 / Unit 1–5)',
                      errorText: titleError,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: detailsCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Context / Program or Scheme details',
                    ),
                  ),
                  if (selectedType == SuggestionType.syllabusUpdate) ...[
                    const SizedBox(height: 12),
                    TextField(
                      controller: syllabusCtrl,
                      maxLines: 5,
                      decoration: const InputDecoration(
                        labelText: 'Unit-wise syllabus topics',
                        alignLabelWithHint: true,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                if (titleCtrl.text.trim().isEmpty) {
                  setStateDialog(
                    () => titleError = 'Please enter a title before submitting',
                  );
                  return;
                }
                final user = AppScope.of(context).authRepository.user;
                await _vm!.submitSuggestion(
                  type: selectedType,
                  title: titleCtrl.text.trim(),
                  details: detailsCtrl.text.trim(),
                  submitterUid: user.uid,
                  submitterName: user.displayName,
                  syllabusText: syllabusCtrl.text.trim().isEmpty
                      ? null
                      : syllabusCtrl.text.trim(),
                );
                if (dialogCtx.mounted) Navigator.of(dialogCtx).pop();
                messenger.showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Submitted for moderator review. Thank you!',
                    ),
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
    final vm = _vm!;
    final theme = Theme.of(context);
    final catalog = deps.catalogRepository;

    return ListenableBuilder(
      listenable: Listenable.merge([vm, catalog, deps.authRepository]),
      builder: (context, _) {
        final node = vm.currentNode;
        final effective = vm.effectiveNode;
        final folders = vm.childFolders;
        final isSearching = vm.searchQuery.trim().isNotEmpty;
        final searchResults = vm.searchResults;
        final featuredNodes = catalog.featuredQuickJumps(limit: 4);
        final primaryFeatured =
            featuredNodes.isNotEmpty ? featuredNodes.first : null;

        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1120),
            child: RefreshIndicator(
              onRefresh: () async {
                await catalog.loadCatalog();
                await vm.reloadMaterials();
              },
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 36),
                children: [
                  if (node == null && !isSearching) ...[
                    ExploreHeroBanner(
                      schoolCount: catalog.countByKind(AcademicNodeKind.school),
                      programCount:
                          catalog.countByKind(AcademicNodeKind.program),
                      courseCount: catalog.countByKind(AcademicNodeKind.course),
                      primaryFeaturedNode: primaryFeatured,
                      onQuickJump: (id) => context.go('/explore?node=$id'),
                      onContribute: () => _openContributeFlow(effective),
                    ),
                    const SizedBox(height: 18),
                  ],

                  // Global Search across streams, course codes, and folders
                  TextField(
                    controller: _searchCtrl,
                    onChanged: vm.setSearchQuery,
                    decoration: InputDecoration(
                      hintText:
                          'Search LPU streams, courses (e.g. CSE306, INT108, MBA, Law)...',
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: isSearching
                          ? IconButton(
                              tooltip: 'Clear search',
                              onPressed: () {
                                _searchCtrl.clear();
                                vm.setSearchQuery('');
                              },
                              icon: const Icon(Icons.close_rounded),
                            )
                          : null,
                    ),
                  ),

                  if (node == null && !isSearching) ...[
                    const SizedBox(height: 10),
                    _QuickSearchPrompts(
                      onSelectQuery: (q) {
                        _searchCtrl.text = q;
                        _searchCtrl.selection = TextSelection.collapsed(
                          offset: q.length,
                        );
                        vm.setSearchQuery(q);
                      },
                    ),
                  ],
                  const SizedBox(height: 18),

                  if (isSearching) ...[
                    Semantics(
                      header: true,
                      child: Text(
                        'Search Results (${searchResults.length})',
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (searchResults.isEmpty)
                      EmptyStateCard(
                        icon: Icons.search_off_rounded,
                        title: 'No matching streams or courses',
                        message:
                            'Didn\'t find what you need? You can suggest a missing subject or folder.',
                        actionLabel: 'Suggest Missing Folder',
                        onAction: () =>
                            _openSuggestionDialog(SuggestionType.newCourse),
                      )
                    else
                      ...searchResults.map(
                        (item) => Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: _FolderListTile(
                            node: item,
                            onTap: () {
                              _searchCtrl.clear();
                              vm.setSearchQuery('');
                              context.go('/explore?node=${item.id}');
                            },
                          ),
                        ),
                      ),
                  ] else ...[
                    if (node == null && vm.recentNodes.isNotEmpty) ...[
                      _RecentNodesStrip(
                        nodes: vm.recentNodes,
                        onSelect: (id) => context.go('/explore?node=$id'),
                      ),
                      const SizedBox(height: 20),
                    ],

                    if (node == null && featuredNodes.isNotEmpty) ...[
                      FeaturedQuickJumpSection(
                        featuredNodes: featuredNodes,
                        onSelect: (item) =>
                            context.go('/explore?node=${item.id}'),
                      ),
                      const SizedBox(height: 22),
                    ],

                    if (node != null) ...[
                      _BreadcrumbBar(
                        trail: vm.breadcrumbs,
                        onNavigate: (id) {
                          if (id == null) {
                            context.go('/explore');
                          } else {
                            context.go('/explore?node=$id');
                          }
                        },
                      ),
                      const SizedBox(height: 14),
                      _NodeHeaderCard(
                        node: node,
                        effective: effective,
                        onShare: () => _copyShareLink(node),
                        onSuggestFolder: () =>
                            _openSuggestionDialog(SuggestionType.newFolder),
                        onUpload: effective != null &&
                                (effective.kind == AcademicNodeKind.course ||
                                    effective.kind == AcademicNodeKind.folder)
                            ? () => _openContributeFlow(effective)
                            : null,
                      ),
                      const SizedBox(height: 16),
                    ],

                    // Optional Composable Blocks (shown ONLY when populated)
                    if (effective != null)
                      OptionalBlocksSection(
                        node: effective,
                        onContributeSyllabus: () => _openSuggestionDialog(
                          SuggestionType.syllabusUpdate,
                        ),
                      ),

                    if (catalog.isLoading)
                      const Padding(
                        padding: EdgeInsets.all(32),
                        child: Center(
                          child: CircularProgressIndicator(
                            semanticsLabel: 'Loading curriculum folders',
                          ),
                        ),
                      )
                    else ...[
                      // Child Folders Grid
                      if (folders.isNotEmpty) ...[
                        Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Semantics(
                                  header: true,
                                  child: Text(
                                    node == null
                                        ? 'Schools & Faculties'
                                        : 'Folders',
                                    style: theme.textTheme.titleMedium,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Semantics(
                                  label: '${folders.length} folders',
                                  child: ExcludeSemantics(
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: theme.colorScheme.surfaceContainer,
                                        borderRadius: BorderRadius.circular(999),
                                      ),
                                      child: Text(
                                        '${folders.length}',
                                        style:
                                            theme.textTheme.labelSmall?.copyWith(
                                          fontWeight: FontWeight.w800,
                                          color:
                                              theme.colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (node == null)
                              TextButton.icon(
                                onPressed: () =>
                                    _openSuggestionDialog(SuggestionType.newFolder),
                                icon: const Icon(
                                  Icons.create_new_folder_outlined,
                                  size: 16,
                                ),
                                label: const Text('Suggest Folder'),
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        ResponsiveBentoGrid(
                          itemCount: folders.length,
                          maxItemWidth: 360,
                          spacing: 12,
                          itemBuilder: (context, idx) {
                            final child = folders[idx];
                            final subCount = catalog.visibleChildCount(child.id);
                            return _FolderGridCard(
                              node: child,
                              childCount: subCount,
                              onTap: () => context.go('/explore?node=${child.id}'),
                            );
                          },
                        ),
                        const SizedBox(height: 24),
                      ],

                      // Study Materials Section (on Course / Folder nodes or when present)
                      if (effective != null &&
                          (effective.kind == AcademicNodeKind.course ||
                              effective.kind == AcademicNodeKind.folder ||
                              vm.allMaterials.isNotEmpty)) ...[
                        Row(
                          children: [
                            Expanded(
                              child: Semantics(
                                header: true,
                                child: Text(
                                  'Study Materials',
                                  style: theme.textTheme.titleMedium,
                                ),
                              ),
                            ),
                            if (vm.isLoadingMaterials)
                              const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  semanticsLabel: 'Loading study materials',
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              FilterChip(
                                label: const Text('All'),
                                selected: vm.typeFilter == null,
                                onSelected: (_) => vm.setTypeFilter(null),
                              ),
                              const SizedBox(width: 8),
                              ...StudyMaterialType.values.map(
                                (type) => Padding(
                                  padding: const EdgeInsets.only(right: 8),
                                  child: FilterChip(
                                    label: Text(type.label),
                                    selected: vm.typeFilter == type,
                                    onSelected: (_) => vm.setTypeFilter(
                                      vm.typeFilter == type ? null : type,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        if (vm.materialsError != null && !vm.isLoadingMaterials)
                          EmptyStateCard(
                            icon: Icons.cloud_off_outlined,
                            title: 'Materials service still warming up',
                            message:
                                'Cloud Firestore needs to be enabled in Firebase Console before live materials appear here.',
                            actionLabel: 'Retry',
                            onAction: vm.reloadMaterials,
                          )
                        else if (vm.filteredMaterials.isEmpty &&
                            !vm.isLoadingMaterials)
                          EmptyStateCard(
                            icon: Icons.upload_file_outlined,
                            title: 'No notes uploaded here yet',
                            message:
                                'Help fellow LPU students by uploading compressed lecture notes, PPTs, or solved PYQs.',
                            actionLabel: 'Contribute First Note',
                            onAction: () => _openContributeFlow(effective),
                          )
                        else
                          ...vm.filteredMaterials.map(
                            (m) => Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: MaterialCard(
                                item: m,
                                isCachedOffline: vm.isMaterialCached(m.id),
                                onOpen: () => _openMaterial(m),
                                onUpvote: () async {
                                  final ok = await ensureAuthenticated(
                                    context,
                                    actionLabel: 'upvote notes',
                                  );
                                  if (!ok || !context.mounted) return;
                                  await vm.toggleUpvote(
                                    m,
                                    deps.authRepository.user.uid,
                                  );
                                },
                              ),
                            ),
                          ),
                      ] else if (folders.isEmpty && !catalog.isLoading)
                        EmptyStateCard(
                          icon: Icons.folder_open_outlined,
                          title: 'This folder is empty right now',
                          message:
                              'Schemes, semesters, or courses can be added anytime by moderators or suggested by students.',
                          actionLabel: 'Suggest Content',
                          onAction: () =>
                              _openSuggestionDialog(SuggestionType.newCourse),
                        ),

                      if (node == null) ...[
                        const SizedBox(height: 6),
                        const TrustPillarsSection(),
                      ],
                    ],
                  ],

                  const AppFooter(),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _QuickSearchPrompts extends StatelessWidget {
  const _QuickSearchPrompts({required this.onSelectQuery});
  final void Function(String query) onSelectQuery;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const terms = ['CSE306', 'INT108', 'MBA', 'Law', 'Python', 'Semester 3'];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          Text(
            'Try:',
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: 8),
          for (final t in terms)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: ActionChip(
                label: ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 32),
                  child: Text(t, textAlign: TextAlign.center),
                ),
                onPressed: () => onSelectQuery(t),
              ),
            ),
        ],
      ),
    );
  }
}

class _RecentNodesStrip extends StatelessWidget {
  const _RecentNodesStrip({
    required this.nodes,
    required this.onSelect,
  });

  final List<AcademicNode> nodes;
  final void Function(String nodeId) onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            ExcludeSemantics(
              child: Icon(
                Icons.history_rounded,
                size: 18,
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  'Pick Up Where You Left Off',
                  style: theme.textTheme.titleSmall,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: nodes
              .map(
                (n) => ActionChip(
                  avatar: Icon(
                    visualStyleForNode(
                      n,
                      fallbackPrimary: theme.colorScheme.primary,
                    ).icon,
                    size: 16,
                    color: theme.colorScheme.primary,
                  ),
                  label: Text(
                    n.code != null ? '${n.code} · ${n.title}' : n.title,
                  ),
                  onPressed: () => onSelect(n.id),
                ),
              )
              .toList(),
        ),
      ],
    );
  }
}

class _NodeHeaderCard extends StatelessWidget {
  const _NodeHeaderCard({
    required this.node,
    required this.effective,
    required this.onShare,
    required this.onSuggestFolder,
    this.onUpload,
  });

  final AcademicNode node;
  final AcademicNode? effective;
  final VoidCallback onShare;
  final VoidCallback onSuggestFolder;
  final VoidCallback? onUpload;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = visualStyleForNode(
      node,
      fallbackPrimary: theme.colorScheme.primary,
    );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Wrap(
          spacing: 14,
          runSpacing: 14,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: style.accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(style.icon, color: style.accent, size: 24),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            node.title,
                            style: theme.textTheme.headlineSmall,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            _HeaderPill(
                              label: node.kind.label,
                              color: style.accent,
                            ),
                            if (node.code != null)
                              _HeaderPill(
                                label: node.code!,
                                mono: true,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            if (node.isSymlink)
                              const _HeaderPill(
                                label: 'Shared Course',
                                color: Color(0xFF0891B2),
                              ),
                            if (effective != null && effective!.materialCount > 0)
                              _HeaderPill(
                                label: '${effective!.materialCount} starter items',
                                color: theme.colorScheme.primary,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                IconButton.outlined(
                  tooltip: 'Copy share link',
                  onPressed: onShare,
                  icon: const Icon(Icons.share_outlined, size: 18),
                ),
                OutlinedButton.icon(
                  onPressed: onSuggestFolder,
                  icon: const Icon(Icons.create_new_folder_outlined, size: 18),
                  label: const Text('Suggest Folder'),
                ),
                if (onUpload != null)
                  FilledButton.icon(
                    onPressed: onUpload,
                    icon: const Icon(Icons.upload_file_rounded, size: 18),
                    label: const Text('Upload Notes'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _HeaderPill extends StatelessWidget {
  const _HeaderPill({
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
        border: Border.all(color: color.withValues(alpha: 0.35)),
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

class _BreadcrumbBar extends StatelessWidget {
  const _BreadcrumbBar({required this.trail, required this.onNavigate});
  final List<AcademicNode> trail;
  final void Function(String? nodeId) onNavigate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          Semantics(
            button: true,
            label: 'LPU home',
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => onNavigate(null),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Row(
                    children: [
                      ExcludeSemantics(
                        child: Icon(
                          Icons.home_outlined,
                          size: 17,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Text(
                        'LPU',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          for (final item in trail) ...[
            ExcludeSemantics(
              child: Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            Semantics(
              button: true,
              selected: item.id == trail.last.id,
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => onNavigate(item.id),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Text(
                        item.code ?? item.title,
                        style: TextStyle(
                          fontWeight: item.id == trail.last.id
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: item.id == trail.last.id
                              ? theme.colorScheme.primary
                              : theme.colorScheme.onSurface,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _FolderGridCard extends StatelessWidget {
  const _FolderGridCard({
    required this.node,
    required this.childCount,
    required this.onTap,
  });

  final AcademicNode node;
  final int childCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = visualStyleForNode(
      node,
      fallbackPrimary: theme.colorScheme.primary,
    );

    final subtitleParts = <String>[
      node.kind.label,
      if (node.code != null) node.code!,
      if (childCount > 0) '$childCount ${childCount == 1 ? 'item' : 'items'}',
      if (node.blocks.syllabus?.hasContent ?? false) 'Syllabus',
    ];

    return InteractiveCard(
      accentColor: style.accent,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: style.accent.withValues(alpha: 0.13),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                style.icon,
                color: style.accent,
                size: 21,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    node.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitleParts.join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}

class _FolderListTile extends StatelessWidget {
  const _FolderListTile({required this.node, required this.onTap});
  final AcademicNode node;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = visualStyleForNode(
      node,
      fallbackPrimary: theme.colorScheme.primary,
    );
    return InteractiveCard(
      accentColor: style.accent,
      onTap: onTap,
      child: ListTile(
        leading: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: style.accent.withValues(alpha: 0.13),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(style.icon, color: style.accent, size: 20),
        ),
        title: Text(
          node.title,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          '${node.kind.label}${node.code != null ? ' · ${node.code}' : ''}',
        ),
        trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 15),
      ),
    );
  }
}
