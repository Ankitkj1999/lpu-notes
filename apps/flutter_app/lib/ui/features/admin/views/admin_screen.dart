import 'package:flutter/material.dart';

import 'package:lpu_notes/config/app_config.dart';
import 'package:lpu_notes/domain/models/academic_node.dart';
import 'package:lpu_notes/ui/core/widgets/app_dependencies.dart';
import 'package:lpu_notes/ui/core/widgets/empty_state.dart';

class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  bool _publishing = false;

  Future<void> _publishSnapshot() async {
    final deps = AppScope.of(context);
    if (!AppConfig.isWorkerConfigured) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Worker URL is not configured in this build.'),
        ),
      );
      return;
    }

    setState(() => _publishing = true);
    try {
      final token = await deps.authRepository.getIdToken(forceRefresh: true);
      if (token == null) return;
      final count = await deps.catalogRepository.publishSnapshot(idToken: token);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Published $count nodes to Cloudflare R2 Edge Cache!'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Publish failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _publishing = false);
    }
  }

  Future<void> _openNodeEditor({AcademicNode? existing}) async {
    final deps = AppScope.of(context);
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final codeCtrl = TextEditingController(text: existing?.code ?? '');
    final parentCtrl = TextEditingController(text: existing?.parentId ?? '');
    final linkCtrl = TextEditingController(text: existing?.linkTargetId ?? '');
    final noticeCtrl = TextEditingController(
      text: existing?.blocks.notice?.body ?? '',
    );
    var kind = existing?.kind ?? AcademicNodeKind.course;
    final order = existing?.order ?? 1;
    var isVisible = existing?.isVisible ?? true;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'Create Academic Node' : 'Edit Node'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<AcademicNodeKind>(
                    initialValue: kind,
                    decoration: const InputDecoration(labelText: 'Folder Type'),
                    items: AcademicNodeKind.values
                        .map(
                          (k) => DropdownMenuItem(value: k, child: Text(k.label)),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setDialogState(() => kind = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: titleCtrl,
                    decoration: const InputDecoration(labelText: 'Title *'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: codeCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Course / Program Code (optional)',
                      hintText: 'e.g. CSE306 or P132',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: parentCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Parent Node ID (blank for top-level School)',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: linkCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Symlink Target ID (optional shared course)',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: noticeCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Optional Notice Block',
                    ),
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Visible in public catalog'),
                    value: isVisible,
                    onChanged: (v) => setDialogState(() => isVisible = v),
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

                final slugBase = title
                    .toLowerCase()
                    .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
                    .replaceAll(RegExp(r'^-|-$'), '');
                final slug = slugBase.isEmpty ? 'node' : slugBase;
                final id = existing?.id ??
                    '${kind.value}_${slug}_${DateTime.now().millisecondsSinceEpoch % 100000}';
                final parentId = parentCtrl.text.trim().isEmpty
                    ? null
                    : parentCtrl.text.trim();
                final linkTarget = linkCtrl.text.trim().isEmpty
                    ? null
                    : linkCtrl.text.trim();
                final noticeBody = noticeCtrl.text.trim();

                final node = AcademicNode(
                  id: id,
                  parentId: parentId,
                  kind: kind,
                  title: title,
                  code: codeCtrl.text.trim().isEmpty
                      ? null
                      : codeCtrl.text.trim(),
                  slug: existing?.slug.isNotEmpty == true ? existing!.slug : slug,
                  order: order,
                  pathIds: existing?.pathIds ?? const [],
                  linkTargetId: linkTarget,
                  blocks: NodeBlocks(
                    syllabus: existing?.blocks.syllabus,
                    info: existing?.blocks.info,
                    notice: noticeBody.isEmpty
                        ? null
                        : NoticeBlock(title: 'Note', body: noticeBody),
                  ),
                  isVisible: isVisible,
                  materialCount: existing?.materialCount ?? 0,
                );

                await deps.catalogRepository.upsertNode(
                  node,
                  actorUid: deps.authRepository.user.uid,
                );
                if (ctx.mounted) Navigator.of(ctx).pop();
              },
              child: const Text('Save Node'),
            ),
          ],
        ),
      ),
    );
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
            icon: Icons.tune_outlined,
            title: 'Admin / Moderator CMS',
            message:
                'Sign in with a Moderator or Admin account to dynamically add/edit programs, schemes, semesters, courses, and optional blocks.',
          ),
        ),
      );
    }

    return ListenableBuilder(
      listenable: deps.catalogRepository,
      builder: (context, _) {
        final nodes = deps.catalogRepository.allNodes;
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1020),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Dynamic Curriculum CMS',
                          style: Theme.of(context)
                              .textTheme
                              .headlineSmall
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        Text(
                          '${nodes.length} nodes loaded · Supports Schemes with Semesters, Symlinks & Optional Blocks',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () => _openNodeEditor(),
                          icon: const Icon(Icons.add_rounded),
                          label: const Text('New Folder / Course'),
                        ),
                        FilledButton.icon(
                          onPressed: _publishing ? null : _publishSnapshot,
                          icon: _publishing
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.cloud_done_outlined),
                          label: const Text('Publish Snapshot to R2'),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                ...nodes.take(120).map(
                      (node) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Card(
                          child: ListTile(
                            title: Text(
                              node.title,
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            subtitle: Text(
                              '${node.kind.label} · id: ${node.id}'
                              '${node.parentId != null ? ' · parent: ${node.parentId}' : ''}'
                              '${node.isSymlink ? ' · symlink -> ${node.linkTargetId}' : ''}',
                            ),
                            trailing: IconButton(
                              icon: const Icon(Icons.edit_outlined),
                              onPressed: () => _openNodeEditor(existing: node),
                            ),
                          ),
                        ),
                      ),
                    ),
              ],
            ),
          ),
        );
      },
    );
  }
}
