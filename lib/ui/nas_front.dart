import 'dart:math';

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

const _green = Color(0xFF46E28C), _amber = Color(0xFFFFB83D), _red = Color(0xFFFF5B4E), _dark = Color(0xFF4B5359);

class _NasFrontState extends State<NasFront> with TickerProviderStateMixin {
  /// The bays light up one after the other when the NAS starts to answer.
  late final _lit = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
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
      aspectRatio: 1.42,
      child: LayoutBuilder(builder: (context, box) {
        final u = box.maxWidth / 100;
        return Container(
          padding: EdgeInsets.fromLTRB(3 * u, 3 * u, 3 * u, 0),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(4 * u),
            gradient: const LinearGradient(
                begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF4A5258), Color(0xFF2B3034)]),
            border: Border.all(color: const Color(0xFF59636A)),
            boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 18, offset: Offset(0, 8))],
          ),
          child: Column(children: [
            Expanded(
              child: Row(children: [
                for (var i = 1; i <= 4; i++) ...[
                  if (i > 1) SizedBox(width: 1.6 * u),
                  Expanded(child: _bay(i, disks.where((d) => d.bay == i).firstOrNull, u)),
                ],
              ]),
            ),
            SizedBox(height: 9 * u, child: _lip(u)),
          ]),
        );
      }),
    );
  }

  Widget _bay(int bay, Disk? disk, double u) {
    final s = widget.status;
    final fault = disk == null ? null : diskFault(disk, s?.tempAlert);
    final hot = fault != null && disk!.state == 'ONLINE' && (disk.errors ?? 0) == 0;
    final color = s == null
        ? _dark
        : fault != null
            ? (hot ? _amber : _red)
            : disk == null || disk.state == null || disk.temp == null
                ? _amber
                : _green;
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
            painter: _TrayPainter(Color.lerp(_dark, color, light)!, light),
            child: Padding(
              padding: EdgeInsets.fromLTRB(2.4 * u, 1.7 * u, 1 * u, 2.4 * u),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('$bay',
                    style: TextStyle(fontSize: 5 * u, height: 1.1, fontWeight: FontWeight.w500, color: const Color(0xFF9BA6AD))),
                const Spacer(),
                Opacity(
                  opacity: light,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(value,
                        style: TextStyle(
                            fontSize: 10 * u,
                            height: 1,
                            fontWeight: FontWeight.w600,
                            fontFeatures: tabular,
                            color: color == _green ? const Color(0xFFF1F5F6) : color)),
                  ),
                ),
              ]),
            ),
          );
        },
      ),
    );
  }

  /// The strip under the bays, with the power light.
  Widget _lip(double u) => AnimatedBuilder(
        animation: _pulse,
        builder: (context, _) {
          final (color, light) = switch (widget.power) {
            Power.off => (_dark, 0.0),
            Power.waking => (Color.lerp(_dark, _amber, _pulse.value)!, _pulse.value),
            Power.on => (_green, 1.0),
          };
          return Row(children: [
            SizedBox(width: 2.4 * u),
            Container(
              width: 5 * u,
              height: 5 * u,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                  shape: BoxShape.circle, color: const Color(0xFF1C2023), border: Border.all(color: const Color(0xFF59636A))),
              child: Container(width: 2.2 * u, height: 2.2 * u, decoration: _led(color, light, u)),
            ),
            const Spacer(),
            for (final w in [7.0, 4.0])
              Container(
                width: w * u,
                height: 1.5 * u,
                margin: EdgeInsets.only(right: 2 * u),
                decoration: BoxDecoration(color: const Color(0xFF16191B), borderRadius: BorderRadius.circular(.5 * u)),
              ),
          ]);
        },
      );
}

BoxDecoration _led(Color c, double light, double u) => BoxDecoration(
    shape: BoxShape.circle,
    color: c,
    boxShadow: [BoxShadow(color: c.withValues(alpha: .7 * light), blurRadius: 2.4 * u, spreadRadius: .3 * u)]);

/// A disk tray: a light at the top, ventilation slots, a latch at the bottom.
class _TrayPainter extends CustomPainter {
  final Color led;
  final double light;
  _TrayPainter(this.led, this.light);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final tray = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(w * .08));
    canvas.drawRRect(
        tray,
        Paint()
          ..shader = const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF30363A), Color(0xFF1E2225)]).createShader(Offset.zero & size));
    canvas.drawRRect(
        tray.deflate(.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..color = const Color(0xFF15181A));
    // Upper edge catches the light.
    canvas.drawLine(Offset(w * .08, 1.5), Offset(w * .92, 1.5), Paint()..color = const Color(0xFF4F585E));

    final slot = Paint()
      ..color = const Color(0xFF121517)
      ..strokeCap = StrokeCap.round
      ..strokeWidth = max(1.5, w * .045);
    for (var i = 0; i < 7; i++) {
      final x = w * (.15 + i * .7 / 6);
      canvas.drawLine(Offset(x, h * .27), Offset(x, h * .6), slot);
    }

    final c = Offset(w * .84, h * .095), r = w * .05;
    if (light > 0) {
      canvas.drawCircle(
          c,
          r * 2.4,
          Paint()
            ..color = led.withValues(alpha: .55 * light)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 1.4));
    }
    canvas.drawCircle(c, r, Paint()..color = led);
  }

  @override
  bool shouldRepaint(_TrayPainter old) => old.led != led || old.light != light;
}
