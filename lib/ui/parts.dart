import 'package:flutter/material.dart';

import '../look/look.dart';
import '../protocol.dart';

/// What the NAS said before it stopped answering: all in grey, no colour left.
class Old extends StatelessWidget {
  final bool old;
  final Widget child;
  const Old(this.old, {super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    if (!old) return child;
    final theme = Theme.of(context), muted = context.look.muted;
    return _Old(
      child: Theme(
        data: theme.copyWith(textTheme: theme.textTheme.apply(bodyColor: muted, displayColor: muted)),
        child: DefaultTextStyle.merge(style: TextStyle(color: muted), child: child),
      ),
    );
  }
}

class _Old extends InheritedWidget {
  const _Old({required super.child});
  @override
  bool updateShouldNotify(_Old old) => false;
}

extension Tone on BuildContext {
  bool get old => dependOnInheritedWidgetOfExactType<_Old>() != null;

  /// The colour of words that say a state. What is fine is written as the rest.
  Color tone(Level level) => old
      ? look.muted
      : switch (level) {
          Level.good => look.ink,
          Level.warning => look.warning,
          Level.unknown => look.muted,
          Level.problem => look.bad,
        };

  TextTheme get words => Theme.of(this).textTheme;

  /// For what is compared or copied character by character.
  TextStyle get code => words.bodyMedium!.copyWith(fontFamily: lookFontCode, fontSize: LookText.small, height: 1.5);
}

/// The logo and the name of the app.
class Brand extends StatelessWidget {
  const Brand({super.key});

  @override
  Widget build(BuildContext context) => Row(children: [
        const Logo(),
        const SizedBox(width: 10),
        Flexible(
          child: Text('NAS health',
              overflow: TextOverflow.ellipsis,
              style: context.words.bodyLarge!.copyWith(fontWeight: LookWeight.strong)),
        ),
      ]);
}

class Logo extends StatelessWidget {
  const Logo({super.key});

  @override
  Widget build(BuildContext context) => Image.asset('assets/icon/nas-health.png',
      width: 28, height: 28, filterQuality: FilterQuality.medium, excludeFromSemantics: true);
}

/// A light of the NAS, an empty ring when nobody knows. [lit] goes from 0 to 1 when it comes on.
class Light extends StatelessWidget {
  final Level? level;
  final double size, lit;
  const Light(this.level, {super.key, this.size = 13, this.lit = 1});

  @override
  Widget build(BuildContext context) {
    final look = context.look;
    final color = context.old
        ? null
        : switch (level) {
            Level.good => look.mark,
            Level.warning => look.warning,
            Level.problem => look.bad,
            Level.unknown || null => null,
          };
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color?.withValues(alpha: lit),
        border: Border.all(
            color: color == null ? look.muted : Color.lerp(look.muted, color, lit)!, width: size > 10 ? 2 : 1.5),
      ),
    );
  }
}

/// The sign of what is not fine. Each has its shape, for those who do not tell the colours apart.
class Sign extends StatelessWidget {
  final Level level;
  final double size;
  const Sign(this.level, {super.key, this.size = 17});

  @override
  Widget build(BuildContext context) => level == Level.good
      ? const SizedBox()
      : Icon(
          switch (level) {
            Level.warning => Icons.warning_amber_rounded,
            Level.unknown => Icons.help_outline_rounded,
            _ => Icons.error_outline_rounded,
          },
          size: size,
          applyTextScaling: true,
          color: context.tone(level));
}

/// A value with its sign, in the colour of its state.
class Value extends StatelessWidget {
  final String text;
  final Level level;
  final TextStyle? style;
  final bool selectable;
  final int? maxLines;
  const Value(this.text, {super.key, this.level = Level.good, this.style, this.selectable = false, this.maxLines});

  @override
  Widget build(BuildContext context) {
    final style = (this.style ?? context.words.bodyMedium!).copyWith(color: context.tone(level));
    final words = selectable
        ? Copyable(text, style: style)
        : Text(text, maxLines: maxLines, overflow: maxLines == null ? null : TextOverflow.ellipsis, style: style);
    if (level == Level.good) return words;
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(padding: const EdgeInsets.only(top: 2, right: 6), child: Sign(level)),
      Expanded(child: words),
    ]);
  }
}

