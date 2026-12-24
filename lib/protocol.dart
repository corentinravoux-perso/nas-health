import 'dart:convert';
import 'dart:math';

/// The replies of the NAS. A value the NAS does not know is null here too, and
/// a reply of the wrong shape throws a [FormatException].
class Status {
  /// The reply itself, to keep it on the device.
  final String raw;
  final DateTime time;
  final Duration? uptime;
  final String? mac;
  final List<String>? problems;
  final DateTime? problemsChecked;
  final Pool? pool;
  final List<Disk>? disks;
  final int? tempAlert;
  final DateTime? lastSnapshot;
  final int? updatesPending;
  final bool? restartNeeded;

  /// What the NAS says of itself. Without them, it is one from before app 1.2.
  final List<Finding>? findings;
  final bool judgesItself;
  final Machine? machine;
  final Network? network;
  final Updates? updates;
  final List<Service>? services;
  final Alerts? alerts;

  /// Copies outside the NAS.
  final List<Copy>? copies;
  final RestoreTest? restoreTest;
  final List<Event>? events;

  /// Null from a NAS that does not control its fans.
  final Fan? fan;

  Status._(Map<String, dynamic> j, this.raw)
      : time = _time(j['time'])!,
        uptime = _as<int>(j, 'uptime_s') == null ? null : Duration(seconds: j['uptime_s']),
        mac = _as<String>(j, 'mac'),
        problems = _as<List>(j, 'problems')?.cast<String>().toList(),
        problemsChecked = _time(j['problems_checked']),
        pool = _as<Map<String, dynamic>>(j, 'pool') == null ? null : Pool._(j['pool']),
        disks = _as<List>(j, 'disks')?.map((d) => Disk._(d)).toList(),
        tempAlert = _as<int>(j, 'temp_alert_c'),
        lastSnapshot = _time(j['last_snapshot']),
        updatesPending = _as<int>(j, 'updates_pending'),
        restartNeeded = _as<bool>(j, 'restart_needed'),
        judgesItself = j.containsKey('findings'),
        findings = _as<List>(j, 'findings')?.map((f) => Finding._(f)).toList(),
        machine = _orNone(j['system'], Machine._),
        network = _orNone(j['network'], Network._),
        updates = _orNone(j['updates'], Updates._),
        services = _as<List>(j, 'services')?.map((e) => Service._(e)).toList(),
        alerts = _orNone(j['alerts'], Alerts._),
        copies = _as<List>(j, 'copies')?.map((e) => Copy._(e)).toList(),
        restoreTest = _orNone(j['restore_test'], RestoreTest._),
        events = _as<List>(j, 'events')?.map((e) => Event._(e)).toList(),
        fan = _orNone(j['fan'], Fan._);

  factory Status.parse(String text) => _parse(text, (j) {
        if (j['version'] != 1) throw FormatException('version ${j['version']}');
        return Status._(j, text);
      });

  DateTime? get started => uptime == null ? null : time.subtract(uptime!);
}

/// One thing that is not fine. [text] says what, [action] what to do, or nothing.
class Finding {
  final Level level;

  /// disk, storage, network, services, system, updates or copies.
  final String subject;
  final String text, action;
  final int? bay;

  /// Judged at this very moment, and not by the hourly check.
  final bool live;
  const Finding(this.level, this.subject, this.text, {this.action = '', this.bay, this.live = true});

  Finding._(Map<String, dynamic> j)
      : level = switch (j['level']) { 'problem' => Level.problem, 'warning' => Level.warning, _ => Level.unknown },
        subject = j['subject'] as String,
        text = j['text'] as String,
        action = _as<String>(j, 'action') ?? '',
        bay = _as<int>(j, 'bay'),
        live = (j['key'] as String).startsWith('live-');

  Finding get beforeTheStop => Finding(Level.unknown, subject, 'Before the last stop: $text', action: action, bay: bay);
}

/// The NAS without its disks: the SSD it starts from, its clock, its last stop.
class Machine {
  final bool? healthy, clockOk;
  final int? errors, wear, temp, size, free;

  /// normal, abrupt or unknown.
  final String? lastStop;

