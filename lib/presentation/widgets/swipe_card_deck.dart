import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../domain/logic/formatters.dart';
import '../../domain/models/scanned_file.dart';
import '../theme/app_theme.dart';
import 'file_thumbnail.dart';
import 'inline_media_players.dart';

class SwipeCardDeck extends StatefulWidget {
  const SwipeCardDeck({
    super.key,
    required this.currentFile,
    this.nextFile,
    required this.hapticsEnabled,
    required this.canUndo,
    required this.onSwipe,
    required this.onUndo,
    required this.onTapPreview,
  });

  final ScannedFile currentFile;
  final ScannedFile? nextFile;
  final bool hapticsEnabled;
  final bool canUndo;
  final void Function(SwipeAction action) onSwipe;
  final VoidCallback onUndo;
  final void Function(ScannedFile file) onTapPreview;

  @override
  State<SwipeCardDeck> createState() => _SwipeCardDeckState();
}

class _SwipeCardDeckState extends State<SwipeCardDeck> with SingleTickerProviderStateMixin {
  late final AnimationController _animController;
  Offset _dragOffset = Offset.zero;
  Offset _animStartOffset = Offset.zero;
  Offset _animEndOffset = Offset.zero;
  SwipeAction? _pendingCommitAction;
  bool _crossedThreshold = false;

