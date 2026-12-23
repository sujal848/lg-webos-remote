import 'package:flutter/foundation.dart';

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
  up,
  down,
  left,
  right,
  enter,
  back,
  home,
  menu,
  exit,
  info,
  guide,
  qMenu,
  list,
  red,
  green,
  yellow,
  blue,
  cc,
  ad,
  volumeUp,
  volumeDown,
  mute,
  channelUp,
  channelDown,
  play,
  pause,
  stop,
  rewind,
  fastForward,
  num0,
  num1,
  num2,
  num3,
  num4,
  num5,
  num6,
  num7,
  num8,
  num9,
  dash,
}

enum SoundOutput {
  tvSpeaker,
  optical,
  externalArc,
  btSoundbar,
  headphone,
  lineOut,
  unknown,
}

enum AccentPreset {
  cyan,
  emerald,
  amber,
  violet,
}

enum MacroStepType {
  launchApp,
  switchInput,
  setVolume,
  setMute,
  sendButton,
  screenOff,
  toast,
  delayMs,
}

T _enumFromName<T extends Enum>(List<T> values, Object? raw, T fallback) {
  if (raw is String) {
    for (final value in values) {
      if (value.name == raw) {
        return value;
      }
    }
  }
  return fallback;
}

List<String> _stringListFromJson(Object? raw) {
  if (raw is List) {
    return List<String>.unmodifiable(raw.whereType<String>());
  }
  return const <String>[];
}

@immutable
class TvDevice {
  const TvDevice({
    required this.id,
    required this.name,
    required this.ip,
    this.macAddress,
    this.useTls = true,
    this.port = 3001,
    this.isDemo = false,
    required this.lastConnected,
  });

  final String id;
  final String name;
  final String ip;
  final String? macAddress;
  final bool useTls;
  final int port;
  final bool isDemo;
  final DateTime lastConnected;

  TvDevice copyWith({
    String? id,
    String? name,
    String? ip,
    String? macAddress,
    bool clearMacAddress = false,
    bool? useTls,
    int? port,
    bool? isDemo,
    DateTime? lastConnected,
  }) {
    return TvDevice(
      id: id ?? this.id,
      name: name ?? this.name,
      ip: ip ?? this.ip,
      macAddress: clearMacAddress ? null : (macAddress ?? this.macAddress),
      useTls: useTls ?? this.useTls,
      port: port ?? this.port,
      isDemo: isDemo ?? this.isDemo,
      lastConnected: lastConnected ?? this.lastConnected,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'name': name,
      'ip': ip,
      'macAddress': macAddress,
      'useTls': useTls,
      'port': port,
      'isDemo': isDemo,
      'lastConnected': lastConnected.toUtc().toIso8601String(),
    };
  }

  factory TvDevice.fromJson(Map<String, dynamic> json) {
    final useTls = json['useTls'] is bool ? json['useTls'] as bool : true;
    final rawPort = json['port'];
    final port = rawPort is num ? rawPort.toInt() : (useTls ? 3001 : 3000);
    final rawLastConnected = json['lastConnected'];
    final lastConnected = rawLastConnected is String
        ? (DateTime.tryParse(rawLastConnected)?.toUtc() ??
            DateTime.fromMillisecondsSinceEpoch(0, isUtc: true))
        : DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

    return TvDevice(
      id: (json['id'] as String?) ?? '',
      name: (json['name'] as String?) ?? 'LG webOS TV',
      ip: (json['ip'] as String?) ?? '',
      macAddress: json['macAddress'] as String?,
      useTls: useTls,
      port: port,
      isDemo: json['isDemo'] is bool ? json['isDemo'] as bool : false,
      lastConnected: lastConnected,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is TvDevice &&
            other.id == id &&
            other.name == name &&
            other.ip == ip &&
            other.macAddress == macAddress &&
            other.useTls == useTls &&
            other.port == port &&
            other.isDemo == isDemo &&
            other.lastConnected == lastConnected;
  }

  @override
  int get hashCode => Object.hash(
        id,
        name,
        ip,
        macAddress,
        useTls,
        port,
        isDemo,
        lastConnected,
      );
}

@immutable
class TvAppInfo {
  const TvAppInfo({
    required this.id,
    required this.title,
    this.iconUrl,
    this.systemApp = false,
  });

