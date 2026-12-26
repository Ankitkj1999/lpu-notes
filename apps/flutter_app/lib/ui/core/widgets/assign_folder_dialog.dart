import 'package:flutter/material.dart';

import 'package:lpu_notes/domain/models/material_item.dart';

/// Prompts a moderator/admin to assign a numbered Unit or custom folder to [item].
/// Returns `null` if cancelled, or the parsed folder tuple when saved.
Future<({String? folder, int? unit, String? unitTitle})?> showAssignFolderDialog(
  BuildContext context, {
  required MaterialItem item,
  List<String> existingFolders = const [],
}) async {
  final ctrl = TextEditingController(text: item.folderLabel ?? '');
  try {
    return await showDialog<({String? folder, int? unit, String? unitTitle})>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Assign Folder / Unit'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: ctrl,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Folder or Unit (leave blank for General)',
                    hintText: 'e.g. Unit 1 · Basics, or Faculty Slides',
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (var u = 1; u <= 6; u++)
                      ActionChip(
                        label: Text('Unit $u'),
                        visualDensity: VisualDensity.compact,
                        onPressed: () => ctrl.text = 'Unit $u',
                      ),
                    for (final f in existingFolders.take(6))
                      if (!RegExp(r'^Unit\s+\d+$').hasMatch(f))
                        ActionChip(
                          label: Text(f),
                          visualDensity: VisualDensity.compact,
                          onPressed: () => ctrl.text = f,
                        ),
                  ],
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
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(
              (folder: null, unit: null, unitTitle: null),
            ),
            child: const Text('Clear'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(
              MaterialItem.parseFolderInput(ctrl.text),
            ),
            child: const Text('Save'),
          ),
        ],
      ),
    );
  } finally {
    ctrl.dispose();
  }
}
