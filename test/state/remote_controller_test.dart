import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pulse_remote/core/models/tv_models.dart';
import 'package:pulse_remote/core/protocol/demo_tv_client.dart';
import 'package:pulse_remote/core/protocol/ssdp_discovery.dart';
import 'package:pulse_remote/core/protocol/tv_client_interface.dart';
import 'package:pulse_remote/core/storage/pin_hasher.dart';
import 'package:pulse_remote/core/storage/tv_storage.dart';
import 'package:pulse_remote/platform/haptics_service.dart';
import 'package:pulse_remote/platform/hardware_volume_bridge.dart';
import 'package:pulse_remote/state/remote_controller.dart';

class _InMemoryTvStorage implements TvStorage {
  List<TvDevice> devices = <TvDevice>[];
  String? activeDeviceId;
  final Map<String, String> clientKeys = <String, String>{};
  final Map<String, String> trustedCerts = <String, String>{};
  AppSettings settings = const AppSettings();
  List<RemoteMacro> macros = <RemoteMacro>[];

  @override
  Future<List<TvDevice>> loadDevices() async => List<TvDevice>.from(devices);

  @override
  Future<void> saveDevices(List<TvDevice> next) async {
    devices = List<TvDevice>.from(next);
  }

  @override
  Future<String?> loadActiveDeviceId() async => activeDeviceId;

  @override
  Future<void> saveActiveDeviceId(String? id) async {
    activeDeviceId = id;
  }

  @override
  Future<String?> loadClientKey(String deviceId) async => clientKeys[deviceId];

  @override
  Future<void> saveClientKey(String deviceId, String key) async {
    clientKeys[deviceId] = key;
  }

  @override
  Future<void> deleteClientKey(String deviceId) async {
    clientKeys.remove(deviceId);
  }

  @override
  Future<String?> loadTrustedCertSha256(String deviceId) async =>
      trustedCerts[deviceId];

  @override
  Future<void> saveTrustedCertSha256(String deviceId, String sha256Hex) async {
    trustedCerts[deviceId] = sha256Hex;
  }

  @override
  Future<AppSettings> loadSettings() async => settings;

  @override
  Future<void> saveSettings(AppSettings next) async {
    settings = next;
  }

  @override
  Future<List<RemoteMacro>> loadMacros() async =>
      List<RemoteMacro>.from(macros);

  @override
  Future<void> saveMacros(List<RemoteMacro> next) async {
    macros = List<RemoteMacro>.from(next);
  }
}

class _FakeDiscovery extends SsdpDiscovery {
  _FakeDiscovery(this.results);

  final List<DiscoveredTv> results;
  int discoverCalls = 0;

  @override
  Future<List<DiscoveredTv>> discover({
    Duration timeout = const Duration(seconds: 4),
  }) async {
    discoverCalls += 1;
    return results;
  }
}

class _RecordingHaptics extends HapticsService {
  _RecordingHaptics() : super(enabled: true);

  int lightCalls = 0;
  int mediumCalls = 0;
  int selectionCalls = 0;
  int heavyCalls = 0;

  @override
  Future<void> lightImpact() async {
    if (enabled) {
      lightCalls += 1;
    }
  }

  @override
  Future<void> mediumImpact() async {
    if (enabled) {
      mediumCalls += 1;
    }
  }

  @override
  Future<void> selectionClick() async {
    if (enabled) {
      selectionCalls += 1;
    }
  }

  @override
  Future<void> heavyImpact() async {
    if (enabled) {
      heavyCalls += 1;
    }
  }
}

class _RecordingTvClient implements TvClientInterface {
  _RecordingTvClient({this.failNextConnect = false});

  final StreamController<TvState> _controller =
      StreamController<TvState>.broadcast();
  TvState _state = const TvState();
  bool failNextConnect;
  int connectCalls = 0;
  int disconnectCalls = 0;
  int turnOffCalls = 0;
  int refreshCalls = 0;
  final List<String> events = <String>[];
  final List<TvButton> buttons = <TvButton>[];
  final List<(double, double, bool)> moves = <(double, double, bool)>[];
  final List<(double, double)> scrolls = <(double, double)>[];
  int clicks = 0;
  String? returnedClientKey = 'test-client-key';

