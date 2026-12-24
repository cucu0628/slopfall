# AGENT.md

Guide for AI coding agents (and humans) working on **Nightfall Survivors**, a survivor roguelite (Vampire Survivors style) in Dart + Flutter for Linux, Windows, web and Android. Live at https://asked.hu/slopfall/.

## Commands

```bash
# simulation (pure Dart package)
cd packages/nightfall_sim
dart test                      # all simulation tests, incl. TypeScript parity (< 10 s)
dart test -p node test/cross_platform_test.dart              # same results compiled to JS
dart test -p node -c dart2wasm test/cross_platform_test.dart # ... and to Wasm
dart analyze --fatal-infos && dart format lib test

# app (Flutter)
cd app
flutter run -d linux           # or: -d chrome, -d windows, an Android device
flutter test                   # widget + render tests
flutter analyze --fatal-infos
flutter build web --release --wasm | linux | windows | apk
SNAPSHOT_DIR=/tmp/shots flutter test test/render_snapshot_test.dart test/ui_snapshot_test.dart  # PNGs of gameplay and every screen
```

Before you finish any change: `dart test` (sim), `flutter analyze --fatal-infos` and `flutter test` (app) must pass.
Linux builds and app tests need `clang cmake ninja-build pkg-config` and the GTK 3 dev package (the audio plugin compiles native code).

## Architecture in one minute

```
packages/nightfall_sim/          THE GAME RULES. Pure Dart, no Flutter, deterministic, runs anywhere (also on a future server)
  lib/src/types.dart             GameState and every entity type, with toJson/fromJson (same JSON as the TypeScript version)
  lib/src/world.dart             createGame() and step(state, inputs) – one fixed 60 Hz tick
  lib/src/content/               data tables: characters, weapons (+evolutions), perks (+bonus shards), enemies (+bosses), chest tiers
  lib/src/systems/               per-tick logic: waves, enemies, leveling, pickups, chests, abilities, hazards, idle (anti-AFK), secret boss
    weapons/                     one file per weapon behaviour + index.dart registry, projectiles, zones, turrets, minions
    bosses/                      one script per boss (phases, moves) + engine.dart that runs them + index.dart registry
  lib/src/systems/coop.dart      co-op rules (SimConfig.coop): shelter while choosing, shared XP and chests, revival, who counts as nearby (bondRange)
  lib/src/digest.dart            stateDigest(): fingerprint that co-op machines compare
  lib/src/combat.dart            damage, kills, healing, burn, wave scaling
  lib/src/entities.dart          factories (spawnEnemy, addProjectile, addZone, ...)
  lib/src/map.dart               procedural biomes/obstacles (pure function of mapSeed)
  lib/src/spatial.dart           spatial hash for collision queries
  lib/src/save.dart              run snapshot/restore for "Continue" (also reads saves of the TypeScript game)
  lib/src/rng.dart               seeded RNG stored in GameState
  lib/src/js.dart, fdlibm.dart   JS-identical number helpers and sin/cos/atan2 (see "Determinism")
  test/                          suites by topic, helpers.dart (deterministic bot), ts_parity_test + fixtures
app/                             Flutter client: Linux, Windows, web, Android
  lib/main.dart, app.dart        entry point; app flow (menus, start/continue/pause, saving) – the GameShell widget
  lib/game/session.dart          fixed-timestep loop, sim events -> effects/sounds, demo bot
  lib/game/input.dart, touch.dart  keyboard/mouse and touch control state -> InputCmd
  lib/net/                       co-op: transport.dart (CoopNetwork interface), lan*.dart (local network: WebSocket + UDP discovery),
                                 protocol.dart (packets), lockstep.dart (keeps machines in step), room.dart (lobby)
  lib/render/canvas2d.dart       Canvas 2D API (paths, gradients, dashes, 'lighter', text) on Flutter's Canvas
  lib/render/                    renderer, map, minimap, HUD, effects, sprites (glows)
    hud_ink.dart                 inked shapes shared by HUD, minimap and touch controls: frames, gauges, sockets, brush strokes, hero portrait
    chest_art.dart               the four treasure chests, on the ground and on the chest screen
    map.dart                     world drawing: ground chunk cache, overhead sprites, flames, snow, vignette
    map_ground.dart              paints one ground chunk: biome areas, soil patches, road, paving, plants, light pools
    map_props.dart               stones, graves, walls, pillars, trees and torches (low parts baked into the ground, tall parts as sprites)
    bosses/                      one file per boss figure, posed by its current move and phase
    entities/                    enemies, projectiles, zones, hazards, pickups, allies
    heroes/                      one file per hero figure + shared drawing primitives
  lib/ui/theme.dart              design tokens (Nf.*) and primitives: Panel, NfButton, MenuEntry, NfLabel, Kbd, ScreenTitle, StatBar, ScreenLayer
  lib/ui/vigil.dart              the scene behind every screen outside a run: the heroes' fire in the ruined chapel (ruin cached as an image, 15 fps live layer, snow on every frame)
  lib/ui/codex_figure.dart       codex figures as images recorded once, and the table of enemy artwork extents (`enemyBounds`)
  lib/ui/screens/                main menu, char select, co-op entrance, lobby, level up, chest (+ chest_scene.dart: chest and slot machine drawn as a function of time), pause, game over, settings, patch notes, codex (+ codex_entries.dart)
  lib/ui/touch_controls.dart     joystick, ability/dash/pause buttons
  lib/audio/                     mixer.dart decides what is heard and how loud, sound.dart plays assets/sounds (flutter_soloud); the files are made by tool/sounds/build.py
  lib/storage/                   save slot (web: localStorage key "nightfall.run", like the old game; else shared_preferences)
  lib/platform/window*.dart      fullscreen (F11 via the "nightfall/window" channel in the Linux/Windows runners), wakelock
  assets/fonts/                  subsetted Grenze Gotisch (display), Grenze (text) and Noto (symbols) fonts, all OFL, so text looks the same everywhere
```

