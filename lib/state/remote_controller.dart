import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:pulse_remote/core/models/tv_models.dart';
import 'package:pulse_remote/core/protocol/demo_tv_client.dart';
import 'package:pulse_remote/core/protocol/ssap_client.dart';
import 'package:pulse_remote/core/protocol/ssdp_discovery.dart';
import 'package:pulse_remote/core/protocol/tv_client_interface.dart';
import 'package:pulse_remote/core/protocol/wake_on_lan.dart';
import 'package:pulse_remote/core/storage/pin_hasher.dart';
import 'package:pulse_remote/core/storage/tv_storage.dart';
import 'package:pulse_remote/platform/haptics_service.dart';
import 'package:pulse_remote/platform/hardware_volume_bridge.dart';
import 'package:pulse_remote/state/default_macros.dart';

/// Central application state coordinator for PulseRemote.
///
/// Manages saved TVs, active protocol client lifecycle, auto-reconnect,
/// Wake-on-LAN, batched Magic-Remote pointer input, IME text entry, macros,
/// sleep timer countdown, Demo Mode, PIN lock, haptics, and hardware volume
/// key interception.
class RemoteController extends ChangeNotifier {
  RemoteController({
    required TvStorage storage,
    TvClientInterface Function(TvDevice)? clientFactory,
    SsdpDiscovery? discovery,
    HardwareVolumeBridge? volumeBridge,
    HapticsService? haptics,
  })  : _storage = storage,
        _clientFactory = clientFactory,
        _discovery = discovery ?? SsdpDiscovery(),
        _volumeBridge = volumeBridge ?? HardwareVolumeBridge(),
        _haptics = haptics ?? HapticsService();

  static const Duration _pointerFlushInterval = Duration(milliseconds: 16);
  static const int _baseReconnectDelayMs = 1500;
  static const int _maxReconnectDelayMs = 30000;
  static const int _maxReconnectAttempts = 8;
  static const Duration _wakeReconnectDelay = Duration(seconds: 4);
  static const int _maxMacroDelayMs = 10000;
  static final RegExp _pinRegex = RegExp(r'^\d{4}$');
  static final RegExp _hostnameRegex = RegExp(
    r'^(?=.{1,253}$)(?:[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?)(?:\.(?:[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?))*$',
  );
  static final RegExp _numericOrDotsRegex = RegExp(r'^[0-9.]+$');
  static final RegExp _whitespaceRegex = RegExp(r'\s');

  static final TvDevice _demoDevice = TvDevice(
    id: 'demo-lg-webos-32',
    name: 'Demo LG 32" webOS',
    ip: '127.0.0.1',
    useTls: true,
    port: 3001,
    isDemo: true,
    lastConnected: DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
  );

  final TvStorage _storage;
  final TvClientInterface Function(TvDevice)? _clientFactory;
  final SsdpDiscovery _discovery;
  final HardwareVolumeBridge _volumeBridge;
  final HapticsService _haptics;
  final math.Random _random = math.Random();

  bool _initialized = false;
  bool _initializing = false;
  bool _disposed = false;
  bool _pinUnlocked = true;
  bool _isDiscovering = false;
  bool _manualDisconnect = false;
  int _reconnectAttempts = 0;
  int _connectEpoch = 0;
  int _macroRunId = 0;
  int _deviceIdCounter = 0;

  List<TvDevice> _devices = const <TvDevice>[];
  String? _activeDeviceId;
  String? _lastConnectedDeviceId;
  TvState _tvState = const TvState();
  AppSettings _settings = const AppSettings();
  List<RemoteMacro> _macros = const <RemoteMacro>[];
  List<DiscoveredTv> _discoveredDevices = const <DiscoveredTv>[];

  Duration? _sleepRemaining;
  Timer? _sleepTimer;
  Timer? _reconnectTimer;
  Timer? _pointerFlushTimer;

  double _pendingMoveDx = 0;
  double _pendingMoveDy = 0;
  bool _pendingMoveDragging = false;
  bool _hasPendingMove = false;
  double _pendingScrollDx = 0;
  double _pendingScrollDy = 0;
  bool _hasPendingScroll = false;

  String? _feedbackBanner;
  int _feedbackSeq = 0;

  TvClientInterface? _client;
  // Cancelled in _disconnectCurrentClient() (also invoked by dispose()).
  // ignore: cancel_subscriptions
  StreamSubscription<TvState>? _stateSub;

  // --- Public getters ---

  bool get initialized => _initialized;

  bool get isLocked => _settings.pinHash != null && !_pinUnlocked;

  bool get needsOnboarding => _devices.isEmpty && !_settings.demoMode;

  List<TvDevice> get devices => List<TvDevice>.unmodifiable(_devices);

  TvDevice? get activeDevice {
    if (_settings.demoMode) {
      return _demoDevice;
    }
    return _findDeviceById(_activeDeviceId);
  }

  TvState get tvState => _tvState;

  AppSettings get settings => _settings;

  List<RemoteMacro> get macros => List<RemoteMacro>.unmodifiable(_macros);

  List<DiscoveredTv> get discoveredDevices =>
      List<DiscoveredTv>.unmodifiable(_discoveredDevices);

  bool get isDiscovering => _isDiscovering;

  Duration? get sleepRemaining => _sleepRemaining;

  String? get feedbackBanner => _feedbackBanner;

  int get feedbackSeq => _feedbackSeq;

  bool get isMuted => _tvState.muted;

  int get volume => _tvState.volume;

  bool get isConnected => _tvState.status == ConnectionStatus.connected;

  bool get isDemoMode => _settings.demoMode;

  List<TvAppInfo> get favoriteApps {
    final byId = <String, TvAppInfo>{
      for (final app in _tvState.apps) app.id: app,
    };
    final result = <TvAppInfo>[];
    for (final id in _settings.favoriteAppIds) {
      final app = byId[id];
      if (app != null) {
        result.add(app);
      }
    }
    return List<TvAppInfo>.unmodifiable(result);
  }

