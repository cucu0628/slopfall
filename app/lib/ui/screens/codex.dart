// Codex screen: a bestiary laid out like a book. Chapter tabs on top, the
// entry index on the left page, the selected enemy on the right page. On
// narrow screens the index becomes a strip above the page.

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nightfall_sim/nightfall_sim.dart';

import '../../render/canvas2d.dart';
import '../../render/entities/enemies.dart';
import '../canvas_view.dart';
import '../codex_entries.dart';
import '../icon_glyph.dart';
import '../theme.dart';

const Map<String, String> _summonedBy = {'slimelet': 'Slime', 'egg': 'Brood Mother', 'skeleton': 'Necro Lord'};

enum _Kind { enemy, hero, weapon }

class _Chapter {
  final String title;
  final _Kind kind;
  final List<InlineSpan> note;
  final List<String> ids; // entry keys, see [_key]
  _Chapter(this.title, this.note, List<String> raw, [this.kind = _Kind.enemy]) : ids = [for (final id in raw) _key(kind, id)];
}

/// Enemies, heroes and weapons share one book, so entry keys carry their kind.
String _key(_Kind k, String id) => '${k.name}:$id';
_Kind _kindOf(String key) => _Kind.values.byName(key.substring(0, key.indexOf(':')));
String _idOf(String key) => key.substring(key.indexOf(':') + 1);

String _nameOf(String key) {
  final id = _idOf(key);
  return switch (_kindOf(key)) {
    _Kind.enemy => enemyDefs[id]!.name,
    _Kind.hero => characterDefs[id]!.name,
    _Kind.weapon => weaponDefs[id]!.name,
  };
}

Color _colorOf(String key) {
  final id = _idOf(key);
  return cssColor(switch (_kindOf(key)) {
    _Kind.enemy => enemyDefs[id]!.color,
    _Kind.hero => characterDefs[id]!.accent,
    _Kind.weapon => weaponDefs[id]!.color,
  });
}

TextSpan _b(String s) => TextSpan(text: s, style: const TextStyle(fontWeight: FontWeight.w700));

final List<_Chapter> _chapters = [
  _Chapter(
    'Creatures',
    [
      const TextSpan(text: 'Base stats at wave 1; every wave makes them tougher. A gold ring marks an '),
      _b('elite'),
      const TextSpan(text: ': 6× HP, 1.5× damage and lots of XP.'),
    ],
    [...waveEnemyIds]..sort((a, b) => enemyDefs[a]!.unlock.compareTo(enemyDefs[b]!.unlock)),
  ),
  _Chapter(
    'Summoned',
    const [TextSpan(text: 'Never spawned by the night itself, only brought forth by other enemies.')],
    [for (final d in enemyDefs.values) if (!d.boss && d.unlock == 0) d.id],
  ),
  _Chapter(
    'Bosses',
    [
      const TextSpan(text: 'One arrives every $bossEvery waves, two at once from wave 20. Below 50% HP they become '),
      _b('enraged'),
      const TextSpan(text: '.'),
    ],
    bossOrder,
  ),
  _Chapter(
    'Secrets',
    [
      TextSpan(
          text: 'Rare guests. From wave $secretFirstWave each boss wave has a ${roundInt(secretChance * 100)}% chance to bring one '
              'instead of the boss, at most once per run.'),
    ],
    [for (final d in enemyDefs.values) if (d.boss && !bossOrder.contains(d.id)) d.id],
  ),
  _Chapter(
    'Heroes',
    [
      const TextSpan(text: 'Every hero has one '),
      _b('ability'),
      const TextSpan(text: '. Level-ups can improve it up to level $abilityMaxLevel; abilities also grow with the waves so they never fall behind.'),
    ],
    characterIds,
    _Kind.hero,
  ),
  _Chapter(
    'Arsenal',
    [
      const TextSpan(text: 'Weapons level up to $maxWeaponLevel. A max level weapon whose '),
      _b('evolution perk'),
      const TextSpan(text: ' you own evolves from the next chest.'),
    ],
    [...weaponIds, ...uniqueWeaponIds],
    _Kind.weapon,
  ),
];

/// Every entry in book order, for numbering and paging.
final List<String> _order = [for (final c in _chapters) ...c.ids];

