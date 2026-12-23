import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:pulse_remote/core/models/tv_models.dart';
import 'package:pulse_remote/core/protocol/demo_tv_client.dart';
import 'package:pulse_remote/core/protocol/tv_client_interface.dart';
import 'package:pulse_remote/core/storage/tv_storage.dart';
import 'package:pulse_remote/platform/haptics_service.dart';
import 'package:pulse_remote/state/remote_controller.dart';
import 'package:pulse_remote/ui/screens/remote_screen.dart';
import 'package:pulse_remote/ui/screens/touchpad_screen.dart';
import 'package:pulse_remote/ui/theme/app_theme.dart';

class _InMemoryTvStorage implements TvStorage {
  _InMemoryTvStorage({
    List<TvDevice>? devices,
    AppSettings? settings,
  })  : _devices = List<TvDevice>.from(devices ?? const <TvDevice>[]),
        _settings = settings ?? const AppSettings(demoMode: true);

  List<TvDevice> _devices;
  String? _activeDeviceId;
  AppSettings _settings;
  List<RemoteMacro> _macros = const <RemoteMacro>[];
  final Map<String, String> _clientKeys = <String, String>{};
  final Map<String, String> _trustedCerts = <String, String>{};

  @override
  Future<List<TvDevice>> loadDevices() async =>
      List<TvDevice>.from(_devices);

  @override
  Future<void> saveDevices(List<TvDevice> devices) async {
    _devices = List<TvDevice>.from(devices);
  }

  @override
  Future<String?> loadActiveDeviceId() async => _activeDeviceId;

  @override
  Future<void> saveActiveDeviceId(String? id) async {
    _activeDeviceId = id;
  }

  @override
  Future<String?> loadClientKey(String deviceId) async => _clientKeys[deviceId];

  @override
  Future<void> saveClientKey(String deviceId, String key) async {
    _clientKeys[deviceId] = key;
  }

  @override
  Future<void> deleteClientKey(String deviceId) async {
    _clientKeys.remove(deviceId);
  }

  @override
  Future<String?> loadTrustedCertSha256(String deviceId) async =>
      _trustedCerts[deviceId];

  @override
  Future<void> saveTrustedCertSha256(String deviceId, String sha256Hex) async {
    _trustedCerts[deviceId] = sha256Hex;
  }

  @override
  Future<AppSettings> loadSettings() async => _settings;

  @override
  Future<void> saveSettings(AppSettings settings) async {
    _settings = settings;
  }

  @override
  Future<List<RemoteMacro>> loadMacros() async =>
      List<RemoteMacro>.from(_macros);

  @override
  Future<void> saveMacros(List<RemoteMacro> macros) async {
    _macros = List<RemoteMacro>.from(macros);
  }
}

class _RecordingDemoClient implements TvClientInterface {
  _RecordingDemoClient() : _delegate = DemoTvClient();

  final DemoTvClient _delegate;
  final List<TvButton> buttons = <TvButton>[];
  final List<bool> muteCalls = <bool>[];
  final List<Offset> moveDeltas = <Offset>[];
  final List<Offset> scrollDeltas = <Offset>[];
  int clickCount = 0;

  @override
  Stream<TvState> get stateStream => _delegate.stateStream;

  @override
  TvState get currentState => _delegate.currentState;

  @override
  Future<String?> connect({
    required TvDevice device,
    String? existingClientKey,
    void Function(ConnectionStatus status, String? message)? onStatus,
  }) {
    return _delegate.connect(
      device: device,
      existingClientKey: existingClientKey,
      onStatus: onStatus,
    );
  }

  @override
  Future<void> disconnect() => _delegate.disconnect();

  @override
  Future<void> sendButton(TvButton button) {
    buttons.add(button);
    return _delegate.sendButton(button);
  }

  @override
  Future<void> movePointer(double dx, double dy, {bool dragging = false}) {
    moveDeltas.add(Offset(dx, dy));
    return _delegate.movePointer(dx, dy, dragging: dragging);
  }

  @override
  Future<void> clickPointer() {
    clickCount++;
    return _delegate.clickPointer();
  }

  @override
  Future<void> scrollPointer(double dx, double dy) {
    scrollDeltas.add(Offset(dx, dy));
    return _delegate.scrollPointer(dx, dy);
  }

  @override
  Future<void> insertText(String text, {bool replace = false}) =>
      _delegate.insertText(text, replace: replace);

  @override
  Future<void> sendEnterKey() => _delegate.sendEnterKey();

  @override
  Future<void> deleteCharacters({int count = 1}) =>
      _delegate.deleteCharacters(count: count);

  @override
  Future<void> setVolume(int level) => _delegate.setVolume(level);

  @override
  Future<void> setMute(bool muted) {
    muteCalls.add(muted);
    return _delegate.setMute(muted);
  }

  @override
  Future<void> setSoundOutput(SoundOutput output) =>
      _delegate.setSoundOutput(output);

  @override
  Future<void> launchApp(String appId) => _delegate.launchApp(appId);

  @override
  Future<void> switchInput(String inputId) => _delegate.switchInput(inputId);

  @override
  Future<void> openChannel(String channelId) =>
      _delegate.openChannel(channelId);

  @override
  Future<void> turnOff() => _delegate.turnOff();

  @override
  Future<void> setScreenOff(bool off) => _delegate.setScreenOff(off);

  @override
  Future<void> createToast(String message) => _delegate.createToast(message);

  @override
  Future<void> refreshCatalog() => _delegate.refreshCatalog();

  @override
  void dispose() => _delegate.dispose();
}

