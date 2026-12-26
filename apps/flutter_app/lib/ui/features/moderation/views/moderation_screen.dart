import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:lpu_notes/domain/models/material_item.dart';
import 'package:lpu_notes/domain/models/suggestion_item.dart';
import 'package:lpu_notes/ui/core/widgets/app_dependencies.dart';
import 'package:lpu_notes/ui/core/widgets/assign_folder_dialog.dart';
import 'package:lpu_notes/ui/core/widgets/empty_state.dart';

class ModerationScreen extends StatefulWidget {
  const ModerationScreen({super.key});

  @override
  State<ModerationScreen> createState() => _ModerationScreenState();
}

class _ModerationScreenState extends State<ModerationScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  bool _loading = true;
  List<MaterialItem> _pendingMaterials = const [];
  List<SuggestionItem> _suggestions = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    setState(() => _loading = true);
    try {
      final deps = AppScope.of(context);
      final mats = await deps.materialRepository.listPendingModeration();
      final sugs = await deps.catalogRepository.fetchPendingSuggestions();
      if (!mounted) return;
      setState(() {
        _pendingMaterials = mats;
        _suggestions = sugs;
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _moderate(MaterialItem item, String action) async {
    String? reason;
    if (action == 'reject') {
      final ctrl = TextEditingController();
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Reject & Delete from R2'),
          content: TextField(
            controller: ctrl,
            decoration: const InputDecoration(
              labelText: 'Rejection reason for uploader',
              hintText: 'e.g. Blurry pages or duplicate syllabus',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Reject'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
      reason = ctrl.text.trim().isEmpty ? null : ctrl.text.trim();
    }

    if (!mounted) return;
    final deps = AppScope.of(context);
    final idToken = await deps.authRepository.getIdToken(forceRefresh: true);
    if (idToken == null) return;

    await deps.materialRepository.moderate(
      materialId: item.id,
      action: action,
      idToken: idToken,
      rejectionReason: reason,
    );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            action == 'approve'
                ? 'Published "${item.title}"'
                : 'Rejected and deleted from R2 storage.',
          ),
        ),
      );
      await _refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final deps = AppScope.of(context);
    final user = deps.authRepository.user;

    if (!user.role.canModerate) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: EmptyStateCard(
            icon: Icons.admin_panel_settings_outlined,
            title: 'Moderator Access Required',
            message:
                'Sign in with a Moderator or Admin account to review pending uploads and course requests.',
          ),
        ),
      );
    }

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 960),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Moderation Queue',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    onPressed: _refresh,
                    icon: const Icon(Icons.refresh_rounded),
                    tooltip: 'Refresh Queue',
                  ),
                ],
              ),
            ),
            TabBar(
              controller: _tabs,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              tabs: [
                Tab(text: 'Pending Files (${_pendingMaterials.length})'),
                Tab(text: 'Course Requests (${_suggestions.length})'),
              ],
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : TabBarView(
                      controller: _tabs,
                      children: [
                        _buildMaterialsList(),
                        _buildSuggestionsList(),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMaterialsList() {
    if (_pendingMaterials.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: EmptyStateCard(
          icon: Icons.verified_outlined,
          title: 'All caught up!',
          message: 'No pending student uploads waiting for review.',
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(20),
      itemCount: _pendingMaterials.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, idx) {
        final item = _pendingMaterials[idx];
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${item.courseCode} · ${item.title}',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${item.type.label} · ${item.formatBadgeLabel} · '
                  '${item.formattedSize} · By ${item.uploaderName}'
                  '${item.folderLabel != null ? ' · Folder: ${item.folderLabel}' : ''}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () =>
                          context.push('/reader/${item.id}', extra: item),
                      icon: const Icon(Icons.visibility_outlined, size: 18),
                      label: Text(
                        item.isInlineViewable ? 'Inspect File' : 'Open / Download',
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final res = await showAssignFolderDialog(
                          context,
                          item: item,
                        );
                        if (res == null || !context.mounted) return;
                        final deps = AppScope.of(context);
                        await deps.materialRepository.updateMaterialFolder(
                          materialId: item.id,
                          reviewerUid: deps.authRepository.user.uid,
                          folder: res.folder,
                          unit: res.unit,
                          unitTitle: res.unitTitle,
                        );
                        if (!mounted) return;
                        setState(() {
                          _pendingMaterials = _pendingMaterials.map((m) {
                            if (m.id != item.id) return m;
                            return m.copyWith(
                              folder: res.folder,
                              clearFolder: res.folder == null,
                              unit: res.unit,
                              clearUnit: res.unit == null,
                              unitTitle: res.unitTitle,
                              clearUnitTitle: res.unitTitle == null,
                            );
                          }).toList();
                        });
                      },
                      icon: const Icon(Icons.drive_file_move_outlined, size: 18),
                      label: const Text('Folder'),
                    ),
                    FilledButton.icon(
                      onPressed: () => _moderate(item, 'approve'),
                      icon: const Icon(Icons.check_rounded, size: 18),
                      label: const Text('Approve'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _moderate(item, 'reject'),
                      icon: const Icon(Icons.delete_outline, size: 18),
                      label: const Text('Reject & Delete'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildSuggestionsList() {
    if (_suggestions.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: EmptyStateCard(
          icon: Icons.lightbulb_outline,
          title: 'No pending requests',
          message: 'Missing course and curriculum requests appear here.',
        ),
      );
    }

    final deps = AppScope.of(context);
    return ListView.separated(
      padding: const EdgeInsets.all(20),
      itemCount: _suggestions.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, idx) {
        final sug = _suggestions[idx];
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${sug.suggestionType.label}: ${sug.title}',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                if (sug.details.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(sug.details),
                ],
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    FilledButton.tonal(
                      onPressed: () async {
                        await deps.catalogRepository.reviewSuggestion(
                          suggestionId: sug.id,
                          approve: true,
                          reviewerUid: deps.authRepository.user.uid,
                        );
                        await _refresh();
                      },
                      child: const Text('Mark Approved'),
                    ),
                    TextButton(
                      onPressed: () async {
                        await deps.catalogRepository.reviewSuggestion(
                          suggestionId: sug.id,
                          approve: false,
                          reviewerUid: deps.authRepository.user.uid,
                        );
                        await _refresh();
                      },
                      child: const Text('Dismiss'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