  @override
  Stream<TvState> get stateStream => _controller.stream;

  @override
  TvState get currentState => _state;

  void emitState(TvState next) {
    _state = next;
    if (!_controller.isClosed) {
      _controller.add(next);
    }
  }

  @override
  Future<String?> connect({
    required TvDevice device,
    String? existingClientKey,
    void Function(ConnectionStatus status, String? message)? onStatus,
  }) async {
    connectCalls += 1;
    onStatus?.call(ConnectionStatus.connecting, 'Connecting...');
    if (failNextConnect) {
      failNextConnect = false;
      throw Exception('TV unreachable');
    }
    _state = _state.copyWith(
      status: ConnectionStatus.connected,
      statusMessage: 'Connected',
      tvName: device.name,
      poweredOn: true,
      volume: _state.volume == 0 ? 15 : _state.volume,
      apps: const <TvAppInfo>[
        TvAppInfo(id: 'netflix', title: 'Netflix'),
        TvAppInfo(id: 'youtube.leanback.v4', title: 'YouTube'),
        TvAppInfo(id: 'amazon', title: 'Prime Video'),
      ],
      inputs: const <TvInput>[
        TvInput(id: 'HDMI_1', label: 'HDMI 1', connected: true),
      ],
      channels: const <TvChannel>[
        TvChannel(id: 'ch_1', number: '1', name: 'News'),
      ],
    );
    onStatus?.call(ConnectionStatus.connected, 'Connected');
    emitState(_state);
    return existingClientKey ?? returnedClientKey;
  }

  @override
  Future<void> disconnect() async {
    disconnectCalls += 1;
    emitState(_state.copyWith(status: ConnectionStatus.disconnected));
  }

  @override
  Future<void> sendButton(TvButton button) async {
    buttons.add(button);
    events.add('button:${button.name}');
  }

  @override
  Future<void> movePointer(double dx, double dy, {bool dragging = false}) async {
    moves.add((dx, dy, dragging));
    events.add('move:$dx,$dy,$dragging');
  }

  @override
  Future<void> clickPointer() async {
    clicks += 1;
    events.add('click');
  }

  @override
  Future<void> scrollPointer(double dx, double dy) async {
    scrolls.add((dx, dy));
    events.add('scroll:$dx,$dy');
  }

  @override
  Future<void> insertText(String text, {bool replace = false}) async {
    events.add('text:$text:$replace');
  }

  @override
  Future<void> sendEnterKey() async {
    events.add('enter');
  }

  @override
  Future<void> deleteCharacters({int count = 1}) async {
    events.add('backspace:$count');
  }

  @override
  Future<void> setVolume(int level) async {
    events.add('volume:$level');
    emitState(_state.copyWith(volume: level));
  }

  @override
  Future<void> setMute(bool muted) async {
    events.add('mute:$muted');
    emitState(_state.copyWith(muted: muted));
  }

  @override
  Future<void> setSoundOutput(SoundOutput output) async {
    events.add('soundOutput:${output.name}');
    emitState(_state.copyWith(soundOutput: output));
  }

  @override
  Future<void> launchApp(String appId) async {
    events.add('app:$appId');
    emitState(_state.copyWith(foregroundAppId: appId));
  }

  @override
  Future<void> switchInput(String inputId) async {
    events.add('input:$inputId');
  }

  @override
  Future<void> openChannel(String channelId) async {
    events.add('channel:$channelId');
  }

  @override
  Future<void> turnOff() async {
    turnOffCalls += 1;
    events.add('turnOff');
    emitState(
      _state.copyWith(
        poweredOn: false,
        status: ConnectionStatus.sleeping,
      ),
    );
  }

  @override
  Future<void> setScreenOff(bool off) async {
    events.add('screenOff:$off');
    emitState(_state.copyWith(screenOff: off));
  }

  @override
  Future<void> createToast(String message) async {
    events.add('toast:$message');
  }

  @override
  Future<void> refreshCatalog() async {
    refreshCalls += 1;
    events.add('refresh');
  }

  @override
  void dispose() {
    if (!_controller.isClosed) {
      unawaited(_controller.close());
    }
  }
}

