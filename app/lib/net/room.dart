// The lobby: who is there, with which hero, and the start of a run. The host's
// room is the truth; a guest's room mirrors it.

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:nightfall_sim/nightfall_sim.dart';

import 'lockstep.dart';
import 'protocol.dart';
import 'transport.dart';

class Member {
  final String id;
  final String name;
  final String charId;

  /// Set to go. The host never is: they start the run.
  final bool ready;
  const Member(this.id, this.name, this.charId, {this.ready = false});

  Member withHero(String charId) => Member(id, name, charId, ready: ready);
  Member withReady(bool ready) => Member(id, name, charId, ready: ready);

  Map<String, Object?> toJson() => {'id': id, 'name': name, 'hero': charId, 'ready': ready};

  static Member? fromJson(Object? j) => switch (j) {
        {'id': final String id, 'name': final Object? name, 'hero': final String hero} when characterDefs.containsKey(hero) => Member(id, cleanName(name), hero, ready: j['ready'] == true),
        _ => null,
      };
}

/// Everything a session needs to play a co-op run.
class CoopRun {
  final int seed;
  final List<Member> team;
  final String myId;
  final Lockstep link;
  const CoopRun({required this.seed, required this.team, required this.myId, required this.link});

  GameState createState() => createGame(seed, [for (final m in team) PlayerSetup(m.id, m.charId)], coop: true);

  String nameOf(String id) => team.where((m) => m.id == id).firstOrNull?.name ?? 'Player';
}

abstract class Room extends ChangeNotifier {
  String get myId;
  List<Member> get members;
  bool get isHost;

  /// What others type in to join: a code over the internet, an address on the
  /// local network. Only the host knows.
  String? get code => null;
  List<String> get addresses => const [];

  void Function(CoopRun run)? onStart;

  /// The host has called the run off: everyone is back in the lobby.
  void Function()? onEnd;

  /// The room is gone, and why. Not called after [leave].
  void Function(String reason)? onClosed;

  Member get me => members.firstWhere((m) => m.id == myId);

  void pickHero(String charId);

  /// Leaves for good: a host takes the room with them.
  Future<void> leave();
}

class HostRoom extends Room {
  static const _id = 'p1';
  final LobbyDoor _door;
  final Map<String, NetLink> _links = {}; // guests by player id
  late List<Member> _members;
  HostLockstep? _run;
  List<String> _runIds = const [];
  bool _left = false, _lost = false;

  HostRoom._(this._door, String name, String charId) {
    _members = [Member(_id, cleanName(name), charId)];
    _door.guests.listen(_onGuest);
    _door.lost.then((_) {
      _lost = true;
      // a run goes on without the others; the room ends with it
      if (!running) _close();
    });
    _announce();
  }

  static Future<HostRoom> open(CoopNetwork network, {required String name, required String charId}) async =>
      HostRoom._(await network.open(), name, charId);

  @override
  String get myId => _id;

  @override
  List<Member> get members => _members;

  @override
  bool get isHost => true;

  @override
  String? get code => _door.code;

  @override
  List<String> get addresses => _door.addresses;

  bool get running => _run != null;

  void _announce() => _door.announce(
      running || _members.length >= maxTeam ? null : LobbyInfo(host: _members[0].name, players: _members.length, max: maxTeam, build: buildId));

  void _changed() {
    if (_left) return;
    final m = jsonEncode({'t': 'room', 'members': [for (final x in _members) x.toJson()]});
    for (final link in _links.values) {
      link.send(m);
    }
    _announce();
    notifyListeners();
  }

  void _onGuest(NetLink link) {
    String? id; // once let in
    Timer? patience = Timer(const Duration(seconds: 5), link.close);
    var refused = false;
    void refuse(String why) {
      refused = true;
      link.send(jsonEncode({'t': 'no', 'why': why}));
      unawaited(link.close());
    }

    link.messages.listen(
      (m) {
        if (refused) return;
        final who = id;
        if (who == null) {
          final hello = decodeJson(m);
          patience?.cancel();
          patience = null;
          if (hello == null || hello['t'] != 'hello') return refuse('That is not a Nightfall game.');
          if (hello['v'] != protocolVersion || hello['build'] != buildId) return refuse('The host plays another version of the game.');
          if (running) return refuse('Their run has already begun. Try again when it is over.');
          if (_left || _members.length >= maxTeam) return refuse('The lobby is full.');
          final free = [for (var i = 2; i <= maxTeam; i++) 'p$i'].firstWhere((p) => !_links.containsKey(p));
          final hero = hello['hero'];
          id = free;
          _links[free] = link;
          _members = [..._members, Member(free, cleanName(hello['name']), characterDefs.containsKey(hero) ? hero! as String : characterIds[0])];
          link.send(jsonEncode({'t': 'welcome', 'you': free}));
          _changed();
        } else if (m is Uint8List) {
          final c = decodeInput(m);
          if (c != null) _run?.onInput(_runIds.indexOf(who), c.$1, c.$2);
        } else {
          switch (decodeJson(m)) {
            case {'t': 'hero', 'hero': final String hero} when characterDefs.containsKey(hero):
              _setHero(who, hero);
            case {'t': 'ready', 'ready': final bool ready}:
              if (running) return;
              _members = [for (final x in _members) x.id == who ? x.withReady(ready) : x];
              _changed();
            case {'t': 'lost'}:
              _run?.onLost(_runIds.indexOf(who));
          }
        }
      },
      onError: (_) {},
      onDone: () {
        patience?.cancel();
        final who = id;
        if (who == null || _links.remove(who) == null) return;
        _members = [for (final x in _members) if (x.id != who) x];
        _run?.drop(_runIds.indexOf(who));
        _changed();
      },
    );
  }

