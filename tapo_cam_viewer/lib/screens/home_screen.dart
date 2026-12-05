import 'package:flutter/material.dart';

import '../models/camera_config.dart';
import '../services/camera_storage.dart';
import '../services/onvif_ptz_service.dart';
import '../widgets/camera_feed_tile.dart';
import 'camera_form_dialog.dart';
import 'single_camera_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final CameraStorage _storage = CameraStorage();
  final OnvifPtzService _onvifService = OnvifPtzService();

  List<CameraConfig> _cameras = const [];
  StreamQuality _gridQuality = StreamQuality.sd;
  bool _loading = true;
  bool _scanning = false;

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  @override
  void dispose() {
    _onvifService.dispose();
    super.dispose();
  }

  Future<void> _loadInitialData() async {
    final cameras = await _storage.loadCameras();
    final quality = await _storage.loadGridQuality();
    if (!mounted) return;
    setState(() {
      _cameras = cameras;
      _gridQuality = quality;
      _loading = false;
    });
  }

  Future<void> _saveCameras(List<CameraConfig> updated) async {
    setState(() => _cameras = updated);
    await _storage.saveCameras(updated);
  }

  Future<void> _toggleGridQuality() async {
    final next = _gridQuality == StreamQuality.sd
        ? StreamQuality.hd
        : StreamQuality.sd;
    setState(() => _gridQuality = next);
    await _storage.saveGridQuality(next);
  }

  Future<void> _addCamera({String? prefilledIp, int? prefilledPort}) async {
    final created = await showDialog<CameraConfig>(
      context: context,
      builder: (_) => CameraFormDialog(
        onvifService: _onvifService,
        prefilledIp: prefilledIp,
        prefilledOnvifPort: prefilledPort,
      ),
    );
    if (created == null) return;
    await _saveCameras([..._cameras, created]);
  }

  Future<void> _editCamera(CameraConfig camera) async {
    final updated = await showDialog<CameraConfig>(
      context: context,
      builder: (_) => CameraFormDialog(
        onvifService: _onvifService,
        existingCamera: camera,
      ),
    );
    if (updated == null) return;
    _onvifService.clearCache(camera.id);
    final nextList = _cameras
        .map((item) => item.id == camera.id ? updated : item)
        .toList();
    await _saveCameras(nextList);
  }

  Future<void> _deleteCamera(CameraConfig camera) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove Camera?'),
        content: Text('Remove "${camera.name}" (${camera.ipAddress})?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    _onvifService.clearCache(camera.id);
    await _saveCameras(_cameras.where((c) => c.id != camera.id).toList());
  }

  Future<void> _scanLanForCameras() async {
    if (_scanning) return;
    setState(() => _scanning = true);
    final discovered = await _onvifService.discoverCamerasOnLan();
    if (!mounted) return;
    setState(() => _scanning = false);

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF131B26),
        title: const Text('LAN ONVIF Camera Scan'),
        content: SizedBox(
          width: 420,
          child: discovered.isEmpty
              ? const Text(
                  'No ONVIF cameras responded on your local Wi-Fi.\n\n'
                  'Make sure your Tapo C210 / C212 has a Camera Account enabled '
                  'in the Tapo app and is on the same Wi-Fi/router. You can also '
                  'add the IP address manually from Tapo App -> Device Info.',
                  style: TextStyle(fontSize: 13, color: Colors.white70),
                )
              : ListView.separated(
                  shrinkWrap: true,
                  itemCount: discovered.length,
                  separatorBuilder: (context, index) =>
                      const Divider(color: Colors.white12),
                  itemBuilder: (_, index) {
                    final item = discovered[index];
                    final alreadyAdded = _cameras.any(
                      (c) => c.ipAddress.trim() == item.ipAddress.trim(),
                    );
                    return ListTile(
                      leading: const Icon(
                        Icons.videocam_rounded,
                        color: Color(0xFF00D4FF),
                      ),
                      title: Text(item.deviceName ?? 'ONVIF Camera'),
                      subtitle: Text('${item.ipAddress}:${item.onvifPort}'),
                      trailing: alreadyAdded
                          ? const Text(
                              'Added',
                              style: TextStyle(color: Colors.greenAccent),
                            )
                          : FilledButton(
                              onPressed: () {
                                Navigator.of(ctx).pop();
                                _addCamera(
                                  prefilledIp: item.ipAddress,
                                  prefilledPort: item.onvifPort,
                                );
                              },
                              child: const Text('Add'),
                            ),
                    );
                  },
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  void _openSingleCamera(CameraConfig camera) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SingleCameraScreen(
          camera: camera,
          onvifService: _onvifService,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0B1018),
      appBar: AppBar(
        backgroundColor: const Color(0xFF101722),
        title: const Row(
          children: [
            Icon(Icons.shield_outlined, color: Color(0xFF00D4FF)),
            SizedBox(width: 10),
            Text(
              'Tapo Cam Viewer',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ],
        ),
        actions: [
          if (_cameras.isNotEmpty)
            TextButton.icon(
              onPressed: _toggleGridQuality,
              icon: const Icon(Icons.high_quality_rounded, size: 18),
              label: Text('Grid: ${_gridQuality.label}'),
            ),
          IconButton(
            tooltip: 'Scan Wi-Fi for Tapo Cameras',
            onPressed: _scanning ? null : _scanLanForCameras,
            icon: _scanning
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.radar_rounded),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12, left: 4),
            child: FilledButton.icon(
              onPressed: _addCamera,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Add Camera'),
            ),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _cameras.isEmpty
              ? _buildEmptyState()
              : _buildCameraGrid(),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Card(
          color: const Color(0xFF131B26),
          margin: const EdgeInsets.all(24),
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.videocam_rounded,
                  size: 56,
                  color: Color(0xFF00D4FF),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Connect Your Tapo C210 & C212',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                const Text(
                  '1. Open the Tapo mobile app -> Camera Settings -> Advanced Settings -> Camera Account.\n'
                  '2. Set a local Username & Password.\n'
                  '3. Find the camera IP under Device Info (or click Scan Wi-Fi below).',
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.white70,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 24),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  alignment: WrapAlignment.center,
                  children: [
                    FilledButton.icon(
                      autofocus: true,
                      onPressed: _addCamera,
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Add Tapo Camera'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _scanning ? null : _scanLanForCameras,
                      icon: const Icon(Icons.radar_rounded),
                      label: Text(_scanning ? 'Scanning...' : 'Scan Wi-Fi'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCameraGrid() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final count = _cameras.length;
        final isLandscape = constraints.maxWidth >= 700;
        final crossAxisCount = count == 1 ? 1 : (isLandscape ? 2 : 1);
        final rowCount = (count / crossAxisCount).ceil();
        const spacing = 12.0;
        const padding = 12.0;

        final availWidth =
            constraints.maxWidth - (padding * 2) - (spacing * (crossAxisCount - 1));
        final availHeight =
            constraints.maxHeight - (padding * 2) - (spacing * (rowCount - 1));
        final itemWidth = availWidth / crossAxisCount;
        final idealHeight = availHeight / rowCount;
        final childAspectRatio = (itemWidth / idealHeight).clamp(1.2, 2.2);

        return GridView.builder(
          padding: const EdgeInsets.all(padding),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            crossAxisSpacing: spacing,
            mainAxisSpacing: spacing,
            childAspectRatio: childAspectRatio,
          ),
          itemCount: count,
          itemBuilder: (context, index) {
            final cam = _cameras[index];
            return CameraFeedTile(
              key: ValueKey(cam.id),
              camera: cam,
              quality: count == 1 ? StreamQuality.hd : _gridQuality,
              autofocus: index == 0,
              onOpenFullscreen: () => _openSingleCamera(cam),
              onEdit: () => _editCamera(cam),
              onDelete: () => _deleteCamera(cam),
              onToggleMute: (muted) {
                final updated = _cameras
                    .map((c) => c.id == cam.id ? c.copyWith(muted: muted) : c)
                    .toList();
                _saveCameras(updated);
              },
            );
          },
        );
      },
    );
  }
}
