// Keeps the same run in step on several machines. Every machine simulates the
// whole game; only the players' commands travel. The host sets the pace: it
// collects the latest command of each guest, decides what goes into a tick and
// sends that to everyone. It never waits for a guest, so one slow phone does
// not hold up the others: it falls behind and catches up.
//
// Now and then the host sends a digest of its state. A guest that got another
// result asks for the whole state and goes on from there. So does one that has
// fallen so far behind that running every missed tick would take too long.

import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:typed_data';

import 'package:nightfall_sim/nightfall_sim.dart';

import 'protocol.dart';
import 'squeeze.dart';

/// The next thing a session has to do.
sealed class NetStep {
  const NetStep();
}

/// Run one tick, after dropping the players that [left].
class TickStep extends NetStep {
  final Map<String, InputCmd> inputs;
  final List<String> left;

  /// By slot, the number of the last command in it.
  final List<int> numbers;
  const TickStep(this.inputs, this.left, this.numbers);
}

/// Forget the current state and go on from this one.
class StateStep extends NetStep {
  final GameState state;
  const StateStep(this.state);
}

abstract class Lockstep {
  /// Player ids by slot.
  final List<String> ids;

  /// Whether this machine's connection is down for the moment.
  final bool Function() _interrupted;
  Lockstep(this.ids, {bool Function()? interrupted}) : _interrupted = interrupted ?? (() => false);

  /// This machine's clock paces the run; otherwise ticks come when they come.
  bool get leads;

  /// Ticks that have arrived and wait to be run.
  int get backlog => 0;

  /// Why the run stands still, in words for the player; null when it doesn't.
  String? get trouble => _interrupted() ? 'Connection lost. Reconnecting...' : null;

  /// The local player's commands that have not gone into the run yet.
  Iterable<InputCmd> get pending => const [];

  /// The local player's command.
  void sendInput(InputCmd c);

  /// [real] seconds have passed for a session that runs what has arrived.
  void elapsed(double real) {}

  /// The next step for a session that stands at [s]; null = not here yet.
  NetStep? next(GameState s);

  /// The session has run the tick it was given.
  void ran(GameState s) {}

  TickStep _step(List<InputCmd> cmds, List<int> numbers, List<int> left) => TickStep(
        {for (var i = 0; i < ids.length && i < cmds.length; i++) ids[i]: cmds[i]},
        [for (final slot in left) if (slot < ids.length) ids[slot]],
        numbers,
      );
}

const int _digestEvery = 30; // ticks

/// When a guest's commands are late, the run repeats the last one; for every
/// tick made up like that, one of the late commands is skipped. So a guest who
/// keeps the same account knows how far its hero will have gone.
class _Debt {
  int ticks = 0;
  int _since = 0;

  /// A tick took [n] commands.
  void count(int n) {
    if (n == 0) {
      if (ticks < _most) ticks++;
      _since = 0;
      return;
    }
    ticks = ticks > n - 1 ? ticks - (n - 1) : 0;
    // they are not coming any more: the guest has fallen back for good
    if (++_since > _forgiven) ticks = 0;
  }

  static const _most = 12, _forgiven = 20;
}

/// Commands of one guest on their way into the run.
class _Seat {
  final void Function(Object message) _send;
  final Queue<(int, InputCmd)> queue = Queue();
  final _Debt _debt = _Debt();
  int number = 0; // of the last command taken
  InputCmd last = InputCmd();
  int silence = 0; // ticks without a new command
  int sentStateAt = -1 << 30;
  List<Object>? _held; // what has to wait for a state on its way out
  _Seat(this._send);

  void send(Object m) => _held == null ? _send(m) : _held!.add(m);

  /// Sends the state of [tick]. Browsers take a moment to squeeze it: what
  /// comes after it must also arrive after it.
  void sendState(int tick, String state) {
    if (_held != null) return;
    final small = squeeze(state);
    if (small is Uint8List) return _send(encodeState(tick, small));
    _held = [];
    unawaited(small.then((b) => _send(encodeState(tick, b)), onError: (_) {}).whenComplete(() {
      final held = _held!;
      _held = null;
      held.forEach(_send);
    }));
  }

