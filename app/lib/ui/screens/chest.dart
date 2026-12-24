// The chest screen: a chest bursts open and a slot machine deals out what was
// inside, one reel per thing. Any key or tap skips to the result.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nightfall_sim/nightfall_sim.dart';

import '../../render/canvas2d.dart' show cssColor;
import '../theme.dart';
import 'chest_scene.dart';

/// What a reel shows: the symbol, and the words under it once it has stopped.
class LootView {
  final String icon, color, name, step, desc;
  const LootView(this.icon, this.color, this.name, this.step, this.desc);

  factory LootView.of(UpgradeOption o, String charId) {
    final from = o.level - lootSteps(o);
    final step = 'Level $from → ${o.level}';
    switch (o.kind) {
      case 'weapon':
        final d = weaponDefs[o.id]!;
        return LootView(d.icon, d.color, d.name, from < 1 ? 'New weapon' : step, levelsDesc(d, from, o.level));
      case 'perk':
        final d = perkDefs[o.id]!;
        return LootView(d.icon, d.color, d.name, from < 1 ? 'New perk' : step, d.desc(rarities[o.rarity].mul));
      case 'ability':
        final c = characterDefs[charId]!;
        return LootView('★', c.accent, c.ability.name, step, c.ability.upgrade);
      case 'evo':
        final d = weaponDefs[o.id]!;
        return LootView(d.icon, rarities.last.color, 'Evolution', d.name, 'Choose its new form next');
      default:
        final d = bonusDefs[o.id]!, n = lootSteps(o);
        return LootView(d.icon, d.color, d.name, n == 1 ? 'Bonus' : 'Bonus ×$n', d.desc);
    }
  }
}

class ChestScreen extends StatefulWidget {
  final ChestOpening chest;
  final Player player;
  final bool touch;
  final void Function(String sound) onSound;
  final VoidCallback onDone;
  const ChestScreen({super.key, required this.chest, required this.player, required this.touch, required this.onSound, required this.onDone});

  @override
  State<ChestScreen> createState() => _ChestScreenState();
}

class _ChestScreenState extends State<ChestScreen> with SingleTickerProviderStateMixin {
  // a player mashing keys in a fight must not lose the whole show at once
  static const _deaf = 0.35;

  late final AnimationController _clock = AnimationController(vsync: this)..addListener(_onTick);
  late final List<LootView> _views = [for (final o in widget.chest.loot) LootView.of(o, widget.player.charId)];
  late final int _seed = Object.hashAll([widget.player.kills, widget.player.level, widget.chest.tier]) & 0x7fffffff;
  ChestTimeline? _time;
  bool _simple = false, _closed = false;
  double _heard = 0; // sounds up to this moment have been played
  double _lastTick = 0;
  int _shown = 0; // reels that have stopped
  bool _landed = false; // the name waits for the chest to fall past it

