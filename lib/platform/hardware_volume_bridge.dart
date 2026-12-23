import 'dart:async';

import 'package:flutter/services.dart';

/// Bridges Android hardware volume button presses over a [MethodChannel] so
/// the phone's side rockers can adjust TV volume while PulseRemote is active.
///
/// Falls back to a safe no-op on platforms or tests where the native handler
/// is not registered.
class HardwareVolumeBridge {
  HardwareVolumeBridge({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel(channelName);

  static const String channelName = 'com.pulseremote.app/hardware_volume';
  static const String methodSetEnabled = 'setEnabled';
  static const String methodVolumeUp = 'volumeUp';
  static const String methodVolumeDown = 'volumeDown';

  final MethodChannel _channel;
  VoidCallback? _onVolumeUp;
  VoidCallback? _onVolumeDown;
  bool _attached = false;
  bool _enabled = false;
  bool _disposed = false;

  /// Whether interception is currently requested on the platform side.
  bool get isEnabled => _enabled;

  /// Registers callbacks for incoming hardware volume key events.
  void attach({
    required VoidCallback onVolumeUp,
    required VoidCallback onVolumeDown,
  }) {
    if (_disposed) {
      return;
    }
    _onVolumeUp = onVolumeUp;
    _onVolumeDown = onVolumeDown;
    if (!_attached) {
      _attached = true;
      _channel.setMethodCallHandler(_handleMethodCall);
    }
  }

  /// Detaches callbacks and removes the method call handler.
  void detach() {
    _onVolumeUp = null;
    _onVolumeDown = null;
    if (_attached) {
      _attached = false;
      _channel.setMethodCallHandler(null);
    }
  }

  /// Enables or disables native hardware volume key interception.
  Future<void> setEnabled(bool enabled) async {
    if (_disposed) {
      return;
    }
    _enabled = enabled;
    await _sendPlatformEnabled(enabled);
  }

  /// Cleans up listeners and releases interception if currently enabled.
  void dispose() {
    if (_disposed) {
      return;
    }
    final bool wasEnabled = _enabled;
    _disposed = true;
    _enabled = false;
    detach();
    if (wasEnabled) {
      unawaited(_sendPlatformEnabled(false));
    }
  }

  Future<void> _handleMethodCall(MethodCall call) async {
    if (_disposed || !_enabled) {
      return;
    }
    switch (call.method) {
      case methodVolumeUp:
        _onVolumeUp?.call();
      case methodVolumeDown:
        _onVolumeDown?.call();
      default:
        break;
    }
  }

  Future<void> _sendPlatformEnabled(bool enabled) async {
    try {
      await _channel.invokeMethod<void>(methodSetEnabled, enabled);
    } on MissingPluginException {
      // No native implementation on iOS, desktop, or headless tests.
    } on PlatformException {
      // Ignore platform errors so hardware buttons remain non-fatal.
    }
  }
}
