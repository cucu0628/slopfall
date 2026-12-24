// A relay for the client tests, started on the VM also when those run in Node.
// It sends its port and breaks all connections on "drop".

import 'package:nightfall_relay/server.dart';
import 'package:stream_channel/stream_channel.dart';

Future<void> hybridMain(StreamChannel<Object?> channel) async {
  final relay = await Relay.serve(port: 0, limits: const RelayLimits(grace: Duration(seconds: 1)));
  channel.sink.add(relay.port);
  channel.stream.listen((_) => relay.dropConnections(), onDone: relay.close);
}
