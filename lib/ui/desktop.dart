part of 'home_page.dart';

/// From this width on, the layout of a computer: everything at a glance, nothing to scroll.
const desktopWidth = 1080.0;

extension on _HomePageState {
  /// The menu stays on the left; the pages change on the right.
  Widget _desktop(BuildContext context) {
    final s = _status ?? nas.last, place = s == null || _inSettings ? null : _place;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.f5): nas.refresh,
        const SingleActivator(LogicalKeyboardKey.keyR, control: true): nas.refresh,
        const SingleActivator(LogicalKeyboardKey.escape): () => _show(null),
      },
      child: Focus(
        autofocus: true,
        focusNode: _desk,
        child: LookApp(
          // The keyboard goes through the menu, then through the page.
          side: FocusTraversalGroup(child: _side(s, place)),
          page: FocusTraversalGroup(
              child: SingleChildScrollView(
            key: ValueKey((place?.subject, place?.bay, _inSettings)),
            padding: const EdgeInsets.symmetric(horizontal: LookSize.pageSide, vertical: LookSize.pageTop),
            child: Align(
              alignment: Alignment.topLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1200),
                child: _inSettings
                    ? _settingsBeside()
                    : place == null
                        ? _glance(context, s)
                        : Detail(nas, place,
                            onPlace: _show, actions: _buttons(context), under: _under(context, _show, findings: false)),
              ),
            ),
          )),
        ),
      ),
    );
  }

  Widget _side(Status? s, Place? place) {
    final v = s == null ? null : Verdict.of(s), live = _status != null, worstBay = _worstBay(s, v);
    LookMenu row(String name, Place? to, [List<String> subjects = const []]) {
      final level = v == null || !live ? Level.good : worst(subjects.map(v.subject));
      return LookMenu(name,
          on: !_inSettings && place?.subject == to?.subject,
          end: level == Level.good ? null : Sign(level),
          onTap: () => _show(to));
    }

    Place to(Subject subject) => (subject: subject, bay: null);
    return LookSide(
      logo: const Logo(),
      name: 'NAS health',
      last: [
        LookMenu('Settings', on: _inSettings, onTap: () => _show(null, settings: true)),
        LookNote(switch (nas.work) {
          Work.none => live ? 'Read at ${clock(s!.time)}' : _say().title,
          Work.asking => 'Asking the NAS…',
          _ => _say().title,
        }),
      ],
      children: [
        row('Overview', null),
        if (worstBay != null) row('Disks', (subject: Subject.disk, bay: worstBay), const ['disk']),
        if (s != null) row('Storage', to(Subject.storage), const ['storage']),
        if (s?.copies != null) row('Copies', to(Subject.copies), const ['copies']),
        if (s?.machine != null) row('System', to(Subject.system), const ['system', 'network', 'services', 'updates']),
        if (s?.events != null) row('Journal', to(Subject.journal)),
      ],
    );
  }

  List<Widget> _buttons(BuildContext context) => [
        // A second refresh joins the one that runs: the button need not go grey each minute.
        ElevatedButton(
            onPressed: nas.work == Work.none || nas.work == Work.asking ? nas.refresh : null,
            child: const Text('Refresh')),
        ?_action(context),
      ];

  Widget _settingsBeside() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Head('Settings', light: false),
        const SizedBox(height: LookSpace.xl),
        Align(
          alignment: Alignment.topLeft,
          child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560), child: Settings(nas, onDone: () => _show(null))),
        ),
      ]);

  /// The whole NAS at a glance.
  Widget _glance(BuildContext context, Status? s) {
    final say = _say(), v = s == null ? null : Verdict.of(s), live = _status != null;
    final lines = [...say.lines, if (!live && s != null) _lastSeen()].join(' ');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Head(say.title, level: say.level, note: say.note, actions: _buttons(context)),
      if (lines.isNotEmpty)
        Padding(
            padding: const EdgeInsets.only(top: LookSpace.s),
            child: Text(lines, style: context.words.bodyMedium!.copyWith(color: context.look.muted))),
      ..._under(context, _show, findings: live),
      if (!live && v != null && v.findings.isNotEmpty)
        Padding(padding: const EdgeInsets.only(top: 18), child: Old(true, child: _findings(v.findings, s!, _show))),
      const SizedBox(height: 24),
      Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 56, children: [
        SizedBox(width: 420, child: _front(_show)),
        Expanded(
          child: s != null
              ? Old(!live, child: _storage(s, v!))
              : nas.trouble == null && nas.work != Work.waking
                  ? const _Skeleton()
                  : const Align(
                      alignment: Alignment.topLeft,
                      child: LookEmpty('Nothing to show yet',
                          text: 'The disks, the storage and the rest show here as soon as the NAS has answered once.'),
                    ),
        ),
      ]),
      if (s != null)
        Old(
          !live,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const SizedBox(height: 26),
            if (s.disks?.isNotEmpty ?? false) _DiskTable(s, v!, _show),
            const SizedBox(height: 26),
            Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 56, children: [
              Expanded(child: _system(s)),
              Expanded(child: s.events == null ? const SizedBox() : _journal(s)),
            ]),
          ]),
        ),
    ]);
  }

  Widget _storage(Status s, Verdict v) {
    final p = s.pool, check = p?.lastCheck;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: LookSpace.xl, children: [
      Space(p),
      Facts(gap: 11, [
        if (p?.activity case final a?) Fact('Just now', a),
        if (p?.canLose case final n?)
          Fact(
            'Protection',
            n == 0 ? 'none left' : 'survives ${n == 1 ? 'one disk failure' : '$n disk failures'}',
            level: n == 0 ? Level.problem : Level.good,
          ),
        if (check != null)
          Fact(
            'Last check',
            '${date(check.end, s.time)}, ${check.errors == 0 ? 'no error' : count(check.errors, 'error')}',
            level: check.errors == 0 ? Level.good : Level.problem,
          )
        else if (p?.neverChecked ?? false)
          const Fact('Last check', 'never'),
        Fact(
          'Last snapshot',
          s.lastSnapshot == null ? 'unknown' : ago(s.time.difference(s.lastSnapshot!)).toLowerCase(),
          level: s.lastSnapshot == null ? Level.unknown : Level.good,
        ),
        if (s.copies case final copies?)
          copies.isEmpty
              ? const Fact('Copies elsewhere', 'none. A theft or a fire would take everything.')
              : Fact(
                  'Copies elsewhere',
                  '',
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    for (final c in copies)
                      Value(
                        '${c.name}, ${c.done == null ? 'never done' : ago(s.time.difference(c.done!)).toLowerCase()}',
                        level: worst(v.findings
                            .where((f) => f.subject == 'copies' && f.text.contains(c.name))
                            .map((f) => f.level)),
                      ),
                  ]),
                ),
      ]),
    ]);
  }

  Widget _system(Status s) {
    final m = s.machine, n = s.network, stopped = s.services?.where((x) => !x.active).map((x) => x.name).toList();
    final slow = n?.speed != null && n!.expected != null && n.speed! < n.expected!;
    return Section(
      'System',
      Facts([
        if (n != null)
          Fact(
            'Network',
            n.speed == null ? 'unknown' : speed(n.speed!),
            level: n.speed == null
                ? Level.unknown
                : slow
                ? Level.warning
                : Level.good,
          ),
        Fact(
          'Updates',
          [
            switch (s.updatesPending) {
              null => 'unknown',
              0 => 'none waiting',
              final n => '$n waiting',
            },
            if (s.restartNeeded == true) 'restart needed',
          ].join(', '),
          level: s.updatesPending == null ? Level.unknown : Level.good,
        ),
        if (m != null)
          Fact(
            'System disk',
            [
              switch (m.healthy) {
                null => 'unknown',
                true => 'healthy',
                false => 'failing',
              },
              if (m.free != null) '${bytes(m.free!)} free',
            ].join(', '),
            level: switch (m.healthy) {
              null => Level.unknown,
              true => Level.good,
              false => Level.problem,
            },
          ),
        // The box says it when the NAS answers.
        if (s.fan case final f? when _status == null)
          Fact('Fans', [f.mode?.label.toLowerCase() ?? 'choice unknown', ?f.speeds].join(', ')),
        if (stopped != null)
          Fact(
            'Services',
            stopped.isEmpty ? 'all ${s.services!.length} running' : 'stopped: ${stopped.join(', ')}',
            level: stopped.isEmpty ? Level.good : Level.warning,
          ),
      ]),
    );
  }

  Widget _journal(Status s) {
    final events = s.events!.reversed.take(4).toList();
    return Section(
      'Journal',
      Facts([
        if (events.isEmpty) const Fact('Nothing yet', ''),
        for (final e in events)
          Fact(
            DateUtils.isSameDay(e.time, s.time) ? clock(e.time) : shortDate(e.time, s.time),
            e.kind == 'solved' ? 'Solved: ${e.text}' : e.text,
          ),
      ]),
    );
  }
}