String _tagFor(String key) {
  final id = _idOf(key);
  switch (_kindOf(key)) {
    case _Kind.hero:
      return 'Hero · ${characterDefs[id]!.title}';
    case _Kind.weapon:
      return weaponDefs[id]!.unique ? "Unique · Goldfang's treasure" : 'Weapon';
    case _Kind.enemy:
      final d = enemyDefs[id]!;
      if (d.boss && !bossOrder.contains(d.id)) return 'Secret boss · rare, from wave $secretFirstWave';
      if (d.boss) return 'Boss · wave ${(bossOrder.indexOf(d.id) + 1) * bossEvery}';
      return d.unlock > 0 ? 'From wave ${d.unlock}' : 'Summoned by ${_summonedBy[d.id] ?? 'other enemies'}';
  }
}

String _pad2(int n) => n.toString().padLeft(2, '0');

// ---------------------------------------------------------------- portraits

enum _Book {
  classic, winter;

  Color get accent => this == winter ? const Color(0xff9eeaff) : Nf.gold;
  Color get edge => this == winter ? const Color(0xff457e9c) : Nf.goldLine;
  Color get paper => this == winter ? const Color(0xff102338) : const Color(0xff16142a);
  Color get ink => this == winter ? const Color(0xffd5ecfa) : const Color(0xffdcd5c1);

  // Only render a set on first opening that edition. Switching themes while
  // a previous load finishes cannot overwrite the other set.
  static final _ready = <_Book, Map<String, ui.Image>>{};
  static final _cache = <_Book, Future<Map<String, ui.Image>>>{};
  Map<String, ui.Image>? get images => _ready[this];
  Future<Map<String, ui.Image>> get portraits => _cache.putIfAbsent(this, () async => _ready[this] = await _loadPortraits(this == winter));
}

