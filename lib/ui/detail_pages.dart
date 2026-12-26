import 'package:flutter/material.dart';

import '../controller.dart';
import '../look/look.dart';
import '../protocol.dart';
import 'fan_panel.dart';
import 'parts.dart';

enum Subject { disk, storage, copies, system, journal }

/// A page of the app: a subject, and which disk.
typedef Place = ({Subject subject, int? bay});

/// The page that says more about a finding, if there is one.
Place? placeOf(Finding f, Status s) => f.bay != null
    ? (subject: Subject.disk, bay: f.bay)
    : switch (f.subject) {
        'storage' => (subject: Subject.storage, bay: null),
        'copies' => (subject: Subject.copies, bay: null),
        // An old NAS says nothing more about these.
        'system' || 'network' || 'services' || 'updates' when s.machine != null => (subject: Subject.system, bay: null),
        _ => null,
      };

String titleOf(Place p) => switch (p.subject) {
      Subject.disk => 'Disk ${p.bay}',
      Subject.storage => 'Storage',
      Subject.copies => 'Copies',
      Subject.system => 'System',
      Subject.journal => 'Journal',
    };

/// A place on the whole screen.
class DetailPage extends StatefulWidget {
  final NasController nas;
  final Place place;
  const DetailPage(this.nas, this.place, {super.key});

  @override
  State<DetailPage> createState() => _DetailPageState();
}

class _DetailPageState extends State<DetailPage> {
  late Place _place = widget.place;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(titleOf(_place)), titleSpacing: 0),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, LookSpace.s, 22, LookSpace.xxl),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Detail(widget.nas, _place, onPlace: (p) => setState(() => _place = p)),
              ),
            ),
          ),
        ),
      );
}

/// What a page says: the state in a few words, what explains it, what is wrong, then its groups.
class _Told {
  final String state;
  final String? text, trailing;
  final Level? level;
  final List<Finding> findings;

  /// On a computer, side by side; on a phone, one under the other.
  final List<Widget> left, right;
  const _Told(this.state,
      {this.text, this.trailing, this.level, this.findings = const [], this.left = const [], this.right = const []});
}

/// What a place says, from the last status. When the NAS stops answering, it stays, grey and dated.
class Detail extends StatelessWidget {
  final NasController nas;
  final Place place;
  final void Function(Place) onPlace;

