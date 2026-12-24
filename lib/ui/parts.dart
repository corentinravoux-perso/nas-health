import 'package:flutter/material.dart';

import '../protocol.dart';
import 'theme.dart';

/// Each state has its shape too, for those who do not tell the colours apart.
class LevelIcon extends StatelessWidget {
  final Level level;
  final double size;
  const LevelIcon(this.level, {super.key, required this.size});

  @override
  Widget build(BuildContext context) => Icon(
      switch (level) {
        Level.good => Icons.check_circle_rounded,
        Level.warning => Icons.warning_rounded,
        Level.unknown => Icons.help_rounded,
        Level.problem => Icons.error_rounded,
      },
      size: MediaQuery.textScalerOf(context).scale(size),
      color: Palette.of(level));
}

/// The state in one large sentence, then what explains it.
class Headline extends StatelessWidget {
  final String title;
  final List<String> lines;

  /// Null when nobody knows.
  final Level? level;
  final String? trailing;
  const Headline(this.title, this.lines, {super.key, this.level, this.trailing});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Semantics(
        liveRegion: true,
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (level case final l?)
            Padding(padding: const EdgeInsets.only(top: 2, right: 10), child: LevelIcon(l, size: 28)),
          Expanded(child: Text(title, style: text.headlineMedium)),
          if (trailing case final t?)
            Padding(
                padding: const EdgeInsets.only(left: Gap.m),
                child: Text(t, style: text.headlineMedium!.copyWith(fontFeatures: tabular))),
        ]),
      ),
      for (final l in lines)
        if (l.isNotEmpty)
          Padding(
              padding: const EdgeInsets.only(top: Gap.s),
              child: Text(l, style: text.bodyLarge!.copyWith(color: Palette.muted))),
    ]);
  }
}

/// What is not fine, the worst first, in a panel of the colour of the worst.
/// A finding with a page opens it; the others say here what to do.
class Findings extends StatelessWidget {
  final List<Finding> findings;
  final VoidCallback? Function(Finding)? open;
  const Findings(this.findings, {super.key, this.open});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme, color = Palette.of(findings.first.level);
    return Panel(
      state: color,
      padding: EdgeInsets.zero,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (i, f) in findings.indexed) ...[
          if (i > 0) Divider(color: color.withValues(alpha: .2), indent: Gap.l, endIndent: Gap.l),
          _tap(
            open?.call(f),
            (arrow) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(padding: const EdgeInsets.only(top: 1, right: 10), child: LevelIcon(f.level, size: 20)),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text(f.text, style: text.bodyLarge),
                  if (arrow == null && f.action.isNotEmpty)
                    Padding(
                        padding: const EdgeInsets.only(top: 2),
                        // A command can be copied.
                        child: SelectableText(f.action, style: text.bodyMedium)),
                ]),
              ),
              ?arrow,
            ]),
          ),
        ],
      ]),
    );
  }

  Widget _tap(VoidCallback? go, Widget Function(Widget? arrow) child) => go == null
      ? Padding(padding: const EdgeInsets.symmetric(horizontal: Gap.l, vertical: 11), child: child(null))
      : Tap(onTap: go, child: child(const Arrow()));
}

class Arrow extends StatelessWidget {
  const Arrow({super.key});
  @override
  Widget build(BuildContext context) => const Padding(
      padding: EdgeInsets.only(left: Gap.s), child: Icon(Icons.chevron_right_rounded, size: 22, color: Palette.muted));
}

/// A row of a panel that opens a page.
class Tap extends StatelessWidget {
  final VoidCallback onTap;
  final Widget child;
  const Tap({super.key, required this.onTap, required this.child});

  @override
  Widget build(BuildContext context) => Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(radius - 1),
          hoverColor: Palette.ink.withValues(alpha: .05),
          focusColor: Palette.focus.withValues(alpha: .22),
          highlightColor: Palette.ink.withValues(alpha: .06),
          splashColor: Palette.ink.withValues(alpha: .05),
          child: MergeSemantics(
            child: Semantics(
              button: true,
              child: Padding(padding: const EdgeInsets.symmetric(horizontal: Gap.l, vertical: 11), child: child),
            ),
          ),
        ),
      );
}