/// Draws the enemy on a scratch canvas, then crops and fits it into a square portrait.
Future<ui.Image> _renderPortrait(Enemy e, int size, bool winter) async {
  // bosses need room for their reach; regular enemies fit a much smaller scratch
  final w = e.boss ? 420 : 240;
  // Draw small figures near portrait resolution so fine details stay sharp.
  final scale = e.boss ? 1.0 : 4.0;
  final cx = w / (2 * scale), cy = cx;
  if (e.type == 'wyrm') {
    e.ang = 0;
    e.trail = [for (var i = 0; i < 9; i++) ...[cx - i * 22, cy + math.sin(i * 0.8) * 16]];
  }
  final scratch = offscreen(w, w, (g) {
    g.scale(scale, scale);
    drawEnemy(g, e, cx, cy, 0.4, 0, 1, winter: winter);
  });
  // bounding box of everything drawn: scan inwards from each edge and stop at
  // the first visible pixel (one RGBA pixel per word, alpha in the top byte)
  final px = (await scratch.image.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer.asUint32List();
  bool seen(int x, int y) => px[y * w + x] >>> 24 >= 8;
  bool row(int y) {
    for (var x = 0; x < w; x++) {
      if (seen(x, y)) return true;
    }
    return false;
  }

  var y0 = 0, y1 = w - 1;
  while (y0 < w && !row(y0)) {
    y0++;
  }
  if (y0 == w) return offscreen(size, size, (_) {}).image;
  while (!row(y1)) {
    y1--;
  }
  bool col(int x) {
    for (var y = y0; y <= y1; y++) {
      if (seen(x, y)) return true;
    }
    return false;
  }

  var x0 = 0, x1 = w - 1;
  while (!col(x0)) {
    x0++;
  }
  while (!col(x1)) {
    x1--;
  }
  final bw = x1 - x0 + 1, bh = y1 - y0 + 1;
  // small enemies stay smaller so sizes still read relative to each other
  final k = math.min((size * 0.88) / math.max(bw, bh), (size / 160) * 3.2 / scale);
  final out = offscreen(size, size, (g) {
    g.drawImageRegion(scratch, x0, y0, bw, bh, (size - bw * k) / 2, (size - bh * k) / 2, bw * k, bh * k);
  });
  scratch.dispose();
  return out.image;
}

Future<Map<String, ui.Image>> _loadPortraits(bool winter) async {
  // a throwaway game gives real enemy objects for the renderer to draw
  final s = createGame(1, [const PlayerSetup('codex', 'knight')]);
  final out = <String, ui.Image>{};
  for (final key in _order) {
    if (_kindOf(key) != _Kind.enemy) continue;
    final id = _idOf(key);
    out[id] = await _renderPortrait(spawnEnemy(s, id, 0, 0, const EnemyScale(hp: 1, dmg: 1, speed: 1)), 160, winter);
  }
  return out;
}

// --------------------------------------------------------------- the screen

class CodexScreen extends StatefulWidget {
  final VoidCallback onBack;
  final bool winter;
  const CodexScreen({super.key, required this.onBack, this.winter = false});

  @override
  State<CodexScreen> createState() => _CodexScreenState();
}

String _current = _order[0];

class _CodexScreenState extends State<CodexScreen> {
  final FocusNode _focus = FocusNode();
  final ScrollController _pageScroll = ScrollController();
  int _turns = 0;

  int get _chapter => _chapters.indexWhere((c) => c.ids.contains(_current));

  _Book get book => widget.winter ? _Book.winter : _Book.classic;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(CodexScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.winter != widget.winter) _load();
  }

  Future<void> _load() async {
    final edition = book;
    if (edition.images != null) return;
    await edition.portraits;
    if (mounted && book == edition) setState(() {});
  }

  @override
  void dispose() {
    _focus.dispose();
    _pageScroll.dispose();
    super.dispose();
  }

  void _select(String id) {
    setState(() {
      _current = id;
      _turns++;
    });
    if (_pageScroll.hasClients) _pageScroll.jumpTo(0);
  }

  void _turn(int dir) {
    final i = _order.indexOf(_current) + dir;
    if (i >= 0 && i < _order.length) _select(_order[i]);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.arrowDown || k == LogicalKeyboardKey.arrowRight) {
      _turn(1);
    } else if (k == LogicalKeyboardKey.arrowUp || k == LogicalKeyboardKey.arrowLeft) {
      _turn(-1);
    } else if (k == LogicalKeyboardKey.escape) {
      widget.onBack();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    // phones in landscape: the book fills the screen, Back sits in its header
    final compact = Nf.compact(context) && size.width > size.height;
    final narrow = size.width <= 760 && !compact;
    final spreadH = compact
        ? math.max(220.0, size.height - MediaQuery.paddingOf(context).vertical - 124)
        : math.max(380.0, math.min(540.0, size.height - 290));
    final back = NfButton('Back', size: compact ? BtnSize.sm : BtnSize.md, onPressed: widget.onBack);
    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: _onKey,
      child: ScreenLayer(
        children: [
          Container(
            width: math.min(1040, size.width - Nf.s4 * 2),
            padding: EdgeInsets.all(narrow || compact ? Nf.s3 : Nf.s5),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(Nf.rLg),
              border: Border.all(color: book.edge),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: widget.winter
                    ? const [Color(0xff1c4862), Color(0xff0a192d)]
                    : const [Color(0xff1a1731), Color(0xff100e20)],
              ),
              boxShadow: Nf.lite ? null : Nf.shadow2,
            ),
            child: CustomPaint(
              foregroundPainter: _Corners(book),
              child: Column(
                children: [
                  if (compact) ...[
                    Stack(alignment: Alignment.center, children: [
                      _title(compact),
                      Align(alignment: Alignment.centerLeft, child: back),
                    ]),
                    const SizedBox(height: Nf.s2),
                  ] else ...[
                    _title(compact),
                    const SizedBox(height: Nf.s1),
                    Text('Everything that walks the night, and how to fight it', style: Nf.display(size: Nf.fsSm, weight: FontWeight.w400, color: Nf.muted, italic: true)),
                    const SizedBox(height: Nf.s4),
                  ],
                  _tabs(narrow),
                  if (narrow) ...[
                    _strip(),
                    const SizedBox(height: Nf.s2),
                    _pageBox(height: math.max(380.0, size.height - 330)),
                  ] else
                    Container(
                      height: spreadH,
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: book.paper,
                        borderRadius: BorderRadius.circular(Nf.rMd),
                        border: Border.all(color: book.edge),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // separate layers: hovering the index or turning a page
                          // repaints only its own side, not the whole tome
                          SizedBox(width: (size.width * 0.28).clamp(220.0, 300.0), child: RepaintBoundary(child: _index())),
                          Expanded(child: RepaintBoundary(child: _page())),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (!compact) back,
        ],
      ),
    );
  }

  Widget _title(bool compact) {
    if (!widget.winter) return const ScreenTitle('Codex');
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (!compact) const Expanded(child: CustomPaint(size: Size.fromHeight(48), painter: _WinterGrove())),
        Icon(Icons.ac_unit_rounded, color: book.accent, size: 18),
        const SizedBox(width: Nf.s3),
        const ScreenTitle('Codex', color: Color(0xffe6faff), glow: ScreenTitle.blueGlow),
        const SizedBox(width: Nf.s3),
        Icon(Icons.ac_unit_rounded, color: book.accent, size: 18),
        if (!compact) const Expanded(child: CustomPaint(size: Size.fromHeight(48), painter: _WinterGrove(mirror: true))),
      ],
    );
  }

  Widget _tabs(bool narrow) => Wrap(
        alignment: WrapAlignment.center,
        spacing: Nf.s1,
        runSpacing: Nf.s1,
        children: [
          for (var i = 0; i < _chapters.length; i++)
            _Tab(book: book, chapter: _chapters[i], active: i == _chapter, dense: Nf.compact(context), onTap: () => _select(_chapters[i].ids[0])),
        ],
      );

  Widget _portrait(String key, double size) {
    final id = _idOf(key);
    switch (_kindOf(key)) {
      case _Kind.hero:
        return HeroPortrait(id, size: size);
      case _Kind.weapon:
        final w = weaponDefs[id]!;
        return SizedBox(width: size, height: size, child: Center(child: IconGlyph(w.icon, size: size * 0.55, color: cssColor(w.color))));
      case _Kind.enemy:
        final img = book.images?[id];
        if (img == null) return SizedBox(width: size, height: size);
        return RawImage(image: img, width: size, height: size, filterQuality: FilterQuality.medium);
    }
  }

  Widget _index() {
    final ch = _chapters[_chapter];
    return Container(
      decoration: const BoxDecoration(
        border: Border(right: BorderSide(color: Nf.lineFaint)),
        gradient: LinearGradient(begin: Alignment.centerRight, end: Alignment.centerLeft, stops: [0, 0.08], colors: [Color(0x66000000), Color(0x00000000)]),
      ),
      child: ListView(
        padding: const EdgeInsets.symmetric(horizontal: Nf.s2, vertical: Nf.s3),
        children: [
          for (final id in ch.ids) _Entry(id: id, active: id == _current, portrait: _portrait(id, 40), onTap: () => _select(id)),
          const SizedBox(height: Nf.s3),
          Padding(padding: const EdgeInsets.symmetric(horizontal: Nf.s2), child: _note(ch)),
        ],
      ),
    );
  }

  Widget _strip() {
    final ch = _chapters[_chapter];
    return Container(
      height: 72,
      decoration: BoxDecoration(color: book.paper, border: Border.all(color: book.edge), borderRadius: BorderRadius.circular(Nf.rMd)),
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.all(Nf.s1),
        children: [
          for (final id in ch.ids)
            GestureDetector(
              onTap: () => _select(id),
              child: Container(
                width: 60,
                margin: const EdgeInsets.only(right: 2),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(Nf.rSm),
                  color: id == _current ? Nf.mix(_colorOf(id), 0.22) : null,
                  border: id == _current ? Border(bottom: BorderSide(color: _colorOf(id), width: 2)) : null,
                ),
                child: Center(child: _portrait(id, 52)),
              ),
            ),
        ],
      ),
    );
  }

  Widget _note(_Chapter ch) => Text.rich(TextSpan(children: ch.note), style: Nf.ui(size: Nf.fsXs, color: Nf.faint, height: 1.5));

  Widget _pageBox({required double height}) => Container(
        height: height,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: book.paper, borderRadius: BorderRadius.circular(Nf.rMd), border: Border.all(color: book.edge)),
        child: RepaintBoundary(child: _page()),
      );

  Widget _page() {
    final key = _current;
    final c = _colorOf(key);
    final i = _order.indexOf(key);
    final compact = Nf.compact(context);
    final plate = compact ? 96.0 : 132.0;
    final gold = switch (_kindOf(key)) {
      _Kind.enemy => enemyDefs[_idOf(key)]!.boss,
      _Kind.weapon => weaponDefs[_idOf(key)]!.unique,
      _Kind.hero => false,
    };
    final page = Column(
      children: [
        Expanded(
          child: ListView(
            controller: _pageScroll,
            padding: EdgeInsets.all(compact ? Nf.s3 : Nf.s5),
            children: [
              Wrap(
                spacing: Nf.s4,
                runSpacing: Nf.s3,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    width: plate,
                    height: plate,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(Nf.rMd),
                      border: Border.all(color: gold ? book.edge : Nf.line),
                      gradient: RadialGradient(colors: [Nf.mix(c, 0.18), const Color(0x00000000)]),
                    ),
                    child: Center(child: _portrait(key, plate - 12)),
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('No. ${_pad2(i + 1)} · ${_tagFor(key)}', style: Nf.ui(size: Nf.fsXs, color: Nf.faint, weight: FontWeight.w600)),
                        const SizedBox(height: Nf.s1),
                        Text(_nameOf(key), style: Nf.display(size: Nf.fsXl + 4, color: Color.lerp(c, Colors.white, 0.45)!)),
                        const SizedBox(height: Nf.s2),
                        Wrap(spacing: Nf.s1, runSpacing: Nf.s1, children: [for (final t in _traits(key)) _Chip(t, c)]),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Nf.s3),
              Row(children: [
                Expanded(child: Divider(color: book.edge)),
                Padding(padding: const EdgeInsets.symmetric(horizontal: Nf.s2), child: widget.winter ? Icon(Icons.ac_unit_rounded, size: 14, color: book.accent) : Text('◆', style: Nf.ui(size: 10, color: book.accent))),
                Expanded(child: Divider(color: book.edge)),
              ]),
              const SizedBox(height: Nf.s3),
              ...switch (_kindOf(key)) {
                _Kind.enemy => _enemyBody(_idOf(key), c),
                _Kind.hero => _heroBody(_idOf(key), c),
                _Kind.weapon => _weaponBody(_idOf(key), c),
              },
              if (MediaQuery.sizeOf(context).width <= 760) ...[const SizedBox(height: Nf.s4), _note(_chapters[_chapter])],
            ],
          ),
        ),
        Container(
          decoration: const BoxDecoration(border: Border(top: BorderSide(color: Nf.lineFaint))),
          padding: const EdgeInsets.symmetric(horizontal: Nf.s3, vertical: Nf.s1),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _TurnButton(book, '‹', i > 0 ? () => _turn(-1) : null),
              Text('${i + 1} / ${_order.length}', style: Nf.ui(size: Nf.fsSm, color: Nf.muted)),
              _TurnButton(book, '›', i < _order.length - 1 ? () => _turn(1) : null),
            ],
          ),
        ),
      ],
    );
    // The page-turn animation replays on every selection. The page itself is
    // its own layer, so each animation frame only moves and fades a picture
    // that is already recorded instead of laying out and painting it again.
    return TweenAnimationBuilder<double>(
      key: ValueKey(_turns),
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 260),
      curve: Nf.ease,
      builder: (context, k, child) => Opacity(opacity: 0.4 + 0.6 * k, child: Transform.translate(offset: Offset(12 * (1 - k), 0), child: child)),
      child: RepaintBoundary(child: page),
    );
  }

  List<String> _traits(String key) {
    final id = _idOf(key);
    return switch (_kindOf(key)) {
      _Kind.enemy => codexEntries[id]?.traits ?? const [],
      _Kind.hero => [characterDefs[id]!.ability.name, 'Cooldown ${jsNum(characterDefs[id]!.ability.cd)}s'],
      _Kind.weapon => [for (final e in weaponDefs[id]!.evos) e.name],
    };
  }

  Widget _prose(String text) => Text(text, style: Nf.display(size: Nf.fsMd, weight: FontWeight.w400, color: book.ink).copyWith(height: 1.55));

  /// A tinted box with a label, for tips, abilities and evolutions.
  Widget _callout(String label, Color c, List<Widget> body) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(Nf.s3),
        decoration: BoxDecoration(
          color: Nf.mix(c, 0.07),
          borderRadius: BorderRadius.circular(Nf.rMd),
          border: Border(left: BorderSide(color: c, width: 2)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          NfLabel(label, color: c),
          const SizedBox(height: Nf.s1),
          ...body,
        ]),
      );

  /// A link to another entry (a hero's weapon, a weapon's heroes).
  Widget _link(String key, String caption) {
    final c = _colorOf(key);
    return GestureDetector(
      onTap: () => _select(key),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Container(
          margin: const EdgeInsets.only(top: Nf.s1),
          padding: const EdgeInsets.symmetric(horizontal: Nf.s2, vertical: Nf.s1),
          decoration: BoxDecoration(color: Nf.well, borderRadius: BorderRadius.circular(Nf.rSm), border: Border.all(color: Nf.mix(c, 0.35))),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            _portrait(key, 32),
            const SizedBox(width: Nf.s2),
            Flexible(
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(text: _nameOf(key), style: TextStyle(color: Color.lerp(c, Colors.white, 0.4), fontWeight: FontWeight.w700)),
                  TextSpan(text: caption.isEmpty ? '' : '  $caption', style: const TextStyle(color: Nf.muted)),
                ]),
                style: Nf.ui(size: Nf.fsSm),
              ),
            ),
            const SizedBox(width: Nf.s2),
            Text('›', style: Nf.ui(size: Nf.fsLg, color: book.accent)),
          ]),
        ),
      ),
    );
  }

  List<Widget> _enemyBody(String id, Color c) {
    final d = enemyDefs[id]!;
    final entry = codexEntries[id];
    final peers = [for (final k in _chapters[_chapter].ids) enemyDefs[_idOf(k)]!];
    double max(double Function(EnemyDef e) f) => peers.map(f).reduce(math.max);
    return [
      _StatRow('Health', d.hp, max((e) => e.hp), c),
      _StatRow('Damage', d.dmg, max((e) => e.dmg), c),
      _StatRow('Speed', d.speed, max((e) => e.speed), c),
      _StatRow('XP', d.xp, max((e) => e.xp), c),
      const SizedBox(height: Nf.s4),
      const NfLabel('Behaviour'),
      const SizedBox(height: Nf.s2),
      _prose(entry?.text ?? ''),
      if (entry != null && entry.tip.isNotEmpty) ...[
        const SizedBox(height: Nf.s4),
        _callout('How to survive', book.accent, [Text(entry.tip, style: Nf.ui(size: Nf.fsSm, height: 1.5))]),
      ],
    ];
  }

  List<Widget> _heroBody(String id, Color c) {
    final d = characterDefs[id]!;
    final heroes = characterDefs.values;
    double max(double Function(CharacterDef h) f) => heroes.map(f).reduce(math.max);
    final line = Nf.ui(size: Nf.fsSm, height: 1.5);
    return [
      _StatRow('Health', d.hp, max((h) => h.hp), c),
      _StatRow('Speed', d.speed, max((h) => h.speed), c),
      const SizedBox(height: Nf.s4),
      const NfLabel('Passive'),
      const SizedBox(height: Nf.s2),
      _prose(d.passive),
      const SizedBox(height: Nf.s4),
      _callout('Ability · ${d.ability.name}', c, [
        Text(d.ability.desc, style: line),
        const SizedBox(height: Nf.s2),
        Text.rich(
          TextSpan(children: [
            TextSpan(text: 'Cooldown ', style: line.copyWith(color: Nf.muted)),
            TextSpan(text: '${jsNum(d.ability.cd)}s', style: const TextStyle(fontWeight: FontWeight.w700)),
            TextSpan(text: '    Each upgrade (up to level $abilityMaxLevel)  ', style: line.copyWith(color: Nf.muted)),
            TextSpan(text: d.ability.upgrade),
          ]),
          style: line,
        ),
      ]),
      const SizedBox(height: Nf.s4),
      const NfLabel('Starting weapon'),
      _link(_key(_Kind.weapon, d.weapon), weaponDefs[d.weapon]!.desc),
    ];
  }

  List<Widget> _weaponBody(String id, Color c) {
    final w = weaponDefs[id]!;
    final all = weaponDefs.values;
    double max(double Function(WeaponDef w) f) => all.map(f).reduce(math.max);
    double rate(WeaponDef w) => 1 / (w.id == 'turret' ? turretShotInterval : w.base['cd']!);
    final amount = w.base['amount']!;
    final users = [for (final h in characterDefs.values) if (h.weapon == id) h.id];
    final line = Nf.ui(size: Nf.fsSm, height: 1.5);
    return [
      _StatRow('Damage', w.base['dmg']!, max((w) => w.base['dmg']!), c),
      _StatRow('Rate', rate(w), max(rate), c, '${(rate(w) * 10).round() / 10}/s'),
      if (amount > 0) _StatRow('Count', amount, max((w) => w.base['amount']!), c),
      const SizedBox(height: Nf.s4),
      const NfLabel('How it works'),
      const SizedBox(height: Nf.s2),
      _prose(w.desc),
      for (final e in w.evos) ...[
        const SizedBox(height: Nf.s3),
        _callout('Evolution · ${e.name}', book.accent, [
          Text(e.desc, style: line),
          const SizedBox(height: Nf.s1),
          Text.rich(
            TextSpan(children: [
              TextSpan(text: 'Needs ', style: line.copyWith(color: Nf.muted)),
              TextSpan(text: 'level $maxWeaponLevel', style: const TextStyle(fontWeight: FontWeight.w700)),
              TextSpan(text: ' + the ', style: line.copyWith(color: Nf.muted)),
              TextSpan(text: perkDefs[e.perk]!.name, style: TextStyle(color: cssColor(perkDefs[e.perk]!.color), fontWeight: FontWeight.w700)),
              TextSpan(text: ' perk, then a chest', style: line.copyWith(color: Nf.muted)),
            ]),
            style: line,
          ),
        ]),
      ],
      if (users.isNotEmpty) ...[
        const SizedBox(height: Nf.s4),
        const NfLabel('Starting weapon of'),
        for (final h in users) _link(_key(_Kind.hero, h), characterDefs[h]!.title),
      ],
    ];
  }
}

