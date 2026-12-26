import 'package:flutter/material.dart';

import '../controller.dart';
import '../look/look.dart';
import '../protocol.dart';
import 'parts.dart';

/// The one setting of the NAS in this app: how eager its fans are.
class FanPanel extends StatelessWidget {
  final NasController nas;
  final Fan fan;
  const FanPanel(this.nas, this.fan, {super.key});

  @override
  Widget build(BuildContext context) {
    final asked = nas.fanAsked, chosen = asked ?? fan.mode;
    final ready = nas.status != null && fan.controlled == true && (nas.work == Work.none || nas.work == Work.asking);
    return Section(
      'Fans',
      note: fan.speeds ?? 'speed unknown',
      Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: LookSpace.s, children: [
        // LookTabs cannot be off.
        ExcludeFocus(
          excluding: !ready,
          child: IgnorePointer(
            ignoring: !ready,
            child: Opacity(
              opacity: ready ? 1 : .5,
              child: Semantics(
                enabled: ready,
                child: LookTabs(
                  [for (final m in FanMode.values) m.label],
                  selected: chosen?.index ?? -1,
                  onChanged: (i) {
                    if (asked == null && FanMode.values[i] != fan.mode) nas.setFan(FanMode.values[i]);
                  },
                ),
              ),
            ),
          ),
        ),
        if (nas.fanNote case final note?) Value(note, level: Level.warning),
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
          style: context.words.bodyMedium!.copyWith(color: context.look.muted),
        ),
      ]),
    );
  }
}