/// One value of a page: its name, the value, and what it means.
class Fact extends StatelessWidget {
  final String name, value;
  final String? note;
  final Level level;
  final bool selectable;
  const Fact(this.name, this.value, {super.key, this.note, this.level = Level.good, this.selectable = false});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final style = text.bodyLarge!.copyWith(fontWeight: FontWeight.w600, fontFeatures: tabular);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Gap.m),
      child: MergeSemantics(
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(flex: 2, child: Text(name, style: text.bodyLarge!.copyWith(color: Palette.muted))),
          const SizedBox(width: Gap.m),
          Expanded(
            flex: 3,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (level != Level.good)
                  Padding(padding: const EdgeInsets.only(top: 2, right: 6), child: LevelIcon(level, size: 18)),
                Expanded(child: selectable ? SelectableText(value, style: style) : Text(value, style: style)),
              ]),
              if (note case final n?) Text(n, style: text.bodyMedium),
            ]),
          ),
        ]),
      ),
    );
  }
}

class Facts extends StatelessWidget {
  final List<Widget> facts;
  const Facts(this.facts, {super.key});

  @override
  Widget build(BuildContext context) => Panel(
        padding: const EdgeInsets.symmetric(horizontal: Gap.l, vertical: Gap.xs),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (i, f) in facts.indexed) ...[if (i > 0) const Divider(), f],
        ]),
      );
}

class SpaceBar extends StatelessWidget {
  final Pool pool;
  const SpaceBar(this.pool, {super.key});

  @override
  Widget build(BuildContext context) {
    final used = pool.used, free = pool.free;
    if (used == null || free == null || used + free == 0) return const SizedBox();
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: LinearProgressIndicator(
            value: used / (used + free), minHeight: 8, color: Palette.ink, backgroundColor: Palette.line),
      ),
    );
  }
}

/// What is no longer true for sure has no colour.
class Greyed extends StatelessWidget {
  final bool grey;
  final Widget child;
  const Greyed(this.grey, {super.key, required this.child});

  @override
  Widget build(BuildContext context) => ColorFiltered(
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

String speed(int megabits) =>
    megabits >= 1000 ? '${megabits / 1000} Gb/s'.replaceFirst('.0 ', ' ') : '$megabits Mb/s';

String count(int v, String unit) => '$v $unit${v == 1 ? '' : 's'}';

String span(Duration d) {
  if (d.inMinutes < 1) return 'less than a minute';
  if (d.inHours < 1) return count(d.inMinutes, 'minute');
  if (d.inDays < 1) return count(d.inHours, 'hour');
  return count(d.inDays, 'day');
}

String ago(Duration d) => '${span(d)} ago'.replaceFirst('less', 'Less');

String clock(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

const _months = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July', //
  'August', 'September', 'October', 'November', 'December',
];

String date(DateTime t, DateTime now) => '${t.day} ${_months[t.month - 1]}${t.year == now.year ? '' : ' ${t.year}'}';

String shortDate(DateTime t, DateTime now) =>
    '${t.day} ${_months[t.month - 1].substring(0, 3)}${t.year == now.year ? '' : ' ${t.year}'}';

/// "at 14:00" today, "on 3 May" before.
String at(DateTime t, DateTime now) =>
    DateUtils.isSameDay(t, now) ? 'at ${clock(t)}' : 'on ${date(t, now)} at ${clock(t)}';

String bytes(int b) {
  if (b >= 1e12) return '${(b / 1e12).toStringAsFixed(1)} TB';
  return '${(b / 1e9).round()} GB';
}

String thousands(int n) => '$n'.replaceAllMapped(RegExp(r'(?<=\d)(?=(\d{3})+$)'), (_) => ',');
