// Keeps the same run in step on several machines. Every machine simulates the
// whole game; only the players' commands travel. The host sets the pace: it
// collects the latest command of each guest, decides what goes into a tick and
// sends that to everyone. It never waits for a guest, so one slow phone does
// not hold up the others: it falls behind and catches up.
//
// Now and then the host sends a digest of its state. A guest that got another
// result asks for the whole state and goes on from there.

import 'dart:collection';
import 'dart:convert';
import 'dart:typed_data';

import 'package:nightfall_sim/nightfall_sim.dart';

import 'protocol.dart';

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
  final void Function(Object message) send;
  final Queue<(int, InputCmd)> queue = Queue();
  final _Debt _debt = _Debt();
  int number = 0; // of the last command taken
  InputCmd last = InputCmd();
  int silence = 0; // ticks without a new command
  int sentStateAt = -1 << 30;
  _Seat(this.send);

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
    seat.send(jsonEncode({'t': 'state', 'tick': _ticks, 'state': s.toJson()}));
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

  void onState(Map<String, Object?> m) {
    try {
      _in.add((m['tick'] as int, GameState.fromJson(m['state'])));
    } catch (_) {
      _lost = false; // unreadable: the next digest asks again
    }
  }

  @override
  NetStep? next(GameState s) {
    while (_in.isNotEmpty) {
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
          _lost = true;
          _askedAt = _ticks;
          _send(jsonEncode({'t': 'lost'}));
      }
    }
    return null;
  }
}