  final String id;
  final String title;
  final String? iconUrl;
  final bool systemApp;

  TvAppInfo copyWith({
    String? id,
    String? title,
    String? iconUrl,
    bool clearIconUrl = false,
    bool? systemApp,
  }) {
    return TvAppInfo(
      id: id ?? this.id,
      title: title ?? this.title,
      iconUrl: clearIconUrl ? null : (iconUrl ?? this.iconUrl),
      systemApp: systemApp ?? this.systemApp,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'title': title,
      'iconUrl': iconUrl,
      'systemApp': systemApp,
    };
  }

  factory TvAppInfo.fromJson(Map<String, dynamic> json) {
    return TvAppInfo(
      id: (json['id'] as String?) ?? '',
      title: (json['title'] as String?) ?? '',
      iconUrl: json['iconUrl'] as String?,
      systemApp: json['systemApp'] is bool ? json['systemApp'] as bool : false,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is TvAppInfo &&
            other.id == id &&
            other.title == title &&
            other.iconUrl == iconUrl &&
            other.systemApp == systemApp;
  }

  @override
  int get hashCode => Object.hash(id, title, iconUrl, systemApp);
}

@immutable
class TvInput {
  const TvInput({
    required this.id,
    required this.label,
    this.appId,
    this.connected = false,
    this.favorite = false,
  });

  final String id;
  final String label;
  final String? appId;
  final bool connected;
  final bool favorite;

  TvInput copyWith({
    String? id,
    String? label,
    String? appId,
    bool clearAppId = false,
    bool? connected,
    bool? favorite,
  }) {
    return TvInput(
      id: id ?? this.id,
      label: label ?? this.label,
      appId: clearAppId ? null : (appId ?? this.appId),
      connected: connected ?? this.connected,
      favorite: favorite ?? this.favorite,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'label': label,
      'appId': appId,
      'connected': connected,
      'favorite': favorite,
    };
  }

  factory TvInput.fromJson(Map<String, dynamic> json) {
    return TvInput(
      id: (json['id'] as String?) ?? '',
      label: (json['label'] as String?) ?? '',
      appId: json['appId'] as String?,
      connected: json['connected'] is bool ? json['connected'] as bool : false,
      favorite: json['favorite'] is bool ? json['favorite'] as bool : false,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is TvInput &&
            other.id == id &&
            other.label == label &&
            other.appId == appId &&
            other.connected == connected &&
            other.favorite == favorite;
  }

  @override
  int get hashCode => Object.hash(id, label, appId, connected, favorite);
}

@immutable
class TvChannel {
  const TvChannel({
    required this.id,
    required this.number,
    required this.name,
    this.type,
  });

  final String id;
  final String number;
  final String name;
  final String? type;

  TvChannel copyWith({
    String? id,
    String? number,
    String? name,
    String? type,
    bool clearType = false,
  }) {
    return TvChannel(
      id: id ?? this.id,
      number: number ?? this.number,
      name: name ?? this.name,
      type: clearType ? null : (type ?? this.type),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'number': number,
      'name': name,
      'type': type,
    };
  }

  factory TvChannel.fromJson(Map<String, dynamic> json) {
    return TvChannel(
      id: (json['id'] as String?) ?? '',
      number: (json['number'] as String?) ?? '',
      name: (json['name'] as String?) ?? '',
      type: json['type'] as String?,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is TvChannel &&
            other.id == id &&
            other.number == number &&
            other.name == name &&
            other.type == type;
  }

  @override
  int get hashCode => Object.hash(id, number, name, type);
}

@immutable
class TvState {
  const TvState({
    this.status = ConnectionStatus.disconnected,
    this.statusMessage,
    this.tvName,
    this.poweredOn = true,
    this.screenOff = false,
    this.volume = 0,
    this.muted = false,
    this.foregroundAppId,
    this.currentChannelName,
    this.currentChannelNumber,
    this.soundOutput = SoundOutput.unknown,
    this.apps = const <TvAppInfo>[],
    this.inputs = const <TvInput>[],
    this.channels = const <TvChannel>[],
  });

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

