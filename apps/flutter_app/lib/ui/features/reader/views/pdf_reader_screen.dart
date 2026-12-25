import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdfrx/pdfrx.dart';

import 'package:lpu_notes/config/app_config.dart';
import 'package:lpu_notes/domain/models/material_item.dart';
import 'package:lpu_notes/ui/core/widgets/app_dependencies.dart';
import 'package:lpu_notes/ui/core/widgets/auth_gate_sheet.dart';
import 'package:lpu_notes/ui/core/widgets/empty_state.dart';
import 'package:lpu_notes/ui/features/reader/view_models/reader_view_model.dart';

class PdfReaderScreen extends StatefulWidget {
  const PdfReaderScreen({
    super.key,
    required this.materialId,
    this.initialItem,
  });

  final String materialId;
  final MaterialItem? initialItem;

  @override
  State<PdfReaderScreen> createState() => _PdfReaderScreenState();
}

class _PdfReaderScreenState extends State<PdfReaderScreen> {
  ReaderViewModel? _vm;
  final PdfViewerController _pdfController = PdfViewerController();
  bool _fullWidth = false;
  int _currentPage = 1;
  int _pageCount = 0;

  bool get _needsAuthGate {
    final deps = AppScope.of(context);
    return AppConfig.isFirebaseConfigured &&
        AppConfig.requireAuthToRead &&
        deps.authRepository.user.isGuest;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_vm == null) {
      final deps = AppScope.of(context);
      _vm = ReaderViewModel(
        materialId: widget.materialId,
        materialRepo: deps.materialRepository,
        authRepo: deps.authRepository,
        analyticsService: deps.analyticsService,
        initialItem: widget.initialItem,
      );
      if (!_needsAuthGate) {
        _vm!.loadDocument();
      }
    }
  }

  @override
  void dispose() {
    _vm?.dispose();
    super.dispose();
  }

  Future<void> _download() async {
    final messenger = ScaffoldMessenger.of(context);
    final saved = await _vm!.downloadCurrentFile();
    if (!mounted) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          saved == null
              ? 'Could not download file on this device.'
              : 'Downloaded: $saved',
        ),
      ),
    );
  }

  Future<void> _openInNewTab() async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await _vm!.openCurrentInNewTab();
    if (!mounted || ok) return;
    messenger.showSnackBar(
      const SnackBar(
        content: Text(
          'Browser blocked the new tab — use the Download button instead.',
        ),
      ),
    );
  }

  Future<void> _openReportDialog() async {
    var reason = 'outdated';
    final detailsCtrl = TextEditingController();
    final messenger = ScaffoldMessenger.of(context);
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Report Material'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: reason,
                decoration: const InputDecoration(labelText: 'Issue'),
                items: const [
                  DropdownMenuItem(value: 'outdated', child: Text('Outdated syllabus/notes')),
                  DropdownMenuItem(value: 'wrong_subject', child: Text('Wrong course code')),
                  DropdownMenuItem(value: 'poor_quality', child: Text('Unreadable / blurry scan')),
                  DropdownMenuItem(value: 'copyright', child: Text('Copyright concern')),
                  DropdownMenuItem(value: 'spam', child: Text('Spam / irrelevant')),
                ],
                onChanged: (v) {
                  if (v != null) setDialogState(() => reason = v);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: detailsCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Additional details (optional)',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                await _vm!.reportDocument(
                  reason: reason,
                  details: detailsCtrl.text.trim(),
                );
                if (ctx.mounted) Navigator.of(ctx).pop();
                messenger.showSnackBar(
                  const SnackBar(content: Text('Report submitted to moderators.')),
                );
              },
              child: const Text('Submit Report'),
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

    return ListenableBuilder(
      listenable: Listenable.merge([vm, deps.authRepository]),
      builder: (context, _) {
        final item = vm.item;
        final canInvert = item?.format == MaterialFormat.pdf;

        return Scaffold(
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item?.title ??
                      (_needsAuthGate
                          ? 'Sign In Required'
                          : 'Loading Document...'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                if (item != null)
                  Text(
                    '${item.courseCode} · ${item.type.label} · ${item.formatBadgeLabel}',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
              ],
            ),
            actions: [
              if (kIsWeb && (item?.isInlineViewable ?? false))
                IconButton(
                  tooltip: 'Open in browser tab',
                  onPressed: vm.bytes == null ? null : _openInNewTab,
                  icon: const Icon(Icons.open_in_new_rounded),
                ),
              IconButton(
                tooltip: 'Download file',
                onPressed: vm.bytes == null || vm.isDownloading ? null : _download,
                icon: vm.isDownloading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.download_rounded),
              ),
              IconButton(
                tooltip: vm.isPinnedOffline
                    ? 'Pinned Offline'
                    : 'Pin for Offline Study',
                onPressed: vm.bytes == null ? null : vm.togglePinOffline,
                icon: Icon(
                  vm.isPinnedOffline
                      ? Icons.offline_pin_rounded
                      : Icons.offline_pin_outlined,
                  color: vm.isPinnedOffline
                      ? Theme.of(context).colorScheme.primary
                      : null,
                ),
              ),
              if (canInvert)
                IconButton(
                  tooltip: 'Night Reading Invert',
                  onPressed: vm.toggleNightInvert,
                  icon: Icon(
                    vm.invertColors
                        ? Icons.light_mode_outlined
                        : Icons.dark_mode_outlined,
                  ),
                ),
              if (!deps.authRepository.user.isGuest)
                IconButton(
                  tooltip: 'Report Issue',
                  onPressed: _openReportDialog,
                  icon: const Icon(Icons.flag_outlined),
                ),
            ],
          ),
          body: _buildBody(context, vm),
        );
      },
    );
  }

  Widget _buildBody(BuildContext context, ReaderViewModel vm) {
    final theme = Theme.of(context);
    if (_needsAuthGate) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: EmptyStateCard(
            icon: Icons.lock_outline_rounded,
            title: 'Sign in to view this document',
            message:
                'Sign in with Google to open study materials, syllabi, and offline exam caches.',
            actionLabel: 'Continue with Google',
            onAction: () async {
              final ok = await ensureAuthenticated(
                context,
                actionLabel: 'view this document',
              );
              if (ok && mounted) {
                await vm.loadDocument();
              }
            },
          ),
        ),
      );
    }
    if (vm.isLoading) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 12),
            Text('Loading document...'),
          ],
        ),
      );
    }

    final item = vm.item;
    final data = vm.bytes;
    if (vm.error != null || item == null || data == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.error_outline_rounded,
                size: 40,
                color: theme.colorScheme.error,
              ),
              const SizedBox(height: 12),
              Text(
                vm.error ?? 'Could not load document.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: vm.loadDocument,
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    switch (item.format) {
      case MaterialFormat.pdf:
        final isDark = theme.brightness == Brightness.dark;
        final backdrop =
            isDark ? const Color(0xFF0E1116) : const Color(0xFFE9ECEF);
        Widget viewer = PdfViewer.data(
          data,
          sourceName: 'lpu_${widget.materialId}.pdf',
          controller: _pdfController,
          params: PdfViewerParams(
            backgroundColor: backdrop,
            layoutStrategy: const SequentialPagesLayout(
              margin: 16,
              spacing: 14,
            ),
            onViewerReady: (document, controller) {
              if (!mounted) return;
              setState(() {
                _pageCount = document.pages.length;
                _currentPage = controller.pageNumber ?? 1;
              });
            },
            onPageChanged: (pageNumber) {
              if (!mounted || pageNumber == null) return;
              setState(() => _currentPage = pageNumber);
            },
          ),
        );
        if (vm.invertColors) {
          viewer = ColorFiltered(
            colorFilter: const ColorFilter.matrix([
              -1, 0, 0, 0, 255,
              0, -1, 0, 0, 255,
              0, 0, -1, 0, 255,
              0, 0, 0, 1, 0,
            ]),
            child: viewer,
          );
        }
        return LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth > 900;
            return ColoredBox(
              color: backdrop,
              child: Stack(
                children: [
                  Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth:
                            (!isWide || _fullWidth) ? double.infinity : 860,
                      ),
                      child: viewer,
                    ),
                  ),
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: 16,
                    child: Center(
                      child: _PdfControlBar(
                        currentPage: _currentPage,
                        pageCount: _pageCount,
                        showWidthToggle: isWide,
                        fullWidth: _fullWidth,
                        onPrevPage: () {
                          if (_pdfController.isReady && _currentPage > 1) {
                            _pdfController.goToPage(
                              pageNumber: _currentPage - 1,
                            );
                          }
                        },
                        onNextPage: () {
                          if (_pdfController.isReady &&
                              _currentPage < _pageCount) {
                            _pdfController.goToPage(
                              pageNumber: _currentPage + 1,
                            );
                          }
                        },
                        onZoomOut: () {
                          if (_pdfController.isReady) {
                            _pdfController.zoomDown();
                          }
                        },
                        onZoomIn: () {
                          if (_pdfController.isReady) {
                            _pdfController.zoomUp();
                          }
                        },
                        onToggleWidth: () {
                          setState(() => _fullWidth = !_fullWidth);
                        },
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );

      case MaterialFormat.image:
        return InteractiveViewer(
          minScale: 0.5,
          maxScale: 5,
          child: Center(
            child: Image.memory(
              data,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => _DownloadFallbackView(
                item: item,
                subtitle: 'Could not preview this image inline.',
                onDownload: _download,
              ),
            ),
          ),
        );

      case MaterialFormat.text:
        final text = utf8.decode(data, allowMalformed: true);
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Row(
                  children: [
                    Text(
                      item.formatBadgeLabel,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: text));
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Copied text to clipboard.')),
                        );
                      },
                      icon: const Icon(Icons.copy_rounded, size: 16),
                      label: const Text('Copy'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: SelectableText(
                      text,
                      style: theme.textTheme.bodyLarge?.copyWith(height: 1.6),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );

      case MaterialFormat.office:
        return _DownloadFallbackView(
          item: item,
          subtitle:
              'PowerPoint & Word files cannot render directly inside the PDF viewer. '
              'Download it to open cleanly in PowerPoint, Google Slides, Word, or WPS.',
          onDownload: _download,
        );
    }
  }
}