class _PairingHoldTvClient implements TvClientInterface {
  _PairingHoldTvClient(
    this._completer, {
    this.emitDisconnectedFirst = false,
  });

  final Completer<String?> _completer;
  final bool emitDisconnectedFirst;
  final StreamController<TvState> _controller =
      StreamController<TvState>.broadcast();
  TvState _state = const TvState();
  int disconnectCalls = 0;

  @override
  Stream<TvState> get stateStream => _controller.stream;

  @override
  TvState get currentState => _state;

  void _emit(TvState next) {
    _state = next;
    if (!_controller.isClosed) {
      _controller.add(next);
    }
  }

  @override
  Future<String?> connect({
    required TvDevice device,
    String? existingClientKey,
    void Function(ConnectionStatus status, String? message)? onStatus,
  }) async {
    if (emitDisconnectedFirst) {
      _emit(_state.copyWith(status: ConnectionStatus.disconnected));
    }
    _emit(
      TvState(
        status: ConnectionStatus.awaitingPairing,
        statusMessage: 'Accept prompt on TV',
        tvName: device.name,
      ),
    );
    onStatus?.call(ConnectionStatus.awaitingPairing, 'Accept prompt on TV');
    final key = await _completer.future;
    _emit(
      TvState(
        status: ConnectionStatus.connected,
        statusMessage: 'Connected',
        tvName: device.name,
        poweredOn: true,
      ),
    );
    onStatus?.call(ConnectionStatus.connected, 'Connected');
    return key;
  }

  @override
  Future<void> disconnect() async {
    disconnectCalls += 1;
    _emit(_state.copyWith(status: ConnectionStatus.disconnected));
  }

  @override
  Future<void> sendButton(TvButton button) async {}

  @override
  Future<void> movePointer(double dx, double dy, {bool dragging = false}) async {}

  @override
  Future<void> clickPointer() async {}

  @override
  Future<void> scrollPointer(double dx, double dy) async {}

  @override
  Future<void> insertText(String text, {bool replace = false}) async {}

  @override
  Future<void> sendEnterKey() async {}

  @override
  Future<void> deleteCharacters({int count = 1}) async {}

  @override
  Future<void> setVolume(int level) async {}

  @override
  Future<void> setMute(bool muted) async {}

  @override
  Future<void> setSoundOutput(SoundOutput output) async {}

  @override
  Future<void> launchApp(String appId) async {}

  @override
  Future<void> switchInput(String inputId) async {}

  @override
  Future<void> openChannel(String channelId) async {}

  @override
  Future<void> turnOff() async {}

  @override
  Future<void> setScreenOff(bool off) async {}

  @override
  Future<void> createToast(String message) async {}

  @override
  Future<void> refreshCatalog() async {}