/// The top of a page on a computer. As LookHead, but a long title keeps the place it needs.
class Head extends StatelessWidget {
  final String title;
  final Level? level;
  final bool light;
  final String? note;
  final List<Widget> actions;
  const Head(this.title, {super.key, this.level, this.light = true, this.note, this.actions = const []});

  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: const BoxConstraints(minHeight: LookSize.control),
        child: Row(children: [
          if (light) ...[Light(level), const SizedBox(width: LookSpace.m)],
          Expanded(
            child: Semantics(
              liveRegion: true,
              child: Text.rich(
                TextSpan(text: title, style: context.words.headlineMedium, children: [
                  if (note case final n?) ...[
                    const WidgetSpan(child: SizedBox(width: 14)),
                    TextSpan(text: n, style: context.words.bodyMedium!.copyWith(color: context.look.muted)),
                  ],
                ]),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          for (final action in actions) Padding(padding: const EdgeInsets.only(left: LookSpace.s), child: action),
        ]),
      );
}

/// The same on a phone: the state on as many lines as it needs, then what explains it.
class Headline extends StatelessWidget {
  final String title;
  final String? text, trailing;

  /// Null when nobody knows.
  final Level? level;
  final bool light;
  const Headline(this.title, this.text, {super.key, this.level, this.light = true, this.trailing});

  @override
  Widget build(BuildContext context) {
    final style = context.words.headlineMedium!, line = MediaQuery.textScalerOf(context).scale(style.fontSize!) * style.height!;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Semantics(
        liveRegion: true,
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (light) SizedBox(height: line, child: Center(child: Light(level))),
          if (light) const SizedBox(width: 10),
          Expanded(child: Text(title, style: style)),
          if (trailing case final t?) Padding(padding: const EdgeInsets.only(left: LookSpace.m), child: Text(t, style: style)),
        ]),
      ),
      if (text case final t? when t.isNotEmpty)
        Padding(
            padding: const EdgeInsets.only(top: LookSpace.xs),
            child: Text(t, style: context.words.bodyMedium!.copyWith(color: context.look.muted))),
    ]);
  }
}

/// Words to select and copy. The keyboard passes over them: nothing would show that it is there.
class Copyable extends StatelessWidget {
  final String text;
  final TextStyle? style;
  const Copyable(this.text, {super.key, this.style});

  @override
  Widget build(BuildContext context) => Focus(
      canRequestFocus: false,
      descendantsAreTraversable: false,
      child: SelectableText(text, style: style));
}

/// What is not fine, the worst first, right under the title: what it is, what to do, and the button that goes there.
/// As LookTrouble, but with what is unknown, in grey, and words that can be copied: some are commands.
class Findings extends StatelessWidget {
  final List<Finding> findings;

  /// The page of a finding: its name, and how to open it.
  final (String, VoidCallback)? Function(Finding)? open;
  const Findings(this.findings, {super.key, this.open});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) => Column(children: [
          for (final (i, f) in findings.indexed)
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : LookSpace.m),
              child: switch (open?.call(f)) {
                null => _line(context, f),
                (final name, final go) when box.maxWidth > 560 =>
                  _line(context, f, end: ElevatedButton(onPressed: go, child: Text('Open $name'))),
                // Under a finger, the whole of it opens the page, where the words can be copied.
                (_, final go) => Press(
                    onTap: go,
                    child: _line(context, f,
                        copy: false, end: const Padding(padding: EdgeInsets.only(top: 3), child: Arrow()))),
              },
            ),
        ]),
      );

  Widget _line(BuildContext context, Finding f, {Widget? end, bool copy = true}) {
    final todo = context.words.bodyMedium!.copyWith(color: context.look.muted);
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(padding: const EdgeInsets.only(top: 2, right: 14), child: Sign(f.level, size: LookSize.icon)),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(f.text, style: context.words.titleMedium!.copyWith(fontWeight: LookWeight.normal)),
          if (f.action.isNotEmpty) copy ? Copyable(f.action, style: todo) : Text(f.action, style: todo),
        ]),
      ),
      if (end != null) Padding(padding: const EdgeInsets.only(left: LookSpace.l), child: end),
    ]);
  }
}

class Arrow extends StatelessWidget {
  const Arrow({super.key});
  @override
  Widget build(BuildContext context) =>
      Icon(Icons.chevron_right_rounded, size: 18, color: context.old ? context.look.muted : context.look.ink);
}

/// A row that opens a page. Its grey and its ring go a little past the words.
class Press extends StatefulWidget {
  final VoidCallback onTap;
  final Widget child;
  const Press({super.key, required this.onTap, required this.child});

  @override
  State<Press> createState() => _PressState();
}

class _PressState extends State<Press> {
  bool _over = false, _ring = false;

  @override
  Widget build(BuildContext context) => Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: widget.onTap,
          onHover: (v) => setState(() => _over = v),
          onHighlightChanged: (v) => setState(() => _over = v),
          onFocusChange: (v) => setState(() => _ring = v),
          hoverColor: Colors.transparent,
          focusColor: Colors.transparent,
          highlightColor: Colors.transparent,
          splashFactory: NoSplash.splashFactory,
          child: CustomPaint(
            painter: _PressPainter(_over ? context.look.hover : null, _ring ? context.look.select : null),
            child: MergeSemantics(child: Semantics(button: true, child: widget.child)),
          ),
        ),
      );
}

class _PressPainter extends CustomPainter {
  final Color? back, ring;
  const _PressPainter(this.back, this.ring);

