import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:pulse_remote/core/constants/remote_buttons.dart';
import 'package:pulse_remote/core/constants/webos_endpoints.dart';
import 'package:pulse_remote/core/constants/webos_manifest.dart';
import 'package:pulse_remote/core/models/tv_models.dart';
import 'package:pulse_remote/core/protocol/pointer_socket.dart';
import 'package:pulse_remote/core/protocol/tv_client_interface.dart';

typedef TrustedCertLoader = Future<String?> Function(String deviceId);
typedef TrustedCertSaver = Future<void> Function(
  String deviceId,
  String sha256Hex,
);

class SsapException implements Exception {
  const SsapException(this.message, {this.code});

  final String message;
  final int? code;

  @override
  String toString() =>
      code == null ? 'SsapException: $message' : 'SsapException($code): $message';
}

class _CertPinMismatchException implements Exception {
  const _CertPinMismatchException(this.message);

  final String message;

  @override
  String toString() => message;
}

class SsapClient implements TvClientInterface {
  SsapClient({
    this.connectTimeout = const Duration(seconds: 6),
    this.requestTimeout = const Duration(seconds: 8),
    this.pairingTimeout = const Duration(seconds: 60),
    this.loadTrustedCertSha256,
    this.onTrustCert,
  });

  final Duration connectTimeout;
  final Duration requestTimeout;
  final Duration pairingTimeout;
  final TrustedCertLoader? loadTrustedCertSha256;
  final TrustedCertSaver? onTrustCert;

  final StreamController<TvState> _stateController =
      StreamController<TvState>.broadcast();

  TvState _state = const TvState();
  TvDevice? _device;
  WebSocket? _socket;
  HttpClient? _httpClient;
  StreamSubscription<dynamic>? _socketSubscription;
  PointerSocket? _pointerSocket;
  String? _activeCertFingerprint;
  bool _usedTls = false;
  bool _disposed = false;
  bool _manualDisconnect = false;
  int _nextRequestId = 1;
  void Function(ConnectionStatus status, String? message)? _statusCallback;

  final Map<String, Completer<Map<String, dynamic>>> _pendingRequests =
      <String, Completer<Map<String, dynamic>>>{};
  final Map<String, String> _subscriptionUris = <String, String>{};
  Completer<String?>? _registerCompleter;
  String? _existingClientKey;

  @override
  Stream<TvState> get stateStream => _stateController.stream;

  @override
  TvState get currentState => _state;

