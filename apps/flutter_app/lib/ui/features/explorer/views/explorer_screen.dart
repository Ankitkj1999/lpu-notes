import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:lpu_notes/config/app_config.dart';
import 'package:lpu_notes/domain/models/academic_node.dart';
import 'package:lpu_notes/domain/models/material_item.dart';
import 'package:lpu_notes/domain/models/suggestion_item.dart';
import 'package:lpu_notes/ui/core/widgets/app_dependencies.dart';
import 'package:lpu_notes/ui/core/widgets/auth_gate_sheet.dart';
import 'package:lpu_notes/ui/core/widgets/empty_state.dart';
import 'package:lpu_notes/ui/features/explorer/view_models/explorer_view_model.dart';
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
    if (widget.initialNodeId != oldWidget.initialNodeId &&
        widget.initialNodeId != _vm?.currentNodeId) {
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
                    decoration: const InputDecoration(labelText: 'Contribution Type'),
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
                    decoration: const InputDecoration(
                      labelText: 'Title (e.g. Semester 5 / INT404 / Unit 1–5)',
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
                if (titleCtrl.text.trim().isEmpty) return;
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

    return ListenableBuilder(
      listenable: Listenable.merge([vm, deps.catalogRepository, deps.authRepository]),
      builder: (context, _) {
        final node = vm.currentNode;
        final effective = vm.effectiveNode;
        final folders = vm.childFolders;
        final isSearching = vm.searchQuery.trim().isNotEmpty;
        final searchResults = vm.searchResults;

        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1080),
            child: RefreshIndicator(
              onRefresh: () async {
                await deps.catalogRepository.loadCatalog();
                await vm.reloadMaterials();
              },
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                children: [
                  // Global Search across 200+ streams, course codes, and folders
                  TextField(
                    controller: _searchCtrl,
                    onChanged: vm.setSearchQuery,
                    decoration: InputDecoration(
                      hintText:
                          'Search LPU streams, courses (e.g. CSE306, B.Tech, MBA, Law)...',
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: isSearching
                          ? IconButton(
                              onPressed: () {
                                _searchCtrl.clear();
                                vm.setSearchQuery('');
                              },
                              icon: const Icon(Icons.close_rounded),
                            )
                          : null,
                    ),
                  ),
                  const SizedBox(height: 16),

                  if (isSearching) ...[
                    Text(
                      'Search Results (${searchResults.length})',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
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
                    // Breadcrumbs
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

                    // Current Header
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                node?.title ?? 'Lovely Professional University',
                                style: theme.textTheme.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.4,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                node == null
                                    ? 'Select your school, stream, curriculum scheme, or semester to explore notes & syllabi.'
                                    : '${node.kind.label}'
                                        '${node.code != null ? ' · ${node.code}' : ''}'
                                        '${node.isSymlink ? ' · Shared Course' : ''}',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            OutlinedButton.icon(
                              onPressed: () =>
                                  _openSuggestionDialog(SuggestionType.newFolder),
                              icon: const Icon(Icons.create_new_folder_outlined, size: 18),
                              label: const Text('Suggest Folder'),
                            ),
                            if (effective != null &&
                                (effective.kind == AcademicNodeKind.course ||
                                    effective.kind == AcademicNodeKind.folder))
                              FilledButton.icon(
                                onPressed: () async {
                                  final ok = await ensureAuthenticated(
                                    context,
                                    actionLabel: 'upload notes',
                                  );
                                  if (ok && context.mounted) {
                                    context.push('/upload?node=${effective.id}');
                                  }
                                },
                                icon: const Icon(Icons.upload_file_rounded, size: 18),
                                label: const Text('Upload Notes'),
                              ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Optional Composable Blocks (shown ONLY when populated)
                    if (effective != null)
                      OptionalBlocksSection(
                        node: effective,
                        onContributeSyllabus: () => _openSuggestionDialog(
                          SuggestionType.syllabusUpdate,
                        ),
                      ),

                    if (deps.catalogRepository.isLoading)
                      const Padding(
                        padding: EdgeInsets.all(32),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else ...[
                      // Child Folders Grid
                      if (folders.isNotEmpty) ...[
                        Text(
                          node == null ? 'Schools & Faculties' : 'Folders',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 10),
                        LayoutBuilder(
                          builder: (context, constraints) {
                            return GridView.builder(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: folders.length,
                              gridDelegate:
                                  const SliverGridDelegateWithMaxCrossAxisExtent(
                                maxCrossAxisExtent: 340,
                                mainAxisSpacing: 10,
                                crossAxisSpacing: 10,
                                mainAxisExtent: 86,
                              ),
                              itemBuilder: (context, idx) {
                                final child = folders[idx];
                                return _FolderGridCard(
                                  node: child,
                                  onTap: () =>
                                      context.go('/explore?node=${child.id}'),
                                );
                              },
                            );
                          },
                        ),
                        const SizedBox(height: 22),
                      ],

                      // Study Materials Section (on Course / Folder nodes or when present)
                      if (effective != null &&
                          (effective.kind == AcademicNodeKind.course ||
                              effective.kind == AcademicNodeKind.folder ||
                              vm.allMaterials.isNotEmpty)) ...[
                        Row(
                          children: [
                            Text(
                              'Study Materials',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const Spacer(),
                            if (vm.isLoadingMaterials)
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
                            onAction: () async {
                              final ok = await ensureAuthenticated(
                                context,
                                actionLabel: 'upload notes',
                              );
                              if (ok && context.mounted) {
                                context.push('/upload?node=${effective.id}');
                              }
                            },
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
                      ] else if (folders.isEmpty && !deps.catalogRepository.isLoading)
                        EmptyStateCard(
                          icon: Icons.folder_open_outlined,
                          title: 'This folder is empty right now',
                          message:
                              'Schemes, semesters, or courses can be added anytime by moderators or suggested by students.',
                          actionLabel: 'Suggest Content',
                          onAction: () =>
                              _openSuggestionDialog(SuggestionType.newCourse),
                        ),
                    ],
                  ],
                ],
              ),
            ),
          ),
        );
      },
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
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => onNavigate(null),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Row(
                children: [
                  Icon(Icons.home_outlined, size: 17, color: theme.colorScheme.primary),
                  const SizedBox(width: 4),
                  const Text('LPU', style: TextStyle(fontWeight: FontWeight.w700)),
                ],
              ),
            ),
          ),
          for (final item in trail) ...[
            Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => onNavigate(item.id),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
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
          ],
        ],
      ),
    );
  }
}

