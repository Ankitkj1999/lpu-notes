import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:screen_protector/screen_protector.dart';

import 'package:lpu_notes/domain/models/material_item.dart';
import 'package:lpu_notes/ui/core/widgets/app_dependencies.dart';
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

  @override
  void initState() {
    super.initState();
    _enableMobileScreenProtection();
  }

  Future<void> _enableMobileScreenProtection() async {
    if (kIsWeb) return;
    if (Platform.isAndroid || Platform.isIOS) {
      try {
        await ScreenProtector.preventScreenshotOn();
        await ScreenProtector.protectDataLeakageOn();
      } catch (_) {}
    }
  }

  Future<void> _disableMobileScreenProtection() async {
    if (kIsWeb) return;
    if (Platform.isAndroid || Platform.isIOS) {
      try {
        await ScreenProtector.preventScreenshotOff();
        await ScreenProtector.protectDataLeakageOff();
      } catch (_) {}
    }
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
        initialItem: widget.initialItem,
      );
      _vm!.loadDocument();
    }
  }

  @override
  void dispose() {
    _disableMobileScreenProtection();
    _vm?.dispose();
    super.dispose();
  }

  void _showRestrictedNotice() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'External download & printing are disabled. Pin offline to study inside the app anytime.',
        ),
        duration: Duration(seconds: 2),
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
                  DropdownMenuItem(value: 'wrong_subject', child: Text('Wrong subject/semester')),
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
    final watermark = deps.authRepository.user.watermarkLabel;

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyS, control: true):
            _showRestrictedNotice,
        const SingleActivator(LogicalKeyboardKey.keyS, meta: true):
            _showRestrictedNotice,
        const SingleActivator(LogicalKeyboardKey.keyP, control: true):
            _showRestrictedNotice,
        const SingleActivator(LogicalKeyboardKey.keyP, meta: true):
            _showRestrictedNotice,
      },
      child: Focus(
        autofocus: true,
        child: ListenableBuilder(
          listenable: vm,
          builder: (context, _) {
            final item = vm.item;
            return Scaffold(
              appBar: AppBar(
                title: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item?.title ?? 'Loading Document...',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                    if (item?.courseCode != null)
                      Text(
                        '${item!.courseCode} · In-App Encrypted Reader',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                  ],
                ),
                actions: [
                  IconButton(
                    tooltip: vm.isPinnedOffline
                        ? 'Pinned Offline'
                        : 'Pin for Offline Study',
                    onPressed: vm.pdfBytes == null ? null : vm.togglePinOffline,
                    icon: Icon(
                      vm.isPinnedOffline
                          ? Icons.offline_pin_rounded
                          : Icons.offline_pin_outlined,
                      color: vm.isPinnedOffline
                          ? Theme.of(context).colorScheme.primary
                          : null,
                    ),
                  ),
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
              body: _buildBody(context, vm, watermark),
            );
          },
        ),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    ReaderViewModel vm,
    String watermark,
  ) {
    if (vm.isLoading) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 12),
            Text('Decrypting & loading document...'),
          ],
        ),
      );
    }

    if (vm.error != null || vm.pdfBytes == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.error_outline_rounded,
                size: 40,
                color: Theme.of(context).colorScheme.error,
              ),
              const SizedBox(height: 12),
              Text(vm.error ?? 'Could not load document.', textAlign: TextAlign.center),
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

    Widget viewer = PdfViewer.data(
      vm.pdfBytes!,
      sourceName: 'lpu_${widget.materialId}.pdf',
      controller: _pdfController,
      params: const PdfViewerParams(
        textSelectionParams: PdfTextSelectionParams(enabled: false),
        layoutStrategy: SequentialPagesLayout(
          margin: 10,
          spacing: 10,
        ),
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

    return GestureDetector(
      onSecondaryTap: _showRestrictedNotice,
      child: Stack(
        children: [
          viewer,
          IgnorePointer(
            child: _WatermarkOverlay(label: watermark),
          ),
        ],
      ),
    );
  }
}

class _WatermarkOverlay extends StatelessWidget {
  const _WatermarkOverlay({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.06);
    return LayoutBuilder(
      builder: (context, constraints) {
        return Stack(
          children: [
            for (var y = 60.0; y < constraints.maxHeight; y += 220)
              for (var x = 20.0; x < constraints.maxWidth; x += 280)
                Positioned(
                  left: x,
                  top: y,
                  child: Transform.rotate(
                    angle: -math.pi / 7,
                    child: Text(
                      label,
                      style: TextStyle(
                        color: color,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ),
          ],
        );
      },
    );
  }
}