  @override
  void dispose() {
    if (!_controller.isClosed) {
      unawaited(_controller.close());
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const MethodChannel volumeChannel =
      MethodChannel(HardwareVolumeBridge.channelName);

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(volumeChannel, (MethodCall call) async {
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(volumeChannel, null);
  });

  group('init and onboarding', () {
    test('seeds starter macros and needs onboarding when empty', () async {
      final storage = _InMemoryTvStorage();
      final controller = RemoteController(
        storage: storage,
        haptics: _RecordingHaptics(),
      );
      addTearDown(controller.dispose);

      await controller.init();

      expect(controller.initialized, isTrue);
      expect(controller.needsOnboarding, isTrue);
      expect(controller.isLocked, isFalse);
      expect(controller.macros.length, equals(4));
      expect(storage.macros.length, equals(4));
    });

    test('connects to persisted active TV on init', () async {
      final storage = _InMemoryTvStorage();
      final tv = TvDevice(
        id: 'tv_1',
        name: 'Bedroom LG',
        ip: '192.168.1.44',
        lastConnected: DateTime.utc(2026, 12, 1),
      );
      storage.devices = <TvDevice>[tv];
      storage.activeDeviceId = tv.id;

      final recordedClients = <_RecordingTvClient>[];
      final controller = RemoteController(
        storage: storage,
        clientFactory: (_) {
          final client = _RecordingTvClient();
          recordedClients.add(client);
          return client;
        },
        haptics: _RecordingHaptics(),
      );
      addTearDown(controller.dispose);

      await controller.init();

      expect(controller.needsOnboarding, isFalse);
      expect(controller.activeDevice?.id, equals('tv_1'));
      expect(controller.isConnected, isTrue);
      expect(recordedClients.length, equals(1));
      expect(storage.clientKeys['tv_1'], equals('test-client-key'));
    });
  });

  group('demo mode', () {
    test('switches live to DemoTvClient and back cleanly', () async {
      final storage = _InMemoryTvStorage();
      final controller = RemoteController(
        storage: storage,
        haptics: _RecordingHaptics(),
      );
      addTearDown(controller.dispose);

      await controller.init();
      expect(controller.needsOnboarding, isTrue);

      await controller.enableDemoMode(true);
      expect(controller.isDemoMode, isTrue);
      expect(controller.needsOnboarding, isFalse);
      expect(controller.isConnected, isTrue);
      expect(controller.activeDevice?.isDemo, isTrue);
      expect(controller.tvState.apps, isNotEmpty);

      await controller.enableDemoMode(false);
      expect(controller.isDemoMode, isFalse);
      expect(controller.needsOnboarding, isTrue);
      expect(controller.isConnected, isFalse);
    });

    test('DemoTvClient supports volume clamping and mute via controller',
        () async {
      final storage = _InMemoryTvStorage();
      final controller = RemoteController(
        storage: storage,
        clientFactory: (_) => DemoTvClient(),
        haptics: _RecordingHaptics(),
      );
      addTearDown(controller.dispose);

      await controller.init();
      await controller.enableDemoMode(true);

      await controller.setVolume(140);
      expect(controller.volume, equals(100));

      await controller.setVolume(-25);
      expect(controller.volume, equals(0));

      final wasMuted = controller.isMuted;
      await controller.toggleMute();
      await Future<void>.delayed(Duration.zero);
      expect(controller.isMuted, equals(!wasMuted));
    });
  });

  group('multi-TV management and discovery', () {
    test('adds, deduplicates, renames, updates MAC, selects, and removes TVs',
        () async {
      final storage = _InMemoryTvStorage();
      final controller = RemoteController(
        storage: storage,
        clientFactory: (_) => _RecordingTvClient(),
        haptics: _RecordingHaptics(),
      );
      addTearDown(controller.dispose);

      await controller.init();
      await controller.enableDemoMode(true);

      await controller.addAndConnectDevice(
        name: 'Living Room',
        ip: '192.168.1.10',
        macAddress: 'AA:BB:CC:DD:EE:FF',
      );
      expect(controller.isDemoMode, isFalse);
      expect(controller.devices.length, equals(1));
      final firstId = controller.devices.first.id;

      // Re-adding the same IP updates in place without duplicating.
      await controller.addAndConnectDevice(
        name: 'Living Room OLED',
        ip: '192.168.1.10',
      );
      expect(controller.devices.length, equals(1));
      expect(controller.devices.first.name, equals('Living Room OLED'));
      expect(controller.devices.first.macAddress, equals('AA:BB:CC:DD:EE:FF'));

      await controller.addAndConnectDevice(
        name: 'Kitchen TV',
        ip: '192.168.1.20',
      );
      expect(controller.devices.length, equals(2));
      final secondId = controller.devices[1].id;
      expect(controller.activeDevice?.id, equals(secondId));

      await controller.renameDevice(secondId, 'Den TV');
      expect(controller.activeDevice?.name, equals('Den TV'));

      await controller.updateDeviceMac(firstId, 'not-a-mac');
      expect(controller.feedbackBanner, contains('Invalid MAC'));

      await controller.updateDeviceMac(firstId, null);
      expect(
        controller.devices.firstWhere((d) => d.id == firstId).macAddress,
        isNull,
      );

      await controller.selectDevice(firstId);
      expect(controller.activeDevice?.id, equals(firstId));

      await controller.removeDevice(firstId);
      expect(controller.devices.length, equals(1));
      expect(controller.activeDevice?.id, equals(secondId));
      expect(storage.clientKeys.containsKey(firstId), isFalse);

      await controller.removeDevice(secondId);
      expect(controller.devices, isEmpty);
      expect(controller.activeDevice, isNull);
      expect(controller.isConnected, isFalse);
    });

    test('validates empty IP and invalid MAC on addAndConnectDevice', () async {
      final storage = _InMemoryTvStorage();
      final controller = RemoteController(
        storage: storage,
        haptics: _RecordingHaptics(),
      );
      addTearDown(controller.dispose);
      await controller.init();

      final initialSeq = controller.feedbackSeq;
      await controller.addAndConnectDevice(name: 'Bad IP', ip: '   ');
      expect(controller.devices, isEmpty);
      expect(controller.feedbackSeq, equals(initialSeq + 1));

      await controller.addAndConnectDevice(
        name: 'Bad MAC',
        ip: '192.168.1.50',
        macAddress: 'ZZ:11',
      );
      expect(controller.devices, isEmpty);
      expect(controller.feedbackBanner, contains('Invalid MAC'));
    });

    test('discoverTvs populates results without breaking active connection',
        () async {
      final storage = _InMemoryTvStorage();
      final discovery = _FakeDiscovery(const <DiscoveredTv>[
        DiscoveredTv(
          ip: '192.168.1.77',
          name: 'LG 32LK610',
          prefersTls: true,
        ),
      ]);
      final controller = RemoteController(
        storage: storage,
        discovery: discovery,
        clientFactory: (_) => _RecordingTvClient(),
        haptics: _RecordingHaptics(),
      );
      addTearDown(controller.dispose);

      await controller.init();
      await controller.addAndConnectDevice(
        name: 'Living Room',
        ip: '192.168.1.10',
      );

      await controller.discoverTvs();
      expect(discovery.discoverCalls, equals(1));
      expect(controller.discoveredDevices.length, equals(1));
      expect(controller.isDiscovering, isFalse);
      expect(controller.isConnected, isTrue);
    });
  });

  group('controls, pointer batching, favorites, and IME', () {
    test('batches pointer moves and flushes before click without dropping it',
        () async {
      final storage = _InMemoryTvStorage();
      final client = _RecordingTvClient();
      final controller = RemoteController(
        storage: storage,
        clientFactory: (_) => client,
        haptics: _RecordingHaptics(),
      );
      addTearDown(controller.dispose);

      await controller.init();
      await controller.addAndConnectDevice(
        name: 'Living Room',
        ip: '192.168.1.10',
      );

      controller.movePointer(3, 4);
      controller.movePointer(7, -2);
      controller.scrollPointer(0, 10);
      controller.scrollPointer(0, 5);
      controller.clickPointer();
      await Future<void>.delayed(const Duration(milliseconds: 5));

      expect(
        client.moves,
        equals(<(double, double, bool)>[(10.0, 2.0, false)]),
      );
      expect(client.scrolls, equals(<(double, double)>[(0.0, 15.0)]));
      expect(client.clicks, equals(1));
      expect(client.events.last, equals('click'));
    });

    test('toggles favorites, dispatches IME, apps, inputs, channels, and toast',
        () async {
      final storage = _InMemoryTvStorage();
      final client = _RecordingTvClient();
      final haptics = _RecordingHaptics();
      final controller = RemoteController(
        storage: storage,
        clientFactory: (_) => client,
        haptics: haptics,
      );
      addTearDown(controller.dispose);

      await controller.init();
      await controller.addAndConnectDevice(
        name: 'Living Room',
        ip: '192.168.1.10',
      );

      await controller.toggleFavoriteApp('youtube.leanback.v4');
      expect(
        controller.favoriteApps.map((a) => a.id).toList(),
        equals(<String>['youtube.leanback.v4']),
      );
      expect(
        controller.otherApps.map((a) => a.id).toList(),
        equals(<String>['netflix', 'amazon']),
      );

      await controller.toggleFavoriteApp('youtube.leanback.v4');
      expect(controller.favoriteApps, isEmpty);

      await controller.pressButton(TvButton.home);
      await controller.sendText('interstellar', replace: true);
      await controller.sendEnter();
      await controller.backspace(count: 2);
      await controller.launchApp('netflix');
      await controller.switchInput('HDMI_1');
      await controller.openChannel('ch_1');
      await controller.sendToast('Dinner is ready');
      await controller.refreshCatalog();
      await controller.setSoundOutput(SoundOutput.externalArc);
      await controller.toggleScreenOff();

      expect(client.events, contains('button:home'));
      expect(client.events, contains('text:interstellar:true'));
      expect(client.events, contains('enter'));
      expect(client.events, contains('backspace:2'));
      expect(client.events, contains('app:netflix'));
      expect(client.events, contains('input:HDMI_1'));
      expect(client.events, contains('channel:ch_1'));
      expect(client.events, contains('toast:Dinner is ready'));
      expect(client.events, contains('refresh'));
      expect(client.events, contains('soundOutput:externalArc'));
      expect(client.events, contains('screenOff:true'));
      expect(controller.tvState.screenOff, isTrue);
      expect(haptics.lightCalls, greaterThan(0));
      expect(haptics.mediumCalls, greaterThan(0));
      expect(haptics.selectionCalls, greaterThan(0));
    });
  });

  group('macros, sleep timer, and Wake-on-LAN', () {
    test('runs all MacroStepTypes honoring delayMs and supports save/delete',
        () async {
      final storage = _InMemoryTvStorage();
      final client = _RecordingTvClient();
      final controller = RemoteController(
        storage: storage,
        clientFactory: (_) => client,
        haptics: _RecordingHaptics(),
      );
      addTearDown(controller.dispose);

      await controller.init();
      await controller.addAndConnectDevice(
        name: 'Living Room',
        ip: '192.168.1.10',
      );

      const macro = RemoteMacro(
        id: 'm_custom',
        name: 'Full Test',
        iconName: 'bolt',
        steps: <MacroStep>[
          MacroStep(type: MacroStepType.launchApp, value: 'netflix'),
          MacroStep(type: MacroStepType.switchInput, value: 'HDMI_1'),
          MacroStep(type: MacroStepType.setVolume, value: '22'),
          MacroStep(type: MacroStepType.setMute, value: 'false'),
          MacroStep(type: MacroStepType.sendButton, value: 'enter'),
          MacroStep(type: MacroStepType.screenOff, value: 'true'),
          MacroStep(type: MacroStepType.toast, value: 'Go'),
          MacroStep(type: MacroStepType.delayMs, value: '15'),
        ],
      );

      await controller.saveMacro(macro);
      expect(controller.macros.any((m) => m.id == 'm_custom'), isTrue);

      await controller.runMacro(macro);
      expect(
        client.events,
        containsAllInOrder(<String>[
          'app:netflix',
          'input:HDMI_1',
          'volume:22',
          'mute:false',
          'button:enter',
          'screenOff:true',
          'toast:Go',
        ]),
      );

      await controller.deleteMacro('m_custom');
      expect(controller.macros.any((m) => m.id == 'm_custom'), isFalse);
    });

    test('sleep timer turns TV off on completion and can be cancelled',
        () async {
      final storage = _InMemoryTvStorage();
      final client = _RecordingTvClient();
      final controller = RemoteController(
        storage: storage,
        clientFactory: (_) => client,
        haptics: _RecordingHaptics(),
      );
      addTearDown(controller.dispose);

      await controller.init();
      await controller.addAndConnectDevice(
        name: 'Living Room',
        ip: '192.168.1.10',
      );

      controller.setSleepTimer(const Duration(seconds: 30));
      expect(controller.sleepRemaining, equals(const Duration(seconds: 30)));
      controller.setSleepTimer(null);
      expect(controller.sleepRemaining, isNull);

      controller.setSleepTimer(const Duration(milliseconds: 40));
      await Future<void>.delayed(const Duration(milliseconds: 90));

      expect(client.turnOffCalls, equals(1));
      expect(controller.tvState.status, equals(ConnectionStatus.sleeping));
      expect(controller.sleepRemaining, isNull);
    });

    test('wakeTv explains missing MAC clearly and powerToggle turns off',
        () async {
      final storage = _InMemoryTvStorage();
      final client = _RecordingTvClient();
      final controller = RemoteController(
        storage: storage,
        clientFactory: (_) => client,
        haptics: _RecordingHaptics(),
      );
      addTearDown(controller.dispose);

      await controller.init();
      await controller.addAndConnectDevice(
        name: 'Living Room',
        ip: '192.168.1.10',
      );

      await controller.wakeTv();
      expect(controller.feedbackBanner, contains('MAC address'));

      await controller.powerToggle();
      expect(client.turnOffCalls, equals(1));
      expect(controller.tvState.status, equals(ConnectionStatus.sleeping));
    });
  });

  group('PIN lock and error feedback', () {
    test('sets, locks, verifies, rejects wrong PIN, and removes PIN', () async {
      final storage = _InMemoryTvStorage();
      final controller = RemoteController(
        storage: storage,
        haptics: _RecordingHaptics(),
      );
      addTearDown(controller.dispose);

      await controller.init();

      final rejected = await controller.setPin('12a4');
      expect(rejected, isFalse);
      expect(controller.settings.pinHash, isNull);

      final saved = await controller.setPin('4321');
      expect(saved, isTrue);
      expect(controller.settings.pinHash, isNotNull);
      expect(controller.isLocked, isFalse);

      controller.lockApp();
      expect(controller.isLocked, isTrue);
      expect(controller.unlockWithPin('9999'), isFalse);
      expect(controller.isLocked, isTrue);
      expect(controller.unlockWithPin('4321'), isTrue);
      expect(controller.isLocked, isFalse);

      final removed = await controller.setPin(null);
      expect(removed, isTrue);
      expect(controller.settings.pinHash, isNull);
      expect(controller.isLocked, isFalse);
    });

    test('starts locked when persisted PIN hash exists', () async {
      final storage = _InMemoryTvStorage();
      storage.settings = AppSettings(pinHash: PinHasher.hashPin('1357'));
      final controller = RemoteController(
        storage: storage,
        haptics: _RecordingHaptics(),
      );
      addTearDown(controller.dispose);

      await controller.init();

      expect(controller.isLocked, isTrue);
      expect(controller.unlockWithPin('1357'), isTrue);
      expect(controller.isLocked, isFalse);
    });

    test('reports connection error and increments feedbackSeq', () async {
      final storage = _InMemoryTvStorage();
      final fakeClient = _RecordingTvClient(failNextConnect: true);
      final controller = RemoteController(
        storage: storage,
        clientFactory: (_) => fakeClient,
        haptics: _RecordingHaptics(),
      );
      addTearDown(controller.dispose);

      await controller.init();
      await controller.addAndConnectDevice(
        name: 'Offline TV',
        ip: '192.168.1.99',
      );

      expect(controller.tvState.status, equals(ConnectionStatus.error));
      expect(controller.feedbackBanner, contains('Connection failed'));
      expect(controller.feedbackSeq, greaterThan(0));

      controller.clearFeedback();
      expect(controller.feedbackBanner, isNull);

      await controller.reconnect();
      expect(controller.isConnected, isTrue);
    });

    test('rejects malformed IP, scheme, and host:port entries', () async {
      final storage = _InMemoryTvStorage();
      final controller = RemoteController(
        storage: storage,
        haptics: _RecordingHaptics(),
      );
      addTearDown(controller.dispose);
      await controller.init();

      for (final bad in <String>[
        'http://192.168.1.50',
        '192.168.1.50:3001',
        '192.168.1.999',
        'my tv',
        '-bad.local',
      ]) {
        await controller.addAndConnectDevice(name: 'Bad', ip: bad);
        expect(controller.devices, isEmpty, reason: 'Should reject "$bad"');
        expect(controller.feedbackBanner, contains('valid IP or hostname'));
      }
    });

    test('resets stale TV state when switching devices or exiting Demo Mode',
        () async {
      final storage = _InMemoryTvStorage();
      final pendingConnect = Completer<String?>();
      final controller = RemoteController(
        storage: storage,
        clientFactory: (device) {
          if (device.isDemo) {
            return DemoTvClient();
          }
          return _PairingHoldTvClient(pendingConnect);
        },
        haptics: _RecordingHaptics(),
      );
      addTearDown(() {
        if (!pendingConnect.isCompleted) {
          pendingConnect.complete(null);
        }
        controller.dispose();
      });

      await controller.init();
      await controller.enableDemoMode(true);
      expect(controller.tvState.apps, isNotEmpty);
      expect(controller.volume, greaterThan(0));

      final connectFuture = controller.addAndConnectDevice(
        name: 'Real TV',
        ip: '192.168.1.88',
      );
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(controller.tvState.status, equals(ConnectionStatus.awaitingPairing));
      expect(controller.tvState.apps, isEmpty);
      expect(controller.volume, equals(0));

      pendingConnect.complete('real-key');
      await connectFuture;
    });

    test('does not abort active awaitingPairing prompt via auto-reconnect',
        () async {
      final storage = _InMemoryTvStorage();
      final pendingConnect = Completer<String?>();
      final clients = <_PairingHoldTvClient>[];
      final controller = RemoteController(
        storage: storage,
        clientFactory: (_) {
          final client = _PairingHoldTvClient(
            pendingConnect,
            emitDisconnectedFirst: true,
          );
          clients.add(client);
          return client;
        },
        haptics: _RecordingHaptics(),
      );
      addTearDown(() {
        if (!pendingConnect.isCompleted) {
          pendingConnect.complete(null);
        }
        controller.dispose();
      });

      await controller.init();
      final connectFuture = controller.addAndConnectDevice(
        name: 'Pairing TV',
        ip: '192.168.1.55',
      );

      // Exceeds the 1.5s–1.874s initial reconnect backoff window.
      await Future<void>.delayed(const Duration(milliseconds: 2000));

      expect(clients.length, equals(1));
      expect(clients.first.disconnectCalls, equals(0));
      expect(
        controller.tvState.status,
        equals(ConnectionStatus.awaitingPairing),
      );

      pendingConnect.complete('paired-key');
      await connectFuture;
      expect(storage.clientKeys[controller.activeDevice!.id], 'paired-key');
    });
  });

  group('hardware volume bridge', () {
    test('enables interception when connected and routes hardware volume keys',
        () async {
      final enabledCalls = <Object?>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(volumeChannel, (MethodCall call) async {
        if (call.method == HardwareVolumeBridge.methodSetEnabled) {
          enabledCalls.add(call.arguments);
        }
        return null;
      });

      final storage = _InMemoryTvStorage();
      final client = _RecordingTvClient();
      final bridge = HardwareVolumeBridge();
      final controller = RemoteController(
        storage: storage,
        clientFactory: (_) => client,
        volumeBridge: bridge,
        haptics: _RecordingHaptics(),
      );
      addTearDown(controller.dispose);

      await controller.init();
      expect(bridge.isEnabled, isFalse);

      await controller.addAndConnectDevice(
        name: 'Living Room',
        ip: '192.168.1.10',
      );
      await Future<void>.delayed(Duration.zero);

      expect(bridge.isEnabled, isTrue);
      expect(enabledCalls, contains(true));

      const codec = StandardMethodCodec();
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      await messenger.handlePlatformMessage(
        HardwareVolumeBridge.channelName,
        codec.encodeMethodCall(
          const MethodCall(HardwareVolumeBridge.methodVolumeUp),
        ),
        (_) {},
      );
      await messenger.handlePlatformMessage(
        HardwareVolumeBridge.channelName,
        codec.encodeMethodCall(
          const MethodCall(HardwareVolumeBridge.methodVolumeDown),
        ),
        (_) {},
      );
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(
        client.buttons,
        equals(<TvButton>[TvButton.volumeUp, TvButton.volumeDown]),
      );

      await controller.updateSettings(
        controller.settings.copyWith(hardwareVolumeEnabled: false),
      );
      expect(bridge.isEnabled, isFalse);
      expect(enabledCalls.last, isFalse);
    });

    test('treats MissingPluginException as safe no-op', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(volumeChannel, (MethodCall call) async {
        throw MissingPluginException('not implemented');
      });

      final bridge = HardwareVolumeBridge();
      addTearDown(bridge.dispose);
      await bridge.setEnabled(true);
      expect(bridge.isEnabled, isTrue);
    });
  });
}
