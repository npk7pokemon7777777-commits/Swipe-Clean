import 'dart:io';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:video_player/video_player.dart';
import '../../domain/logic/formatters.dart';
import '../../domain/models/scanned_file.dart';
import 'file_thumbnail.dart';

class InlineVideoPreview extends StatefulWidget {
  const InlineVideoPreview({super.key, required this.file});

  final ScannedFile file;

  @override
  State<InlineVideoPreview> createState() => _InlineVideoPreviewState();
}

class _InlineVideoPreviewState extends State<InlineVideoPreview> {
  VideoPlayerController? _controller;
  bool _isPlaying = false;
  bool _isMuted = false;
  bool _initializing = false;
  String? _error;

  @override
  void didUpdateWidget(covariant InlineVideoPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.file.id != widget.file.id) {
      _disposeController();
    }
  }

  @override
  void dispose() {
    _disposeController();
    super.dispose();
  }

  void _disposeController() {
    _controller?.dispose();
    _controller = null;
    _isPlaying = false;
    _initializing = false;
    _error = null;
  }

  Future<void> _togglePlay() async {
    if (_controller == null) {
      setState(() {
        _initializing = true;
        _error = null;
      });
      try {
        final ctrl = widget.file.contentUri != null
            ? VideoPlayerController.contentUri(Uri.parse(widget.file.contentUri!))
            : VideoPlayerController.file(File(widget.file.path));
        await ctrl.initialize();
        await ctrl.setLooping(true);
        await ctrl.setVolume(_isMuted ? 0.0 : 1.0);
        await ctrl.play();
        if (!mounted) {
          await ctrl.dispose();
          return;
        }
        setState(() {
          _controller = ctrl;
          _isPlaying = true;
          _initializing = false;
        });
      } catch (_) {
        if (mounted) {
          setState(() {
            _initializing = false;
            _error = 'Cannot play video';
          });
        }
      }
      return;
    }

    if (_controller!.value.isPlaying) {
      await _controller!.pause();
      setState(() => _isPlaying = false);
    } else {
      await _controller!.play();
      setState(() => _isPlaying = true);
    }
  }

  Future<void> _toggleMute() async {
    final nextMuted = !_isMuted;
    setState(() => _isMuted = nextMuted);
    await _controller?.setVolume(nextMuted ? 0.0 : 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = _controller;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (ctrl != null && ctrl.value.isInitialized)
          FittedBox(
            fit: BoxFit.cover,
            clipBehavior: Clip.hardEdge,
            child: SizedBox(
              width: ctrl.value.size.width,
              height: ctrl.value.size.height,
              child: VideoPlayer(ctrl),
            ),
          )
        else
          FileThumbnail(file: widget.file, fit: BoxFit.cover),

        // Center play/pause trigger
        Center(
          child: Semantics(
            button: true,
            label: _isPlaying ? 'Pause video' : 'Play video',
            child: Material(
              color: Colors.black54,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: _togglePlay,
                child: SizedBox(
                  width: 64,
                  height: 64,
                  child: _initializing
                      ? const Padding(
                          padding: EdgeInsets.all(18),
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
                        )
                      : Icon(
                          _isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                          color: Colors.white,
                          size: 36,
                        ),
                ),
              ),
            ),
          ),
        ),

        // Duration + Mute button in top-right
        Positioned(
          top: 12,
          right: 12,
          child: Row(
            children: [
              if (widget.file.durationMs > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    formatDuration(widget.file.durationMs),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              const SizedBox(width: 8),
              Semantics(
                button: true,
                label: _isMuted ? 'Unmute video' : 'Mute video',
                child: Material(
                  color: Colors.black54,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: _toggleMute,
                    child: SizedBox(
                      width: 48,
                      height: 48,
                      child: Icon(
                        _isMuted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                        color: Colors.white,
                        size: 22,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),

        if (_error != null)
          Positioned(
            bottom: 12,
            left: 12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black87,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(_error!, style: const TextStyle(color: Colors.white, fontSize: 12)),
            ),
          ),
      ],
    );
  }
}

class InlineAudioPlayer extends StatefulWidget {
  const InlineAudioPlayer({super.key, required this.file});

  final ScannedFile file;

  @override
  State<InlineAudioPlayer> createState() => _InlineAudioPlayerState();
}

class _InlineAudioPlayerState extends State<InlineAudioPlayer> {
  final AudioPlayer _player = AudioPlayer();
  bool _loaded = false;
  bool _hasError = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  bool _playing = false;

  @override
  void initState() {
    super.initState();
    _player.positionStream.listen((pos) {
      if (mounted) setState(() => _position = pos);
    });
    _player.durationStream.listen((dur) {
      if (mounted && dur != null) setState(() => _duration = dur);
    });
    _player.playerStateStream.listen((st) {
      if (mounted) setState(() => _playing = st.playing);
    });
  }

  @override
  void didUpdateWidget(covariant InlineAudioPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.file.id != widget.file.id) {
      _player.stop();
      _loaded = false;
      _hasError = false;
      _position = Duration.zero;
      _duration = Duration.zero;
    }
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    try {
      if (!_loaded) {
        if (widget.file.contentUri != null) {
          await _player.setAudioSource(AudioSource.uri(Uri.parse(widget.file.contentUri!)));
        } else {
          await _player.setFilePath(widget.file.path);
        }
        _loaded = true;
      }
      if (_playing) {
        await _player.pause();
      } else {
        await _player.play();
      }
    } catch (_) {
      if (mounted) setState(() => _hasError = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final totalMs = _duration.inMilliseconds > 0
        ? _duration.inMilliseconds
        : widget.file.durationMs;
    final posMs = _position.inMilliseconds.clamp(0, totalMs > 0 ? totalMs : 1);

    return Container(
      color: const Color(0xFFF59E0B).withValues(alpha: 0.10),
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(14, (index) {
              final heights = [18.0, 34.0, 26.0, 48.0, 32.0, 54.0, 40.0, 50.0, 28.0, 44.0, 30.0, 46.0, 24.0, 18.0];
              return Container(
                width: 5,
                height: heights[index % heights.length],
                margin: const EdgeInsets.symmetric(horizontal: 2.5),
                decoration: BoxDecoration(
                  color: const Color(0xFFF59E0B).withValues(alpha: _playing ? 0.9 : 0.45),
                  borderRadius: BorderRadius.circular(3),
                ),
              );
            }),
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Semantics(
                button: true,
                label: _playing ? 'Pause audio' : 'Play audio',
                child: FilledButton.tonalIcon(
                  onPressed: _toggle,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(56, 48),
                  ),
                  icon: Icon(_playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
                  label: Text(_playing ? 'Pause' : 'Play'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Slider(
                  value: posMs.toDouble(),
                  min: 0,
                  max: (totalMs > 0 ? totalMs : 1).toDouble(),
                  onChanged: totalMs > 0
                      ? (v) => _player.seek(Duration(milliseconds: v.round()))
                      : null,
                ),
              ),
            ],
          ),
          Text(
            _hasError
                ? 'Unable to play audio file'
                : '${formatDuration(posMs)} / ${formatDuration(totalMs)}',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
