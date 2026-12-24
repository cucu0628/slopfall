import 'transport.dart';

const CoopNetwork lanNetwork = _NoNetwork();

class _NoNetwork implements CoopNetwork {
  const _NoNetwork();

  static const _no = NetException('Co-op needs the desktop or Android version.');

  @override
  bool get available => false;

  @override
  Future<LobbyDoor> open() => throw _no;

  @override
  Stream<List<FoundLobby>> find() => const Stream.empty();

  @override
  Future<NetLink> join(String address) => throw _no;
}