  TvState copyWith({
    ConnectionStatus? status,
    String? statusMessage,
    bool clearStatusMessage = false,
    String? tvName,
    bool clearTvName = false,
    bool? poweredOn,
    bool? screenOff,
    int? volume,
    bool? muted,
    String? foregroundAppId,
    bool clearForegroundAppId = false,
    String? currentChannelName,
    String? currentChannelNumber,
    bool clearCurrentChannel = false,
    SoundOutput? soundOutput,
    List<TvAppInfo>? apps,
    List<TvInput>? inputs,
    List<TvChannel>? channels,
  }) {
    return TvState(
      status: status ?? this.status,
      statusMessage:
          clearStatusMessage ? null : (statusMessage ?? this.statusMessage),
      tvName: clearTvName ? null : (tvName ?? this.tvName),
      poweredOn: poweredOn ?? this.poweredOn,
      screenOff: screenOff ?? this.screenOff,
      volume: volume ?? this.volume,
      muted: muted ?? this.muted,
      foregroundAppId: clearForegroundAppId
          ? null
          : (foregroundAppId ?? this.foregroundAppId),
      currentChannelName: clearCurrentChannel
          ? null
          : (currentChannelName ?? this.currentChannelName),
      currentChannelNumber: clearCurrentChannel
          ? null
          : (currentChannelNumber ?? this.currentChannelNumber),
      soundOutput: soundOutput ?? this.soundOutput,
      apps: apps != null ? List<TvAppInfo>.unmodifiable(apps) : this.apps,
      inputs:
          inputs != null ? List<TvInput>.unmodifiable(inputs) : this.inputs,
      channels: channels != null
          ? List<TvChannel>.unmodifiable(channels)
          : this.channels,
    );
  }
}

@immutable
class MacroStep {
  const MacroStep({
    required this.type,
    required this.value,
  });

  final MacroStepType type;
  final String value;

  MacroStep copyWith({
    MacroStepType? type,
    String? value,
  }) {
    return MacroStep(
      type: type ?? this.type,
      value: value ?? this.value,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'type': type.name,
      'value': value,
    };
  }

  factory MacroStep.fromJson(Map<String, dynamic> json) {
    return MacroStep(
      type: _enumFromName(
        MacroStepType.values,
        json['type'],
        MacroStepType.delayMs,
      ),
      value: (json['value'] as String?) ?? '',
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is MacroStep && other.type == type && other.value == value;
  }

  @override
  int get hashCode => Object.hash(type, value);
}

@immutable
class RemoteMacro {
  const RemoteMacro({
    required this.id,
    required this.name,
    required this.iconName,
    required this.steps,
  });

  final String id;
  final String name;
  final String iconName;
  final List<MacroStep> steps;

  RemoteMacro copyWith({
    String? id,
    String? name,
    String? iconName,
    List<MacroStep>? steps,
  }) {
    return RemoteMacro(
      id: id ?? this.id,
      name: name ?? this.name,
      iconName: iconName ?? this.iconName,
      steps:
          steps != null ? List<MacroStep>.unmodifiable(steps) : this.steps,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'name': name,
      'iconName': iconName,
      'steps': steps.map((step) => step.toJson()).toList(growable: false),
    };
  }

  factory RemoteMacro.fromJson(Map<String, dynamic> json) {
    final rawSteps = json['steps'];
    final parsedSteps = <MacroStep>[];
    if (rawSteps is List) {
      for (final item in rawSteps) {
        if (item is Map<String, dynamic>) {
          parsedSteps.add(MacroStep.fromJson(item));
        } else if (item is Map) {
          parsedSteps.add(
            MacroStep.fromJson(Map<String, dynamic>.from(item)),
          );
        }
      }
    }
    return RemoteMacro(
      id: (json['id'] as String?) ?? '',
      name: (json['name'] as String?) ?? 'Macro',
      iconName: (json['iconName'] as String?) ?? 'bolt',
      steps: List<MacroStep>.unmodifiable(parsedSteps),
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is RemoteMacro &&
            other.id == id &&
            other.name == name &&
            other.iconName == iconName &&
            listEquals(other.steps, steps);
  }

  @override
  int get hashCode => Object.hash(
        id,
        name,
        iconName,
        Object.hashAll(steps),
      );
}

@immutable
class AppSettings {
  const AppSettings({
    this.pointerSensitivity = 1.4,
    this.hapticsEnabled = true,
    this.hardwareVolumeEnabled = true,
    this.autoReconnect = true,
    this.demoMode = false,
    this.accentPreset = AccentPreset.cyan,
    this.favoriteAppIds = const <String>[],
    this.pinHash,
  });

