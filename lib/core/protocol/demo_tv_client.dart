import 'dart:async';

import 'package:pulse_remote/core/constants/remote_buttons.dart';
import 'package:pulse_remote/core/models/tv_models.dart';
import 'package:pulse_remote/core/protocol/tv_client_interface.dart';

class DemoTvClient implements TvClientInterface {
  DemoTvClient({
    this.simulatedLatency = Duration.zero,
  });

  final Duration simulatedLatency;
  final StreamController<TvState> _stateController =
      StreamController<TvState>.broadcast();

  static const String demoClientKey = 'demo-client-key';

  static const List<TvAppInfo> defaultApps = <TvAppInfo>[
    TvAppInfo(id: 'netflix', title: 'Netflix'),
    TvAppInfo(id: 'youtube.leanback.v4', title: 'YouTube'),
    TvAppInfo(id: 'amazon', title: 'Prime Video'),
    TvAppInfo(id: 'in.startv.hotstar', title: 'Disney+ Hotstar'),
    TvAppInfo(id: 'spotify-beehive', title: 'Spotify'),
    TvAppInfo(id: 'com.webos.app.browser', title: 'Web Browser'),
    TvAppInfo(
      id: 'com.webos.app.livetv',
      title: 'Live TV',
      systemApp: true,
    ),
    TvAppInfo(
      id: 'com.webos.app.settings',
      title: 'Settings',
      systemApp: true,
    ),
  ];

  static const List<TvInput> defaultInputs = <TvInput>[
    TvInput(
      id: 'HDMI_1',
      label: 'HDMI 1 · Set-Top Box',
      appId: 'com.webos.app.hdmi1',
      connected: true,
      favorite: true,
    ),
    TvInput(
      id: 'HDMI_2',
      label: 'HDMI 2 · Console',
      appId: 'com.webos.app.hdmi2',
      connected: true,
    ),
    TvInput(
      id: 'HDMI_3',
      label: 'HDMI 3',
      appId: 'com.webos.app.hdmi3',
      connected: false,
    ),
  ];

  static const List<TvChannel> defaultChannels = <TvChannel>[
    TvChannel(id: 'ch_101', number: '101', name: 'News 24 HD', type: 'HDTV'),
    TvChannel(id: 'ch_102', number: '102', name: 'Cinema Plus', type: 'HDTV'),
    TvChannel(id: 'ch_104', number: '104', name: 'Discovery Earth', type: 'HDTV'),
    TvChannel(id: 'ch_108', number: '108', name: 'Sports Max HD', type: 'HDTV'),
    TvChannel(id: 'ch_112', number: '112', name: 'Music Hits', type: 'DTV'),
    TvChannel(id: 'ch_120', number: '120', name: 'Kids World', type: 'DTV'),
  ];

  TvState _state = const TvState();
  bool _disposed = false;
  int _channelIndex = 0;

  double _pointerX = 960;
  double _pointerY = 540;
  double _scrollDeltaX = 0;
  double _scrollDeltaY = 0;
  int _clickCount = 0;
  String _textBuffer = '';
  String? _lastToast;
  TvButton? _lastButton;

  double get pointerX => _pointerX;
  double get pointerY => _pointerY;
  double get scrollDeltaX => _scrollDeltaX;
  double get scrollDeltaY => _scrollDeltaY;
  int get clickCount => _clickCount;
  String get textBuffer => _textBuffer;
  String? get lastToast => _lastToast;
  TvButton? get lastButton => _lastButton;

  @override
  Stream<TvState> get stateStream => _stateController.stream;

  @override
  TvState get currentState => _state;

  Future<void> _delay() async {
    if (simulatedLatency > Duration.zero) {
      await Future<void>.delayed(simulatedLatency);
    }
  }

  void _emit(
    TvState next, {
    void Function(ConnectionStatus status, String? message)? onStatus,
  }) {
    _state = next;
    if (!_disposed && !_stateController.isClosed) {
      _stateController.add(next);
    }
    onStatus?.call(next.status, next.statusMessage);
  }

  @override
  Future<String?> connect({
    required TvDevice device,
    String? existingClientKey,
    void Function(ConnectionStatus status, String? message)? onStatus,
  }) async {
    _emit(
      _state.copyWith(
        status: ConnectionStatus.connecting,
        statusMessage: 'Connecting to ${device.name}...',
        tvName: device.name,
      ),
      onStatus: onStatus,
    );
    await _delay();

    final initialChannel = defaultChannels[_channelIndex];
    _emit(
      TvState(
        status: ConnectionStatus.connected,
        statusMessage: 'Demo TV connected (LG 32" webOS)',
        tvName: device.name,
        poweredOn: true,
        screenOff: false,
        volume: 18,
        muted: false,
        foregroundAppId: 'netflix',
        currentChannelName: initialChannel.name,
        currentChannelNumber: initialChannel.number,
        soundOutput: SoundOutput.tvSpeaker,
        apps: defaultApps,
        inputs: defaultInputs,
        channels: defaultChannels,
      ),
      onStatus: onStatus,
    );
    return existingClientKey ?? demoClientKey;
  }

  @override
  Future<void> disconnect() async {
    _emit(
      _state.copyWith(
        status: ConnectionStatus.disconnected,
        statusMessage: 'Demo TV disconnected',
      ),
    );
  }

