import 'package:flutter/material.dart';

import '../controller.dart';
import '../protocol.dart';
import 'fan_panel.dart';
import 'parts.dart';
import 'theme.dart';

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
            padding: const EdgeInsets.fromLTRB(20, Gap.s, 20, Gap.xxl),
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

/// What a place says, from the last status. When the NAS stops answering, it stays, grey and dated.
class Detail extends StatelessWidget {
  final NasController nas;
  final Place place;
  final void Function(Place) onPlace;

  /// On a computer: panels in two columns.
  final bool wide;
  const Detail(this.nas, this.place, {super.key, required this.onPlace, this.wide = false});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: nas,
        builder: (context, _) {
          final now = nas.work == Work.waking ? null : nas.status, s = now ?? nas.last;
          if (s == null) return const SizedBox();
          final v = Verdict.of(s);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (now == null) ...[
              if (wide || nas.trouble == null)
                Text('What the NAS said ${at(s.time, DateTime.now())}.',
                    style: Theme.of(context).textTheme.bodyLarge!.copyWith(color: Palette.muted))
              else
                Panel(
                  child: Text('The NAS does not answer. This is what it said ${at(s.time, DateTime.now())}.',
                      style: Theme.of(context).textTheme.bodyLarge)),
              const SizedBox(height: Gap.l),
            ],
            Greyed(
              now == null,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (place.subject == Subject.disk) ...[
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: wide ? 420 : double.infinity),
                    child: Row(children: [
                      for (final (i, d) in (s.disks ?? const <Disk>[]).indexed) ...[
                        if (i > 0) const SizedBox(width: Gap.s),
                        Expanded(
                            child: _BayButton(d.bay, v.bay(d.bay), d.bay == place.bay,
                                () => onPlace((subject: Subject.disk, bay: d.bay)))),
                      ],
                    ]),
                  ),
                  const SizedBox(height: Gap.xl),
                ],
                ..._arranged(switch (place.subject) {
                  Subject.disk => _disk(s, v, place.bay),
                  Subject.storage => _storage(context, s, v),
                  Subject.copies => _copies(s, v),
                  Subject.system => _system(s, v, fans: s.fan == null ? null : FanPanel(nas, s.fan!)),
                  Subject.journal => _journal(context, s),
                }),
              ]),
            ),
          ]);
        },
      );

  List<Widget> _arranged(List<Widget> all) {
    List<Widget> spaced(Iterable<Widget> list) => [
          for (final (i, w) in list.indexed) ...[if (i > 0) const SizedBox(height: Gap.l), w]
        ];
    Widget column(Iterable<Widget> list) =>
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: spaced(list));
    Widget readable(Widget w) =>
        Align(alignment: Alignment.topLeft, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 720), child: w));

    if (!wide) return spaced(all);
    if (place.subject == Subject.journal) return [readable(column(all))];
    final top = all.where((w) => w is Headline || w is Findings), rest = all.where((w) => !top.contains(w)).toList();
    return spaced([
      ...top,
      if (rest.length == 1)
        readable(rest.single)
      else
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final side in [0, 1]) ...[
            if (side == 1) const SizedBox(width: Gap.l),
            Expanded(child: column([for (final (i, w) in rest.indexed) if (i % 2 == side) w])),
          ],
        ]),
    ]);
  }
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

List<Widget> _disk(Status s, Verdict v, int? bay) {
  final d = s.disks?.where((d) => d.bay == bay).firstOrNull;
  if (d == null) return const [Headline('Nothing known about this bay', [], level: Level.unknown)];
  final level = v.bay(bay), found = v.findings.where((f) => f.bay == bay).toList();
  return [
    Headline(
        d.missing
            ? 'Missing'
            : wordOf(level),
        [if (level == Level.warning || level == Level.problem) ?_safety(s.pool)],
        level: level,
        trailing: d.temp == null ? null : '${d.temp} °C'),
    if (found.isNotEmpty) Findings(found),
    if (d.readings case final r?) ...[_Wear(r, s.time), _facts(d, r, s.time)] else _old(d),
  ];
}