  double get _t => _clock.value * _time!.end;
  bool get _ready => _clock.isCompleted;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_time != null) return;
    _simple = Nf.simple(context);
    final time = _time = ChestTimeline(widget.chest.loot, simple: _simple);
    _clock.duration = Duration(microseconds: (time.end * 1e6).round());
    if (Nf.still(context)) {
      _shown = _views.length;
      _landed = true;
      _heard = time.end;
      _clock.value = 1;
    } else {
      _clock.forward();
    }
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _clock.dispose();
    super.dispose();
  }

  void _onTick() {
    final time = _time!, t = _t, was = _heard;
    if (t > was) {
      _heard = t;
      _sounds(time, was, t);
    }
    final shown = time.stops.where((s) => t >= s).length;
    final landed = t >= time.land;
    if (shown != _shown || landed != _landed || _clock.isCompleted) {
      setState(() {
        _shown = shown;
        _landed = landed;
      });
    }
  }

  void _sounds(ChestTimeline time, double from, double to) {
    bool passed(double at) => at > from && at <= to;
    final play = widget.onSound;
    if (passed(time.land)) play('chestland');
    if (!_simple) {
      for (var i = 0; i < 3; i++) {
        if (passed(time.land + 0.14 + (time.burst - time.land - 0.14) * i / 3)) play('chestrattle');
      }
    }
    if (passed(time.burst)) play('chestopen');
    if (passed(time.pull)) play('lever');
    var best = -1;
    for (final (i, at) in time.stops.indexed) {
      // a skip stops them all at once: only the best one is heard
      if (passed(at) && widget.chest.loot[i].rarity > best) best = widget.chest.loot[i].rarity;
    }
    if (best >= 0) {
      play('reel');
      if (best > 0) play(best == rarities.length - 1 ? 'jackpot' : 'reelrare');
    }
    // the next reel to stop clicks from face to face
    final next = time.stops.indexWhere((s) => s > to);
    if (next >= 0 && to > time.spin && to - _lastTick > 0.055 && time.travel(next, from).floor() != time.travel(next, to).floor()) {
      _lastTick = to;
      play('tick');
    }
  }

  void _skip() {
    final time = _time!;
    if (_ready || _t < (_simple ? 0.1 : _deaf) || _t >= time.skipTo) return;
    _clock.forward(from: time.skipTo / time.end);
  }

  void _collect() {
    if (!_ready || _closed) return;
    _closed = true;
    widget.onSound('select');
    widget.onDone();
  }

  static final _keys = {
    PhysicalKeyboardKey.space, PhysicalKeyboardKey.enter, PhysicalKeyboardKey.numpadEnter, PhysicalKeyboardKey.escape, PhysicalKeyboardKey.digit1, //
  };

  bool _onKey(KeyEvent e) {
    if (e is KeyUpEvent || !_keys.contains(e.physicalKey) || _closed) return false;
    // a held key repeats: it does nothing, but must not reach the button either
    if (e is KeyDownEvent) _ready ? _collect() : _skip();
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final tier = chestTiers[widget.chest.tier], loot = widget.chest.loot;
    final more = widget.player.chests.length - 1;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _skip,
      // the beams reach past a notch, but not over the window's title bar
      child: Container(
        clipBehavior: Clip.hardEdge,
        decoration: const BoxDecoration(gradient: Nf.veil),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, c) {
              final at = ChestLayout(c.biggest, loot.length);
              final small = at.small;
              return Stack(
                fit: StackFit.expand,
                children: [
                  RepaintBoundary(
                    child: CustomPaint(
                      painter: ChestScene(
                        clock: _clock,
                        time: _time!,
                        at: at,
                        tier: widget.chest.tier,
                        loot: loot,
                        faces: [for (final v in _views) (v.icon, v.color)],
                        seed: _seed,
                        simple: _simple,
                      ),
                    ),
                  ),
                  Positioned(
                    top: at.top,
                    left: Nf.s4,
                    right: Nf.s4,
                    child: AnimatedOpacity(
                      opacity: _landed ? 1 : 0,
                      duration: Nf.still(context) ? Duration.zero : Nf.fast,
                      child: Text(
                        tier.name,
                        textAlign: TextAlign.center,
                        style: Nf.display(size: small ? Nf.fsTitleCompact : Nf.fsTitle(c.maxWidth), color: cssColor(tier.color)).copyWith(
                          height: 1.05,
                          shadows: const [Shadow(color: Color(0xff0b0910), offset: Offset(0, 3))],
                        ),
                      ),
                    ),
                  ),
                  for (final (i, v) in _views.indexed)
                    Positioned.fromRect(
                      rect: at.captions[i],
                      child: _Caption(view: v, rarity: loot[i].rarity, shown: i < _shown, small: small),
                    ),
                  Positioned(
                    top: at.buttonY,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: _ready
                          ? NfButton(
                              more > 0
                                  ? 'Next chest'
                                  : loot.last.kind == 'evo'
                                  ? 'Choose evolution'
                                  : 'Collect',
                              kind: BtnKind.primary,
                              size: small ? BtnSize.sm : BtnSize.md,
                              minWidth: small ? 150 : 200,
                              onPressed: _collect,
                            )
                          : Padding(
                              padding: const EdgeInsets.only(top: Nf.s2),
                              child: widget.touch
                                  ? Text('Tap to skip', style: Nf.ui(color: Nf.muted))
                                  : Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [const Kbd('Space'), const SizedBox(width: 6), Text('to skip', style: Nf.ui(color: Nf.muted))],
                                    ),
                            ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// The words under a reel; they come up when it stops.
class _Caption extends StatelessWidget {
  final LootView view;
  final int rarity;
  final bool shown, small;
  const _Caption({required this.view, required this.rarity, required this.shown, required this.small});

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
    opacity: shown ? 1 : 0,
    duration: Nf.still(context) ? Duration.zero : Nf.fast,
    child: Column(
      children: [
        SizedBox(height: small ? 3 : Nf.s1),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(view.name, maxLines: 1, style: Nf.display(size: small ? 17 : 22).copyWith(height: 1.1)),
        ),
        Text(
          view.step,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Nf.ui(size: small ? Nf.fsXs : Nf.fsSm, weight: FontWeight.w600, height: 1.25, color: cssColor(rarities[rarity].color)),
        ),
        SizedBox(height: small ? 1 : 3),
        Expanded(
          child: Text(
            view.desc,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: Nf.ui(size: small ? Nf.fsXs : Nf.fsSm, height: small ? 1.15 : 1.25),
          ),
        ),
      ],
    ),
  );
}
