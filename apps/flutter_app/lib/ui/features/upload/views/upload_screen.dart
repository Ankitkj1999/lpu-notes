import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:lpu_notes/domain/models/material_item.dart';
import 'package:lpu_notes/ui/core/widgets/app_dependencies.dart';
import 'package:lpu_notes/ui/features/upload/view_models/upload_view_model.dart';

class UploadScreen extends StatefulWidget {
  const UploadScreen({super.key, required this.targetNodeId});
  final String targetNodeId;

  @override
  State<UploadScreen> createState() => _UploadScreenState();
}

class _UploadScreenState extends State<UploadScreen> {
  UploadViewModel? _vm;
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_vm == null) {
      final deps = AppScope.of(context);
      _vm = UploadViewModel(
        targetNodeId: widget.targetNodeId,
        catalogRepo: deps.catalogRepository,
        materialRepo: deps.materialRepository,
        authRepo: deps.authRepository,
      );
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _vm?.dispose();
    super.dispose();
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(0)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final vm = _vm!;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Upload Study Material')),
      body: ListenableBuilder(
        listenable: vm,
        builder: (context, _) {
          final node = vm.targetNode;
          final ready = vm.prepared;
          final inspect = vm.inspection;

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Card(
                    color: theme.colorScheme.surfaceContainerLow,
                    child: ListTile(
                      leading: Icon(
                        Icons.folder_outlined,
                        color: theme.colorScheme.primary,
                      ),
                      title: Text(
                        node?.title ?? 'Selected Subject / Folder',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        '${node?.kind.label ?? 'Target'}'
                        '${node?.code != null ? ' · ${node!.code}' : ''}'
                        ' · Reviewed by moderators before public listing',
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Source Pickers (PDF or Photos->PDF)
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: vm.isProcessing ? null : vm.pickPdfFile,
                          icon: const Icon(Icons.picture_as_pdf_outlined),
                          label: const Text('Select PDF'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: vm.isProcessing ? null : vm.pickNoteImages,
                          icon: const Icon(Icons.photo_library_outlined),
                          label: const Text('Photos -> Compact PDF'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  if (vm.isProcessing)
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(20),
                        child: Row(
                          children: [
                            CircularProgressIndicator(),
                            SizedBox(width: 16),
                            Expanded(
                              child: Text(
                                'Inspecting & optimizing size on your device...',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                  if (ready != null && !vm.isProcessing) ...[
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              vm.sourceName ?? 'Prepared PDF',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '${ready.pageCount} pages · '
                              'Original: ${_formatBytes(ready.originalBytes)} -> '
                              'Upload Size: ${_formatBytes(ready.optimizedBytes)}'
                              '${ready.savedRatio > 0.03 ? ' (Saved ${(ready.savedRatio * 100).round()}%!)' : ''}',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: ready.savedRatio > 0.05
                                    ? Colors.green.shade700
                                    : theme.colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (inspect != null && !inspect.isLikelyScanned)
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  'Digital vector PDF detected — sharp selectable text preserved.',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            const SizedBox(height: 10),
                            if (inspect == null ||
                                inspect.shouldRecommendScanOptimization)
                              SwitchListTile.adaptive(
                                contentPadding: EdgeInsets.zero,
                                title: const Text('Optimize scanned image size'),
                                subtitle: const Text(
                                  'Reduces bloated scan size for faster loading & lower R2 storage.',
                                ),
                                value: vm.optimizeScan,
                                onChanged: vm.setOptimizeScan,
                              ),
                            SwitchListTile.adaptive(
                              contentPadding: EdgeInsets.zero,
                              title: const Text('High-contrast grayscale'),
                              subtitle: const Text(
                                'Great for handwritten notebook photos.',
                              ),
                              value: vm.grayscale,
                              onChanged: vm.setGrayscale,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],

                  if (vm.duplicateTitle != null)
                    Card(
                      color: theme.colorScheme.errorContainer,
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Text(
                          'Duplicate detected: "${vm.duplicateTitle}" with the exact same SHA-256 hash is already in this folder.',
                          style: TextStyle(
                            color: theme.colorScheme.onErrorContainer,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),

                  if (vm.error != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      vm.error!,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ],
                  const SizedBox(height: 16),

                  DropdownButtonFormField<StudyMaterialType>(
                    initialValue: vm.type,
                    decoration: const InputDecoration(labelText: 'Material Type'),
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
                      labelText: 'Document Title *',
                      hintText: 'e.g. Unit 1–3 Complete Handwritten Notes',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _descCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Short Description (optional)',
                      hintText: 'Topics covered, faculty section, or exam term',
                    ),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    height: 48,
                    child: FilledButton.icon(
                      onPressed: (ready == null ||
                              vm.isProcessing ||
                              vm.isUploading ||
                              vm.duplicateTitle != null)
                          ? null
                          : () async {
                              if (_titleCtrl.text.trim().isEmpty) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Please enter a document title.'),
                                  ),
                                );
                                return;
                              }
                              final ok = await vm.submit(
                                title: _titleCtrl.text.trim(),
                                description: _descCtrl.text.trim().isEmpty
                                    ? null
                                    : _descCtrl.text.trim(),
                              );
                              if (ok && context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Uploaded! Pending moderator review.',
                                    ),
                                  ),
                                );
                                context.pop();
                              }
                            },
                      icon: vm.isUploading
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.cloud_upload_outlined),
                      label: const Text('Submit for Moderation'),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