class _Chip extends StatelessWidget {
  final String text;
  final Color c;
  const _Chip(this.text, this.c);

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: Nf.s2, vertical: 2),
        decoration: BoxDecoration(
          color: Nf.mix(c, 0.12),
          border: Border.all(color: Nf.mix(c, 0.35)),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(text.toUpperCase(), style: Nf.ui(size: 10, weight: FontWeight.w700, spacing: 1, color: const Color(0xffdcd5c1))),
      );
}

class _StatRow extends StatelessWidget {
  final String label;
  final double v, max;
  final Color c;
  final String? text; // shown instead of the raw value
  const _StatRow(this.label, this.v, this.max, this.c, [this.text]);

  @override
  Widget build(BuildContext context) {
    final w = max > 0 ? math.max(4, (v / max * 100).round()) / 100 : 0.0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(children: [
        SizedBox(width: 64, child: NfLabel(label)),
        Expanded(
          child: Container(
            height: 6,
            alignment: Alignment.centerLeft,
            decoration: BoxDecoration(color: Nf.well, borderRadius: BorderRadius.circular(3)),
            child: FractionallySizedBox(
              widthFactor: w,
              child: Container(decoration: BoxDecoration(gradient: LinearGradient(colors: [Nf.mix(c, 0.5), c]), borderRadius: BorderRadius.circular(3))),
            ),
          ),
        ),
        SizedBox(
          width: 56,
          child: Text(text ?? jsNum(v),
              textAlign: TextAlign.right,
              style: Nf.ui(size: Nf.fsSm, weight: FontWeight.w700).copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
        ),
      ]),
    );
  }
}

