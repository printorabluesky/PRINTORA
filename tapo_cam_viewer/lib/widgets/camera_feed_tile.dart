import 'dart:async';

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../models/camera_config.dart';
import 'tv_focusable.dart';

enum _FeedState { connecting, live, error }

class CameraFeedTile extends StatefulWidget {
  const CameraFeedTile({
    super.key,
    required this.camera,
    required this.quality,
    this.autofocus = false,
    this.showHud = true,
    this.interactive = true,
    this.onOpenFullscreen,
    this.onEdit,
    this.onDelete,
    this.onToggleMute,
  });

  final CameraConfig camera;
  final StreamQuality quality;
  final bool autofocus;
  final bool showHud;
  final bool interactive;
  final VoidCallback? onOpenFullscreen;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final ValueChanged<bool>? onToggleMute;

  @override
  State<CameraFeedTile> createState() => _CameraFeedTileState();
}

class _CameraFeedTileState extends State<CameraFeedTile> {
  late final Player _player;
  late final VideoController _videoController;

  final List<StreamSubscription<dynamic>> _subs = [];
  Timer? _reconnectTimer;
  Timer? _watchdogTimer;

  _FeedState _state = _FeedState.connecting;
  String? _errorMessage;
  bool _muted = true;
  bool _disposed = false;
  DateTime _lastProgressAt = DateTime.now();
  Duration _lastPosition = Duration.zero;
  bool _hasSeenPositionProgress = false;
  int _retryAttempt = 0;

  @override
  void initState() {
    super.initState();
    _muted = widget.camera.muted;
    _player = Player(
      configuration: const PlayerConfiguration(
        bufferSize: 1 * 1024 * 1024,
        logLevel: MPVLogLevel.error,
      ),
    );
    _videoController = VideoController(
      _player,
      configuration: const VideoControllerConfiguration(
        enableHardwareAcceleration: true,
      ),
    );

    _subs.add(
      _player.stream.width.listen((width) {
        if (width != null && width > 0 && mounted) {
          _reconnectTimer?.cancel();
          _retryAttempt = 0;
          _lastProgressAt = DateTime.now();
          if (_state != _FeedState.live) {
            setState(() {
              _state = _FeedState.live;
              _errorMessage = null;
            });
          }
        }
      }),
    );

    _subs.add(
      _player.stream.position.listen((pos) {
        if (pos != _lastPosition) {
          if (_lastPosition > Duration.zero) {
            _hasSeenPositionProgress = true;
          }
          _lastPosition = pos;
          _lastProgressAt = DateTime.now();
        }
      }),
    );

    // Only treat stream completion (EOF / genuine drop) as a disconnect.
    _subs.add(
      _player.stream.completed.listen((completed) {
        if (!completed || !mounted || _disposed) return;
        setState(() {
          _state = _FeedState.error;
          _errorMessage = 'Connection dropped. Reconnecting...';
        });
        _scheduleReconnect();
      }),
    );

    // Ignore harmless FFmpeg/mpv packet warnings while the live video is playing.
    _subs.add(
      _player.stream.error.listen((error) {
        if (!mounted || _disposed || error.trim().isEmpty) return;
        final lower = error.toLowerCase();
        final isFatalOpenError = lower.contains('failed to open') ||
            lower.contains('connection refused') ||
            lower.contains('401 unauthorized') ||
            lower.contains('404 not found') ||
            lower.contains('no route to host') ||
            lower.contains('timed out');

        if (_state == _FeedState.live && !isFatalOpenError) {
          return;
        }
        if (isFatalOpenError) {
          setState(() {
            _state = _FeedState.error;
            _errorMessage = error;
          });
          _scheduleReconnect();
        }
      }),
    );

    _startWatchdog();
    _openStream();
  }