  List<TvAppInfo> get otherApps {
    final favoriteSet = _settings.favoriteAppIds.toSet();
    return List<TvAppInfo>.unmodifiable(
      _tvState.apps.where((app) => !favoriteSet.contains(app.id)),
    );
  }

  // --- Lifecycle & discovery ---

  /// Loads persisted state from storage, attaches platform listeners, and
  /// initiates connection to the active TV (or Demo TV when Demo Mode is on).
  Future<void> init() async {
    if (_initialized || _initializing || _disposed) {
      return;
    }
    _initializing = true;
    try {
      final loadedSettings = await _storage.loadSettings();
      final loadedDevices = await _storage.loadDevices();
      final savedActiveId = await _storage.loadActiveDeviceId();
      final loadedMacros = await _storage.loadMacros();

      if (_disposed) {
        return;
      }

      _settings = loadedSettings;
      _haptics.enabled = _settings.hapticsEnabled;
      _pinUnlocked = _settings.pinHash == null;
      _devices = List<TvDevice>.unmodifiable(loadedDevices);

      if (_devices.isNotEmpty) {
        final hasSavedActive = savedActiveId != null &&
            _devices.any((d) => d.id == savedActiveId);
        _activeDeviceId = hasSavedActive ? savedActiveId : _devices.first.id;
      } else {
        _activeDeviceId = null;
      }

      if (loadedMacros.isEmpty) {
        _macros = List<RemoteMacro>.unmodifiable(buildDefaultMacros());
        await _storage.saveMacros(_macros);
      } else {
        _macros = List<RemoteMacro>.unmodifiable(loadedMacros);
      }
    } catch (error) {
      _setFeedback('Could not load saved settings: ${_friendlyError(error)}');
    } finally {
      _initializing = false;
      if (!_disposed) {
        _initialized = true;
        _volumeBridge.attach(
          onVolumeUp: () => _handleHardwareVolume(TvButton.volumeUp),
          onVolumeDown: () => _handleHardwareVolume(TvButton.volumeDown),
        );
        _syncVolumeBridge();
        _notify();
      }
    }

    if (!_disposed && activeDevice != null) {
      await _connectActiveDevice(userInitiated: false);
    }
  }

  /// Scans the local Wi-Fi network via SSDP for LG webOS TVs.
  Future<void> discoverTvs() async {
    if (_isDiscovering || _disposed) {
      return;
    }
    _isDiscovering = true;
    final shouldShowDiscoveringStatus = !isConnected &&
        _tvState.status != ConnectionStatus.connecting &&
        _tvState.status != ConnectionStatus.awaitingPairing;
    if (shouldShowDiscoveringStatus) {
      _tvState = _tvState.copyWith(
        status: ConnectionStatus.discovering,
        statusMessage: 'Searching local network for LG TVs...',
      );
    }
    _notify();

    try {
      final results = await _discovery.discover();
      if (_disposed) {
        return;
      }
      _discoveredDevices = List<DiscoveredTv>.unmodifiable(results);
      if (results.isEmpty) {
        _setFeedback(
          'No LG webOS TVs found. Check Wi-Fi and LG Connect Apps, or add by IP.',
        );
      }
    } catch (error) {
      if (!_disposed) {
        _setFeedback('TV discovery failed: ${_friendlyError(error)}');
      }
    } finally {
      if (!_disposed) {
        _isDiscovering = false;
        if (shouldShowDiscoveringStatus &&
            _tvState.status == ConnectionStatus.discovering) {
          _tvState = _tvState.copyWith(
            status: ConnectionStatus.disconnected,
            clearStatusMessage: true,
          );
        }
        _notify();
      }
    }
  }

  // --- Multi-TV management ---

  /// Adds a new TV (or updates an existing entry matching [ip]), persists it,
  /// disables Demo Mode if active, and connects immediately.
  Future<void> addAndConnectDevice({
    required String name,
    required String ip,
    String? macAddress,
    bool useTls = true,
    int? port,
  }) async {
    final trimmedIp = ip.trim();
    if (!_isValidHostOrIp(trimmedIp)) {
      _setFeedback('Enter a valid IP or hostname (no http:// or :port).');
      return;
    }

    final trimmedMac = _normalizeMac(macAddress);
    if (trimmedMac != null && !WakeOnLan.isValidMac(trimmedMac)) {
      _setFeedback('Invalid MAC format. Use AA:BB:CC:DD:EE:FF.');
      return;
    }

    final resolvedPort = port ?? (useTls ? 3001 : 3000);
    if (resolvedPort < 1 || resolvedPort > 65535) {
      _setFeedback('Port must be between 1 and 65535.');
      return;
    }

    final trimmedName = name.trim();
    final resolvedName =
        trimmedName.isEmpty ? 'LG TV ($trimmedIp)' : trimmedName;
    final now = DateTime.now().toUtc();

    final existingIndex = _devices.indexWhere((d) => d.ip == trimmedIp);
    final updated = List<TvDevice>.from(_devices);
    final TvDevice target;
    if (existingIndex >= 0) {
      final existing = updated[existingIndex];
      target = existing.copyWith(
        name: resolvedName,
        ip: trimmedIp,
        macAddress: trimmedMac ?? existing.macAddress,
        useTls: useTls,
        port: resolvedPort,
        lastConnected: now,
      );
      updated[existingIndex] = target;
    } else {
      _deviceIdCounter += 1;
      target = TvDevice(
        id: 'tv_${now.microsecondsSinceEpoch}_$_deviceIdCounter',
        name: resolvedName,
        ip: trimmedIp,
        macAddress: trimmedMac,
        useTls: useTls,
        port: resolvedPort,
        lastConnected: now,
      );
      updated.add(target);
    }

    _devices = List<TvDevice>.unmodifiable(updated);
    _activeDeviceId = target.id;
    if (_settings.demoMode) {
      _settings = _settings.copyWith(demoMode: false);
      await _storage.saveSettings(_settings);
    }
    await _storage.saveDevices(_devices);
    await _storage.saveActiveDeviceId(_activeDeviceId);
    _notify();

    await _connectActiveDevice(userInitiated: true);
  }