  @override
  Future<String?> connect({
    required TvDevice device,
    String? existingClientKey,
    void Function(ConnectionStatus status, String? message)? onStatus,
  }) async {
    if (_disposed) {
      throw const SsapException('Client has already been disposed.');
    }
    _manualDisconnect = true;
    _failPending(const SsapException('Reconnecting to TV.'));
    await _tearDownConnection();

    _manualDisconnect = false;
    _device = device;
    _statusCallback = onStatus;
    _existingClientKey = existingClientKey;
    _activeCertFingerprint = null;
    _emitState(
      TvState(
        status: ConnectionStatus.connecting,
        statusMessage: 'Connecting to ${device.name}...',
        tvName: device.name,
      ),
      notifyStatus: true,
    );

    final pinnedCert = await loadTrustedCertSha256?.call(device.id);
    String? observedCert;
    var connectedOverTls = false;

    try {
      if (device.useTls) {
        try {
          observedCert = await _openSsapSocket(
            host: device.ip,
            port: device.port,
            useTls: true,
            pinnedSha256: pinnedCert,
          );
          connectedOverTls = true;
        } on _CertPinMismatchException catch (e) {
          throw SsapException(e.message);
        } catch (tlsError) {
          final canFallbackToPlain = device.port == 3001 &&
              (pinnedCert == null || pinnedCert.isEmpty);
          if (!canFallbackToPlain) {
            throw SsapException(_formatConnectionError(device, tlsError));
          }
          _emitState(
            _state.copyWith(
              status: ConnectionStatus.connecting,
              statusMessage: 'Trying legacy connection on ${device.ip}:3000...',
            ),
            notifyStatus: true,
          );
          try {
            await _openSsapSocket(
              host: device.ip,
              port: 3000,
              useTls: false,
              pinnedSha256: null,
            );
            connectedOverTls = false;
          } catch (plainError) {
            throw SsapException(
              _formatConnectionError(device, tlsError, legacyError: plainError),
            );
          }
        }
      } else {
        try {
          await _openSsapSocket(
            host: device.ip,
            port: device.port,
            useTls: false,
            pinnedSha256: null,
          );
        } catch (error) {
          throw SsapException(_formatConnectionError(device, error));
        }
      }

      _usedTls = connectedOverTls;
      _activeCertFingerprint = observedCert ?? pinnedCert;

      final clientKey = await _register(existingClientKey: existingClientKey);

      if (connectedOverTls &&
          observedCert != null &&
          observedCert.isNotEmpty &&
          (pinnedCert == null || pinnedCert.isEmpty)) {
        await onTrustCert?.call(device.id, observedCert);
      }

      _emitState(
        _state.copyWith(
          status: ConnectionStatus.connected,
          statusMessage: 'Connected to ${device.name}',
          tvName: device.name,
          poweredOn: true,
        ),
        notifyStatus: true,
      );

      await _initPointerSocket();
      await _subscribeLiveEvents();
      await refreshCatalog();

      return clientKey;
    } catch (error) {
      await _tearDownConnection();
      final message = error is SsapException
          ? error.message
          : 'Failed to connect to ${device.name}.';
      _emitState(
        _state.copyWith(
          status: ConnectionStatus.error,
          statusMessage: message,
        ),
        notifyStatus: true,
      );
      if (error is SsapException) {
        rethrow;
      }
      throw SsapException(message);
    }
  }

  Future<String?> _openSsapSocket({
    required String host,
    required int port,
    required bool useTls,
    required String? pinnedSha256,
  }) async {
    String? observedSha256;
    _CertPinMismatchException? certError;
    final client = useTls
        ? _createScopedHttpClient(
            host: host,
            port: port,
            pinnedSha256: pinnedSha256,
            allowTofu: pinnedSha256 == null || pinnedSha256.isEmpty,
            onObservedCert: (String digest) {
              observedSha256 = digest;
            },
            onPinMismatch: (String message) {
              certError = _CertPinMismatchException(message);
            },
          )
        : (HttpClient()..connectionTimeout = connectTimeout);

    _httpClient = client;
    final scheme = useTls ? 'wss' : 'ws';
    final uri = Uri(scheme: scheme, host: host, port: port).toString();

    try {
      // Closed in _tearDownConnection() via _socket.
      // ignore: close_sinks
      final ws = await WebSocket.connect(
        uri,
        customClient: client,
      ).timeout(connectTimeout);
      ws.pingInterval = const Duration(seconds: 20);
      _socket = ws;
      _socketSubscription = ws.listen(
        _handleIncomingMessage,
        onError: _handleSocketError,
        onDone: _handleSocketDone,
        cancelOnError: true,
      );
      return observedSha256;
    } catch (error) {
      client.close(force: true);
      if (identical(_httpClient, client)) {
        _httpClient = null;
      }
      final mismatch = certError;
      if (mismatch != null) {
        throw mismatch;
      }
      rethrow;
    }
  }

  HttpClient _createScopedHttpClient({
    required String host,
    required int port,
    required String? pinnedSha256,
    required bool allowTofu,
    void Function(String digest)? onObservedCert,
    void Function(String message)? onPinMismatch,
  }) {
    final normalizedHost = host.trim().toLowerCase();
    final normalizedPin = pinnedSha256?.trim().toLowerCase();
    final client = HttpClient()..connectionTimeout = connectTimeout;

    client.badCertificateCallback =
        (X509Certificate cert, String reqHost, int reqPort) {
      final candidateHost = reqHost.trim().toLowerCase();
      if (candidateHost != normalizedHost || reqPort != port) {
        return false;
      }
      final digest = sha256.convert(cert.der).toString().toLowerCase();
      if (normalizedPin != null && normalizedPin.isNotEmpty) {
        final matches = _constantTimeEquals(digest, normalizedPin);
        if (!matches) {
          onPinMismatch?.call(
            'TV TLS certificate changed unexpectedly. Remove and re-pair this TV if it was reset or updated.',
          );
        }
        return matches;
      }
      if (!allowTofu) {
        return false;
      }
      onObservedCert?.call(digest);
      return true;
    };

    return client;
  }