/// The four disks side by side: what differs is what matters. A row opens its disk.
class _DiskTable extends StatelessWidget {
  final Status s;
  final Verdict v;
  final void Function(Place) go;
  const _DiskTable(this.s, this.v, this.go);

  @override
  Widget build(BuildContext context) => Stack(children: [
        // The rows of LookTable cannot be pressed: these lie under them, at the same height.
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Column(children: [
            for (final d in s.disks!)
              Press(
                onTap: () => go((subject: Subject.disk, bay: d.bay)),
                child: Semantics(
                  label: 'Open ${d.name}',
                  child: SizedBox(height: context.lookTouch ? 48 : 33, width: double.infinity),
                ),
              ),
          ]),
        ),
        IgnorePointer(
          child: LookTable(
            head: const ['Disk', 'State', 'Heat', 'Bad sectors', 'Cable errors', '', 'Last test', 'Age', ''],
            numbers: const {3, 4, 7},
            // The empty one keeps the last test away from the number before it.
            widths: const {
              0: FlexColumnWidth(6),
              1: FlexColumnWidth(12),
              2: FlexColumnWidth(8),
              3: FlexColumnWidth(12),
              4: FlexColumnWidth(12),
              5: FixedColumnWidth(48),
              6: FlexColumnWidth(18),
              7: FlexColumnWidth(12),
              8: FixedColumnWidth(18),
            },
            rows: [for (final d in s.disks!) _cells(context, d)],
          ),
        ),
      ]);

  List<Widget> _cells(BuildContext context, Disk d) {
    final level = v.bay(d.bay), r = d.readings, test = r?.shortTest;
    // The disk counts an unreadable sector among those waiting too.
    final waiting = r == null ? 0 : max(r.waiting, r.unreadable), fresh = r?.newSectors ?? 0;
    final word = d.missing
        ? 'missing'
        : level == Level.unknown
            ? 'unknown'
            : wordOf(level).toLowerCase();
    // What is new comes before the number, which stays in its column.
    Widget number(String n, Level level, String? extra) => Text.rich(TextSpan(children: [
          if (extra != null) TextSpan(text: '$extra   ', style: TextStyle(color: context.tone(level))),
          TextSpan(text: n),
        ]));
    return [
      Text('${d.bay ?? '?'}', style: context.words.bodyMedium!.copyWith(fontWeight: LookWeight.strong)),
      Value(word, level: level, maxLines: 1),
      Text(d.temp == null ? '–' : '${d.temp} °C'),
      number(
        r == null ? '–' : '${r.replaced + waiting}',
        fresh > 0 ? Level.problem : Level.warning,
        fresh > 0
            ? '+$fresh new'
            : waiting > 0
                ? '$waiting waiting'
                : null,
      ),
      number(r == null ? '–' : '${r.cable}', Level.warning, (r?.newCable ?? 0) > 0 ? '+${r!.newCable} new' : null),
      const SizedBox(),
      Text(
        r == null
            ? '–'
            : test == null
                ? 'none'
                : '${test.result}, ${shortDate(test.time, s.time)}',
        style: test?.result == 'failed' ? TextStyle(color: context.tone(Level.problem)) : null,
      ),
      Text(r == null ? '–' : '${(r.hours / 8766).toStringAsFixed(1)} years'),
      const Arrow(),
    ];
  }
}
