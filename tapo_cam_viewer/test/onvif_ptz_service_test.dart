import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:tapo_cam_viewer/services/onvif_ptz_service.dart';

void main() {
  group('OnvifPtzService', () {
    test('computes OASIS WS-Security SHA-1 PasswordDigest accurately', () {
      final digest = OnvifPtzService.computePasswordDigest(
        rawNonce: utf8.encode('1234567890abcdef'),
        createdIsoUtc: '2026-12-05T10:00:00Z',
        password: 'TapoPass@123',
      );

      expect(digest, '3JP16kSK6/T/lURm0wnuSOc9B5w=');
    });

    test('parses Tapo ONVIF GetSystemDateAndTime UTC timestamp', () {
      const xml = '''
<s:Envelope xmlns:s="http://www.w3.org/2003/05/soap-envelope">
  <s:Body>
    <tds:GetSystemDateAndTimeResponse>
      <tds:SystemDateAndTime>
        <tt:UTCDateTime>
          <tt:Time><tt:Hour>14</tt:Hour><tt:Minute>35</tt:Minute><tt:Second>22</tt:Second></tt:Time>
          <tt:Date><tt:Year>2026</tt:Year><tt:Month>12</tt:Month><tt:Day>5</tt:Day></tt:Date>
        </tt:UTCDateTime>
      </tds:SystemDateAndTime>
    </tds:GetSystemDateAndTimeResponse>
  </s:Body>
</s:Envelope>''';

      final dt = OnvifPtzService.parseUtcDateTime(xml);
      expect(dt, DateTime.utc(2026, 12, 5, 14, 35, 22));
    });

    test('parses Media and PTZ XAddr from GetCapabilities response', () {
      const xml = '''
<tds:GetCapabilitiesResponse>
  <tds:Capabilities>
    <tt:Media><tt:XAddr>http://192.168.0.105:2020/onvif/service</tt:XAddr></tt:Media>
    <tt:PTZ><tt:XAddr>http://192.168.0.105:2020/onvif/service</tt:XAddr></tt:PTZ>
  </tds:Capabilities>
</tds:GetCapabilitiesResponse>''';

      expect(
        OnvifPtzService.parseCapabilityXAddr(xml, 'Media').toString(),
        'http://192.168.0.105:2020/onvif/service',
      );
      expect(
        OnvifPtzService.parseCapabilityXAddr(xml, 'PTZ').toString(),
        'http://192.168.0.105:2020/onvif/service',
      );
    });

    test('parses profile token and PTZ presets', () {
      const profilesXml = '''
<trt:GetProfilesResponse>
  <trt:Profiles token="profile_1" fixed="true">
    <tt:Name>mainStream</tt:Name>
  </trt:Profiles>
</trt:GetProfilesResponse>''';

      expect(OnvifPtzService.parseFirstProfileToken(profilesXml), 'profile_1');

      const presetsXml = '''
<tptz:GetPresetsResponse>
  <tptz:Preset token="1"><tt:Name>Front Door</tt:Name></tptz:Preset>
  <tptz:Preset token="2"><tt:Name>Garage</tt:Name></tptz:Preset>
</tptz:GetPresetsResponse>''';

      final presets = OnvifPtzService.parsePresets(presetsXml);
      expect(presets.length, 2);
      expect(presets[0].token, '1');
      expect(presets[0].name, 'Front Door');
      expect(presets[1].token, '2');
      expect(presets[1].name, 'Garage');
    });

    test('parses WS-Discovery ONVIF probe match', () {
      const discoveryXml = '''
<d:ProbeMatches>
  <d:ProbeMatch>
    <d:Scopes>onvif://www.onvif.org/type/video_encoder onvif://www.onvif.org/name/Tapo_C210</d:Scopes>
    <d:XAddrs>http://192.168.0.108:2020/onvif/device_service</d:XAddrs>
  </d:ProbeMatch>
</d:ProbeMatches>''';

      final cam = OnvifPtzService.parseDiscoveryResponse(
        discoveryXml,
        fallbackIp: '192.168.0.108',
      );
      expect(cam, isNotNull);
      expect(cam!.ipAddress, '192.168.0.108');
      expect(cam.onvifPort, 2020);
      expect(cam.deviceName, 'Tapo C210');
    });
  });
}