  Future<String?> _register({String? existingClientKey}) async {
    final completer = Completer<String?>();
    _registerCompleter = completer;

    final frame = <String, dynamic>{
      'type': 'register',
      'id': 'register_0',
      'payload': WebOsManifest.buildRegistrationPayload(
        clientKey: existingClientKey,
      ),
    };
    _sendJson(frame);

    try {
      return await completer.future.timeout(
        pairingTimeout,
        onTimeout: () => throw const SsapException(
          'Pairing timed out. Please accept the prompt on your LG TV and try again.',
        ),
      );
    } finally {
      if (identical(_registerCompleter, completer)) {
        _registerCompleter = null;
      }
    }
  }

  Future<void> _initPointerSocket() async {
    final device = _device;
    if (device == null) {
      return;
    }
    _pointerSocket?.dispose();
    final pointerPort =
        _usedTls ? device.port : (device.port == 3001 ? 3000 : device.port);
    final pinnedCert = _activeCertFingerprint;
    final pointer = PointerSocket(
      connectTimeout: connectTimeout,
      httpClientFactory: _usedTls
          ? () => _createScopedHttpClient(
                host: device.ip,
                port: pointerPort,
                pinnedSha256: pinnedCert,
                allowTofu: false,
              )
          : null,
    );
    _pointerSocket = pointer;

    try {
      final path = await _fetchPointerSocketPath();
      if (path != null && path.isNotEmpty) {
        await pointer.connect(path, pathResolver: _fetchPointerSocketPath);
      }
    } catch (_) {
      // Pointer socket is lazily retried on first navigation/pointer action.
    }
  }

  Future<String?> _fetchPointerSocketPath() async {
    final payload = await _sendRequest(
      WebOsEndpoints.networkInputGetPointerSocket,
    );
    final raw = payload['socketPath'];
    return raw is String && raw.isNotEmpty ? raw : null;
  }

  Future<void> _subscribeLiveEvents() async {
    await Future.wait<void>(<Future<void>>[
      _trySubscribe(WebOsEndpoints.audioGetVolume),
      _trySubscribe(WebOsEndpoints.appGetForegroundAppInfo),
      _trySubscribe(WebOsEndpoints.tvPowerGetPowerState),
      _trySubscribe(WebOsEndpoints.audioGetSoundOutput),
      _trySubscribe(WebOsEndpoints.tvGetCurrentChannel),
    ]);
  }

  Future<void> _trySubscribe(String uri) async {
    if (_socket == null) {
      return;
    }
    final id = _nextId();
    _subscriptionUris[id] = uri;
    final completer = Completer<Map<String, dynamic>>();
    _pendingRequests[id] = completer;

    try {
      _sendJson(<String, dynamic>{
        'type': 'subscribe',
        'id': id,
        'uri': uri,
      });
      final payload = await completer.future.timeout(requestTimeout);
      _applySubscriptionPayload(uri, payload);
    } catch (_) {
      _subscriptionUris.remove(id);
    } finally {
      _pendingRequests.remove(id);
    }
  }