  /// Commands kept to even out the network; more only adds delay.
  static const _maxQueue = 3;

  /// After this many silent ticks the hero stops instead of running on.
  static const _letGo = 30;

  InputCmd take() {
    if (queue.isEmpty) {
      silence++;
      _debt.count(0);
      // keep walking and shooting through a hiccup, but never choose twice
      return last = silence > _letGo ? InputCmd(ax: last.ax, ay: last.ay) : last.copyWith(choose: -1);
    }
    silence = 0;
    var (at, c) = queue.removeFirst();
    var n = 1;
    while (queue.isNotEmpty && (n <= _debt.ticks || queue.length >= _maxQueue)) {
      final (next, later) = queue.removeFirst();
      at = next;
      c = _merge(c, later);
      n++;
    }
    _debt.count(n);
    number = at;
    return last = c;
  }

  /// The later command, without losing a button pressed in the earlier one.
  static InputCmd _merge(InputCmd a, InputCmd b) {
    final aim = a.ability && !b.ability ? a : b;
    return b.copyWith(ax: aim.ax, ay: aim.ay, ability: a.ability || b.ability, dash: a.dash || b.dash, choose: b.choose >= 0 ? b.choose : a.choose);
  }
}

class HostLockstep extends Lockstep {
  /// The guests by slot (the host sits in slot 0).
  final Map<int, _Seat> _seats = {};
  final List<int> _left = [];
  InputCmd _mine = InputCmd();
  GameState? _state;
  int _ticks = 0;
  bool _over = false;

  /// The team has fallen.
  bool get over => _over;

  HostLockstep(super.ids, Map<int, void Function(Object message)> guests, {super.interrupted}) {
    guests.forEach((slot, send) => _seats[slot] = _Seat(send));
  }

  @override
  bool get leads => true;

  @override
  void sendInput(InputCmd c) => _mine = c;

  @override
  NetStep? next(GameState s) {
    // without a connection it would run away from everyone else
    if (_over || _interrupted()) return null;
    final cmds = [for (var i = 0; i < ids.length; i++) packed(i == 0 ? _mine : (_seats[i]?.take() ?? InputCmd()))];
    final left = [..._left];
    _left.clear();
    final numbers = [for (var i = 0; i < ids.length; i++) _seats[i]?.number ?? 0];
    _broadcast(encodeTick(cmds, numbers, left));
    return _step(cmds, numbers, left);
  }

  @override
  void ran(GameState s) {
    _state = s;
    _ticks++;
    if (_ticks % _digestEvery == 0 || s.gameOver) _broadcast(encodeDigest(_ticks, stateDigest(s)));
    _over = s.gameOver;
  }

  void _broadcast(Uint8List m) {
    for (final seat in _seats.values) {
      seat.send(m);
    }
  }

  void onInput(int slot, int number, InputCmd c) => _seats[slot]?.queue.add((number, c));

  /// A guest lost its way: send it everything. Not more than once a second.
  void onLost(int slot) {
    final seat = _seats[slot], s = _state;
    if (seat == null || s == null || (_ticks - seat.sentStateAt < 60 && !_over)) return;
    seat.sentStateAt = _ticks;
    seat.sendState(_ticks, jsonEncode(s.toJson()));
  }

  void drop(int slot) {
    if (_seats.remove(slot) != null) _left.add(slot);
  }
}

class GuestLockstep extends Lockstep {
  final void Function(Object message) _send;
  final int _slot;
  final Queue<InputCmd> _pending = Queue();
  final _Debt _debt = _Debt();
  int _sent = 0, _taken = 0; // numbers of commands
  final Queue<Object> _in = Queue();
  final Stopwatch _quiet = Stopwatch()..start();
  int _backlog = 0;
  int _ticks = 0;
  bool _lost = false; // asked for the state, not here yet
  int _askedAt = 0;
  bool _unpacking = false; // a state is here, waiting for async decompression
  int _unpackSeq = 0;
  int _stale = 0; // messages at the front of _in that came before the latest state

  // seconds since a look at how fast the backlog goes down, and what it was then
  double _watched = 0;
  int _before = 0;
  double _sinceAsked = _askEvery;

