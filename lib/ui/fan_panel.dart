import 'package:flutter/material.dart';

import '../controller.dart';
import '../protocol.dart';
import 'parts.dart';
import 'theme.dart';

/// The one setting of the NAS in this app: how eager its fans are.
class FanPanel extends StatelessWidget {
  final NasController nas;
  final Fan fan;
  const FanPanel(this.nas, this.fan, {super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme, asked = nas.fanAsked, chosen = asked ?? fan.mode;
    final ready = nas.status != null && fan.controlled == true && (nas.work == Work.none || nas.work == Work.asking);
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Expanded(child: Text('Fans', style: text.titleMedium)),
          Text(fan.speeds ?? 'Speed unknown', style: text.bodyMedium!.copyWith(fontFeatures: tabular)),
        ]),
        const SizedBox(height: Gap.m),
        Row(children: [
          for (final m in FanMode.values) ...[
            if (m != FanMode.values.first) const SizedBox(width: Gap.s),
            Expanded(
              child: Semantics(
                selected: m == chosen,
                child: OutlinedButton(
                  onPressed: ready && asked == null ? () => m == fan.mode ? null : nas.setFan(m) : null,
                  style: ButtonStyle(
                    padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: Gap.xs)),
                    foregroundColor: WidgetStatePropertyAll(m == chosen ? Palette.ink : Palette.muted),
                    backgroundColor: WidgetStatePropertyAll(m == chosen ? Palette.raised : Palette.ground),
                    side: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.focused)
                        ? const BorderSide(color: Palette.focus, width: 2)
                        : BorderSide(color: m == chosen ? Palette.ink : Palette.line, width: m == chosen ? 1.5 : 1)),
                  ),
                  child: FittedBox(fit: BoxFit.scaleDown, child: Text(m.label)),
                ),
              ),
            ),
          ],
        ]),
        const SizedBox(height: Gap.m),
        if (nas.fanNote case final note?) ...[
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Padding(padding: EdgeInsets.only(top: 2, right: Gap.s), child: LevelIcon(Level.warning, size: 17)),
            Expanded(child: Text(note, style: text.bodyLarge)),
          ]),
          const SizedBox(height: Gap.s),
        ],
        Text(
          asked != null
              ? 'Asking the NAS…'
              : fan.controlled != true
                  ? 'The NAS does not control its fans now, so this choice has no effect.'
                  : [
                      switch (chosen) {
                        FanMode.quiet => 'As slow as possible while the disks are cool enough.',
                        FanMode.normal => 'A little faster as the disks warm up.',
                        FanMode.cool => 'Faster and louder, for cooler disks.',
                        null => 'The choice in use is not known.',
                      },
                      if (fan.reason case final r?) 'Faster now: $r',
                      'When something gets hot, the NAS speeds them up whatever you choose.',
                    ].join(' '),
          style: text.bodyMedium,
        ),
      ]),
    );
  }
}
