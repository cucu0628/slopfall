// Runs the relay. Settings come from the environment:
//   HOST     address to listen on (127.0.0.1: only this machine, so the tunnel)
//   PORT     8787
//   ORIGINS  web pages that may connect, separated by commas

import 'dart:async';
import 'dart:io';

import 'package:nightfall_relay/server.dart';

/// One player's trouble must not end everyone's game.
void main() => runZonedGuarded(_run, (e, stack) {
  stderr.writeln('$e\n$stack');
  if (!_started) exit(1); // the port is taken, or a setting is wrong
});

bool _started = false;

Future<void> _run() async {
  final env = Platform.environment;
  final origins = (env['ORIGINS'] ?? 'https://asked.hu').split(',').map((o) => o.trim()).where((o) => o.isNotEmpty).toSet();
  final relay = await Relay.serve(
    address: env['HOST'] ?? '127.0.0.1',
    port: int.parse(env['PORT'] ?? '8787'),
    origins: origins,
    log: print,
  );
  _started = true;
  print('Nightfall relay on port ${relay.port}, web pages: ${origins.join(', ')}');
  for (final signal in [ProcessSignal.sigint, ProcessSignal.sigterm]) {
    signal.watch().listen((_) async {
      await relay.close();
      exit(0);
    });
  }
}