  /// On a computer: the buttons beside the title, and what the NAS is doing under it.
  final List<Widget>? actions;
  final List<Widget> under;
  const Detail(this.nas, this.place, {super.key, required this.onPlace, this.actions, this.under = const []});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: nas,
        builder: (context, _) {
          final now = nas.work == Work.waking ? null : nas.status, s = now ?? nas.last, wide = actions != null;
          if (s == null) return const SizedBox();
          final v = Verdict.of(s), muted = context.words.bodyMedium!.copyWith(color: context.look.muted);
          // Told where it is drawn: what is old is written in grey.
          _Told tell(BuildContext context) => switch (place.subject) {
            Subject.disk => _disk(context, s, v, place.bay),
            Subject.storage => _storage(context, s, v),
            Subject.copies => _copies(s, v),
            Subject.system => _system(s, v, fans: s.fan == null ? null : FanPanel(nas, s.fan!)),
            Subject.journal => _journal(context, s),
          };
          final journal = place.subject == Subject.journal && (s.events?.isNotEmpty ?? false);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (wide) ...[
              Old(
                now == null,
                child: Builder(builder: (context) {
                  final told = tell(context);
                  return Head(titleOf(place),
                      level: told.level,
                      light: told.level != null,
                      note: journal ? null : [told.state, ?told.trailing].join(', '),
                      actions: actions!);
                }),
              ),
              ...under,
            ],
            if (now == null)
              Padding(
                padding: EdgeInsets.only(top: wide ? LookSpace.m : 0, bottom: wide ? 0 : LookSpace.l),
                child: Text(
                    '${wide || nas.trouble == null ? 'What the NAS said' : 'The NAS does not answer. This is what it said'} '
                    '${at(s.time, DateTime.now())}.',
                    style: muted),
              ),
            Old(
              now == null,
              child: Builder(builder: (context) {
                final told = tell(context);
                return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (place.subject == Subject.disk)
                    Padding(
                      padding: EdgeInsets.only(top: wide ? LookSpace.l : 0, bottom: wide ? 0 : LookSpace.l),
                      child: _bays(s, v),
                    ),
                  if (!wide && !journal)
                    Headline(told.state, told.text,
                        level: told.level, light: told.level != null, trailing: told.trailing)
                  else if (told.text case final text?)
                    Padding(
                        padding: const EdgeInsets.only(top: LookSpace.m),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 720), child: Text(text, style: muted)),
                        )),
                  if (told.findings.isNotEmpty)
                    Padding(padding: const EdgeInsets.only(top: 18), child: Findings(told.findings)),
                  SizedBox(height: journal && !wide ? 0 : LookSize.pageTop),
                  if (wide && told.right.isNotEmpty)
                    Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 56, children: [
                      Expanded(child: _column(told.left)),
                      Expanded(child: _column(told.right)),
                    ])
                  else
                    Align(
                      alignment: Alignment.topLeft,
                      child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 720),
                          child: _column([...told.left, ...told.right])),
                    ),
                ]);
              }),
            ),
          ]);
        },
      );

  Widget _column(List<Widget> groups) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: LookSize.pageTop, children: groups);

  /// The four disks side by side, each with its light: the one on this page is chosen.
  /// LookTabs has only words; a row of the menu has a sign at its end.
  Widget _bays(Status s, Verdict v) => Align(
        alignment: Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Row(spacing: LookSpace.xs, children: [
            for (final d in s.disks ?? const <Disk>[])
              Expanded(
                child: Semantics(
                  label: 'Disk ${d.bay}, ${v.bay(d.bay) == Level.unknown ? 'not everything is known' : wordOf(v.bay(d.bay)).toLowerCase()}',
                  selected: d.bay == place.bay,
                  button: true,
                  onTap: () => onPlace((subject: Subject.disk, bay: d.bay)),
                  excludeSemantics: true,
                  child: LookMenu('${d.bay ?? '?'}',
                      on: d.bay == place.bay,
                      end: v.bay(d.bay) == Level.good ? const Light(Level.good, size: 8) : Sign(v.bay(d.bay)),
                      onTap: () => onPlace((subject: Subject.disk, bay: d.bay))),
                ),
              ),
          ]),
        ),
      );
}

String wordOf(Level l) => switch (l) {
      Level.good => 'Healthy',
      Level.warning => 'To look at',
      Level.unknown => 'Not everything is known',
      Level.problem => 'In trouble',
    };

/// What a trouble with a disk or the storage means for the files.
String? _safety(Pool? p) {
  final n = p?.canLose;
  if (n == null || (p!.damaged ?? 0) > 0 || (p.state != 'ONLINE' && p.state != 'DEGRADED')) return null;
  return n == 0
      ? 'Your files are still there, but one more disk failure would lose them.'
      : 'Your files are safe: the storage survives ${n == 1 ? 'one disk failure' : '$n disk failures'}.';
}

_Told _disk(BuildContext context, Status s, Verdict v, int? bay) {
  final d = s.disks?.where((d) => d.bay == bay).firstOrNull;
  if (d == null) return const _Told('Nothing known about this bay', level: Level.unknown);
  final level = v.bay(bay), r = d.readings;
  return _Told(
    d.missing ? 'Missing' : wordOf(level),
    text: level == Level.warning || level == Level.problem ? _safety(s.pool) : null,
    level: level,
    trailing: d.temp == null ? null : '${d.temp} °C',
    findings: v.findings.where((f) => f.bay == bay).toList(),
    left: r == null ? [_old(d)] : _wear(context, r, s.time),
    right: [if (r != null) _facts(d, r, s.time)],
  );
}

