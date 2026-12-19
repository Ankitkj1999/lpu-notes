import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:lpu_notes/data/services/encrypted_cache_service.dart';
import 'package:lpu_notes/domain/models/material_item.dart';
import 'package:lpu_notes/ui/core/widgets/app_dependencies.dart';
import 'package:lpu_notes/ui/core/widgets/empty_state.dart';
import 'package:lpu_notes/ui/core/widgets/sticky_footer_scroll_view.dart';

class OfflineLibraryScreen extends StatefulWidget {
  const OfflineLibraryScreen({super.key});

  @override
  State<OfflineLibraryScreen> createState() => _OfflineLibraryScreenState();
}

class _OfflineLibraryScreenState extends State<OfflineLibraryScreen> {
  bool _loading = true;
  List<CachedDocumentEntry> _entries = const [];
  int _totalBytes = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final cache = AppScope.of(context).materialRepository.cacheService;
    final list = await cache.listEntries();
    final total = await cache.totalCachedBytes();
    if (!mounted) return;
    setState(() {
      _entries = list;
      _totalBytes = total;
      _loading = false;
    });
  }

  String _formatSize(int bytes) {
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(0)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final cache = AppScope.of(context).materialRepository.cacheService;
    final maxMb = (cache.maxBytes / (1024 * 1024)).round();
    final theme = Theme.of(context);

    return StickyFooterScrollView(
      maxWidth: 900,
      topPadding: 20,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth >= 560;
            final heading = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    'Offline Encrypted Library',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Stored encrypted inside your app sandbox — zero re-downloads when unchanged.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            );
            final clearButton = TextButton.icon(
              onPressed: _entries.isEmpty
                  ? null
                  : () async {
                      await cache.clearUnpinned();
                      await _load();
                    },
              icon: const Icon(Icons.cleaning_services_outlined),
              label: const Text('Clear Unpinned'),
            );

            if (isWide) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: heading),
                  const SizedBox(width: 12),
                  clearButton,
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                heading,
                const SizedBox(height: 8),
                clearButton,
              ],
            );
          },
        ),
            const SizedBox(height: 14),
            Card(
              color: theme.colorScheme.surfaceContainerLow,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Cache Usage: ${_formatSize(_totalBytes)} / $maxMb MB',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    LinearProgressIndicator(
                      value: cache.maxBytes > 0
                          ? (_totalBytes / cache.maxBytes).clamp(0.0, 1.0)
                          : 0,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_entries.isEmpty)
              const EmptyStateCard(
                icon: Icons.offline_bolt_outlined,
                title: 'No cached notes yet',
                message:
                    'Open any study material once to cache it automatically for instant offline exam revision.',
              )
            else
              ..._entries.map((entry) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Card(
                    child: ListTile(
                      leading: Icon(
                        entry.pinned
                            ? Icons.offline_pin_rounded
                            : Icons.description_outlined,
                        color: entry.pinned ? theme.colorScheme.primary : null,
                      ),
                      title: Text(
                        entry.title,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        '${entry.courseCode ?? 'Study Material'} · ${_formatSize(entry.sizeBytes)}'
                        '${entry.pinned ? ' · Pinned for Exam Prep' : ''}',
                      ),
                      trailing: Wrap(
                        spacing: 4,
                        children: [
                          IconButton(
                            tooltip: entry.pinned ? 'Unpin' : 'Pin Offline',
                            onPressed: () async {
                              await cache.setPinned(
                                entry.materialId,
                                !entry.pinned,
                              );
                              await _load();
                            },
                            icon: Icon(
                              entry.pinned
                                  ? Icons.push_pin_rounded
                                  : Icons.push_pin_outlined,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Remove from cache',
                            onPressed: () async {
                              await cache.removeEntry(entry.materialId);
                              await _load();
                            },
                            icon: const Icon(Icons.delete_outline),
                          ),
                        ],
                      ),
                      onTap: () {
                        final stubItem = MaterialItem(
                          id: entry.materialId,
                          courseCode: entry.courseCode ?? '',
                          title: entry.title,
                          type: StudyMaterialType.notes,
                          r2Key: '',
                          sha256: entry.sha256,
                          sizeBytes: entry.sizeBytes,
                          pageCount: 1,
                          status: MaterialStatus.published,
                          uploaderUid: '',
                          uploaderName: 'Cached Offline',
                        );
                        context.push(
                          '/reader/${entry.materialId}',
                          extra: stubItem,
                        );
                      },
                    ),
                  ),
                );
              }),
      ],
    );
  }
}
