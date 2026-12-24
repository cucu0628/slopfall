# Nightfall relay

The meeting point for co-op over the internet: a player opens a lobby and gets a room code, friends type it in, and the relay passes their messages on. The game itself runs on the host player's device, so the relay needs next to nothing (about 8 MB of memory). A player whose connection breaks has 30 seconds to come back; nothing is lost meanwhile.

- `lib/server.dart` – the relay, `lib/client.dart` – the connection used by the game (VM and browsers)
- `bin/nightfall_relay.dart` – the program; settings in the environment: `HOST`, `PORT`, `ORIGINS`
- `/ws` is the WebSocket, `/health` says how many lobbies and players there are

## On a Raspberry Pi
Pi 2 or newer, 32 or 64 bit.

```sh
./deploy/build.sh                                   # on the PC: build/nightfall-relay.tar.gz
scp build/nightfall-relay.tar.gz USER@raspberrypi.local:
ssh USER@raspberrypi.local
tar xzf nightfall-relay.tar.gz && cd nightfall-relay
sudo ./install.sh                                   # also updates; "sudo ./install.sh remove" removes it
curl http://127.0.0.1:8787/health
```

It runs as the systemd service `nightfall-relay`, starts with the machine and keeps its settings in `/etc/default/nightfall-relay`. Log: `journalctl -u nightfall-relay`. It listens on 127.0.0.1 only: no port has to be opened on the router.

## Cloudflare Tunnel
In the dashboard, open the tunnel that runs on the Pi and add a public hostname (published application):

| | |
|---|---|
| Subdomain, domain | `play`, `asked.hu` |
| Path | empty |
| Service | `HTTP`, `127.0.0.1:8787` |

Then `https://play.asked.hu/health` has to answer `ok, 0 lobbies, 0 players`. If it doesn't work:
- 502: the relay is not running, or cloudflared runs in a Docker container, where 127.0.0.1 is the container itself (use host networking).
- a login or challenge page: no Access application, Bot Fight Mode or "Under Attack" may stand before this hostname; the game cannot answer them.

The game connects to `wss://play.asked.hu/ws`; build it with `--dart-define=RELAY=wss://...` for another one, or `ws://localhost:8787/ws` to try things out.

Web pages may connect only from the addresses in `ORIGINS`. The Pi also lets `http://localhost:8080` in, for `flutter run -d web-server --web-port 8080`; `http://127.0.0.1:8080` or another port would be a different address and has to be added (then `sudo systemctl restart nightfall-relay`).
