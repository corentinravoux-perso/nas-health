import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../controller.dart';
import '../nas_client.dart';
import '../protocol.dart';
import 'detail_pages.dart';
import 'nas_front.dart';
import 'parts.dart';
import 'settings_page.dart';
import 'theme.dart';

class HomePage extends StatefulWidget {
  final NasController nas;
  const HomePage(this.nas, {super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  NasController get nas => widget.nas;

  /// On a large window, the page shown beside the machine.
  Place? _place;

  void _open(Place p) => Navigator.push(context, MaterialPageRoute(builder: (_) => DetailPage(nas, p)));
  void _beside(Place? p) => setState(() => _place = p);

  void _settings(BuildContext context) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => SettingsPage(nas)));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: nas,
        builder: (context, _) => Scaffold(
          appBar: AppBar(title: const Text('NAS health'), actions: [
            if (nas.work == Work.asking)
              Semantics(
                label: 'Asking the NAS',
                child: const SizedBox.square(
                    dimension: 48,
                    child: Padding(
                        padding: EdgeInsets.all(15),
                        child: CircularProgressIndicator(strokeWidth: 2, color: Palette.muted))),
              )
            else
              IconButton(
                  tooltip: 'Refresh',
                  icon: const Icon(Icons.refresh_rounded),
                  onPressed: nas.work == Work.none ? nas.refresh : null),
            IconButton(
                tooltip: 'Settings', icon: const Icon(Icons.settings_outlined), onPressed: () => _settings(context)),
            const SizedBox(width: Gap.s),
          ]),
          body: SafeArea(
            child: LayoutBuilder(builder: (context, box) => box.maxWidth >= 1000
                    ? _twoPanes(context)
                    : box.maxWidth >= 720
                        ? _wide(context)
                        : _narrow(context)),
          ),
        ),
      );

  Status? get _status => nas.work == Work.waking ? null : nas.status;

  Widget _front(void Function(Place) go, {int? chosen}) => NasFront(
      status: _status,
      chosen: chosen,
      onBay: nas.work == Work.switchingOff ? null : (bay) => go((subject: Subject.disk, bay: bay)),
      power: nas.work == Work.waking
          ? Power.waking
          : _status != null
              ? Power.on
              : Power.off);

  Widget _narrow(BuildContext context) => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Column(children: [
            Expanded(
              child: ListView(padding: const EdgeInsets.fromLTRB(20, Gap.s, 20, Gap.xl), children: [
                _front(_open),
                const SizedBox(height: Gap.xl),
                _body(context),
              ]),
            ),
            if (_action(context) case final button?)
              Padding(
                  padding: const EdgeInsets.fromLTRB(20, Gap.m, 20, 20),
                  child: SizedBox(width: double.infinity, child: button)),
          ]),
        ),
      );

  /// The machine on the left, what it says on the right.
  Widget _wide(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1080),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
                flex: 6,
                child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(28, Gap.l, Gap.l, Gap.xxl),
                    child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 560), child: _front(_open)))),
            Expanded(
              flex: 5,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.xl, 28, Gap.xxl),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  _body(context),
                  if (_action(context) case final button?) ...[const SizedBox(height: Gap.xl), button],
                ]),
              ),
            ),
          ]),
        ),
      );

  /// A computer: the machine and its verdict stay on the left, the pages open on the right.
  Widget _twoPanes(BuildContext context) {
    final place = nas.status == null && nas.last == null ? null : _place;
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1180),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(28, Gap.s, Gap.xl, Gap.xxl),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                _front(_beside, chosen: place?.bay),
                const SizedBox(height: Gap.xl),
                _body(context, go: _beside, lines: false),
                if (_action(context) case final button?) ...[const SizedBox(height: Gap.xl), button],
              ]),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              key: ValueKey(place?.subject),
              padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.s, 28, Gap.xxl),
              child: place == null
                  ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _overview(_beside))
                  : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Row(children: [
                        IconButton(
                            tooltip: 'Back',
                            icon: const Icon(Icons.arrow_back_rounded),
                            onPressed: () => _beside(null)),
                        const SizedBox(width: Gap.xs),
                        Text(titleOf(place), style: Theme.of(context).appBarTheme.titleTextStyle),
                      ]),
                      const SizedBox(height: Gap.s),
                      Detail(nas, place, onPlace: _beside),
                    ]),
            ),
          ),
        ]),
      ),
    );
  }

  /// One state fades into the next.
  Widget _body(BuildContext context, {void Function(Place)? go, bool lines = true}) {
    final say = _say();
    return AnimatedSwitcher(
      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 200),
      switchInCurve: Curves.easeOut,
      layoutBuilder: (now, before) => Stack(alignment: Alignment.topCenter, children: [...before, ?now]),
      child: Column(
          key: ValueKey(say.title), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Headline(say.title, say.lines, level: say.level),
            ..._panels(context, go ?? _open),
            if (lines)
              for (final w in _overview(go ?? _open)) ...[const SizedBox(height: Gap.l), w],
          ]),
    );
  }

  /// The state in one large sentence, then what explains it.
  _Say _say() {
    switch (nas.work) {
      case Work.waking:
        return const _Say('Waking the NAS up', ['The signal is sent. Waiting for an answer.']);
      case Work.switchingOff:
        return const _Say('Switching off', ['Waiting until the NAS stops answering.']);
      case Work.asking || Work.none:
    }
    if (nas.status case final s?) {
      final v = Verdict.of(s);
      return _Say(v.sentence, [_since(s)], level: v.level);
    }
    final t = nas.trouble;
    if (t == null) return const _Say('Asking the NAS', []);
    return switch (t.trouble) {
      Trouble.silent when nas.atHome => _Say('No answer', [
          'The NAS is probably off, or its firewall does not let this device in.',
          if (nas.setup?.mac == null) 'Waking it up from here becomes possible after a first status.',
        ]),
      Trouble.silent => const _Say('No answer from here', [
          'This device is not on the home network, so the NAS may be on or off.',
        ]),
      Trouble.notReady || Trouble.lost => const _Say('Not ready', [
          'The NAS seems to be on, but it closed the connection. Try again in a minute.',
        ], level: Level.unknown),
      Trouble.keyRefused => const _Say('Key refused', [
          'The NAS is on, but does not accept the key of this device.',
        ], level: Level.warning),
      Trouble.otherHost => const _Say('This is not your NAS', [
          'Another machine answers at this address. Nothing was sent to it.',
        ], level: Level.problem),
      Trouble.badReply => const _Say('Reply not understood', [
          'The NAS is on, but its reply makes no sense to this app.',
        ], level: Level.warning),
    };
  }

  String _since(Status s) => [
        if (s.problemsChecked case final c?)
          'Checked by the NAS at ${clock(c)}',
        if (s.uptime case final u?) 'on for ${span(u)}',
      ].join(', ');

  List<Widget> _panels(BuildContext context, void Function(Place) go) {
    final s = _status;
    final v = s == null || nas.work == Work.switchingOff ? null : Verdict.of(s);
    final reply = nas.trouble?.trouble == Trouble.badReply && nas.work != Work.waking ? nas.trouble!.detail ?? '' : null;
    return [
      if (nas.work == Work.waking || nas.work == Work.switchingOff)
        _Elapsed(nas.workStarted!, nas.work == Work.waking ? NasController.wakeLimit : NasController.offLimit)
      else ...[
        if (nas.note case final n?) Panel(
              state: Palette.warning,
              child: SelectableText(n, style: Theme.of(context).textTheme.bodyLarge)),
        if (v != null && v.findings.isNotEmpty) Findings(v.findings, open: (f) => switch (placeOf(f, s!)) { null => null, final p => () => go(p) }),
        if (reply != null)
          Panel(child: SelectableText(reply.isEmpty ? '(empty reply)' : reply, style: mono)),
      ],
    ].expand((w) => [const SizedBox(height: Gap.l), w]).toList();
  }

  /// The lines, or when the NAS is off, those it gave last.
  List<Widget> _overview(void Function(Place) go) {
    if (nas.work == Work.waking) return const [];
    if (nas.status case final s?) return [_Lines(s, Verdict.of(s), go)];
    if (nas.trouble == null) return const [_Skeleton()];
    if (nas.last case final s? when nas.trouble!.trouble == Trouble.silent) {
      final v = Verdict.of(s);
      return [
        Padding(
          padding: const EdgeInsets.only(top: Gap.s),
          child: Text('Last seen ${at(s.time, DateTime.now())}: ${v.sentence[0].toLowerCase()}${v.sentence.substring(1)}',
              style: Theme.of(context).textTheme.bodyLarge!.copyWith(color: Palette.muted)),
        ),
        Greyed(true, child: _Lines(s, v, go)),
      ];
    }
    return const [];
  }

  Widget? _action(BuildContext context) {
    if (nas.work == Work.waking || nas.work == Work.switchingOff) return null;
    final idle = nas.work == Work.none;
    if (nas.status != null) {
      return OutlinedButton(onPressed: idle ? () => confirmOff(context, nas) : null, child: const Text('Switch off'));
    }
    return switch (nas.trouble?.trouble) {
      Trouble.silent when nas.canWake => FilledButton(onPressed: idle ? nas.wake : null, child: const Text('Wake up')),
      Trouble.keyRefused => FilledButton(onPressed: () => _settings(context), child: const Text('Show the key')),
      Trouble.notReady || Trouble.lost || Trouble.badReply => FilledButton(
          onPressed: idle ? nas.refresh : null, child: const Text('Try again')),
      _ => null,
    };
  }
}

