// What co-op needs from a network. The rooms and the lockstep (room.dart,
// lockstep.dart) only talk to these interfaces. There are two implementations
// of [CoopNetwork]: the local network (lan.dart) and the internet (relay.dart).

/// A reliable, ordered pipe to one other machine. Messages are a [String] or a
/// `Uint8List`.
abstract interface class NetLink {
  /// Single subscription; done when the connection is gone, whoever ended it.
  Stream<Object> get messages;

  /// The connection is down for the moment: messages wait until it is back.
  bool get interrupted;
  void send(Object message);
  Future<void> close();
}

/// What the finders see of an open lobby.
class LobbyInfo {
  final String host;
  final int players, max;
  final String build;
  const LobbyInfo({required this.host, required this.players, required this.max, required this.build});
}

class FoundLobby {
  final LobbyInfo info;

  /// Goes into [CoopNetwork.join].
  final String address;
  const FoundLobby(this.info, this.address);
}

/// An open door: others can connect until it is closed.
abstract interface class LobbyDoor {
  /// The code that lets others in over the internet; null on the local network.
  String? get code;

  /// Where others on the local network find it, most likely one first.
  List<String> get addresses;
  Stream<NetLink> get guests;

  /// Like [NetLink.interrupted].
  bool get interrupted;

  /// Completes when the door is gone without [close].
  Future<void> get lost;

  /// Shown to finders from now on; null hides the lobby (a run is on).
  void announce(LobbyInfo? info);

  /// Stops listening. Close the links as well: they may or may not survive it.
  Future<void> close();
}

abstract interface class CoopNetwork {
  /// Whether this platform can do it at all (a browser cannot do the local one).
  bool get available;

  Future<LobbyDoor> open();

  /// The lobbies in reach, again on every change, while someone listens.
  Stream<List<FoundLobby>> find();

  /// Throws a [NetException] when nobody answers there.
  Future<NetLink> join(String address);
}

/// A failure worth showing to the player.
class NetException implements Exception {
  final String message;
  const NetException(this.message);

  @override
  String toString() => message;
}
