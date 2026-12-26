import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../controller.dart';
import '../look/look.dart';
import '../nas_client.dart';
import '../protocol.dart';
import 'detail_pages.dart';
import 'nas_front.dart';
import 'parts.dart';
import 'settings_page.dart';

part 'desktop.dart';

class HomePage extends StatefulWidget {
  final NasController nas;
  const HomePage(this.nas, {super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  NasController get nas => widget.nas;

  /// On a computer, the page shown beside the machine; null is the overview.
  Place? _place;

  void _open(Place p) => Navigator.push(context, MaterialPageRoute(builder: (_) => DetailPage(nas, p)));
  /// On a computer, whether the settings are shown there.
  bool _inSettings = false;

  /// Holds the shortcuts of the computer.
  final _desk = FocusNode(skipTraversal: true);

  @override
  void dispose() {
    _desk.dispose();
    super.dispose();
  }

  void _show(Place? p, {bool settings = false}) {
    setState(() {
      _place = p;
      _inSettings = settings;
    });
    // The button just used may be gone with its page: the shortcuts must still answer.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _desk.context != null && !_desk.hasFocus) _desk.requestFocus();
    });
  }

  void _settings(BuildContext context) => MediaQuery.sizeOf(context).width >= desktopWidth
      ? _show(null, settings: true)
      : Navigator.push(context, MaterialPageRoute(builder: (_) => SettingsPage(nas)));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: nas,
        builder: (context, _) =>
            MediaQuery.sizeOf(context).width >= desktopWidth ? Scaffold(body: _desktop(context)) : _touch(context),
      );

  Widget _touch(BuildContext context) => Scaffold(
        appBar: AppBar(titleSpacing: 22, title: const Brand(), actions: [
          if (nas.work == Work.asking)
            Semantics(
              label: 'Asking the NAS',
              child: const SizedBox.square(
                  dimension: 48, child: Center(child: SizedBox.square(dimension: 18, child: CircularProgressIndicator()))),
            )
          else
            IconButton(
                tooltip: 'Refresh',
                icon: const Icon(Icons.refresh_rounded),
                onPressed: nas.work == Work.none ? nas.refresh : null),
          IconButton(
              tooltip: 'Settings', icon: const Icon(Icons.settings_outlined), onPressed: () => _settings(context)),
          const SizedBox(width: 9),
        ]),
        body: SafeArea(
          child: LayoutBuilder(builder: (context, box) => box.maxWidth >= 720 ? _wide(context) : _narrow(context)),
        ),
      );

  Status? get _status => nas.work == Work.waking ? null : nas.status;

  Widget _front(void Function(Place) go, {bool small = false}) => NasFront(
      status: _status,
      small: small,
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
              child: ListView(padding: const EdgeInsets.fromLTRB(22, LookSpace.s, 22, LookSpace.l), children: [
                _state(context),
                const SizedBox(height: 18),
                _front(_open, small: true),
                const SizedBox(height: 10),
                ..._overview(_open),
              ]),
            ),
            if (_action(context) case final button?)
              Padding(
                  padding: const EdgeInsets.fromLTRB(22, LookSpace.s, 22, LookSpace.xl),
                  child: SizedBox(width: double.infinity, child: button)),
          ]),
        ),
      );

  /// The box on the left, what it says on the right.
  Widget _wide(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: desktopWidth),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
                child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(LookSize.pageTop, LookSpace.m, LookSpace.l, LookSpace.xl),
                    child: _front(_open))),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(LookSpace.l, LookSpace.s, LookSize.pageTop, LookSpace.xl),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  _state(context),
                  const SizedBox(height: 10),
                  ..._overview(_open),
                  if (_action(context) case final button?) ...[const SizedBox(height: LookSpace.l), button],
                ]),
              ),
            ),
          ]),
        ),
      );

  int? _worstBay(Status? s, Verdict? v) => s?.disks == null || s!.disks!.isEmpty
      ? null
      : s.disks!.reduce((a, b) => v!.bay(b.bay).index > v.bay(a.bay).index ? b : a).bay;

  /// One state fades into the next.
  Widget _state(BuildContext context) {
    final say = _say(), read = nas.status;
    return AnimatedSwitcher(
      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 200),
      switchInCurve: Curves.easeOut,
      layoutBuilder: (now, before) => Stack(alignment: Alignment.topCenter, children: [...before, ?now]),
      child: Column(key: ValueKey(say.title), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Headline(
            say.title,
            say.level == null || read == null
                ? [...say.lines, if (_lastShown) _lastSeen()].join(' ')
                : [say.note, 'read at ${clock(read.time)}'].nonNulls.join(', '),
            level: say.level),
        ..._under(context, _open),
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
      return _Say(v.sentence, const [], note: _since(s), level: v.level);
    }
    final t = nas.trouble;
    if (t == null) return const _Say('Asking the NAS', []);
    return switch (t.trouble) {
      Trouble.silent when nas.atHome => _Say('No answer', [
          'The NAS is probably off, or its firewall does not let this device in.',
          if (nas.setup?.mac == null) 'Waking it up from here becomes possible after a first status.',
        ]),
      Trouble.silent => _Say('No answer from here', [
          'This device is not on the home network, so the NAS may be on or off.',
          if (nas.setup?.away != null) 'If you reach it through Tailscale, check that it is on here.',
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

  String? _since(Status s) => [
        if (s.uptime case final u?) 'On for ${span(u)}',
        if (s.problemsChecked case final c?) '${s.uptime == null ? 'Checked' : 'checked'} at ${clock(c)}',
      ].join(', ').orNull;

  /// Whether the last known state stands for the one nobody gives: silent, or not answered yet.
  bool get _lastShown =>
      nas.work != Work.waking &&
      nas.status == null &&
      nas.last != null &&
      (nas.trouble?.trouble ?? Trouble.silent) == Trouble.silent;

  String _lastSeen() {
    final s = nas.last!, said = Verdict.of(s).sentence;
    return 'Last seen ${at(s.time, DateTime.now())}'
        '${said == 'All is well' ? ', when all was well' : ': ${said[0].toLowerCase()}${said.substring(1)}'}.';
  }

  /// Under the state: how long an order has taken, what came of it, what is wrong.
  List<Widget> _under(BuildContext context, void Function(Place) go, {bool findings = true}) {
    final s = _status;
    final v = s == null || nas.work == Work.switchingOff ? null : Verdict.of(s);
    final reply = nas.trouble?.trouble == Trouble.badReply && nas.work != Work.waking ? nas.trouble!.detail ?? '' : null;
    return [
      if (nas.work == Work.waking || nas.work == Work.switchingOff)
        _Elapsed(nas.workStarted!, nas.work == Work.waking ? NasController.wakeLimit : NasController.offLimit)
      else ...[
        if (nas.note case final n?) Findings([Finding(Level.warning, '', n)]),
        if (findings && v != null && v.findings.isNotEmpty) _findings(v.findings, s!, go),
        if (reply != null) Code(reply.isEmpty ? '(empty reply)' : reply),
      ],
    ].map((w) => Padding(padding: const EdgeInsets.only(top: 18), child: w)).toList();
  }

  Widget _findings(List<Finding> findings, Status s, void Function(Place) go) => Findings(findings,
      open: (f) => switch (placeOf(f, s)) {
            null => null,
            final p => (titleOf(p).toLowerCase(), () => go(p)),
          });

  /// The lines, or when the NAS is off, those it gave last.
  List<Widget> _overview(void Function(Place) go) {
    if (nas.work == Work.waking) return const [];
    if (nas.status case final s?) return [_Lines(s, Verdict.of(s), go)];
    if (nas.trouble == null && nas.last == null) return const [_Skeleton()];
    if (_lastShown) return [Old(true, child: _Lines(nas.last!, Verdict.of(nas.last!), go))];
    return const [];
  }

  Widget? _action(BuildContext context) {
    if (nas.work == Work.waking || nas.work == Work.switchingOff) return null;
    final idle = nas.work == Work.none;
    if (nas.status != null) {
      return ElevatedButton(onPressed: idle ? () => confirmOff(context, nas) : null, child: const Text('Switch off'));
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
      content: SizedBox(
          width: 400,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, spacing: LookSpace.m, children: [
        if (nas.status?.updates?.restartSafe == false)
          const Value('The storage driver is not ready: your files may be out of reach after the next start.',
              level: Level.problem),
        if (nas.status?.pool?.activity case final a?)
          Text(a.startsWith('Repair')
              ? 'The storage is being repaired. The NAS will refuse to stop before the end.'
              : 'The monthly check of the storage is not finished. It goes on at the next start.'),
        const Text('Everything that uses it stops. To start it again, wake it up from home or press its button.'),
      ])),
      actions: [
        ElevatedButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Switch off')),
      ],
    ),
  );
  if (yes == true) await nas.switchOff();
}

extension on String {
  String? get orNull => isEmpty ? null : this;
}

class _Say {
  final String title;
  final List<String> lines;

  /// Since when it is so.
  final String? note;

  /// Null when the NAS says nothing.
  final Level? level;
  const _Say(this.title, this.lines, {this.level, this.note});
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
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (i, line) in [
          _Line('Disks', _disks(disks), v.subject('disk'), worstBay == null ? null : _to(Subject.disk, worstBay)),
          _Line(
              'Storage',
              p?.free == null
                  ? 'free space unknown'
                  : '${bytes(p!.free!)} free${p.used == null ? '' : ' of ${bytes(p.used! + p.free!)}'}',
              v.subject('storage'),
              _to(Subject.storage),
              pool: p, note: p?.activity),
          if (s.copies case final c?)
            _Line('Copies', c.isEmpty ? 'none outside the NAS' : _copies(c), v.subject('copies'), _to(Subject.copies)),
          _Line('System', _system(), worst(['system', 'network', 'services', 'updates'].map(v.subject)),
              s.machine == null ? null : _to(Subject.system)),
          if (last != null) _Line('Journal', '${last.text.replaceFirst(RegExp(r'\.$'), '')}, ${ago(s.time.difference(last.time)).toLowerCase()}', Level.good, _to(Subject.journal)),
        ].indexed) ...[if (i > 0) const Divider(), line],
    ]);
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
    final words = context.words;
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: LookSpace.m),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 10, children: [
          SizedBox(
              width: MediaQuery.textScalerOf(context).scale(76),
              child: Text(name, style: words.bodyLarge!.copyWith(color: context.look.muted))),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Value(value, level: level, style: words.bodyLarge, maxLines: 2),
              if (pool case final p?) Padding(padding: const EdgeInsets.only(top: 9, bottom: 2), child: SpaceBar(p)),
              if (note case final n?) Text(n, style: words.bodySmall),
            ]),
          ),
          if (open != null) const Padding(padding: EdgeInsets.only(top: 2), child: Arrow()) else const SizedBox(width: 18),
        ]),
      ),
    );
    return open == null ? MergeSemantics(child: row) : Press(onTap: open!, child: row);
  }
}

/// The place of the details, before the first answer.
class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) {
    Widget bar(double w) => Container(
        width: w,
        height: 10,
        decoration: BoxDecoration(color: context.look.track, borderRadius: BorderRadius.circular(2)));
    return ExcludeSemantics(
      child: Column(children: [
        for (final (i, w) in [44.0, 62.0, 50.0].indexed) ...[
          if (i > 0) const Divider(),
          SizedBox(
              height: 48,
              child: Row(children: [SizedBox(width: 86, child: Align(alignment: Alignment.centerLeft, child: bar(w))), bar(w * 2.4)])),
        ],
      ]),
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
    final d = DateTime.now().difference(widget.since);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: LookSpace.m, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
        Text(_clock(d), style: context.words.displaySmall),
        const SizedBox(width: LookSpace.l),
        Expanded(
            child: Text('Gives up after ${span(widget.limit)}', textAlign: TextAlign.end, style: context.words.bodySmall)),
      ]),
      LinearProgressIndicator(value: (d.inSeconds / widget.limit.inSeconds).clamp(0, 1)),
    ]);
  }
}