  void _handleIncomingMessage(dynamic rawMessage) {
    if (rawMessage is! String) {
      return;
    }
    final Map<String, dynamic> decoded;
    try {
      final json = jsonDecode(rawMessage);
      if (json is Map<String, dynamic>) {
        decoded = json;
      } else if (json is Map) {
        decoded = Map<String, dynamic>.from(json);
      } else {
        return;
      }
    } catch (_) {
      return;
    }

    final type = _asString(decoded['type']);
    final id = _asString(decoded['id']);
    final payloadRaw = decoded['payload'];
    final payload = payloadRaw is Map<String, dynamic>
        ? payloadRaw
        : (payloadRaw is Map
            ? Map<String, dynamic>.from(payloadRaw)
            : <String, dynamic>{});

    // A registered event can arrive without the request ID. Only consume it
    // during registration and never accept a mismatched request ID.
    if (id == 'register_0' ||
        (type == 'registered' &&
            decoded['id'] == null &&
            _registerCompleter != null)) {
      _handleRegisterMessage(type, payload, decoded['error']);
      return;
    }

    if (type == 'error') {
      final completer = id != null ? _pendingRequests.remove(id) : null;
      final errorText = _asString(decoded['error']) ?? 'TV rejected request.';
      completer?.completeError(SsapException(errorText));
      return;
    }

    if (type == 'response' && id != null) {
      final completer = _pendingRequests.remove(id);
      if (completer != null) {
        completer.complete(payload);
        return;
      }
      final subUri = _subscriptionUris[id];
      if (subUri != null) {
        _applySubscriptionPayload(subUri, payload);
      }
    }
  }

  void _handleRegisterMessage(
    String? type,
    Map<String, dynamic> payload,
    Object? error,
  ) {
    final completer = _registerCompleter;
    if (completer == null || completer.isCompleted) {
      return;
    }

    if (type == 'registered') {
      final receivedKey = payload['client-key'];
      final key = (receivedKey is String && receivedKey.isNotEmpty)
          ? receivedKey
          : _existingClientKey;
      completer.complete(key);
      return;
    }

    if (type == 'error') {
      final message = error is String && error.isNotEmpty
          ? error
          : 'Pairing rejected on the LG TV.';
      completer.completeError(SsapException(message));
      return;
    }

    if (type == 'response' && payload['pairingType'] == 'PROMPT') {
      _emitState(
        _state.copyWith(
          status: ConnectionStatus.awaitingPairing,
          statusMessage: 'Accept the pairing prompt on your LG TV screen.',
        ),
        notifyStatus: true,
      );
    }
  }

  void _applySubscriptionPayload(String uri, Map<String, dynamic> payload) {
    if (uri == WebOsEndpoints.audioGetVolume) {
      final nested = payload['volumeStatus'];
      final source = nested is Map
          ? Map<String, dynamic>.from(nested)
          : payload;
      final rawVolume = source['volume'] ?? payload['volume'];
      final rawMuted =
          source['muteStatus'] ?? payload['muteStatus'] ?? payload['muted'] ?? payload['mute'];
      final nextVolume =
          rawVolume is num ? rawVolume.toInt().clamp(0, 100) : _state.volume;
      final nextMuted = rawMuted is bool ? rawMuted : _state.muted;
      final rawOutput = source['soundOutput'] ?? payload['soundOutput'];
      final nextOutput = rawOutput is String
          ? WebOsEndpoints.soundOutputFromWebOs(rawOutput)
          : _state.soundOutput;
      _emitState(
        _state.copyWith(
          volume: nextVolume,
          muted: nextMuted,
          soundOutput:
              nextOutput == SoundOutput.unknown ? _state.soundOutput : nextOutput,
        ),
      );
      return;
    }

    if (uri == WebOsEndpoints.audioGetMute) {
      final rawMuted = payload['mute'] ?? payload['muted'];
      if (rawMuted is bool) {
        _emitState(_state.copyWith(muted: rawMuted));
      }
      return;
    }

    if (uri == WebOsEndpoints.appGetForegroundAppInfo) {
      final appId = payload['appId'];
      if (appId is String && appId.isNotEmpty) {
        _emitState(_state.copyWith(foregroundAppId: appId));
      }
      return;
    }

    if (uri == WebOsEndpoints.tvPowerGetPowerState) {
      final stateText = _asString(payload['state'])?.toLowerCase();
      if (stateText == null) {
        return;
      }
      if (stateText.contains('screen off')) {
        _emitState(_state.copyWith(poweredOn: true, screenOff: true));
      } else if (stateText.contains('standby') || stateText.contains('suspend')) {
        _emitState(
          _state.copyWith(
            poweredOn: false,
            screenOff: true,
            status: ConnectionStatus.sleeping,
            statusMessage: 'TV is in standby',
          ),
          notifyStatus: true,
        );
      } else if (stateText.contains('active')) {
        _emitState(
          _state.copyWith(
            poweredOn: true,
            screenOff: false,
            status: ConnectionStatus.connected,
          ),
        );
      }
      return;
    }

    if (uri == WebOsEndpoints.audioGetSoundOutput) {
      final rawOutput = payload['soundOutput'];
      if (rawOutput is String) {
        _emitState(
          _state.copyWith(
            soundOutput: WebOsEndpoints.soundOutputFromWebOs(rawOutput),
          ),
        );
      }
      return;
    }

    if (uri == WebOsEndpoints.tvGetCurrentChannel) {
      final channelName = _asString(payload['channelName']);
      final rawNumber = payload['channelNumber'];
      final channelNumber = rawNumber?.toString();
      if (channelName != null || channelNumber != null) {
        _emitState(
          _state.copyWith(
            currentChannelName: channelName ?? _state.currentChannelName,
            currentChannelNumber: channelNumber ?? _state.currentChannelNumber,
          ),
        );
      }
    }
  }

