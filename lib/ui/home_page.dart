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
        builder: (context, _) {
          final status = nas.work == Work.waking ? null : nas.status;
          return Scaffold(
            appBar: AppBar(title: const Text('NAS health'), actions: [
              if (nas.work == Work.asking)
                const SizedBox.square(
                    dimension: 48, child: Padding(padding: EdgeInsets.all(15), child: CircularProgressIndicator(strokeWidth: 2)))
              else
                IconButton(
                    tooltip: 'Refresh', icon: const Icon(Icons.refresh), onPressed: nas.work == Work.none ? nas.refresh : null),
              IconButton(tooltip: 'Settings', icon: const Icon(Icons.settings_outlined), onPressed: () => _settings(context)),
              const SizedBox(width: 6),
            ]),
            body: SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Column(children: [
                    Expanded(
                      child: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 24), children: [
                        NasFront(
                            status: status,
                            power: nas.work == Work.waking
                                ? Power.waking
                                : status != null
                                    ? Power.on
                                    : Power.off),
                        const SizedBox(height: 30),
                        ..._sentence(context),
                        if (status != null) ...[const SizedBox(height: 26), _Details(status)],
                      ]),
                    ),
                    if (_action(context) case final button?)
                      Padding(
                          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                          child: SizedBox(width: double.infinity, child: button)),
                  ]),
                ),
              ),
            ),
          );
        },
      );

  /// The state in one large sentence, then what explains it.
  List<Widget> _sentence(BuildContext context) {
    final text = Theme.of(context).textTheme, p = context.palette;
    List<Widget> say(String title, List<String> lines, {Color? color, Color? lineColor}) => [
          Semantics(liveRegion: true, child: Text(title, style: text.headlineMedium!.copyWith(color: color))),
          for (final l in lines)
            Padding(
                padding: const EdgeInsets.only(top: 8),
                child: SelectableText(l, style: text.bodyLarge!.copyWith(color: lineColor ?? p.muted))),
        ];
    final notes = [?nas.note];

    switch (nas.work) {
      case Work.waking:
        return [
          ...say('Waking the NAS up', ['The signal is sent. Waiting for an answer.']),
          const SizedBox(height: 8),
          _Elapsed(nas.workStarted!),
        ];
      case Work.switchingOff:
        return [
          ...say('Switching off', ['Waiting until the NAS stops answering.']),
          const SizedBox(height: 8),
          _Elapsed(nas.workStarted!),
        ];
      case Work.asking || Work.none:
    }

    if (nas.status case final s?) {
      final v = Verdict.of(s);
      return [
        ...say(v.sentence, v.lines, color: v.level == Level.good ? null : p.of(v.level), lineColor: p.ink),
        for (final n in notes)
          Padding(
              padding: const EdgeInsets.only(top: 8),
              child: SelectableText(n, style: text.bodyLarge!.copyWith(color: p.unsure))),
        Padding(padding: const EdgeInsets.only(top: 8), child: Text(_since(s), style: text.bodyMedium)),
      ];
    }

    final t = nas.trouble;
    if (t == null) return say('Asking the NAS', const []);
    return switch (t.trouble) {
      Trouble.silent when nas.atHome => say('No answer', [
          ...notes,
          'The NAS is probably off, or its firewall does not let this device in.',
          if (nas.setup?.mac == null) 'Waking it up from here becomes possible after a first status.',
        ]),
      Trouble.silent => say('No answer from here', [
          ...notes,
          'This device is not on the home network, so the NAS may be on or off.',
        ]),
      Trouble.notReady || Trouble.lost => say('Not ready', [
          ...notes,
          'The NAS seems to be on, but it closed the connection. Try again in a minute.',
        ]),
      Trouble.keyRefused => say('Key refused', [
          ...notes,
          'The NAS is on, but does not accept the key of this device.',
        ], color: p.unsure),
      Trouble.otherHost => say('This is not your NAS', [
          ...notes,
          'Another machine answers at this address. Nothing was sent to it.',
        ], color: p.bad),
      Trouble.badReply => say('Reply not understood', [
          ...notes,
          'The NAS is on, but its reply makes no sense to this app:',
          if (t.detail case final d? when d.isNotEmpty) d else '(empty reply)',
        ], color: p.unsure),
    };
  }

  String _since(Status s) => [
        if (s.problemsChecked case final c?)
          'Checked by the NAS at ${c.hour.toString().padLeft(2, '0')}:${c.minute.toString().padLeft(2, '0')}',
        if (s.uptime case final u?) 'on for ${span(u)}',
      ].join(' · ');

  Widget? _action(BuildContext context) {
    if (nas.work == Work.waking || nas.work == Work.switchingOff) return null;
    final idle = nas.work == Work.none;
    if (nas.status != null) {
      return OutlinedButton(onPressed: idle ? () => _confirmOff(context) : null, child: const Text('Switch off'));
    }
    return switch (nas.trouble?.trouble) {
      Trouble.silent when nas.canWake => FilledButton(onPressed: idle ? nas.wake : null, child: const Text('Wake up')),
      Trouble.keyRefused => FilledButton(onPressed: () => _settings(context), child: const Text('Show the key')),
      Trouble.notReady || Trouble.lost || Trouble.badReply => FilledButton(
          onPressed: idle ? nas.refresh : null, child: const Text('Try again')),
      _ => null,
    };
  }

  Future<void> _confirmOff(BuildContext context) async {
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
}

