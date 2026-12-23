import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:pulse_remote/core/models/tv_models.dart';
import 'package:pulse_remote/core/protocol/demo_tv_client.dart';
import 'package:pulse_remote/core/protocol/ssdp_discovery.dart';
import 'package:pulse_remote/core/storage/tv_storage.dart';
import 'package:pulse_remote/platform/haptics_service.dart';
import 'package:pulse_remote/platform/hardware_volume_bridge.dart';
import 'package:pulse_remote/state/remote_controller.dart';
import 'package:pulse_remote/ui/screens/apps_inputs_screen.dart';
import 'package:pulse_remote/ui/screens/extras_screen.dart';
import 'package:pulse_remote/ui/screens/onboarding_screen.dart';
import 'package:pulse_remote/ui/screens/settings_devices_screen.dart';
import 'package:pulse_remote/ui/sheets/keyboard_sheet.dart';
import 'package:pulse_remote/ui/sheets/pin_lock_overlay.dart';
import 'package:pulse_remote/ui/theme/app_theme.dart';

class _InMemoryTvStorage implements TvStorage {
  List<TvDevice> devices = <TvDevice>[];
  String? activeDeviceId;
  final Map<String, String> clientKeys = <String, String>{};
  final Map<String, String> trustedCerts = <String, String>{};
  AppSettings settings = const AppSettings();
  List<RemoteMacro> macros = <RemoteMacro>[];

  @override
  Future<List<TvDevice>> loadDevices() async =>
      List<TvDevice>.unmodifiable(devices);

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
      List<RemoteMacro>.unmodifiable(macros);

  @override
  Future<void> saveMacros(List<RemoteMacro> next) async {
    macros = List<RemoteMacro>.from(next);
  }
}

class _FakeSsdpDiscovery extends SsdpDiscovery {
  _FakeSsdpDiscovery(this._results);

  final List<DiscoveredTv> _results;

  @override
  Future<List<DiscoveredTv>> discover({
    Duration timeout = const Duration(seconds: 4),
  }) async {
    return _results;
  }
}

class _TestHarness {
  _TestHarness({
    required this.storage,
    required this.controller,
    required this.demoClient,
  });

  final _InMemoryTvStorage storage;
  final RemoteController controller;
  final DemoTvClient demoClient;
}

Future<_TestHarness> _createHarness({
  bool demoMode = true,
  List<TvDevice>? devices,
  List<DiscoveredTv> discovered = const <DiscoveredTv>[],
}) async {
  final storage = _InMemoryTvStorage()
    ..settings = AppSettings(demoMode: demoMode, hapticsEnabled: false);
  if (devices != null) {
    storage.devices = List<TvDevice>.from(devices);
    if (devices.isNotEmpty) {
      storage.activeDeviceId = devices.first.id;
    }
  }

  final demoClient = DemoTvClient();
  final controller = RemoteController(
    storage: storage,
    clientFactory: (_) => demoClient,
    discovery: _FakeSsdpDiscovery(discovered),
    volumeBridge: HardwareVolumeBridge(),
    haptics: HapticsService(enabled: false),
  );
  await controller.init();
  return _TestHarness(
    storage: storage,
    controller: controller,
    demoClient: demoClient,
  );
}