  void _handleSocketError(Object error) {
    _failPending(const SsapException('Connection to TV lost.'));
    unawaited(_tearDownConnection());
    if (!_manualDisconnect) {
      _emitState(
        _state.copyWith(
          status: ConnectionStatus.error,
          statusMessage: 'Connection to TV lost.',
        ),
        notifyStatus: true,
      );
    }
  }

  void _handleSocketDone() {
    _failPending(const SsapException('TV closed the connection.'));
    unawaited(_tearDownConnection());
    if (!_manualDisconnect && _state.status != ConnectionStatus.sleeping) {
      _emitState(
        _state.copyWith(
          status: ConnectionStatus.disconnected,
          statusMessage: 'Disconnected from TV',
        ),
        notifyStatus: true,
      );
    }
  }

  void _failPending(SsapException error) {
    final register = _registerCompleter;
    if (register != null && !register.isCompleted) {
      register.completeError(error);
    }
    final pending = _pendingRequests.values.toList(growable: false);
    _pendingRequests.clear();
    _subscriptionUris.clear();
    for (final completer in pending) {
      if (!completer.isCompleted) {
        completer.completeError(error);
      }
    }
  }

  String _nextId() => 'req_${_nextRequestId++}';

  void _sendJson(Map<String, dynamic> message) {
    final ws = _socket;
    if (ws == null || ws.readyState != WebSocket.open) {
      throw const SsapException('Not connected to TV.');
    }
    ws.add(jsonEncode(message));
  }

  Future<Map<String, dynamic>> _sendRequest(
    String uri, {
    Map<String, dynamic>? payload,
  }) async {
    final id = _nextId();
    final completer = Completer<Map<String, dynamic>>();
    _pendingRequests[id] = completer;

    try {
      final frame = <String, dynamic>{
        'type': 'request',
        'id': id,
        'uri': uri,
      };
      if (payload != null) {
        frame['payload'] = payload;
      }
      _sendJson(frame);
      return await completer.future.timeout(
        requestTimeout,
        onTimeout: () =>
            throw const SsapException('TV request timed out.'),
      );
    } finally {
      _pendingRequests.remove(id);
    }
  }

  @override
  Future<void> disconnect() async {
    _manualDisconnect = true;
    _failPending(const SsapException('Disconnected from TV.'));
    await _tearDownConnection();
    _emitState(
      _state.copyWith(
        status: ConnectionStatus.disconnected,
        statusMessage: 'Disconnected',
      ),
      notifyStatus: true,
    );
  }

  Future<void> _tearDownConnection() async {
    final pointer = _pointerSocket;
    _pointerSocket = null;
    await pointer?.disconnect();
    pointer?.dispose();

    final subCancel = _socketSubscription?.cancel();
    _socketSubscription = null;
    final ws = _socket;
    _socket = null;
    final client = _httpClient;
    _httpClient = null;

    await subCancel;
    if (ws != null) {
      try {
        await ws.close();
      } catch (_) {
        // Ignore close errors.
      }
    }
    client?.close(force: true);
  }

