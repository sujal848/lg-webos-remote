import 'package:flutter/services.dart';

/// Thin wrapper over [HapticFeedback] gated by [enabled] so user preferences
/// and unit tests can toggle or mock tactile responses cleanly.
class HapticsService {
  HapticsService({this.enabled = true});

  bool enabled;

  /// Light tap feedback for routine remote buttons and navigation steps.
  Future<void> lightImpact() async {
    if (!enabled) {
      return;
    }
    try {
      await HapticFeedback.lightImpact();
    } on PlatformException {
      // Haptics may be unavailable on emulators, desktop hosts, or tests.
    } on MissingPluginException {
      // Safe no-op when no platform binding handles haptics.
    }
  }

  /// Medium feedback for primary actions like power, mute, or macros.
  Future<void> mediumImpact() async {
    if (!enabled) {
      return;
    }
    try {
      await HapticFeedback.mediumImpact();
    } on PlatformException {
      // Haptics may be unavailable on emulators, desktop hosts, or tests.
    } on MissingPluginException {
      // Safe no-op when no platform binding handles haptics.
    }
  }

  /// Subtle tick for sliders, pickers, and discrete step changes.
  Future<void> selectionClick() async {
    if (!enabled) {
      return;
    }
    try {
      await HapticFeedback.selectionClick();
    } on PlatformException {
      // Haptics may be unavailable on emulators, desktop hosts, or tests.
    } on MissingPluginException {
      // Safe no-op when no platform binding handles haptics.
    }
  }

  /// Stronger pulse for critical confirmations or boundary events.
  Future<void> heavyImpact() async {
    if (!enabled) {
      return;
    }
    try {
      await HapticFeedback.heavyImpact();
    } on PlatformException {
      // Haptics may be unavailable on emulators, desktop hosts, or tests.
    } on MissingPluginException {
      // Safe no-op when no platform binding handles haptics.
    }
  }
}
