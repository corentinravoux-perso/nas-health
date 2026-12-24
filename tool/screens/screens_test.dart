// Renders the screens to PNG with the real fonts, for design review.
//   flutter test tool/screens --update-goldens   →  tool/screens/out/*.png
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nas_health/controller.dart';
import 'package:nas_health/nas_client.dart';
import 'package:nas_health/protocol.dart';
import 'package:nas_health/store.dart';
import 'package:nas_health/ui/detail_pages.dart';
import 'package:nas_health/ui/home_page.dart';
import 'package:nas_health/ui/settings_page.dart';
import 'package:nas_health/ui/setup_page.dart';
import 'package:nas_health/ui/theme.dart';

final key = newKey('nas-health-laptop');
const print = 'SHA256:x4+o0+Ft5DAoQ+8S2kjT83OVabzmUVuHBeguAQm9rP4';

/// What the fake NAS says in this scene.
Status scene(String name) => Status.parse(Process.runSync('tool/fake-nas', ['say', name]).stdout);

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
    for (final s in ['fine', 'ageing', 'missing', 'failed', 'warning', 'unknown', 'unchecked', 'repair', 'damaged', 'abrupt', 'old'])
      s: () => HomePage(nas((c) => c.status = scene(s))),
    'disk-fine': () => DiskPage(nas((c) => c.status = scene('fine')), 3),
    'disk-ageing': () => DiskPage(nas((c) => c.status = scene('ageing')), 2),
    'disk-missing': () => DiskPage(nas((c) => c.status = scene('missing')), 2),
    'disk-warning': () => DiskPage(nas((c) => c.status = scene('warning')), 2),
    'disk-old': () => DiskPage(nas((c) => c.status = scene('old')), 2),
    'disk-silent': () => DiskPage(nas((c) => c.status = scene('ageing')), 2),
    'storage-fine': () => StoragePage(nas((c) => c.status = scene('fine'))),
    'storage-damaged': () => StoragePage(nas((c) => c.status = scene('damaged'))),
    'storage-repair': () => StoragePage(nas((c) => c.status = scene('repair'))),
    'refused': () => HomePage(nas((c) => c
      ..status = scene('fine')
      ..note = 'The NAS refused to switch off. A repair of the storage is in progress.')),
    'silent-home': () => HomePage(nas((c) => c
      ..trouble = const NasException(Trouble.silent)
      ..atHome = true)),
    'silent-away': () => HomePage(nas((c) => c.trouble = const NasException(Trouble.silent))),
    'waking': () => HomePage(nas((c) => c
      ..work = Work.waking
      ..workStarted = DateTime.now().subtract(const Duration(seconds: 47)))),
    'other-host': () => HomePage(nas((c) => c.trouble = const NasException(Trouble.otherHost))),
    'asking': () => HomePage(nas((c) => c.work = Work.asking)),
    'confirm': () => HomePage(nas((c) => c.status = scene('checking'))),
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
        await t.pumpWidget(MaterialApp(debugShowCheckedModeBanner: false, theme: buildTheme(), home: const Scaffold()));
        // Pushed as in the app, for the arrow that goes back.
        final page = screen(), nav = t.state<NavigatorState>(find.byType(Navigator));
        final route = MaterialPageRoute<void>(builder: (_) => page);
        page is HomePage || page is SetupPage ? nav.pushReplacement(route) : nav.push(route);
        await t.pump();
        await t.pump(const Duration(seconds: 1));
        if (name.startsWith('disk-silent')) {
          final page = t.widget<DiskPage>(find.byType(DiskPage)).nas;
          page
            ..status = null
            ..trouble = const NasException(Trouble.silent)
            ..visible = false
            ..notifyListeners(); // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
          await t.pump();
        }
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
  for (final name in ['fine', 'failed', 'silent-home', 'setup-compare', 'disk-ageing']) {
    render('$name-wide', screens[name]!, const Size(1180, 760));
  }
  for (final name in ['fine', 'failed', 'disk-ageing', 'storage-damaged']) {
    render('$name-small', screens[name]!, const Size(360, 740));
    render('$name-large-text', screens[name]!, const Size(360, 740), textScale: 1.3);
    render('$name-landscape', screens[name]!, const Size(800, 360));
  }
}
