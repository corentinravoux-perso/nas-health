@TestOn('linux')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nas_health/nas_client.dart';
import 'package:nas_health/protocol.dart';
import 'package:nas_health/wake.dart';

/// Against the fake NAS, which is a real OpenSSH server.
void main() {
  final dir = Directory.systemTemp.createTempSync('fake-nas-');
  const port = 22922;
  final user = Process.runSync('id', ['-un']).stdout.toString().trim();
  final client = NasClient(NasAddress.tryParse('127.0.0.1:$port')!, user: user);
  final key = newKey('test');
  late String hostKey;

  String fake(List<String> args) {
    final r = Process.runSync('tool/fake-nas', args,
        environment: {'FAKE_NAS_DIR': dir.path, 'FAKE_NAS_PORT': '$port'});
    if (r.exitCode != 0) throw StateError('fake-nas $args: ${r.stdout}${r.stderr}');
    return r.stdout.toString().trim();
  }

  Matcher fails(Trouble t) => throwsA(isA<NasException>().having((e) => e.trouble, 'trouble', t));

  setUpAll(() {
    fake(['start']);
    fake(['add', publicLine(key)]);
    hostKey = fake(['fingerprint']);
  });
  tearDownAll(() {
    fake(['stop']);
    dir.deleteSync(recursive: true);
  });

  test('setup reads the fingerprint, then the status comes', () async {
    expect(await client.fingerprint(), hostKey);
    final s = await client.status(key, hostKey);
    expect(s.disks, hasLength(4));
    expect(Verdict.of(s).level, Level.good);
  });

  test('each trouble has its own name', () async {
    await expectLater(client.status(newKey('stranger'), hostKey), fails(Trouble.keyRefused));
    await expectLater(client.status(key, 'SHA256:other'), fails(Trouble.otherHost));
    fake(['scene', 'garbage']);
    await expectLater(client.status(key, hostKey), fails(Trouble.badReply));
    // Nothing listens there, but the machine is on.
    await expectLater(NasClient(NasAddress.tryParse('127.0.0.1:1')!).status(key, hostKey), fails(Trouble.notReady));
    // Reserved for documentation: nobody answers.
    await expectLater(NasClient(NasAddress.tryParse('192.0.2.1')!).status(key, hostKey), fails(Trouble.silent));
  });

  test('switch off: refused with a reason, then accepted', () async {
    fake(['scene', 'refuses']);
    expect((await client.poweroff(key, hostKey)).refusal, contains('repair'));
    fake(['scene', 'fine']);
    expect((await client.poweroff(key, hostKey)).refusal, isNull);
    await Future.delayed(const Duration(seconds: 4));
    await expectLater(client.status(key, hostKey), fails(Trouble.notReady));
  });

  test('fans: the choice is kept, or refused with a reason', () async {
    fake(['start']);
    expect((await client.fan(FanMode.cool, key, hostKey)).refusal, isNull);
    expect((await client.status(key, hostKey)).fan!.mode, FanMode.cool);
    fake(['scene', 'fan-lost']);
    expect((await client.fan(FanMode.quiet, key, hostKey)).refusal, contains('fans'));
  });

  test('the magic packet arrives', () async {
    final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    await sendWake('02:00:00:00:00:01', '127.0.0.1', port: socket.port);
    final data = (await socket.map((_) => socket.receive()).firstWhere((d) => d != null))!.data;
    socket.close();
    expect(data, hasLength(102));
    expect(data.take(12), [255, 255, 255, 255, 255, 255, 2, 0, 0, 0, 0, 1]);
    expect(data.skip(96), [2, 0, 0, 0, 0, 1]);
  });
}