Widget _facts(Disk d, Readings r, DateTime now) {
  String test(DiskTest? t) => t == null ? 'none' : '${t.result}, ${shortDate(t.time, now)}';
  return Section('Details', Facts(gap: LookSpace.m, [
    Fact('Self-tests', 'Short: ${test(r.shortTest)}\nLong: ${test(r.longTest)}',
        note: r.testRunning == null ? 'The disk checks itself.' : 'One is running: ${r.testRunning}.',
        level: [r.shortTest, r.longTest].any((t) => t?.result == 'failed') ? Level.problem : Level.good),
    Fact('Read and write errors', (d.errors ?? 0) > 0 ? '${d.errors} now' : r.errors30d == 0 ? 'None' : '${r.errors30d}',
        note: 'In the last 30 days: ${r.errors30d == 0 ? 'none' : r.errors30d}.',
        level: (d.errors ?? 0) > 0 ? Level.problem : r.errors30d > 0 ? Level.warning : Level.good),
    Fact('Age', '${thousands(r.hours)} hours', note: '${(r.hours / 8766).toStringAsFixed(1)} years switched on.'),
    Fact('Model', r.model, note: bytes(r.size), selectable: true),
    Fact('Serial number', r.serial, note: 'Printed on its label.', selectable: true),
    Fact('Last read', at(r.time, now).replaceFirst(RegExp('^(at|on) '), ''),
        note: 'The temperature and the state are read each time you ask.'),
  ]));
}

Widget _old(Disk d) => Facts(gap: LookSpace.m, [
      Fact('Read and write errors', '${d.errors ?? 'Unknown'}'),
      const Fact('More', 'Not given', note: 'The scripts of this NAS are older than this app, or have not read the disk yet.'),
    ]);

/// The numbers that announce the end of a disk.
List<Widget> _wear(BuildContext context, Readings r, DateTime now) {
  final known = now.difference(r.newSince) >= const Duration(days: 29), words = context.words;
  final muted = words.bodyMedium!.copyWith(color: context.look.muted);

  Widget figure(int n, String name) => Expanded(
        child: MergeSemantics(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('$n', style: words.displaySmall),
            FittedBox(fit: BoxFit.scaleDown, child: Text(name, style: words.bodySmall)),
          ]),
        ),
      );
  List<Widget> news(int n, Level level, String meaning) => [
        Value('${n == 0 ? 'None' : n} new ${known ? 'in 30 days' : 'since ${date(r.newSince, now)}'}',
            level: n > 0 ? level : Level.good),
        Text(meaning, style: muted),
      ];

  return [
    Section(
      'Bad sectors',
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: LookSpace.s, children: [
          figure(r.replaced, 'Replaced'),
          figure(r.waiting, 'Waiting'),
          figure(r.unreadable, 'Unreadable'),
        ]),
        const SizedBox(height: LookSpace.m),
        ...news(r.newSectors, Level.problem,
            'Small areas that no longer hold data. A few old ones are harmless; new ones announce a failure.'),
      ]),
    ),
    Section(
      'Cable errors',
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('${r.cable}', style: words.displaySmall),
        const SizedBox(height: LookSpace.xs),
        ...news(r.newCable, Level.warning, 'Data garbled between the disk and the NAS: a bad contact, not a bad disk.'),
      ]),
    ),
  ];
}

_Told _storage(BuildContext context, Status s, Verdict v) {
  final p = s.pool, level = v.subject('storage'), check = p?.lastCheck, damaged = p?.damaged ?? 0;
  final survives = p?.canLose == null ? null : count(p!.canLose!, 'disk failure').replaceFirst('1 ', 'one ');
  return _Told(
    p?.canLose == 0
        ? 'No protection left'
        : switch (level) {
            Level.good => survives == null ? 'Healthy' : 'Survives $survives',
            Level.warning => 'To look at',
            Level.unknown => 'Not everything is known',
            Level.problem => 'In trouble',
          },
    text: p?.canLose == 0
        ? _safety(p)
        : level != Level.good && survives != null
            ? 'The storage survives $survives.'
            : null,
    level: p?.canLose == 0 ? Level.problem : level,
    findings: v.findings.where((f) => f.subject == 'storage').toList(),
    left: [
      if (p?.activity case final a?) Text('$a.', style: context.words.titleMedium!.copyWith(fontWeight: LookWeight.normal)),
      if (damaged > 0) _damaged(context, damaged, p!.damagedFiles),
      Space(p),
    ],
    right: [
      Facts(gap: LookSpace.m, [
        if (check != null || (p?.neverChecked ?? false))
          Fact('Last check', check == null ? 'Never' : date(check.end, s.time),
              level: check == null || check.errors == 0 ? Level.good : Level.problem,
              note: check == null
                  ? 'Once a month, the NAS reads every file again.'
                  : '${check.errors == 0 ? 'No error' : count(check.errors, 'error')}, '
                      '${check.repaired == 0 ? 'nothing to repair' : 'some data repaired'}. '
                      'All the data read again in ${span(check.duration)}.'),
        _snapshot(s),
        if (p?.snapshots case final held?)
          Fact('Held by snapshots', bytes(held),
              note: 'Files you deleted or changed. Their space comes back by itself, after up to six months.'),
      ]),
    ],
  );
}