  @override
  void paint(Canvas canvas, Size size) {
    final shape = RRect.fromLTRBR(-10, 0, size.width + 10, size.height, const Radius.circular(LookCorner.control));
    if (back case final c?) canvas.drawRRect(shape, Paint()..color = c);
    if (ring case final c?) {
      canvas.drawRRect(
          shape.deflate(1),
          Paint()
            ..color = c
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2);
    }
  }

  @override
  bool shouldRepaint(_PressPainter old) => old.back != back || old.ring != ring;
}

/// One value: its name, the value, and what it means.
class Fact {
  final String name, value;
  final String? note;
  final Level level;
  final bool selectable;

  /// In the place of the value.
  final Widget? child;
  const Fact(this.name, this.value, {this.note, this.level = Level.good, this.selectable = false, this.child});
}

/// Names in grey, values in ink. As LookFacts, but a long name leaves room for the value on a phone,
/// and the space under a row holds when the value has several lines.
class Facts extends StatelessWidget {
  final List<Fact> facts;
  final double gap;
  const Facts(this.facts, {super.key, this.gap = LookSpace.s});

  @override
  Widget build(BuildContext context) => Table(
        columnWidths: const {0: MinColumnWidth(IntrinsicColumnWidth(), FractionColumnWidth(.44)), 1: FlexColumnWidth()},
        children: [
          for (final (i, f) in facts.indexed)
            TableRow(children: [
              Padding(
                padding: EdgeInsets.only(right: 22, bottom: i == facts.length - 1 ? 0 : gap),
                child: Text(f.name, style: context.words.bodyMedium!.copyWith(color: context.look.muted)),
              ),
              Padding(
                padding: EdgeInsets.only(bottom: i == facts.length - 1 ? 0 : gap),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  f.child ?? Value(f.value, level: f.level, selectable: f.selectable),
                  if (f.note case final n? when n.isNotEmpty) Text(n, style: context.words.bodySmall),
                ]),
              ),
            ]),
        ],
      );
}

/// A group of a page: its title, and a detail beside it.
class Section extends StatelessWidget {
  final String title;
  final String? note;
  final Widget child;
  const Section(this.title, this.child, {super.key, this.note});

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Semantics(
          header: true,
          child: Text.rich(TextSpan(text: title, style: context.words.titleMedium, children: [
            if (note case final n?) ...[
              const WidgetSpan(child: SizedBox(width: LookSpace.s)),
              TextSpan(text: n, style: context.words.bodySmall),
            ],
          ])),
        ),
        const SizedBox(height: 10),
        child,
      ]);
}

/// A key, a fingerprint or a reply, on its own ground.
class Code extends StatelessWidget {
  final String text;
  const Code(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(LookSpace.m),
        decoration: BoxDecoration(color: context.look.surface, borderRadius: BorderRadius.circular(LookCorner.control)),
        child: Copyable(text, style: context.code),
      );
}

/// The free space, the number one comes for, and how full the storage is.
class Space extends StatelessWidget {
  final Pool? pool;
  const Space(this.pool, {super.key});

  @override
  Widget build(BuildContext context) {
    final used = pool?.used, free = pool?.free;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.end, spacing: LookSpace.m, children: [
        Text(free == null ? 'Free space unknown' : '${bytes(free)} free', style: context.words.displaySmall),
        if (free != null && used != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Text('${bytes(used)} used of ${bytes(used + free)}', style: context.words.bodySmall),
          ),
      ]),
      if (pool case final p?) Padding(padding: const EdgeInsets.only(top: LookSpace.m), child: SpaceBar(p)),
    ]);
  }
}

class SpaceBar extends StatelessWidget {
  final Pool pool;
  const SpaceBar(this.pool, {super.key});

  @override
  Widget build(BuildContext context) {
    final used = pool.used, free = pool.free;
    if (used == null || free == null || used + free == 0) return const SizedBox();
    final part = used / (used + free);
    return ExcludeSemantics(
      // LookGauge has no grey for what is old.
      child: context.old
          ? LinearProgressIndicator(value: part, minHeight: 8, color: context.look.muted)
          : LookGauge(part),
    );
  }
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

/// "at 14:00" today, "yesterday at 14:00", "on 3 May at 14:00" before.
String at(DateTime t, DateTime now) => DateUtils.isSameDay(t, now)
    ? 'at ${clock(t)}'
    : DateUtils.isSameDay(t, DateTime(now.year, now.month, now.day - 1))
        ? 'yesterday at ${clock(t)}'
        : 'on ${date(t, now)} at ${clock(t)}';

String bytes(int b) {
  if (b >= 1e12) return '${(b / 1e12).toStringAsFixed(1)} TB';
  return '${(b / 1e9).round()} GB';
}

String thousands(int n) => '$n'.replaceAllMapped(RegExp(r'(?<=\d)(?=(\d{3})+$)'), (_) => ',');
