import 'package:flutter_test/flutter_test.dart';
import 'package:pulse_remote/core/constants/remote_buttons.dart';
import 'package:pulse_remote/core/constants/webos_endpoints.dart';
import 'package:pulse_remote/core/constants/webos_manifest.dart';
import 'package:pulse_remote/core/models/tv_models.dart';
import 'package:pulse_remote/core/protocol/demo_tv_client.dart';
import 'package:pulse_remote/core/protocol/pointer_socket.dart';
import 'package:pulse_remote/core/protocol/ssap_client.dart';
import 'package:pulse_remote/core/protocol/ssdp_discovery.dart';
import 'package:pulse_remote/core/protocol/wake_on_lan.dart';
import 'package:pulse_remote/core/storage/pin_hasher.dart';

void main() {
  group('TV models JSON & copyWith', () {
    test('TvDevice round-trips cleanly and clears macAddress when requested', () {
      final timestamp = DateTime.utc(2026, 12, 21, 10, 30, 0);
      final device = TvDevice(
        id: 'living-room',
        name: 'Living Room LG 32"',
        ip: '192.168.1.42',
        macAddress: 'AA:BB:CC:DD:EE:FF',
        useTls: true,
        port: 3001,
        isDemo: false,
        lastConnected: timestamp,
      );

      final roundTripped = TvDevice.fromJson(device.toJson());
      expect(roundTripped, equals(device));

      final cleared = device.copyWith(clearMacAddress: true);
      expect(cleared.macAddress, isNull);
      expect(cleared.ip, device.ip);
    });

    test('TvDevice.fromJson defaults port from useTls when omitted', () {
      final legacy = TvDevice.fromJson(const <String, dynamic>{
        'id': 'legacy',
        'name': 'Old LG',
        'ip': '192.168.1.20',
        'useTls': false,
      });
      expect(legacy.port, 3000);
      expect(legacy.useTls, isFalse);

      final secure = TvDevice.fromJson(const <String, dynamic>{
        'id': 'secure',
        'name': 'New LG',
        'ip': '192.168.1.21',
      });
      expect(secure.port, 3001);
      expect(secure.useTls, isTrue);
    });

    test('TvAppInfo, TvInput, TvChannel round-trip JSON', () {
      const app = TvAppInfo(
        id: 'netflix',
        title: 'Netflix',
        iconUrl: 'http://192.168.1.42/icon.png',
        systemApp: false,
      );
      expect(TvAppInfo.fromJson(app.toJson()), equals(app));

      const input = TvInput(
        id: 'HDMI_1',
        label: 'HDMI 1',
        appId: 'com.webos.app.hdmi1',
        connected: true,
        favorite: true,
      );
      expect(TvInput.fromJson(input.toJson()), equals(input));

      const channel = TvChannel(
        id: 'ch_101',
        number: '101',
        name: 'News HD',
        type: 'HDTV',
      );
      expect(TvChannel.fromJson(channel.toJson()), equals(channel));
    });

    test('TvState defaults safely and supports clearing nullable fields', () {
      const initial = TvState();
      expect(initial.status, ConnectionStatus.disconnected);
      expect(initial.poweredOn, isTrue);
      expect(initial.screenOff, isFalse);
      expect(initial.volume, 0);
      expect(initial.muted, isFalse);
      expect(initial.soundOutput, SoundOutput.unknown);
      expect(initial.apps, isEmpty);

      final populated = initial.copyWith(
        status: ConnectionStatus.connected,
        statusMessage: 'Ready',
        tvName: 'LG TV',
        foregroundAppId: 'netflix',
        currentChannelName: 'News',
        currentChannelNumber: '101',
      );
      final cleared = populated.copyWith(
        clearStatusMessage: true,
        clearTvName: true,
        clearForegroundAppId: true,
        clearCurrentChannel: true,
      );
      expect(cleared.statusMessage, isNull);
      expect(cleared.tvName, isNull);
      expect(cleared.foregroundAppId, isNull);
      expect(cleared.currentChannelName, isNull);
      expect(cleared.currentChannelNumber, isNull);
    });

    test('RemoteMacro round-trips all MacroStepType values', () {
      final steps = MacroStepType.values
          .map((type) => MacroStep(type: type, value: 'val_${type.name}'))
          .toList(growable: false);
      final macro = RemoteMacro(
        id: 'movie-night',
        name: 'Movie Night',
        iconName: 'movie',
        steps: steps,
      );

      final decoded = RemoteMacro.fromJson(macro.toJson());
      expect(decoded, equals(macro));
      expect(decoded.steps.length, MacroStepType.values.length);
    });

    test('AppSettings clamps sensitivity and safely handles unknown enum', () {
      final high = const AppSettings().copyWith(pointerSensitivity: 9.5);
      expect(high.pointerSensitivity, AppSettings.maxPointerSensitivity);

      final low = const AppSettings().copyWith(pointerSensitivity: 0.05);
      expect(low.pointerSensitivity, AppSettings.minPointerSensitivity);

      final fromBadJson = AppSettings.fromJson(const <String, dynamic>{
        'pointerSensitivity': 1.8,
        'hapticsEnabled': false,
        'hardwareVolumeEnabled': true,
        'autoReconnect': false,
        'demoMode': true,
        'accentPreset': 'nonexistent_preset',
        'favoriteAppIds': <String>['netflix', 'youtube.leanback.v4'],
        'pinHash': 'salt:hash',
      });
      expect(fromBadJson.accentPreset, AccentPreset.cyan);
      expect(fromBadJson.pointerSensitivity, 1.8);
      expect(fromBadJson.hapticsEnabled, isFalse);
      expect(fromBadJson.demoMode, isTrue);
      expect(fromBadJson.favoriteAppIds, <String>['netflix', 'youtube.leanback.v4']);

      final unlocked = fromBadJson.copyWith(clearPinHash: true);
      expect(unlocked.pinHash, isNull);
    });
  });

  group('WebOS endpoints, manifest & button mappings', () {
    test('SoundOutput maps to and from LG webOS wire strings', () {
      expect(
        WebOsEndpoints.soundOutputToWebOs(SoundOutput.tvSpeaker),
        'tv_speaker',
      );
      expect(
        WebOsEndpoints.soundOutputToWebOs(SoundOutput.externalArc),
        'external_arc',
      );
      expect(WebOsEndpoints.soundOutputToWebOs(SoundOutput.unknown), isNull);

      expect(
        WebOsEndpoints.soundOutputFromWebOs('external_optical'),
        SoundOutput.optical,
      );
      expect(
        WebOsEndpoints.soundOutputFromWebOs('tv_external_speaker'),
        SoundOutput.tvSpeaker,
      );
      expect(
        WebOsEndpoints.soundOutputFromWebOs('bt_soundbar'),
        SoundOutput.btSoundbar,
      );
      expect(
        WebOsEndpoints.soundOutputFromWebOs('lineout'),
        SoundOutput.lineOut,
      );
      expect(
        WebOsEndpoints.soundOutputFromWebOs('mystery_output'),
        SoundOutput.unknown,
      );
    });

    test('Manifest includes full permissions and optional client-key', () {
      final first = WebOsManifest.buildRegistrationPayload();
      expect(first['pairingType'], 'PROMPT');
      expect(first.containsKey('client-key'), isFalse);

      final manifest = first['manifest'] as Map<String, dynamic>;
      final permissions = manifest['permissions'] as List<String>;
      expect(permissions, contains('CONTROL_INPUT_TEXT'));
      expect(permissions, contains('CONTROL_MOUSE_AND_KEYBOARD'));
      expect(permissions, contains('CONTROL_TV_SCREEN'));
      expect(permissions, contains('WRITE_NOTIFICATION_TOAST'));
      expect(permissions.toSet().length, permissions.length);

      // Mutating returned list must not affect the static constant.
      permissions.add('MUTATION_TEST');
      expect(WebOsManifest.permissions, isNot(contains('MUTATION_TEST')));

      final withKey =
          WebOsManifest.buildRegistrationPayload(clientKey: 'abc123');
      expect(withKey['client-key'], 'abc123');
    });

    test('Every TvButton maps uniquely to a valid webOS button name', () {
      final seen = <String>{};
      for (final button in TvButton.values) {
        final name = webOsButtonName(button);
        expect(name, isNotEmpty);
        expect(kRemoteButtonNames[button], name);
        expect(seen.add(name), isTrue, reason: 'Duplicate mapping for $name');
      }
      expect(kRemoteButtonNames.length, TvButton.values.length);
      expect(webOsButtonName(TvButton.qMenu), 'QMENU');
      expect(webOsButtonName(TvButton.num0), '0');
      expect(webOsButtonName(TvButton.num9), '9');
      expect(webOsButtonName(TvButton.dash), 'DASH');
    });
  });

  group('PinHasher', () {
    test('produces salted SHA-256 format and verifies correctly', () {
      final hashed = PinHasher.hashPin('2580', salt: 'fixedsalt');
      expect(hashed.startsWith('fixedsalt:'), isTrue);
      expect(hashed.split(':').last.length, 64);
      expect(PinHasher.verifyPin('2580', hashed), isTrue);
      expect(PinHasher.verifyPin('2581', hashed), isFalse);
      expect(PinHasher.verifyPin('0000', hashed), isFalse);
    });

    test('uses unique random salts by default', () {
      final a = PinHasher.hashPin('1234');
      final b = PinHasher.hashPin('1234');
      expect(a, isNot(equals(b)));
      expect(PinHasher.verifyPin('1234', a), isTrue);
      expect(PinHasher.verifyPin('1234', b), isTrue);
    });

    test('rejects malformed stored hashes', () {
      expect(PinHasher.verifyPin('1234', ''), isFalse);
      expect(PinHasher.verifyPin('1234', 'nocolonhere'), isFalse);
      expect(PinHasher.verifyPin('1234', ':onlyhash'), isFalse);
      expect(PinHasher.verifyPin('1234', 'onlysalt:'), isFalse);
    });
  });

  group('WakeOnLan', () {
    test('validates strict MAC address formats', () {
      expect(WakeOnLan.isValidMac('AA:BB:CC:DD:EE:FF'), isTrue);
      expect(WakeOnLan.isValidMac('aa:bb:cc:dd:ee:ff'), isTrue);
      expect(WakeOnLan.isValidMac('AA-BB-CC-DD-EE-FF'), isTrue);
      expect(WakeOnLan.isValidMac('AABB.CCDD.EEFF'), isTrue);
      expect(WakeOnLan.isValidMac('aabbccddeeff'), isTrue);

      expect(WakeOnLan.isValidMac(''), isFalse);
      expect(WakeOnLan.isValidMac('AA:BB:CC:DD:EE'), isFalse);
      expect(WakeOnLan.isValidMac('AA:BB:CC:DD:EE:FF:00'), isFalse);
      expect(WakeOnLan.isValidMac('AA:BB-CC:DD:EE:FF'), isFalse);
      expect(WakeOnLan.isValidMac('GG:BB:CC:DD:EE:FF'), isFalse);
    });

    test('builds exact 102-byte magic packet', () {
      final packet = WakeOnLan.buildMagicPacket('01:23:45:67:89:AB');
      expect(packet.length, 102);
      expect(packet.sublist(0, 6), <int>[0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF]);

      const expectedMac = <int>[0x01, 0x23, 0x45, 0x67, 0x89, 0xAB];
      for (var i = 0; i < 16; i++) {
        expect(packet.sublist(6 + i * 6, 12 + i * 6), expectedMac);
      }
    });

    test('throws FormatException for invalid MAC', () {
      expect(
        () => WakeOnLan.buildMagicPacket('invalid-mac'),
        throwsA(isA<FormatException>()),
      );
    });
  });

  group('SsdpDiscovery', () {
    test('builds valid M-SEARCH probe', () {
      final probe = SsdpDiscovery.buildMSearchPacket(mxSeconds: 3);
      expect(probe, startsWith('M-SEARCH * HTTP/1.1\r\n'));
      expect(probe, contains('HOST: 239.255.255.250:1900\r\n'));
      expect(probe, contains('ST: urn:lge-com:service:webos-second-screen:1\r\n'));
      expect(probe, endsWith('\r\n\r\n'));
    });

    test('parses LG webOS responses, ignores non-LG, and dedupes by IP', () {
      final results = SsdpDiscovery.parseResponses(<String>[
        // Non-LG router packet should be ignored.
        'HTTP/1.1 200 OK\r\n'
            'LOCATION: http://192.168.1.1:5000/rootDesc.xml\r\n'
            'ST: urn:schemas-upnp-org:device:InternetGatewayDevice:1\r\n'
            'SERVER: Linux/4.14 UPnP/1.1 Router/1.0\r\n\r\n',
        // First LG packet without friendly name or MAC.
        'HTTP/1.1 200 OK\r\n'
            'LOCATION: http://192.168.1.50:1671/\r\n'
            'ST: urn:lge-com:service:webos-second-screen:1\r\n'
            'USN: uuid:lg-tv-1::urn:lge-com:service:webos-second-screen:1\r\n'
            'SERVER: Linux/3.10 UPnP/1.0 webOS/4.5.0\r\n\r\n',
        // Duplicate IP with richer metadata should merge.
        'HTTP/1.1 200 OK\r\n'
            'LOCATION: http://192.168.1.50:1671/\r\n'
            'ST: urn:lge-com:service:webos-second-screen:1\r\n'
            'FRIENDLY-NAME: Bedroom LG 32"\r\n'
            'MODEL-NAME: 32LM6300PTB\r\n'
            'WAKEUP: MAC=aa:bb:cc:11:22:33;Timeout=60\r\n\r\n',
        // Legacy port 3000 TV prefers non-TLS.
        'HTTP/1.1 200 OK\r\n'
            'LOCATION: http://192.168.1.60:3000/\r\n'
            'ST: urn:lge-com:service:webos-second-screen:1\r\n'
            'X-WebOS-TLS: false\r\n\r\n',
      ]);

      expect(results.length, 2);

      final tv1 = results[0];
      expect(tv1.ip, '192.168.1.50');
      expect(tv1.name, 'Bedroom LG 32"');
      expect(tv1.model, 'webOS/4.5.0');
      expect(tv1.macHint, 'AA:BB:CC:11:22:33');
      expect(tv1.prefersTls, isTrue);

      final tv2 = results[1];
      expect(tv2.ip, '192.168.1.60');
      expect(tv2.prefersTls, isFalse);
    });
  });

  group('PointerSocket frame formatting', () {
    test('formats move, drag, click, scroll, and button frames accurately', () {
      expect(
        PointerSocket.formatMove(12.4, -7.6),
        'type:move\ndx:12\ndy:-8\ndown:0\n\n',
      );
      expect(
        PointerSocket.formatMove(double.nan, double.infinity, dragging: true),
        'type:move\ndx:0\ndy:0\ndown:1\n\n',
      );
      expect(PointerSocket.formatClick(), 'type:click\n\n');
      expect(
        PointerSocket.formatScroll(0, -14.2),
        'type:scroll\ndx:0\ndy:-14\n\n',
      );
      expect(
        PointerSocket.formatButton('HOME\r\n'),
        'type:button\nname:HOME\n\n',
      );
      expect(
        () => PointerSocket.formatButton('  \n '),
        throwsA(isA<ArgumentError>()),
      );
    });
  });

  group('DemoTvClient', () {
    late DemoTvClient client;
    late TvDevice demoDevice;

    setUp(() {
      client = DemoTvClient();
      demoDevice = TvDevice(
        id: 'demo-tv',
        name: 'LG 32LM6300PTB (Demo)',
        ip: '127.0.0.1',
        isDemo: true,
        lastConnected: DateTime.utc(2026, 12, 21),
      );
    });

    tearDown(() {
      client.dispose();
    });

    test('connects, populates catalog, and emits state updates', () async {
      final emitted = <ConnectionStatus>[];
      final sub = client.stateStream.listen((state) {
        emitted.add(state.status);
      });

      final key = await client.connect(device: demoDevice);
      await Future<void>.delayed(Duration.zero);
      expect(key, DemoTvClient.demoClientKey);
      expect(client.currentState.status, ConnectionStatus.connected);
      expect(client.currentState.apps.length, greaterThanOrEqualTo(6));
      expect(client.currentState.inputs.length, 3);
      expect(client.currentState.channels.length, greaterThanOrEqualTo(4));
      expect(emitted, contains(ConnectionStatus.connected));

      await sub.cancel();
    });

    test('handles volume, mute, sound output, apps, inputs, channels, and power',
        () async {
      await client.connect(device: demoDevice);

      await client.setVolume(150);
      expect(client.currentState.volume, 100);
      await client.setVolume(-10);
      expect(client.currentState.volume, 0);

      await client.setMute(true);
      expect(client.currentState.muted, isTrue);
      await client.sendButton(TvButton.volumeUp);
      expect(client.currentState.volume, 1);
      expect(client.currentState.muted, isFalse);

      await client.setSoundOutput(SoundOutput.externalArc);
      expect(client.currentState.soundOutput, SoundOutput.externalArc);

      await client.launchApp('youtube.leanback.v4');
      expect(client.currentState.foregroundAppId, 'youtube.leanback.v4');

      await client.switchInput('HDMI_2');
      expect(client.currentState.foregroundAppId, 'com.webos.app.hdmi2');

      await client.openChannel('ch_108');
      expect(client.currentState.currentChannelNumber, '108');
      expect(client.currentState.currentChannelName, 'Sports Max HD');

      await client.sendButton(TvButton.channelUp);
      expect(client.currentState.currentChannelNumber, '112');

      await client.setScreenOff(true);
      expect(client.currentState.screenOff, isTrue);

      await client.createToast('Dinner is ready!');
      expect(client.lastToast, 'Dinner is ready!');

      await client.turnOff();
      expect(client.currentState.poweredOn, isFalse);
      expect(client.currentState.status, ConnectionStatus.sleeping);

      await client.disconnect();
      expect(client.currentState.status, ConnectionStatus.disconnected);
    });

    test('tracks pointer and IME keyboard operations', () async {
      await client.connect(device: demoDevice);

      await client.movePointer(50, -25);
      expect(client.pointerX, 1010);
      expect(client.pointerY, 515);

      await client.scrollPointer(0, -12);
      expect(client.scrollDeltaY, -12);

      await client.clickPointer();
      expect(client.clickCount, 1);

      await client.insertText('Hello');
      await client.insertText(' LG');
      expect(client.textBuffer, 'Hello LG');

      await client.deleteCharacters(count: 3);
      expect(client.textBuffer, 'Hello');

      await client.insertText('Netflix', replace: true);
      expect(client.textBuffer, 'Netflix');

      await client.insertText('TV😀', replace: true);
      await client.deleteCharacters(count: 1);
      expect(client.textBuffer, 'TV');

      await client.sendEnterKey();
      expect(client.currentState.statusMessage, contains('TV'));
    });
  });

  group('SsapClient disconnected guards', () {
    test('throws SsapException when sending commands before connect', () async {
      final client = SsapClient();
      addTearDown(client.dispose);

      expect(
        () => client.setVolume(10),
        throwsA(isA<SsapException>()),
      );
      expect(
        () => client.sendButton(TvButton.home),
        throwsA(isA<SsapException>()),
      );
      expect(
        () => client.createToast('hi'),
        throwsA(isA<SsapException>()),
      );
      expect(
        const SsapException('boom', code: 404).toString(),
        'SsapException(404): boom',
      );
    });
  });
}