  /// Switches the active TV to [deviceId] and connects to it.
  Future<void> selectDevice(String deviceId) async {
    final index = _devices.indexWhere((d) => d.id == deviceId);
    if (index < 0) {
      _setFeedback('Selected TV was not found.');
      return;
    }

    _cancelReconnect();
    _reconnectAttempts = 0;

    final updated = List<TvDevice>.from(_devices);
    updated[index] = updated[index].copyWith(
      lastConnected: DateTime.now().toUtc(),
    );
    _devices = List<TvDevice>.unmodifiable(updated);
    _activeDeviceId = deviceId;

    if (_settings.demoMode) {
      _settings = _settings.copyWith(demoMode: false);
      await _storage.saveSettings(_settings);
    }
    await _storage.saveDevices(_devices);
    await _storage.saveActiveDeviceId(_activeDeviceId);
    _notify();

    await _connectActiveDevice(userInitiated: true);
  }

  /// Updates the friendly display name for [deviceId].
  Future<void> renameDevice(String deviceId, String newName) async {
    final trimmed = newName.trim();
    if (trimmed.isEmpty) {
      _setFeedback('TV name cannot be empty.');
      return;
    }

    final index = _devices.indexWhere((d) => d.id == deviceId);
    if (index < 0) {
      return;
    }

    final updated = List<TvDevice>.from(_devices);
    updated[index] = updated[index].copyWith(name: trimmed);
    _devices = List<TvDevice>.unmodifiable(updated);
    await _storage.saveDevices(_devices);

    if (!_settings.demoMode && _activeDeviceId == deviceId) {
      _tvState = _tvState.copyWith(tvName: trimmed);
    }
    _setFeedback('Renamed TV to "$trimmed".');
  }

  /// Saves or clears the Wake-on-LAN MAC address for [deviceId].
  Future<void> updateDeviceMac(String deviceId, String? macAddress) async {
    final normalized = _normalizeMac(macAddress);
    if (normalized != null && !WakeOnLan.isValidMac(normalized)) {
      _setFeedback('Invalid MAC format. Use AA:BB:CC:DD:EE:FF.');
      return;
    }

    final index = _devices.indexWhere((d) => d.id == deviceId);
    if (index < 0) {
      return;
    }

    final updated = List<TvDevice>.from(_devices);
    updated[index] = normalized == null
        ? updated[index].copyWith(clearMacAddress: true)
        : updated[index].copyWith(macAddress: normalized);
    _devices = List<TvDevice>.unmodifiable(updated);
    await _storage.saveDevices(_devices);

    _setFeedback(
      normalized == null
          ? 'Wake-on-LAN MAC cleared.'
          : 'Wake-on-LAN MAC saved.',
    );
  }

  /// Deletes [deviceId] and its stored pairing key, switching cleanly if active.
  Future<void> removeDevice(String deviceId) async {
    final index = _devices.indexWhere((d) => d.id == deviceId);
    if (index < 0) {
      return;
    }

    final updated = List<TvDevice>.from(_devices)..removeAt(index);
    _devices = List<TvDevice>.unmodifiable(updated);
    await _storage.deleteClientKey(deviceId);
    await _storage.saveDevices(_devices);

    final removedActive = _activeDeviceId == deviceId;
    if (removedActive) {
      _activeDeviceId = _devices.isNotEmpty ? _devices.first.id : null;
      await _storage.saveActiveDeviceId(_activeDeviceId);

      if (!_settings.demoMode) {
        _cancelReconnect();
        _reconnectAttempts = 0;
        _manualDisconnect = true;
        _disconnectCurrentClient();
        if (_activeDeviceId != null) {
          _notify();
          await _connectActiveDevice(userInitiated: true);
          return;
        }
        _lastConnectedDeviceId = null;
        _tvState = const TvState();
        _syncVolumeBridge();
      }
    }
    _notify();
  }

  // --- Connection & power ---

  /// Reconnects to the currently active TV (or Demo TV).
  Future<void> reconnect() async {
    if (activeDevice == null) {
      _setFeedback('No TV selected. Add a TV or enable Demo Mode.');
      return;
    }
    _cancelReconnect();
    _reconnectAttempts = 0;
    await _connectActiveDevice(userInitiated: true);
  }

  /// Sends a Wake-on-LAN magic packet for [deviceId] or the active TV.
  Future<void> wakeTv({String? deviceId}) async {
    final target = deviceId != null ? _findDeviceById(deviceId) : activeDevice;
    if (target == null) {
      _setFeedback('No TV selected to wake.');
      return;
    }

    if (target.isDemo) {
      _setFeedback('Waking demo TV...');
      await _connectActiveDevice(userInitiated: true);
      return;
    }

    final mac = _normalizeMac(target.macAddress);
    if (mac == null) {
      _setFeedback(
        'Add your TV MAC address in Settings to use Wake-on-LAN.',
      );
      return;
    }
    if (!WakeOnLan.isValidMac(mac)) {
      _setFeedback(
        'Saved MAC address is invalid. Update it in Settings.',
      );
      return;
    }

    try {
      await _haptics.mediumImpact();
      await WakeOnLan.wake(mac, targetIp: target.ip);
      _setFeedback('Wake-on-LAN packet sent to ${target.name}.');

      if (_activeDeviceId == target.id && !isConnected && !_settings.demoMode) {
        _manualDisconnect = false;
        _reconnectAttempts = 0;
        _cancelReconnect();
        _reconnectTimer = Timer(_wakeReconnectDelay, () {
          if (!_disposed && !_manualDisconnect && !isConnected) {
            unawaited(_connectActiveDevice(userInitiated: false));
          }
        });
      }
    } catch (error) {
      _setFeedback('Wake-on-LAN failed: ${_friendlyError(error)}');
    }
  }

