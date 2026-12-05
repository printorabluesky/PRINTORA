import 'dart:convert';

enum CameraModel {
  tapoC210('Tapo C210', 'stream1', 'stream2', 554, 2020),
  tapoC212('Tapo C212', 'stream1', 'stream2', 554, 2020),
  genericOnvif('Generic ONVIF', 'stream1', 'stream2', 554, 2020);

  const CameraModel(
    this.label,
    this.defaultHdPath,
    this.defaultSdPath,
    this.defaultRtspPort,
    this.defaultOnvifPort,
  );

  final String label;
  final String defaultHdPath;
  final String defaultSdPath;
  final int defaultRtspPort;
  final int defaultOnvifPort;

  static CameraModel fromName(String? value) {
    return CameraModel.values.firstWhere(
      (model) => model.name == value,
      orElse: () => CameraModel.tapoC210,
    );
  }
}

enum StreamQuality {
  hd('HD (2K)', 'stream1'),
  sd('SD (Smooth)', 'stream2');

  const StreamQuality(this.label, this.streamPath);

  final String label;
  final String streamPath;

  static StreamQuality fromName(String? value) {
    return StreamQuality.values.firstWhere(
      (quality) => quality.name == value,
      orElse: () => StreamQuality.sd,
    );
  }
}

class CameraConfig {
  const CameraConfig({
    required this.id,
    required this.name,
    required this.model,
    required this.ipAddress,
    required this.username,
    required this.password,
    this.rtspPort = 554,
    this.onvifPort = 2020,
    this.hdStreamPath = 'stream1',
    this.sdStreamPath = 'stream2',
    this.muted = true,
  });

  final String id;
  final String name;
  final CameraModel model;
  final String ipAddress;
  final String username;
  final String password;
  final int rtspPort;
  final int onvifPort;
  final String hdStreamPath;
  final String sdStreamPath;
  final bool muted;

  String rtspUrl(StreamQuality quality) {
    final encodedUser = Uri.encodeComponent(username.trim());
    final encodedPass = Uri.encodeComponent(password);
    final rawPath = quality == StreamQuality.hd ? hdStreamPath : sdStreamPath;
    final cleanPath = rawPath.startsWith('/') ? rawPath.substring(1) : rawPath;
    final cleanHost = ipAddress.trim();
    if (encodedUser.isEmpty) {
      return 'rtsp://$cleanHost:$rtspPort/$cleanPath';
    }
    return 'rtsp://$encodedUser:$encodedPass@$cleanHost:$rtspPort/$cleanPath';
  }

  Uri get onvifDeviceUri =>
      Uri.parse('http://${ipAddress.trim()}:$onvifPort/onvif/device_service');

  CameraConfig copyWith({
    String? id,
    String? name,
    CameraModel? model,
    String? ipAddress,
    String? username,
    String? password,
    int? rtspPort,
    int? onvifPort,
    String? hdStreamPath,
    String? sdStreamPath,
    bool? muted,
  }) {
    return CameraConfig(
      id: id ?? this.id,
      name: name ?? this.name,
      model: model ?? this.model,
      ipAddress: ipAddress ?? this.ipAddress,
      username: username ?? this.username,
      password: password ?? this.password,
      rtspPort: rtspPort ?? this.rtspPort,
      onvifPort: onvifPort ?? this.onvifPort,
      hdStreamPath: hdStreamPath ?? this.hdStreamPath,
      sdStreamPath: sdStreamPath ?? this.sdStreamPath,
      muted: muted ?? this.muted,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'model': model.name,
      'ipAddress': ipAddress,
      'username': username,
      'password': password,
      'rtspPort': rtspPort,
      'onvifPort': onvifPort,
      'hdStreamPath': hdStreamPath,
      'sdStreamPath': sdStreamPath,
      'muted': muted,
    };
  }

  factory CameraConfig.fromJson(Map<String, dynamic> json) {
    return CameraConfig(
      id: json['id'] as String? ?? DateTime.now().microsecondsSinceEpoch.toString(),
      name: json['name'] as String? ?? 'Tapo Camera',
      model: CameraModel.fromName(json['model'] as String?),
      ipAddress: json['ipAddress'] as String? ?? '',
      username: json['username'] as String? ?? '',
      password: json['password'] as String? ?? '',
      rtspPort: (json['rtspPort'] as num?)?.toInt() ?? 554,
      onvifPort: (json['onvifPort'] as num?)?.toInt() ?? 2020,
      hdStreamPath: json['hdStreamPath'] as String? ?? 'stream1',
      sdStreamPath: json['sdStreamPath'] as String? ?? 'stream2',
      muted: json['muted'] as bool? ?? true,
    );
  }

  static String encodeList(List<CameraConfig> cameras) {
    return jsonEncode(cameras.map((c) => c.toJson()).toList());
  }

  static List<CameraConfig> decodeList(String raw) {
    final decoded = jsonDecode(raw) as List<dynamic>;
    return decoded
        .whereType<Map<String, dynamic>>()
        .map(CameraConfig.fromJson)
        .toList();
  }
}

class CameraPreset {
  const CameraPreset({
    required this.token,
    required this.name,
  });

  final String token;
  final String name;
}

class DiscoveredCamera {
  const DiscoveredCamera({
    required this.ipAddress,
    required this.onvifPort,
    this.deviceName,
  });

  final String ipAddress;
  final int onvifPort;
  final String? deviceName;
}
