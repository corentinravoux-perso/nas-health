import 'package:flutter/material.dart';

import '../protocol.dart';
import 'theme.dart';

enum Power { off, waking, on }

/// The front of the NAS: four bays, dark when it does not answer.
class NasFront extends StatefulWidget {
  final Status? status;
  final Power power;
  const NasFront({super.key, this.status, required this.power});

  @override
  State<NasFront> createState() => _NasFrontState();
}

const _unlit = Color(0xFF45525A);

class _NasFrontState extends State<NasFront> with TickerProviderStateMixin {
  /// The bays light up one after the other when the NAS starts to answer.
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
    final disks = widget.status?.disks ?? const <Disk>[];
    return AspectRatio(
      aspectRatio: 1.36,
      child: LayoutBuilder(builder: (context, box) {
        // Everything is drawn in hundredths of the width.
        final u = box.maxWidth / 100;
        return CustomPaint(
          painter: _CasePainter(u),
          child: Padding(
            // The cage is 3 inside the case; the case leaves 4 for its feet.
            padding: EdgeInsets.fromLTRB(4.2 * u, 4.2 * u, 4.2 * u, 4 * u),
            child: Column(children: [
              Expanded(
                child: Row(children: [
                  for (var i = 1; i <= 4; i++) ...[
                    if (i > 1) SizedBox(width: 1.2 * u),
                    Expanded(child: _bay(i, disks.where((d) => d.bay == i).firstOrNull, u)),
                  ],
                ]),
              ),
              SizedBox(height: 9.6 * u, child: _lip(u)),
            ]),
          ),
        );
      }),
    );
  }

  Widget _bay(int bay, Disk? disk, double u) {
    final s = widget.status;
    final fault = disk == null ? null : diskFault(disk, s?.tempAlert);
    final hot = fault != null && disk!.state == 'ONLINE' && (disk.errors ?? 0) == 0;
    final color = s == null
        ? _unlit
        : fault != null
            ? (hot ? Palette.unsure : Palette.bad)
            : disk == null || disk.state == null || disk.temp == null
                ? Palette.unsure
                : Palette.good;
    final value = s == null
        ? ''
        : disk?.temp != null
            ? '${disk!.temp}°'
            : fault != null
                ? 'Fault'
                : '?';
    return Semantics(
      label: s == null ? 'Bay $bay' : 'Bay $bay: ${fault ?? (disk?.temp == null ? 'unknown' : '${disk!.temp} °C, fine')}',
      excludeSemantics: true,
      child: AnimatedBuilder(
        animation: _lit,
        builder: (context, _) {
          final light = s == null ? 0.0 : Interval(bay * .15 - .15, bay * .15 + .3, curve: Curves.easeOut).transform(_lit.value);
          return CustomPaint(
            painter: _TrayPainter(Color.lerp(_unlit, color, light)!, light),
            child: Padding(
              padding: EdgeInsets.fromLTRB(2.3 * u, 1.9 * u, 1.4 * u, 2.3 * u),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('$bay',
                    textScaler: TextScaler.noScaling,
                    style: TextStyle(fontSize: 4.4 * u, height: 1, fontWeight: FontWeight.w500, color: Palette.muted)),
                const Spacer(),
                Opacity(
                  opacity: light,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(value,
                        textScaler: TextScaler.noScaling,
                        style: TextStyle(
                            fontSize: 9 * u,
                            height: 1,
                            letterSpacing: -.02 * 9 * u,
                            fontWeight: FontWeight.w600,
                            fontFeatures: tabular,
                            color: color == Palette.good ? Palette.ink : color)),
                  ),
                ),
              ]),
            ),
          );
        },
      ),
    );
  }

  /// The strip under the bays: power button, then two USB ports.
  Widget _lip(double u) => AnimatedBuilder(
        animation: _pulse,
        builder: (context, _) {
          final (color, light) = switch (widget.power) {
            Power.off => (_unlit, 0.0),
            Power.waking => (Color.lerp(_unlit, Palette.unsure, _pulse.value)!, _pulse.value),
            Power.on => (Palette.good, 1.0),
          };
          return Padding(
            padding: EdgeInsets.symmetric(horizontal: 2 * u),
            child: Row(children: [
              CustomPaint(size: Size.square(4.8 * u), painter: _PowerPainter(color, light)),
              const Spacer(),
              for (final w in [6.4, 3.6])
                Container(
                  width: w * u,
                  height: 1.7 * u,
                  margin: EdgeInsets.only(left: 1.8 * u),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0C1012),
                    borderRadius: BorderRadius.circular(.5 * u),
                    border: Border.all(color: const Color(0xFF48555C), width: .25 * u),
                  ),
                ),
            ]),
          );
        },
      );
}

