import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../domain/models/scanned_file.dart';
import '../providers/app_providers.dart';

class FileThumbnail extends ConsumerStatefulWidget {
  const FileThumbnail({
    super.key,
    required this.file,
    this.fit = BoxFit.cover,
    this.width = 480,
    this.height = 480,
    this.borderRadius = BorderRadius.zero,
  });

  final ScannedFile file;
  final BoxFit fit;
  final int width;
  final int height;
  final BorderRadius borderRadius;

  @override
  ConsumerState<FileThumbnail> createState() => _FileThumbnailState();
}

class _FileThumbnailState extends ConsumerState<FileThumbnail> {
  Uint8List? _bytes;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant FileThumbnail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.file.id != widget.file.id) {
      _bytes = null;
      _loaded = false;
      _load();
    }
  }

  Future<void> _load() async {
    if (!widget.file.isImage && !widget.file.isVideo) {
      if (mounted) setState(() => _loaded = true);
      return;
    }
    final bytes = await ref.read(repositoryProvider).loadThumbnail(
          widget.file,
          width: widget.width,
          height: widget.height,
        );
    if (mounted) {
      setState(() {
        _bytes = bytes;
        _loaded = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget child;

    if (_bytes != null) {
      child = Image.memory(
        _bytes!,
        fit: widget.fit,
        gaplessPlayback: true,
        errorBuilder: (_, __, ___) => _FallbackFileVisual(file: widget.file),
      );
    } else if (widget.file.isImage && widget.file.path.isNotEmpty && File(widget.file.path).existsSync()) {
      child = Image.file(
        File(widget.file.path),
        fit: widget.fit,
        cacheWidth: widget.width,
        errorBuilder: (_, __, ___) => _FallbackFileVisual(file: widget.file),
      );
    } else if (!_loaded && (widget.file.isImage || widget.file.isVideo)) {
      child = Container(
        color: scheme.surfaceContainerHighest,
        alignment: Alignment.center,
        child: const SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    } else {
      child = _FallbackFileVisual(file: widget.file);
    }

    return ClipRRect(borderRadius: widget.borderRadius, child: child);
  }
}

class _FallbackFileVisual extends StatelessWidget {
  const _FallbackFileVisual({required this.file});

  final ScannedFile file;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (IconData icon, Color tint) = switch (file.category) {
      MediaCategory.photos => (Icons.image_outlined, const Color(0xFF10B981)),
      MediaCategory.videos => (Icons.videocam_outlined, const Color(0xFF3B82F6)),
      MediaCategory.audio => (Icons.graphic_eq_rounded, const Color(0xFFF59E0B)),
      MediaCategory.documents => (Icons.description_outlined, const Color(0xFF8B5CF6)),
      MediaCategory.downloads => (Icons.download_for_offline_outlined, const Color(0xFF06B6D4)),
      MediaCategory.others => (Icons.insert_drive_file_outlined, scheme.onSurfaceVariant),
    };

    return Container(
      color: tint.withValues(alpha: 0.12),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 56, color: tint),
          if (file.extension.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              '.${file.extension.toUpperCase()}',
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: tint,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                  ),
            ),
          ],
        ],
      ),
    );
  }
}
