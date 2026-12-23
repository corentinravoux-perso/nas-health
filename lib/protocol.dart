import 'dart:convert';

/// The replies of the NAS. A value the NAS does not know is null here too, and
/// a reply of the wrong shape throws a [FormatException].
class Status {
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

  Status._(Map<String, dynamic> j)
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
        restartNeeded = _as<bool>(j, 'restart_needed');

  factory Status.parse(String text) => _parse(text, (j) {
        if (j['version'] != 1) throw FormatException('version ${j['version']}');
        return Status._(j);
      });

  DateTime? get started => uptime == null ? null : time.subtract(uptime!);
}

class Pool {
  final String? state, activity;
  final int? used, free;

  Pool._(Map<String, dynamic> j)
      : state = _as<String>(j, 'state'),
        activity = _as<String>(j, 'activity'),
        used = _as<int>(j, 'used_bytes'),
        free = _as<int>(j, 'free_bytes');
}

class Disk {
  final int? bay, temp, errors;
  final String? id, state;

  Disk._(Map<String, dynamic> j)
      : bay = _as<int>(j, 'bay'),
        id = _as<String>(j, 'id'),
        state = _as<String>(j, 'state'),
        temp = _as<int>(j, 'temp_c'),
        errors = _as<int>(j, 'errors');

  String get name => bay != null ? 'Disk $bay' : 'Disk ${id ?? 'without a name'}';
}

/// Reply to `poweroff`: [refusal] is null when the NAS switches off.
class PoweroffReply {
  final String? refusal;
  PoweroffReply(this.refusal);

  factory PoweroffReply.parse(String text) => _parse(text, (j) {
        if (j['ok'] is! bool) throw const FormatException('no "ok"');
        return PoweroffReply(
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

DateTime? _time(dynamic s) =>
    s == null ? null : DateTime.fromMillisecondsSinceEpoch((s as int) * 1000);

enum Level { good, unsure, bad }

/// One sentence on the whole NAS, with the reasons when it is not all well.
class Verdict {
  final Level level;
  final String sentence;
  final List<String> lines;
  const Verdict(this.level, this.sentence, [this.lines = const []]);

  /// "All is well" only when everything was checked, recently, and is fine.
  factory Verdict.of(Status s) {
    final checked = s.problemsChecked, started = s.started;
    final beforeStart = checked != null && started != null && checked.isBefore(started);
    final reported = s.problems ?? const <String>[];

    final faults = [
      if (!beforeStart) ...reported,
      if (s.pool?.state case final state? when state != 'ONLINE') 'The storage ${zfsState(state)}.',
      for (final d in s.disks ?? const <Disk>[]) ?diskFault(d, s.tempAlert),
    ];
    if (faults.isNotEmpty) {
      return Verdict(Level.bad, faults.length == 1 ? 'One problem' : '${faults.length} problems', faults);
    }

    if (checked == null || started == null || beforeStart) {
      return Verdict(Level.unsure, 'Not checked since the start', [
        'The NAS checks itself a few minutes after it starts.',
        for (final p in reported) 'Before the last stop: $p',
      ]);
    }
    final age = s.time.difference(checked);
    if (age > const Duration(hours: 2) || age < const Duration(minutes: -1)) {
      return Verdict(Level.unsure, 'The last check is too old', ['The NAS should check itself every hour.']);
    }

    final disks = s.disks ?? const <Disk>[];
    final unknown = [
      if (s.problems == null) 'The list of problems is unknown.',
      if (s.pool?.state == null) 'The state of the storage is unknown.',
      if (disks.isEmpty) 'The disks are unknown.',
      if (s.tempAlert == null) 'The temperature limit is unknown.',
      for (final d in disks)
        if (d.state == null || d.errors == null)
          '${d.name}: state unknown.'
        else if (d.temp == null)
          '${d.name}: temperature unknown.',
    ];
    if (unknown.isNotEmpty) return Verdict(Level.unsure, 'Not everything could be checked', unknown);
    return const Verdict(Level.good, 'All is well');
  }
}

/// The states of ZFS, in plain words.
String zfsState(String state) => switch (state) {
      'ONLINE' => 'is online',
      'DEGRADED' => 'works, but without all its protection',
      'FAULTED' => 'has failed',
      'UNAVAIL' || 'REMOVED' => 'is missing',
      _ => 'is ${state.toLowerCase()}',
    };

/// What is wrong with a disk, or null.
String? diskFault(Disk d, int? limit) {
  if (d.state case final state? when state != 'ONLINE') return '${d.name} ${zfsState(state)}.';
  if (d.errors case final n? when n > 0) return '${d.name} has $n ${n == 1 ? 'error' : 'errors'}.';
  if (d.temp case final t? when limit != null && t >= limit) return '${d.name} is hot: $t °C.';
  return null;
}
