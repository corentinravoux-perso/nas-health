import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'controller.dart';
import 'look/look.dart';
import 'nas_client.dart';
import 'store.dart';
import 'ui/home_page.dart';
import 'ui/parts.dart';
import 'ui/setup_page.dart';

void main() {
  LicenseRegistry.addLicense(() => Stream.fromIterable(const [
        LicenseEntryWithLineBreaks(['Barlow'], 'Copyright 2017 The Barlow Project Authors. SIL Open Font License 1.1.'),
        LicenseEntryWithLineBreaks(['IBM Plex Mono'], 'Copyright 2017 IBM Corp. SIL Open Font License 1.1.'),
      ]));
  // The key storage of Android is reached through the binding, before runApp makes it.
  WidgetsFlutterBinding.ensureInitialized();
  runApp(App(NasController(SecureStore())..load()));
}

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

  /// The buttons of the Android widget.
  static const _widget = MethodChannel('io.nashealth.app/widget');
  final _navigator = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    _life;
    if (defaultTargetPlatform == TargetPlatform.android) {
      _widget.setMethodCallHandler((_) => _takeOrder());
      _takeOrder();
    }
  }

  Future<void> _takeOrder() async {
    final order = await _widget.invokeMethod<String>('take');
    if (order == null) return;
    _navigator.currentState?.popUntil((r) => r.isFirst);
    final nas = widget.nas;
    if (!await nas.prepare()) return;
    if (order == 'wake' && nas.trouble?.trouble == Trouble.silent) await nas.wake();
    final context = _navigator.currentContext;
    if (order == 'switchOff' && nas.status != null && context != null && context.mounted) {
      await confirmOff(context, nas);
    }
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
        navigatorKey: _navigator,
        debugShowCheckedModeBanner: false,
        theme: appTheme(Look.light),
        darkTheme: appTheme(Look.dark),
        builder: (context, child) => AnnotatedRegion(value: lookBars(context.look), child: child!),
        home: Root(widget.nas),
      );
}

ThemeData appTheme(Look look, {bool? touch}) =>
    lookTheme(look, touch: touch ?? defaultTargetPlatform == TargetPlatform.android).copyWith(
      // The default one of Flutter fades the whole page, and closing pages with it kills the Android emulator.
      pageTransitionsTheme:
          const PageTransitionsTheme(builders: {TargetPlatform.android: OpenUpwardsPageTransitionsBuilder()}),
    );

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
