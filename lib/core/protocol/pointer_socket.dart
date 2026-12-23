import 'dart:async';
import 'dart:io';

typedef PointerSocketPathResolver = Future<String?> Function();
typedef PointerHttpClientFactory = HttpClient Function();

class PointerSocket {
  PointerSocket({
    this.connectTimeout = const Duration(seconds: 5),
    this.httpClientFactory,
  });

  final Duration connectTimeout;
  final PointerHttpClientFactory? httpClientFactory;

  WebSocket? _socket;
  HttpClient? _httpClient;
  StreamSubscription<dynamic>? _subscription;
  PointerSocketPathResolver? _pathResolver;
  Future<void>? _connectingFuture;
  bool _disposed = false;
  bool _manuallyClosed = false;

  bool get isConnected =>
      _socket != null && _socket!.readyState == WebSocket.open;

  static int _sanitizeDelta(double value) {
    if (!value.isFinite) {
      return 0;
    }
    return value.round();
  }

  static String formatMove(double dx, double dy, {bool dragging = false}) {
    final ix = _sanitizeDelta(dx);
    final iy = _sanitizeDelta(dy);
    final down = dragging ? 1 : 0;
    return 'type:move\ndx:$ix\ndy:$iy\ndown:$down\n\n';
  }

  static String formatClick() {
    return 'type:click\n\n';
  }

  static String formatScroll(double dx, double dy) {
    final ix = _sanitizeDelta(dx);
    final iy = _sanitizeDelta(dy);
    return 'type:scroll\ndx:$ix\ndy:$iy\n\n';
  }

  static String formatButton(String buttonName) {
    final sanitized =
        buttonName.replaceAll('\r', '').replaceAll('\n', '').trim();
    if (sanitized.isEmpty) {
      throw ArgumentError.value(
        buttonName,
        'buttonName',
        'Button name must not be empty.',
      );
    }
    return 'type:button\nname:$sanitized\n\n';
  }

  Future<void> connect(
    String socketPath, {
    PointerSocketPathResolver? pathResolver,
  }) async {
    if (_disposed) {
      return;
    }
    _manuallyClosed = false;
    _pathResolver = pathResolver ?? _pathResolver;
    await _openSocket(socketPath);
  }

  Future<void> _openSocket(String socketPath) async {
    await _closeSocketOnly();

    final client = httpClientFactory?.call();
    _httpClient = client;

    try {
      final ws = await WebSocket.connect(
        socketPath,
        customClient: client,
      ).timeout(connectTimeout);
      if (_disposed || _manuallyClosed) {
        await ws.close();
        client?.close(force: true);
        if (identical(_httpClient, client)) {
          _httpClient = null;
        }
        return;
      }
      ws.pingInterval = const Duration(seconds: 15);
      _socket = ws;
      _subscription = ws.listen(
        (_) {
          // Pointer socket is mostly write-only; incoming frames are ignored.
        },
        onError: (_) {
          unawaited(_closeSocketOnly());
        },
        onDone: () {
          unawaited(_closeSocketOnly());
        },
        cancelOnError: true,
      );
    } catch (_) {
      client?.close(force: true);
      if (identical(_httpClient, client)) {
        _httpClient = null;
      }
      rethrow;
    }
  }

  Future<bool> ensureConnected() async {
    if (isConnected) {
      return true;
    }
    if (_disposed || _manuallyClosed) {
      return false;
    }
    final resolver = _pathResolver;
    if (resolver == null) {
      return false;
    }

    final existing = _connectingFuture;
    if (existing != null) {
      try {
        await existing;
      } catch (_) {
        return false;
      }
      return isConnected;
    }

    final future = _reconnectWith(resolver);
    _connectingFuture = future;

    try {
      await future;
    } catch (_) {
      return false;
    } finally {
      if (identical(_connectingFuture, future)) {
        _connectingFuture = null;
      }
    }
    return isConnected;
  }

  Future<void> _reconnectWith(PointerSocketPathResolver resolver) async {
    final freshPath = await resolver();
    if (freshPath == null || freshPath.isEmpty || _disposed || _manuallyClosed) {
      return;
    }
    await _openSocket(freshPath);
  }

  Future<bool> sendMove(double dx, double dy, {bool dragging = false}) {
    return _sendFrame(formatMove(dx, dy, dragging: dragging));
  }

  Future<bool> sendClick() {
    return _sendFrame(formatClick());
  }

  Future<bool> sendScroll(double dx, double dy) {
    return _sendFrame(formatScroll(dx, dy));
  }

  Future<bool> sendButton(String buttonName) {
    return _sendFrame(formatButton(buttonName));
  }

  Future<bool> _sendFrame(String frame) async {
    final ready = await ensureConnected();
    if (!ready) {
      return false;
    }
    final ws = _socket;
    if (ws == null || ws.readyState != WebSocket.open) {
      return false;
    }
    try {
      ws.add(frame);
      return true;
    } catch (_) {
      await _closeSocketOnly();
      return false;
    }
  }

  Future<void> disconnect() async {
    _manuallyClosed = true;
    await _closeSocketOnly();
  }

  Future<void> _closeSocketOnly() async {
    final subCancel = _subscription?.cancel();
    _subscription = null;
    final ws = _socket;
    _socket = null;
    final client = _httpClient;
    _httpClient = null;

    await subCancel;
    if (ws != null) {
      try {
        await ws.close();
      } catch (_) {
        // Ignore close errors on already-dropped sockets.
      }
    }
    client?.close(force: true);
  }

  void dispose() {
    _disposed = true;
    _manuallyClosed = true;
    _pathResolver = null;
    unawaited(_closeSocketOnly());
  }
}
