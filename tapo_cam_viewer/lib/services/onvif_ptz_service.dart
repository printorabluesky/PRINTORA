import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import '../models/camera_config.dart';

class OnvifException implements Exception {
  const OnvifException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() =>
      statusCode != null ? 'ONVIF ($statusCode): $message' : 'ONVIF: $message';
}

class OnvifSession {
  const OnvifSession({
    required this.deviceUri,
    required this.mediaUri,
    required this.ptzUri,
    required this.profileToken,
    required this.clockOffset,
  });

  final Uri deviceUri;
  final Uri mediaUri;
  final Uri ptzUri;
  final String profileToken;
  final Duration clockOffset;
}

class OnvifPtzService {
  OnvifPtzService({http.Client? httpClient})
      : _client = httpClient ?? http.Client();

  final http.Client _client;
  final Map<String, OnvifSession> _sessions = {};
  final Random _random = Random.secure();

  static const _requestTimeout = Duration(seconds: 6);

  void clearCache([String? cameraId]) {
    if (cameraId == null) {
      _sessions.clear();
    } else {
      _sessions.remove(cameraId);
    }
  }

  /// Generates a spec-compliant WS-Security UsernameToken PasswordDigest:
  /// Base64(SHA1(rawNonceBytes + UTF8(created) + UTF8(password)))
  static String computePasswordDigest({
    required List<int> rawNonce,
    required String createdIsoUtc,
    required String password,
  }) {
    final combined = <int>[
      ...rawNonce,
      ...utf8.encode(createdIsoUtc),
      ...utf8.encode(password),
    ];
    final digest = sha1.convert(combined);
    return base64Encode(digest.bytes);
  }

  static String xmlEscape(String value) {
    return value
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }

  String _buildWsSecurityHeader(
    String username,
    String password, {
    Duration clockOffset = Duration.zero,
  }) {
    final nonceBytes = List<int>.generate(16, (_) => _random.nextInt(256));
    final nonceB64 = base64Encode(nonceBytes);
    final nowUtc = DateTime.now().toUtc().add(clockOffset);
    final created =
        '${nowUtc.toIso8601String().split('.').first}Z';
    final digest = computePasswordDigest(
      rawNonce: nonceBytes,
      createdIsoUtc: created,
      password: password,
    );

    return '''
<Security s:mustUnderstand="1" xmlns="http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-wssecurity-secext-1.0.xsd">
  <UsernameToken>
    <Username>${xmlEscape(username)}</Username>
    <Password Type="http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-username-token-profile-1.0#PasswordDigest">$digest</Password>
    <Nonce EncodingType="http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-soap-message-security-1.0#Base64Binary">$nonceB64</Nonce>
    <Created xmlns="http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-wssecurity-utility-1.0.xsd">$created</Created>
  </UsernameToken>
</Security>''';
  }

  String _buildSoapEnvelope({
    required String bodyXml,
    String? username,
    String? password,
    Duration clockOffset = Duration.zero,
  }) {
    final hasAuth = username != null && username.isNotEmpty;
    final headerXml = hasAuth
        ? '<s:Header>${_buildWsSecurityHeader(username, password ?? '', clockOffset: clockOffset)}</s:Header>'
        : '<s:Header/>';

    return '''<?xml version="1.0" encoding="UTF-8"?>
<s:Envelope xmlns:s="http://www.w3.org/2003/05/soap-envelope"
            xmlns:tds="http://www.onvif.org/ver10/device/wsdl"
            xmlns:trt="http://www.onvif.org/ver10/media/wsdl"
            xmlns:tptz="http://www.onvif.org/ver20/ptz/wsdl"
            xmlns:tt="http://www.onvif.org/ver10/schema">
  $headerXml
  <s:Body>
    $bodyXml
  </s:Body>
</s:Envelope>''';
  }

