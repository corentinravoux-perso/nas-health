import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// What the setup leaves on the device.
class Setup {
  /// The private key of this device, in OpenSSH format.
  final String key;
  final String? address;

  /// Where the NAS answers from outside, through a private network such as Tailscale.
  final String? away;

  /// Fingerprint of the NAS the owner accepted.
  final String? hostKey;

  /// Learned from the NAS, for the wake signal.
  final String? mac;

  const Setup({required this.key, this.address, this.away, this.hostKey, this.mac});

  Setup copyWith({String? address, String? hostKey, String? mac}) => Setup(
      key: key, address: address ?? this.address, away: away, hostKey: hostKey ?? this.hostKey, mac: mac ?? this.mac);

  bool get complete => address != null && hostKey != null;
}

abstract interface class SetupStore {
  Future<Setup?> read();
  Future<void> write(Setup s);
  /// The last status, to show it when the NAS is off.
  Future<String?> readLast();
  Future<void> writeLast(String status);

  /// Everything, the last status too.
  Future<void> delete();
}

/// The secure storage of the system: Keystore on Android, keyring on Linux.
///
/// A storage that cannot be read throws. It must never look like an empty one,
/// or a new key would replace the one the NAS knows.
class SecureStore implements SetupStore {
  static const _entry = 'setup', _last = 'last';
  final _storage = const FlutterSecureStorage(aOptions: AndroidOptions(resetOnError: false));

  @override
  Future<Setup?> read() async {
    final text = await _storage.read(key: _entry);
    if (text == null) return null;
    final j = jsonDecode(text) as Map<String, dynamic>;
    return Setup(key: j['key'], address: j['address'], away: j['away'], hostKey: j['host_key'], mac: j['mac']);
  }

  @override
  Future<void> write(Setup s) => _storage.write(
      key: _entry,
      value: jsonEncode({'key': s.key, 'address': s.address, 'away': s.away, 'host_key': s.hostKey, 'mac': s.mac}));

  @override
  Future<String?> readLast() => _storage.read(key: _last);

  @override
  Future<void> writeLast(String status) => _storage.write(key: _last, value: status);

  @override
  Future<void> delete() async {
    await _storage.delete(key: _last);
    await _storage.delete(key: _entry);
  }
}

class MemoryStore implements SetupStore {
  Setup? setup;
  String? last;
  MemoryStore([this.setup]);
  @override
  Future<Setup?> read() async => setup;
  @override
  Future<void> write(Setup s) async => setup = s;
  @override
  Future<String?> readLast() async => last;
  @override
  Future<void> writeLast(String status) async => last = status;
  @override
  Future<void> delete() async => setup = last = null;
}