class _Details extends StatelessWidget {
  final Status s;
  const _Details(this.s);

  @override
  Widget build(BuildContext context) {
    final p = context.palette, pool = s.pool;
    final used = pool?.used, free = pool?.free;
    final updates = [
      switch (s.updatesPending) { null => 'Unknown', 0 => 'None waiting', final n => '$n waiting' },
      if (s.restartNeeded == true) 'restart needed',
    ].join(', ');
    return Column(children: [
      _row(context, 'Storage', pool?.state == 'ONLINE' ? 'Online' : sentenceCase(pool?.state) ?? 'Unknown',
          warn: pool?.state != null && pool?.state != 'ONLINE',
          below: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (used != null && free != null && used + free > 0) ...[
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(
                    value: used / (used + free), minHeight: 8, color: p.ink, backgroundColor: p.line),
              ),
            ],
            const SizedBox(height: 7),
            Text(free == null || used == null ? 'Free space unknown' : '${bytes(free)} free of ${bytes(used + free)}',
                style: Theme.of(context).textTheme.bodyMedium),
            if (pool?.activity case final a?)
              Text(a, style: Theme.of(context).textTheme.bodyMedium!.copyWith(color: p.unsure)),
          ])),
      _row(context, 'Last snapshot', s.lastSnapshot == null ? 'Unknown' : ago(s.time.difference(s.lastSnapshot!))),
      _row(context, 'Updates', updates),
    ]);
  }

  Widget _row(BuildContext context, String name, String value, {Widget? below, bool warn = false}) {
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: context.palette.line))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Text(name, style: text.bodyLarge!.copyWith(color: context.palette.muted)),
          const SizedBox(width: 16),
          Expanded(
              child: Text(value,
                  textAlign: TextAlign.end,
                  style: text.bodyLarge!.copyWith(
                      fontWeight: FontWeight.w600, fontFeatures: tabular, color: warn ? context.palette.bad : null))),
        ]),
        ?below,
      ]),
    );
  }
}

/// Time since an order, counted every second.
class _Elapsed extends StatefulWidget {
  final DateTime since;
  const _Elapsed(this.since);
  @override
  State<_Elapsed> createState() => _ElapsedState();
}

class _ElapsedState extends State<_Elapsed> {
  late final _tick = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));

  @override
  void initState() {
    super.initState();
    _tick;
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = DateTime.now().difference(widget.since);
    return Text('${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}',
        style: Theme.of(context).textTheme.headlineMedium!.copyWith(fontFeatures: tabular, color: context.palette.muted));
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
