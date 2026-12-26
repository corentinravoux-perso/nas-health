import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'controller.dart';
import 'look/look.dart';
import 'store.dart';
import 'ui/home_page.dart';
import 'ui/parts.dart';
import 'ui/setup_page.dart';
import 'widget.dart';

void main() {
  LicenseRegistry.addLicense(() => Stream.fromIterable(const [
        LicenseEntryWithLineBreaks(['Barlow'], 'Copyright 2017 The Barlow Project Authors. SIL Open Font License 1.1.'),
        LicenseEntryWithLineBreaks(['IBM Plex Mono'], 'Copyright 2017 IBM Corp. SIL Open Font License 1.1.'),
      ]));
  // The key storage of Android is reached through the binding, before runApp makes it.
  WidgetsFlutterBinding.ensureInitialized();
  runApp(App(NasController(SecureStore())..load()));
}

/// Started by the Android widget instead of [main]: one order, no screen.
@pragma('vm:entry-point')
void widgetMain() => runWidgetOrder((order) => widgetOrder(NasController(SecureStore())..visible = false, order));

class App extends StatefulWidget {
  final NasController nas;
  const App(this.nas, {super.key});

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> {
  /// Hidden means no refresh: the app never works in the background.
  late final _life = AppLifecycleListener(
      onShow: () => widget.nas.visible = true,
      onHide: () => widget.nas.visible = false,
      onResume: () => widget.nas.focused = true,
      onInactive: () => widget.nas.focused = defaultTargetPlatform == TargetPlatform.android);

  @override
  void initState() {
    super.initState();
    _life;
  }

  @override
  void dispose() {
    _life.dispose();
    widget.nas.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'NAS health',
        debugShowCheckedModeBanner: false,
        theme: appTheme(Look.light),
        darkTheme: appTheme(Look.dark),
        builder: (context, child) => AnnotatedRegion(value: lookBars(context.look), child: child!),
        home: Root(widget.nas),
      );
}

ThemeData appTheme(Look look, {bool? touch}) =>
    lookTheme(look, touch: touch ?? defaultTargetPlatform == TargetPlatform.android);

class Root extends StatelessWidget {
  final NasController nas;
  const Root(this.nas, {super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: nas,
        builder: (context, _) => switch (nas.phase) {
          Phase.loading => const Scaffold(),
          Phase.storageLocked => _Locked(nas),
          Phase.setup => SetupPage(nas),
          Phase.home => HomePage(nas),
        },
      );
}

class _Locked extends StatelessWidget {
  final NasController nas;
  const _Locked(this.nas);

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(22),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: LookSpace.l,
                  children: [
                    const Headline('Key storage is locked',
                        'This device keeps its key in the secure storage of the system. Unlock it, then try again.',
                        light: false),
                    if (nas.storageError case final e?) Code(e),
                    FilledButton(onPressed: nas.load, child: const Text('Try again')),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}
