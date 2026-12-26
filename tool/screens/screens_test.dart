// Renders the screens to PNG with the real fonts, for design review.
//   flutter test tool/screens --update-goldens   →  tool/screens/out/*.png
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nas_health/controller.dart';
import 'package:nas_health/look/look.dart';
import 'package:nas_health/main.dart';
import 'package:nas_health/nas_client.dart';
import 'package:nas_health/protocol.dart';
import 'package:nas_health/store.dart';
import 'package:nas_health/ui/detail_pages.dart';
import 'package:nas_health/ui/home_page.dart';
import 'package:nas_health/ui/settings_page.dart';
import 'package:nas_health/ui/setup_page.dart';
import 'package:nas_health/ui/parts.dart';

final key = newKey('nas-health-laptop');
const print = 'SHA256:x4+o0+Ft5DAoQ+8S2kjT83OVabzmUVuHBeguAQm9rP4';

/// What the fake NAS says in this scene.
Status scene(String name) => Status.parse(Process.runSync('tool/fake-nas', ['say', name]).stdout);

Widget page(Subject subject, NasController nas, [int? bay]) => DetailPage(nas, (subject: subject, bay: bay));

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
    await load(lookFontCode, ['lib/look/fonts/IBMPlexMono-Medium.ttf']);
    await load(lookFont, [for (final w in ['Regular', 'Medium', 'SemiBold']) 'lib/look/fonts/Barlow-$w.ttf']);
  });

  final screens = <String, Widget Function()>{
    for (final s in ['fine', 'ageing', 'missing', 'failed', 'warning', 'unknown', 'unchecked', 'repair', 'damaged', 'abrupt', 'old'])
      s: () => HomePage(nas((c) => c.status = scene(s))),
    'disk-fine': () => page(Subject.disk, nas((c) => c.status = scene('fine')), 3),
    'disk-ageing': () => page(Subject.disk, nas((c) => c.status = scene('ageing')), 2),
    'disk-missing': () => page(Subject.disk, nas((c) => c.status = scene('missing')), 2),
    'disk-warning': () => page(Subject.disk, nas((c) => c.status = scene('warning')), 2),
    'disk-old': () => page(Subject.disk, nas((c) => c.status = scene('old')), 2),
    'disk-silent': () => page(Subject.disk, nas((c) => c.status = scene('ageing')), 2),
    'storage-fine': () => page(Subject.storage, nas((c) => c.status = scene('fine'))),
    'storage-damaged': () => page(Subject.storage, nas((c) => c.status = scene('damaged'))),
    'storage-repair': () => page(Subject.storage, nas((c) => c.status = scene('repair'))),
    'copies-none': () => page(Subject.copies, nas((c) => c.status = scene('fine'))),
    'copies-late': () => page(Subject.copies, nas((c) => c.status = scene('copies'))),
    'system-fine': () => page(Subject.system, nas((c) => c.status = scene('fine'))),
    'system-failed': () => page(Subject.system, nas((c) => c.status = scene('failed'))),
    'fan-quiet': () => page(Subject.system, nas((c) => c.status = scene('fine'))),
    'fan-fast': () => page(Subject.system, nas((c) => c.status = scene('fan-fast'))),
    'fan-lost': () => page(Subject.system, nas((c) => c.status = scene('fan-lost'))),
    'fan-asked': () => page(Subject.system, nas((c) => c
      ..status = scene('fine')
      ..work = Work.asking
      ..fanAsked = FanMode.cool)),
    'fan-refused': () => page(Subject.system, nas((c) => c
      ..status = scene('fine')
      ..fanNote = 'The fans were not changed.')),
    'journal': () => page(Subject.journal, nas((c) => c.status = scene('ageing'))),
    'asking-last': () => HomePage(nas((c) => c
      ..work = Work.asking
      ..last = scene('ageing'))),
    'silent-last': () => HomePage(nas((c) => c
      ..last = scene('ageing')
      ..trouble = const NasException(Trouble.silent)
      ..atHome = true)),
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
    'settings-away': () => SettingsPage(nas((c) => c.setup = Setup(key: key, address: '10.0.0.5', away: '10.9.0.5', hostKey: print))),
  };

  void render(String name, Widget Function() screen, Size size, {double textScale = 1, Look look = Look.dark}) => testWidgets(name, (t) async {
        t.view.physicalSize = size * 2;
        t.view.devicePixelRatio = 2;
        t.platformDispatcher.textScaleFactorTestValue = textScale;
        addTearDown(t.view.reset);
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        debugDisableShadows = false;
        // A finger on the phone, a mouse on the computer.
        await t.pumpWidget(MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: appTheme(look, touch: size.width < 1000),
            home: const Scaffold(body: Logo())));
        await t.runAsync(() => precacheImage(const AssetImage('assets/icon/nas-health.png'), t.element(find.byType(Logo))));
        // Pushed as in the app, for the arrow that goes back.
        final page = screen(), nav = t.state<NavigatorState>(find.byType(Navigator));
        final route = MaterialPageRoute<void>(builder: (_) => page);
        page is HomePage || page is SetupPage || page is Root ? nav.pushReplacement(route) : nav.push(route);
        await t.pump();
        await t.pump(const Duration(seconds: 1));
        if (name.startsWith('disk-silent')) {
          final page = t.widget<DetailPage>(find.byType(DetailPage)).nas;
          page
            ..last = page.status
            ..status = null
            ..trouble = const NasException(Trouble.silent)
            ..visible = false
            ..notifyListeners(); // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
          await t.pump();
        }
        if (name.split('-pc-') case [_, final item] when item[0] == item[0].toUpperCase()) {
          await t.tap(find.text(item).first);
          await t.pumpAndSettle();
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
  // The computer.
  const pc = Size(1240, 800);
  for (final name in ['fine', 'ageing', 'failed', 'silent-home', 'silent-last', 'waking', 'asking', 'old', 'setup-compare', 'confirm']) {
    render('$name-pc', screens[name]!, pc);
  }
  for (final (name, item) in [('ageing', 'Disks'), ('damaged', 'Storage'), ('fine', 'Copies'), ('failed', 'System'), ('ageing', 'Journal'), ('silent-last', 'Disks'), ('fine', 'Settings')]) {
    render('$name-pc-$item', screens[name]!, pc);
  }
  for (final name in ['fine', 'failed', 'silent-last', 'disk-ageing', 'setup-compare', 'settings']) {
    render('$name-light', screens[name]!, const Size(390, 800), look: Look.light);
  }
  for (final name in ['fine', 'failed', 'silent-last', 'waking', 'confirm']) {
    render('$name-pc-light', screens[name]!, pc, look: Look.light);
  }
  render('failed-pc-least', screens['failed']!, const Size(1080, 640));
  render('failed-pc-large', screens['failed']!, const Size(1920, 1080));
  for (final name in ['fine', 'failed', 'disk-ageing', 'storage-damaged', 'system-failed', 'fan-fast', 'journal']) {
    render('$name-small', screens[name]!, const Size(360, 740));
    render('$name-large-text', screens[name]!, const Size(360, 740), textScale: 1.3);
    render('$name-landscape', screens[name]!, const Size(800, 360));
  }
}
