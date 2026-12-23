import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

@immutable
class DiscoveredTv {
  const DiscoveredTv({
    required this.ip,
    required this.name,
    this.model,
    this.usn,
    this.macHint,
    this.prefersTls = true,
  });

  final String ip;
  final String name;
  final String? model;
  final String? usn;
  final String? macHint;
  final bool prefersTls;

  DiscoveredTv copyWith({
    String? ip,
    String? name,
    String? model,
    String? usn,
    String? macHint,
    bool? prefersTls,
  }) {
    return DiscoveredTv(
      ip: ip ?? this.ip,
      name: name ?? this.name,
      model: model ?? this.model,
      usn: usn ?? this.usn,
      macHint: macHint ?? this.macHint,
      prefersTls: prefersTls ?? this.prefersTls,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is DiscoveredTv &&
            other.ip == ip &&
            other.name == name &&
            other.model == model &&
            other.usn == usn &&
            other.macHint == macHint &&
            other.prefersTls == prefersTls;
  }

  @override
  int get hashCode => Object.hash(ip, name, model, usn, macHint, prefersTls);

  @override
  String toString() => 'DiscoveredTv(ip: $ip, name: $name, model: $model)';
}

class SsdpDiscovery {
  static const String multicastAddress = '239.255.255.250';
  static const int multicastPort = 1900;
  static const String searchTarget =
      'urn:lge-com:service:webos-second-screen:1';

  static const _rendererTarget = 'urn:schemas-upnp-org:device:MediaRenderer:1';

  static String buildMSearchPacket({int mxSeconds = 3}) =>
      _buildProbe(searchTarget, mxSeconds);

  static String _buildProbe(String target, int mxSeconds) {
    final safeMx = mxSeconds.clamp(1, 5);
    return 'M-SEARCH * HTTP/1.1\r\n'
        'HOST: $multicastAddress:$multicastPort\r\n'
        'MAN: "ssdp:discover"\r\n'
        'MX: $safeMx\r\n'
        'ST: $target\r\n'
        'USER-AGENT: PulseRemote/1.0\r\n'
        '\r\n';
  }

  @protected
  Future<RawDatagramSocket> bindSocket() =>
      RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);

  Future<List<DiscoveredTv>> discover({
    Duration timeout = const Duration(seconds: 4),
  }) async {
    final replies = <_ParsedSsdpTv>[];
    RawDatagramSocket? socket;
    StreamSubscription<RawSocketEvent>? subscription;
    Timer? retryTimer;

    try {
      socket = await bindSocket();
      socket.broadcastEnabled = true;
      socket.multicastHops = 4;

      final target = InternetAddress(multicastAddress);
      final probes = [
        utf8.encode(buildMSearchPacket()),
        utf8.encode(_buildProbe(_rendererTarget, 3)),
      ];
      var sent = false;
      SocketException? networkError;

      void sendProbe() {
        for (final bytes in probes) {
          try {
            if (socket?.send(bytes, target, multicastPort) == bytes.length) {
              sent = true;
            }
          } on SocketException catch (error) {
            networkError = error;
          }
        }
      }

      subscription = socket.listen((RawSocketEvent event) {
        if (event != RawSocketEvent.read) {
          return;
        }
        final activeSocket = socket;
        if (activeSocket == null) {
          return;
        }
        while (true) {
          final datagram = activeSocket.receive();
          if (datagram == null) {
            break;
          }
          final reply = _parseSinglePacket(
            utf8.decode(datagram.data, allowMalformed: true),
            sender: datagram.address.address,
          );
          if (reply != null) replies.add(reply);
        }
      }, onError: (Object error) {
        networkError = error is SocketException
            ? error
            : SocketException(error.toString());
      });

      sendProbe();
      if (timeout > const Duration(milliseconds: 900)) {
        retryTimer = Timer(const Duration(milliseconds: 600), sendProbe);
      }

      await Future<void>.delayed(timeout);
      if (!sent || (replies.isEmpty && networkError != null)) {
        throw SocketException(
          'Check Wi-Fi and local network access, or add the TV by IP.',
          osError: networkError?.osError,
        );
      }
      return _mergeReplies(replies);
    } finally {
      retryTimer?.cancel();
      await subscription?.cancel();
      socket?.close();
    }
  }

  static List<DiscoveredTv> parseResponses(List<String> rawPackets) =>
      _mergeReplies(
          rawPackets.map(_parseSinglePacket).whereType<_ParsedSsdpTv>());

