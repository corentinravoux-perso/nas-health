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
      (Level.bad, (j) => j['problems'] = ['The firewall is off']),
      (Level.bad, (j) => j['pool']['state'] = 'DEGRADED'),
      (Level.bad, (j) => j['disks'][1]['state'] = 'UNAVAIL'),
      (Level.bad, (j) => j['disks'][1]['errors'] = 3),
      (Level.bad, (j) => j['disks'][1]['temp_c'] = 50),
      (Level.unsure, (j) => j['problems_checked'] = null),
      (Level.unsure, (j) => j['problems_checked'] = now - 7201), // before the start
      (Level.unsure, (j) => (j['uptime_s'] = 90000, j['problems_checked'] = now - 7300)),
      (Level.unsure, (j) => j['problems'] = null),
      (Level.unsure, (j) => j['uptime_s'] = null),
      (Level.unsure, (j) => j['pool'] = null),
      (Level.unsure, (j) => j['disks'] = []),
      (Level.unsure, (j) => j['disks'][1]['temp_c'] = null),
      (Level.unsure, (j) => j.remove('temp_alert_c')),
    ]) {
      final v = judge(change);
      expect(v.level, level, reason: v.sentence);
      expect(v.lines, isNotEmpty);
    }
  });

  test('a reply of the wrong shape is refused', () {
    for (final text in ['', 'oops', '[]', '{"version": 2}', '{"version": 1}', '{"version":1,"time":1,"disks":"no"}']) {
      expect(() => Status.parse(text), throwsFormatException, reason: text);
    }
    expect(PoweroffReply.parse('{"ok": true}').refusal, isNull);
    expect(PoweroffReply.parse('{"ok": false, "reason": "repair"}').refusal, 'repair');
    expect(() => PoweroffReply.parse('{}'), throwsFormatException);
  });
}