Widget _facts(Disk d, Readings r, DateTime now) {
  String test(DiskTest? t) => t == null ? 'none' : '${t.result}, ${shortDate(t.time, now)}';
  return Facts([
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
  ]);
}

Widget _old(Disk d) => Facts([
      Fact('Read and write errors', '${d.errors ?? 'Unknown'}'),
      const Fact('More', 'Not given', note: 'The scripts of this NAS are older than this app, or have not read the disk yet.'),
    ]);

/// A small tray, as on the drawing of the NAS.
class _BayButton extends StatelessWidget {
  final int? bay;
  final Level level;
  final bool chosen;
  final VoidCallback onTap;
  const _BayButton(this.bay, this.level, this.chosen, this.onTap);

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Disk $bay, ${switch (level) {
          Level.good => 'healthy',
          Level.warning => 'to look at',
          Level.unknown => 'not everything is known',
          Level.problem => 'in trouble',
        }}',
        selected: chosen,
        button: true,
        excludeSemantics: true,
        child: OutlinedButton(
          onPressed: onTap,
          style: ButtonStyle(
            padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: Gap.s)),
            backgroundColor: WidgetStatePropertyAll(chosen ? Palette.raised : Palette.ground),
            side: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.focused)
                ? const BorderSide(color: Palette.focus, width: 2)
                : BorderSide(color: chosen ? Palette.ink : Palette.line, width: chosen ? 1.5 : 1)),
          ),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text('$bay', style: TextStyle(color: chosen ? Palette.ink : Palette.muted, fontFeatures: tabular)),
            const SizedBox(width: Gap.s),
            level == Level.good
                ? Container(
                    width: 8, height: 8, decoration: const BoxDecoration(color: Palette.good, shape: BoxShape.circle))
                : LevelIcon(level, size: 16),
          ]),
        ),
      );
}

/// The numbers that announce the end of a disk.
class _Wear extends StatelessWidget {
  final Readings r;
  final DateTime now;
  const _Wear(this.r, this.now);

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final known = now.difference(r.newSince) >= const Duration(days: 29);
    String fresh(int n) => '${n == 0 ? 'None' : n} new ${known ? 'in 30 days' : 'since ${date(r.newSince, now)}'}';

    Widget figure(int n, String name) => Expanded(
          child: MergeSemantics(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('$n', style: text.headlineMedium!.copyWith(fontFeatures: tabular)),
              FittedBox(fit: BoxFit.scaleDown, child: Text(name, style: text.bodyMedium)),
            ]),
          ),
        );
    Widget news(int n, Level level, String meaning) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            if (n > 0) Padding(padding: const EdgeInsets.only(right: 6), child: LevelIcon(level, size: 18)),
            Expanded(
                child: Text(fresh(n),
                    style: text.bodyLarge!.copyWith(fontWeight: FontWeight.w600, color: n > 0 ? Palette.of(level) : null))),
          ]),
          const SizedBox(height: 2),
          Text(meaning, style: text.bodyMedium),
        ]);

    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Bad sectors', style: text.titleMedium),
        const SizedBox(height: Gap.m),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          figure(r.replaced, 'Replaced'),
          const SizedBox(width: Gap.s),
          figure(r.waiting, 'Waiting'),
          const SizedBox(width: Gap.s),
          figure(r.unreadable, 'Unreadable'),
        ]),
        const SizedBox(height: Gap.m),
        news(r.newSectors, Level.problem,
            'Small areas that no longer hold data. A few old ones are harmless; new ones announce a failure.'),
        const Padding(padding: EdgeInsets.symmetric(vertical: Gap.l), child: Divider()),
        Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Expanded(child: Text('Cable errors', style: text.titleMedium)),
          Text('${r.cable}', style: text.headlineMedium!.copyWith(fontFeatures: tabular)),
        ]),
        const SizedBox(height: Gap.xs),
        news(r.newCable, Level.warning, 'Data garbled between the disk and the NAS: a bad contact, not a bad disk.'),
      ]),
    );
  }
}

