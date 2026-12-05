import 'package:flutter_test/flutter_test.dart';
import 'package:tapo_cam_viewer/models/camera_config.dart';

void main() {
  group('CameraConfig', () {
    test('builds Tapo C210 HD and SD RTSP URLs with URL-encoded credentials', () {
      const cam = CameraConfig(
        id: 'cam-1',
        name: 'Living Room C210',
        model: CameraModel.tapoC210,
        ipAddress: '192.168.0.105',
        username: 'tapo_admin',
        password: 'P@ss#123/word!',
      );

      expect(
        cam.rtspUrl(StreamQuality.hd),
        'rtsp://tapo_admin:P%40ss%23123%2Fword!@192.168.0.105:554/stream1',
      );
      expect(
        cam.rtspUrl(StreamQuality.sd),
        'rtsp://tapo_admin:P%40ss%23123%2Fword!@192.168.0.105:554/stream2',
      );
      expect(
        cam.onvifDeviceUri.toString(),
        'http://192.168.0.105:2020/onvif/device_service',
      );
    });

    test('serializes and deserializes camera list cleanly', () {
      const cameras = [
        CameraConfig(
          id: '1',
          name: 'Hallway C210',
          model: CameraModel.tapoC210,
          ipAddress: '192.168.1.10',
          username: 'cam1',
          password: 'secret1',
        ),
        CameraConfig(
          id: '2',
          name: 'Gate C212',
          model: CameraModel.tapoC212,
          ipAddress: '192.168.1.11',
          username: 'cam2',
          password: 'secret2',
          muted: false,
        ),
      ];

      final raw = CameraConfig.encodeList(cameras);
      final restored = CameraConfig.decodeList(raw);

      expect(restored.length, 2);
      expect(restored[0].model, CameraModel.tapoC210);
      expect(restored[1].model, CameraModel.tapoC212);
      expect(restored[1].ipAddress, '192.168.1.11');
      expect(restored[1].muted, isFalse);
    });
  });
}