Data flow: the client turns input into an `InputCmd` → `step(state, {playerId: cmd})` advances the sim → the sim pushes `state.events` (sealed `SimEvent` classes: hits, kills, explosions, level-ups...) → `session.dart` turns events into particles, numbers and sounds → `renderer.dart` draws `GameState`.

The original TypeScript version lives on the `legacy/typescript` branch; `ts_parity_test.dart` checks the Dart port against scenarios recorded from it.

## Co-op

- One player's device hosts. Every machine simulates the whole run, only `InputCmd`s travel. The host sets the pace and never waits for guests (`lockstep.dart`); guests that fall behind catch up. Every 30 ticks the host sends `stateDigest`; a guest that differs asks for the full state.
- The network is behind `CoopNetwork` / `LobbyDoor` / `NetLink` (`transport.dart`), with two implementations: `lanNetwork` (`lan_native.dart`, not in browsers) and `relayNetwork` (`relay.dart`, everywhere). Rooms, lockstep and screens know only the interfaces.
- `packages/nightfall_relay` is the relay for internet play and its client; it runs on a Raspberry Pi behind a Cloudflare Tunnel (`wss://play.asked.hu/ws`, see its README). It only passes messages on. Its client resumes a broken connection without losing messages: the link is `interrupted` meanwhile, the host's run stands still (`Lockstep.trouble` says why) and after 30 seconds the link or door is lost. A new version of the relay must still understand released games.
- A guest's own hero is drawn ahead of the run (`foresee` in the sim, `Session.here`): where the commands on their way to the host will take it. Ticks carry the number of the last command played, so the guest knows which are still on their way; surprises fade out instead of making the hero jump. Only drawing and aiming use it, never the simulation.
- A guest keeps a small reserve of ticks that grows with the gaps in what arrives (`Session._cushion`).
- A run starts only when every guest is `ready` (`HostRoom.canStart`); each start clears that again. `HostRoom.endRun` brings the host back to the lobby, and everyone else too if the run was still on (`Room.onEnd`).
- A co-op run is never paused, frozen or saved. Test `_coop` / `Session.coop` in the app and `s.cfg.coop` in the sim. The local player is `session.me`, never `players[0]`.
- Bump `protocolVersion` when a packet changes. Released builds (web included) set `BUILD` to the git hash of the sim's `lib`, and only equal ones can play together; local builds are all `dev`.
- Ports: TCP 47630 (up to 47639 if taken), UDP 47630 and 47631. Android needs `INTERNET`; from targetSdk 37 on also the `ACCESS_LOCAL_NETWORK` runtime permission.
- Tests: `net_test.dart` (lockstep, lobby, real sockets), `relay_test.dart` (over a real relay, with broken connections), `coop_screen_test.dart` (the screens, over `fake_network.dart`), `coop_test.dart` in the sim.

