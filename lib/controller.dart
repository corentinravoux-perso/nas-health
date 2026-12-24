import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'nas_client.dart';
import 'protocol.dart';
import 'store.dart';
import 'wake.dart';

enum Phase { loading, storageLocked, setup, home }

enum Work { none, asking, waking, switchingOff }

/// Everything the screens show, and the few things they can ask for.
class NasController extends ChangeNotifier {
  final SetupStore store;
  final NasClient Function(NasAddress) clientFor;

  /// Whether this device is on the network of this address.
  final Future<bool> Function(String) network;
  NasController(this.store, {this.clientFor = NasClient.new, this.network = onSameNetwork});

  static const refreshEvery = Duration(seconds: 60);

  /// While the window of a computer is not the one in use.
  static const restingEvery = Duration(minutes: 5);

  /// Older than this, a status is no longer the state of the NAS, only the last one known.
  static const goodFor = Duration(minutes: 10);

  @visibleForTesting
  DateTime Function() now = DateTime.now;
  static const wakeLimit = Duration(minutes: 5), offLimit = Duration(minutes: 3);

  Phase phase = Phase.loading;
  Setup? setup;
  String? storageError;

  Status? status;

  /// The last one that came, kept on the device: what is shown, dated, when the NAS is off.
  Status? last;
  NasException? trouble;

  /// Whether this device is on the home network range; only known in silence.
  bool atHome = false;
  Work work = Work.none;
  DateTime? workStarted;

  /// Result of the last order, until the next status or order.
  String? note;

  /// The choice on its way to the NAS, and why the last one failed.
  FanMode? fanAsked;
  String? fanNote;

  Timer? _timer;
  Future<void>? _loading, _refreshing;
  bool _visible = true, _focused = true, _disposed = false;

  /// By the clock of this device: the last request, the last answer, the last one kept.
  DateTime? _askedAt, _answeredAt, _keptAt;

  /// Changes when a running sequence must stop.
  int _turn = 0;

  bool get canWake => setup?.mac != null && atHome;