  @override
  Future<void> sendButton(TvButton button) async {
    _ensureConnected();
    final pointer = _pointerSocket;
    if (pointer != null) {
      final sent = await pointer.sendButton(webOsButtonName(button));
      if (sent) {
        return;
      }
    }

    switch (button) {
      case TvButton.volumeUp:
        await _sendRequest(WebOsEndpoints.audioVolumeUp);
      case TvButton.volumeDown:
        await _sendRequest(WebOsEndpoints.audioVolumeDown);
      case TvButton.mute:
        await setMute(!_state.muted);
      case TvButton.channelUp:
        await _sendRequest(WebOsEndpoints.tvChannelUp);
      case TvButton.channelDown:
        await _sendRequest(WebOsEndpoints.tvChannelDown);
      case TvButton.play:
        await _sendRequest(WebOsEndpoints.mediaPlay);
      case TvButton.pause:
        await _sendRequest(WebOsEndpoints.mediaPause);
      case TvButton.stop:
        await _sendRequest(WebOsEndpoints.mediaStop);
      case TvButton.rewind:
        await _sendRequest(WebOsEndpoints.mediaRewind);
      case TvButton.fastForward:
        await _sendRequest(WebOsEndpoints.mediaFastForward);
      default:
        throw const SsapException(
          'Pointer input socket is unavailable. Reconnect to use remote buttons.',
        );
    }
  }

  @override
  Future<void> movePointer(double dx, double dy, {bool dragging = false}) async {
    final pointer = _pointerSocket;
    if (pointer == null) {
      return;
    }
    await pointer.sendMove(dx, dy, dragging: dragging);
  }

  @override
  Future<void> clickPointer() async {
    _ensureConnected();
    final pointer = _pointerSocket;
    if (pointer == null) {
      return;
    }
    await pointer.sendClick();
  }

  @override
  Future<void> scrollPointer(double dx, double dy) async {
    final pointer = _pointerSocket;
    if (pointer == null) {
      return;
    }
    await pointer.sendScroll(dx, dy);
  }

  @override
  Future<void> insertText(String text, {bool replace = false}) async {
    _ensureConnected();
    await _sendRequest(
      WebOsEndpoints.imeInsertText,
      payload: <String, dynamic>{
        'text': text,
        'replace': replace ? 1 : 0,
      },
    );
  }

  @override
  Future<void> sendEnterKey() async {
    _ensureConnected();
    await _sendRequest(WebOsEndpoints.imeSendEnterKey);
  }

  @override
  Future<void> deleteCharacters({int count = 1}) async {
    _ensureConnected();
    await _sendRequest(
      WebOsEndpoints.imeDeleteCharacters,
      payload: <String, dynamic>{
        'count': count.clamp(1, 100),
      },
    );
  }

  @override
  Future<void> setVolume(int level) async {
    _ensureConnected();
    final clamped = level.clamp(0, 100);
    await _sendRequest(
      WebOsEndpoints.audioSetVolume,
      payload: <String, dynamic>{'volume': clamped},
    );
    _emitState(_state.copyWith(volume: clamped));
  }

  @override
  Future<void> setMute(bool muted) async {
    _ensureConnected();
    await _sendRequest(
      WebOsEndpoints.audioSetMute,
      payload: <String, dynamic>{'mute': muted},
    );
    _emitState(_state.copyWith(muted: muted));
  }

  @override
  Future<void> setSoundOutput(SoundOutput output) async {
    _ensureConnected();
    final wire = WebOsEndpoints.soundOutputToWebOs(output);
    if (wire == null) {
      throw ArgumentError.value(
        output,
        'output',
        'Cannot switch to unknown sound output.',
      );
    }
    await _sendRequest(
      WebOsEndpoints.audioChangeSoundOutput,
      payload: <String, dynamic>{'output': wire},
    );
    _emitState(_state.copyWith(soundOutput: output));
  }

  @override
  Future<void> launchApp(String appId) async {
    _ensureConnected();
    await _sendRequest(
      WebOsEndpoints.appLaunch,
      payload: <String, dynamic>{'id': appId},
    );
    _emitState(_state.copyWith(foregroundAppId: appId));
  }

