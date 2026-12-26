import 'package:flutter/material.dart';

import '../look/look.dart';
import '../protocol.dart';
import 'parts.dart';

enum Power { off, waking, on }

/// The front of the NAS: four disks and its foot, without lights when it does not answer. A disk opens its page.
class NasFront extends StatefulWidget {
  final Status? status;
  final Power power;
  final void Function(int bay)? onBay;

  /// On a phone: a little smaller, and less said of the fans.
  final bool small;
  const NasFront({super.key, this.status, required this.power, this.onBay, this.small = false});

  @override
  State<NasFront> createState() => _NasFrontState();
}

class _NasFrontState extends State<NasFront> with TickerProviderStateMixin {
  /// The disks light up one after the other when the NAS starts to answer.
  late final _lit = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));
  late final _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _follow();
  }

  @override
  void didUpdateWidget(NasFront old) {
    super.didUpdateWidget(old);
    _follow();
  }

  void _follow() {
    final still = MediaQuery.disableAnimationsOf(context);
    if (widget.power == Power.on) {
      still ? _lit.value = 1 : _lit.forward();
    } else {
      _lit.value = 0;
    }
    if (widget.power == Power.waking && !still) {
      if (!_pulse.isAnimating) _pulse.repeat(reverse: true);
    } else {
      _pulse
        ..stop()
        ..value = 1;
    }
  }

  @override
  void dispose() {
    _lit.dispose();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final disks = widget.status?.disks ?? const <Disk>[], small = widget.small;
    final verdict = widget.status == null ? null : Verdict.of(widget.status!);
    return Container(
      height: small ? 200 : 236,
      padding: EdgeInsets.all(small ? 10 : 12),
      decoration: BoxDecoration(
        border: Border.all(color: widget.power == Power.on ? context.look.ink : context.look.muted, width: 2),
        borderRadius: BorderRadius.circular(small ? 12 : 13),
      ),
      child: Column(children: [
        Expanded(
          child: Row(spacing: small ? 7 : 9, children: [
            for (var i = 1; i <= 4; i++) Expanded(child: _bay(i, disks.where((d) => d.bay == i).firstOrNull, verdict)),
          ]),
        ),
        SizedBox(height: small ? 7 : 9),
        SizedBox(height: small ? 18 : LookSpace.xl, child: _foot()),
      ]),
    );
  }

  Widget _bay(int bay, Disk? disk, Verdict? verdict) {
    final level = verdict == null ? null : disk == null ? Level.unknown : verdict.bay(bay);
    final value = level == null
        ? ''
        : disk?.temp != null
            ? '${disk!.temp}°'
            : disk?.missing ?? false
                ? 'Missing'
                : level == Level.problem
                    ? 'Fault'
                    : '?';
    final open = level == null || disk == null || widget.onBay == null ? null : () => widget.onBay!(bay);
    return Semantics(
      label: level == null
          ? 'Bay $bay'
          : 'Bay $bay: ${[
              if (disk?.temp != null) '${disk!.temp} °C',
              switch (level) {
                Level.good => 'healthy',
                Level.warning => 'to look at',
                Level.unknown => 'not everything is known',
                Level.problem => disk!.missing ? 'missing' : 'in trouble',
              },
            ].join(', ')}',
      button: open != null,
      onTap: open,
      excludeSemantics: true,
      child: _Touch(
        onTap: open,
        builder: (over, focused) => AnimatedBuilder(
          animation: _lit,
          builder: (context, _) {
            final look = context.look, words = context.words;
            final lit = level == null
                ? 0.0
                : Interval(bay * .15 - .15, bay * .15 + .3, curve: Curves.easeOut).transform(_lit.value);
            // The edge of a disk that needs a look takes the colour of its light.
            final edge = focused
                ? look.select
                : level == Level.problem || level == Level.warning
                    ? context.tone(level!).withValues(alpha: lit)
                    : null;
            return Container(
              padding: widget.small ? const EdgeInsets.all(9) : const EdgeInsets.fromLTRB(12, 10, 12, 11),
              decoration: BoxDecoration(color: over ? look.hover : look.button, borderRadius: BorderRadius.circular(4)),
              foregroundDecoration: edge == null
                  ? null
                  : BoxDecoration(
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: edge, width: 2, strokeAlign: BorderSide.strokeAlignOutside)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Text('$bay',
                      textScaler: TextScaler.noScaling,
                      style: words.bodyMedium!.copyWith(height: 1, color: look.muted)),
                  Light(level, size: 8, lit: lit),
                ]),
                const SizedBox(height: 13),
                Expanded(child: CustomPaint(painter: _Slots(look.ground))),
                const SizedBox(height: 12),
                SizedBox(
                  height: LookText.lead,
                  child: Opacity(
                    opacity: lit,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(value,
                          textScaler: TextScaler.noScaling,
                          style: words.titleLarge!.copyWith(
                              height: 1,
                              fontWeight: LookWeight.strong,
                              color: disk?.temp != null ? null : context.tone(level ?? Level.good))),
                    ),
                  ),
                ),
              ]),
            );
          },
        ),
      ),
    );
  }

  /// Under the disks: the light of the NAS, and its fans.
  Widget _foot() => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Row(children: [
          AnimatedBuilder(
            animation: _pulse,
            builder: (context, _) => switch (widget.power) {
              Power.off => const Light(null, size: 8),
              Power.waking => Light(Level.warning, size: 8, lit: _pulse.value),
              Power.on => const Light(Level.good, size: 8),
            },
          ),
          const SizedBox(width: LookSpace.m),
          if (widget.status?.fan case final fan?)
            Expanded(
              child: Text(
                [
                  if (fan.controlled == false)
                    'Fans not controlled'
                  else
                    'Fans ${fan.mode?.label.toLowerCase() ?? 'on an unknown choice'}',
                  if (!widget.small) ?fan.speeds,
                ].join(', '),
                textAlign: TextAlign.end,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textScaler: TextScaler.noScaling,
                style: context.words.bodySmall,
              ),
            ),
        ]),
      );
}

/// The finger, the pointer and the keyboard on a disk, which draws them itself.
class _Touch extends StatefulWidget {
  final VoidCallback? onTap;
  final Widget Function(bool over, bool focused) builder;
  const _Touch({required this.onTap, required this.builder});

  @override
  State<_Touch> createState() => _TouchState();
}

class _TouchState extends State<_Touch> {
  bool _hovered = false, _focused = false, _pressed = false;

  @override
  Widget build(BuildContext context) {
    final on = widget.onTap != null;
    return FocusableActionDetector(
      enabled: on,
      mouseCursor: on ? SystemMouseCursors.click : MouseCursor.defer,
      onShowHoverHighlight: (v) => setState(() => _hovered = v),
      onShowFocusHighlight: (v) => setState(() => _focused = v),
      actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => widget.onTap?.call())},
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onTapDown: on ? (_) => setState(() => _pressed = true) : null,
        onTapUp: on ? (_) => setState(() => _pressed = false) : null,
        onTapCancel: on ? () => setState(() => _pressed = false) : null,
        child: widget.builder(on && (_hovered || _pressed), on && _focused),
      ),
    );
  }
}

/// The openings of a disk: as many whole ones as its width takes.
class _Slots extends CustomPainter {
  final Color color;
  const _Slots(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    for (var x = 0.0; x + 4 <= size.width; x += 10) {
      canvas.drawRect(Rect.fromLTWH(x, 0, 4, size.height), paint);
    }
  }

  @override
  bool shouldRepaint(_Slots old) => old.color != color;
}