class _FolderGridCard extends StatelessWidget {
  const _FolderGridCard({required this.node, required this.onTap});
  final AcademicNode node;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  _iconForKind(node.kind, isSymlink: node.isSymlink),
                  color: theme.colorScheme.primary,
                  size: 20,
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
                    const SizedBox(height: 3),
                    Text(
                      '${node.kind.label}'
                      '${node.code != null ? ' · ${node.code}' : ''}',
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
      ),
    );
  }

  IconData _iconForKind(AcademicNodeKind kind, {bool isSymlink = false}) {
    if (isSymlink) return Icons.link_rounded;
    return switch (kind) {
      AcademicNodeKind.school => Icons.account_balance_outlined,
      AcademicNodeKind.program => Icons.school_outlined,
      AcademicNodeKind.scheme => Icons.layers_outlined,
      AcademicNodeKind.semester => Icons.calendar_view_week_outlined,
      AcademicNodeKind.course => Icons.menu_book_outlined,
      AcademicNodeKind.folder => Icons.folder_outlined,
    };
  }
}

class _FolderListTile extends StatelessWidget {
  const _FolderListTile({required this.node, required this.onTap});
  final AcademicNode node;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: const Icon(Icons.folder_open_rounded),
        title: Text(
          node.title,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          '${node.kind.label}${node.code != null ? ' · ${node.code}' : ''}',
        ),
        trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 15),
        onTap: onTap,
      ),
    );
  }
}
