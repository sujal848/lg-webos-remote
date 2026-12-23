import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:pulse_remote/core/models/tv_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

class SecureTvStorage implements TvStorage {
  SecureTvStorage({
    FlutterSecureStorage? secureStorage,
    Future<SharedPreferences> Function()? prefsProvider,
  })  : _secureStorage = secureStorage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
            ),
        _prefsProvider = prefsProvider ?? SharedPreferences.getInstance;

  static const String _devicesKey = 'pulse_remote.devices';
  static const String _activeDeviceIdKey = 'pulse_remote.active_device_id';
  static const String _settingsKey = 'pulse_remote.settings';
  static const String _macrosKey = 'pulse_remote.macros';
  static const String _clientKeyPrefix = 'pulse_remote.client_key.';
  static const String _certSha256Prefix = 'pulse_remote.cert_sha256.';

  final FlutterSecureStorage _secureStorage;
  final Future<SharedPreferences> Function() _prefsProvider;

  @override
  Future<List<TvDevice>> loadDevices() async {
    final prefs = await _prefsProvider();
    final raw = prefs.getString(_devicesKey);
    if (raw == null || raw.isEmpty) {
      return const <TvDevice>[];
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) {
        return const <TvDevice>[];
      }
      final devices = <TvDevice>[];
      for (final item in decoded) {
        if (item is Map<String, dynamic>) {
          devices.add(TvDevice.fromJson(item));
        } else if (item is Map) {
          devices.add(TvDevice.fromJson(Map<String, dynamic>.from(item)));
        }
      }
      return devices;
    } catch (_) {
      return const <TvDevice>[];
    }
  }

  @override
  Future<void> saveDevices(List<TvDevice> devices) async {
    final prefs = await _prefsProvider();
    final encoded = jsonEncode(
      devices.map((device) => device.toJson()).toList(growable: false),
    );
    await prefs.setString(_devicesKey, encoded);
  }

  @override
  Future<String?> loadActiveDeviceId() async {
    final prefs = await _prefsProvider();
    return prefs.getString(_activeDeviceIdKey);
  }

  @override
  Future<void> saveActiveDeviceId(String? id) async {
    final prefs = await _prefsProvider();
    if (id == null || id.isEmpty) {
      await prefs.remove(_activeDeviceIdKey);
    } else {
      await prefs.setString(_activeDeviceIdKey, id);
    }
  }

  @override
  Future<String?> loadClientKey(String deviceId) {
    return _secureStorage.read(key: '$_clientKeyPrefix$deviceId');
  }

  @override
  Future<void> saveClientKey(String deviceId, String key) {
    return _secureStorage.write(key: '$_clientKeyPrefix$deviceId', value: key);
  }

  @override
  Future<void> deleteClientKey(String deviceId) {
    return _secureStorage.delete(key: '$_clientKeyPrefix$deviceId');
  }

  @override
  Future<String?> loadTrustedCertSha256(String deviceId) {
    return _secureStorage.read(key: '$_certSha256Prefix$deviceId');
  }

  @override
  Future<void> saveTrustedCertSha256(String deviceId, String sha256Hex) {
    return _secureStorage.write(
      key: '$_certSha256Prefix$deviceId',
      value: sha256Hex.trim().toLowerCase(),
    );
  }

  @override
  Future<AppSettings> loadSettings() async {
    final prefs = await _prefsProvider();
    final raw = prefs.getString(_settingsKey);
    if (raw == null || raw.isEmpty) {
      return const AppSettings();
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return AppSettings.fromJson(decoded);
      }
      if (decoded is Map) {
        return AppSettings.fromJson(Map<String, dynamic>.from(decoded));
      }
      return const AppSettings();
    } catch (_) {
      return const AppSettings();
    }
  }

  @override
  Future<void> saveSettings(AppSettings settings) async {
    final prefs = await _prefsProvider();
    await prefs.setString(_settingsKey, jsonEncode(settings.toJson()));
  }

  @override
  Future<List<RemoteMacro>> loadMacros() async {
    final prefs = await _prefsProvider();
    final raw = prefs.getString(_macrosKey);
    if (raw == null || raw.isEmpty) {
      return const <RemoteMacro>[];
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) {
        return const <RemoteMacro>[];
      }
      final macros = <RemoteMacro>[];
      for (final item in decoded) {
        if (item is Map<String, dynamic>) {
          macros.add(RemoteMacro.fromJson(item));
        } else if (item is Map) {
          macros.add(RemoteMacro.fromJson(Map<String, dynamic>.from(item)));
        }
      }
      return macros;
    } catch (_) {
      return const <RemoteMacro>[];
    }
  }

  @override
  Future<void> saveMacros(List<RemoteMacro> macros) async {
    final prefs = await _prefsProvider();
    final encoded = jsonEncode(
      macros.map((macro) => macro.toJson()).toList(growable: false),
    );
    await prefs.setString(_macrosKey, encoded);
  }
}