List<Widget> _storage(BuildContext context, Status s, Verdict v) {
  final p = s.pool, text = Theme.of(context).textTheme, level = v.subject('storage');
  final found = v.findings.where((f) => f.subject == 'storage').toList();
  final used = p?.used, free = p?.free, check = p?.lastCheck, damaged = p?.damaged ?? 0;
  final survives = p?.canLose == null ? null : count(p!.canLose!, 'disk failure').replaceFirst('1 ', 'one ');
  return [
    Headline(
        p?.canLose == 0
            ? 'No protection left'
            : switch (level) {
                Level.good => survives == null ? 'Healthy' : 'Survives $survives',
                Level.warning => 'To look at',
                Level.unknown => 'Not everything is known',
                Level.problem => 'In trouble',
              },
        [
          if (p?.canLose == 0)
            ?_safety(p)
          else if (level != Level.good && survives != null)
            'The storage survives $survives.',
        ],
        level: p?.canLose == 0 ? Level.problem : level),
    if (p?.activity case final a?) Panel(child: Text('$a.', style: text.bodyLarge!.copyWith(fontFeatures: tabular))),
    if (found.isNotEmpty) Findings(found),
    if (damaged > 0) _damaged(text, damaged, p!.damagedFiles),
    Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(free == null || used == null ? 'Free space unknown' : '${bytes(free)} free',
            style: text.headlineMedium!.copyWith(fontFeatures: tabular)),
        if (p != null && free != null && used != null) ...[
          const SizedBox(height: Gap.m),
          SpaceBar(p),
          const SizedBox(height: Gap.s),
          Text('${bytes(used)} used of ${bytes(used + free)}',
              style: text.bodyMedium!.copyWith(fontFeatures: tabular)),
        ],
      ]),
    ),
    Facts([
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
  ];
}

Widget _damaged(TextTheme text, int n, List<String> files) => Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(count(n, 'damaged file'), style: text.titleMedium),
        const SizedBox(height: Gap.s),
        if (files.isEmpty) Text('Their names are unknown. On the NAS: sudo zpool status -v', style: text.bodyMedium),
        for (final f in files)
          Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: SelectableText(f, style: mono)),
        if (files.isNotEmpty && files.length < n) Text('And ${n - files.length} more.', style: text.bodyMedium),
      ]),
    );

