// Application flow: menus, starting / continuing / pausing runs, wiring the
// session to the overlay screens, touch controls and run saving.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nightfall_sim/nightfall_sim.dart';

import 'audio/sound.dart';
import 'game/input.dart';
import 'game/session.dart';
import 'game/touch.dart';
import 'net/lan.dart';
import 'net/relay.dart';
import 'net/room.dart';
import 'net/transport.dart';
import 'patch_notes.dart';
import 'perf/perf_recorder.dart';
import 'platform/window.dart';
import 'render/quality.dart';
import 'render/renderer.dart';
import 'storage/run_storage.dart';
import 'storage/settings.dart';
import 'ui/game_view.dart';
import 'ui/screens/char_select.dart';
import 'ui/screens/chest.dart';
import 'ui/screens/codex.dart';
import 'ui/screens/coop.dart';
import 'ui/screens/patch_notes.dart';
import 'ui/screens/game_over.dart';
import 'ui/screens/level_up.dart';
import 'ui/screens/lobby.dart';
import 'ui/screens/main_menu.dart';
import 'ui/screens/pause.dart';
import 'ui/screens/settings.dart';
import 'ui/theme.dart';
import 'ui/perf_overlay.dart';
import 'ui/rotate_hint.dart';
import 'ui/touch_controls.dart';
import 'ui/vigil.dart';
import 'ui/window_frame.dart';

const double _saveEvery = 5; // game seconds

enum Screen { menu, chars, coop, lobby, codex, patchNotes, settings, chest, levelup, pause, over }

class NightfallApp extends StatelessWidget {
  final RunStorage storage;
  final Settings settings;
  final List<Patch> patches;
  final bool audio;
  /// Linux / Windows: draw our own title bar (the system one is hidden).
  final bool windowFrame;

  /// How co-op players reach each other.
  final CoopNetwork network, online;
  const NightfallApp({super.key, required this.storage, required this.settings, required this.patches, this.audio = true, this.windowFrame = false, this.network = lanNetwork, this.online = relayNetwork});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Nightfall Survivors',
        debugShowCheckedModeBanner: false,
        theme: nightfallTheme(),
        home: GameShell(patches: patches, storage: storage, settings: settings, audio: audio, network: network, online: online),
        // the animation setting reaches every route, dialogs included
        builder: (context, child) => MotionScope(child: windowFrame ? WindowFrame(child: child!) : child!),
      );
}

class GameShell extends StatefulWidget {
  final RunStorage storage;
  final Settings settings;
  final List<Patch> patches;
  final bool audio;
  final CoopNetwork network, online;
  const GameShell({super.key, required this.storage, required this.settings, required this.patches, this.audio = true, this.network = lanNetwork, this.online = relayNetwork});

  @override
  State<GameShell> createState() => _GameShellState();
}

class _GameShellState extends State<GameShell> {
  final Renderer _renderer = Renderer();
  late final PerfRecorder _perf = PerfRecorder(storage: widget.storage.store);
  final TouchState _touch = TouchState();
  late final Input _input = Input(_touch);
  late final Sound _sound = Sound(enabled: widget.audio)
    ..volume = widget.settings.volume
    ..muted = widget.settings.muted;
  final FocusNode _focus = FocusNode(debugLabel: 'game');
  late final AppLifecycleListener _lifecycle;

  late Session _session;
  Screen? _screen = Screen.menu;
  /// Where Settings returns to (the menu or the pause screen).
  Screen _settingsFrom = Screen.menu;
  /// The current screen opened over the bare game: its night falls first.
  bool _veilFalls = false;
  /// The chest or the level-up choices the player is looking at.
  Object? _shownDecision;
  String _lastChar = characterIds[0];
  bool _realRun = false; // false in the menus, where the session only stands in
  double _lastSave = 0;
  GameState? _saved;
  String? _saveMsg;
  bool _saveMsgError = false;
  bool _showPerf = false; // F3
  bool _recordPerf = false; // F4 / Settings
  Room? _room; // co-op
  String? _coopMessage;
  final ValueNotifier<String?> _trouble = ValueNotifier(null); // with the connection
  // touch button cooldowns (ability, dash); only the touch controls rebuild
  final ValueNotifier<(double, double)> _cooldowns = ValueNotifier((0, 0));

  RunStorage get _storage => widget.storage;

