import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'controller.dart';
import 'nas_client.dart';

/// What the widget shows at the end, and whether it went well.
typedef Outcome = ({String text, bool ok});

/// Takes the order from the Android side (NasOrder.kt), and tells it how it ended.
Future<void> runWidgetOrder(Future<Outcome> Function(String order) carryOut) async {
  WidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('nas/widget');
  final order = await channel.invokeMethod<String>('take');
  Outcome end;
  try {
    end = await carryOut(order!);
  } catch (_) {
    end = (text: 'It did not work. Open the app.', ok: false);
  }
  await channel.invokeMethod<void>('done', {'text': end.text, 'ok': end.ok});
}

Future<Outcome> widgetOrder(NasController nas, String order) async {
  await nas.load();
  if (nas.phase == Phase.storageLocked) return (text: 'The key storage is locked. Open the app.', ok: false);
  if (nas.phase != Phase.home) return (text: 'Open the app to finish the setup.', ok: false);
  final trouble = nas.trouble?.trouble;
  if (trouble != null && trouble != Trouble.silent && trouble != Trouble.notReady) {
    return (text: 'The NAS does not accept this device. Open the app.', ok: false);
  }
  if (order == 'wake') {
    if (nas.status != null) return (text: 'The NAS is already on.', ok: true);
    if (!nas.canWake) return (text: 'The NAS can only be woken up from home.', ok: false);
    await nas.wake();
    return nas.status != null ? (text: 'The NAS is on.', ok: true) : (text: nas.note ?? 'It did not wake up.', ok: false);
  }
  if (nas.status == null) return (text: 'The NAS does not answer. It is probably off already.', ok: false);
  await nas.switchOff();
  return nas.note == NasController.stopped
      ? (text: 'The NAS is switching off.', ok: true)
      : (text: nas.note ?? 'The NAS is still on.', ok: false);
}