  @override
  Future<void> switchInput(String inputId) async {
    _ensureConnected();
    await _sendRequest(
      WebOsEndpoints.tvSwitchInput,
      payload: <String, dynamic>{'inputId': inputId},
    );
  }

  @override
  Future<void> openChannel(String channelId) async {
    _ensureConnected();
    await _sendRequest(
      WebOsEndpoints.tvOpenChannel,
      payload: <String, dynamic>{'channelId': channelId},
    );
  }

  @override
  Future<void> turnOff() async {
    _ensureConnected();
    await _sendRequest(WebOsEndpoints.systemTurnOff);
    _emitState(
      _state.copyWith(
        poweredOn: false,
        screenOff: true,
        status: ConnectionStatus.sleeping,
        statusMessage: 'TV turned off',
      ),
      notifyStatus: true,
    );
  }

  @override
  Future<void> setScreenOff(bool off) async {
    _ensureConnected();
    final primaryUri = off
        ? WebOsEndpoints.tvPowerTurnOffScreen
        : WebOsEndpoints.tvPowerTurnOnScreen;
    final legacyUri = off
        ? WebOsEndpoints.tvPowerTurnOffScreenLegacy
        : WebOsEndpoints.tvPowerTurnOnScreenLegacy;

    try {
      await _sendRequest(
        primaryUri,
        payload: <String, dynamic>{'standbyMode': 'active'},
      );
    } on SsapException {
      await _sendRequest(
        legacyUri,
        payload: <String, dynamic>{'standbyMode': 'active'},
      );
    }
    _emitState(_state.copyWith(screenOff: off));
  }

  @override
  Future<void> createToast(String message) async {
    _ensureConnected();
    final trimmed = message.trim();
    if (trimmed.isEmpty) {
      return;
    }
    await _sendRequest(
      WebOsEndpoints.notificationsCreateToast,
      payload: <String, dynamic>{'message': trimmed},
    );
  }

  @override
  Future<void> refreshCatalog() async {
    if (_socket == null) {
      return;
    }
    final results = await Future.wait<Object?>(<Future<Object?>>[
      _fetchApps(),
      _fetchInputs(),
      _fetchChannels(),
      _fetchSoundOutput(),
      _fetchVolumeSnapshot(),
    ]);

    final apps = results[0] as List<TvAppInfo>?;
    final inputs = results[1] as List<TvInput>?;
    final channels = results[2] as List<TvChannel>?;
    final output = results[3] as SoundOutput?;

    _emitState(
      _state.copyWith(
        apps: apps ?? _state.apps,
        inputs: inputs ?? _state.inputs,
        channels: channels ?? _state.channels,
        soundOutput: output ?? _state.soundOutput,
      ),
    );
  }

  Future<List<TvAppInfo>?> _fetchApps() async {
    try {
      final payload = await _sendRequest(WebOsEndpoints.appListLaunchPoints);
      final rawList = payload['launchPoints'];
      if (rawList is! List) {
        return null;
      }
      final apps = <TvAppInfo>[];
      for (final item in rawList) {
        if (item is! Map) {
          continue;
        }
        final map = Map<String, dynamic>.from(item);
        final id = _asString(map['id']);
        final title = _asString(map['title']);
        if (id == null || id.isEmpty || title == null || title.isEmpty) {
          continue;
        }
        final icon = _asString(map['largeIcon']) ?? _asString(map['icon']);
        apps.add(
          TvAppInfo(
            id: id,
            title: title,
            iconUrl: (icon != null && icon.isNotEmpty) ? icon : null,
            systemApp: map['systemApp'] == true,
          ),
        );
      }
      return apps;
    } catch (_) {
      return null;
    }
  }

  Future<List<TvInput>?> _fetchInputs() async {
    try {
      final payload = await _sendRequest(WebOsEndpoints.tvGetExternalInputList);
      final rawList = payload['devices'];
      if (rawList is! List) {
        return null;
      }
      final inputs = <TvInput>[];
      for (final item in rawList) {
        if (item is! Map) {
          continue;
        }
        final map = Map<String, dynamic>.from(item);
        final id = _asString(map['id']);
        final label = _asString(map['label']) ?? id;
        if (id == null || id.isEmpty || label == null) {
          continue;
        }
        inputs.add(
          TvInput(
            id: id,
            label: label,
            appId: _asString(map['appId']),
            connected: map['connected'] == true,
            favorite: map['favorite'] == true,
          ),
        );
      }
      return inputs;
    } catch (_) {
      return null;
    }
  }