  /// Turns the TV off if connected and awake, or sends Wake-on-LAN otherwise.
  Future<void> powerToggle() async {
    await _haptics.mediumImpact();
    if (isConnected && _tvState.poweredOn && _client != null) {
      final previous = _tvState;
      _manualDisconnect = true;
      _cancelReconnect();
      _cancelSleepTimer();
      try {
        await _client!.turnOff();
        _tvState = _tvState.copyWith(
          poweredOn: false,
          screenOff: true,
          status: ConnectionStatus.sleeping,
          statusMessage: 'TV powered off',
        );
        _syncVolumeBridge();
        _notify();
      } catch (error) {
        _tvState = previous;
        _manualDisconnect = false;
        _setFeedback('Power off failed: ${_friendlyError(error)}');
      }
      return;
    }
    await wakeTv();
  }

  /// Toggles LG Energy Saving / Audio-Only Screen Off mode.
  Future<void> toggleScreenOff() async {
    final nextOff = !_tvState.screenOff;
    final previous = _tvState;
    await _haptics.mediumImpact();
    await _runCommand(
      (client) async {
        _tvState = _tvState.copyWith(screenOff: nextOff);
        _notify();
        await client.setScreenOff(nextOff);
      },
      onError: () {
        _tvState = previous;
      },
      successFeedback: nextOff ? 'Screen off (audio only).' : 'Screen on.',
    );
  }

  // --- Remote buttons, pointer & keyboard ---

  /// Sends a discrete remote control button press with haptic feedback.
  Future<void> pressButton(TvButton button) async {
    if (button == TvButton.enter || button == TvButton.mute) {
      unawaited(_haptics.mediumImpact());
    } else {
      unawaited(_haptics.lightImpact());
    }
    await _runCommand((client) => client.sendButton(button));
  }

  /// Queues relative Magic-Remote pointer motion batched at ~60 Hz.
  ///
  /// Callers are responsible for applying [AppSettings.pointerSensitivity].
  void movePointer(double dx, double dy, {bool dragging = false}) {
    if (_disposed || !isConnected || _client == null) {
      return;
    }
    _pendingMoveDx += dx;
    _pendingMoveDy += dy;
    _pendingMoveDragging = dragging;
    _hasPendingMove = true;
    _schedulePointerFlush();
  }

  /// Flushes any queued pointer delta immediately, then dispatches a click so
  /// clicks are never dropped or reordered behind throttled moves.
  void clickPointer() {
    if (_disposed || !isConnected) {
      return;
    }
    final client = _client;
    if (client == null) {
      return;
    }
    _flushPointerBuffers();
    unawaited(_haptics.selectionClick());
    unawaited(_dispatchPointerFuture(client.clickPointer()));
  }

  /// Queues Magic-Remote scroll wheel motion batched at ~60 Hz.
  void scrollPointer(double dx, double dy) {
    if (_disposed || !isConnected || _client == null) {
      return;
    }
    _pendingScrollDx += dx;
    _pendingScrollDy += dy;
    _hasPendingScroll = true;
    _schedulePointerFlush();
  }

  /// Sends text to the TV's focused IME input field.
  Future<void> sendText(String text, {bool replace = false}) async {
    await _runCommand((client) => client.insertText(text, replace: replace));
  }

  /// Sends the Enter / Search confirmation key to the TV IME.
  Future<void> sendEnter() async {
    await _haptics.lightImpact();
    await _runCommand((client) => client.sendEnterKey());
  }

  /// Deletes [count] characters backward from the TV IME input field.
  Future<void> backspace({int count = 1}) async {
    final safeCount = count < 1 ? 1 : count;
    await _haptics.selectionClick();
    await _runCommand((client) => client.deleteCharacters(count: safeCount));
  }

  // --- Audio, apps, inputs, channels & notifications ---

  /// Sets the TV volume clamped safely to `0..100`.
  Future<void> setVolume(int level) async {
    final clamped = level.clamp(0, 100);
    final previous = _tvState;
    if (clamped == 0 || clamped == 100) {
      await _haptics.selectionClick();
    }
    await _runCommand(
      (client) async {
        _tvState = _tvState.copyWith(volume: clamped);
        _notify();
        await client.setVolume(clamped);
      },
      onError: () {
        _tvState = previous;
      },
    );
  }

  /// Toggles TV audio mute.
  Future<void> toggleMute() async {
    final nextMuted = !_tvState.muted;
    final previous = _tvState;
    unawaited(_haptics.mediumImpact());
    await _runCommand(
      (client) async {
        _tvState = _tvState.copyWith(muted: nextMuted);
        _notify();
        await client.setMute(nextMuted);
      },
      onError: () {
        _tvState = previous;
      },
    );
  }

  /// Switches the active TV sound output target.
  Future<void> setSoundOutput(SoundOutput output) async {
    final previous = _tvState;
    await _haptics.selectionClick();
    await _runCommand(
      (client) async {
        _tvState = _tvState.copyWith(soundOutput: output);
        _notify();
        await client.setSoundOutput(output);
      },
      onError: () {
        _tvState = previous;
      },
    );
  }

  /// Launches an installed webOS app by [appId].
  Future<void> launchApp(String appId) async {
    final trimmed = appId.trim();
    if (trimmed.isEmpty) {
      return;
    }
    await _haptics.lightImpact();
    await _runCommand((client) => client.launchApp(trimmed));
  }

