# PulseRemote — Shared Architecture & Interface Contract

Package name: `pulse_remote`
Location: `/home/sujal/lg-webos-remote`
Dart SDK: `>=3.3.0 <4.0.0` (Flutter `>=3.22.0`)
State management: `provider` (`ChangeNotifier`) + zero codegen (no `build_runner` required!)

## Dependencies (`pubspec.yaml`)
- `flutter` (SDK)
- `provider: ^6.1.2`
- `shared_preferences: ^2.3.2`
- `flutter_secure_storage: ^9.2.2`
- `crypto: ^3.0.5`
- `cupertino_icons: ^1.0.8`
- Dev: `flutter_test` (SDK), `flutter_lints: ^4.0.0`

Use pure `dart:io` for WebSockets (`WebSocket`, `HttpClient` with host-scoped `badCertificateCallback`), SSDP (`RawDatagramSocket`), and Wake-on-LAN (`RawDatagramSocket`). No extra third-party SSAP/network packages!

## Directory Ownership
- `protocol` worker: `pubspec.yaml`, `analysis_options.yaml`, `lib/core/**`, `test/core/**`
- `state` worker: `lib/state/**`, `lib/platform/**`, `test/state/**`
- `ui_theme_nav` worker: `lib/main.dart`, `lib/app.dart`, `lib/ui/theme/**`, `lib/ui/widgets/**`, `lib/ui/screens/remote_screen.dart`, `lib/ui/screens/touchpad_screen.dart`, `test/ui/remote_and_touchpad_test.dart`
- `ui_hub_setup` worker: `lib/ui/screens/apps_inputs_screen.dart`, `lib/ui/screens/extras_screen.dart`, `lib/ui/screens/settings_devices_screen.dart`, `lib/ui/screens/onboarding_screen.dart`, `lib/ui/sheets/**`, `test/ui/hub_and_setup_test.dart`
- `platform_ci` worker: `android/**`, `ios/**`, `.github/workflows/build.yml`, `README.md`, `docs/specs/2026-12-21-lg-webos-remote-design.md`, `.gitignore`

## Exact Shared Types (`lib/core/models/tv_models.dart`)

```dart
enum ConnectionStatus {
  disconnected,
  discovering,
  connecting,
  awaitingPairing,
  connected,
  sleeping,
  error,
}

enum TvButton {
  up, down, left, right, enter, back, home, menu, exit,
  info, guide, qMenu, list,
  red, green, yellow, blue,
  cc, ad,
  volumeUp, volumeDown, mute,
  channelUp, channelDown,
  play, pause, stop, rewind, fastForward,
  num0, num1, num2, num3, num4, num5, num6, num7, num8, num9, dash,
}

enum SoundOutput { tvSpeaker, optical, externalArc, btSoundbar, headphone, lineOut, unknown }

enum AccentPreset { cyan, emerald, amber, violet }

class TvDevice {
  final String id;
  final String name;
  final String ip;
  final String? macAddress;
  final bool useTls; // true -> wss://:3001, false -> ws://:3000
  final int port;
  final bool isDemo;
  final DateTime lastConnected;
  // copyWith, toJson, fromJson
}

class TvAppInfo {
  final String id;
  final String title;
  final String? iconUrl;
  final bool systemApp;
  // toJson, fromJson
}

class TvInput {
  final String id;
  final String label;
  final String? appId;
  final bool connected;
  final bool favorite;
  // toJson, fromJson
}

class TvChannel {
  final String id;
  final String number;
  final String name;
  final String? type;
  // toJson, fromJson
}

class TvState {
  final ConnectionStatus status;
  final String? statusMessage;
  final String? tvName;
  final bool poweredOn;
  final bool screenOff;
  final int volume;
  final bool muted;
  final String? foregroundAppId;
  final String? currentChannelName;
  final String? currentChannelNumber;
  final SoundOutput soundOutput;
  final List<TvAppInfo> apps;
  final List<TvInput> inputs;
  final List<TvChannel> channels;
  // const constructor with safe defaults, copyWith
}

enum MacroStepType { launchApp, switchInput, setVolume, setMute, sendButton, screenOff, toast, delayMs }

class MacroStep {
  final MacroStepType type;
  final String value;
  // toJson, fromJson
}

class RemoteMacro {
  final String id;
  final String name;
  final String iconName; // 'movie', 'music', 'tv', 'game', 'moon', 'bolt'
  final List<MacroStep> steps;
  // copyWith, toJson, fromJson
}

class AppSettings {
  final double pointerSensitivity; // 0.5 .. 3.0, default 1.4
  final bool hapticsEnabled; // default true
  final bool hardwareVolumeEnabled; // default true
  final bool autoReconnect; // default true
  final bool demoMode; // default false
  final AccentPreset accentPreset; // default AccentPreset.cyan
  final List<String> favoriteAppIds; // default []
  final String? pinHash; // SHA-256 salted format "$salt:$hash", null = unlocked
  // copyWith, toJson, fromJson
}
```