## Hard rules for `packages/nightfall_sim`

The simulation must stay **deterministic** and **serializable** – this is what makes saving and future multiplayer possible, and `determinism_test.dart` / `cross_platform_test.dart` enforce it.

- No `dart:math` `sin/cos/atan2/pow/Random`, `DateTime`, `Stopwatch`, I/O or Flutter in the sim. Use `jsSin/jsCos/jsAtan2` (fdlibm.dart), `hypot`/`powInt` (js.dart) and `rand(s)` / `randRange(s, …)` from rng.dart.
- Integer bit tricks go through `u32/i32/imul/ushr` (js.dart): on the web `>>`, `&`, `^` work on unsigned 32-bit values, on the VM on 64-bit ints.
- Use `jsMod` for `%` on doubles (JS keeps the dividend's sign), `jsRound`/`roundInt` for `Math.round`, `or1(d)` for `d || 1`.
- Loops over entity lists that can grow while iterating (spawns, drops) use index loops, not `for-in`.
- `GameState` holds plain data only; add new fields to the class, its `toJson`/`fromJson` (with a default for old saves) and the factory.
- Every player decision goes through `InputCmd`. The sim never reads input, draws or plays sounds; it pushes a `SimEvent` and the client reacts.
- Dead entities are flagged `dead = true` and removed in `_cleanup()` at the end of `step()`.
- `app` may import `nightfall_sim`, **never the other way round**.
- If you change the shape of `GameState`, bump `saveVersion` in save.dart and handle older versions in `restore()`.
- `ts_parity_test.dart` replays scenarios recorded from the TypeScript game. A deliberate gameplay change breaks it: then delete the fixture and that test (see `tool/ts_golden/README.md`).

## Recipes

**New weapon**
1. Add its data to `content/weapons.dart` (`base` stats, 7 `levels` deltas, `evos`).
2. Create `systems/weapons/<name>.dart` with a `WeaponUpdate` function and register it in `systems/weapons/index.dart`.
3. Draw new projectile/zone kinds in `app/lib/render/entities/projectiles.dart` / `zones.dart` (and their glow colour in `projectileColor`).
4. Add a test (see `leveling_test.dart` "runs every alternative evolution"). If the icon is a new symbol, add it to the icon font subset (`assets/fonts`). A weapon every run can offer also goes into `useTypeScriptPool` (test/golden_runner.dart).

**New evolution** – add an `EvoDef` to the weapon's `evos` and branch on `w.evo == '<id>'` in the weapon's behaviour file. The chest/evolution picker UI picks it up automatically.

**Chests** – tiers, drop odds, number of reels and loot odds are in `content/chests.dart`; `openChest()` (systems/chests.dart) grants the loot at once and queues a `ChestOpening` on the player. The run stays frozen (`Player.deciding`) until `choose` acknowledges it, so anything that answers level-ups (bots, tests) must check `deciding`, not `choices`. The tier is hashed from the pickup id, not drawn from the RNG. `Legendary` (last entry of `rarities`) only comes from chests. The screen's timing is `ChestTimeline`, its geometry `ChestLayout`; both are checked by `chest_screen_test.dart`, which also writes the snapshots.

**New perk** – add a `PerkDef` to `content/perks.dart`. `apply(stats, power)` receives the rarity-weighted sum of level-ups; for a new stat add it to `Stats` (types.dart: field, `keys`, `[]`/`[]=`) and its default in `computeStats` (systems/leveling.dart). Set `rarity: false` for integer effects.

**Co-op only weapons and perks** – `coop: true` on the `WeaponDef` / `PerkDef`. They are in `coopWeaponIds` / `coopPerkIds` instead of `weaponIds` / `perkIds`, and `upgradePool` offers them only while `hasTeam`. "Nearby" always means `bondRange` (`matesNear`, `countMatesNear`); the HUD lights the slot of such a perk while it works (`_drawSlots`). Whatever heals goes through `healPlayer`, or Communion does not see it.

**New enemy** – data row in `content/enemies.dart` (`unlock` wave, spawn `cost`, `group` size), behaviour case in `_updateRegular` (systems/enemies.dart) if it is not a plain chaser, artwork case in `app/lib/render/entities/enemies.dart`, and a Codex entry in `app/lib/ui/codex_entries.dart`.

**New boss** – data row with `boss: true`, a `BossScript` in `systems/bosses/` registered in `bossScripts` (index.dart), add the id to `bossOrder`, artwork in `app/lib/render/bosses/`, colour in `bossAccent`, Codex entry with one text per phase.

**Boss moves** – every boss has three phases (`phaseFloors`: 66% and 33% HP). Each phase is a deck of moves dealt in random order. A move is a function called every tick until it returns true; it keeps all its state on the `Enemy` (`state`, `t`, `t2`, `t3`, `tx`…), so a fight survives a save. Rules that keep fights fair:
- everything that hurts has a warning (`warn`, a `path`, a windup) long enough to walk out of, or an opening (`gapWave`);
- big attacks end in `expose()`: the boss is open and takes `exposedMul` damage;
- damage never carries over the end of a phase; the boss is warded for `phaseWard` seconds while it changes. An `anchor` enemy keeps the ward up until all are smashed or `anchorTime` is over;
- hazards go through `BossTick.hazard`, so they vanish with the boss.
New hazard kinds need a case in systems/hazards.dart and in `app/lib/render/entities/hostile.dart` (`drawHazardGround` for warnings and pools, `drawHazardAir` for what is above the figures). `bosses_test.dart` plays every move of every phase.

**Secret boss** – Goldfang the Greedy (`systems/secret.dart`, `systems/bosses/goldfang.dart`). `rollSecret(seed)` decides once per run, from the seed, on which boss wave (if any) he replaces the lineup and whether his treasure (`relic` pickup) is the unique weapon `coins` or the unique perk `goldpurse`. Unique items (`unique: true`) are left out of `weaponIds` / `perkIds`, never offered as new and take no slot.

**New hero** – entry in `content/characters.dart`, ability logic in `systems/abilities.dart`, figure in `app/lib/render/heroes/<name>.dart` registered in `heroes/index.dart`, a place by the fire in `ui/vigil.dart`.

**Sounds** – write a recipe in `app/tool/sounds/build.py` (loudness, takes, layers of CC0 recordings), run `python3 tool/sounds/build.py <name>` from `app/` (numpy, ffmpeg), add the number of takes to `soundTakes` in `lib/audio/mixer.dart` and emit `SfxEvent('<name>')` from the sim. Use dry, close recordings of iron, wood, bone, flesh, fire, beasts and drums near natural speed. Keep frequent attacks short and quiet. Avoid hall reverb, synthesized tones, melodies, arpeggios and rising pitch on repetition. Only CC0 sources, listed in `SOURCES` and `assets/sounds/CREDITS.txt`. Sounds that repeat need several takes and a rule in `soundRules` (mixer.dart): minimum gap and random variation. Weapon launches share a cooldown. Hits, kills and explosions have independent gaps. Only moving blades and dashes use air sweeps. Boss growls are timed locally in Session, and big moments get a `hold` that turns the others down. Sounds with a place in the world go through `_playAt` in session.dart.

## Balance knobs

- Enemy scaling: `waveScale()` in combat.dart; boss HP: `bossHpFactor()` in systems/waves.dart.
- XP curve: `xpForLevel()` in systems/leveling.dart; perk rarity odds: `rarities` in content/perks.dart.
- Spawn rate and elites: `updateWaves()` in systems/waves.dart; chests: champion elite every 5 waves + bosses, tiers and loot in content/chests.dart.
- Anti-AFK meteors: systems/idle.dart.

When tuning, measure instead of guessing: write a throwaway test that builds a player (`createGame`, set `weapons`/`perks`, `refreshStats`), runs `step()` and prints time-to-kill or survival time. Delete it afterwards.

## Conventions

- Dart: `dart format` with 140 columns (`analysis_options.yaml`), single quotes, `--fatal-infos` clean.
- Comments explain *why*, not *what*; keep them short. Match the style of the file you edit.
- Player-facing text is English.
- Keep files focused; prefer adding a new file under the right folder over growing a big one.
- Rendering uses procedural vector graphics only (no image assets), drawn through `Ctx2D`. Glows use `glow()` from render/sprites.dart, not blurs.
- UI uses the tokens in `ui/theme.dart` (`Nf.s*` spacing, `Nf.fs*` sizes, `Nf.r*` corner cuts, colours) and its primitives. Don't add raw sizes or colours in screens.
- The look is dark fantasy: forged iron plates with cut corners (`Nf.chamfer`, no rounded cards), ember (`Nf.ember`) only on what the player can act on and on focus, gold for treasure (evolutions, epic rolls, max levels), blood for danger, soul blue for experience. Titles, names, buttons and section heads use the blackletter display face (`Nf.display`) in sentence case, never all caps; body text, numbers and the HUD's small print use `Nf.ui`.
- Figures are inked: flat colour with hard-edged light and shade (`paint`), a heavy `outline`, thin pen strokes for folds and scratches (`ink`), no soft gradients. The title screen follows the same style, and its menu entries sit on brush strokes (`MenuEntry`), not on plates. Check all heroes at once in `heroes.png` from the render snapshot test.
- The HUD is inked too: build it from `hud_ink.dart` (flat bands, `outline`, cuts by hand), without gradients, blurs or hairline rims. Text sits on a `swash` or has an ink outline.
- The map is inked like the figures. Anything below the characters is painted into the chunk bitmap (free per frame, but it must stay inside its chunk; obstacles have r + 20 to the edge), anything above them is an `OverheadSprites` sprite. Shapes that cross chunks come from noise sampled on a shared grid (`_contour`). Looks only: positions and sizes belong to the sim's map.dart, and the ground stays darker and duller than enemies and pickups.
- Every screen outside a run stands over the same scene (`Vigil`), darkened by `Nf.scrim`; don't give a screen its own backdrop. A codex page at rest schedules no frames (codex_test.dart checks it). New or changed enemy artwork needs its extents in `enemyBounds`; the same test prints them.
- Motion is fire and iron (`Nf.kindle`/`cool`/`seat`/`flare`/`emerge`/`douse`). Controls use the `IronMotion` mixin: hover and focus kindle fast and cool slowly, a press seats the plate 1.5 px, firing flares once. No hover lifts, slides or scale bounces. Screens change through the `AnimatedSwitcher` in `app.dart`: the new one is lit from dark (`Emerge`/`Kindled`), the old one is put out. The level-up cards burn in; choosing a codex entry only relights its page. Only flames move on their own (`FlameMark`), and the title scene around its fire (`Vigil`: heroes and eyes redrawn at 15 fps, snow on every frame; it holds still behind the codex and the patch notes); every ticker stops when idle and under reduced motion (`Nf.still`), and ambient flames hold still on `Nf.lite`.
- Every animation has a cheap version: Settings → Animations "Simple" (`Nf.simple(context)`, default on touch platforms) swaps burning, relighting and blurred glows for short fades and still flames. New motion must check it. Settings (volume, animations) opens from the main menu and the pause screen and returns there.
- Mobile matters: phones are played **in landscape only** (Android: `sensorLandscape` + immersive mode from start-up; web: `web/index.html` enters fullscreen and locks landscape on the first tap, `RotateHint` covers portrait where the lock fails). Check layouts at 844×390 and 740×360 with the UI snapshot test. Short screens (`Nf.compact(context)`, height < 520) get tighter layouts: cards in one row, Back beside the title, a hero strip instead of the hero grid.
- Overlay performance: while an overlay covers a run, `GameView(frozen: true)` keeps one blurred image of the last frame instead of redrawing the world (no `BackdropFilter`). `Nf.lite` (touch platforms) drops the soft panel shadows.
- Web performance: build and raster share the page's one thread and every canvas call is expensive in CanvasKit: the number of draw calls per frame is what to keep down, and a Dart profile shows only half of their price. To find what is dear, leave out one layer per frame in turn and compare `FrameTiming.rasterDuration`. Anything that appears in numbers goes through a batch (`SpriteBatch`, `GlowBatch`, `SquareBatch`, `NumberBatch` in render/sprites.dart, `EnemySprites`, `ShotBatch`, `GemBatch`), which is one `drawRawAtlas`; only bosses, heroes, a lit exploder and big shots are live art. HUD parts that rarely change are kept as images by `Baked`, with everything that changes them in the key. The minimap's terrain and obstacles are one image, and nothing is drawn under a clip. (No `ImageShader`: on the web its `dispose()` frees the image too. An exception in `paint` silently drops the rest of the picture, so look at a browser run, not only at the tests.) `paint()` for figures fills colour and shading in one go. Text is the most expensive of all: 90 damage numbers as text cost more than the rest of the picture. `toImageSync`/`toImage` stop the page until the graphics card has handed over the pixels, so a ground chunk becomes eight bitmaps, one every other frame, `GroundPainter.record()` is a generator that `map.dart` advances a few milliseconds per frame, and the minimap samples on a budget. A run starts behind a short veil (`_prepare` in game_view.dart) while the ground around the hero and the enemy sheets are made. A guest catching up stops after 12 ms of a frame (`_budget` in session.dart).
- Frame pace: `web/index.html` wraps `requestAnimationFrame`. A fast screen gets every refresh as long as the machine keeps up; when more than a fifth is missed for two seconds it gets every second (third, ...) one, evenly (144 Hz at 72), and the full rate is tried again after 20 s, then less and less often, and only if the frames leave time for it. The refresh rate is the shortest period seen, measured once before the game starts: a slow machine at 240 Hz never makes two refreshes in a row, and what it does make looks like a slower screen. Measure stutter by the length of single frames at 1920×1080, never by the average frame rate.
- Performance recorder (F3, F4, lib/perf): it must not show up in its own numbers. Every five seconds it stores only the new seconds and a summary from histograms (1 ms however long the run); the report lists that cost under `checkpoints`, and the screen's refresh rate under `pace`.
- Slow computers: Settings has a quality preset (render/quality.dart). Auto goes by the average frame rate of whole seconds, never by single long frames or `FrameTiming`: after three seconds in a row below 45 FPS it drops one level (High, Medium, Low; Potato and its 30 FPS only when chosen or without hardware acceleration), and only on Low `Resolution` lowers the drawing resolution on the web, taking it back if that does not help or once it runs smoothly again. Every change is a hitch of its own, so a fast machine must never get here. `web/index.html` does the scaling by overriding `devicePixelRatio` (at most 2, times `nightfallScale`). Without hardware acceleration it starts at the lowest resolution and tells the player. A native frame rate limit draws every nth refresh of the screen (`_nextFrame` in game_view.dart), never by a free-running timer.

## Pull requests and in-game patch notes

- Use `.github/pull_request_template.md`. For player-visible changes, choose a short English PR title that reads well as the update title and fill in `## Patch Notes` in English. Leave that section empty for internal changes.
- Write one change per line. Use optional `###` headings to group changes and optional bold names at the start of bullets. Describe the effect on players. Keep implementation details, tests and unpublished ideas outside the public section. The next `#` or `##` heading ends it.

```markdown
## Patch Notes
### Balance
- **Ranger** Dash recovers sooner.

## Testing
```

- Pages and release builds run `.github/actions/patch-notes/build_notes.py`. It includes merged PRs targeting `main` whose merge commits are in the build, newest first. The merge date and PR ID are automatic. The latest entry's ID controls the NEW badge. Edits to merged PRs appear on the next build.
- Add future entries through PR descriptions. Keep `app/assets/patch_notes.json` as the offline Winter Update seed and keep generated history out of commits. Reserve the title `Winter Update` for that release. Its public notes replace the seed while preserving the seasonal header.
- When changing the parser or PR template, run `python3 -m unittest discover -s .github/actions/patch-notes` from the repository root.

## Deployment and license

- Every push to `main` runs `.github/workflows/deploy.yml` (tests → Flutter web build → GitHub Pages at asked.hu/slopfall). Pull requests run `.github/workflows/ci.yml`. A `v*` tag runs `release.yml` (Linux, Windows and Android builds attached to a GitHub release).
- The project is **all rights reserved** (see `LICENSE`). Keep the copyright notice in the menu, `main.dart` and the LICENSE intact. The bundled fonts are under the SIL OFL (Noto: `app/assets/fonts/OFL.txt`, Grenze and Grenze Gotisch: `app/assets/fonts/OFL-Grenze.txt`).