  /// Switches the active HDMI/AV/Live TV input by [inputId].
  Future<void> switchInput(String inputId) async {
    final trimmed = inputId.trim();
    if (trimmed.isEmpty) {
      return;
    }
    await _haptics.lightImpact();
    await _runCommand((client) => client.switchInput(trimmed));
  }

  /// Tunes the TV to [channelId].
  Future<void> openChannel(String channelId) async {
    final trimmed = channelId.trim();
    if (trimmed.isEmpty) {
      return;
    }
    await _haptics.selectionClick();
    await _runCommand((client) => client.openChannel(trimmed));
  }

  /// Displays a transient toast notification message on the TV screen.
  Future<void> sendToast(String message) async {
    final trimmed = message.trim();
    if (trimmed.isEmpty) {
      _setFeedback('Enter a message to show on the TV.');
      return;
    }
    await _haptics.lightImpact();
    await _runCommand(
      (client) => client.createToast(trimmed),
      successFeedback: 'Sent message to TV.',
    );
  }

  /// Reloads apps, inputs, channels, and sound output from the TV.
  Future<void> refreshCatalog() async {
    await _runCommand((client) => client.refreshCatalog());
  }

  /// Pins or unpins [appId] in the Favorites row and persists the change.
  Future<void> toggleFavoriteApp(String appId) async {
    final trimmed = appId.trim();
    if (trimmed.isEmpty) {
      return;
    }
    final nextFavorites = List<String>.from(_settings.favoriteAppIds);
    if (nextFavorites.contains(trimmed)) {
      nextFavorites.removeWhere((id) => id == trimmed);
    } else {
      nextFavorites.add(trimmed);
    }
    _settings = _settings.copyWith(favoriteAppIds: nextFavorites);
    await _storage.saveSettings(_settings);
    await _haptics.selectionClick();
    _notify();
  }

  // --- Macros & sleep timer ---

  /// Executes all steps in [macro] sequentially, honoring delays and aborting
  /// safely if the controller is disposed or the active client changes.
  Future<void> runMacro(RemoteMacro macro) async {
    final client = _connectedClientOrNotify();
    if (client == null) {
      return;
    }

    final runId = ++_macroRunId;
    await _haptics.mediumImpact();

    try {
      for (final step in macro.steps) {
        if (_disposed || runId != _macroRunId || _client != client) {
          return;
        }
        await _executeMacroStep(client, step);
      }
      if (!_disposed && runId == _macroRunId) {
        _setFeedback('Completed macro "${macro.name}".');
      }
    } catch (error) {
      if (!_disposed && runId == _macroRunId) {
        _setFeedback(
          'Macro "${macro.name}" stopped: ${_friendlyError(error)}',
        );
      }
    }
  }

  /// Creates or updates [macro] in storage.
  Future<void> saveMacro(RemoteMacro macro) async {
    final trimmedName = macro.name.trim();
    if (trimmedName.isEmpty) {
      _setFeedback('Macro name cannot be empty.');
      return;
    }
    final cleaned = macro.copyWith(name: trimmedName);
    final updated = List<RemoteMacro>.from(_macros);
    final index = updated.indexWhere((m) => m.id == cleaned.id);
    if (index >= 0) {
      updated[index] = cleaned;
    } else {
      updated.add(cleaned);
    }
    _macros = List<RemoteMacro>.unmodifiable(updated);
    await _storage.saveMacros(_macros);
    _setFeedback('Saved macro "$trimmedName".');
  }

  /// Removes the macro identified by [macroId] from storage.
  Future<void> deleteMacro(String macroId) async {
    final updated = _macros.where((m) => m.id != macroId).toList();
    if (updated.length == _macros.length) {
      return;
    }
    _macros = List<RemoteMacro>.unmodifiable(updated);
    await _storage.saveMacros(_macros);
    _notify();
  }