class _DownloadFallbackView extends StatelessWidget {
  const _DownloadFallbackView({
    required this.item,
    required this.subtitle,
    required this.onDownload,
  });

  final MaterialItem item;
  final String subtitle;
  final VoidCallback onDownload;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Card(
          margin: const EdgeInsets.all(24),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(
                    item.fileExt.startsWith('ppt')
                        ? Icons.slideshow_rounded
                        : Icons.article_rounded,
                    size: 30,
                    color: theme.colorScheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  item.title,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${item.courseCode} · ${item.formatBadgeLabel} · ${item.formattedSize}',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  subtitle,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: onDownload,
                  icon: const Icon(Icons.download_rounded),
                  label: Text('Download ${item.formatBadgeLabel}'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PdfControlBar extends StatelessWidget {
  const _PdfControlBar({
    required this.currentPage,
    required this.pageCount,
    required this.showWidthToggle,
    required this.fullWidth,
    required this.onPrevPage,
    required this.onNextPage,
    required this.onZoomOut,
    required this.onZoomIn,
    required this.onToggleWidth,
  });

  final int currentPage;
  final int pageCount;
  final bool showWidthToggle;
  final bool fullWidth;
  final VoidCallback onPrevPage;
  final VoidCallback onNextPage;
  final VoidCallback onZoomOut;
  final VoidCallback onZoomIn;
  final VoidCallback onToggleWidth;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      elevation: 4,
      color: theme.colorScheme.surfaceContainerHigh.withValues(alpha: 0.96),
      borderRadius: BorderRadius.circular(999),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: (MediaQuery.sizeOf(context).width - 24).clamp(200.0, 560.0),
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: theme.colorScheme.outlineVariant),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'Previous page',
                  onPressed: pageCount > 0 && currentPage > 1 ? onPrevPage : null,
                  icon: const Icon(Icons.chevron_left_rounded, size: 20),
                  visualDensity: VisualDensity.compact,
                ),
                Text(
                  pageCount > 0 ? '$currentPage / $pageCount' : '—',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontFamily: 'monospace',
                  ),
                ),
                IconButton(
                  tooltip: 'Next page',
                  onPressed: pageCount > 0 && currentPage < pageCount
                      ? onNextPage
                      : null,
                  icon: const Icon(Icons.chevron_right_rounded, size: 20),
                  visualDensity: VisualDensity.compact,
                ),
                SizedBox(
                  height: 20,
                  child: VerticalDivider(
                    width: 12,
                    color: theme.colorScheme.outlineVariant,
                  ),
                ),
                IconButton(
                  tooltip: 'Zoom out',
                  onPressed: onZoomOut,
                  icon: const Icon(Icons.remove_rounded, size: 18),
                  visualDensity: VisualDensity.compact,
                ),
                IconButton(
                  tooltip: 'Zoom in',
                  onPressed: onZoomIn,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  visualDensity: VisualDensity.compact,
                ),
                if (showWidthToggle)
                  IconButton(
                    tooltip: fullWidth ? 'Comfortable width' : 'Full width',
                    onPressed: onToggleWidth,
                    icon: Icon(
                      fullWidth
                          ? Icons.width_normal_outlined
                          : Icons.width_full_outlined,
                      size: 18,
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