  @override
  void initState() {
    super.initState();
    _touch.enabled = isTouchPlatform;
    Nf.lite = isTouchPlatform;
    // phones and tablets start with the simple animations until the player chooses
    Nf.simpleMotion.value = widget.settings.simpleAnimations ?? isTouchPlatform;
    _showPerf = widget.settings.perfOverlay;
    _recordPerf = widget.settings.perfRecord;
    _renderer
      ..winter = widget.settings.winter
      ..touchMode = _touch.enabled
      ..qualityPreset = widget.settings.qualityPreset
      ..fpsCap = widget.settings.fpsCap;
    _perf.attach();
    HardwareKeyboard.instance.addHandler(_onKey);
    _lifecycle = AppLifecycleListener(
      // closing the app, switching apps or locking the phone saves the run
      onHide: _onBackground,
      onPause: _onBackground,
      onDetach: _onBackground,
      onInactive: () {
        // a co-op run goes on without the window's focus, but no key stays held
        if (_coop) return _input.clear();
        if (_inGame && _screen == null) _setPaused(true);
      },
    );
    _leaveRun();
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _lifecycle.dispose();
    unawaited(_room?.leave());
    _trouble.dispose();
    _focus.dispose();
    _cooldowns.dispose();
    _perf.dispose();
    _renderer.dispose();
    super.dispose();
  }

  bool get _reading => _screen == Screen.codex || _screen == Screen.patchNotes;
  bool get _inGame => _realRun && _screen != Screen.menu && _screen != Screen.chars && !_reading;

  /// A co-op run is on: nothing pauses it and it is never saved.
  bool get _coop => _session.coop != null;

  void _setScreen(Screen? s) {
    setState(() {
      _session.away = s != null;
      _veilFalls = _screen == null;
      _screen = s;
      if (s != Screen.menu) _saveMsg = null;
      final visible = s == null;
      if (visible != _touch.visible) {
        _touch.visible = visible;
        if (!visible) _touch.reset();
      }
    });
    if (s == null) _focus.requestFocus();
  }

  void _onBackground() {
    _writeSave();
    _perf.saveCheckpoint();
  }

  void _writeSave() {
    final s = _session.state;
    if (!_realRun || _coop || s.gameOver) return;
    if (_storage.saveRun(s, onTiming: _perf.recordAutosaveUs)) _lastSave = s.time;
  }

  void _refreshContinue() => _saved = _storage.loadRun();

  void _message(String text, {bool error = false}) => setState(() {
        _saveMsg = text;
        _saveMsgError = error;
      });

  Future<void> _exportSave() async {
    _refreshContinue();
    if (_saved == null) return _message('No saved run to export.', error: true);
    try {
      final name = await _storage.exportToFile();
      if (name != null) _message('Exported $name');
    } catch (_) {
      _message('Could not write the save file.', error: true);
    }
  }