  /// Starts, replaces, or cancels (`null` / zero) the sleep countdown timer.
  void setSleepTimer(Duration? duration) {
    _cancelSleepTimer();
    if (duration == null || duration <= Duration.zero) {
      _sleepRemaining = null;
      _notify();
      return;
    }

    _sleepRemaining = duration;
    _notify();

    if (duration < const Duration(seconds: 1)) {
      _sleepTimer = Timer(duration, () {
        unawaited(_fireSleepTimer());
      });
      return;
    }

    _sleepTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_disposed) {
        timer.cancel();
        return;
      }
      final current = _sleepRemaining;
      if (current == null) {
        timer.cancel();
        return;
      }
      final next = current - const Duration(seconds: 1);
      if (next <= Duration.zero) {
        timer.cancel();
        unawaited(_fireSleepTimer());
      } else {
        _sleepRemaining = next;
        _notify();
      }
    });
  }

  // --- Demo mode, settings, PIN lock & feedback ---

  /// Switches live between the simulated Demo TV and the saved real TV.
  Future<void> enableDemoMode(bool enabled) async {
    if (_settings.demoMode == enabled && (_client != null || !enabled)) {
      return;
    }
    _manualDisconnect = false;
    _reconnectAttempts = 0;
    _cancelReconnect();

    _settings = _settings.copyWith(demoMode: enabled);
    await _storage.saveSettings(_settings);

    if (enabled) {
      _setFeedback('Demo Mode enabled — simulated LG 32" webOS TV.');
      await _connectActiveDevice(userInitiated: true);
      return;
    }

    _disconnectCurrentClient();
    final target = activeDevice;
    if (target != null) {
      _setFeedback('Demo Mode off — connecting to ${target.name}.');
      await _connectActiveDevice(userInitiated: true);
    } else {
      _lastConnectedDeviceId = null;
      _tvState = const TvState();
      _syncVolumeBridge();
      _setFeedback('Demo Mode off.');
    }
  }

  /// Persists updated application settings and applies runtime side effects.
  Future<void> updateSettings(AppSettings next) async {
    final demoChanged = next.demoMode != _settings.demoMode;
    final sanitized = next.copyWith(
      pointerSensitivity: next.pointerSensitivity
          .clamp(
            AppSettings.minPointerSensitivity,
            AppSettings.maxPointerSensitivity,
          )
          .toDouble(),
    );

    _settings = sanitized;
    _haptics.enabled = _settings.hapticsEnabled;
    if (_settings.pinHash == null) {
      _pinUnlocked = true;
    }
    await _storage.saveSettings(_settings);
    _syncVolumeBridge();
    _notify();

    if (demoChanged) {
      await _applyDemoModeChange(sanitized.demoMode);
    }
  }

  /// Sets a 4-digit app PIN hash, or clears it when [newPin] is `null`.
  Future<bool> setPin(String? newPin) async {
    if (newPin == null) {
      _settings = _settings.copyWith(clearPinHash: true);
      _pinUnlocked = true;
      await _storage.saveSettings(_settings);
      _syncVolumeBridge();
      _setFeedback('PIN lock removed.');
      return true;
    }

    final trimmed = newPin.trim();
    if (!_pinRegex.hasMatch(trimmed)) {
      _setFeedback('PIN must be exactly 4 digits.');
      return false;
    }

    final hash = PinHasher.hashPin(trimmed);
    _settings = _settings.copyWith(pinHash: hash);
    _pinUnlocked = true;
    await _storage.saveSettings(_settings);
    _syncVolumeBridge();
    _setFeedback('4-digit PIN lock enabled.');
    return true;
  }

  /// Verifies [pin] against the stored salted hash and unlocks on match.
  bool unlockWithPin(String pin) {
    final stored = _settings.pinHash;
    if (stored == null) {
      _pinUnlocked = true;
      _syncVolumeBridge();
      _notify();
      return true;
    }
    final matched = PinHasher.verifyPin(pin.trim(), stored);
    if (matched) {
      _pinUnlocked = true;
      _syncVolumeBridge();
      _notify();
    }
    return matched;
  }

  /// Re-locks the app immediately if a PIN is configured.
  void lockApp() {
    if (_settings.pinHash == null || !_pinUnlocked) {
      return;
    }
    _pinUnlocked = false;
    _syncVolumeBridge();
    _notify();
  }

  /// Clears the transient UI feedback banner message.
  void clearFeedback() {
    if (_feedbackBanner == null) {
      return;
    }
    _feedbackBanner = null;
    _notify();
  }

  @override
  void dispose() {
    if (_disposed) {
      return;
    }
    _disposed = true;
    _macroRunId += 1;
    _connectEpoch += 1;
    _cancelReconnect();
    _cancelSleepTimer();
    _clearPointerBuffers();
    _disconnectCurrentClient();
    _volumeBridge.dispose();
    super.dispose();
  }

  // --- Internal helpers ---

  TvDevice? _findDeviceById(String? id) {
    if (id == null) {
      return null;
    }
    for (final device in _devices) {
      if (device.id == id) {
        return device;
      }
    }
    return null;
  }

  String? _normalizeMac(String? macAddress) {
    final trimmed = macAddress?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      return null;
    }
    return trimmed;
  }

  Future<void> _applyDemoModeChange(bool enabled) async {
    _manualDisconnect = false;
    _reconnectAttempts = 0;
    _cancelReconnect();
    if (enabled) {
      await _connectActiveDevice(userInitiated: true);
      return;
    }
    _disconnectCurrentClient();
    if (activeDevice != null) {
      await _connectActiveDevice(userInitiated: true);
    } else {
      _lastConnectedDeviceId = null;
      _tvState = const TvState();
      _syncVolumeBridge();
      _notify();
    }
  }

  TvClientInterface _createClient(TvDevice device) {
    final factory = _clientFactory;
    if (factory != null) {
      return factory(device);
    }
    if (device.isDemo) {
      return DemoTvClient();
    }
    return SsapClient(
      loadTrustedCertSha256: _storage.loadTrustedCertSha256,
      onTrustCert: _storage.saveTrustedCertSha256,
    );
  }

  Future<void> _connectActiveDevice({required bool userInitiated}) async {
    final device = activeDevice;
    if (_disposed || device == null) {
      return;
    }

    if (userInitiated) {
      _manualDisconnect = false;
      _reconnectAttempts = 0;
    }
    _cancelReconnect();
    _macroRunId += 1;
    _clearPointerBuffers();

    final epoch = ++_connectEpoch;
    _disconnectCurrentClient();

    final client = _createClient(device);
    _client = client;

    final switchingDevice = _lastConnectedDeviceId != device.id;
    _lastConnectedDeviceId = device.id;
    _tvState = switchingDevice
        ? TvState(
            status: ConnectionStatus.connecting,
            statusMessage: 'Connecting to ${device.name}...',
            tvName: device.name,
          )
        : _tvState.copyWith(
            status: ConnectionStatus.connecting,
            statusMessage: 'Connecting to ${device.name}...',
            tvName: device.name,
          );
    _syncVolumeBridge();
    _notify();

    _stateSub = client.stateStream.listen(
      (nextState) => _handleClientState(epoch, device, nextState),
      onError: (Object error) {
        if (_disposed || epoch != _connectEpoch) {
          return;
        }
        _tvState = _tvState.copyWith(
          status: ConnectionStatus.error,
          statusMessage: _friendlyError(error),
        );
        _syncVolumeBridge();
        _notify();
        _scheduleReconnect();
      },
    );

    try {
      final existingKey =
          device.isDemo ? null : await _storage.loadClientKey(device.id);
      if (_disposed || epoch != _connectEpoch) {
        return;
      }

      final newKey = await client.connect(
        device: device,
        existingClientKey: existingKey,
        onStatus: (status, message) {
          if (_disposed || epoch != _connectEpoch) {
            return;
          }
          _tvState = _tvState.copyWith(
            status: status,
            statusMessage: message,
            clearStatusMessage: message == null,
            tvName: _tvState.tvName ?? device.name,
          );
          if (status == ConnectionStatus.connected) {
            _reconnectAttempts = 0;
            _cancelReconnect();
          } else if (status == ConnectionStatus.connecting ||
              status == ConnectionStatus.awaitingPairing ||
              status == ConnectionStatus.sleeping) {
            _cancelReconnect();
          }
          _syncVolumeBridge();
          _notify();
        },
      );

      if (_disposed || epoch != _connectEpoch) {
        return;
      }

      if (!device.isDemo &&
          newKey != null &&
          newKey.isNotEmpty &&
          newKey != existingKey) {
        await _storage.saveClientKey(device.id, newKey);
      }

      _tvState = client.currentState.copyWith(
        tvName: client.currentState.tvName ?? device.name,
      );
      if (_tvState.status == ConnectionStatus.connected) {
        _reconnectAttempts = 0;
      }
      _syncVolumeBridge();
      _notify();
    } catch (error) {
      if (_disposed || epoch != _connectEpoch) {
        return;
      }
      final friendly = _friendlyError(error);
      _tvState = _tvState.copyWith(
        status: ConnectionStatus.error,
        statusMessage: friendly,
      );
      _syncVolumeBridge();
      _setFeedback('Connection failed: $friendly');
      _scheduleReconnect();
    }
  }

  void _handleClientState(int epoch, TvDevice device, TvState nextState) {
    if (_disposed || epoch != _connectEpoch) {
      return;
    }
    _tvState = nextState.copyWith(
      tvName: nextState.tvName ?? device.name,
    );
    if (_tvState.status == ConnectionStatus.connected) {
      _reconnectAttempts = 0;
      _cancelReconnect();
    } else if (_tvState.status == ConnectionStatus.connecting ||
        _tvState.status == ConnectionStatus.awaitingPairing ||
        _tvState.status == ConnectionStatus.sleeping) {
      _cancelReconnect();
    } else if (_tvState.status == ConnectionStatus.disconnected ||
        _tvState.status == ConnectionStatus.error) {
      _clearPointerBuffers();
      _scheduleReconnect();
    }
    _syncVolumeBridge();
    _notify();
  }

  void _disconnectCurrentClient() {
    _clearPointerBuffers();
    final sub = _stateSub;
    _stateSub = null;
    if (sub != null) {
      unawaited(sub.cancel());
    }
    final client = _client;
    _client = null;
    if (client != null) {
      unawaited(_safeDisconnectClient(client));
    }
  }

  Future<void> _safeDisconnectClient(TvClientInterface client) async {
    try {
      await client.disconnect();
    } catch (_) {
      // Ensure client resources are always disposed during teardown.
    } finally {
      client.dispose();
    }
  }

  void _scheduleReconnect() {
    if (_disposed ||
        !_initialized ||
        !_settings.autoReconnect ||
        _settings.demoMode ||
        _manualDisconnect ||
        activeDevice == null ||
        _reconnectAttempts >= _maxReconnectAttempts) {
      return;
    }
    if (_reconnectTimer?.isActive ?? false) {
      return;
    }
    final status = _tvState.status;
    if (status != ConnectionStatus.disconnected &&
        status != ConnectionStatus.error) {
      return;
    }

    final shift = math.min(_reconnectAttempts, 6);
    final expMs = math.min(_maxReconnectDelayMs, _baseReconnectDelayMs << shift);
    final maxJitter = (expMs * 0.25).round().clamp(1, 5000);
    final jitterMs = _random.nextInt(maxJitter);
    final delayMs = math.min(_maxReconnectDelayMs, expMs + jitterMs);
    _reconnectAttempts += 1;

    _reconnectTimer = Timer(Duration(milliseconds: delayMs), () {
      _reconnectTimer = null;
      final currentStatus = _tvState.status;
      if (_disposed ||
          _manualDisconnect ||
          !_settings.autoReconnect ||
          _settings.demoMode ||
          isConnected ||
          currentStatus == ConnectionStatus.connecting ||
          currentStatus == ConnectionStatus.awaitingPairing ||
          currentStatus == ConnectionStatus.sleeping) {
        return;
      }
      unawaited(_connectActiveDevice(userInitiated: false));
    });
  }

  void _cancelReconnect() {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
  }

  void _cancelSleepTimer() {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleepRemaining = null;
  }

  Future<void> _fireSleepTimer() async {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleepRemaining = null;
    if (_disposed) {
      return;
    }

    final client = _client;
    if (client != null && isConnected) {
      _manualDisconnect = true;
      _cancelReconnect();
      try {
        await client.turnOff();
        _tvState = _tvState.copyWith(
          poweredOn: false,
          screenOff: true,
          status: ConnectionStatus.sleeping,
          statusMessage: 'Sleep timer turned TV off',
        );
        _syncVolumeBridge();
        _setFeedback('Sleep timer turned off the TV.');
      } catch (error) {
        _setFeedback('Sleep timer failed to turn TV off: ${_friendlyError(error)}');
      }
      return;
    }

    _setFeedback('Sleep timer finished.');
  }

  TvClientInterface? _connectedClientOrNotify() {
    final client = _client;
    if (client == null || !isConnected) {
      _setFeedback('Connect to a TV first.');
      return null;
    }
    return client;
  }

  Future<void> _runCommand(
    Future<void> Function(TvClientInterface client) action, {
    VoidCallback? onError,
    String? successFeedback,
  }) async {
    final client = _connectedClientOrNotify();
    if (client == null) {
      return;
    }
    try {
      await action(client);
      if (!_disposed && successFeedback != null) {
        _setFeedback(successFeedback);
      }
    } catch (error) {
      onError?.call();
      if (!_disposed) {
        _setFeedback(_friendlyError(error));
      }
    }
  }

  void _schedulePointerFlush() {
    _pointerFlushTimer ??= Timer(_pointerFlushInterval, _flushPointerBuffers);
  }

  void _flushPointerBuffers() {
    _pointerFlushTimer?.cancel();
    _pointerFlushTimer = null;

    final client = _client;
    final hasMove = _hasPendingMove;
    final moveDx = _pendingMoveDx;
    final moveDy = _pendingMoveDy;
    final dragging = _pendingMoveDragging;

    final hasScroll = _hasPendingScroll;
    final scrollDx = _pendingScrollDx;
    final scrollDy = _pendingScrollDy;

    _pendingMoveDx = 0;
    _pendingMoveDy = 0;
    _pendingMoveDragging = false;
    _hasPendingMove = false;
    _pendingScrollDx = 0;
    _pendingScrollDy = 0;
    _hasPendingScroll = false;

    if (client == null || !isConnected || _disposed) {
      return;
    }

    if (hasMove && (moveDx != 0 || moveDy != 0 || dragging)) {
      unawaited(
        _dispatchPointerFuture(
          client.movePointer(moveDx, moveDy, dragging: dragging),
        ),
      );
    }
    if (hasScroll && (scrollDx != 0 || scrollDy != 0)) {
      unawaited(
        _dispatchPointerFuture(client.scrollPointer(scrollDx, scrollDy)),
      );
    }
  }

  void _clearPointerBuffers() {
    _pointerFlushTimer?.cancel();
    _pointerFlushTimer = null;
    _pendingMoveDx = 0;
    _pendingMoveDy = 0;
    _pendingMoveDragging = false;
    _hasPendingMove = false;
    _pendingScrollDx = 0;
    _pendingScrollDy = 0;
    _hasPendingScroll = false;
  }

  Future<void> _dispatchPointerFuture(Future<void> future) async {
    try {
      await future;
    } catch (error) {
      if (!_disposed) {
        _setFeedback('Pointer error: ${_friendlyError(error)}');
      }
    }
  }

  Future<void> _executeMacroStep(
    TvClientInterface client,
    MacroStep step,
  ) async {
    switch (step.type) {
      case MacroStepType.launchApp:
        final appId = step.value.trim();
        if (appId.isNotEmpty) {
          await client.launchApp(appId);
        }
      case MacroStepType.switchInput:
        final inputId = step.value.trim();
        if (inputId.isNotEmpty) {
          await client.switchInput(inputId);
        }
      case MacroStepType.setVolume:
        final level = int.tryParse(step.value.trim());
        if (level == null) {
          throw FormatException('Invalid volume value "${step.value}".');
        }
        await client.setVolume(level.clamp(0, 100));
      case MacroStepType.setMute:
        await client.setMute(_parseBool(step.value, 'mute'));
      case MacroStepType.sendButton:
        final button = _parseButton(step.value);
        await client.sendButton(button);
      case MacroStepType.screenOff:
        await client.setScreenOff(_parseBool(step.value, 'screenOff'));
      case MacroStepType.toast:
        final message = step.value.trim();
        if (message.isNotEmpty) {
          await client.createToast(message);
        }
      case MacroStepType.delayMs:
        final ms = int.tryParse(step.value.trim());
        if (ms == null) {
          throw FormatException('Invalid delay value "${step.value}".');
        }
        final clampedMs = ms.clamp(0, _maxMacroDelayMs);
        if (clampedMs > 0) {
          await Future<void>.delayed(Duration(milliseconds: clampedMs));
        }
    }
  }

  bool _parseBool(String raw, String fieldName) {
    switch (raw.trim().toLowerCase()) {
      case 'true':
      case '1':
      case 'on':
      case 'yes':
        return true;
      case 'false':
      case '0':
      case 'off':
      case 'no':
        return false;
      default:
        throw FormatException('Invalid $fieldName value "$raw".');
    }
  }

  TvButton _parseButton(String raw) {
    final normalized = raw.trim().toLowerCase();
    for (final button in TvButton.values) {
      if (button.name.toLowerCase() == normalized) {
        return button;
      }
    }
    throw FormatException('Unknown remote button "$raw".');
  }

  void _handleHardwareVolume(TvButton button) {
    if (_disposed ||
        !_initialized ||
        isLocked ||
        !_settings.hardwareVolumeEnabled ||
        !isConnected) {
      return;
    }
    unawaited(pressButton(button));
  }

  void _syncVolumeBridge() {
    final shouldIntercept = _initialized &&
        !isLocked &&
        _settings.hardwareVolumeEnabled &&
        isConnected;
    if (_volumeBridge.isEnabled == shouldIntercept) {
      return;
    }
    unawaited(_volumeBridge.setEnabled(shouldIntercept));
  }

  void _setFeedback(String message) {
    if (_disposed) {
      return;
    }
    _feedbackBanner = message;
    _feedbackSeq += 1;
    _notify();
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  bool _isValidHostOrIp(String value) {
    if (value.isEmpty ||
        _whitespaceRegex.hasMatch(value) ||
        value.contains('://') ||
        value.contains('/') ||
        value.contains('?') ||
        value.contains('#') ||
        value.contains('@')) {
      return false;
    }
    if (InternetAddress.tryParse(value) != null) {
      return true;
    }
    if (value.contains(':') || _numericOrDotsRegex.hasMatch(value)) {
      return false;
    }
    return _hostnameRegex.hasMatch(value);
  }

  String _friendlyError(Object error) {
    final raw = error.toString().trim();
    final cleaned = raw.replaceFirst(
      RegExp(r'^(?:SsapException(?:\(\d+\))?|Exception|FormatException|StateError):\s*'),
      '',
    );
    return cleaned.isEmpty ? 'Unexpected error.' : cleaned;
  }
}
