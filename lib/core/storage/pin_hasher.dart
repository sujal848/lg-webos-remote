import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

class PinHasher {
  static const int _defaultSaltBytes = 16;

  static String hashPin(String pin, {String? salt}) {
    final effectiveSalt = salt ?? _generateSaltHex();
    final digest = sha256.convert(utf8.encode('$effectiveSalt:$pin')).toString();
    return '$effectiveSalt:$digest';
  }

  static bool verifyPin(String pin, String stored) {
    final separator = stored.indexOf(':');
    if (separator <= 0 || separator >= stored.length - 1) {
      return false;
    }
    final salt = stored.substring(0, separator);
    final candidate = hashPin(pin, salt: salt);
    return _constantTimeEquals(candidate, stored);
  }

  static String _generateSaltHex() {
    final random = Random.secure();
    final buffer = StringBuffer();
    for (var i = 0; i < _defaultSaltBytes; i++) {
      buffer.write(random.nextInt(256).toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }

  static bool _constantTimeEquals(String a, String b) {
    final bytesA = utf8.encode(a);
    final bytesB = utf8.encode(b);
    final maxLen = max(bytesA.length, bytesB.length);
    var diff = bytesA.length ^ bytesB.length;
    for (var i = 0; i < maxLen; i++) {
      final byteA = i < bytesA.length ? bytesA[i] : 0;
      final byteB = i < bytesB.length ? bytesB[i] : 0;
      diff |= byteA ^ byteB;
    }
    return diff == 0;
  }
}