  Future<String> _postSoap({
    required Uri uri,
    required String action,
    required String bodyXml,
    CameraConfig? camera,
    Duration clockOffset = Duration.zero,
    bool authenticated = true,
  }) async {
    final envelope = _buildSoapEnvelope(
      bodyXml: bodyXml,
      username: authenticated ? camera?.username : null,
      password: authenticated ? camera?.password : null,
      clockOffset: clockOffset,
    );

    final response = await _client
        .post(
          uri,
          headers: {
            'Content-Type':
                'application/soap+xml; charset=utf-8; action="$action"',
            'SOAPAction': '"$action"',
          },
          body: utf8.encode(envelope),
        )
        .timeout(_requestTimeout);

    if (response.statusCode == 401 || response.statusCode == 403) {
      throw OnvifException(
        'Authentication failed. Check the Tapo Camera Account username & password.',
        statusCode: response.statusCode,
      );
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final fault = extractSoapFault(response.body);
      throw OnvifException(
        fault ?? 'Camera rejected ONVIF command.',
        statusCode: response.statusCode,
      );
    }

    return utf8.decode(response.bodyBytes, allowMalformed: true);
  }

  Future<Duration> _fetchClockOffset(Uri deviceUri) async {
    try {
      final xml = await _postSoap(
        uri: deviceUri,
        action: 'http://www.onvif.org/ver10/device/wsdl/GetSystemDateAndTime',
        bodyXml: '<tds:GetSystemDateAndTime/>',
        authenticated: false,
      );
      final cameraUtc = parseUtcDateTime(xml);
      if (cameraUtc != null) {
        return cameraUtc.difference(DateTime.now().toUtc());
      }
    } catch (_) {
      // Fallback to local clock if camera does not respond to GetSystemDateAndTime
    }
    return Duration.zero;
  }

  Future<OnvifSession> ensureSession(
    CameraConfig camera, {
    bool forceRefresh = false,
  }) async {
    final cacheKey = '${camera.id}_${camera.ipAddress}_${camera.onvifPort}_${camera.username}';
    if (!forceRefresh && _sessions.containsKey(cacheKey)) {
      return _sessions[cacheKey]!;
    }

    final deviceUri = camera.onvifDeviceUri;
    final clockOffset = await _fetchClockOffset(deviceUri);

    Uri mediaUri = Uri.parse(
      'http://${camera.ipAddress.trim()}:${camera.onvifPort}/onvif/service',
    );
    Uri ptzUri = mediaUri;

    try {
      final capXml = await _postSoap(
        uri: deviceUri,
        action: 'http://www.onvif.org/ver10/device/wsdl/GetCapabilities',
        bodyXml: '''
<tds:GetCapabilities>
  <tds:Category>All</tds:Category>
</tds:GetCapabilities>''',
        camera: camera,
        clockOffset: clockOffset,
      );

      final parsedMedia = parseCapabilityXAddr(capXml, 'Media');
      final parsedPtz = parseCapabilityXAddr(capXml, 'PTZ');
      if (parsedMedia != null) {
        mediaUri = _normalizeLanUri(parsedMedia, camera);
      }
      if (parsedPtz != null) {
        ptzUri = _normalizeLanUri(parsedPtz, camera);
      }
    } on OnvifException {
      rethrow;
    } catch (_) {
      // Keep default Tapo ONVIF service path if GetCapabilities varies
    }

    String profileToken = 'profile_1';
    final profilesXml = await _postSoap(
      uri: mediaUri,
      action: 'http://www.onvif.org/ver10/media/wsdl/GetProfiles',
      bodyXml: '<trt:GetProfiles/>',
      camera: camera,
      clockOffset: clockOffset,
    );
    final extractedToken = parseFirstProfileToken(profilesXml);
    if (extractedToken != null && extractedToken.isNotEmpty) {
      profileToken = extractedToken;
    }

    final session = OnvifSession(
      deviceUri: deviceUri,
      mediaUri: mediaUri,
      ptzUri: ptzUri,
      profileToken: profileToken,
      clockOffset: clockOffset,
    );
    _sessions[cacheKey] = session;
    return session;
  }

  /// Replaces internal loopback/hostname in camera XAddr with the configured IP if needed.
  Uri _normalizeLanUri(Uri xAddr, CameraConfig camera) {
    final host = xAddr.host;
    if (host.isEmpty || host == '0.0.0.0' || host == '127.0.0.1') {
      return xAddr.replace(
        host: camera.ipAddress.trim(),
        port: xAddr.hasPort ? xAddr.port : camera.onvifPort,
      );
    }
    return xAddr;
  }