List<Widget> _copies(Status s, Verdict v) {
  final copies = s.copies ?? const <Copy>[], level = v.subject('copies'), test = s.restoreTest;
  final found = v.findings.where((f) => f.subject == 'copies').toList();
  return [
    copies.isEmpty
        ? const Headline('None outside the NAS', [
            'The storage survives a broken disk, and snapshots bring back what was deleted by mistake. '
                'A theft, a fire or a lightning strike takes everything: only a copy elsewhere helps.',
          ])
        : Headline(level == Level.good ? 'Up to date' : wordOf(level), const [], level: level),
    if (found.isNotEmpty) Findings(found),
    Facts([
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
  ];
}

Widget _snapshot(Status s) => Fact('Last snapshot', s.lastSnapshot == null ? 'Unknown' : ago(s.time.difference(s.lastSnapshot!)),
    level: s.lastSnapshot == null ? Level.unknown : Level.good,
    note: 'A picture of your files, to get back what was deleted or changed by mistake.');

/// Yes, no or unknown.
Fact _yes(String name, bool? value, {String yes = 'Yes', String no = 'No', Level ifNot = Level.warning, String? note}) =>
    Fact(name, value == null ? 'Unknown' : value ? yes : no,
        level: value == null ? Level.unknown : value ? Level.good : ifNot, note: note);

List<Widget> _system(Status s, Verdict v, {Widget? fans}) {
  const subjects = ['system', 'network', 'services', 'updates'];
  final found = v.findings.where((f) => subjects.contains(f.subject)).toList();
  final level = worst(found.map((f) => f.level)), now = s.time;
  final m = s.machine, n = s.network, u = s.updates, a = s.alerts, services = s.services;
  final waiting = s.updatesPending, started = s.started;
  final alertFailed = a?.failed != null && (a!.sent == null || a.failed!.isAfter(a.sent!));
  return [
    Headline(level == Level.good ? 'All in order' : wordOf(level), const [], level: level),
    if (found.isNotEmpty) Findings(found),
    ?fans,
    Facts([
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
    ]),
    if (n != null)
      Facts([
        Fact('Network', n.speed == null ? 'Unknown' : speed(n.speed!),
            level: n.speed == null
                ? Level.unknown
                : n.expected != null && n.speed! < n.expected!
                    ? Level.warning
                    : Level.good,
            note: n.expected == null ? null : 'Up to ${speed(n.expected!)} expected.'),
        _yes('Can be woken up', n.wakeReady, note: 'From this app, after a switch-off.'),
      ]),
    Facts([
      Fact('Updates', switch (waiting) { null => 'Unknown', 0 => 'None waiting', final n => '$n waiting' },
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
    ]),
    if (services != null)
      Facts([
        for (final x in services)
          _yes(x.name, x.active,
              yes: 'Running',
              no: 'Stopped',
              ifNot: worst([Level.warning, ...found.where((f) => f.text.startsWith(x.name)).map((f) => f.level)])),
        if (a != null)
          Fact('Phone alerts', a.sent == null ? 'None sent yet' : 'Last one ${at(a.sent!, now)}',
              level: alertFailed ? Level.warning : Level.good,
              note: alertFailed ? 'One could not be sent ${at(a.failed!, now)}.' : null),
      ]),
  ];
}

/// By day, the latest first.
List<Widget> _journal(BuildContext context, Status s) {
  final text = Theme.of(context).textTheme, events = (s.events ?? const <Event>[]).reversed.toList();
  if (events.isEmpty) return const [Headline('Nothing yet', ['The NAS notes here what happens to it.'])];
  final days = <String, List<Event>>{};
  for (final e in events) {
    final day = DateUtils.isSameDay(e.time, s.time)
        ? 'Today'
        : DateUtils.isSameDay(e.time, s.time.subtract(const Duration(days: 1)))
            ? 'Yesterday'
            : date(e.time, s.time);
    (days[day] ??= []).add(e);
  }
  return [
    for (final MapEntry(key: day, value: events) in days.entries)
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Semantics(header: true, child: Text(day, style: text.titleMedium)),
        const SizedBox(height: Gap.s),
        Facts([
          for (final e in events)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 11),
              child: MergeSemantics(
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(clock(e.time), style: text.bodyMedium!.copyWith(height: 1.5, fontFeatures: tabular)),
                  const SizedBox(width: Gap.m),
                  Padding(padding: const EdgeInsets.only(top: 2), child: _eventIcon(e.kind)),
                  const SizedBox(width: 10),
                  Expanded(child: Text(e.kind == 'solved' ? 'Solved: ${e.text}' : e.text, style: text.bodyLarge)),
                ]),
              ),
            ),
        ]),
      ]),
  ];
}

Widget _eventIcon(String kind) {
  final (icon, color) = switch (kind) {
    'found' || 'alert' => (Icons.error_outline_rounded, Palette.ink),
    'solved' => (Icons.check_rounded, Palette.ink),
    'start' || 'stop' => (Icons.power_settings_new_rounded, Palette.muted),
    _ => (Icons.info_outline_rounded, Palette.muted),
  };
  return Icon(icon, size: 18, color: color);
}
