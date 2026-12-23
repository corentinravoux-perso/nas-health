import 'dart:async';

import 'package:flutter/material.dart';

import '../controller.dart';
import '../nas_client.dart';
import '../protocol.dart';
import 'nas_front.dart';
import 'settings_page.dart';
import 'theme.dart';

class HomePage extends StatelessWidget {
  final NasController nas;
  const HomePage(this.nas, {super.key});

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
            child: LayoutBuilder(builder: (context, box) => box.maxWidth >= 720 ? _wide(context) : _narrow(context)),
          ),
        ),
      );

  Status? get _status => nas.work == Work.waking ? null : nas.status;

  Widget get _front => NasFront(
      status: _status,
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
                _front,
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
  Widget _wide(BuildContext context) => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1080),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
                flex: 6,
                child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(28, Gap.l, Gap.l, Gap.xxl),
                    child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 560), child: _front))),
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

  /// One state fades into the next.
  Widget _body(BuildContext context) {
    final say = _say();
    return AnimatedSwitcher(
      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 200),
      switchInCurve: Curves.easeOut,
      layoutBuilder: (now, before) => Stack(alignment: Alignment.topCenter, children: [...before, ?now]),
      child: Column(
          key: ValueKey(say.title), crossAxisAlignment: CrossAxisAlignment.stretch, children: [_Message(say), ..._panels()]),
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
        ], level: Level.unsure),
      Trouble.keyRefused => const _Say('Key refused', [
          'The NAS is on, but does not accept the key of this device.',
        ], level: Level.unsure),
      Trouble.otherHost => const _Say('This is not your NAS', [
          'Another machine answers at this address. Nothing was sent to it.',
        ], level: Level.bad),
      Trouble.badReply => const _Say('Reply not understood', [
          'The NAS is on, but its reply makes no sense to this app.',
        ], level: Level.unsure),
    };
  }

  String _since(Status s) => [
        if (s.problemsChecked case final c?)
          'Checked by the NAS at ${c.hour.toString().padLeft(2, '0')}:${c.minute.toString().padLeft(2, '0')}',
        if (s.uptime case final u?) 'on for ${span(u)}',
      ].join(', ');

  List<Widget> _panels() {
    final s = _status;
    final v = s == null || nas.work == Work.switchingOff ? null : Verdict.of(s);
    final reply = nas.trouble?.trouble == Trouble.badReply && nas.work != Work.waking ? nas.trouble!.detail ?? '' : null;
    return [
      if (nas.work == Work.waking || nas.work == Work.switchingOff)
        _Elapsed(nas.workStarted!, nas.work == Work.waking ? NasController.wakeLimit : NasController.offLimit)
      else ...[
        if (nas.note case final n?) _Lines([n], Palette.unsure),
        if (v != null && v.lines.isNotEmpty) _Lines(v.lines, Palette.of(v.level)),
        if (reply != null)
          Panel(child: SelectableText(reply.isEmpty ? '(empty reply)' : reply, style: mono)),
      ],
      if (s != null) _Details(s) else if (nas.trouble == null && nas.work != Work.waking) const _Skeleton(),
    ].expand((w) => [const SizedBox(height: Gap.l), w]).toList();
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
      content: const Text('Everything that uses it stops. To start it again, wake it up from home or press its button.'),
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

class _Message extends StatelessWidget {
  final _Say say;
  const _Message(this.say);

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final size = MediaQuery.textScalerOf(context).scale(28);
    final icon = switch (say.level) {
      Level.good => Icons.check_circle_rounded,
      Level.unsure => Icons.help_rounded,
      Level.bad => Icons.error_rounded,
      null => null,
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Semantics(
        liveRegion: true,
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (icon != null)
            Padding(
                padding: const EdgeInsets.only(top: 2, right: 10),
                child: Icon(icon, size: size, color: Palette.of(say.level!))),
          Expanded(child: Text(say.title, style: text.headlineMedium)),
        ]),
      ),
      for (final l in say.lines)
        if (l.isNotEmpty)
          Padding(padding: const EdgeInsets.only(top: Gap.s), child: Text(l, style: text.bodyLarge!.copyWith(color: Palette.muted))),
    ]);
  }
}