  static const double _horizontalThreshold = 110.0;
  static const double _upThreshold = 95.0;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    )..addListener(() {
        setState(() {
          final t = Curves.easeOutCubic.transform(_animController.value);
          _dragOffset = Offset.lerp(_animStartOffset, _animEndOffset, t)!;
        });
      })
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed && _pendingCommitAction != null) {
          final action = _pendingCommitAction!;
          _pendingCommitAction = null;
          _dragOffset = Offset.zero;
          _crossedThreshold = false;
          widget.onSwipe(action);
        }
      });
  }

  @override
  void didUpdateWidget(covariant SwipeCardDeck oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentFile.id != widget.currentFile.id) {
      _animController.stop();
      _pendingCommitAction = null;
      _dragOffset = Offset.zero;
      _crossedThreshold = false;
    }
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  SwipeAction? _activeActionForOffset(Offset offset) {
    if (-offset.dy > _upThreshold && -offset.dy > offset.dx.abs()) {
      return SwipeAction.skip;
    }
    if (offset.dx > _horizontalThreshold) {
      return SwipeAction.keep;
    }
    if (offset.dx < -_horizontalThreshold) {
      return SwipeAction.delete;
    }
    return null;
  }

  void _onPanUpdate(DragUpdateDetails details) {
    if (_pendingCommitAction != null) return;
    setState(() {
      _dragOffset += details.delta;
    });
    final active = _activeActionForOffset(_dragOffset);
    if (active != null && !_crossedThreshold) {
      _crossedThreshold = true;
      if (widget.hapticsEnabled) {
        HapticFeedback.selectionClick();
      }
    } else if (active == null && _crossedThreshold) {
      _crossedThreshold = false;
    }
  }

  void _onPanEnd(DragEndDetails details) {
    if (_pendingCommitAction != null) return;
    final active = _activeActionForOffset(_dragOffset);
    if (active != null) {
      _animateOff(active);
    } else {
      _animateBack();
    }
  }

  void _animateBack() {
    _animStartOffset = _dragOffset;
    _animEndOffset = Offset.zero;
    _pendingCommitAction = null;
    _animController.forward(from: 0);
  }

  void _animateOff(SwipeAction action) {
    if (widget.hapticsEnabled) {
      HapticFeedback.mediumImpact();
    }
    final size = MediaQuery.sizeOf(context);
    _animStartOffset = _dragOffset;
    _pendingCommitAction = action;
    _animEndOffset = switch (action) {
      SwipeAction.keep => Offset(size.width * 1.35, _dragOffset.dy + 40),
      SwipeAction.delete => Offset(-size.width * 1.35, _dragOffset.dy + 40),
      SwipeAction.skip => Offset(_dragOffset.dx, -size.height * 1.1),
    };
    _animController.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final progress = math.min(1.0, _dragOffset.distance / _horizontalThreshold);
    final angle = (_dragOffset.dx / 450.0).clamp(-0.32, 0.32);

    return Column(
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (widget.nextFile != null)
                  Transform.scale(
                    scale: 0.93 + (0.07 * progress),
                    child: Transform.translate(
                      offset: Offset(0, 14 * (1 - progress)),
                      child: Opacity(
                        opacity: 0.65 + (0.35 * progress),
                        child: _FileSwipeCard(
                          key: ValueKey('next_${widget.nextFile!.id}'),
                          file: widget.nextFile!,
                          dragOffset: Offset.zero,
                          interactive: false,
                          onTapPreview: () {},
                        ),
                      ),
                    ),
                  ),
                GestureDetector(
                  onPanUpdate: _onPanUpdate,
                  onPanEnd: _onPanEnd,
                  child: Transform.translate(
                    offset: _dragOffset,
                    child: Transform.rotate(
                      angle: angle,
                      child: _FileSwipeCard(
                        key: ValueKey('top_${widget.currentFile.id}'),
                        file: widget.currentFile,
                        dragOffset: _dragOffset,
                        interactive: true,
                        onTapPreview: () => widget.onTapPreview(widget.currentFile),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _ActionCircleButton(
                label: 'Undo',
                icon: Icons.undo_rounded,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                size: 52,
                enabled: widget.canUndo && _pendingCommitAction == null,
                onTap: widget.onUndo,
              ),
              _ActionCircleButton(
                label: 'Delete',
                icon: Icons.delete_outline_rounded,
                color: AppTheme.coral,
                size: 64,
                enabled: _pendingCommitAction == null,
                onTap: () => _animateOff(SwipeAction.delete),
              ),
              _ActionCircleButton(
                label: 'Skip',
                icon: Icons.arrow_upward_rounded,
                color: AppTheme.cobalt,
                size: 54,
                enabled: _pendingCommitAction == null,
                onTap: () => _animateOff(SwipeAction.skip),
              ),
              _ActionCircleButton(
                label: 'Keep',
                icon: Icons.check_rounded,
                color: AppTheme.emerald,
                size: 64,
                enabled: _pendingCommitAction == null,
                onTap: () => _animateOff(SwipeAction.keep),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _FileSwipeCard extends StatelessWidget {
  const _FileSwipeCard({
    super.key,
    required this.file,
    required this.dragOffset,
    required this.interactive,
    required this.onTapPreview,
  });

  final ScannedFile file;
  final Offset dragOffset;
  final bool interactive;
  final VoidCallback onTapPreview;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final keepOpacity = (dragOffset.dx / 110.0).clamp(0.0, 1.0);
    final deleteOpacity = (-dragOffset.dx / 110.0).clamp(0.0, 1.0);
    final skipOpacity = (-dragOffset.dy > dragOffset.dx.abs())
        ? (-dragOffset.dy / 95.0).clamp(0.0, 1.0)
        : 0.0;

    Widget previewBody;
    if (interactive && file.isVideo) {
      previewBody = InlineVideoPreview(file: file);
    } else if (interactive && file.isAudio) {
      previewBody = InlineAudioPlayer(file: file);
    } else {
      previewBody = Hero(
        tag: 'preview_${file.id}',
        child: FileThumbnail(file: file, fit: BoxFit.cover),
      );
    }

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: InkWell(
              onTap: interactive ? onTapPreview : null,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  previewBody,
                  if (keepOpacity > 0.05)
                    Positioned(
                      top: 24,
                      left: 20,
                      child: Opacity(
                        opacity: keepOpacity,
                        child: const _SwipeStamp(label: 'KEEP', color: AppTheme.emerald, angle: -0.18),
                      ),
                    ),
                  if (deleteOpacity > 0.05)
                    Positioned(
                      top: 24,
                      right: 20,
                      child: Opacity(
                        opacity: deleteOpacity,
                        child: const _SwipeStamp(label: 'DELETE', color: AppTheme.coral, angle: 0.18),
                      ),
                    ),
                  if (skipOpacity > 0.05)
                    Positioned(
                      bottom: 24,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: Opacity(
                          opacity: skipOpacity,
                          child: const _SwipeStamp(label: 'SKIP', color: AppTheme.cobalt, angle: 0),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        file.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      formatBytes(file.sizeBytes),
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: scheme.primary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '${file.category.label} · ${formatDate(file.dateModifiedMs)}'
                  '${file.width > 0 && file.height > 0 ? ' · ${file.width}×${file.height}' : ''}',
                  style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 4),
                Text(
                  file.folderPath,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.8),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SwipeStamp extends StatelessWidget {
  const _SwipeStamp({
    required this.label,
    required this.color,
    required this.angle,
  });

  final String label;
  final Color color;
  final double angle;

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: angle,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color, width: 3),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: color,
            fontSize: 22,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.5,
          ),
        ),
      ),
    );
  }
}

class _ActionCircleButton extends StatelessWidget {
  const _ActionCircleButton({
    required this.label,
    required this.icon,
    required this.color,
    required this.size,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color color;
  final double size;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final effectiveColor = enabled ? color : color.withValues(alpha: 0.3);
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Material(
            color: effectiveColor.withValues(alpha: enabled ? 0.14 : 0.06),
            shape: CircleBorder(
              side: BorderSide(color: effectiveColor.withValues(alpha: enabled ? 0.45 : 0.15)),
            ),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: enabled ? onTap : null,
              child: SizedBox(
                width: size,
                height: size,
                child: Icon(icon, color: effectiveColor, size: size * 0.44),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: effectiveColor,
                  fontWeight: FontWeight.w600,
                ),
          ),
        ],
      ),
    );
  }
}
