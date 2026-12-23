import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pulse_remote/core/models/tv_models.dart';
import 'package:pulse_remote/core/protocol/ssap_client.dart';
import 'package:pulse_remote/core/protocol/ssdp_discovery.dart';

const _renderer = 'urn:schemas-upnp-org:device:MediaRenderer:1';

class _Discovery extends SsdpDiscovery {
  _Discovery(this.socket);
  final _Socket socket;

  @override
  Future<RawDatagramSocket> bindSocket() async => socket;
}

class _Socket extends Stream<RawSocketEvent> implements RawDatagramSocket {
  _Socket(this.onSend);

  final String? Function(String probe) onSend;
  final _events = StreamController<RawSocketEvent>();
  final _packets = <Datagram>[];

  @override
  int send(List<int> buffer, InternetAddress address, int port) {
    final response = onSend(utf8.decode(buffer));
    if (response != null) {
      _packets.add(Datagram(Uint8List.fromList(utf8.encode(response)),
          InternetAddress('192.168.1.82'), 1900));
      _events.add(RawSocketEvent.read);
    }
    return buffer.length;
  }

  @override
  Datagram? receive() => _packets.isEmpty ? null : _packets.removeAt(0);

  @override
  StreamSubscription<RawSocketEvent> listen(
    void Function(RawSocketEvent)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) =>
      _events.stream.listen(onData,
          onError: onError, onDone: onDone, cancelOnError: cancelOnError);

  @override
  void close() => _events.close();

  @override
  set broadcastEnabled(bool value) {}

  @override
  set multicastHops(int value) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _UnavailableTv implements HttpClient {
  _UnavailableTv({this.unreachable = false});
  final bool unreachable;

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async {
    if (unreachable) {
      throw const SocketException('No route to host',
          osError: OSError('No route to host', 113));
    }
    if (url.port == 3001) throw TimeoutException('timeout');
    throw const SocketException('Connection refused',
        osError: OSError('Connection refused', 111));
  }

  @override
  set connectionTimeout(Duration? timeout) {}

  @override
  set badCertificateCallback(
      bool Function(X509Certificate, String, int)? callback) {}

  @override
  void close({bool force = false}) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  const scanTime = Duration(milliseconds: 50);
  test('finds a webOS renderer by sender IP without a LOCATION', () async {
    final socket = _Socket((probe) => probe.contains('ST: $_renderer\r\n')
        ? 'HTTP/1.1 200 OK\r\nST: $_renderer\r\n'
            'SERVER: WebOS/6.0 UPnP/1.0 DLNADOC/1.50\r\n\r\n'
        : null);
    final tvs = await _Discovery(socket).discover(timeout: scanTime);
    expect(tvs.single.ip, '192.168.1.82');
    expect(tvs.single.prefersTls, isTrue);
  });

  test('does not suggest an unrelated media renderer', () async {
    final socket = _Socket((_) => 'HTTP/1.1 200 OK\r\nST: $_renderer\r\n'
        'LOCATION: http://192.168.1.82/description.xml\r\n'
        'SERVER: UPnP/1.0 Speaker/2.0\r\n\r\n');
    expect(await _Discovery(socket).discover(timeout: scanTime), isEmpty);
  });

  test('reports a blocked network when every probe fails', () async {
    final socket = _Socket((_) => throw const SocketException('blocked'));
    await expectLater(_Discovery(socket).discover(timeout: scanTime),
        throwsA(isA<SocketException>()));
  });

  test('keeps results when only the fallback probe fails', () async {
    final socket = _Socket((probe) {
      if (probe.contains(_renderer)) throw const SocketException('blocked');
      return 'HTTP/1.1 200 OK\r\nST: ${SsdpDiscovery.searchTarget}\r\n'
          'LOCATION: http://192.168.1.82:1671/\r\n\r\n';
    });
    final tvs = await _Discovery(socket).discover(timeout: scanTime);
    expect(tvs.single.ip, '192.168.1.82');
  });

  test('manual connection explains secure and legacy failures separately',
      () async {
    final client = SsapClient();
    addTearDown(client.dispose);
    final target = TvDevice(
        id: 'manual',
        name: 'TV',
        ip: '192.168.0.82',
        lastConnected: DateTime.utc(2026));
    await HttpOverrides.runZoned(() async {
      await expectLater(
          client.connect(device: target),
          throwsA(isA<SsapException>().having(
              (e) => e.message,
              'message',
              allOf(contains('192.168.0.82'), contains('3001 timed out'),
                  contains('3000 refused')))));
    }, createHttpClient: (_) => _UnavailableTv());
  });

  test('unreachable TV gives network guidance before pairing', () async {
    final client = SsapClient();
    addTearDown(client.dispose);
    final target = TvDevice(
        id: 'manual',
        name: 'TV',
        ip: '192.168.0.82',
        lastConnected: DateTime.utc(2026));
    await HttpOverrides.runZoned(() async {
      await expectLater(
          client.connect(device: target),
          throwsA(isA<SsapException>().having(
              (e) => e.message,
              'message',
              allOf(contains('192.168.0.82'), contains('guest'),
                  isNot(contains('LG Connect Apps'))))));
    }, createHttpClient: (_) => _UnavailableTv(unreachable: true));
  });

  for (final (address, includeId) in [
    (InternetAddress.loopbackIPv4, true),
    (InternetAddress.loopbackIPv4, false),
    (InternetAddress.loopbackIPv6, true),
  ]) {
    test('pairs over WebSocket at ${address.address} (id: $includeId)',
        () async {
      final server = await HttpServer.bind(address, 0);
      addTearDown(() => server.close(force: true));
      final client = SsapClient(pairingTimeout: const Duration(seconds: 1));
      addTearDown(() async {
        await client.disconnect();
        client.dispose();
      });
      server.transform(WebSocketTransformer()).listen((socket) {
        socket.listen((dynamic data) {
          final frame = jsonDecode(data as String) as Map<String, dynamic>;
          if (frame['type'] == 'register') {
            final payload = frame['payload'] as Map<String, dynamic>;
            final manifest = payload['manifest'] as Map<String, dynamic>;
            if (manifest.containsKey('signatures') ||
                manifest.containsKey('signed')) {
              socket.add(jsonEncode({
                'type': 'error',
                'id': frame['id'],
                'error': 'Unsupported signature'
              }));
              return;
            }
            socket.add(jsonEncode({
              'type': 'response',
              'id': frame['id'],
              'payload': {'pairingType': 'PROMPT'}
            }));
            socket.add(jsonEncode({
              'type': 'registered',
              if (includeId) 'id': frame['id'],
              'payload': {'client-key': 'test-pairing'}
            }));
          } else {
            socket.add(jsonEncode({
              'type': 'response',
              'id': frame['id'],
              'payload': <String, dynamic>{}
            }));
          }
        });
      });
      final statuses = <ConnectionStatus>[];
      final key = await client.connect(
        device: TvDevice(
            id: 'test',
            name: 'TV',
            ip: server.address.address,
            useTls: false,
            port: server.port,
            lastConnected: DateTime.utc(2026)),
        onStatus: (status, _) => statuses.add(status),
      );
      expect(key, 'test-pairing');
      expect(
          statuses,
          containsAllInOrder(
              [ConnectionStatus.awaitingPairing, ConnectionStatus.connected]));
    });
  }
}