  void _tell() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _turn++;
    _timer?.cancel();
    super.dispose();
  }

  // Setup

  Future<void> load() => _loading = _load();

  Future<void> _load() async {
    phase = Phase.loading;
    _tell();
    try {
      setup = await store.read();
      if (setup == null) {
        final fresh = Setup(key: newKey('nas-health-${Platform.isAndroid ? 'android' : Platform.localHostname}'));
        await store.write(fresh);
        setup = fresh;
      }
    } catch (e) {
      storageError = '$e';
      phase = Phase.storageLocked;
      return _tell();
    }
    try {
      if (await store.readLast() case final text?) last = Status.parse(text);
    } catch (_) {
      // Only a memory: without it, the app works the same.
    }
    phase = setup!.complete ? Phase.home : Phase.setup;
    _tell();
    if (phase == Phase.home) await refresh();
  }

  Future<String> fingerprintOf(NasAddress address) => clientFor(address).fingerprint();

  /// The owner compared the fingerprint and accepts it.
  Future<void> accept(NasAddress address, String hostKey) async {
    await _save(setup!.copyWith(address: '$address', hostKey: hostKey));
    phase = Phase.home;
    await refresh();
  }

  /// Keeps the accepted host key: another machine is still refused.
  Future<void> changeAddresses(NasAddress address, NasAddress? away) async {
    final s = setup!;
    await _save(Setup(key: s.key, address: '$address', away: away?.toString(), hostKey: s.hostKey, mac: s.mac));
    _reset();
    await refresh();
  }

  /// Deletes the key too, then starts again with a new one.
  Future<void> forget() async {
    _reset();
    last = null;
    _keptAt = null;
    await store.delete();
    setup = null;
    await load();
  }

  void _reset() {
    _turn++;
    _timer?.cancel();
    _refreshing = null;
    work = Work.none;
    status = trouble = note = fanNote = null;
    fanAsked = null;
    _via = null;
  }

  Future<void> _save(Setup s) async {
    await store.write(s);
    setup = s;
  }

  // Status

  set visible(bool v) {
    if (v == _visible) return;
    _visible = v;
    if (!v) {
      _timer?.cancel();
      _keepLast();
    } else if (phase == Phase.home && work == Work.none) {
      // Hidden for a while: what is on the screen is only the last known state.
      if (_since(_answeredAt) > refreshEvery) status = null;
      refresh();
    }
  }

  /// Whether the window is the one in use. Only for a computer: on Android, a dialog of the
  /// system takes the focus too.
  set focused(bool v) {
    if (v == _focused) return;
    _focused = v;
    // After a refused key, only the owner asks again.
    if (v && _visible && phase == Phase.home && work == Work.none && trouble?.trouble != Trouble.keyRefused &&
        _since(_askedAt) >= refreshEvery) {
      refresh();
    }
  }

  /// By the clock and not by a timer, which stops while the device sleeps.
  Duration _since(DateTime? t) => t == null ? const Duration(days: 1) : now().difference(t);

  void _onTimer() {
    if (_focused || _since(_askedAt) >= restingEvery) {
      refresh();
    } else {
      _timer = Timer(refreshEvery, _onTimer);
    }
  }

  /// On the device, for the next start. Not at each status: on Linux, the key is written again with it.
  void _keepLast() {
    if (last == null || !(_keptAt?.isBefore(_answeredAt ?? _keptAt!) ?? true)) return;
    _keptAt = now();
    unawaited(store.writeLast(last!.raw).catchError((_) {}));
  }

  /// A second call joins the one that runs.
  Future<void> refresh() {
    if (work != Work.none) return _refreshing ?? Future.value();
    late final Future<void> run;
    return _refreshing = run = _refresh().whenComplete(() {
      if (identical(_refreshing, run)) _refreshing = null;
    });
  }

  Future<void> _refresh() async {
    final turn = ++_turn;
    _timer?.cancel();
    fanNote = null;
    if (_since(_answeredAt) > goodFor) status = null;
    _begin(Work.asking);
    await _ask(turn);
    _finish(turn);
  }

  /// The address that answered last.
  NasAddress? _via;

  NasClient get _client => clientFor(_via ?? NasAddress.tryParse(setup!.address!)!);

  /// From the address that answered last, or the likely one, then from the other. While the
  /// NAS wakes up, only from home: there is no waking from elsewhere. While it switches off, only
  /// from the address that took the order: a stranger at the other one would look like the NAS.
  Future<Status> _statusFrom(Setup s, NasAddress home, bool atHome, int turn) async {
    if (work == Work.switchingOff) return _client.status(s.key, s.hostKey!);
    final away = s.away == null || work == Work.waking ? null : NasAddress.tryParse(s.away!);
    final first = away == null ? home : _via ?? (atHome ? home : away);
    void answers(NasAddress? a) => turn == _turn ? _via = a : null;
    try {
      final reply = await clientFor(first).status(s.key, s.hostKey!);
      answers(first);
      return reply;
    } on NasException catch (e) {
      // On another network, a stranger can hold the address the NAS has at home.
      if (away == null || !const {Trouble.silent, Trouble.notReady, Trouble.otherHost}.contains(e.trouble)) rethrow;
      final second = first == home ? away : home;
      try {
        final reply = await clientFor(second).status(s.key, s.hostKey!);
        answers(second);
        return reply;
      } on NasException catch (other) {
        answers(null);
        // Of two failures, the one of the likely address.
        throw first == (atHome ? home : away) ? e : other;
      }
    }
  }

  /// One status. Returns whether it came.
  Future<bool> _ask(int turn) async {
    final s = setup!;
    final address = NasAddress.tryParse(s.address!)!;
    _askedAt = now();
    final here = await network(address.host).catchError((_) => false);
    try {
      final reply = await _statusFrom(s, address, here, turn);
      if (turn != _turn) return false;
      status = last = reply;
      _answeredAt = now();
      if (_since(_keptAt) >= goodFor) _keepLast();
      trouble = null;
      if (reply.mac != null && reply.mac != s.mac) {
        // If the storage is locked just now, the next status will do.
        await _save(s.copyWith(mac: reply.mac)).catchError((_) {});
      }
      return true;
    } on NasException catch (e) {
      if (turn != _turn) return false;
      status = null;
      trouble = e;
      atHome = here;
      _keepLast();
      return false;
    }
  }

  void _begin(Work w) {
    work = w;
    workStarted = DateTime.now();
    if (w != Work.asking) note = null;
    _tell();
  }

  void _finish(int turn, {String? result}) {
    if (turn != _turn || _disposed) return;
    work = Work.none;
    note = result ?? (status == null ? note : null);
    // Repeated refusals make OpenSSH block this address, for ssh too.
    if (_visible && trouble?.trouble != Trouble.keyRefused) {
      _timer = Timer(refreshEvery, _onTimer);
    }
    _tell();
  }

  // Orders

  /// Before an order of the widget, which knows no state: ask the NAS first.
  /// Returns whether an order can start now.
  Future<bool> prepare() async {
    if (phase == Phase.loading) {
      await _loading;
    } else if (phase == Phase.home) {
      await refresh();
    }
    return phase == Phase.home && work == Work.none;
  }

  Future<void> wake() async {
    if (work != Work.none || !canWake) return;
    final turn = ++_turn;
    _timer?.cancel();
    _begin(Work.waking);
    final host = NasAddress.tryParse(setup!.address!)!.host, mac = setup!.mac!;
    String? result;
    try {
      for (var i = 0; i < 3; i++) {
        await sendWake(mac, host);
        await Future.delayed(const Duration(seconds: 1));
      }
      while (turn == _turn && DateTime.now().difference(workStarted!) < wakeLimit) {
        // A refusal only means that it is still starting.
        if (await _ask(turn)) break;
        if (trouble?.trouble case Trouble.otherHost || Trouble.badReply) break;
        await sendWake(mac, host);
        await Future.delayed(const Duration(seconds: 5));
      }
      if (status == null) result = 'It did not wake up in ${wakeLimit.inMinutes} minutes.';
    } on Exception {
      // No network, or a MAC address that is not one.
      result = 'The wake signal could not be sent.';
    }
    _finish(turn, result: result);
  }

  Future<void> setFan(FanMode mode) async {
    if (fanAsked != null || (work != Work.none && work != Work.asking)) return;
    // A status on its way would still tell the old choice.
    final turn = ++_turn;
    _timer?.cancel();
    fanAsked = mode;
    fanNote = null;
    _begin(Work.asking);
    final s = setup!;
    String? failed;
    try {
      final reply = await _client.fan(mode, s.key, s.hostKey!);
      if (reply.refusal case final reason?) failed = 'The NAS refused. $reason';
    } on NasException catch (e) {
      failed = e.trouble == Trouble.lost ? 'The reply was lost: look at what is chosen now.' : 'The fans were not changed.';
    }
    if (turn != _turn) return;
    await _ask(turn);
    if (turn != _turn) return;
    fanAsked = null;
    fanNote = failed;
    _finish(turn);
  }

  Future<void> switchOff() async {
    if (work != Work.none) return;
    final turn = ++_turn;
    _timer?.cancel();
    _begin(Work.switchingOff);
    final s = setup!;
    var received = true;
    try {
      final reply = await _client.poweroff(s.key, s.hostKey!);
      if (reply.refusal case final reason?) {
        await _ask(turn);
        return _finish(turn, result: 'The NAS refused to switch off. $reason');
      }
    } on NasException catch (e) {
      if (e.trouble != Trouble.lost) {
        await _ask(turn);
        return _finish(turn, result: 'The order to switch off was not sent.');
      }
      received = false;
    }
    final limit = received ? offLimit : const Duration(seconds: 30);
    while (turn == _turn && DateTime.now().difference(workStarted!) < limit) {
      await Future.delayed(const Duration(seconds: 3));
      if (!await _ask(turn) && trouble?.trouble == Trouble.silent) break;
    }
    _finish(turn,
        result: trouble?.trouble == Trouble.silent
            ? 'The NAS stopped answering after the order to switch off.'
            : received
                ? 'The NAS accepted the order to switch off, but something still answers.'
                : 'The reply was lost. The NAS may not have received the order to switch off.');
  }
}
