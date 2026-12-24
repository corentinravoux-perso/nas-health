import 'package:flutter_test/flutter_test.dart';
import 'package:nas_health/controller.dart';
import 'package:nas_health/nas_client.dart';
import 'package:nas_health/protocol.dart';
import 'package:nas_health/store.dart';

/// Answers at some addresses only.
class _Net {
  final answers = <String, Trouble?>{};
  final asked = <String>[];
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
}
