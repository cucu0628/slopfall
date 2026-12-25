# Nightfall Survivors

2D survivor roguelite (Vampire Survivors style) built with Dart + Flutter. Runs on **Linux, Windows, the web and Android** from one codebase. No image assets — everything is drawn procedurally. The sound effects are layered from CC0 recordings (`app/tool/sounds`).

```bash
# play
cd app
flutter run -d linux          # or -d chrome, -d windows, or a connected Android device

# check
cd packages/nightfall_sim && dart test      # simulation tests (determinism, waves, level-ups, parity with the original)
cd app && flutter analyze && flutter test   # app tests

# build
cd app
flutter build web --release --wasm          # static site in build/web
flutter build linux --release               # build/linux/x64/release/bundle
flutter build windows --release             # on Windows
flutter build apk --release                 # Android
```

Linux desktop builds need `clang cmake ninja-build pkg-config` and the GTK 3 development package (e.g. `sudo dnf install clang cmake ninja-build pkgconf-pkg-config gtk3-devel`).

## Hosting
Every push to `main` runs `.github/workflows/deploy.yml`: it runs the tests, builds the web app and publishes `app/build/web` to GitHub Pages at **https://asked.hu/slopfall/**. Tagging a release (`v1.2.0`) runs `release.yml`, which attaches Linux, Windows and Android builds to the GitHub release.

The game used to be a TypeScript + Canvas 2D web app; that version is kept on the `legacy/typescript` branch. Saves carry over: on the same website the old save slot is picked up automatically, and exported save files can be imported on any platform.

## In-game patch notes

Use the optional section in the PR template. The PR title becomes the update title.
Write one change per line. Subheadings and bold item names are optional.

```markdown
## Patch Notes
### Balance
- **Ranger** Dash recovers sooner.
- Adjusted the early waves.

## Testing
```

The next level-one or level-two heading ends the public text. Leave the section
empty for internal work. Pages and tagged builds collect merged PRs targeting
main whose merge commits are in the build. They bundle the notes newest first,
so the game works offline. Editing a merged PR takes effect on the next build.
Local builds include the original Winter Update. A PR titled `Winter Update`
with public notes replaces that entry in published builds.

## Controls
WASD / arrows move · mouse aims · Space or right click uses your hero's ability · Shift dashes · 1–3 picks a level-up · Esc pauses · M mutes · F11 fullscreen (desktop and web).

The snowflake next to the volume slider toggles winter scenery and enemy outfits in the main menu and during pause. The game remembers this setting across runs. Press F3 to see frame timing. Below 45 FPS, the game automatically reduces decorative effects until performance recovers.

On phones and tablets on-screen controls appear automatically: drag on the left half to move (aiming is automatic), ★ ability, » dash, ❚❚ pause.

## Content
- **8 heroes**, each with a starting weapon, a passive and an active ability (Knight, Mage, Ranger, Necromancer, Engineer, Berserker, Snowman, Priest).
- **12 weapons** (8 levels each). At max level a chest unlocks an **evolution**; seven of them have two evolution paths (each needs a different perk) and the player picks one.
- **Four chest tiers** (Weathered, Ironbound, Haunted, Kingsgrave): a slot machine deals out 1 to 5 things, and rarer chests hold rarer ones, up to Legendary. The opening can be skipped.
- **Turret** relocates near its owner when left behind. Engineer’s Overclock immediately regroups the full formation, adds temporary sentries and triples their firing rate.
- **Void Orb** pulls enemies together and bursts. Evolve it with Area for Singularity or Duration for Event Horizon. Bosses take damage but resist the pull.
- **18 perks** (including Bloodlust, Shatter, Precision and Afterimage); level-ups can roll **Rare** (×1.4) or **Epic** (×1.8) strength. Max 6 weapon + 7 perk slots.
- **Only in co-op**: the Soul Chain weapon, which binds you to a teammate, and the perks Fellowship, Communion and Guardian, which work while teammates stay close.
- The current run is **saved** (every few seconds and when the app is hidden or closed) and can be continued from the main menu. Saves can be **exported to a file and imported** (e.g. to move a run to another device).
- The main menu has a **Codex** describing every enemy and boss.
- Heroes gain **+5 max HP after every 5th wave**, even without HP perks.
- **9 enemy types** + elites, **6 bosses** every 5th wave (two at once from wave 35, once you have met them all), each with three phases, its own attack patterns and openings to punish, endless scaling waves, anti-AFK meteors.

## License
© 2026 cucu0628. **All rights reserved.** The code is published for viewing only; copying, modifying, re-hosting or any other use requires written permission. See [LICENSE](LICENSE).

## Contributing
Bug reports and ideas are welcome through the issue templates (**Bug report** / **Feature request**).

Pull requests are welcome too: read [AGENT.md](AGENT.md) first (architecture, rules and step-by-step recipes for new weapons, perks, enemies, bosses and heroes). Every PR is checked by CI (simulation tests incl. web parity, `flutter analyze`, `flutter test`, web build). By opening a pull request you agree to the contribution terms in [LICENSE](LICENSE).

## Project structure
```
packages/nightfall_sim/   deterministic game rules (pure Dart) – content/ data tables, systems/ per-tick logic,
                          systems/weapons/ and systems/bosses/ one file per weapon / boss, test/ suites by topic
app/                      Flutter client – game/ loop and input, net/ co-op, render/ (entities/, heroes/), ui/ screens,
                          audio/ (sound effects and mixing), storage/ (save slot), platform/ (fullscreen, wakelock)
```

## Architecture
- `packages/nightfall_sim` is a pure, deterministic simulation: no Flutter, no clock, seeded RNG stored in the state, fixed 60 Hz `step(state, inputs)`. It gives bit-identical results on the Dart VM, compiled to JavaScript and to WebAssembly (its own `sin`/`cos`/`atan2` and 32-bit integer helpers make sure of that), and matches the original TypeScript game tick for tick.
- `GameState` is plain JSON-serializable data with a `players` list; every player decision (movement, aim, ability, level-up choice) is an `InputCmd`.
- The sim emits events; the client (`app/`) turns them into particles, sounds and UI.
- Content (heroes, weapons, perks, enemies) lives in data tables under `lib/src/content/`.

## Co-op
Up to four players, in the browser, on Linux, Windows and Android. The game runs on the host player's device.

- **Online:** **Co-op → Create online** gives a room code to copy; the others type it in under **Co-op → Join a game**. Browser and installed versions can play together.
- **On the same network** (not in the browser): **Co-op → Create on this network**. The others see the lobby under **Co-op → Join a game**, or type in the address it shows. No internet is needed. If nobody can connect, allow the game through the host's firewall (TCP and UDP port 47630, UDP 47631). Guest Wi-Fi networks often keep devices apart.

Everyone needs the same version of the game. A host who plays in a browser has to keep the tab in front, because browsers slow down hidden ones.

Every machine runs the same simulation in lockstep and only the players' inputs travel. Online they go through a small relay, [`packages/nightfall_relay`](packages/nightfall_relay/README.md).