  Future<void> _importSave() async {
    if (_storage.loadRun() != null) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Import save'),
          content: const Text('Importing replaces your current saved run. Continue?'),
          actions: [
            NfButton('Cancel', size: BtnSize.sm, onPressed: () => Navigator.pop(context, false)),
            NfButton('Import', size: BtnSize.sm, kind: BtnKind.primary, onPressed: () => Navigator.pop(context, true)),
          ],
        ),
      );
      if (ok != true) return;
    }
    final text = await _storage.pickImportFile();
    if (text == null) return;
    final run = _storage.importRun(text);
    setState(_refreshContinue);
    if (run != null) {
      _message('Imported: ${describeRun(run)}');
    } else {
      _message('That file is not a valid Nightfall save (or it is from an older version).', error: true);
    }
  }

  void _leaveRun() {
    _perf.stopRecording();
    _realRun = false;
    _refreshContinue();
    final charId = characterIds[math.Random().nextInt(characterIds.length)];
    _session = Session(charId, _renderer);
    unawaited(leaveGame());
  }

  void _startGame(String charId, [GameState? saved]) => _beginRun(charId, saved: saved);

  void _beginRun(String charId, {GameState? saved, CoopRun? coop}) {
    _lastChar = charId;
    unawaited(_sound.unlock());
    _shownDecision = null;
    _realRun = true;
    _lastSave = saved?.time ?? 0;
    _touch.aimMode = charId == 'mage';
    _input.clear();
    _session = Session(charId, _renderer, input: _input, sound: _sound, onFrame: _syncUi, onGameOver: _gameOver, initial: saved, coop: coop, perf: _perf);
    if (_recordPerf) _perf.startRecording(charId: charId, winter: _renderer.winter, coop: coop != null);
    unawaited(enterGame());
    _setScreen(null);
  }

  // ---------------------------------------------------------------- co-op

  Future<void> _hostLobby(CoopNetwork network, String name) async {
    widget.settings.playerName = name;
    _enterRoom(await HostRoom.open(network, name: name, charId: _lastChar));
  }

  Future<void> _joinLobby(CoopNetwork network, String address, String name) async {
    widget.settings.playerName = name;
    final room = await GuestRoom.join(network, address, name: name, charId: _lastChar);
    // a room code is good for one evening only
    if (network == widget.network) widget.settings.coopAddress = address;
    _enterRoom(room);
  }

  void _enterRoom(Room room) {
    // the player went elsewhere while the room was opening
    if (!mounted || _screen != Screen.coop) return unawaited(room.leave());
    _coopMessage = null;
    _room = room
      ..onStart = _startCoop
      ..onEnd = _runCalledOff
      ..onClosed = _roomClosed;
    _setScreen(Screen.lobby);
  }

  void _leaveRoom() {
    unawaited(_room?.leave());
    _room = null;
  }

  void _roomClosed(String reason) {
    if (!mounted) return;
    _room = null;
    _coopMessage = reason;
    // a finished run's summary stays until the player leaves it
    if (_screen == Screen.over) return;
    if (_realRun) _leaveRun();
    _setScreen(Screen.coop);
  }

  void _startCoop(CoopRun run) {
    if (!mounted) return;
    _coopMessage = null;
    _beginRun(run.team.firstWhere((m) => m.id == run.myId).charId, coop: run);
  }

  /// The host has ended the run for everyone.
  void _runCalledOff() {
    // a finished run's summary stays until the player leaves it
    if (!mounted || !_realRun || _screen == Screen.over) return;
    _coopMessage = 'The host has ended the run.';
    _backToLobby();
  }

  /// Out of a run into the lobby, or to the entrance if it is gone. A host who
  /// leaves a run that is still on takes everyone along.
  void _backToLobby() {
    _leaveRun();
    // closes the room if its connection was lost during the run
    if (_room case final HostRoom room) room.endRun();
    _setScreen(_room == null ? Screen.coop : Screen.lobby);
  }

  void _syncUi(GameState s) {
    final me = _session.me;
    if (s.time - _lastSave >= _saveEvery) _writeSave();
    _trouble.value = s.gameOver ? null : _session.coop?.link.trouble;
    if (_screen == Screen.over && !s.gameOver) _setScreen(null);
    if (_touch.enabled) {
      final a = me.abilityCd / math.max(0.01, me.abilityMaxCd), d = me.dashCd / math.max(0.01, me.dashMaxCd);
      final (oa, od) = _cooldowns.value;
      if ((a - oa).abs() > 0.02 || (d - od).abs() > 0.02 || (a <= 0) != (oa <= 0) || (d <= 0) != (od <= 0)) _cooldowns.value = (a, d);
    }
    // phones are played in landscape: turning to portrait pauses the run
    if (isTouchPlatform && _portrait && _screen == null) _setPaused(true);
    final Object? decision = me.chests.firstOrNull ?? me.choices;
    if (!identical(decision, _shownDecision)) {
      _shownDecision = decision;
      if (decision != null) {
        _setScreen(decision is ChestOpening ? Screen.chest : Screen.levelup);
      } else if (_screen == Screen.levelup || _screen == Screen.chest) {
        _setScreen(null);
      }
    }
  }

  void _gameOver(GameState s) {
    _perf.stopRecording();
    if (!_coop) _storage.clearRun();
    unawaited(leaveGame());
    _setScreen(Screen.over);
  }

  void _setPaused(bool p) {
    if (!_realRun || _session.state.gameOver) return;
    if (p && _screen != null) return;
    _session.paused = p && !_coop;
    if (p) {
      _writeSave();
      _input.clear();
      _setScreen(Screen.pause);
    } else if (_screen == Screen.pause) {
      _setScreen(null);
    }
  }

  void _toMenu() {
    _writeSave(); // a deliberate quit can still be continued later
    _leaveRoom();
    _leaveRun();
    _setScreen(Screen.menu);
  }

  bool _onKey(KeyEvent e) {
    final key = e.physicalKey;
    if (e is KeyUpEvent) {
      _input.keys.remove(key);
      return false;
    }
    if (e is! KeyDownEvent) return false;
    // keys typed into a dialog are not game input
    if (ModalRoute.of(context)?.isCurrent == false) return false;
    // nor are those typed into a text field
    if (key != PhysicalKeyboardKey.escape && FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<EditableText>() != null) return false;
    _input.keys.add(key);
    unawaited(_sound.unlock());
    if (key == PhysicalKeyboardKey.keyM) _toggleMute();
    if (key == PhysicalKeyboardKey.f11) unawaited(toggleFullscreen());
    if (key == PhysicalKeyboardKey.f3) _setPerfOverlay(!_showPerf);
    if (key == PhysicalKeyboardKey.f4) _toggleRecordPerf();
    if (key == PhysicalKeyboardKey.escape && (_screen == Screen.chars || _screen == Screen.coop || _screen == Screen.patchNotes)) {
      _setScreen(Screen.menu);
      return true;
    }
    if (key == PhysicalKeyboardKey.escape && _screen == Screen.lobby) {
      _leaveRoom();
      _setScreen(Screen.coop);
      return true;
    }
    if (key == PhysicalKeyboardKey.escape && _screen == Screen.settings) {
      _setScreen(_settingsFrom);
      return true;
    }
    if (!_inGame) return false;
    if (key == PhysicalKeyboardKey.escape) {
      _setPaused(_screen != Screen.pause);
      return true;
    }
    if (_screen == Screen.levelup) {
      const digits = [PhysicalKeyboardKey.digit1, PhysicalKeyboardKey.digit2, PhysicalKeyboardKey.digit3, PhysicalKeyboardKey.digit4];
      final i = digits.indexOf(key);
      if (i >= 0) {
        _input.choose(i);
        return true;
      }
    }
    // in a run, keep Space / arrows from activating focused buttons
    return _screen == null;
  }

  bool get _portrait => _renderer.h > _renderer.w;

  void _toggleMute() {
    setState(_sound.toggleMute);
    widget.settings.muted = _sound.muted;
  }

  void _setVolume(double v) {
    setState(() => _sound.setVolume(v));
    widget.settings
      ..volume = _sound.volume
      ..muted = _sound.muted;
  }

  void _setAnimations(bool simple) {
    setState(() => Nf.simpleMotion.value = simple);
    widget.settings.simpleAnimations = simple;
  }

  void _setQuality(QualityPreset preset) {
    setState(() => _renderer.qualityPreset = preset);
    widget.settings.qualityPreset = preset;
  }

  void _setFpsCap(FpsCap cap) {
    setState(() => _renderer.fpsCap = cap);
    widget.settings.fpsCap = cap;
  }

  void _setPerfOverlay(bool show) {
    setState(() => _showPerf = show);
    widget.settings.perfOverlay = show;
  }

  void _setPerfRecord(bool record) {
    setState(() {
      _recordPerf = record;
      if (_realRun) {
        if (record && !_perf.recording) {
          _perf.startRecording(charId: _session.charId, winter: _renderer.winter, coop: _coop);
        } else if (!record && _perf.recording) {
          _perf.stopRecording();
        }
      }
    });
    widget.settings.perfRecord = record;
  }

  void _toggleRecordPerf() {
    setState(() {
      if (_perf.recording) {
        _perf.stopRecording();
      } else {
        _showPerf = true;
        _perf.startRecording(charId: _realRun ? _session.charId : _lastChar, winter: _renderer.winter, coop: _coop);
      }
    });
  }

  Future<String?> _exportPerf() => _perf.exportToFile();

  void _openSettings(Screen from) {
    _settingsFrom = from;
    _setScreen(Screen.settings);
  }

  /// The winter scenery toggle in the menu's and pause screen's corner.
  Widget _winterToggle() => IronIconButton(
        tooltip: _renderer.winter ? 'Winter mode off' : 'Winter mode on',
        selected: _renderer.winter,
        selectedColor: const Color(0xffa5ecff),
        icon: Icons.ac_unit_rounded,
        onPressed: () {
          setState(() => _renderer.winter = !_renderer.winter);
          widget.settings.winter = _renderer.winter;
        },
      );

  void _onPointerDown(PointerDownEvent e) {
    unawaited(_sound.unlock());
    // hybrid devices: switch to touch controls on the first real touch
    if (e.kind == PointerDeviceKind.touch && !_touch.enabled) {
      setState(() {
        _touch.enabled = true;
        _renderer.touchMode = true;
      });
    }
  }

  /// Test hooks: the current state, a forced level-up and a forced death.
  @visibleForTesting
  GameState get debugState => _session.state;

  @visibleForTesting
  void debugLevelUp() {
    final p = _session.state.players[0];
    p.perks.add(PerkInst(id: 'haste'));
    p.weapons[0].level = maxWeaponLevel;
    p.pendingLevels++;
  }

  @visibleForTesting
  void debugChest(int tier) => openChest(_session.state, _session.state.players[0], tier);

  @visibleForTesting
  void debugKill() {
    _session.state.cfg.godMode = false;
    final p = _session.state.players[0];
    p.invuln = 0; // the test may have just continued a saved run
    p.dmgDealt['ability'] = 1234;
    hurtPlayer(_session.state, p, 1e6);
  }

  @override
  Widget build(BuildContext context) {
    final s = _session.state;
    final me = _session.me;
    final overlay = switch (_screen) {
      Screen.menu => MainMenu(
          continueInfo: _saved != null ? describeRun(_saved!) : null,
          saveMessage: _saveMsg,
          saveMessageError: _saveMsgError,
          touch: _touch.enabled,
          onContinue: () {
            final saved = _storage.loadRun();
            if (saved != null) {
              _startGame(saved.players[0].charId, saved);
            } else {
              setState(_refreshContinue);
            }
          },
          onNewRun: () {
            unawaited(_sound.unlock());
            _setScreen(Screen.chars);
          },
          onCoop: widget.network.available || widget.online.available
              ? () {
                  unawaited(_sound.unlock());
                  _coopMessage = null;
                  _setScreen(Screen.coop);
                }
              : null,
          onCodex: () => _setScreen(Screen.codex),
          onSettings: () => _openSettings(Screen.menu),
          unreadPatch: widget.patches.isNotEmpty && widget.settings.lastPatch != widget.patches.first.id,
          onPatchNotes: () {
            if (widget.patches.isNotEmpty) widget.settings.lastPatch = widget.patches.first.id;
            _setScreen(Screen.patchNotes);
          },
          onExport: _exportSave,
          onImport: _importSave,
          onExportPerf: _perf.hasReport ? () => unawaited(_exportPerf()) : null,
          corner: _winterToggle(),
        ),
      Screen.chars => CharSelect(initial: _lastChar, onPick: _startGame, onBack: () => _setScreen(Screen.menu)),
      Screen.coop => CoopScreen(
          network: widget.network,
          online: widget.online,
          name: widget.settings.playerName,
          address: widget.settings.coopAddress,
          message: _coopMessage,
          onHost: _hostLobby,
          onJoin: _joinLobby,
          onBack: () => _setScreen(Screen.menu),
        ),
      Screen.lobby when _room != null => LobbyScreen(
          room: _room!,
          note: _coopMessage,
          onReady: (ready) {
            _coopMessage = null;
            if (_room case final GuestRoom room) room.setReady(ready);
          },
          onHero: (id) {
            _lastChar = id;
            _room?.pickHero(id);
          },
          onStart: () {
            if (_room case final HostRoom room) room.start();
          },
          onLeave: () {
            _leaveRoom();
            _setScreen(Screen.coop);
          },
        ),
      Screen.patchNotes => PatchNotesScreen(patches: widget.patches, onBack: () => _setScreen(Screen.menu)),
      Screen.codex => CodexScreen(winter: _renderer.winter, onBack: () => _setScreen(Screen.menu)),
      Screen.settings => SettingsScreen(
          volume: _sound.volume,
          muted: _sound.muted,
          onVolume: _setVolume,
          onToggleMute: _toggleMute,
          simpleAnimations: Nf.simpleMotion.value,
          onAnimations: _setAnimations,
          qualityPreset: _renderer.qualityPreset,
          onQuality: _setQuality,
          fpsCap: _renderer.fpsCap,
          onFpsCap: _setFpsCap,
          perfOverlay: _showPerf,
          onPerfOverlay: _setPerfOverlay,
          perfRecord: _recordPerf,
          onPerfRecord: _setPerfRecord,
          hasPerfReport: _perf.hasReport,
          onExportPerf: _exportPerf,
          onBack: () => _setScreen(_settingsFrom),
          overlay: _settingsFrom == Screen.pause,
        ),
      Screen.chest when me.chests.isNotEmpty => ChestScreen(
          chest: me.chests.first,
          player: me,
          touch: _touch.enabled,
          onSound: _sound.play,
          onDone: () {
            _input
              ..choose(0)
              // the Space that closed the chest must not also fire the ability
              ..keys.remove(PhysicalKeyboardKey.space);
          },
        ),
      Screen.levelup when me.choices != null => LevelUpScreen(choices: me.choices!, player: me, touch: _touch.enabled, onChoose: _input.choose, note: _coop ? 'The others fight on. Nothing can hurt you for ${choiceTime.round()} seconds while you choose.' : null),
      Screen.pause => PauseScreen(
          player: me,
          live: _coop,
          quitLabel: !_coop ? 'Quit to menu' : (_room is HostRoom ? 'End the run for everyone' : 'Leave the team'),
          onResume: () => _setPaused(false),
          onSettings: () => _openSettings(Screen.pause),
          onExportPerf: _perf.hasReport ? () => unawaited(_exportPerf()) : null,
          onQuit: _room is HostRoom ? _backToLobby : _toMenu,
          corner: _winterToggle(),
        ),
      Screen.over => GameOverScreen(
          state: s,
          playerId: _session.myId,
          names: _renderer.names,
          onLobby: _coop ? _backToLobby : null,
          onRetry: () => _startGame(_lastChar),
          onChange: () {
            _leaveRun();
            _setScreen(Screen.chars);
          },
          onExportPerf: _perf.hasReport ? () => unawaited(_exportPerf()) : null,
          onMenu: _toMenu,
        ),
      _ => null,
    };
    return Scaffold(
      body: Focus(
        focusNode: _focus,
        autofocus: true,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // every screen outside a run stands before the scene at the fire
            if (!_realRun)
              Vigil(winter: _renderer.winter, paused: _reading)
            else
              GameView(session: _session, onPointerDown: _onPointerDown, perf: _perf, frozen: _screen != null && (!_coop || _screen == Screen.over)),
            if (_coop)
              ValueListenableBuilder(
                valueListenable: _trouble,
                builder: (context, trouble, _) => trouble != null ? _StallNotice(trouble) : const SizedBox.shrink(),
              ),
            if (_touch.active && _realRun)
              ValueListenableBuilder(
                valueListenable: _cooldowns,
                builder: (context, cd, _) => TouchControls(
                  state: _touch,
                  abilityColor: characterDefs[me.charId]!.accent,
                  abilityCd: cd.$1,
                  dashCd: cd.$2,
                  onPause: () => _setPaused(true),
                ),
              ),
            // screens are lit out of the dark and put out when they leave (see Emerge)
            Listener(
              onPointerDown: _onPointerDown,
              child: AnimatedSwitcher(
                duration: Nf.still(context) ? Duration.zero : (Nf.simple(context) ? const Duration(milliseconds: 150) : Nf.emerge),
                reverseDuration: Nf.still(context) ? Duration.zero : (Nf.simple(context) ? const Duration(milliseconds: 130) : Nf.douse),
                layoutBuilder: (current, previous) => Stack(fit: StackFit.expand, children: [...previous, ?current]),
                // chests and level-ups (keyed by what they show) have their own reveal
                transitionBuilder: (child, animation) => Emerge(animation: animation, fadeIn: _veilFalls, kindle: child.key is! ObjectKey, child: child),
                // a chained one is a new screen: its reveal plays again
                child: overlay == null ? null : KeyedSubtree(key: _screen == Screen.levelup || _screen == Screen.chest ? ObjectKey(_shownDecision) : ValueKey(_screen), child: overlay),
              ),
            ),
            if (isTouchPlatform && MediaQuery.sizeOf(context).height > MediaQuery.sizeOf(context).width) const RotateHint(),
            if (_showPerf)
              Positioned(
                left: 12,
                top: 76,
                child: PerfOverlay(
                  recorder: _perf,
                  onToggleRecord: _toggleRecordPerf,
                  onExport: _exportPerf,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Co-op: why the run stands still.
class _StallNotice extends StatelessWidget {
  final String text;
  const _StallNotice(this.text);

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: Align(
          alignment: const Alignment(0, -0.35),
          child: Panel(
            padding: const EdgeInsets.symmetric(horizontal: Nf.s5, vertical: Nf.s3),
            child: Text(text, style: Nf.display(size: 20, color: Nf.emberHot)),
          ),
        ),
      );
}