Future<void> confirmOff(BuildContext context, NasController nas) async {
  final yes = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Switch the NAS off?'),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (nas.status?.updates?.restartSafe == false) ...[
          Panel(
              state: Palette.bad,
              child: Text('The storage driver is not ready: your files may be out of reach after the next start.',
                  style: Theme.of(context).textTheme.bodyLarge)),
          const SizedBox(height: Gap.l),
        ],
        if (nas.status?.pool?.activity case final a?) ...[
          Text(a.startsWith('Repair')
              ? 'The storage is being repaired. The NAS will refuse to stop before the end.'
              : 'The monthly check of the storage is not finished. It goes on at the next start.'),
          const SizedBox(height: Gap.m),
        ],
        const Text('Everything that uses it stops. To start it again, wake it up from home or press its button.'),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Switch off')),
      ],
    ),
  );
  if (yes == true) await nas.switchOff();
}

class _Say {
  final String title;
  final List<String> lines;

  /// Null when the NAS says nothing.
  final Level? level;
  const _Say(this.title, this.lines, {this.level});
}

/// The whole NAS in a few lines. Those with an arrow open a page.
class _Lines extends StatelessWidget {
  final Status s;
  final Verdict v;
  final void Function(Place) go;
  const _Lines(this.s, this.v, this.go);