  void _startWatchdog() {
    _watchdogTimer?.cancel();
    _watchdogTimer = Timer.periodic(const Duration(seconds: 6), (_) {
      if (_disposed || !mounted) return;
      final stalledFor = DateTime.now().difference(_lastProgressAt);
      // Reconnect only if genuinely frozen with zero progress for 30+ seconds.
      if (_state == _FeedState.live &&
          _hasSeenPositionProgress &&
          stalledFor > const Duration(seconds: 30)) {
        _openStream();
      } else if (_state == _FeedState.connecting &&
          stalledFor > const Duration(seconds: 20)) {
        setState(() {
          _state = _FeedState.error;
          _errorMessage = 'Camera did not respond. Check Wi-Fi or credentials.';
        });
        _scheduleReconnect();
      }
    });
  }

  @override
  void didUpdateWidget(covariant CameraFeedTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    final urlChanged =
        oldWidget.camera.rtspUrl(oldWidget.quality) !=
        widget.camera.rtspUrl(widget.quality);

    if (oldWidget.camera.muted != widget.camera.muted) {
      _muted = widget.camera.muted;
      _player.setVolume(_muted ? 0.0 : 100.0);
    }

    if (urlChanged) {
      _retryAttempt = 0;
      _openStream();
    }
  }

  Future<void> _openStream() async {
    if (_disposed) return;
    _reconnectTimer?.cancel();
    _lastProgressAt = DateTime.now();
    _lastPosition = Duration.zero;
    _hasSeenPositionProgress = false;

    if (mounted) {
      setState(() {
        _state = _FeedState.connecting;
        _errorMessage = null;
      });
    }

    try {
      final platform = _player.platform;
      if (platform is NativePlayer) {
        await _trySetProperty(platform, 'profile', 'low-latency');
        await _trySetProperty(platform, 'cache', 'no');
        await _trySetProperty(platform, 'cache-secs', '0');
        await _trySetProperty(platform, 'demuxer-readahead-secs', '0');
        await _trySetProperty(platform, 'demuxer-lavf-probesize', '32768');
        await _trySetProperty(platform, 'demuxer-lavf-analyzeduration', '0.2');
        await _trySetProperty(
          platform,
          'demuxer-lavf-o',
          'rtsp_transport=tcp,fflags=nobuffer',
        );
        await _trySetProperty(platform, 'video-latency-hacks', 'yes');
        await _trySetProperty(platform, 'framedrop', 'decoder+vo');
        await _trySetProperty(platform, 'hwdec', 'auto-safe');
        await _trySetProperty(platform, 'network-timeout', '15');
      }

      await _player.setVolume(_muted ? 0.0 : 100.0);
      await _player.open(
        Media(widget.camera.rtspUrl(widget.quality)),
        play: true,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _state = _FeedState.error;
        _errorMessage = e.toString();
      });
      _scheduleReconnect();
    }
  }

  Future<void> _trySetProperty(
    NativePlayer player,
    String key,
    String value,
  ) async {
    try {
      await player.setProperty(key, value);
    } catch (_) {
      // Ignore unsupported mpv option on older platform builds.
    }
  }

  void _scheduleReconnect() {
    if (_reconnectTimer?.isActive ?? false) return;
    _retryAttempt = (_retryAttempt + 1).clamp(1, 5);
    final delaySeconds = 4 + (_retryAttempt * 2);
    _reconnectTimer = Timer(Duration(seconds: delaySeconds), () {
      if (!_disposed && mounted) {
        _openStream();
      }
    });
  }

  void _toggleMute() {
    final next = !_muted;
    setState(() => _muted = next);
    _player.setVolume(next ? 0.0 : 100.0);
    widget.onToggleMute?.call(next);
  }

  @override
  void dispose() {
    _disposed = true;
    _reconnectTimer?.cancel();
    _watchdogTimer?.cancel();
    for (final sub in _subs) {
      sub.cancel();
    }
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final content = GestureDetector(
      onTap: widget.interactive ? widget.onOpenFullscreen : null,
      child: Container(
        color: const Color(0xFF06090F),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Video(
              controller: _videoController,
              controls: NoVideoControls,
              fit: BoxFit.contain,
            ),
            if (_state == _FeedState.connecting)
              _buildStatusOverlay(
                icon: const SizedBox(
                  width: 28,
                  height: 28,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                ),
                title: 'Connecting to ${widget.camera.name}...',
                subtitle: '${widget.camera.ipAddress}:${widget.camera.rtspPort}',
              ),
            if (_state == _FeedState.error)
              _buildStatusOverlay(
                icon: const Icon(
                  Icons.videocam_off_rounded,
                  color: Colors.redAccent,
                  size: 36,
                ),
                title: 'Stream Offline',
                subtitle:
                    _errorMessage ??
                    'Check camera power, Wi-Fi, and Tapo Camera Account.',
                action: ElevatedButton.icon(
                  onPressed: () {
                    _retryAttempt = 0;
                    _openStream();
                  },
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text('Retry Now'),
                ),
              ),
            if (widget.showHud) _buildTopBar(),
            if (widget.showHud && widget.interactive) _buildBottomBar(),
          ],
        ),
      ),
    );

    if (!widget.interactive) {
      return content;
    }

    return TvFocusable(
      autofocus: widget.autofocus,
      onActivate: widget.onOpenFullscreen,
      child: content,
    );
  }

  Widget _buildStatusOverlay({
    required Widget icon,
    required String title,
    required String subtitle,
    Widget? action,
  }) {
    return Container(
      color: Colors.black.withValues(alpha: 0.72),
      padding: const EdgeInsets.all(20),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            icon,
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, color: Colors.white60),
            ),
            if (action != null) ...[
              const SizedBox(height: 12),
              action,
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildTopBar() {
    final badgeColor = switch (_state) {
      _FeedState.live => const Color(0xFF10B981),
      _FeedState.connecting => Colors.amber,
      _FeedState.error => Colors.redAccent,
    };
    final badgeText = switch (_state) {
      _FeedState.live => 'LIVE',
      _FeedState.connecting => 'CONNECTING',
      _FeedState.error => 'OFFLINE',
    };

    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.black.withValues(alpha: 0.78),
              Colors.transparent,
            ],
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: badgeColor.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: badgeColor, width: 1),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: badgeColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    badgeText,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: badgeColor,
                      letterSpacing: 0.6,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                widget.camera.name,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.white12,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                '${widget.camera.model.label} • ${widget.quality == StreamQuality.hd ? "HD" : "SD"}',
                style: const TextStyle(fontSize: 11, color: Colors.white70),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomBar() {
    return Positioned(
      bottom: 0,
      left: 0,
      right: 0,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: [
              Colors.black.withValues(alpha: 0.78),
              Colors.transparent,
            ],
          ),
        ),
        child: Row(
          children: [
            Text(
              widget.camera.ipAddress,
              style: const TextStyle(fontSize: 11, color: Colors.white54),
            ),
            const Spacer(),
            IconButton(
              tooltip: _muted ? 'Unmute Audio' : 'Mute Audio',
              visualDensity: VisualDensity.compact,
              onPressed: _toggleMute,
              icon: Icon(
                _muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                size: 18,
                color: _muted ? Colors.white60 : const Color(0xFF00D4FF),
              ),
            ),
            IconButton(
              tooltip: 'Reconnect Stream',
              visualDensity: VisualDensity.compact,
              onPressed: () {
                _retryAttempt = 0;
                _openStream();
              },
              icon: const Icon(
                Icons.refresh_rounded,
                size: 18,
                color: Colors.white70,
              ),
            ),
            if (widget.onEdit != null)
              IconButton(
                tooltip: 'Edit Camera',
                visualDensity: VisualDensity.compact,
                onPressed: widget.onEdit,
                icon: const Icon(
                  Icons.settings_rounded,
                  size: 18,
                  color: Colors.white70,
                ),
              ),
            if (widget.onDelete != null)
              IconButton(
                tooltip: 'Remove Camera',
                visualDensity: VisualDensity.compact,
                onPressed: widget.onDelete,
                icon: const Icon(
                  Icons.delete_outline_rounded,
                  size: 18,
                  color: Colors.redAccent,
                ),
              ),
            if (widget.onOpenFullscreen != null)
              IconButton(
                tooltip: 'Fullscreen & PTZ Control',
                visualDensity: VisualDensity.compact,
                onPressed: widget.onOpenFullscreen,
                icon: const Icon(
                  Icons.open_in_full_rounded,
                  size: 18,
                  color: Color(0xFF00D4FF),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