Widget _damaged(BuildContext context, int n, List<String> files) {
  final muted = context.words.bodyMedium!.copyWith(color: context.look.muted);
  return Section(
    count(n, 'damaged file'),
    Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: LookSpace.xs, children: [
      if (files.isEmpty) Copyable('Their names are unknown. On the NAS: sudo zpool status -v', style: muted),
      for (final f in files) Copyable(f, style: context.code),
      if (files.isNotEmpty && files.length < n) Text('And ${n - files.length} more.', style: muted),
    ]),
  );
}

_Told _copies(Status s, Verdict v) {
  final copies = s.copies ?? const <Copy>[], level = v.subject('copies'), test = s.restoreTest;
  final found = v.findings.where((f) => f.subject == 'copies').toList();
  return _Told(
    copies.isEmpty ? 'None outside the NAS' : level == Level.good ? 'Up to date' : wordOf(level),
    text: copies.isEmpty
        ? 'The storage survives a broken disk, and snapshots bring back what was deleted by mistake. '
            'A theft, a fire or a lightning strike takes everything: only a copy elsewhere helps.'
        : null,
    level: copies.isEmpty ? null : level,
    findings: found,
    left: [
      Facts(gap: LookSpace.m, [
        for (final c in copies)
          Fact(c.name, c.done == null ? 'Never done' : ago(s.time.difference(c.done!)),
              level: worst(found.where((f) => f.text.contains(c.name)).map((f) => f.level)),
              note: [
                if (c.size > 0) '${bytes(c.size)}.',
                'Expected every ${c.maxDays == 1 ? 'day' : '${c.maxDays} days'}.',
                if (c.failed case final t?) 'Last failure ${at(t, s.time)}.',
              ].join(' ')),
        Fact('Restore test', test == null ? 'Never done' : '${test.ok ? 'Passed' : 'Failed'}, ${date(test.time, s.time)}',
            level: test == null || test.ok ? Level.good : Level.problem,
            note: 'Files taken back from a copy, to be sure that it is good.'),
        _snapshot(s),
      ]),
    ],
  );
}

Fact _snapshot(Status s) => Fact('Last snapshot', s.lastSnapshot == null ? 'Unknown' : ago(s.time.difference(s.lastSnapshot!)),
    level: s.lastSnapshot == null ? Level.unknown : Level.good,
    note: 'A picture of your files, to get back what was deleted or changed by mistake.');

/// Yes, no or unknown.
Fact _yes(String name, bool? value, {String yes = 'Yes', String no = 'No', Level ifNot = Level.warning, String? note}) =>
    Fact(name, value == null ? 'Unknown' : value ? yes : no,
        level: value == null ? Level.unknown : value ? Level.good : ifNot, note: note);