  Future<List<TvChannel>?> _fetchChannels() async {
    try {
      final payload = await _sendRequest(WebOsEndpoints.tvGetChannelList);
      final rawList = payload['channelList'];
      if (rawList is! List) {
        return null;
      }
      final channels = <TvChannel>[];
      for (final item in rawList) {
        if (item is! Map) {
          continue;
        }
        final map = Map<String, dynamic>.from(item);
        final id = _asString(map['channelId']);
        final rawNumber = map['channelNumber'];
        final number = rawNumber?.toString();
        final name = _asString(map['channelName']);
        if (id == null || id.isEmpty) {
          continue;
        }
        channels.add(
          TvChannel(
            id: id,
            number: number ?? '',
            name: name ?? 'Channel ${number ?? id}',
            type: _asString(map['channelType']),
          ),
        );
      }
      return channels;
    } catch (_) {
      return null;
    }
  }

  Future<SoundOutput?> _fetchSoundOutput() async {
    try {
      final payload = await _sendRequest(WebOsEndpoints.audioGetSoundOutput);
      final raw = _asString(payload['soundOutput']);
      return raw == null ? null : WebOsEndpoints.soundOutputFromWebOs(raw);
    } catch (_) {
      return null;
    }
  }

  Future<void> _fetchVolumeSnapshot() async {
    try {
      final payload = await _sendRequest(WebOsEndpoints.audioGetVolume);
      _applySubscriptionPayload(WebOsEndpoints.audioGetVolume, payload);
    } catch (_) {
      // Non-fatal during catalog refresh.
    }
  }

  void _ensureConnected() {
    final ws = _socket;
    if (ws == null || ws.readyState != WebSocket.open) {
      throw const SsapException('Not connected to TV.');
    }
  }

  void _emitState(TvState next, {bool notifyStatus = false}) {
    _state = next;
    if (!_disposed && !_stateController.isClosed) {
      _stateController.add(next);
    }
    if (notifyStatus) {
      _statusCallback?.call(next.status, next.statusMessage);
    }
  }

  String _formatConnectionError(
    TvDevice device,
    Object error, {
    Object? legacyError,
  }) {
    if (_noRoute(error) && (legacyError == null || _noRoute(legacyError))) {
      return 'Cannot reach ${device.ip}. Check the TV is on and its IP is current. '
          'Use the same home network and avoid guest Wi-Fi or device isolation.';
    }
    final attempts = [
      '${device.port} ${_failureReason(error)}',
      if (legacyError != null) '3000 ${_failureReason(legacyError)}',
    ];
    return "${device.ip} • ${attempts.join(', ')}. "
        'Check Wi-Fi, TV IP and LG Connect Apps.';
  }

  bool _noRoute(Object error) =>
      error is SocketException &&
      const {101, 113, 51, 65}.contains(error.osError?.errorCode);

  String _failureReason(Object error) {
    if (error is TimeoutException) return 'timed out';
    if (error is HandshakeException) return 'TLS failed';
    if (error is WebSocketException) return 'WebSocket rejected';
    if (error is! SocketException) return 'failed';
    // Android (Linux) and iOS (Darwin) use different socket error numbers.
    return switch (error.osError?.errorCode) {
      111 || 61 => 'refused',
      110 || 60 => 'timed out',
      1 || 13 => 'access denied',
      _ => 'unreachable',
    };
  }

  static String? _asString(Object? value) => value is String ? value : null;

  static bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) {
      return false;
    }
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }

  @override
  void dispose() {
    _disposed = true;
    _manualDisconnect = true;
    _statusCallback = null;
    _failPending(const SsapException('Client disposed.'));
    unawaited(_tearDownConnection());
    unawaited(_stateController.close());
  }
}