  @override
  Widget build(BuildContext context) {
    final p = s.pool, disks = s.disks ?? const <Disk>[], known = v.findings.map((f) => f.text).toSet();
    // What is still true is already said above.
    final last = s.events?.where((e) => !known.contains(e.text)).lastOrNull;
    final worstBay = disks.isEmpty ? null : disks.reduce((a, b) => v.bay(b.bay).index > v.bay(a.bay).index ? b : a).bay;
    return Panel(
      padding: EdgeInsets.zero,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (i, line) in [
          _Line('Disks', _disks(disks), v.subject('disk'), worstBay == null ? null : _to(Subject.disk, worstBay)),
          _Line('Storage', p?.free == null ? 'free space unknown' : '${bytes(p!.free!)} free', v.subject('storage'),
              _to(Subject.storage),
              pool: p, note: p?.activity),
          if (s.copies case final c?)
            _Line('Copies', c.isEmpty ? 'none outside the NAS' : _copies(c), v.subject('copies'), _to(Subject.copies)),
          _Line('System', _system(), worst(['system', 'network', 'services', 'updates'].map(v.subject)),
              s.machine == null ? null : _to(Subject.system)),
          if (last != null) _Line('Journal', '${last.text.replaceFirst(RegExp(r'\.$'), '')}, ${ago(s.time.difference(last.time)).toLowerCase()}', Level.good, _to(Subject.journal)),
        ].indexed) ...[if (i > 0) const Divider(indent: Gap.l, endIndent: Gap.l), line],
      ]),
    );
  }

  VoidCallback _to(Subject subject, [int? bay]) => () => go((subject: subject, bay: bay));

  String _copies(List<Copy> copies) {
    final done = copies.map((c) => c.done).nonNulls;
    return done.isEmpty ? 'never done' : 'last one ${ago(s.time.difference(done.reduce((a, b) => a.isAfter(b) ? a : b)))}';
  }

  String _disks(List<Disk> disks) {
    if (disks.isEmpty) return 'unknown';
    int n(Level l) => disks.where((d) => v.bay(d.bay) == l).length;
    final temps = disks.map((d) => d.temp).nonNulls;
    if (n(Level.good) == disks.length) {
      return ['${disks.length} healthy', if (temps.isNotEmpty) 'up to ${temps.reduce(max)} °C'].join(', ');
    }
    return [
      if (n(Level.problem) case final n when n > 0) '$n in trouble',
      if (n(Level.unknown) case final n when n > 0) '$n not checked',
      if (n(Level.warning) case final n when n > 0) '$n to look at',
    ].join(', ');
  }

  String _system() => [
        if (s.restartNeeded == true) 'restart needed',
        if (s.network?.speed case final n?) speed(n),
        switch (s.updatesPending) { null => 'updates unknown', 0 => 'no updates waiting', final n => '${count(n, 'update')} waiting' },
      ].join(', ');
}