  /// Ticks behind that are never worth a jump, the seconds to sample catch-up
  /// speed, the seconds replay may take before jumping, and the cooldown
  /// between requests so a slow link never loops.
  static const _far = 120, _watchFor = 0.3, _tooLong = 3, _askEvery = 15.0;

  /// How often this machine had to be put right.
  int corrections = 0;

  GuestLockstep(super.ids, String myId, this._send, {super.interrupted}) : _slot = ids.indexOf(myId);

  @override
  bool get leads => false;

  @override
  int get backlog => _backlog;

  @override
  String? get trouble => _backlog > 0 ? null : super.trouble ?? (_quiet.elapsedMilliseconds > 1500 ? 'Waiting for the host...' : null);

  @override
  void sendInput(InputCmd c) {
    _sent = (_sent + 1) & 0xffff;
    _pending.add(c);
    _send(encodeInput(_sent, c));
  }

  @override
  Iterable<InputCmd> get pending => _pending.skip(_debt.ticks);

  void onBytes(Uint8List m) {
    if (m.isEmpty) return;
    _quiet.reset();
    if (m[0] == kindTick) {
      final t = decodeTick(m);
      if (t == null) return;
      _backlog++;
      _in.add(_step(t.$1, t.$2, t.$3));
    } else if (m[0] == kindDigest) {
      final d = decodeDigest(m);
      if (d != null) _in.add(d);
    } else if (m[0] == kindState) {
      final s = decodeState(m);
      if (s != null) _onState(s.$1, s.$2);
    }
  }

  /// The run has got to command [number].
  void _take(int number) {
    final n = (number - _taken) & 0xffff;
    _taken = number;
    _debt.count(n);
    for (var i = 0; i < n && _pending.isNotEmpty; i++) {
      _pending.removeFirst();
    }
  }

  /// The state holds everything that was sent before it: no need to run that.
  void _onState(int tick, Uint8List squeezed) {
    final seq = ++_unpackSeq;
    _stale = _in.length;

    void read(String text) {
      if (seq != _unpackSeq) return;
      final fresh = GameState.fromJson(jsonDecode(text));
      while (_stale > 0 && _in.isNotEmpty) {
        final old = _in.removeFirst();
        _stale--;
        if (old is! TickStep) continue;
        _backlog--;
        if (_slot < old.numbers.length) _take(old.numbers[_slot]);
      }
      _stale = 0;
      _in.addFirst((tick, fresh));
    }

    void unreadable(Object _) {
      if (seq != _unpackSeq) return;
      _stale = 0;
      _lost = false; // the next digest asks again
    }

    try {
      final text = unsqueeze(squeezed);
      if (text is String) return read(text);
      _unpacking = true;
      unawaited(text.then(read).catchError(unreadable).whenComplete(() {
        if (seq == _unpackSeq) _unpacking = false;
      }));
    } catch (e) {
      unreadable(e);
    }
  }

  void _ask() {
    _lost = true;
    _askedAt = _ticks;
    _sinceAsked = 0;
    _send(jsonEncode({'t': 'lost'}));
  }

  @override
  void elapsed(double real) {
    _sinceAsked += real;
    if (_backlog < _far) {
      _watched = 0;
      return;
    }
    if (_watched == 0) _before = _backlog;
    _watched += real;
    if (_watched < _watchFor) return;
    final perSecond = (_before - _backlog) / _watched;
    _watched = 0;
    if (!_lost && _sinceAsked >= _askEvery && _backlog > perSecond * _tooLong) _ask();
  }

  @override
  NetStep? next(GameState s) {
    while (!_unpacking && _in.isNotEmpty) {
      switch (_in.removeFirst()) {
        case final TickStep t:
          _backlog--;
          _ticks++;
          if (_slot < t.numbers.length) _take(t.numbers[_slot]);
          return t;
        case (final int tick, final GameState state):
          _ticks = tick;
          _lost = false;
          corrections++;
          return StateStep(state);
        case (final int tick, final int digest):
          // the host answers once a second at most: what it let pass is asked again
          if ((_lost && _ticks - _askedAt < 120) || (tick == _ticks && digest == stateDigest(s))) continue;
          _ask();
      }
    }
    return null;
  }
}
