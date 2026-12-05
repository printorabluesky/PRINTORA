import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/camera_config.dart';
import '../services/onvif_ptz_service.dart';
import '../widgets/camera_feed_tile.dart';
import '../widgets/ptz_control_panel.dart';

class SingleCameraScreen extends StatefulWidget {
  const SingleCameraScreen({
    super.key,
    required this.camera,
    required this.onvifService,
  });

  final CameraConfig camera;
  final OnvifPtzService onvifService;

  @override
  State<SingleCameraScreen> createState() => _SingleCameraScreenState();
}

class _SingleCameraScreenState extends State<SingleCameraScreen> {
  late CameraConfig _camera;
  StreamQuality _quality = StreamQuality.hd;
  bool _showControls = true;

  @override
  void initState() {
    super.initState();
    _camera = widget.camera.copyWith(muted: false);
  }

  Future<void> _nudgePtz(double pan, double tilt) async {
    try {
      await widget.onvifService.stepMove(_camera, pan: pan, tilt: tilt);
    } catch (_) {
      // Errors are surfaced inside the PTZ panel when interacted with directly.
    }
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= 820;

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.of(context).maybePop(),
        const SingleActivator(LogicalKeyboardKey.keyF): () =>
            setState(() => _showControls = !_showControls),
        const SingleActivator(LogicalKeyboardKey.keyH): () => setState(() {
              _quality = _quality == StreamQuality.hd
                  ? StreamQuality.sd
                  : StreamQuality.hd;
            }),
        const SingleActivator(LogicalKeyboardKey.keyM): () => setState(
              () => _camera = _camera.copyWith(muted: !_camera.muted),
            ),
        const SingleActivator(LogicalKeyboardKey.keyW): () => _nudgePtz(0, 0.6),
        const SingleActivator(LogicalKeyboardKey.keyS): () =>
            _nudgePtz(0, -0.6),
        const SingleActivator(LogicalKeyboardKey.keyA): () =>
            _nudgePtz(-0.6, 0),
        const SingleActivator(LogicalKeyboardKey.keyD): () => _nudgePtz(0.6, 0),
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF06090F),
        appBar: AppBar(
          backgroundColor: const Color(0xFF0E1520),
          title: Row(
            children: [
              Text(_camera.name),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.white10,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  _camera.model.label,
                  style: const TextStyle(fontSize: 12, color: Colors.white70),
                ),
              ),
            ],
          ),
          actions: [
            TextButton.icon(
              onPressed: () {
                setState(() {
                  _quality = _quality == StreamQuality.hd
                      ? StreamQuality.sd
                      : StreamQuality.hd;
                });
              },
              icon: const Icon(Icons.hd_rounded, size: 18),
              label: Text(_quality.label),
            ),
            IconButton(
              tooltip: _camera.muted ? 'Unmute (M)' : 'Mute (M)',
              onPressed: () {
                setState(
                  () => _camera = _camera.copyWith(muted: !_camera.muted),
                );
              },
              icon: Icon(
                _camera.muted
                    ? Icons.volume_off_rounded
                    : Icons.volume_up_rounded,
              ),
            ),
            IconButton(
              tooltip: _showControls ? 'Hide PTZ Panel (F)' : 'Show PTZ Panel (F)',
              onPressed: () => setState(() => _showControls = !_showControls),
              icon: Icon(
                _showControls
                    ? Icons.fullscreen_rounded
                    : Icons.control_camera_rounded,
              ),
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: isWide
            ? Row(
                children: [
                  Expanded(
                    child: CameraFeedTile(
                      camera: _camera,
                      quality: _quality,
                      interactive: false,
                      showHud: true,
                    ),
                  ),
                  if (_showControls)
                    SizedBox(
                      width: 310,
                      child: PtzControlPanel(
                        camera: _camera,
                        onvifService: widget.onvifService,
                      ),
                    ),
                ],
              )
            : Column(
                children: [
                  Expanded(
                    flex: 5,
                    child: CameraFeedTile(
                      camera: _camera,
                      quality: _quality,
                      interactive: false,
                      showHud: true,
                    ),
                  ),
                  if (_showControls)
                    Expanded(
                      flex: 4,
                      child: PtzControlPanel(
                        camera: _camera,
                        onvifService: widget.onvifService,
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}