class _Line extends StatelessWidget {
  final String name, value;
  final Level level;
  final VoidCallback? open;
  final Pool? pool;

  /// What goes on just now.
  final String? note;
  const _Line(this.name, this.value, this.level, this.open, {this.pool, this.note});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme.bodyLarge!;
    final column = MediaQuery.textScalerOf(context).scale(72);
    Widget row = Row(children: [
      SizedBox(width: column, child: Text(name, style: text.copyWith(color: Palette.muted))),
      if (level != Level.good) Padding(padding: const EdgeInsets.only(right: 6), child: LevelIcon(level, size: 18)),
      if (pool?.used != null && pool?.free != null && level == Level.good) ...[
        Expanded(child: SpaceBar(pool!)),
        const SizedBox(width: Gap.m),
        Text(value, style: text.copyWith(fontWeight: FontWeight.w600, fontFeatures: tabular)),
      ] else
        Expanded(
            child: Text(value,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: text.copyWith(fontWeight: FontWeight.w600, fontFeatures: tabular))),
      if (open != null) const Arrow(),
    ]);
    if (note case final n?) {
      row = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        row,
        Padding(
            padding: EdgeInsets.only(left: column, top: 2),
            child: Text(n, style: Theme.of(context).textTheme.bodyMedium!.copyWith(fontFeatures: tabular))),
      ]);
    }
    return open == null
        ? Padding(
            padding: const EdgeInsets.symmetric(horizontal: Gap.l, vertical: 11), child: MergeSemantics(child: row))
        : Tap(onTap: open!, child: row);
  }
}

/// The place of the details, before the first answer.
class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) {
    Widget bar(double w) => Container(
        width: w, height: 12, decoration: BoxDecoration(color: Palette.raised, borderRadius: BorderRadius.circular(4)));
    return ExcludeSemantics(
      child: Panel(
        padding: const EdgeInsets.symmetric(horizontal: Gap.l),
        child: Column(children: [
          for (final (i, w) in [64.0, 104.0, 72.0].indexed) ...[
            if (i > 0) const Divider(),
            Padding(
                padding: const EdgeInsets.symmetric(vertical: 18),
                child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [bar(w), bar(w + 22)])),
          ],
        ]),
      ),
    );
  }
}

/// Time since an order, up to the moment the app gives up.
class _Elapsed extends StatefulWidget {
  final DateTime since;
  final Duration limit;
  const _Elapsed(this.since, this.limit);
  @override
  State<_Elapsed> createState() => _ElapsedState();
}

class _ElapsedState extends State<_Elapsed> {
  late final Timer _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  String _clock(Duration d) => '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final d = DateTime.now().difference(widget.since);
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Text(_clock(d), style: text.headlineMedium!.copyWith(fontFeatures: tabular)),
          const SizedBox(width: Gap.l),
          Expanded(
              child: Text('Gives up after ${span(widget.limit)}', textAlign: TextAlign.end, style: text.bodyMedium)),
        ]),
        const SizedBox(height: Gap.m),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
              value: (d.inSeconds / widget.limit.inSeconds).clamp(0, 1),
              minHeight: 4,
              color: Palette.muted,
              backgroundColor: Palette.line),
        ),
      ]),
    );
  }
}
