import 'package:flutter/material.dart';

import '../controller.dart';
import '../protocol.dart';
import 'parts.dart';
import 'theme.dart';

void openDisk(BuildContext context, NasController nas, int bay) =>
    Navigator.push(context, MaterialPageRoute(builder: (_) => DiskPage(nas, bay)));

void openStorage(BuildContext context, NasController nas) =>
    Navigator.push(context, MaterialPageRoute(builder: (_) => StoragePage(nas)));

/// A page on the last status. When the NAS stops answering, the page stays, grey and dated.
class _Detail extends StatefulWidget {
  final NasController nas;
  final String title;
  final Widget Function(Status, Verdict)? top;
  final List<Widget> Function(Status, Verdict) body;
  const _Detail(this.nas, this.title, {this.top, required this.body});

  @override
  State<_Detail> createState() => _DetailState();
}

class _DetailState extends State<_Detail> {
  Status? _last;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.title), titleSpacing: 0),
        body: SafeArea(
          child: ListenableBuilder(
            listenable: widget.nas,
            builder: (context, _) {
              final now = widget.nas.work == Work.waking ? null : widget.nas.status;
              final s = _last = now ?? _last;
              if (s == null) return const SizedBox();
              final v = Verdict.of(s);
              return SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, Gap.s, 20, Gap.xxl),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      if (now == null)
                        Panel(
                            child: Text('The NAS does not answer. This is what it said ${at(s.time, DateTime.now())}.',
                                style: Theme.of(context).textTheme.bodyLarge)),
                      if (now == null) const SizedBox(height: Gap.l),
                      _greyed(
                        now == null,
                        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          if (widget.top case final top?) ...[top(s, v), const SizedBox(height: Gap.xl)],
                          for (final (i, w) in widget.body(s, v).indexed) ...[if (i > 0) const SizedBox(height: Gap.l), w],
                        ]),
                      ),
                    ]),
                  ),
                ),
              );
            },
          ),
        ),
      );

  Widget _greyed(bool grey, Widget child) => ColorFiltered(
        colorFilter: grey
            ? const ColorFilter.matrix([
                .18, .61, .06, 0, 0, //
                .18, .61, .06, 0, 0,
                .18, .61, .06, 0, 0,
                0, 0, 0, 1, 0,
              ])
            : const ColorFilter.mode(Colors.transparent, BlendMode.dst),
        child: child,
      );
}

/// What a trouble with a disk or the storage means for the files.
String? _safety(Pool? p) {
  final n = p?.canLose;
  if (n == null || (p!.damaged ?? 0) > 0 || (p.state != 'ONLINE' && p.state != 'DEGRADED')) return null;
  return n == 0
      ? 'Your files are still there, but one more disk failure would lose them.'
      : 'Your files are safe: the storage survives ${n == 1 ? 'one disk failure' : '$n disk failures'}.';
}

class DiskPage extends StatefulWidget {
  final NasController nas;
  final int bay;
  const DiskPage(this.nas, this.bay, {super.key});

  @override
  State<DiskPage> createState() => _DiskPageState();
}

class _DiskPageState extends State<DiskPage> {
  late int _bay = widget.bay;

  @override
  Widget build(BuildContext context) => _Detail(
        widget.nas,
        'Disk $_bay',
        top: (s, v) => Row(children: [
          for (final (i, d) in (s.disks ?? const <Disk>[]).indexed) ...[
            if (i > 0) const SizedBox(width: Gap.s),
            Expanded(child: _BayButton(d.bay, v.bay(d.bay), d.bay == _bay, () => setState(() => _bay = d.bay ?? _bay))),
          ],
        ]),
        body: _body,
      );

  List<Widget> _body(Status s, Verdict v) {
    final d = s.disks?.where((d) => d.bay == _bay).firstOrNull;
    if (d == null) return const [Headline('Nothing known about this bay', [], level: Level.unknown)];
    final level = v.bay(_bay), found = v.findings.where((f) => f.bay == _bay).toList();
    return [
      Headline(
          d.missing
              ? 'Missing'
              : switch (level) {
                  Level.good => 'Healthy',
                  Level.warning => 'To look at',
                  Level.unknown => 'Not everything is known',
                  Level.problem => 'In trouble',
                },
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
}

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

class StoragePage extends StatelessWidget {
  final NasController nas;
  const StoragePage(this.nas, {super.key});

  @override
  Widget build(BuildContext context) => _Detail(nas, 'Storage', body: (s, v) {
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
            Fact('Last snapshot', s.lastSnapshot == null ? 'Unknown' : ago(s.time.difference(s.lastSnapshot!)),
                level: s.lastSnapshot == null ? Level.unknown : Level.good,
                note: 'A picture of your files, to get back what was deleted or changed by mistake.'),
          ]),
        ];
      });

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
}
