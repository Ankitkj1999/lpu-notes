import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:lpu_notes/domain/models/material_item.dart';
import 'package:lpu_notes/ui/core/widgets/app_dependencies.dart';
import 'package:lpu_notes/ui/core/widgets/auth_gate_sheet.dart';
import 'package:lpu_notes/ui/core/widgets/sticky_footer_scroll_view.dart';
import 'package:lpu_notes/ui/features/upload/view_models/upload_view_model.dart';

class UploadScreen extends StatefulWidget {
  const UploadScreen({
    super.key,
    this.initialCourseCode,
    this.initialType,
  });

  final String? initialCourseCode;
  final String? initialType;

  @override
  State<UploadScreen> createState() => _UploadScreenState();
}

class _UploadScreenState extends State<UploadScreen> {
  UploadViewModel? _vm;
  late final TextEditingController _courseCtrl = TextEditingController(
    text: (widget.initialCourseCode ?? '').trim().toUpperCase(),
  );
  final TextEditingController _titleCtrl = TextEditingController();
  final TextEditingController _termCtrl = TextEditingController();
  final TextEditingController _folderCtrl = TextEditingController();
  final TextEditingController _descCtrl = TextEditingController();
  String? _lastSuggestedTitle;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_vm == null) {
      final deps = AppScope.of(context);
      _vm = UploadViewModel(
        catalogRepo: deps.catalogRepository,
        materialRepo: deps.materialRepository,
        authRepo: deps.authRepository,
        initialCourseCode: widget.initialCourseCode,
        initialType: widget.initialType != null
            ? StudyMaterialType.fromValue(widget.initialType)
            : null,
      );
    }
  }

  @override
  void didUpdateWidget(covariant UploadScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final vm = _vm;
    if (vm == null) return;
    final courseChanged = widget.initialCourseCode != oldWidget.initialCourseCode;
    final typeChanged =
        widget.initialType != oldWidget.initialType && widget.initialType != null;
    if (!courseChanged && !typeChanged) return;

    final nextCode = (widget.initialCourseCode ?? '').trim().toUpperCase();
    if (courseChanged && _courseCtrl.text != nextCode) {
      _courseCtrl.text = nextCode;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (courseChanged) vm.setCourseCode(nextCode);
      if (typeChanged) vm.setType(StudyMaterialType.fromValue(widget.initialType));
    });
  }

  @override
  void dispose() {
    _courseCtrl.dispose();
    _titleCtrl.dispose();
    _termCtrl.dispose();
    _folderCtrl.dispose();
    _descCtrl.dispose();
    _vm?.dispose();
    super.dispose();
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(0)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final vm = _vm!;
    final deps = AppScope.of(context);
    final theme = Theme.of(context);

    return ListenableBuilder(
      listenable: Listenable.merge([vm, deps.catalogRepository]),
      builder: (context, _) {
        if (vm.suggestedTitle != null &&
            vm.suggestedTitle != _lastSuggestedTitle) {
          _lastSuggestedTitle = vm.suggestedTitle;
          if (_titleCtrl.text.trim().isEmpty) {
            _titleCtrl.text = vm.suggestedTitle!;
          }
        }

        final matchedCourse = vm.courseCode.isNotEmpty
            ? deps.catalogRepository.getCourse(vm.courseCode)
            : null;
        final quickSuggestions = vm.courseCode.isEmpty
            ? const <String>[]
            : vm.matchingCourseSuggestions(vm.courseCode);

        return StickyFooterScrollView(
          maxWidth: 720,
          children: [
                Semantics(
                  header: true,
                  child: Text(
                    'Contribute Study Material',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Share PDFs, faculty PowerPoints, Word docs, handwritten photos, '
                  'or syllabi directly from your device. Files go straight to our '
                  'moderated Cloudflare R2 queue — no email attachments needed.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 18),

                // Step 1: Pick File(s)
                Text(
                  '1. Choose file(s)',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    FilledButton.tonalIcon(
                      onPressed: vm.isProcessing ? null : vm.pickAnyDocument,
                      icon: const Icon(Icons.attach_file_rounded, size: 18),
                      label: const Text('Pick PDF, PPT, DOC, TXT or Image'),
                    ),
                    OutlinedButton.icon(
                      onPressed: vm.isProcessing ? null : vm.pickNoteImages,
                      icon: const Icon(Icons.photo_library_outlined, size: 18),
                      label: const Text('Handwritten Photos / Scans'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                if (vm.isProcessing)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(18),
                      child: Row(
                        children: [
                          CircularProgressIndicator(),
                          SizedBox(width: 14),
                          Expanded(
                            child: Text('Preparing & optimizing file on your device...'),
                          ),
                        ],
                      ),
                    ),
                  ),

                if (vm.preparedBytes != null && !vm.isProcessing) ...[
                  Card(
                    color: theme.colorScheme.surfaceContainerLow,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.primaryContainer,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  vm.fileExt.toUpperCase(),
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.onPrimaryContainer,
                                    fontWeight: FontWeight.w800,
                                    fontFamily: 'monospace',
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  vm.sourceName ?? 'Selected file',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            vm.format == MaterialFormat.pdf
                                ? '${vm.pageCount} page(s) · '
                                    'Original: ${_formatBytes(vm.originalBytes)} -> '
                                    'Upload: ${_formatBytes(vm.preparedSizeBytes)}'
                                    '${vm.savedRatio > 0.03 ? ' (Saved ${(vm.savedRatio * 100).round()}%)' : ''}'
                                : 'Size: ${_formatBytes(vm.preparedSizeBytes)} · '
                                    '${vm.format == MaterialFormat.office ? 'Uploaded in original format for web/app download' : 'Ready to view inline & download'}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          if (vm.hasImagesSource)
                            SwitchListTile.adaptive(
                              contentPadding: EdgeInsets.zero,
                              title: const Text('Bundle photos into 1 compact PDF'),
                              subtitle: const Text(
                                'Recommended for multi-page handwritten notes.',
                              ),
                              value: vm.bundleImagesAsPdf,
                              onChanged: vm.setBundleImagesAsPdf,
                            ),
                          if (vm.isPdfMode &&
                              (vm.inspection == null ||
                                  vm.inspection!.shouldRecommendScanOptimization))
                            SwitchListTile.adaptive(
                              contentPadding: EdgeInsets.zero,
                              title: const Text('Optimize scanned image size'),
                              value: vm.optimizeScan,
                              onChanged: vm.setOptimizeScan,
                            ),
                          if (vm.isPdfMode || vm.hasImagesSource)
                            SwitchListTile.adaptive(
                              contentPadding: EdgeInsets.zero,
                              title: const Text('High-contrast grayscale'),
                              subtitle: const Text('Great for notebook photos.'),
                              value: vm.grayscale,
                              onChanged: vm.setGrayscale,
                            ),
                        ],
                      ),
                    ),
                  ),
                ],

                if (vm.duplicateTitle != null) ...[
                  const SizedBox(height: 10),
                  Card(
                    color: theme.colorScheme.errorContainer,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Text(
                        'Duplicate detected: "${vm.duplicateTitle}" with the same file hash already exists for ${vm.courseCode}.',
                        style: TextStyle(
                          color: theme.colorScheme.onErrorContainer,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],

                const SizedBox(height: 18),

                // Step 2: Course & Metadata
                Text(
                  '2. Add details',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _courseCtrl,
                  textCapitalization: TextCapitalization.characters,
                  onChanged: vm.setCourseCode,
                  decoration: InputDecoration(
                    labelText: 'Course Code *',
                    hintText: 'e.g. CSE306, INT108, MTH174',
                    helperText: matchedCourse != null
                        ? 'Matched: ${matchedCourse.title}'
                        : 'Type an existing code or a new one if missing.',
                  ),
                ),
                if (matchedCourse == null && quickSuggestions.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: quickSuggestions
                        .map(
                          (code) => ActionChip(
                            label: Text(code),
                            onPressed: () {
                              _courseCtrl.text = code;
                              vm.setCourseCode(code);
                            },
                          ),
                        )
                        .toList(),
                  ),
                ],
                const SizedBox(height: 12),
                DropdownButtonFormField<StudyMaterialType>(
                  initialValue: vm.type,
                  decoration: const InputDecoration(labelText: 'Document Category *'),
                  items: StudyMaterialType.values
                      .map(
                        (t) => DropdownMenuItem(value: t, child: Text(t.label)),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) vm.setType(v);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Title *',
                    hintText: 'e.g. Unit 1–3 Lecture Notes / 2026-27 Syllabus',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _termCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Term / Year (optional)',
                    hintText: 'e.g. 2026-27 or 2025 Scheme',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _folderCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Folder / Unit (optional)',
                    hintText: 'e.g. Unit 1, Faculty Slides, or Mid-Term Prep',
                  ),
                ),
                if (vm.type != StudyMaterialType.syllabus) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (var u = 1; u <= 6; u++)
                        ActionChip(
                          label: Text('Unit $u'),
                          visualDensity: VisualDensity.compact,
                          onPressed: () {
                            _folderCtrl.text = 'Unit $u';
                          },
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                TextField(
                  controller: _descCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Short Description (optional)',
                    hintText: 'Topics covered, faculty section, or exam type',
                  ),
                ),

                if (vm.error != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    vm.error!,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ],

                const SizedBox(height: 20),
                SizedBox(
                  height: 50,
                  child: FilledButton.icon(
                    onPressed: (vm.preparedBytes == null ||
                            vm.isProcessing ||
                            vm.isUploading ||
                            vm.duplicateTitle != null)
                        ? null
                        : () async {
                            final messenger = ScaffoldMessenger.of(context);
                            if (vm.courseCode.isEmpty) {
                              messenger.showSnackBar(
                                const SnackBar(
                                  content: Text('Please enter a course code.'),
                                ),
                              );
                              return;
                            }
                            if (_titleCtrl.text.trim().isEmpty) {
                              messenger.showSnackBar(
                                const SnackBar(
                                  content: Text('Please enter a document title.'),
                                ),
                              );
                              return;
                            }
                            final okAuth = await ensureAuthenticated(
                              context,
                              actionLabel: 'submit study material',
                            );
                            if (!okAuth || !mounted) return;
                            final ok = await vm.submit(
                              title: _titleCtrl.text.trim(),
                              description: _descCtrl.text.trim().isEmpty
                                  ? null
                                  : _descCtrl.text.trim(),
                              term: _termCtrl.text.trim().isEmpty
                                  ? null
                                  : _termCtrl.text.trim(),
                              folderInput: _folderCtrl.text.trim().isEmpty
                                  ? null
                                  : _folderCtrl.text.trim(),
                            );
                            if (ok && context.mounted) {
                              unawaited(
                                deps.analyticsService.logMaterialUploaded(
                                  courseCode: vm.courseCode,
                                  type: vm.type,
                                  format: vm.format,
                                  sizeBytes: vm.preparedSizeBytes,
                                ),
                              );
                              messenger.showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Uploaded to review queue! Thank you for contributing.',
                                  ),
                                ),
                              );
                              context.go('/course/${vm.courseCode}');
                            }
                          },
                    icon: vm.isUploading
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.cloud_upload_outlined),
                    label: const Text('Submit to Review Queue'),
                  ),
                ),
              ],
        );
      },
    );
  }
}