  Machine._(Map<String, dynamic> j)
      : healthy = _as<bool>(j, 'smart_ok'),
        clockOk = _as<bool>(j, 'clock_ok'),
        errors = _as<int>(j, 'media_errors'),
        wear = _as<int>(j, 'wear_percent'),
        temp = _as<int>(j, 'temp_c'),
        size = _as<int>(j, 'size_bytes'),
        free = _as<int>(j, 'free_bytes'),
        lastStop = _as<String>(j, 'last_stop');
}

class Network {
  final int? speed, expected;
  final bool? wakeReady;

  Network._(Map<String, dynamic> j)
      : speed = _as<int>(j, 'speed_mbps'),
        expected = _as<int>(j, 'expected_mbps'),
        wakeReady = _as<bool>(j, 'wake_ready');
}

enum FanMode {
  quiet('Quiet'),
  normal('Normal'),
  cool('Cool');

  final String label;
  const FanMode(this.label);
}

/// The fans, driven by the NAS from its temperatures. The mode only says how eagerly.
class Fan {
  final FanMode? mode;

  /// False when they are left to the BIOS or stuck: the mode has no effect.
  final bool? controlled;
  final List<int>? rpm;

  /// What makes them faster than the slowest speed of the mode, if anything does.
  final String? reason;

  Fan._(Map<String, dynamic> j)
      : mode = FanMode.values.asNameMap()[_as<String>(j, 'mode')],
        controlled = _as<bool>(j, 'controlled'),
        rpm = _as<List>(j, 'rpm')?.cast<int>().toList(),
        reason = j['reason'] == 'none' ? null : _as<String>(j, 'reason');

  String? get speeds => rpm == null || rpm!.isEmpty ? null : '${rpm!.join(' and ')} rpm';
}

class Updates {
  final int? security;
  final bool? restartSafe;

  /// The last time the list of updates was downloaded.
  final DateTime? listed;

  Updates._(Map<String, dynamic> j)
      : security = _as<int>(j, 'security'),
        restartSafe = _as<bool>(j, 'restart_safe'),
        listed = _when(j['last_ok']);
}

class Service {
  final String name;
  final bool active;

  Service._(Map<String, dynamic> j)
      : name = j['name'] as String,
        active = j['active'] as bool;
}

/// Messages to the phone.
class Alerts {
  final DateTime? sent, failed;

  Alerts._(Map<String, dynamic> j)
      : sent = _when(j['last_ok']),
        failed = _when(j['last_failed']);
}

class Copy {
  final String name;
  final int maxDays, size;

  /// Null when it never happened.
  final DateTime? done, failed;

  Copy._(Map<String, dynamic> j)
      : name = j['name'] as String,
        maxDays = j['max_days'] as int,
        size = j['bytes'] as int,
        done = _when(j['last_ok']),
        failed = _when(j['last_failed']);
}

class RestoreTest {
  final DateTime time;
  final bool ok;

  RestoreTest._(Map<String, dynamic> j)
      : time = _time(j['time'])!,
        ok = j['ok'] as bool;
}

class Event {
  final DateTime time;
  final String text;

  /// found, solved, start, stop, alert or info.
  final String kind;

  Event._(Map<String, dynamic> j)
      : time = _time(j['time'])!,
        kind = j['kind'] as String,
        text = j['text'] as String;
}

class Pool {
  final String? state, activity;
  final int? used, free;

  /// How many more disks can fail now without losing a file.
  final int? canLose;
  final int? damaged;

  /// What only the snapshots still hold: deleted or changed files.
  final int? snapshots;
  final List<String> damagedFiles;

  /// Null when unknown; [neverChecked] when there was none.
  final StorageCheck? lastCheck;
  final bool neverChecked;

  Pool._(Map<String, dynamic> j)
      : state = _as<String>(j, 'state'),
        activity = _as<String>(j, 'activity'),
        used = _as<int>(j, 'used_bytes'),
        free = _as<int>(j, 'free_bytes'),
        canLose = _as<int>(j, 'can_lose'),
        damaged = _in<int>(j, 'damaged', 'count'),
        snapshots = _as<int>(j, 'snapshots_bytes'),
        damagedFiles = _in<List>(j, 'damaged', 'files')?.cast<String>().toList() ?? const [],
        lastCheck = _orNone(j['last_check'], StorageCheck._),
        neverChecked = j['last_check'] == 'none';
}