_Told _system(Status s, Verdict v, {Widget? fans}) {
  const subjects = ['system', 'network', 'services', 'updates'];
  final found = v.findings.where((f) => subjects.contains(f.subject)).toList();
  final level = worst(found.map((f) => f.level)), now = s.time;
  final m = s.machine, n = s.network, u = s.updates, a = s.alerts, services = s.services;
  final waiting = s.updatesPending, started = s.started;
  final alertFailed = a?.failed != null && (a!.sent == null || a.failed!.isAfter(a.sent!));
  final left = <Widget>[
    ?fans,
    Section('Machine', Facts(gap: LookSpace.m, [
      Fact('On since', started == null ? 'Unknown' : at(started, now).replaceFirst(RegExp('^(at|on) '), ''),
          level: started == null ? Level.unknown : Level.good,
          note: switch (m?.lastStop) {
            'normal' => 'The stop before was normal.',
            'abrupt' => 'The stop before was not normal: a power cut or a crash.',
            _ => 'How it stopped before is not known.',
          }),
      if (m != null) ...[
        _yes('System SSD', m.healthy, yes: 'Healthy', no: 'Failing', ifNot: Level.problem,
            note: [
              if (m.wear != null) '${m.wear} % worn',
              if (m.errors != null) m.errors == 0 ? 'no error' : count(m.errors!, 'error'),
              if (m.temp != null) '${m.temp} °C',
              if (m.free != null && m.size != null) '${bytes(m.free!)} free of ${bytes(m.size!)}',
            ].join(', ')),
        _yes('Clock', m.clockOk, yes: 'On time', no: 'Not synchronised'),
      ],
    ])),
    if (n != null)
      Section('Network', Facts(gap: LookSpace.m, [
        Fact('Speed', n.speed == null ? 'Unknown' : speed(n.speed!),
            level: n.speed == null
                ? Level.unknown
                : n.expected != null && n.speed! < n.expected!
                    ? Level.warning
                    : Level.good,
            note: n.expected == null ? null : 'Up to ${speed(n.expected!)} expected.'),
        _yes('Can be woken up', n.wakeReady, note: 'From this app, after a switch-off.'),
      ])),
  ];
  final right = <Widget>[
    Section('Updates', Facts(gap: LookSpace.m, [
      Fact('Waiting', switch (waiting) { null => 'Unknown', 0 => 'None', final n => '$n' },
          level: waiting == null ? Level.unknown : Level.good,
          note: [
            if ((waiting ?? 0) > 0 && u?.security != null)
              u!.security == 0 ? 'None for security.' : '${u.security} for security.',
            'They install themselves.',
            if (u?.listed case final t?) 'List of ${at(t, now).replaceFirst(RegExp('^(at|on) '), '')}.',
          ].join(' ')),
      Fact('Restart', s.restartNeeded == null ? 'Unknown' : s.restartNeeded! ? 'Needed' : 'Not needed',
          level: s.restartNeeded == null ? Level.unknown : Level.good, note: s.restartNeeded == true ? 'To finish some updates.' : null),
      if (u != null)
        _yes('Safe to restart', u.restartSafe,
            ifNot: Level.problem, note: 'The storage driver is ready for the next start.'),
    ])),
    if (services != null)
      Section('Services', Facts([
        for (final x in services)
          _yes(x.name, x.active,
              yes: 'Running',
              no: 'Stopped',
              ifNot: worst([Level.warning, ...found.where((f) => f.text.startsWith(x.name)).map((f) => f.level)])),
        if (a != null)
          Fact('Phone alerts', a.sent == null ? 'None sent yet' : 'Last one ${at(a.sent!, now)}',
              level: alertFailed ? Level.warning : Level.good,
              note: alertFailed ? 'One could not be sent ${at(a.failed!, now)}.' : null),
      ])),
  ];
  return _Told(level == Level.good ? 'All in order' : wordOf(level), level: level, findings: found, left: left, right: right);
}

/// By day, the latest first.
_Told _journal(BuildContext context, Status s) {
  final events = (s.events ?? const <Event>[]).reversed.toList();
  if (events.isEmpty) return const _Told('Nothing yet', text: 'The NAS notes here what happens to it.');
  final days = <String, List<Event>>{};
  for (final e in events) {
    final day = DateUtils.isSameDay(e.time, s.time)
        ? 'Today'
        : DateUtils.isSameDay(e.time, s.time.subtract(const Duration(days: 1)))
            ? 'Yesterday'
            : date(e.time, s.time);
    (days[day] ??= []).add(e);
  }
  return _Told('', left: [
    for (final MapEntry(key: day, value: events) in days.entries)
      Section(
        day,
        Facts([
          for (final e in events)
            Fact(clock(e.time), '',
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (e.kind == 'found' || e.kind == 'alert')
                    Padding(
                      padding: const EdgeInsets.only(top: 2, right: 6),
                      child: Icon(Icons.error_outline_rounded,
                          size: 17, applyTextScaling: true, color: context.old ? context.look.muted : null),
                    ),
                  Expanded(
                      child: Text(e.kind == 'solved' ? 'Solved: ${e.text}' : e.text, style: context.words.bodyMedium)),
                ])),
        ]),
      ),
  ]);
}