  static List<DiscoveredTv> _mergeReplies(Iterable<_ParsedSsdpTv> replies) {
    final byIp = <String, _ParsedSsdpTv>{};

    for (final parsed in replies) {
      final existing = byIp[parsed.tv.ip];
      if (existing == null) {
        byIp[parsed.tv.ip] = parsed;
      } else {
        final useParsedName =
            !existing.hasFriendlyName && parsed.hasFriendlyName;
        byIp[parsed.tv.ip] = _ParsedSsdpTv(
          tv: existing.tv.copyWith(
            name: useParsedName ? parsed.tv.name : existing.tv.name,
            model: existing.tv.model ?? parsed.tv.model,
            usn: existing.tv.usn ?? parsed.tv.usn,
            macHint: existing.tv.macHint ?? parsed.tv.macHint,
            prefersTls: existing.tv.prefersTls && parsed.tv.prefersTls,
          ),
          hasFriendlyName: existing.hasFriendlyName || parsed.hasFriendlyName,
        );
      }
    }

    final results =
        byIp.values.map((entry) => entry.tv).toList(growable: false);
    return List<DiscoveredTv>.unmodifiable(results);
  }

  static _ParsedSsdpTv? _parseSinglePacket(String packet, {String? sender}) {
    final headers = <String, String>{};
    final lines = packet.split(RegExp(r'\r?\n'));
    for (final rawLine in lines) {
      final colonIndex = rawLine.indexOf(':');
      if (colonIndex <= 0) {
        continue;
      }
      final key = rawLine.substring(0, colonIndex).trim().toLowerCase();
      final value = rawLine.substring(colonIndex + 1).trim();
      if (key.isNotEmpty && value.isNotEmpty) {
        headers[key] = value;
      }
    }

    final st = (headers['st'] ?? '').toLowerCase();
    final usn = headers['usn'];
    final usnLower = (usn ?? '').toLowerCase();
    final server = (headers['server'] ?? '').toLowerCase();
    final locationRaw = headers['location'] ?? '';
    final locationLower = locationRaw.toLowerCase();

    final looksLikeLgWebOs =
        (st == _rendererTarget.toLowerCase() && server.contains('webos/')) ||
            st.contains('webos-second-screen') ||
            usnLower.contains('webos-second-screen') ||
            (st.contains('lge-com') && st.contains('webos')) ||
            (server.contains('webos') && server.contains('lg')) ||
            locationLower.contains('webos');

    if (!looksLikeLgWebOs) {
      return null;
    }

    final locationUri = Uri.tryParse(locationRaw);
    // Responders can omit LOCATION or advertise another interface's address.
    final ip = sender ?? locationUri?.host;
    if (ip == null || ip.isEmpty) {
      return null;
    }

    final tlsHeader = headers['x-webos-tls']?.toLowerCase();
    final prefersTls = tlsHeader != 'false' && locationUri?.port != 3000;

    final model = headers['model'] ??
        headers['model-name'] ??
        _extractModelFromServer(headers['server']);

    final friendlyName = headers['friendly-name'] ??
        headers['x-friendly-name'] ??
        headers['dlnadevicename.lge.com'];
    final hasFriendlyName = friendlyName != null && friendlyName.isNotEmpty;

    final name = hasFriendlyName
        ? friendlyName
        : (model != null && model.isNotEmpty
            ? 'LG $model'
            : 'LG webOS TV ($ip)');

    final macHint = _extractMacHint(headers);

    return _ParsedSsdpTv(
      tv: DiscoveredTv(
        ip: ip,
        name: name,
        model: model,
        usn: usn,
        macHint: macHint,
        prefersTls: prefersTls,
      ),
      hasFriendlyName: hasFriendlyName,
    );
  }

  static String? _extractModelFromServer(String? serverHeader) {
    if (serverHeader == null || serverHeader.isEmpty) {
      return null;
    }
    final match =
        RegExp(r'webOS/[0-9.]+', caseSensitive: false).firstMatch(serverHeader);
    return match?.group(0);
  }

  static String? _extractMacHint(Map<String, String> headers) {
    final direct = headers['mac'] ?? headers['x-mac'];
    if (direct != null && _macPattern.hasMatch(direct.trim())) {
      return direct.trim().toUpperCase();
    }
    final wakeup = headers['wakeup'];
    if (wakeup != null) {
      final match = RegExp(r'MAC=([0-9A-Fa-f]{2}(?::[0-9A-Fa-f]{2}){5})')
          .firstMatch(wakeup);
      if (match != null) {
        return match.group(1)?.toUpperCase();
      }
    }
    return null;
  }

  static final RegExp _macPattern = RegExp(
      r'^[0-9A-Fa-f]{2}(?::|-)[0-9A-Fa-f]{2}(?:(?::|-)[0-9A-Fa-f]{2}){4}$');
}

class _ParsedSsdpTv {
  const _ParsedSsdpTv({
    required this.tv,
    required this.hasFriendlyName,
  });

  final DiscoveredTv tv;
  final bool hasFriendlyName;
}
