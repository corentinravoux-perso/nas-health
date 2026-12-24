part of 'home_page.dart';

/// From this width on, the layout of a computer: everything at a glance, nothing to scroll.
const desktopWidth = 1080.0;

/// Denser than under a thumb: read from further, pointed with a mouse.
ThemeData _dense(ThemeData t) {
  final text = t.textTheme,
      button = WidgetStatePropertyAll(text.bodyLarge!.copyWith(fontSize: 15, fontWeight: FontWeight.w600));
  const size = WidgetStatePropertyAll(Size(48, 42));
  return t.copyWith(
    visualDensity: VisualDensity.compact,
    textTheme: text.copyWith(
      headlineMedium: text.headlineMedium!.copyWith(fontSize: 24),
      titleMedium: text.titleMedium!.copyWith(fontSize: 16),
      bodyLarge: text.bodyLarge!.copyWith(fontSize: 15),
      bodyMedium: text.bodyMedium!.copyWith(fontSize: 14),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: t.filledButtonTheme.style!.copyWith(minimumSize: size, textStyle: button),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: t.outlinedButtonTheme.style!.copyWith(minimumSize: size, textStyle: button),
    ),
  );
}

extension on _HomePageState {
  /// The machine, its verdict, the menu and the orders stay on the left; the pages change on the right.
  Widget _desktop(BuildContext context) {
    final s = _status ?? nas.last, place = s == null ? null : _place;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.f5): nas.refresh,
        const SingleActivator(LogicalKeyboardKey.keyR, control: true): nas.refresh,
        const SingleActivator(LogicalKeyboardKey.escape): () => _show(null),
      },
      child: Focus(
        autofocus: true,
        skipTraversal: true,
        child: Theme(
          data: _dense(Theme.of(context)),
          child: Builder(
            builder: (context) => Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  width: 340,
                  decoration: const BoxDecoration(
                    color: Palette.surface,
                    border: Border(right: BorderSide(color: Palette.line)),
                  ),
                  child: SafeArea(right: false, child: _side(context, s, place)),
                ),
                Expanded(
                  child: SafeArea(
                    left: false,
                    child: SingleChildScrollView(
                      key: ValueKey((place?.subject, place?.bay)),
                      padding: const EdgeInsets.fromLTRB(Gap.xxl, Gap.xl, Gap.xxl, Gap.xxl),
                      child: Align(
                        alignment: Alignment.topLeft,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 1400),
                          child: _main(context, s, place),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _side(BuildContext context, Status? s, Place? place) {
    final say = _say(), v = s == null ? null : Verdict.of(s), live = _status != null;
    final text = Theme.of(context).textTheme;
    Level level(List<String> subjects) => v == null || !live ? Level.good : worst(subjects.map(v.subject));
    final worstBay = _worstBay(s, v);
    final items = <(Subject?, String, IconData, Level, Place?)>[
      (null, 'Overview', Icons.grid_view_rounded, Level.good, null),
      if (worstBay != null)
        (Subject.disk, 'Disks', Icons.album_outlined, level(['disk']), (subject: Subject.disk, bay: worstBay)),
      if (s != null)
        (
          Subject.storage,
          'Storage',
          Icons.donut_large_rounded,
          level(['storage']),
          (subject: Subject.storage, bay: null),
        ),
      if (s?.copies != null)
        (Subject.copies, 'Copies', Icons.file_copy_outlined, level(['copies']), (subject: Subject.copies, bay: null)),
      if (s?.machine != null)
        (
          Subject.system,
          'System',
          Icons.memory_rounded,
          level(['system', 'network', 'services', 'updates']),
          (subject: Subject.system, bay: null),
        ),
      if (s?.events != null)
        (Subject.journal, 'Journal', Icons.history_rounded, Level.good, (subject: Subject.journal, bay: null)),
    ];
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight),
          child: IntrinsicHeight(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // The drawing has no intrinsic size.
                  SizedBox(
                    height: 300 / 1.36,
                    child: _front(_show, chosen: place?.bay),
                  ),
                  const SizedBox(height: 20),
                  Headline(say.title, say.lines, level: say.level),
                  for (final w in _panels(context, _show, findings: false)) w,
                  const SizedBox(height: 20),
                  if (s != null)
                    for (final (subject, name, icon, level, to) in items)
                      _MenuItem(name, icon, level, chosen: place?.subject == subject, onTap: () => _show(to)),
                  const Spacer(),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      if (_action(context) case final button?) Expanded(child: button) else const Spacer(),
                      const SizedBox(width: Gap.s),
                      if (nas.work == Work.asking)
                        Semantics(
                          label: 'Asking the NAS',
                          child: const SizedBox.square(
                            dimension: 40,
                            child: Padding(
                              padding: EdgeInsets.all(11),
                              child: CircularProgressIndicator(strokeWidth: 2, color: Palette.muted),
                            ),
                          ),
                        )
                      else
                        IconButton(
                          tooltip: 'Refresh (F5)',
                          icon: const Icon(Icons.refresh_rounded),
                          onPressed: nas.work == Work.none ? nas.refresh : null,
                        ),
                      IconButton(
                        tooltip: 'Settings',
                        icon: const Icon(Icons.settings_outlined),
                        onPressed: () => _settings(context),
                      ),
                    ],
                  ),
                  if (live && s != null && nas.trouble == null)
                    Padding(
                      padding: const EdgeInsets.only(top: Gap.s),
                      child: Text('Read at ${clock(s.time)}, again every minute.', style: text.bodyMedium),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _main(BuildContext context, Status? s, Place? place) {
    final text = Theme.of(context).textTheme;
    if (s == null) {
      return nas.trouble == null && nas.work != Work.waking
          ? const _Skeleton()
          : SizedBox(
              height: max(240, MediaQuery.sizeOf(context).height - 120),
              child: Center(
                child: Text(
                  'The disks, the storage and the rest show here\nas soon as the NAS has answered once.',
                  textAlign: TextAlign.center,
                  style: text.bodyLarge!.copyWith(color: Palette.muted),
                ),
              ),
            );
    }
    final title = Text(place == null ? 'Overview' : titleOf(place), style: text.headlineMedium);
    if (place != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          title,
          const SizedBox(height: Gap.l),
          Detail(nas, place, onPlace: _show, wide: true),
        ],
      );
    }
    final v = Verdict.of(s), live = _status != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        title,
        const SizedBox(height: Gap.l),
        if (!live) ...[
          Text(
            'What the NAS said ${at(s.time, DateTime.now())}.',
            style: text.bodyLarge!.copyWith(color: Palette.muted),
          ),
          const SizedBox(height: Gap.l),
        ],
        Greyed(
          !live,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (v.findings.isNotEmpty) ...[
                Findings(
                  v.findings,
                  open: (f) => switch (placeOf(f, s)) {
                    null => null,
                    final p => () => _show(p),
                  },
                ),
                const SizedBox(height: Gap.l),
              ],
              if (s.disks?.isNotEmpty ?? false) ...[_DiskTable(s, v, _show), const SizedBox(height: Gap.l)],
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _storageCard(context, s),
                        if (s.copies != null) ...[const SizedBox(height: Gap.l), _copiesCard(context, s)],
                      ],
                    ),
                  ),
                  const SizedBox(width: Gap.l),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _systemCard(context, s),
                        if (s.events != null) ...[const SizedBox(height: Gap.l), _journalCard(context, s)],
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _storageCard(BuildContext context, Status s) {
    final text = Theme.of(context).textTheme, p = s.pool, check = p?.lastCheck;
    final used = p?.used, free = p?.free;
    return _Card('Storage', () => _show((subject: Subject.storage, bay: null)), [
      Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Expanded(
            child: Text(
              free == null ? 'Free space unknown' : '${bytes(free)} free',
              style: text.headlineMedium!.copyWith(fontFeatures: tabular),
            ),
          ),
          if (free != null && used != null)
            Text(
              '${bytes(used)} used of ${bytes(used + free)}',
              style: text.bodyMedium!.copyWith(fontFeatures: tabular),
            ),
        ],
      ),
      const SizedBox(height: 10),
      if (p != null) SpaceBar(p),
      const SizedBox(height: Gap.m),
      if (p?.activity case final a?) _Pair('Just now', a),
      if (p?.canLose case final n?)
        _Pair(
          'Protection',
          n == 0 ? 'none left' : 'survives ${n == 1 ? 'one disk failure' : '$n disk failures'}',
          level: n == 0 ? Level.problem : Level.good,
        ),
      if (check != null)
        _Pair(
          'Last check',
          '${date(check.end, s.time)}, ${check.errors == 0 ? 'no error' : count(check.errors, 'error')}',
          level: check.errors == 0 ? Level.good : Level.problem,
        )
      else if (p?.neverChecked ?? false)
        const _Pair('Last check', 'never'),
      _Pair(
        'Last snapshot',
        s.lastSnapshot == null ? 'unknown' : ago(s.time.difference(s.lastSnapshot!)).toLowerCase(),
        level: s.lastSnapshot == null ? Level.unknown : Level.good,
      ),
    ]);
  }

  Widget _systemCard(BuildContext context, Status s) {
    final m = s.machine, n = s.network, stopped = s.services?.where((x) => !x.active).map((x) => x.name).toList();
    final slow = n?.speed != null && n!.expected != null && n.speed! < n.expected!;
    return _Card('System', m == null ? null : () => _show((subject: Subject.system, bay: null)), [
      if (s.uptime case final u?) _Pair('On for', span(u)),
      if (n != null)
        _Pair(
          'Network',
          n.speed == null ? 'unknown' : speed(n.speed!),
          level: n.speed == null
              ? Level.unknown
              : slow
              ? Level.warning
              : Level.good,
        ),
      _Pair(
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
        _Pair(
          'System SSD',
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
      if (s.fan case final f?)
        _Pair('Fans', [f.mode?.label.toLowerCase() ?? 'choice unknown', ?f.speeds].join(', '),
            level: f.controlled == true ? Level.good : f.controlled == null ? Level.unknown : Level.warning),
      if (stopped != null)
        _Pair(
          'Services',
          stopped.isEmpty ? 'all ${s.services!.length} running' : 'stopped: ${stopped.join(', ')}',
          level: stopped.isEmpty ? Level.good : Level.warning,
        ),
    ]);
  }

  Widget _copiesCard(BuildContext context, Status s) {
    final copies = s.copies!, v = Verdict.of(s);
    return _Card('Copies outside the NAS', () => _show((subject: Subject.copies, bay: null)), [
      if (copies.isEmpty) const _Pair('None yet', 'a theft or a fire would take everything'),
      for (final c in copies)
        _Pair(
          c.name,
          c.done == null ? 'never done' : ago(s.time.difference(c.done!)).toLowerCase(),
          level: worst(v.findings.where((f) => f.subject == 'copies' && f.text.contains(c.name)).map((f) => f.level)),
        ),
    ]);
  }

  Widget _journalCard(BuildContext context, Status s) {
    final events = s.events!.reversed.take(4).toList();
    return _Card('Journal', () => _show((subject: Subject.journal, bay: null)), [
      if (events.isEmpty) const _Pair('Nothing yet', ''),
      for (final e in events)
        _Pair(
          DateUtils.isSameDay(e.time, s.time) ? clock(e.time) : shortDate(e.time, s.time),
          e.kind == 'solved' ? 'Solved: ${e.text}' : e.text,
          strong: false,
        ),
    ]);
  }
}

class _MenuItem extends StatelessWidget {
  final String name;
  final IconData icon;
  final Level level;
  final bool chosen;
  final VoidCallback onTap;
  const _MenuItem(this.name, this.icon, this.level, {required this.chosen, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final color = chosen ? Palette.ink : Palette.muted;
    return Semantics(
      selected: chosen,
      child: Material(
        color: chosen ? Palette.line : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          hoverColor: Palette.ink.withValues(alpha: .05),
          focusColor: Palette.focus.withValues(alpha: .22),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                Icon(icon, size: 19, color: color),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    name,
                    style: Theme.of(context).textTheme.bodyLarge!.copyWith(color: color, fontWeight: FontWeight.w500),
                  ),
                ),
                if (level != Level.good) LevelIcon(level, size: 17),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A part of the overview; its title opens the page.
class _Card extends StatelessWidget {
  final String title;
  final VoidCallback? open;
  final List<Widget> children;
  const _Card(this.title, this.open, this.children);

  @override
  Widget build(BuildContext context) {
    final head = Text(title, style: Theme.of(context).textTheme.titleMedium);
    return Panel(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          open == null
              ? Padding(padding: const EdgeInsets.fromLTRB(Gap.l, 11, Gap.l, 11), child: head)
              : Tap(
                  onTap: open!,
                  child: Row(
                    children: [
                      Expanded(child: head),
                      const Arrow(),
                    ],
                  ),
                ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.l, 0, Gap.l, Gap.m),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
          ),
        ],
      ),
    );
  }
}

class _Pair extends StatelessWidget {
  final String name, value;
  final Level level;
  final bool strong;
  const _Pair(this.name, this.value, {this.level = Level.good, this.strong = true});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme.bodyLarge!.copyWith(fontFeatures: tabular);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: MergeSemantics(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: MediaQuery.textScalerOf(context).scale(strong ? 112 : 64),
              child: Text(name, style: text.copyWith(color: Palette.muted)),
            ),
            if (level != Level.good)
              Padding(padding: const EdgeInsets.only(top: 1, right: 6), child: LevelIcon(level, size: 17)),
            Expanded(
              child: Text(
                value,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: strong ? text.copyWith(fontWeight: FontWeight.w600) : text,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The four disks side by side: what differs is what matters.
class _DiskTable extends StatelessWidget {
  final Status s;
  final Verdict v;
  final void Function(Place) go;
  const _DiskTable(this.s, this.v, this.go);

  static const _widths = [2, 5, 3, 5, 4, 5, 4];

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    Widget row(List<Widget> cells) => Row(
      children: [
        for (final (i, c) in cells.indexed) Expanded(flex: _widths[i], child: c),
        const SizedBox(width: 30),
      ],
    );
    Widget cell(String t, {String? extra, Level level = Level.good}) => Text.rich(
      TextSpan(
        text: t,
        children: [
          if (extra != null)
            TextSpan(
              text: '  $extra',
              style: TextStyle(
                color: level == Level.good ? Palette.muted : Palette.of(level),
                fontWeight: FontWeight.w600,
              ),
            ),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: text.bodyLarge!.copyWith(fontFeatures: tabular),
    );

    return Panel(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.l, 11, Gap.l, 9),
            child: row([
              for (final h in ['Disk', 'State', 'Heat', 'Bad sectors', 'Cable errors', 'Last test', 'Age'])
                Text(h, maxLines: 1, overflow: TextOverflow.ellipsis, style: text.bodyMedium),
            ]),
          ),
          for (final d in s.disks!) ...[
            const Divider(indent: Gap.l, endIndent: Gap.l),
            Tap(
              onTap: () => go((subject: Subject.disk, bay: d.bay)),
              child: Row(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        for (final (i, c) in _cells(d, cell, text).indexed) Expanded(flex: _widths[i], child: c),
                      ],
                    ),
                  ),
                  const Arrow(),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _cells(Disk d, Widget Function(String, {String? extra, Level level}) cell, TextTheme text) {
    final level = v.bay(d.bay), r = d.readings, test = r?.shortTest;
    // The disk counts an unreadable sector among those waiting too.
    final waiting = r == null ? 0 : max(r.waiting, r.unreadable), fresh = (r?.newSectors ?? 0) > 0;
    return [
      Text(
        '${d.bay ?? '?'}',
        style: text.bodyLarge!.copyWith(fontWeight: FontWeight.w600, fontFeatures: tabular),
      ),
      Row(
        children: [
          LevelIcon(level, size: 17),
          const SizedBox(width: 6),
          Expanded(
            child: cell(
              d.missing
                  ? 'Missing'
                  : level == Level.unknown
                  ? 'Unknown'
                  : wordOf(level),
            ),
          ),
        ],
      ),
      cell(d.temp == null ? '–' : '${d.temp} °C'),
      cell(
        r == null ? '–' : '${r.replaced + waiting}',
        extra: fresh
            ? '+${r!.newSectors} new'
            : waiting > 0
            ? '$waiting waiting'
            : null,
        level: fresh ? Level.problem : Level.warning,
      ),
      cell(
        r == null ? '–' : '${r.cable}',
        extra: (r?.newCable ?? 0) > 0 ? '+${r!.newCable} new' : null,
        level: Level.warning,
      ),
      cell(
        r == null
            ? '–'
            : test == null
            ? 'none'
            : '${test.result}, ${shortDate(test.time, s.time)}',
      ),
      cell(r == null ? '–' : '${(r.hours / 8766).toStringAsFixed(1)} years'),
    ];
  }
}
