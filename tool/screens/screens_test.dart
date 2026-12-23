// Renders the screens to PNG with the real fonts, for design review.
//   flutter test tool/screens --update-goldens   →  tool/screens/out/*.png
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nas_health/controller.dart';
import 'package:nas_health/nas_client.dart';
import 'package:nas_health/protocol.dart';
import 'package:nas_health/store.dart';
import 'package:nas_health/ui/home_page.dart';
import 'package:nas_health/ui/settings_page.dart';
import 'package:nas_health/ui/setup_page.dart';
import 'package:nas_health/ui/theme.dart';

final key = newKey('nas-health-laptop');
const print = 'SHA256:x4+o0+Ft5DAoQ+8S2kjT83OVabzmUVuHBeguAQm9rP4';

Status status([void Function(Map<String, dynamic>)? change]) {
  final now = DateTime(2026, 5, 4, 14, 12).millisecondsSinceEpoch ~/ 1000;
  final j = jsonDecode(jsonEncode({
    'version': 1, 'time': now, 'uptime_s': 7300, 'mac': '02:00:00:00:00:01',
    'problems': [], 'problems_checked': now - 720,
    'pool': {'state': 'ONLINE', 'used_bytes': 612000000000, 'free_bytes': 1948000000000, 'activity': null},
    'disks': [for (final (i, t) in [41, 42, 43, 41].indexed) {'bay': i + 1, 'id': 'ata', 'state': 'ONLINE', 'temp_c': t, 'errors': 0}],
    'temp_alert_c': 50, 'last_snapshot': now - 720, 'updates_pending': 0, 'restart_needed': false,
  })) as Map<String, dynamic>;
  change?.call(j);
  return Status.parse(jsonEncode(j));
}

NasController nas(void Function(NasController) set) {
  final c = NasController(MemoryStore())
    ..phase = Phase.home
    ..setup = Setup(key: key, address: '10.0.0.5', hostKey: print, mac: '02:00:00:00:00:01');
  set(c);
  return c;
}

void main() {
  setUpAll(() async {
    Future<void> load(String family, List<String> files) async {
      final loader = FontLoader(family);
      for (final f in files) {
        loader.addFont(File(f).readAsBytes().then((b) => ByteData.view(b.buffer)));
      }
      await loader.load();
    }

    var root = File(Platform.resolvedExecutable).parent;
    while (!Directory('${root.path}/artifacts/material_fonts').existsSync()) {
      root = root.parent;
    }
    await load('MaterialIcons', ['${root.path}/artifacts/material_fonts/MaterialIcons-Regular.otf']);
    await load('PlexMono', ['assets/fonts/IBMPlexMono-Medium.ttf']);
    await load('Barlow', [for (final w in ['Regular', 'Medium', 'SemiBold']) 'assets/fonts/Barlow-$w.ttf']);
  });

  final screens = <String, Widget Function()>{
    'fine': () => HomePage(nas((c) => c.status = status())),
    'failed': () => HomePage(nas((c) => c.status = status((j) {
          j['problems'] = ['The storage has a problem: sudo zpool status'];
          j['pool']['state'] = 'DEGRADED';
          j['pool']['activity'] = 'Repair: 34 % done, 1 h 10 left';
          j['disks'][1].addAll({'state': 'UNAVAIL', 'temp_c': null, 'errors': 12});
          j['disks'][2]['temp_c'] = 54;
          j['updates_pending'] = 3;
          j['restart_needed'] = true;
        }))),
    'refused': () => HomePage(nas((c) => c
      ..status = status()
      ..note = 'The NAS refused to switch off. A repair of the storage is in progress.')),
    'unchecked': () => HomePage(nas((c) => c.status = status((j) => j['uptime_s'] = 90))),
    'silent-home': () => HomePage(nas((c) => c
      ..trouble = const NasException(Trouble.silent)
      ..atHome = true)),
    'silent-away': () => HomePage(nas((c) => c.trouble = const NasException(Trouble.silent))),
    'waking': () => HomePage(nas((c) => c
      ..work = Work.waking
      ..workStarted = DateTime.now().subtract(const Duration(seconds: 47)))),
    'other-host': () => HomePage(nas((c) => c.trouble = const NasException(Trouble.otherHost))),
    'asking': () => HomePage(nas((c) => c.work = Work.asking)),
    'confirm': () => HomePage(nas((c) => c.status = status())),
    'bad-reply': () => HomePage(nas((c) => c.trouble = const NasException(Trouble.badReply, 'Segmentation fault'))),
    'setup': () => SetupPage(nas((c) => c.phase = Phase.setup)),
    'setup-compare': () =>
        SetupPage(nas((c) => c.phase = Phase.setup), initialAddress: '10.0.0.5', initialFingerprint: print),
    'settings': () => SettingsPage(nas((_) {})),
  };

  void render(String name, Widget Function() screen, Size size, {double textScale = 1}) => testWidgets(name, (t) async {
        t.view.physicalSize = size * 2;
        t.view.devicePixelRatio = 2;
        t.platformDispatcher.textScaleFactorTestValue = textScale;
        addTearDown(t.view.reset);
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        debugDisableShadows = false;
        await t.pumpWidget(MaterialApp(debugShowCheckedModeBanner: false, theme: buildTheme(), home: screen()));
        await t.pump(const Duration(seconds: 1));
        if (name.startsWith('confirm')) {
          await t.tap(find.text('Switch off'));
          await t.pumpAndSettle();
        }
        await t.pump(const Duration(milliseconds: 1000));
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('out/$name.png'));
        await t.pumpWidget(const SizedBox());
        debugDisableShadows = true;
      });

  screens.forEach((name, screen) => render(name, screen, const Size(412, 900)));
  for (final name in ['fine', 'failed', 'silent-home', 'setup-compare']) {
    render('$name-wide', screens[name]!, const Size(1180, 760));
  }
  render('failed-large-text', screens['failed']!, const Size(360, 740), textScale: 1.3);
}