## Exact Client Interface (`lib/core/protocol/tv_client_interface.dart`)

```dart
abstract class TvClientInterface {
  Stream<TvState> get stateStream;
  TvState get currentState;

  Future<String?> connect({
    required TvDevice device,
    String? existingClientKey,
    void Function(ConnectionStatus status, String? message)? onStatus,
  }); // returns clientKey (new or existing)

  Future<void> disconnect();
  Future<void> sendButton(TvButton button);
  Future<void> movePointer(double dx, double dy, {bool dragging = false});
  Future<void> clickPointer();
  Future<void> scrollPointer(double dx, double dy);

  Future<void> insertText(String text, {bool replace = false});
  Future<void> sendEnterKey();
  Future<void> deleteCharacters({int count = 1});

  Future<void> setVolume(int level);
  Future<void> setMute(bool muted);
  Future<void> setSoundOutput(SoundOutput output);

  Future<void> launchApp(String appId);
  Future<void> switchInput(String inputId);
  Future<void> openChannel(String channelId);

  Future<void> turnOff();
  Future<void> setScreenOff(bool off);
  Future<void> createToast(String message);

  Future<void> refreshCatalog(); // fetches apps, inputs, channels, soundOutput
  void dispose();
}
```

## Exact Storage Interface (`lib/core/storage/tv_storage.dart`)

```dart
abstract class TvStorage {
  Future<List<TvDevice>> loadDevices();
  Future<void> saveDevices(List<TvDevice> devices);
  Future<String?> loadActiveDeviceId();
  Future<void> saveActiveDeviceId(String? id);

  Future<String?> loadClientKey(String deviceId);
  Future<void> saveClientKey(String deviceId, String key);
  Future<void> deleteClientKey(String deviceId);

  Future<String?> loadTrustedCertSha256(String deviceId);
  Future<void> saveTrustedCertSha256(String deviceId, String sha256Hex);

  Future<AppSettings> loadSettings();
  Future<void> saveSettings(AppSettings settings);

  Future<List<RemoteMacro>> loadMacros();
  Future<void> saveMacros(List<RemoteMacro> macros);
}
```

Also export `PinHasher` in `lib/core/storage/pin_hasher.dart`:
- `static String hashPin(String pin, {String? salt})` -> `"$salt:$sha256Hex"`
- `static bool verifyPin(String pin, String stored)` (constant-time compare)