  void _setHero(String id, String charId) {
    _members = [for (final m in _members) m.id == id ? m.withHero(charId) : m];
    _changed();
  }

  @override
  void pickHero(String charId) => _setHero(_id, charId);

  /// Those the start waits for.
  List<Member> get notReady => [for (final m in _members.skip(1)) if (!m.ready) m];

  bool get canStart => !running && !_left && _members.length > 1 && notReady.isEmpty;

  void start() {
    if (!canStart) return;
    final seed = math.Random().nextInt(1 << 31), team = _members;
    _runIds = [for (final m in team) m.id];
    final start = jsonEncode({'t': 'start', 'seed': seed, 'team': [for (final m in team) m.toJson()]});
    for (final link in _links.values) {
      link.send(start);
    }
    final run = _run = HostLockstep(
      _runIds,
      {for (final (i, m) in team.indexed) if (_links[m.id] case final link?) i: link.send},
      interrupted: () => _door.interrupted,
    );
    // the next run needs everyone's word again
    _members = [for (final m in _members) m.withReady(false)];
    _changed();
    onStart?.call(CoopRun(seed: seed, team: team, myId: _id, link: run));
  }

  /// The host is back in the lobby: others may join again. A run that is still
  /// on ends for everyone.
  void endRun() {
    final run = _run;
    if (run == null) return;
    if (!run.over) {
      for (final link in _links.values) {
        link.send(jsonEncode({'t': 'end'}));
      }
    }
    _run = null;
    _lost ? _close() : _changed();
  }

  void _close() {
    if (_left) return;
    unawaited(leave());
    onClosed?.call('The connection was lost.');
  }

  @override
  Future<void> leave() async {
    if (_left) return;
    _left = true;
    final links = [..._links.values];
    _links.clear();
    await Future.wait([_door.close(), for (final l in links) l.close()]);
  }
}

class GuestRoom extends Room {
  final NetLink _link;
  @override
  final String myId;
  List<Member> _members;
  GuestLockstep? _run;
  bool _left = false;

  GuestRoom._(this._link, this.myId, this._members);

  /// Throws a [NetException] when the host is not there or says no.
  static Future<GuestRoom> join(CoopNetwork network, String address, {required String name, required String charId}) async {
    final link = await network.join(address);
    final room = Completer<GuestRoom>();
    GuestRoom? r;
    String? myId;
    void fail(String why) {
      if (!room.isCompleted) room.completeError(NetException(why));
    }

    link.messages.listen(
      (m) {
        final joined = r;
        if (joined != null) return joined._onMessage(m);
        switch (decodeJson(m)) {
          case {'t': 'no', 'why': final String why}:
            fail(why);
          case {'t': 'welcome', 'you': final String you}:
            myId = you;
          case {'t': 'room', 'members': final Object? list} when myId != null:
            final members = _readMembers(list);
            if (members.any((x) => x.id == myId)) room.complete(r = GuestRoom._(link, myId!, members));
        }
      },
      onError: (_) {},
      onDone: () {
        fail('The host closed the door.');
        r?._onDone();
      },
    );
    link.send(jsonEncode({'t': 'hello', 'v': protocolVersion, 'build': buildId, 'name': cleanName(name), 'hero': charId}));
    try {
      return await room.future.timeout(const Duration(seconds: 6), onTimeout: () => throw const NetException('The host does not answer.'));
    } catch (_) {
      unawaited(link.close());
      rethrow;
    }
  }

  static List<Member> _readMembers(Object? list) => [if (list is List) for (final x in list) ?Member.fromJson(x)];

  void _onMessage(Object m) {
    if (_left) return;
    if (m is Uint8List) return _run?.onBytes(m);
    switch (decodeJson(m)) {
      case {'t': 'room', 'members': final Object? list}:
        final members = _readMembers(list);
        if (!members.any((x) => x.id == myId)) return;
        _members = members;
        notifyListeners();
      case {'t': 'start', 'seed': final int seed, 'team': final Object? list}:
        final team = _readMembers(list);
        if (!team.any((x) => x.id == myId)) return;
        final run = _run = GuestLockstep([for (final x in team) x.id], myId, _link.send, interrupted: () => _link.interrupted);
        onStart?.call(CoopRun(seed: seed, team: team, myId: myId, link: run));
      case {'t': 'end'}:
        _run = null;
        onEnd?.call();
      case {'t': 'state'} && final state:
        _run?.onState(state);
    }
  }

  void _onDone() {
    if (_left) return;
    _left = true;
    onClosed?.call('The host is gone.');
  }

  @override
  List<Member> get members => _members;

  @override
  bool get isHost => false;

  @override
  void pickHero(String charId) {
    // shown at once; the host's answer says the same
    _members = [for (final m in _members) m.id == myId ? m.withHero(charId) : m];
    notifyListeners();
    _link.send(jsonEncode({'t': 'hero', 'hero': charId}));
  }

  void setReady(bool ready) {
    _members = [for (final m in _members) m.id == myId ? m.withReady(ready) : m];
    notifyListeners();
    _link.send(jsonEncode({'t': 'ready', 'ready': ready}));
  }

  @override
  Future<void> leave() async {
    _left = true;
    await _link.close();
  }
}