/// What is wrong, one line each, in a panel of the colour of the state.
class _Lines extends StatelessWidget {
  final List<String> lines;
  final Color color;
  const _Lines(this.lines, this.color);

  @override
  Widget build(BuildContext context) => Panel(
        state: color,
        padding: const EdgeInsets.symmetric(horizontal: Gap.l),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (i, l) in lines.indexed) ...[
            if (i > 0) Divider(color: color.withValues(alpha: .2)),
            Padding(
                padding: const EdgeInsets.symmetric(vertical: 11),
                child: SelectableText(l, style: Theme.of(context).textTheme.bodyLarge)),
          ],
        ]),
      );
}

class _Details extends StatelessWidget {
  final Status s;
  const _Details(this.s);

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme, pool = s.pool;
    final used = pool?.used, free = pool?.free;
    final updates = [
      switch (s.updatesPending) { null => 'Unknown', 0 => 'None waiting', final n => '$n waiting' },
      if (s.restartNeeded == true) 'restart needed',
    ].join(', ');
    return Panel(
      padding: const EdgeInsets.symmetric(horizontal: Gap.l),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _Row('Storage', sentenceCase(pool?.state) ?? 'Unknown',
            color: pool?.state == null
                ? Palette.unsure
                : pool!.state == 'ONLINE'
                    ? null
                    : Palette.bad),
        if (used != null && free != null && used + free > 0)
          ExcludeSemantics(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                  value: used / (used + free), minHeight: 8, color: Palette.ink, backgroundColor: Palette.line),
            ),
          ),
        const SizedBox(height: Gap.s),
        Text(free == null || used == null ? 'Free space unknown' : '${bytes(free)} free of ${bytes(used + free)}',
            style: text.bodyMedium!.copyWith(fontFeatures: tabular)),
        if (pool?.activity case final a?)
          Padding(
              padding: const EdgeInsets.only(top: Gap.xs),
              child: Text(a, style: text.bodyMedium!.copyWith(color: Palette.unsure, fontFeatures: tabular))),
        const SizedBox(height: Gap.l),
        const Divider(),
        _Row('Last snapshot', s.lastSnapshot == null ? 'Unknown' : ago(s.time.difference(s.lastSnapshot!)),
            color: s.lastSnapshot == null ? Palette.unsure : null),
        const Divider(),
        _Row('Updates', updates, color: s.updatesPending == null ? Palette.unsure : null),
      ]),
    );
  }
}

class _Row extends StatelessWidget {
  final String name, value;
  final Color? color;
  const _Row(this.name, this.value, {this.color});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme.bodyLarge!;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 13),
      child: MergeSemantics(
        child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Text(name, style: text.copyWith(color: Palette.muted)),
          const SizedBox(width: Gap.l),
          Expanded(
              child: Text(value,
                  textAlign: TextAlign.end,
                  style: text.copyWith(fontWeight: FontWeight.w600, fontFeatures: tabular, color: color))),
        ]),
      ),
    );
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

String span(Duration d) {
  String n(int v, String unit) => '$v $unit${v == 1 ? '' : 's'}';
  if (d.inMinutes < 1) return 'less than a minute';
  if (d.inHours < 1) return n(d.inMinutes, 'minute');
  if (d.inDays < 1) return n(d.inHours, 'hour');
  return n(d.inDays, 'day');
}

String ago(Duration d) => '${span(d)} ago'.replaceFirst('less', 'Less');

String bytes(int b) {
  if (b >= 1e12) return '${(b / 1e12).toStringAsFixed(1)} TB';
  return '${(b / 1e9).round()} GB';
}

String? sentenceCase(String? s) =>
    s == null || s.isEmpty ? s : s[0].toUpperCase() + s.substring(1).toLowerCase();
