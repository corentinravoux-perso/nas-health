import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nas_health/controller.dart';
import 'package:nas_health/nas_client.dart';
import 'package:nas_health/protocol.dart';
import 'package:nas_health/store.dart';
import 'package:nas_health/widget.dart';

/// Answers at some addresses only.
class _Net {
  final answers = <String, Trouble?>{};
  final asked = <String>[];
}

class _Store extends MemoryStore {
  int kept = 0;
  @override
  Future<void> writeLast(String status) {
    kept++;
    return super.writeLast(status);
  }
}

class _Client extends NasClient {
  final _Net net;
  const _Client(super.address, this.net);

  @override
  Future<Status> status(String pem, String hostKey) async {
    net.asked.add('$address');
    if (net.answers['$address'] case final trouble?) throw NasException(trouble);
    return Status.parse('{"version": 1, "time": 1}');
  }

  @override
  Future<OrderReply> poweroff(String pem, String hostKey) async => OrderReply(null);

  @override
  Future<OrderReply> fan(FanMode mode, String pem, String hostKey) async {
    net.asked.add('fan $address');
    return OrderReply(null);
  }
}

void main() {
  // Reserved for documentation: this machine is on neither network.
  const home = '192.0.2.1', away = '198.51.100.1';

  test('away from home, the other address, for the orders too', () async {
    final net = _Net()..answers.addAll({home: Trouble.otherHost, away: null});
    final c = NasController(MemoryStore(), clientFor: (a) => _Client(a, net))
      ..setup = const Setup(key: 'k', address: home, away: away, hostKey: 'h')
      ..phase = Phase.home;
    addTearDown(c.dispose);
    await c.refresh();
    expect(c.status, isNotNull);
    expect(net.asked, [away]);

    // Back home: the other one is found again, then asked first.
    net
      ..answers.addAll({home: null, away: Trouble.silent})
      ..asked.clear();
    await c.refresh();
    await c.setFan(FanMode.cool);
    expect(net.asked, [away, home, 'fan $home', home]);

    // Nobody: the likely address says why.
    net.answers.addAll({home: Trouble.otherHost, away: Trouble.silent});
    await c.refresh();
    expect(c.trouble!.trouble, Trouble.silent);
    // A refused key is not tried elsewhere.
    net
      ..answers.addAll({away: Trouble.keyRefused})
      ..asked.clear();
    await c.refresh();
    expect(c.trouble!.trouble, Trouble.keyRefused);
    expect(net.asked, [away]);
  });

  test('switched off from elsewhere, where a stranger has the address of home', () {
    fakeAsync((time) {
      final net = _Net()..answers.addAll({home: Trouble.notReady, away: null});
      final c = NasController(MemoryStore(), clientFor: (a) => _Client(a, net), network: (_) async => true)
        ..setup = const Setup(key: 'k', address: home, away: away, hostKey: 'h')
        ..phase = Phase.home;
      c.refresh();
      time.flushMicrotasks();
      c.switchOff();
      time.flushMicrotasks();
      net.answers[away] = Trouble.silent;
      time.elapse(const Duration(seconds: 4));
      expect((c.work, c.note), (Work.none, 'The NAS stopped answering after the order to switch off.'));

      // New addresses during a request: the old ones are forgotten.
      net.answers.addAll({home: null, away: null});
      c.refresh();
      c.changeAddresses(NasAddress.tryParse('203.0.113.1')!, null);
      time.flushMicrotasks();
      net.asked.clear();
      c.setFan(FanMode.cool);
      time.flushMicrotasks();
      expect(net.asked, ['fan 203.0.113.1', '203.0.113.1']);
      c.dispose();
    });
  });

  test('switched off by the widget, through the second address', () {
    fakeAsync((time) {
      final net = _Net()..answers.addAll({home: Trouble.silent, away: null});
      final c = NasController(MemoryStore()..setup = const Setup(key: 'k', address: home, away: away, hostKey: 'h'),
          clientFor: (a) => _Client(a, net), network: (_) async => true)
        ..visible = false;
      Outcome? end;
      widgetOrder(c, 'switchOff').then((o) => end = o);
      time.elapse(const Duration(seconds: 4));
      expect(end, isNull);
      net.answers[away] = Trouble.silent;
      time.elapse(const Duration(seconds: 4));
      expect(end, (text: 'The NAS is switching off.', ok: true));
      c.dispose();
    });
  });

  test('an unused window asks less, and an old state is never shown as the current one', () {
    fakeAsync((time) {
      final net = _Net()..answers[home] = null, store = _Store();
      final c = NasController(store, clientFor: (a) => _Client(a, net), network: (_) async => true)
        ..now = (() => time.getClock(DateTime(2026)).now())
        ..setup = const Setup(key: 'k', address: home, hostKey: 'h')
        ..phase = Phase.home;
      int asked(Duration d) {
        net.asked.clear();
        time.elapse(d);
        return net.asked.length;
      }

      c.refresh();
      expect(asked(const Duration(minutes: 9, seconds: 30)), 10);
      expect(store.kept, 1);
      c.focused = false;
      expect(asked(const Duration(minutes: 30)), 6);
      time.elapse(const Duration(minutes: 2));
      net.asked.clear();
      c.focused = true;
      expect(net.asked, isEmpty);
      time.flushMicrotasks();
      expect(net.asked, hasLength(1));

      // Hidden for hours, then back.
      c.visible = false;
      expect(asked(const Duration(hours: 3)), 0);
      c.visible = true;
      expect((c.status, c.last != null), (null, true));
      time.flushMicrotasks();
      expect(c.status, isNotNull);

      // A refused key: nobody asks again by itself.
      net.answers[home] = Trouble.keyRefused;
      time.elapse(const Duration(minutes: 1));
      c.focused = false;
      expect(asked(const Duration(minutes: 20)), 0);
      c.focused = true;
      expect(asked(const Duration(minutes: 20)), 0);
      c.dispose();
    });
  });
}