  Future<String> testConnection(CameraConfig camera) async {
    final session = await ensureSession(camera, forceRefresh: true);
    return 'Connected! Profile: ${session.profileToken} (PTZ: ${session.ptzUri.path})';
  }

  Future<void> continuousMove(
    CameraConfig camera, {
    required double pan,
    required double tilt,
    double zoom = 0.0,
  }) async {
    final session = await ensureSession(camera);
    final clampedPan = pan.clamp(-1.0, 1.0).toStringAsFixed(2);
    final clampedTilt = tilt.clamp(-1.0, 1.0).toStringAsFixed(2);
    final zoomXml = zoom.abs() > 0.01
        ? '<tt:Zoom x="${zoom.clamp(-1.0, 1.0).toStringAsFixed(2)}"/>'
        : '';

    await _postSoap(
      uri: session.ptzUri,
      action: 'http://www.onvif.org/ver20/ptz/wsdl/ContinuousMove',
      bodyXml: '''
<tptz:ContinuousMove>
  <tptz:ProfileToken>${xmlEscape(session.profileToken)}</tptz:ProfileToken>
  <tptz:Velocity>
    <tt:PanTilt x="$clampedPan" y="$clampedTilt"/>
    $zoomXml
  </tptz:Velocity>
</tptz:ContinuousMove>''',
      camera: camera,
      clockOffset: session.clockOffset,
    );
  }

  Future<void> stop(CameraConfig camera) async {
    final session = await ensureSession(camera);
    await _postSoap(
      uri: session.ptzUri,
      action: 'http://www.onvif.org/ver20/ptz/wsdl/Stop',
      bodyXml: '''
<tptz:Stop>
  <tptz:ProfileToken>${xmlEscape(session.profileToken)}</tptz:ProfileToken>
  <tptz:PanTilt>true</tptz:PanTilt>
  <tptz:Zoom>true</tptz:Zoom>
</tptz:Stop>''',
      camera: camera,
      clockOffset: session.clockOffset,
    );
  }

  /// Moves the camera in a short burst — ideal for Android TV D-Pad taps and keyboard clicks.
  Future<void> stepMove(
    CameraConfig camera, {
    required double pan,
    required double tilt,
    Duration duration = const Duration(milliseconds: 350),
  }) async {
    await continuousMove(camera, pan: pan, tilt: tilt);
    await Future<void>.delayed(duration);
    await stop(camera);
  }

  Future<List<CameraPreset>> getPresets(CameraConfig camera) async {
    final session = await ensureSession(camera);
    final xml = await _postSoap(
      uri: session.ptzUri,
      action: 'http://www.onvif.org/ver20/ptz/wsdl/GetPresets',
      bodyXml: '''
<tptz:GetPresets>
  <tptz:ProfileToken>${xmlEscape(session.profileToken)}</tptz:ProfileToken>
</tptz:GetPresets>''',
      camera: camera,
      clockOffset: session.clockOffset,
    );
    return parsePresets(xml);
  }

  Future<void> gotoPreset(CameraConfig camera, String presetToken) async {
    final session = await ensureSession(camera);
    await _postSoap(
      uri: session.ptzUri,
      action: 'http://www.onvif.org/ver20/ptz/wsdl/GotoPreset',
      bodyXml: '''
<tptz:GotoPreset>
  <tptz:ProfileToken>${xmlEscape(session.profileToken)}</tptz:ProfileToken>
  <tptz:PresetToken>${xmlEscape(presetToken)}</tptz:PresetToken>
</tptz:GotoPreset>''',
      camera: camera,
      clockOffset: session.clockOffset,
    );
  }

