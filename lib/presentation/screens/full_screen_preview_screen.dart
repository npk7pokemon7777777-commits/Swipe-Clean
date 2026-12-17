import 'dart:io';
import 'package:flutter/material.dart';
import '../../domain/logic/formatters.dart';
import '../../domain/models/scanned_file.dart';
import '../widgets/file_thumbnail.dart';
import '../widgets/inline_media_players.dart';

class FullScreenPreviewScreen extends StatelessWidget {
  const FullScreenPreviewScreen({super.key, required this.file});

  final ScannedFile file;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black87,
        foregroundColor: Colors.white,
        title: Text(file.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: 'File details',
            icon: const Icon(Icons.info_outline_rounded),
            onPressed: () {
              showModalBottomSheet<void>(
                context: context,
                builder: (ctx) => Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(file.name, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 12),
                      _DetailRow('Size', formatBytes(file.sizeBytes)),
                      _DetailRow('Type', '${file.category.label} (${file.mimeType})'),
                      _DetailRow('Modified', formatDate(file.dateModifiedMs)),
                      if (file.width > 0 && file.height > 0)
                        _DetailRow('Resolution', '${file.width} × ${file.height}'),
                      if (file.durationMs > 0)
                        _DetailRow('Duration', formatDuration(file.durationMs)),
                      _DetailRow('Source', file.appSource.label),
                      _DetailRow('Path', file.path.isNotEmpty ? file.path : (file.contentUri ?? '')),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
      body: Center(
        child: _buildBody(),
      ),
    );
  }

  Widget _buildBody() {
    if (file.isImage) {
      return InteractiveViewer(
        minScale: 1.0,
        maxScale: 5.0,
        child: Hero(
          tag: 'preview_${file.id}',
          child: file.path.isNotEmpty && File(file.path).existsSync()
              ? Image.file(
                  File(file.path),
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => FileThumbnail(file: file, fit: BoxFit.contain, width: 1200, height: 1200),
                )
              : FileThumbnail(file: file, fit: BoxFit.contain, width: 1200, height: 1200),
        ),
      );
    }
    if (file.isVideo) {
      return AspectRatio(
        aspectRatio: (file.width > 0 && file.height > 0) ? file.width / file.height : 16 / 9,
        child: InlineVideoPreview(file: file),
      );
    }
    if (file.isAudio) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: SizedBox(height: 280, child: InlineAudioPlayer(file: file)),
        ),
      );
    }
    return FileThumbnail(file: file, fit: BoxFit.contain);
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 92,
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