  @override
  Future<void> sendButton(TvButton button) async {
    await _delay();
    _lastButton = button;
    switch (button) {
      case TvButton.volumeUp:
        await setVolume(_state.volume + 1);
      case TvButton.volumeDown:
        await setVolume(_state.volume - 1);
      case TvButton.mute:
        await setMute(!_state.muted);
      case TvButton.channelUp:
        _channelIndex = (_channelIndex + 1) % defaultChannels.length;
        await openChannel(defaultChannels[_channelIndex].id);
      case TvButton.channelDown:
        _channelIndex =
            (_channelIndex - 1 + defaultChannels.length) % defaultChannels.length;
        await openChannel(defaultChannels[_channelIndex].id);
      case TvButton.home:
        _emit(
          _state.copyWith(
            screenOff: false,
            foregroundAppId: 'com.webos.app.home',
            statusMessage: 'Home opened',
          ),
        );
      default:
        _emit(
          _state.copyWith(
            screenOff: false,
            statusMessage: 'Sent ${webOsButtonName(button)}',
          ),
        );
    }
  }

  @override
  Future<void> movePointer(double dx, double dy, {bool dragging = false}) async {
    _pointerX = (_pointerX + dx).clamp(0, 1920).toDouble();
    _pointerY = (_pointerY + dy).clamp(0, 1080).toDouble();
  }

  @override
  Future<void> clickPointer() async {
    _clickCount++;
    _emit(
      _state.copyWith(
        screenOff: false,
        statusMessage:
            'Pointer click (${_pointerX.round()}, ${_pointerY.round()})',
      ),
    );
  }

  @override
  Future<void> scrollPointer(double dx, double dy) async {
    _scrollDeltaX = dx;
    _scrollDeltaY = dy;
  }

  @override
  Future<void> insertText(String text, {bool replace = false}) async {
    await _delay();
    _textBuffer = replace ? text : '$_textBuffer$text';
    _emit(
      _state.copyWith(
        statusMessage: 'Text sent: "$_textBuffer"',
      ),
    );
  }

  @override
  Future<void> sendEnterKey() async {
    await _delay();
    _emit(
      _state.copyWith(
        statusMessage: 'Submitted "${_textBuffer.trim()}"',
      ),
    );
  }

  @override
  Future<void> deleteCharacters({int count = 1}) async {
    await _delay();
    final runes = _textBuffer.runes.toList(growable: false);
    final safeCount = count.clamp(0, runes.length);
    _textBuffer = String.fromCharCodes(runes.take(runes.length - safeCount));
    _emit(
      _state.copyWith(
        statusMessage: 'Text updated: "$_textBuffer"',
      ),
    );
  }

  @override
  Future<void> setVolume(int level) async {
    await _delay();
    final clamped = level.clamp(0, 100);
    _emit(
      _state.copyWith(
        volume: clamped,
        muted: clamped > _state.volume ? false : _state.muted,
        statusMessage: 'Volume $clamped',
      ),
    );
  }

  @override
  Future<void> setMute(bool muted) async {
    await _delay();
    _emit(
      _state.copyWith(
        muted: muted,
        statusMessage: muted ? 'Muted' : 'Unmuted',
      ),
    );
  }

  @override
  Future<void> setSoundOutput(SoundOutput output) async {
    await _delay();
    _emit(
      _state.copyWith(
        soundOutput: output,
        statusMessage: 'Audio out: ${output.name}',
      ),
    );
  }

  @override
  Future<void> launchApp(String appId) async {
    await _delay();
    final match = _state.apps.where((app) => app.id == appId);
    final label = match.isNotEmpty ? match.first.title : appId;
    _emit(
      _state.copyWith(
        poweredOn: true,
        screenOff: false,
        foregroundAppId: appId,
        statusMessage: 'Launched $label',
      ),
    );
  }

  @override
  Future<void> switchInput(String inputId) async {
    await _delay();
    final match = _state.inputs.where((input) => input.id == inputId);
    final label = match.isNotEmpty ? match.first.label : inputId;
    final appId = match.isNotEmpty ? match.first.appId : null;
    _emit(
      _state.copyWith(
        poweredOn: true,
        screenOff: false,
        foregroundAppId: appId ?? _state.foregroundAppId,
        statusMessage: 'Switched to $label',
      ),
    );
  }

  @override
  Future<void> openChannel(String channelId) async {
    await _delay();
    final idx = defaultChannels.indexWhere((ch) => ch.id == channelId);
    final channel = idx >= 0
        ? defaultChannels[idx]
        : TvChannel(id: channelId, number: channelId, name: 'Channel $channelId');
    if (idx >= 0) {
      _channelIndex = idx;
    }
    _emit(
      _state.copyWith(
        poweredOn: true,
        screenOff: false,
        foregroundAppId: 'com.webos.app.livetv',
        currentChannelName: channel.name,
        currentChannelNumber: channel.number,
        statusMessage: 'Ch ${channel.number} · ${channel.name}',
      ),
    );
  }

  @override
  Future<void> turnOff() async {
    await _delay();
    _emit(
      _state.copyWith(
        poweredOn: false,
        screenOff: true,
        status: ConnectionStatus.sleeping,
        statusMessage: 'Demo TV is sleeping',
      ),
    );
  }

  @override
  Future<void> setScreenOff(bool off) async {
    await _delay();
    _emit(
      _state.copyWith(
        screenOff: off,
        statusMessage: off ? 'Screen off (Audio-only mode)' : 'Screen turned on',
      ),
    );
  }

  @override
  Future<void> createToast(String message) async {
    await _delay();
    _lastToast = message.trim();
    _emit(
      _state.copyWith(
        statusMessage: 'TV Toast: "${_lastToast ?? ''}"',
      ),
    );
  }

  @override
  Future<void> refreshCatalog() async {
    await _delay();
    _emit(
      _state.copyWith(
        apps: defaultApps,
        inputs: defaultInputs,
        channels: defaultChannels,
      ),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_stateController.close());
  }
}