class _Tab extends StatefulWidget {
  final _Book book;
  final _Chapter chapter;
  final bool active;
  /// Short landscape screens: no entry count and less padding, so all tabs fit one row.
  final bool dense;
  final VoidCallback onTap;
  const _Tab({required this.book, required this.chapter, required this.active, required this.onTap, this.dense = false});

  @override
  State<_Tab> createState() => _TabState();
}

class _TabState extends State<_Tab> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final a = widget.active;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          height: widget.dense ? 30 : 36,
          padding: EdgeInsets.symmetric(horizontal: widget.dense ? Nf.s3 : Nf.s4),
          decoration: BoxDecoration(
            color: a ? widget.book.paper : const Color.fromRGBO(255, 255, 255, 0.025),
            border: Border(
              top: BorderSide(color: a ? widget.book.edge : Nf.line),
              left: BorderSide(color: a ? widget.book.edge : Nf.line),
              right: BorderSide(color: a ? widget.book.edge : Nf.line),
            ),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(Nf.rMd)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            NfLabel(widget.chapter.title, color: a ? widget.book.accent : (_hover ? Nf.text : Nf.muted)),
            if (!widget.dense) ...[
              const SizedBox(width: Nf.s2),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: a ? widget.book.accent.withValues(alpha: 0.16) : Nf.well,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text('${widget.chapter.ids.length}', style: Nf.ui(size: Nf.fsXs, weight: FontWeight.w700, color: a ? widget.book.accent : Nf.muted)),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}

class _Entry extends StatefulWidget {
  final String id;
  final bool active;
  final Widget portrait;
  final VoidCallback onTap;
  const _Entry({required this.id, required this.active, required this.portrait, required this.onTap});

  @override
  State<_Entry> createState() => _EntryState();
}

class _EntryState extends State<_Entry> {
  bool _hover = false;

  @override
  void initState() {
    super.initState();
    if (widget.active) WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
  }

  @override
  void didUpdateWidget(_Entry old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
  }

  void _reveal() {
    if (mounted) Scrollable.ensureVisible(context, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
    if (mounted) Scrollable.ensureVisible(context, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart);
  }

  @override
  Widget build(BuildContext context) {
    final c = _colorOf(widget.id);
    final a = widget.active;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          margin: const EdgeInsets.only(bottom: 2),
          padding: const EdgeInsets.symmetric(horizontal: Nf.s2, vertical: Nf.s1),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(Nf.rSm),
            color: !a && _hover ? const Color.fromRGBO(255, 255, 255, 0.045) : null,
            gradient: a ? LinearGradient(colors: [Nf.mix(c, 0.22), c.withValues(alpha: 0)]) : null,
            border: a ? Border(left: BorderSide(color: c, width: 2)) : null,
          ),
          child: Row(children: [
            widget.portrait,
            const SizedBox(width: Nf.s2),
            SizedBox(width: 22, child: Text(_pad2(_order.indexOf(widget.id) + 1), style: Nf.ui(size: Nf.fsXs, color: Nf.faint))),
            const SizedBox(width: Nf.s2),
            Expanded(
              child: Text(
                _nameOf(widget.id),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Nf.display(
                  size: Nf.fsMd,
                  weight: a ? FontWeight.w700 : FontWeight.w400,
                  color: a ? Color.lerp(c, Colors.white, 0.45)! : const Color(0xffdcd5c1),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _TurnButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final _Book book;
  const _TurnButton(this.book, this.label, this.onTap);

  @override
  Widget build(BuildContext context) => MouseRegion(
        cursor: onTap != null ? SystemMouseCursors.click : SystemMouseCursors.basic,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            width: 40,
            height: 32,
            alignment: Alignment.center,
            child: Text(label, style: Nf.ui(size: 24, color: onTap != null ? book.accent : Nf.faint)),
          ),
        ),
      );
}

/// Snow-covered pines flanking the title. Painted once with the cover.
class _WinterGrove extends CustomPainter {
  final bool mirror;
  const _WinterGrove({this.mirror = false});

  @override
  void paint(Canvas c, Size s) {
    if (s.width < 48) return;
    c.save();
    if (mirror) {
      c.translate(s.width, 0);
      c.scale(-1, 1);
    }
    final paint = Paint()..color = const Color(0x99d2f3ff);
    for (var i = 0; i < s.width / 9; i++) {
      c.drawCircle(Offset(4 + i * 41 % (s.width - 8), 4 + i * 17 % 36), i.isEven ? 1 : 0.6, paint);
    }
    for (final (x, h) in [(0.23, 24.0), (0.66, 29.0), (0.41, 42.0)]) {
      final center = s.width * x;
      for (var tier = 2; tier >= 0; tier--) {
        final y = s.height - h + h * tier * 0.25;
        final r = h * (0.17 + tier * 0.055);
        void branch(double scale, Color color) {
          c.drawPath(Path()
            ..moveTo(center, y)
            ..lineTo(center - r * scale, y + h * 0.46 * scale)
            ..quadraticBezierTo(center, y + h * 0.36 * scale, center + r * scale, y + h * 0.46 * scale)
            ..close(), paint..color = color);
        }
        branch(1, const Color(0xff102c40));
        branch(0.75, const Color(0xff96cfe2));
      }
    }
    c.restore();
  }

  @override
  bool shouldRepaint(_WinterGrove old) => mirror != old.mirror;
}

/// Corner flourishes on the tome cover.
class _Corners extends CustomPainter {
  final _Book book;
  const _Corners(this.book);

  @override
  void paint(Canvas c, Size s) {
    final line = Paint()
      ..color = book.accent.withValues(alpha: 0.5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final dot = Paint()..color = book.accent.withValues(alpha: 0.6);
    const m = -16.0, l = 22.0;
    for (final (x, y, sx, sy) in [(m, m, 1.0, 1.0), (s.width - m, m, -1.0, 1.0), (m, s.height - m, 1.0, -1.0), (s.width - m, s.height - m, -1.0, -1.0)]) {
      c.drawPath(
          Path()
            ..moveTo(x, y + sy * l)
            ..lineTo(x, y)
            ..lineTo(x + sx * l, y),
          line);
      final dx = x + sx * 6, dy = y + sy * 6;
      c.drawPath(
          Path()
            ..moveTo(dx, dy - 3)
            ..lineTo(dx + 3, dy)
            ..lineTo(dx, dy + 3)
            ..lineTo(dx - 3, dy)
            ..close(),
          dot);
    }
  }

  @override
  bool shouldRepaint(_Corners old) => old.book != book;
}

/// Pixels of a rendered portrait, for tests.
Future<Uint8List?> codexPortraitBytes(String id, {bool winter = false}) async {
  final m = await (winter ? _Book.winter : _Book.classic).portraits;
  final b = await m[id]?.toByteData(format: ui.ImageByteFormat.png);
  return b?.buffer.asUint8List();
}