  Future<void> setPreset(CameraConfig camera, String presetName) async {
    final session = await ensureSession(camera);
    await _postSoap(
      uri: session.ptzUri,
      action: 'http://www.onvif.org/ver20/ptz/wsdl/SetPreset',
      bodyXml: '''
<tptz:SetPreset>
  <tptz:ProfileToken>${xmlEscape(session.profileToken)}</tptz:ProfileToken>
  <tptz:PresetName>${xmlEscape(presetName)}</tptz:PresetName>
</tptz:SetPreset>''',
      camera: camera,
      clockOffset: session.clockOffset,
    );
  }

  Future<void> removePreset(CameraConfig camera, String presetToken) async {
    final session = await ensureSession(camera);
    await _postSoap(
      uri: session.ptzUri,
      action: 'http://www.onvif.org/ver20/ptz/wsdl/RemovePreset',
      bodyXml: '''
<tptz:RemovePreset>
  <tptz:ProfileToken>${xmlEscape(session.profileToken)}</tptz:ProfileToken>
  <tptz:PresetToken>${xmlEscape(presetToken)}</tptz:PresetToken>
</tptz:RemovePreset>''',
      camera: camera,
      clockOffset: session.clockOffset,
    );
  }

  /// Sends an ONVIF WS-Discovery UDP multicast probe to discover Tapo / ONVIF cameras on LAN.
  Future<List<DiscoveredCamera>> discoverCamerasOnLan({
    Duration timeout = const Duration(milliseconds: 2500),
  }) async {
    final found = <String, DiscoveredCamera>{};
    RawDatagramSocket? socket;
    try {
      socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      socket.broadcastEnabled = true;

      final messageId =
          'urn:uuid:${DateTime.now().microsecondsSinceEpoch}-${_random.nextInt(999999)}';
      final probe = '''<?xml version="1.0" encoding="UTF-8"?>
<e:Envelope xmlns:e="http://www.w3.org/2003/05/soap-envelope"
            xmlns:w="http://schemas.xmlsoap.org/ws/2004/08/addressing"
            xmlns:d="http://schemas.xmlsoap.org/ws/2005/04/discovery"
            xmlns:dn="http://www.onvif.org/ver10/network/wsdl">
  <e:Header>
    <w:MessageID>$messageId</w:MessageID>
    <w:To>urn:schemas-xmlsoap-org:ws:2005:04:discovery</w:To>
    <w:Action>http://schemas.xmlsoap.org/ws/2005/04/discovery/Probe</w:Action>
  </e:Header>
  <e:Body>
    <d:Probe>
      <d:Types>dn:NetworkVideoTransmitter</d:Types>
    </d:Probe>
  </e:Body>
</e:Envelope>''';

      final sub = socket.listen((event) {
        if (event != RawSocketEvent.read) return;
        final datagram = socket?.receive();
        if (datagram == null) return;
        final body = utf8.decode(datagram.data, allowMalformed: true);
        final discovered = parseDiscoveryResponse(
          body,
          fallbackIp: datagram.address.address,
        );
        if (discovered != null) {
          found[discovered.ipAddress] = discovered;
        }
      });

      final target = InternetAddress('239.255.255.250');
      socket.send(utf8.encode(probe), target, 3702);
      await Future<void>.delayed(const Duration(milliseconds: 400));
      socket.send(utf8.encode(probe), target, 3702);

      await Future<void>.delayed(timeout);
      await sub.cancel();
    } catch (_) {
      // Some routers/sandboxes block multicast; return whatever was found.
    } finally {
      socket?.close();
    }

    return found.values.toList();
  }

  // ---- Pure XML parsing helpers (unit-tested) ----

  static DateTime? parseUtcDateTime(String xml) {
    final utcBlockMatch = RegExp(
      r'<[^>]*UTCDateTime[^>]*>([\s\S]*?)</[^>]*UTCDateTime>',
      caseSensitive: false,
    ).firstMatch(xml);
    final scope = utcBlockMatch?.group(1) ?? xml;

    int? readTag(String tag) {
      final m = RegExp(
        '<[^>]*$tag[^>]*>\\s*(\\d+)\\s*</[^>]*$tag>',
        caseSensitive: false,
      ).firstMatch(scope);
      return m != null ? int.tryParse(m.group(1)!) : null;
    }

    final year = readTag('Year');
    final month = readTag('Month');
    final day = readTag('Day');
    final hour = readTag('Hour');
    final minute = readTag('Minute');
    final second = readTag('Second');

    if (year == null ||
        month == null ||
        day == null ||
        hour == null ||
        minute == null ||
        second == null) {
      return null;
    }
    return DateTime.utc(year, month, day, hour, minute, second);
  }