Widget _wrapWithApp(RemoteController controller, Widget child) {
  return ChangeNotifierProvider<RemoteController>.value(
    value: controller,
    child: MaterialApp(
      theme: buildPulseTheme(controller.settings.accentPreset),
      home: child,
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const ir = MethodChannel('com.pulseremote.app/infrared');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  testWidgets('IR works from setup without saving a Wi-Fi device',
      (tester) async {
    final harness = await _createHarness(demoMode: false);
    addTearDown(harness.controller.dispose);
    final sent = <int>[];
    messenger.setMockMethodCallHandler(ir, (call) async {
      if (call.method == 'hasEmitter') return true;
      expect(call.method, 'transmit');
      sent.add(call.arguments as int);
      if (sent.last == 0x09) throw PlatformException(code: 'transmit_failed');
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(ir, null));
    await tester
        .pumpWidget(_wrapWithApp(harness.controller, const OnboardingScreen()));
    await tester.tap(find.text('Use IR remote'));
    await tester.pumpAndSettle();
    expect(sent, isEmpty);
    for (final key in [
      'ir_power',
      'dpad_up',
      'dpad_left',
      'dpad_right',
      'dpad_down',
      'dpad_ok',
      'ir_volumeUp',
      'ir_digit7',
      'ir_mute'
    ]) {
      final target = find.byKey(Key(key));
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
    }
    expect(sent, [0x08, 0x40, 0x07, 0x06, 0x41, 0x44, 0x02, 0x17, 0x09]);
    expect(find.textContaining('Could not send'), findsOneWidget);
    expect(harness.controller.devices, isEmpty);
    expect(harness.controller.isConnected, isFalse);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(OnboardingScreen), findsOneWidget);
  });

  testWidgets('IR explains missing hardware from settings', (tester) async {
    final harness = await _createHarness();
    addTearDown(harness.controller.dispose);
    messenger.setMockMethodCallHandler(ir, (call) async {
      expect(call.method, 'hasEmitter');
      return false;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(ir, null));
    await tester.pumpWidget(
        _wrapWithApp(harness.controller, const SettingsDevicesScreen()));
    await tester.tap(find.text('Use IR remote'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No compatible IR blaster'), findsOneWidget);
    expect(find.byKey(const Key('ir_power')), findsNothing);
    expect(harness.controller.settings.demoMode, isTrue);
    await tester.tap(find.text('Back to Wi-Fi controls'));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsDevicesScreen), findsOneWidget);
  });

  testWidgets('a failed IR hardware check can be retried', (tester) async {
    final harness = await _createHarness(demoMode: false);
    addTearDown(harness.controller.dispose);
    var checks = 0;
    messenger.setMockMethodCallHandler(ir, (call) async {
      expect(call.method, 'hasEmitter');
      if (++checks == 1) throw PlatformException(code: 'check_failed');
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(ir, null));
    await tester
        .pumpWidget(_wrapWithApp(harness.controller, const OnboardingScreen()));
    await tester.tap(find.text('Use IR remote'));
    await tester.pumpAndSettle();
    expect(find.text('Could not check IR hardware'), findsOneWidget);
    await tester.tap(find.text('Retry hardware check'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ir_power')), findsOneWidget);
  });

  testWidgets('OnboardingScreen shows hero badge and enables Demo Mode',
      (WidgetTester tester) async {
    final harness = await _createHarness(
      demoMode: false,
      discovered: const <DiscoveredTv>[
        DiscoveredTv(
          ip: '192.168.1.42',
          name: 'Living Room OLED',
          model: 'OLED55C3',
        ),
      ],
    );
    addTearDown(harness.controller.dispose);

    await tester.pumpWidget(
      _wrapWithApp(harness.controller, const OnboardingScreen()),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Direct Wi-Fi · No PC or IR required'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('onboarding_scan_button')), findsOneWidget);

    await tester.scrollUntilVisible(
      find.byKey(const Key('onboarding_scan_button')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const Key('onboarding_scan_button')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Living Room OLED'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Living Room OLED'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.byKey(const Key('onboarding_demo_button')),
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const Key('onboarding_demo_button')));
    await tester.pumpAndSettle();
    expect(harness.controller.isDemoMode, isTrue);
    expect(harness.controller.isConnected, isTrue);
  });

  testWidgets(
      'AppsInputsScreen filters apps, pins favorites, and switches segments',
      (WidgetTester tester) async {
    final harness = await _createHarness(demoMode: true);
    addTearDown(harness.controller.dispose);

    await tester.pumpWidget(
      _wrapWithApp(harness.controller, const AppsInputsScreen()),
    );
    await tester.pumpAndSettle();

    expect(find.text('Netflix'), findsOneWidget);
    expect(find.text('Spotify'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('hub_search_input')), 'Net');
    await tester.pumpAndSettle();
    expect(find.text('Netflix'), findsOneWidget);
    expect(find.text('Spotify'), findsNothing);

    await tester.enterText(find.byKey(const Key('hub_search_input')), '');
    await tester.pumpAndSettle();

    await harness.controller.toggleFavoriteApp('netflix');
    await tester.pumpAndSettle();
    expect(find.text('PINNED FAVORITES'), findsOneWidget);

    await tester.tap(find.byKey(const Key('hub_segment_inputs')));
    await tester.pumpAndSettle();
    expect(find.text('HDMI 1 · Set-Top Box'), findsOneWidget);

    await tester.tap(find.byKey(const Key('hub_segment_channels')));
    await tester.pumpAndSettle();
    expect(find.text('News 24 HD'), findsOneWidget);

    await tester.tap(find.byKey(const Key('hub_segment_audioOut')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('HDMI ARC'));
    await tester.pumpAndSettle();
    expect(harness.controller.tvState.soundOutput, SoundOutput.externalArc);
  });

  testWidgets('ExtrasScreen manages sleep timer and opens macro editor',
      (WidgetTester tester) async {
    final harness = await _createHarness(demoMode: true);
    addTearDown(harness.controller.dispose);

    await tester.pumpWidget(
      _wrapWithApp(harness.controller, const ExtrasScreen()),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.byKey(const Key('sleep_preset_15')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Off'), findsOneWidget);
    await tester.tap(find.byKey(const Key('sleep_preset_15')));
    await tester.pump();
    expect(harness.controller.sleepRemaining, isNotNull);
    expect(find.byKey(const Key('sleep_timer_cancel_button')), findsOneWidget);

    await tester.tap(find.byKey(const Key('sleep_timer_cancel_button')));
    await tester.pump();
    expect(harness.controller.sleepRemaining, isNull);

    await tester.scrollUntilVisible(
      find.byKey(const Key('extras_add_macro_button')),
      -300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(
      find.byKey(const Key('extras_add_macro_button')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('extras_add_macro_button')));
    await tester.pumpAndSettle();
    expect(find.text('New Macro'), findsOneWidget);
  });

  testWidgets(
      'SettingsDevicesScreen updates accent preset, demo mode, and expands guide',
      (WidgetTester tester) async {
    final harness = await _createHarness(
      demoMode: true,
      devices: <TvDevice>[
        TvDevice(
          id: 'tv-1',
          name: 'Bedroom LG',
          ip: '192.168.1.50',
          macAddress: 'AA:BB:CC:DD:EE:FF',
          lastConnected: DateTime.utc(2026, 1, 1),
        ),
      ],
    );
    addTearDown(harness.controller.dispose);

    await tester.pumpWidget(
      _wrapWithApp(harness.controller, const SettingsDevicesScreen()),
    );
    await tester.pumpAndSettle();

    expect(find.text('Bedroom LG'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.byKey(const Key('accent_swatch_emerald')),
      200,
    );
    await tester.tap(find.byKey(const Key('accent_swatch_emerald')));
    await tester.pumpAndSettle();
    expect(harness.controller.settings.accentPreset, AccentPreset.emerald);

    await tester.scrollUntilVisible(
      find.text('LG Connect Apps & Mobile TV On'),
      250,
    );
    await tester.tap(find.text('LG Connect Apps & Mobile TV On'));
    await tester.pumpAndSettle();
    expect(find.textContaining('External Devices'), findsWidgets);
  });

  testWidgets('showKeyboardSheet syncs live text and supports full replace',
      (WidgetTester tester) async {
    final harness = await _createHarness(demoMode: true);
    addTearDown(harness.controller.dispose);

    await tester.pumpWidget(
      _wrapWithApp(
        harness.controller,
        Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showKeyboardSheet(context),
              child: const Text('Open Keyboard'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open Keyboard'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('keyboard_sheet_input')),
      'hello',
    );
    await tester.pumpAndSettle();
    expect(harness.demoClient.textBuffer, 'hello');

    await tester.tap(find.byKey(const Key('keyboard_replace_toggle')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('keyboard_sheet_input')),
      'world',
    );
    await tester.tap(find.byKey(const Key('keyboard_send_replace_button')));
    await tester.pumpAndSettle();
    expect(harness.demoClient.textBuffer, 'world');
  });

  testWidgets(
      'PinLockOverlay rejects wrong PIN, locks out after 5 tries, and unlocks',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);

    final harness = await _createHarness(demoMode: true);
    addTearDown(harness.controller.dispose);

    await harness.controller.setPin('1234');
    harness.controller.lockApp();
    expect(harness.controller.isLocked, isTrue);

    await tester.pumpWidget(
      _wrapWithApp(harness.controller, const PinLockOverlay()),
    );
    await tester.pump();

    Future<void> enterDigits(String digits) async {
      for (final ch in digits.split('')) {
        await tester.tap(find.byKey(Key('pin_digit_$ch')));
        await tester.pump();
      }
    }

    await enterDigits('0000');
    await tester.pump(const Duration(milliseconds: 500));
    expect(harness.controller.isLocked, isTrue);
    expect(find.text('Incorrect PIN. 4 attempts left.'), findsOneWidget);

    for (var i = 0; i < 4; i++) {
      await enterDigits('9999');
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(
      find.textContaining('Too many wrong attempts.'),
      findsOneWidget,
    );

    // Wait out cooldown would take 30s; verify clearing overlay cancels timer.
    await tester.pumpWidget(const SizedBox.shrink());
    harness.controller.unlockWithPin('1234');
    expect(harness.controller.isLocked, isFalse);

    await harness.controller.setPin('1234');
    harness.controller.lockApp();
    await tester.pumpWidget(
      _wrapWithApp(harness.controller, const PinLockOverlay()),
    );
    await tester.pump();
    await enterDigits('1234');
    await tester.pump();
    expect(harness.controller.isLocked, isFalse);
  });
}
