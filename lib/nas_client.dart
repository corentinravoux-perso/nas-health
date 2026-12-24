import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:pinenacl/ed25519.dart' as ed;

import 'protocol.dart';

/// Why there is no reply.
enum Trouble {
  /// Nothing answers: off, elsewhere, or stopped by a firewall.
  silent,

  /// Something answers, then refuses or closes the connection.
  notReady,
  keyRefused,
  otherHost,
  badReply,

  /// The order left, the reply did not come.
  lost,
}

class NasException implements Exception {
  final Trouble trouble;
  final String? detail;
  const NasException(this.trouble, [this.detail]);
  @override
  String toString() => 'NasException(${trouble.name}, $detail)';
}

/// An IPv4 address, with a port if it is not 22.
class NasAddress {
  final String host;
  final int port;
  const NasAddress._(this.host, this.port);

  static NasAddress? tryParse(String text) {
    final parts = text.trim().split(':');
    final port = parts.length == 1 ? 22 : int.tryParse(parts[1]) ?? 0;
    final host = InternetAddress.tryParse(parts[0]);
    if (parts.length > 2 || host?.type != InternetAddressType.IPv4 || port < 1 || port > 65535) return null;
    return NasAddress._(host!.address, port);
  }

  @override
  String toString() => port == 22 ? host : '$host:$port';

  @override
  bool operator ==(Object other) => other is NasAddress && '$other' == '$this';
  @override
  int get hashCode => '$this'.hashCode;
}

/// A new ed25519 key for this device, as an OpenSSH private key.
String newKey(String comment) {
  final random = Random.secure();
  final key = ed.SigningKey.fromSeed(Uint8List.fromList(List.generate(32, (_) => random.nextInt(256))));
  return OpenSSHEd25519KeyPair(Uint8List.fromList(key.verifyKey.asTypedList),
          Uint8List.fromList(key.asTypedList), comment)
      .toPem();
}

/// The line to add on the NAS.
String publicLine(String pem) {
  final key = SSHKeyPair.fromPem(pem).single as OpenSSHEd25519KeyPair;
  return 'ssh-ed25519 ${base64.encode(key.toPublicKey().encode())} ${key.comment}';
}

class NasClient {
  /// Another account name is only for the fake NAS, whose SSH server runs
  /// without root and so accepts nobody but its own user.
  static const defaultUser = String.fromEnvironment('NAS_USER', defaultValue: 'nasapp');
  static const _connect = Duration(seconds: 4), _reply = Duration(seconds: 15);

  final NasAddress address;
  final String user;
  const NasClient(this.address, {this.user = defaultUser});

  /// The fingerprint of the host key. Disconnects before any login.
  Future<String> fingerprint() async {
    String? seen;
    final client = await _open(null, (f) {
      seen = f;
      return false;
    });
    try {
      await client.authenticated.timeout(_reply);
    } catch (_) {
      // Expected: the key is only read here, never accepted.
    } finally {
      client.close();
    }
    return seen ?? (throw const NasException(Trouble.notReady));
  }

  Future<Status> status(String pem, String hostKey) async {
    final (code, text) = await _run('status', pem, hostKey);
    return _read(code == 0, text, Status.parse);
  }

  Future<OrderReply> poweroff(String pem, String hostKey) async {
    final (code, text) = await _run('poweroff', pem, hostKey);
    return _read(code == 0 || code == 1, text, OrderReply.parse);
  }

  Future<OrderReply> fan(FanMode mode, String pem, String hostKey) async {
    final (code, text) = await _run('fan ${mode.name}', pem, hostKey);
    return _read(code == 0 || code == 1, text, OrderReply.parse);
  }

  T _read<T>(bool codeOk, String text, T Function(String) parse) {
    final raw = text.length > 300 ? '${text.substring(0, 300)}…' : text;
    if (!codeOk) throw NasException(Trouble.badReply, raw);
    try {
      return parse(text);
    } on FormatException {
      throw NasException(Trouble.badReply, raw);
    }
  }

  Future<SSHClient> _open(String? pem, bool Function(String) accept) async {
    final SSHSocket socket;
    try {
      socket = await SSHSocket.connect(address.host, address.port, timeout: _connect);
    } on SocketException catch (e) {
      // "Connection refused" on Linux and Android, then twice on Windows: a machine is on.
      final refused = const {111, 1225, 10061}.contains(e.osError?.errorCode);
      throw NasException(refused ? Trouble.notReady : Trouble.silent);
    }
    return SSHClient(
      socket,
      username: user,
      algorithms: const SSHAlgorithms(hostkey: [SSHHostkeyType.ed25519]),
      identities: pem == null ? null : SSHKeyPair.fromPem(pem),
      preferredAuthMethods: const [SSHAuthMethod.publicKey],
      onVerifyHostKey: (_, f) => accept(utf8.decode(f)),
    );
  }

  Future<(int?, String)> _run(String word, String pem, String hostKey) async {
    var otherHost = false, sent = false;
    final client = await _open(pem, (f) => !(otherHost = f != hostKey));
    try {
      return await () async {
        await client.authenticated;
        sent = true;
        final r = await client.runWithResult(word);
        // No exit code: the connection ended before the command did.
        if (r.exitCode == null) throw const NasException(Trouble.lost);
        return (r.exitCode, utf8.decode(r.stdout, allowMalformed: true).trim());
      }()
          .timeout(_reply);
    } catch (e) {
      if (otherHost) throw const NasException(Trouble.otherHost);
      if (sent) throw const NasException(Trouble.lost);
      throw NasException(e is SSHAuthFailError ? Trouble.keyRefused : Trouble.notReady);
    } finally {
      client.close();
    }
  }
}