Also export in `lib/core/protocol/`:
- `ssdp_discovery.dart`: `class DiscoveredTv { final String ip; final String name; final String? model; final String? usn; final String? macHint; final bool prefersTls; }` and `class SsdpDiscovery { Future<List<DiscoveredTv>> discover({Duration timeout}); static List<DiscoveredTv> parseResponses(List<String> rawPackets); }`
- `wake_on_lan.dart`: `class WakeOnLan { static List<int> buildMagicPacket(String macAddress); static bool isValidMac(String mac); static Future<void> wake(String macAddress, {String? targetIp}); }`
- `ssap_client.dart`: `class SsapClient implements TvClientInterface` (handles `wss://:3001` then fallback `ws://:3000`, host+port-scoped TLS callback verifying or TOFU-pinning cert SHA-256 fingerprint via callback, `register` manifest with full permissions, `getPointerInputSocket`, live audio/foreground/power subscriptions, strict timeouts, clean error messages)
- `demo_tv_client.dart`: `class DemoTvClient implements TvClientInterface` (realistic simulated LG 32" webOS TV with Netflix, YouTube, Prime Video, Disney+ Hotstar, Spotify, Browser, HDMI 1-3, Live TV channels, volume/mute/power/screen-off/toast/pointer/IME feedback)

## Exact Controller Contract (`lib/state/remote_controller.dart`)

`class RemoteController extends ChangeNotifier`:
- Constructor: `RemoteController({required TvStorage storage, TvClientInterface Function(TvDevice)? clientFactory, SsdpDiscovery? discovery, HardwareVolumeBridge? volumeBridge, HapticsService? haptics})`
- Public getters:
  - `bool initialized`
  - `bool isLocked` (true if `settings.pinHash != null && !_pinUnlocked`)
  - `bool needsOnboarding` (`devices.isEmpty && !settings.demoMode`)
  - `List<TvDevice> devices`
  - `TvDevice? activeDevice`
  - `TvState tvState`
  - `AppSettings settings`
  - `List<RemoteMacro> macros`
  - `List<DiscoveredTv> discoveredDevices`
  - `bool isDiscovering`
  - `Duration? sleepRemaining`
  - `String? feedbackBanner` (transient toast/error message for UI snackbar)
  - `int feedbackSeq` (increments whenever `feedbackBanner` is set)
  - `bool isMuted` / `int volume` / `bool isConnected` / `bool isDemoMode`
  - `List<TvAppInfo> favoriteApps` / `List<TvAppInfo> otherApps`
- Public methods:
  - `Future<void> init()`
  - `Future<void> discoverTvs()`
  - `Future<void> addAndConnectDevice({required String name, required String ip, String? macAddress, bool useTls = true, int? port})`
  - `Future<void> selectDevice(String deviceId)`
  - `Future<void> renameDevice(String deviceId, String newName)`
  - `Future<void> updateDeviceMac(String deviceId, String? macAddress)`
  - `Future<void> removeDevice(String deviceId)`
  - `Future<void> reconnect()`
  - `Future<void> wakeTv({String? deviceId})`
  - `Future<void> powerToggle()`
  - `Future<void> toggleScreenOff()`
  - `Future<void> pressButton(TvButton button)`
  - `void movePointer(double dx, double dy, {bool dragging = false})`
  - `void clickPointer()`
  - `void scrollPointer(double dx, double dy)`
  - `Future<void> sendText(String text, {bool replace = false})`
  - `Future<void> sendEnter()`
  - `Future<void> backspace({int count = 1})`
  - `Future<void> setVolume(int level)`
  - `Future<void> toggleMute()`
  - `Future<void> setSoundOutput(SoundOutput output)`
  - `Future<void> launchApp(String appId)`
  - `Future<void> switchInput(String inputId)`
  - `Future<void> openChannel(String channelId)`
  - `Future<void> sendToast(String message)`
  - `Future<void> refreshCatalog()`
  - `Future<void> toggleFavoriteApp(String appId)`
  - `Future<void> runMacro(RemoteMacro macro)`
  - `Future<void> saveMacro(RemoteMacro macro)`
  - `Future<void> deleteMacro(String macroId)`
  - `void setSleepTimer(Duration? duration)`
  - `Future<void> enableDemoMode(bool enabled)`
  - `Future<void> updateSettings(AppSettings next)`
  - `Future<bool> setPin(String? newPin)` (null removes PIN)
  - `bool unlockWithPin(String pin)`
  - `void lockApp()`
  - `void clearFeedback()`

## UI Routes / Tabs (`lib/app.dart`)
- If `!controller.initialized`: sleek loading screen
- If `controller.isLocked`: `PinLockOverlay`
- Else if `controller.needsOnboarding`: `OnboardingScreen`
- Else: 4-tab OLED bottom navigation shell:
  1. `RemoteScreen` (Remote)
  2. `TouchpadScreen` (Touchpad)
  3. `AppsInputsScreen` (Apps & Inputs)
  4. `ExtrasScreen` (Macros & Timer)
  Plus header Settings icon navigating to `SettingsDevicesScreen`, and quick Keyboard / Toast bottom sheets accessible from the Remote & Touchpad top bars!

## UI Theme Exports (`lib/ui/theme/app_theme.dart`)
- `class AppColors` (OLED `#05070A` background, `#0F141C` surface, `#171F2B` elevated, `#253042` border, `#F2F6FA` textPrimary, `#8E9BB0` textSecondary, `#FF5A67` danger, `#2CE09B` success, `#FBBF24` warning)
- `Color accentColorFor(AccentPreset preset)`
- `ThemeData buildPulseTheme(AccentPreset preset)`
- `class TactileButton extends StatefulWidget` (`lib/ui/widgets/tactile_button.dart`) — circular/rounded tactile button with scale press animation, optional `onRepeat` for hold-to-repeat arrows/vol/ch, and semantic label.

## Shared UI Sheet Signatures (`lib/ui/sheets/`)
- `Future<void> showKeyboardSheet(BuildContext context)` (`keyboard_sheet.dart`)
- `Future<void> showToastSheet(BuildContext context)` (`toast_sheet.dart`)
- `Future<void> showMacroEditorSheet(BuildContext context, {RemoteMacro? existing})` (`macro_editor_sheet.dart`)
- `class PinLockOverlay extends StatefulWidget` (`pin_lock_overlay.dart`)

## Shared Screen Signatures
- `RemoteScreen({super.key})`
- `TouchpadScreen({super.key})`
- `AppsInputsScreen({super.key})`
- `ExtrasScreen({super.key})`
- `SettingsDevicesScreen({super.key})`
- `OnboardingScreen({super.key})`