Future<(RemoteController, _RecordingDemoClient)> _createController({
  AppSettings settings = const AppSettings(
    demoMode: true,
    pointerSensitivity: 1.5,
  ),
}) async {
  late _RecordingDemoClient recordingClient;
  final RemoteController controller = RemoteController(
    storage: _InMemoryTvStorage(settings: settings),
    haptics: HapticsService(enabled: false),
    clientFactory: (_) {
      recordingClient = _RecordingDemoClient();
      return recordingClient;
    },
  );
  await controller.init();
  return (controller, recordingClient);
}

Widget _wrapScreen(RemoteController controller, Widget child) {
  return ChangeNotifierProvider<RemoteController>.value(
    value: controller,
    child: MaterialApp(
      theme: buildPulseTheme(controller.settings.accentPreset),
      home: Scaffold(body: child),
    ),
  );
}

void main() {
  testWidgets('RemoteScreen renders demo status, D-pad sends directions and OK',
      (WidgetTester tester) async {
    final (RemoteController controller, _RecordingDemoClient client) =
        await _createController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(_wrapScreen(controller, const RemoteScreen()));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('topbar_status_pill')), findsOneWidget);
    expect(find.text('Connected'), findsOneWidget);
    expect(find.byKey(const Key('topbar_demo_badge')), findsOneWidget);
    expect(find.byKey(const Key('volume_readout')), findsOneWidget);

    await tester.tap(find.byKey(const Key('dpad_up')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('dpad_down')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('dpad_left')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('dpad_right')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('dpad_ok')));
    await tester.pump();

    expect(
      client.buttons,
      containsAllInOrder(<TvButton>[
        TvButton.up,
        TvButton.down,
        TvButton.left,
        TvButton.right,
        TvButton.enter,
      ]),
    );
  });

  testWidgets('RemoteScreen mute toggles TV mute state and UI badge',
      (WidgetTester tester) async {
    final (RemoteController controller, _RecordingDemoClient client) =
        await _createController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(_wrapScreen(controller, const RemoteScreen()));
    await tester.pumpAndSettle();

    expect(controller.isMuted, isFalse);
    await tester.tap(find.byKey(const Key('btn_mute')));
    await tester.pumpAndSettle();

    expect(client.muteCalls, contains(true));
    expect(controller.isMuted, isTrue);
    expect(find.text('MUTED'), findsWidgets);

    await tester.tap(find.byKey(const Key('btn_mute')));
    await tester.pumpAndSettle();

    expect(client.muteCalls.last, isFalse);
    expect(controller.isMuted, isFalse);
  });

  testWidgets('RemoteScreen numpad toggle opens sheet and sends digit button',
      (WidgetTester tester) async {
    final (RemoteController controller, _RecordingDemoClient client) =
        await _createController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(_wrapScreen(controller, const RemoteScreen()));
    await tester.pumpAndSettle();

    final Finder numpadBtn = find.byKey(const Key('btn_numpad'));
    await tester.ensureVisible(numpadBtn);
    await tester.tap(numpadBtn);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('numpad_sheet')), findsOneWidget);

    await tester.tap(find.byKey(const Key('numpad_5')));
    await tester.pump();

    expect(client.buttons, contains(TvButton.num5));
  });

  testWidgets('RemoteScreen shows Wake TV and Reconnect card when sleeping',
      (WidgetTester tester) async {
    final (RemoteController controller, _RecordingDemoClient client) =
        await _createController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(_wrapScreen(controller, const RemoteScreen()));
    await tester.pumpAndSettle();

    await client.turnOff();
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('status_banner_card')), findsOneWidget);
    expect(find.byKey(const Key('btn_wake_tv')), findsOneWidget);
    expect(find.byKey(const Key('btn_reconnect')), findsOneWidget);
    expect(find.text('Sleeping'), findsOneWidget);
  });

  testWidgets('TouchpadScreen handles drag move, tap click, and scroll rail',
      (WidgetTester tester) async {
    final (RemoteController controller, _RecordingDemoClient client) =
        await _createController(
      settings: const AppSettings(
        demoMode: true,
        pointerSensitivity: 2.0,
      ),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(_wrapScreen(controller, const TouchpadScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Connected'), findsOneWidget);
    expect(find.text('2.0×'), findsOneWidget);

    // Single-finger drag moves pointer scaled by sensitivity (2.0x).
    await tester.drag(
      find.byKey(const Key('touchpad_surface')),
      const Offset(40, 20),
    );
    await tester.pump(const Duration(milliseconds: 30));

    expect(client.moveDeltas, isNotEmpty);
    final double totalDx = client.moveDeltas.fold<double>(
      0,
      (double sum, Offset o) => sum + o.dx,
    );
    final double totalDy = client.moveDeltas.fold<double>(
      0,
      (double sum, Offset o) => sum + o.dy,
    );
    expect(totalDx, closeTo(80.0, 2.0));
    expect(totalDy, closeTo(40.0, 2.0));

    // Single tap sends clickPointer.
    await tester.tap(find.byKey(const Key('touchpad_surface')));
    await tester.pump(const Duration(milliseconds: 30));
    expect(client.clickCount, 1);

    // Vertical scroll rail sends scrollPointer.
    await tester.drag(
      find.byKey(const Key('touchpad_scroll_rail')),
      const Offset(0, -60),
    );
    await tester.pump(const Duration(milliseconds: 30));
    expect(client.scrollDeltas, isNotEmpty);
    final double totalScrollY = client.scrollDeltas.fold<double>(
      0,
      (double sum, Offset o) => sum + o.dy,
    );
    expect(totalScrollY, lessThan(0));
  });
}
