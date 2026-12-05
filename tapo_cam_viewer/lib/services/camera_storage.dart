import 'package:shared_preferences/shared_preferences.dart';

import '../models/camera_config.dart';

class CameraStorage {
  static const _camerasKey = 'tapo_cameras_v1';
  static const _gridQualityKey = 'tapo_grid_quality_v1';

  Future<List<CameraConfig>> loadCameras() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_camerasKey);
    if (raw == null || raw.isEmpty) {
      return const [];
    }
    try {
      return CameraConfig.decodeList(raw);
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveCameras(List<CameraConfig> cameras) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_camerasKey, CameraConfig.encodeList(cameras));
  }

  Future<StreamQuality> loadGridQuality() async {
    final prefs = await SharedPreferences.getInstance();
    return StreamQuality.fromName(prefs.getString(_gridQualityKey));
  }

  Future<void> saveGridQuality(StreamQuality quality) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_gridQualityKey, quality.name);
  }
}