/// Every file read again, and repaired where needed ("scrub").
class StorageCheck {
  final DateTime end;
  final Duration duration;
  final int errors, repaired;

  StorageCheck._(Map<String, dynamic> j)
      : end = _time(j['end'])!,
        duration = Duration(seconds: j['duration_s'] as int),
        errors = j['errors'] as int,
        repaired = j['repaired_bytes'] as int;
}

class Disk {
  final int? bay, temp, errors;
  final String? id, state;

  /// What the disk says of itself, or null from a NAS that does not give it.
  final Readings? readings;

  Disk._(Map<String, dynamic> j)
      : bay = _as<int>(j, 'bay'),
        id = _as<String>(j, 'id'),
        state = _as<String>(j, 'state'),
        temp = _as<int>(j, 'temp_c'),
        errors = _as<int>(j, 'errors'),
        readings = j['read_time'] == null ? null : Readings._(j);

  String get name => bay != null ? 'Disk $bay' : 'Disk ${id ?? 'without a name'}';
  bool get missing => state == 'UNAVAIL' || state == 'REMOVED';
}

class Readings {
  final DateTime time;
  final String model, serial;
  final int size, hours, replaced, waiting, unreadable, cable;

  /// What came in 30 days, or since [newSince] when the NAS knows less.
  final int newSectors, newCable, errors30d;
  final DateTime newSince;

  /// Null when it was never done.
  final DiskTest? shortTest, longTest;
  final String? testRunning;

  Readings._(Map<String, dynamic> j)
      : time = _time(j['read_time'])!,
        model = j['model'] as String,
        serial = j['serial'] as String,
        size = j['size_bytes'] as int,
        hours = j['hours'] as int,
        replaced = j['replaced'] as int,
        waiting = j['waiting'] as int,
        unreadable = j['unreadable'] as int,
        cable = j['cable'] as int,
        // A bad sector goes from waiting to replaced: the largest rise, not the sum.
        newSectors = ['replaced', 'waiting', 'unreadable'].map((k) => j['new_30d'][k] as int).reduce(max),
        newCable = j['new_30d']['cable'] as int,
        newSince = _time(j['new_since'])!,
        errors30d = j['errors_30d'] as int,
        shortTest = _orNone(j['short_test'], DiskTest._),
        longTest = _orNone(j['long_test'], DiskTest._),
        testRunning = j['test_running'] == 'none' ? null : _as<String>(j, 'test_running');
}

class DiskTest {
  final DateTime time;
  final String result;

  DiskTest._(Map<String, dynamic> j)
      : time = _time(j['time'])!,
        result = j['result'] as String;
}

/// Reply to an order: [refusal] is null when the NAS accepts it.
class OrderReply {
  final String? refusal;
  OrderReply(this.refusal);

  factory OrderReply.parse(String text) => _parse(text, (j) {
        if (j['ok'] is! bool) throw const FormatException('no "ok"');
        return OrderReply(
            j['ok'] ? null : _as<String>(j, 'reason') ?? 'The NAS gave no reason.');
      });
}

T _parse<T>(String text, T Function(Map<String, dynamic>) build) {
  try {
    return build(jsonDecode(text) as Map<String, dynamic>);
  } on TypeError catch (e) {
    throw FormatException('$e');
  }
}

T? _as<T>(Map<String, dynamic> j, String key) => j[key] as T?;

T? _in<T>(Map<String, dynamic> j, String group, String key) => (j[group] as Map<String, dynamic>?)?[key] as T?;

/// "none" means that there is none.
T? _orNone<T>(dynamic v, T Function(Map<String, dynamic>) build) =>
    v == null || v == 'none' ? null : build(v as Map<String, dynamic>);

/// "none" and "never" are no date.
DateTime? _when(dynamic s) => s is String ? null : _time(s);

DateTime? _time(dynamic s) =>
    s == null ? null : DateTime.fromMillisecondsSinceEpoch((s as int) * 1000);

/// From the best to the worst.
enum Level { good, warning, unknown, problem }

Level worst(Iterable<Level> levels) => levels.fold(Level.good, (a, b) => b.index > a.index ? b : a);

/// One sentence on the whole NAS, with the reasons when it is not all well.
class Verdict {
  final String sentence;

