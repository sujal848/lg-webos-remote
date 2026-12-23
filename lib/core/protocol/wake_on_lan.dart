import 'dart:io';
import 'dart:typed_data';

class WakeOnLan {
  static const int magicPacketLength = 102;
  static const List<int> defaultPorts = <int>[9, 7];

  static final RegExp _colonMac =
      RegExp(r'^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$');
  static final RegExp _dashMac =
      RegExp(r'^([0-9A-Fa-f]{2}-){5}[0-9A-Fa-f]{2}$');
  static final RegExp _dotMac =
      RegExp(r'^([0-9A-Fa-f]{4}\.){2}[0-9A-Fa-f]{4}$');
  static final RegExp _plainMac = RegExp(r'^[0-9A-Fa-f]{12}$');

  static bool isValidMac(String mac) {
    final trimmed = mac.trim();
    return _colonMac.hasMatch(trimmed) ||
        _dashMac.hasMatch(trimmed) ||
        _dotMac.hasMatch(trimmed) ||
        _plainMac.hasMatch(trimmed);
  }

  static List<int> buildMagicPacket(String macAddress) {
    final trimmed = macAddress.trim();
    if (!isValidMac(trimmed)) {
      throw FormatException('Invalid MAC address format: "$macAddress"');
    }

    final cleanHex = trimmed.replaceAll(RegExp(r'[:\-.]'), '');
    final macBytes = Uint8List(6);
    for (var i = 0; i < 6; i++) {
      final pair = cleanHex.substring(i * 2, i * 2 + 2);
      macBytes[i] = int.parse(pair, radix: 16);
    }

    final packet = Uint8List(magicPacketLength);
    for (var i = 0; i < 6; i++) {
      packet[i] = 0xFF;
    }
    for (var repeat = 0; repeat < 16; repeat++) {
      packet.setRange(6 + repeat * 6, 12 + repeat * 6, macBytes);
    }
    return List<int>.unmodifiable(packet);
  }

  static Future<void> wake(String macAddress, {String? targetIp}) async {
    final packet = buildMagicPacket(macAddress);
    final targets = <InternetAddress>[
      InternetAddress('255.255.255.255'),
    ];

    final subnetBroadcast = _deriveSubnetBroadcast(targetIp);
    if (subnetBroadcast != null) {
      targets.add(subnetBroadcast);
    }

    RawDatagramSocket? socket;
    try {
      socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      socket.broadcastEnabled = true;

      for (final address in targets) {
        for (final port in defaultPorts) {
          socket.send(packet, address, port);
        }
      }
      // Send a second quick burst to improve reliability over Wi-Fi.
      await Future<void>.delayed(const Duration(milliseconds: 80));
      for (final address in targets) {
        for (final port in defaultPorts) {
          socket.send(packet, address, port);
        }
      }
    } finally {
      socket?.close();
    }
  }

  static InternetAddress? _deriveSubnetBroadcast(String? targetIp) {
    if (targetIp == null || targetIp.trim().isEmpty) {
      return null;
    }
    final parsed = InternetAddress.tryParse(targetIp.trim());
    if (parsed == null || parsed.type != InternetAddressType.IPv4) {
      return null;
    }
    final parts = parsed.rawAddress;
    if (parts.length != 4) {
      return null;
    }
    return InternetAddress('${parts[0]}.${parts[1]}.${parts[2]}.255');
  }
}
