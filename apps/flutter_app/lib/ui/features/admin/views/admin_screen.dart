import 'package:flutter/material.dart';

import 'package:lpu_notes/config/app_config.dart';
import 'package:lpu_notes/domain/models/app_announcement.dart';
import 'package:lpu_notes/domain/models/course_models.dart';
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
            content: Text('Published $count courses to Cloudflare R2 Edge Cache!'),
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

  Future<void> _openAnnouncementDialog() async {
    final deps = AppScope.of(context);
    final titleCtrl = TextEditingController();
    final bodyCtrl = TextEditingController();
    final actionLabelCtrl = TextEditingController();
    final actionRouteCtrl = TextEditingController();
    var kind = AnnouncementKind.materials;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Publish In-App Notification'),
          content: SizedBox(
            width: (MediaQuery.sizeOf(ctx).width - 80).clamp(240.0, 440.0),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<AnnouncementKind>(
                    initialValue: kind,
                    decoration: const InputDecoration(labelText: 'Category'),
                    items: AnnouncementKind.values
                        .map(
                          (k) => DropdownMenuItem(
                            value: k,
                            child: Text(k.label),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setDialogState(() => kind = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: titleCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Title',
                      hintText: 'New CSE Notes Added',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: bodyCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Message',
                      hintText: 'CSE101, CSE202, and CSE306 notes & PYQs are live.',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: actionLabelCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Button Label (optional)',
                      hintText: 'Open CSE101',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: actionRouteCtrl,
                    decoration: const InputDecoration(
                      labelText: 'In-App Route (optional)',
                      hintText: '/course/CSE101 or /explore',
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
                final body = bodyCtrl.text.trim();
                if (title.isEmpty || body.isEmpty) return;
                try {
                  await deps.announcementRepository.publishAnnouncement(
                    title: title,
                    body: body,
                    kind: kind,
                    createdByUid: deps.authRepository.user.uid,
                    actionLabel: actionLabelCtrl.text,
                    actionRoute: actionRouteCtrl.text,
                  );
                  if (ctx.mounted) Navigator.of(ctx).pop();
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Notification published to all users.'),
                      ),
                    );
                  }
                } catch (e) {
                  if (ctx.mounted) {
                    ScaffoldMessenger.of(ctx).showSnackBar(
                      SnackBar(content: Text('Failed: $e')),
                    );
                  }
                }
              },
              child: const Text('Publish'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openCourseEditor({CourseItem? existing}) async {
    final deps = AppScope.of(context);
    final codeCtrl = TextEditingController(text: existing?.code ?? '');
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final categoryCtrl = TextEditingController(
      text: existing?.subjectCategory ?? 'Computer Science (CSE)',
    );
    final creditsCtrl = TextEditingController(
      text: existing?.credits?.toString() ?? '',
    );
    final ltpCtrl = TextEditingController(text: existing?.ltp ?? '');
    var schoolId = existing?.schoolId ?? 'school_cse';
    var isVisible = existing?.isVisible ?? true;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'Add Course' : 'Edit ${existing.code}'),
          content: SizedBox(
            width: (MediaQuery.sizeOf(ctx).width - 80).clamp(240.0, 440.0),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: codeCtrl,
                    enabled: existing == null,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(
                      labelText: 'Course Code *',
                      hintText: 'e.g. CSE306',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: titleCtrl,
                    decoration: const InputDecoration(labelText: 'Course Title *'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: categoryCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Subject Category *',
                      hintText: 'e.g. Computer Science (CSE)',
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: schoolId,
                    decoration: const InputDecoration(labelText: 'School'),
                    items: deps.catalogRepository.schools
                        .map(
                          (s) => DropdownMenuItem(
                            value: s.id,
                            child: Text(s.shortName),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setDialogState(() => schoolId = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  LayoutBuilder(
                    builder: (context, fieldConstraints) {
                      final creditsField = TextField(
                        controller: creditsCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Credits (optional)',
                        ),
                      );
                      final ltpField = TextField(
                        controller: ltpCtrl,
                        decoration: const InputDecoration(
                          labelText: 'L-T-P (optional)',
                          hintText: 'e.g. 3-0-2',
                        ),
                      );
                      if (fieldConstraints.maxWidth < 320) {
                        return Column(
                          children: [
                            creditsField,
                            const SizedBox(height: 10),
                            ltpField,
                          ],
                        );
                      }
                      return Row(
                        children: [
                          Expanded(child: creditsField),
                          const SizedBox(width: 10),
                          Expanded(child: ltpField),
                        ],
                      );
                    },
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
                final code = codeCtrl.text.trim().toUpperCase();
                final title = titleCtrl.text.trim();
                final category = categoryCtrl.text.trim();
                if (code.isEmpty || title.isEmpty || category.isEmpty) return;

                final course = CourseItem(
                  code: code,
                  title: title,
                  prefix: code.replaceAll(RegExp(r'\d.*$'), ''),
                  subjectCategory: category,
                  schoolId: schoolId,
                  credits: int.tryParse(creditsCtrl.text.trim()),
                  ltp: ltpCtrl.text.trim().isEmpty ? null : ltpCtrl.text.trim(),
                  semesterHint: existing?.semesterHint,
                  syllabusPdfCount: existing?.syllabusPdfCount ?? 0,
                  syllabusSourceTag: existing?.syllabusSourceTag,
                  isVisible: isVisible,
                  materialCount: existing?.materialCount ?? 0,
                );

                await deps.catalogRepository.upsertCourse(
                  course,
                  actorUid: deps.authRepository.user.uid,
                );
                if (ctx.mounted) Navigator.of(ctx).pop();
              },
              child: const Text('Save Course'),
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
                'Sign in with a Moderator or Admin account to add or edit courses and publish the R2 catalog snapshot.',
          ),
        ),
      );
    }

    return ListenableBuilder(
      listenable: deps.catalogRepository,
      builder: (context, _) {
        final courses = deps.catalogRepository.courses;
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
                          'Course Catalog CMS',
                          style: Theme.of(context)
                              .textTheme
                              .headlineSmall
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        Text(
                          '${courses.length} flat courses · ${deps.catalogRepository.curricula.length} curricula loaded',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: _openAnnouncementDialog,
                          icon: const Icon(Icons.campaign_outlined),
                          label: const Text('Post Notification'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => _openCourseEditor(),
                          icon: const Icon(Icons.add_rounded),
                          label: const Text('Add Course'),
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
                ListenableBuilder(
                  listenable: deps.announcementRepository,
                  builder: (context, _) {
                    final active = deps.announcementRepository.activeAnnouncements;
                    if (active.isEmpty) return const SizedBox.shrink();
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Active In-App Notifications (${active.length})',
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                        const SizedBox(height: 8),
                        ...active.map(
                          (item) => Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Card(
                              child: ListTile(
                                leading: const Icon(Icons.campaign_outlined),
                                title: Text(
                                  item.title,
                                  style: const TextStyle(fontWeight: FontWeight.w700),
                                ),
                                subtitle: Text('${item.kind.label} · ${item.body}'),
                                trailing: IconButton(
                                  tooltip: 'Deactivate notification',
                                  icon: const Icon(Icons.visibility_off_outlined),
                                  onPressed: () => deps.announcementRepository
                                      .deactivateAnnouncement(item.id),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                    );
                  },
                ),
                ...courses.take(200).map(
                      (course) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Card(
                          child: ListTile(
                            title: Text(
                              '${course.code} · ${course.title}',
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            subtitle: Text(
                              '${course.subjectCategory}'
                              '${course.credits != null ? ' · ${course.credits} cr' : ''}',
                            ),
                            trailing: IconButton(
                              icon: const Icon(Icons.edit_outlined),
                              onPressed: () => _openCourseEditor(existing: course),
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