  static Uri? parseCapabilityXAddr(String xml, String sectionName) {
    final sectionMatch = RegExp(
      '<[^>]*$sectionName[^>]*>([\\s\\S]*?)</[^>]*$sectionName>',
      caseSensitive: false,
    ).firstMatch(xml);
    if (sectionMatch == null) return null;

    final xAddrMatch = RegExp(
      r'<[^>]*XAddr[^>]*>\s*([^<\s]+)\s*</[^>]*XAddr>',
      caseSensitive: false,
    ).firstMatch(sectionMatch.group(1)!);
    if (xAddrMatch == null) return null;
    return Uri.tryParse(xAddrMatch.group(1)!.trim());
  }

  static String? parseFirstProfileToken(String xml) {
    final match = RegExp(
      r'<[^>]*Profiles\b[^>]*\btoken="([^"]+)"',
      caseSensitive: false,
    ).firstMatch(xml);
    return match?.group(1);
  }

  static List<CameraPreset> parsePresets(String xml) {
    final presets = <CameraPreset>[];
    final matches = RegExp(
      r'<[^>]*Preset\b[^>]*\btoken="([^"]+)"[^>]*>([\s\S]*?)</[^>]*Preset>',
      caseSensitive: false,
    ).allMatches(xml);

    for (final m in matches) {
      final token = m.group(1)!.trim();
      final inner = m.group(2) ?? '';
      final nameMatch = RegExp(
        r'<[^>]*Name[^>]*>([\s\S]*?)</[^>]*Name>',
        caseSensitive: false,
      ).firstMatch(inner);
      final rawName = nameMatch?.group(1)?.trim();
      final name = (rawName != null && rawName.isNotEmpty)
          ? rawName
          : 'Preset $token';
      presets.add(CameraPreset(token: token, name: name));
    }
    return presets;
  }

  static DiscoveredCamera? parseDiscoveryResponse(
    String xml, {
    required String fallbackIp,
  }) {
    final xAddrsMatch = RegExp(
      r'<[^>]*XAddrs[^>]*>([\s\S]*?)</[^>]*XAddrs>',
      caseSensitive: false,
    ).firstMatch(xml);

    String ip = fallbackIp;
    int port = 2020;

    if (xAddrsMatch != null) {
      final urls = xAddrsMatch.group(1)!.trim().split(RegExp(r'\s+'));
      for (final rawUrl in urls) {
        final uri = Uri.tryParse(rawUrl);
        if (uri != null && uri.host.isNotEmpty) {
          ip = uri.host;
          port = uri.hasPort ? uri.port : 80;
          break;
        }
      }
    }

    String? name;
    final nameMatch = RegExp(
      r'onvif://www\.onvif\.org/name/([^\s<]+)',
      caseSensitive: false,
    ).firstMatch(xml);
    if (nameMatch != null) {
      name = Uri.decodeComponent(nameMatch.group(1)!).replaceAll('_', ' ');
    }

    return DiscoveredCamera(
      ipAddress: ip,
      onvifPort: port,
      deviceName: name,
    );
  }

  static String? extractSoapFault(String xml) {
    final textMatch = RegExp(
      r'<[^>]*Text[^>]*>([\s\S]*?)</[^>]*Text>',
      caseSensitive: false,
    ).firstMatch(xml);
    if (textMatch != null && textMatch.group(1)!.trim().isNotEmpty) {
      return textMatch.group(1)!.trim();
    }
    final reasonMatch = RegExp(
      r'<[^>]*faultstring[^>]*>([\s\S]*?)</[^>]*faultstring>',
      caseSensitive: false,
    ).firstMatch(xml);
    return reasonMatch?.group(1)?.trim();
  }

  void dispose() {
    _client.close();
  }
}