Paint _down(Rect r, List<Color> colors) =>
    Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: colors).createShader(r);

/// The metal case, on its feet, with the dark cage the trays slide into.
class _CasePainter extends CustomPainter {
  final double u;
  _CasePainter(this.u);

  @override
  void paint(Canvas canvas, Size size) {
    final h = size.height - 3 * u;
    final body = Rect.fromLTWH(0, 0, size.width, h);
    final round = Radius.circular(3.4 * u);

    // It stands on something.
    canvas.drawOval(
        Rect.fromLTWH(3 * u, h - u, size.width - 6 * u, 4.6 * u),
        Paint()
          ..color = const Color(0xC0000000)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 1.8 * u));
    for (final x in [9.0, 79.0]) {
      canvas.drawRRect(
          RRect.fromRectAndCorners(Rect.fromLTWH(x * u, h - u, 12 * u, 2.8 * u),
              bottomLeft: Radius.circular(u), bottomRight: Radius.circular(u)),
          Paint()..color = const Color(0xFF080B0C));
    }

    final outer = RRect.fromRectAndRadius(body, round);
    canvas.drawRRect(outer, _down(body, const [Color(0xFF47535A), Color(0xFF343E44), Color(0xFF252D32)]));
    // The upper edge catches the light, the lower one does not.
    canvas.drawRRect(
        outer.deflate(.2 * u),
        _down(body, const [Color(0xFF7C8B93), Color(0xFF465259), Color(0xFF1B2226)])
          ..style = PaintingStyle.stroke
          ..strokeWidth = .4 * u);

    final cage = Rect.fromLTRB(3 * u, 3 * u, size.width - 3 * u, size.height - 12.4 * u);
    canvas.drawRRect(RRect.fromRectAndRadius(cage, Radius.circular(1.8 * u)), Paint()..color = const Color(0xFF0A0E10));
    canvas.drawRRect(
        RRect.fromRectAndRadius(cage, Radius.circular(1.8 * u)),
        _down(cage, const [Color(0xFF12181B), Color(0xFF5B6970)])
          ..style = PaintingStyle.stroke
          ..strokeWidth = .3 * u);
  }

  @override
  bool shouldRepaint(_CasePainter old) => old.u != u;
}

/// A disk tray: a light, ventilation slots, and a plate for the temperature.
class _TrayPainter extends CustomPainter {
  final Color led;
  final double light;
  _TrayPainter(this.led, this.light);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height, r = Offset.zero & size;
    final tray = RRect.fromRectAndRadius(r, Radius.circular(w * .06));
    canvas.drawRRect(tray, _down(r, const [Color(0xFF2F393F), Color(0xFF20282C)]));
    canvas.drawRRect(
        tray.deflate(w * .008),
        _down(r, const [Color(0xFF5A6870), Color(0xFF2C363B), Color(0xFF1A2125)])
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * .016);

    // Slots: a dark cut, with the light on its lower lip.
    const slots = 8;
    final sw = w * .042, top = h * .25, bottom = h * .6;
    for (var i = 0; i < slots; i++) {
      final x = w * .13 + i * (w * .74 - sw) / (slots - 1);
      final cut = RRect.fromRectAndRadius(Rect.fromLTRB(x, top, x + sw, bottom), Radius.circular(sw / 2));
      canvas.drawRRect(cut.shift(Offset(0, w * .012)), Paint()..color = const Color(0xFF46535A));
      canvas.drawRRect(cut, Paint()..color = const Color(0xFF0B0F11));
    }

    final c = Offset(w * .85, h * .087), d = w * .05;
    if (light > 0) {
      canvas.drawCircle(
          c,
          d * 1.7,
          Paint()
            ..color = led.withValues(alpha: .5 * light)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, d));
    }
    canvas.drawCircle(c, d, Paint()..color = led);
  }

  @override
  bool shouldRepaint(_TrayPainter old) => old.led != led || old.light != light;
}

class _PowerPainter extends CustomPainter {
  final Color led;
  final double light;
  _PowerPainter(this.led, this.light);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero), r = size.width / 2, rect = Offset.zero & size;
    canvas.drawCircle(c, r, _down(rect, const [Color(0xFF161C1F), Color(0xFF2C363B)]));
    canvas.drawCircle(
        c,
        r * .94,
        _down(rect, const [Color(0xFF12181B), Color(0xFF66757D)])
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * .12);
    if (light > 0) {
      canvas.drawCircle(
          c,
          r * .62,
          Paint()
            ..color = led.withValues(alpha: .5 * light)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * .35));
    }
    canvas.drawCircle(c, r * .4, Paint()..color = led);
  }

  @override
  bool shouldRepaint(_PowerPainter old) => old.led != led || old.light != light;
}
