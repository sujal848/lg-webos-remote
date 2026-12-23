import 'package:flutter/services.dart';

/// LG TV command bytes for NEC address 04 FB.
enum IrKey {
  power(0x08),
  input(0x0B),
  settings(0x43),
  up(0x40),
  down(0x41),
  left(0x07),
  right(0x06),
  ok(0x44),
  home(0x7C),
  back(0x28),
  mute(0x09),
  volumeUp(0x02),
  volumeDown(0x03),
  channelUp(0x00),
  channelDown(0x01),
  digit0(0x10),
  digit1(0x11),
  digit2(0x12),
  digit3(0x13),
  digit4(0x14),
  digit5(0x15),
  digit6(0x16),
  digit7(0x17),
  digit8(0x18),
  digit9(0x19);

  const IrKey(this.command);
  final int command;
}

abstract final class Infrared {
  static const _channel = MethodChannel('com.pulseremote.app/infrared');

  static Future<bool> hasEmitter() async =>
      await _channel.invokeMethod<bool>('hasEmitter') ?? false;

  static Future<void> send(IrKey key) =>
      _channel.invokeMethod<void>('transmit', key.command);
}
