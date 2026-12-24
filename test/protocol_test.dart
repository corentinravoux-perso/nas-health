import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:nas_health/protocol.dart';

const now = 1800000000;

Map<String, dynamic> reply() => {
      'version': 1,
      'time': now,
      'uptime_s': 7200,
      'mac': '02:00:00:00:00:01',
      'problems': <String>[],
      'problems_checked': now - 600,
      'pool': {'name': 'tank', 'state': 'ONLINE', 'used_bytes': 1, 'free_bytes': 2, 'activity': null},
      'disks': [
        for (var i = 1; i <= 4; i++) {'bay': i, 'id': 'ata-$i', 'state': 'ONLINE', 'temp_c': 41, 'errors': 0}
      ],
      'temp_alert_c': 50,
      'last_snapshot': now - 60,
      'updates_pending': 0,
      'restart_needed': false,
    };

Verdict judge(void Function(Map<String, dynamic>) change) {
  final j = jsonDecode(jsonEncode(reply())) as Map<String, dynamic>;
  change(j);
  return Verdict.of(Status.parse(jsonEncode(j)));
}

void main() {
  test('all is well only when everything is known, recent and fine', () {
    expect(judge((_) {}).level, Level.good);

    for (final (level, change) in <(Level, void Function(Map<String, dynamic>))>[
      (Level.problem, (j) => j['problems'] = ['The firewall is off']),
      (Level.problem, (j) => j['pool']['state'] = 'DEGRADED'),
      (Level.problem, (j) => j['disks'][1]['state'] = 'UNAVAIL'),
      (Level.problem, (j) => j['disks'][1]['errors'] = 3),
      (Level.problem, (j) => j['disks'][1]['temp_c'] = 50),
      (Level.unknown, (j) => j['problems_checked'] = null),
      (Level.unknown, (j) => j['problems_checked'] = now - 7201), // before the start
      (Level.unknown, (j) => (j['uptime_s'] = 90000, j['problems_checked'] = now - 7300)),
      (Level.unknown, (j) => j['problems'] = null),
      (Level.unknown, (j) => j['uptime_s'] = null),
      (Level.unknown, (j) => j['pool'] = null),
      (Level.unknown, (j) => j['disks'] = []),
      (Level.unknown, (j) => j['disks'][1]['temp_c'] = null),
      (Level.unknown, (j) => j.remove('temp_alert_c')),
    ]) {
      final v = judge(change);
      expect(v.level, level, reason: v.sentence);
      expect(v.findings, isNotEmpty);
    }
  });

  test('a NAS that judges itself is believed', () {
    Map<String, dynamic> found(String key, String level, [int? bay]) =>
        {'key': key, 'level': level, 'subject': 'disk', 'text': key, 'action': 'Do.', 'bay': ?bay};

    expect(judge((j) => j['findings'] = []).level, Level.good);
    // Not even the oldest rules of the app come back.
    expect(judge((j) => (j['findings'] = [], j['disks'][1]['temp_c'] = 60)).level, Level.good);
    for (final (sentence, level, change) in <(String, Level, void Function(Map<String, dynamic>))>[
      ('One problem', Level.problem, (j) => j['findings'] = [found('a', 'warning'), found('b', 'problem', 2)]),
      ('One thing to look at', Level.warning, (j) => j['findings'] = [found('a', 'warning', 2)]),
      ('Not everything could be checked', Level.unknown, (j) => j['findings'] = [found('a', 'unknown', 2)]),
      ('Not everything could be checked', Level.unknown, (j) => j['findings'] = null),
      ('Not everything could be checked', Level.unknown, (j) => (j['findings'] = [], j['disks'] = null)),
      ('Not checked since the start', Level.unknown,
          (j) => (j['uptime_s'] = 60, j['findings'] = [found('old', 'problem', 2)])),
      ('One problem', Level.problem, (j) => (j['uptime_s'] = 60, j['findings'] = [found('live-disk-2', 'problem', 2)])),
    ]) {
      final v = judge(change);
      expect((v.sentence, v.level), (sentence, level));
      expect(v.bay(1), Level.good);
      if (v.findings.any((f) => f.bay == 2)) expect(v.bay(2), level);
    }
  });

  test('a disk without a state is never healthy', () {
    final v = judge((j) {
      j['findings'] = [
        {'key': 'live-storage', 'level': 'problem', 'subject': 'storage', 'text': 'The storage does not answer.'}
      ];
      j['disks'][1]['state'] = null;
    });
    expect((v.bay(1), v.bay(2)), (Level.good, Level.unknown));
  });

  test('a disk that was never tested, and a storage never checked', () {
    final j = reply();
    j['pool'].addAll({'can_lose': 1, 'last_check': 'none', 'damaged': {'count': 1, 'files': ['/tank/été.mkv']}});
    j['disks'][0].addAll({
      'read_time': now, 'model': 'M', 'serial': 'S', 'size_bytes': 1000204886016, 'smart_ok': true, 'hours': 44705,
      'replaced': 4, 'waiting': 0, 'unreadable': 0, 'cable': 4,
      'new_30d': {'replaced': 3, 'waiting': 1, 'unreadable': 0, 'cable': 0}, 'new_since': now, 'errors_30d': 0,
      'short_test': {'time': now, 'result': 'passed'}, 'long_test': 'none', 'test_running': 'none',
    });
    final s = Status.parse(jsonEncode(j));
    expect((s.pool!.neverChecked, s.pool!.lastCheck, s.pool!.damagedFiles.single), (true, null, '/tank/été.mkv'));
    final r = s.disks!.first.readings!;
    expect((r.newSectors, r.shortTest!.result, r.longTest, r.testRunning), (3, 'passed', null, null));
    expect(s.disks!.last.readings, isNull);
  });

  test('never and none are no date', () {
    final j = reply()
      ..addAll({
        'copies': [
          {'name': 'usb', 'max_days': 7, 'last_ok': 'never', 'last_failed': now, 'bytes': 0}
        ],
        'restore_test': 'none', 'alerts': {'last_ok': 'none', 'last_failed': 'none'}, 'updates': {'last_ok': 'never'},
        'system': {'last_stop': 'unknown'}, 'network': {'speed_mbps': null},
      });
    final s = Status.parse(jsonEncode(j)), c = s.copies!.single;
    expect((c.done, c.failed != null, s.restoreTest, s.alerts!.sent, s.updates!.listed), (null, true, null, null, null));
    // Kept on the device, it reads the same.
    expect(Status.parse(s.raw).time, s.time);
  });

  test('a reply of the wrong shape is refused', () {
    for (final text in ['', 'oops', '[]', '{"version": 2}', '{"version": 1}', '{"version":1,"time":1,"disks":"no"}',
      '{"version":1,"time":1,"findings":[{}]}']) {
      expect(() => Status.parse(text), throwsFormatException, reason: text);
    }
    expect(PoweroffReply.parse('{"ok": true}').refusal, isNull);
    expect(PoweroffReply.parse('{"ok": false, "reason": "repair"}').refusal, 'repair');
    expect(() => PoweroffReply.parse('{}'), throwsFormatException);
  });
}