  /// The worst first.
  final List<Finding> findings;

  /// Bays whose disk has no known state, whatever the reason.
  final Set<int?> _dark;
  Verdict._(this.sentence, this.findings, this._dark);

  Level get level => worst(findings.map((f) => f.level));
  Level bay(int? bay) =>
      worst([if (_dark.contains(bay)) Level.unknown, ...findings.where((f) => f.bay == bay).map((f) => f.level)]);
  Level subject(String subject) => worst(findings.where((f) => f.subject == subject).map((f) => f.level));

  /// "All is well" only when everything was checked, recently, and is fine.
  factory Verdict.of(Status s) {
    final checked = s.problemsChecked, started = s.started;
    final age = checked == null ? null : s.time.difference(checked);
    final beforeStart = checked != null && started != null && checked.isBefore(started);
    final (stale, why) = checked == null || started == null || beforeStart
        ? ('Not checked since the start', 'The NAS checks itself just after it starts.')
        : age! > const Duration(hours: 2) || age < const Duration(minutes: -1)
            ? ('The last check is too old', 'The NAS should check itself every hour.')
            : (null, '');

    final all = [
      for (final f in s.findings ?? _judge(s)) beforeStart && !f.live ? f.beforeTheStop : f,
    ];
    if (stale != null) all.add(Finding(Level.unknown, 'services', why));
    // What the NAS did not notice that it does not know.
    if (all.isEmpty) all.addAll(_unknown(s));
    all.sort((a, b) => b.level.index - a.level.index);

    final n = all.where((f) => f.level == Level.problem).length;
    return Verdict._(
        switch (worst(all.map((f) => f.level))) {
          Level.problem => n == 1 ? 'One problem' : '$n problems',
          Level.unknown => stale ?? 'Not everything could be checked',
          Level.warning => all.length == 1 ? 'One thing to look at' : '${all.length} things to look at',
          Level.good => 'All is well',
        },
        all,
        {for (final d in s.disks ?? const <Disk>[]) if (d.state == null) d.bay});
  }
}

/// For a NAS that does not judge itself: it only gives sentences.
List<Finding> _judge(Status s) => s.judgesItself
    ? const []
    : [
        for (final p in s.problems ?? const <String>[]) Finding(Level.problem, 'system', p, live: false),
        if (s.pool?.state case final state? when state != 'ONLINE')
          Finding(Level.problem, 'storage', 'The storage ${_zfsState(state)}.'),
        for (final d in s.disks ?? const <Disk>[])
          if (_fault(d, s.tempAlert) case final fault?) Finding(Level.problem, 'disk', fault, bay: d.bay),
      ];

List<Finding> _unknown(Status s) => [
      if (s.judgesItself ? s.findings == null : s.problems == null)
        const Finding(Level.unknown, 'services', 'The list of problems is unknown.'),
      if (s.pool?.state == null) const Finding(Level.unknown, 'storage', 'The state of the storage is unknown.'),
      if (s.disks?.isEmpty ?? true) const Finding(Level.unknown, 'disk', 'The disks are unknown.'),
      if (s.tempAlert == null) const Finding(Level.unknown, 'disk', 'The temperature limit is unknown.'),
      for (final d in s.disks ?? const <Disk>[])
        if (d.state == null || d.errors == null)
          Finding(Level.unknown, 'disk', '${d.name}: state unknown.', bay: d.bay)
        else if (d.temp == null)
          Finding(Level.unknown, 'disk', '${d.name}: temperature unknown.', bay: d.bay),
    ];

/// The states of ZFS, in plain words.
String _zfsState(String state) => switch (state) {
      'DEGRADED' => 'works, but without all its protection',
      'FAULTED' => 'has failed',
      'UNAVAIL' || 'REMOVED' => 'is missing',
      _ => 'is ${state.toLowerCase()}',
    };

String? _fault(Disk d, int? limit) {
  if (d.state case final state? when state != 'ONLINE') return '${d.name} ${_zfsState(state)}.';
  if (d.errors case final n? when n > 0) return '${d.name} has $n ${n == 1 ? 'error' : 'errors'}.';
  if (d.temp case final t? when limit != null && t >= limit) return '${d.name} is hot: $t °C.';
  return null;
}