  static const double minPointerSensitivity = 0.5;
  static const double maxPointerSensitivity = 3.0;

  final double pointerSensitivity;
  final bool hapticsEnabled;
  final bool hardwareVolumeEnabled;
  final bool autoReconnect;
  final bool demoMode;
  final AccentPreset accentPreset;
  final List<String> favoriteAppIds;
  final String? pinHash;

  AppSettings copyWith({
    double? pointerSensitivity,
    bool? hapticsEnabled,
    bool? hardwareVolumeEnabled,
    bool? autoReconnect,
    bool? demoMode,
    AccentPreset? accentPreset,
    List<String>? favoriteAppIds,
    String? pinHash,
    bool clearPinHash = false,
  }) {
    return AppSettings(
      pointerSensitivity: (pointerSensitivity ?? this.pointerSensitivity)
          .clamp(minPointerSensitivity, maxPointerSensitivity)
          .toDouble(),
      hapticsEnabled: hapticsEnabled ?? this.hapticsEnabled,
      hardwareVolumeEnabled:
          hardwareVolumeEnabled ?? this.hardwareVolumeEnabled,
      autoReconnect: autoReconnect ?? this.autoReconnect,
      demoMode: demoMode ?? this.demoMode,
      accentPreset: accentPreset ?? this.accentPreset,
      favoriteAppIds: favoriteAppIds != null
          ? List<String>.unmodifiable(favoriteAppIds)
          : this.favoriteAppIds,
      pinHash: clearPinHash ? null : (pinHash ?? this.pinHash),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'pointerSensitivity': pointerSensitivity,
      'hapticsEnabled': hapticsEnabled,
      'hardwareVolumeEnabled': hardwareVolumeEnabled,
      'autoReconnect': autoReconnect,
      'demoMode': demoMode,
      'accentPreset': accentPreset.name,
      'favoriteAppIds': favoriteAppIds,
      'pinHash': pinHash,
    };
  }

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    final rawSens = json['pointerSensitivity'];
    final sensitivity = (rawSens is num ? rawSens.toDouble() : 1.4)
        .clamp(minPointerSensitivity, maxPointerSensitivity)
        .toDouble();

    return AppSettings(
      pointerSensitivity: sensitivity,
      hapticsEnabled:
          json['hapticsEnabled'] is bool ? json['hapticsEnabled'] as bool : true,
      hardwareVolumeEnabled: json['hardwareVolumeEnabled'] is bool
          ? json['hardwareVolumeEnabled'] as bool
          : true,
      autoReconnect:
          json['autoReconnect'] is bool ? json['autoReconnect'] as bool : true,
      demoMode: json['demoMode'] is bool ? json['demoMode'] as bool : false,
      accentPreset: _enumFromName(
        AccentPreset.values,
        json['accentPreset'],
        AccentPreset.cyan,
      ),
      favoriteAppIds: _stringListFromJson(json['favoriteAppIds']),
      pinHash: json['pinHash'] as String?,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is AppSettings &&
            other.pointerSensitivity == pointerSensitivity &&
            other.hapticsEnabled == hapticsEnabled &&
            other.hardwareVolumeEnabled == hardwareVolumeEnabled &&
            other.autoReconnect == autoReconnect &&
            other.demoMode == demoMode &&
            other.accentPreset == accentPreset &&
            listEquals(other.favoriteAppIds, favoriteAppIds) &&
            other.pinHash == pinHash;
  }

  @override
  int get hashCode => Object.hash(
        pointerSensitivity,
        hapticsEnabled,
        hardwareVolumeEnabled,
        autoReconnect,
        demoMode,
        accentPreset,
        Object.hashAll(favoriteAppIds),
        pinHash,
      );
}
