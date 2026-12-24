// Codex screen: chapters across the top, the chapter's entries as a board of
// small figures, and the chosen one standing in a chapel window beside its
// text. Drawn in the title scene's ink style, over the same scene.
//
// A page at rest schedules no frames: figures are images recorded once (see
// codex_figure.dart), and choosing an entry only relights the right side.

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nightfall_sim/nightfall_sim.dart';

import '../../render/canvas2d.dart';
import '../codex_entries.dart';
import '../codex_figure.dart';
import '../theme.dart';

const Map<String, String> _summonedBy = {'slimelet': 'Slime', 'egg': 'Brood Mother', 'skeleton': 'Necro Lord', 'phylactery': 'Necro Lord', 'eyelet': 'Void Eye'};

class _Chapter {
  final String title;
  final CodexKind kind;
  final List<InlineSpan> note;
  final List<String> ids; // entry keys, see [_key]
  _Chapter(this.title, this.note, List<String> raw, [this.kind = CodexKind.enemy]) : ids = [for (final id in raw) _key(kind, id)];
}

/// Enemies, heroes and weapons share one book, so entry keys carry their kind.
String _key(CodexKind k, String id) => '${k.name}:$id';
CodexKind _kindOf(String key) => CodexKind.values.byName(key.substring(0, key.indexOf(':')));
String _idOf(String key) => key.substring(key.indexOf(':') + 1);

String _nameOf(String key) {
  final id = _idOf(key);
  return switch (_kindOf(key)) {
    CodexKind.enemy => enemyDefs[id]!.name,
    CodexKind.hero => characterDefs[id]!.name,
    CodexKind.weapon => weaponDefs[id]!.name,
  };
}

Color _colorOf(String key) {
  final id = _idOf(key);
  return cssColor(switch (_kindOf(key)) {
    CodexKind.enemy => enemyDefs[id]!.color,
    CodexKind.hero => characterDefs[id]!.accent,
    CodexKind.weapon => weaponDefs[id]!.color,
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
      TextSpan(text: 'One arrives every $bossEvery waves. Once you have met them all, from wave $pairedBossWave, they come in pairs. Each fights in '),
      _b('three phases'),
      const TextSpan(text: ', and is open to extra damage while it reels.'),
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
    CodexKind.hero,
  ),
  _Chapter(
    'Arsenal',
    [
      const TextSpan(text: 'Weapons level up to $maxWeaponLevel. A max level weapon whose '),
      _b('evolution perk'),
      const TextSpan(text: ' you own evolves from the next chest.'),
    ],
    [...weaponIds, ...coopWeaponIds, ...uniqueWeaponIds],
    CodexKind.weapon,
  ),
];

/// Every entry in book order, for numbering and paging.
final List<String> _order = [for (final c in _chapters) ...c.ids];

String _tagFor(String key) {
  final id = _idOf(key);
  switch (_kindOf(key)) {
    case CodexKind.hero:
      return 'Hero · ${characterDefs[id]!.title}';
    case CodexKind.weapon:
      return weaponDefs[id]!.unique ? "Unique · Goldfang's treasure" : (weaponDefs[id]!.coop ? 'Weapon · only in co-op' : 'Weapon');
    case CodexKind.enemy:
      final d = enemyDefs[id]!;
      if (d.boss && !bossOrder.contains(d.id)) return 'Secret boss · rare, from wave $secretFirstWave';
      if (d.boss) return 'Boss · wave ${(bossOrder.indexOf(d.id) + 1) * bossEvery}';
      return d.unlock > 0 ? 'From wave ${d.unlock}' : 'Summoned by ${_summonedBy[d.id] ?? 'other enemies'}';
  }
}

int _chapterOf(String key) => _chapters.indexWhere((c) => c.ids.contains(key));

String _current = _order[0];

/// The open entry, for tests.
@visibleForTesting
String get codexCurrent => _current;

const _ink = Color(0xff0b0910);

// --------------------------------------------------------------- the screen

class CodexScreen extends StatefulWidget {
  final VoidCallback onBack;
  final bool winter;
  const CodexScreen({super.key, required this.onBack, this.winter = false});

  @override
  State<CodexScreen> createState() => _CodexScreenState();
}

class _CodexScreenState extends State<CodexScreen> {
  final FocusNode _focus = FocusNode();

  /// Entries per row on the board, for the up and down keys (1: a strip).
  int _cols = 3;

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _select(String key) {
    if (key != _current) setState(() => _current = key);
  }

  void _step(int by) {
    final i = _order.indexOf(_current) + by;
    if (i >= 0 && i < _order.length) _select(_order[i]);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    switch (e.logicalKey) {
      case LogicalKeyboardKey.arrowRight:
        _step(1);
      case LogicalKeyboardKey.arrowLeft:
        _step(-1);
      case LogicalKeyboardKey.arrowDown:
        _step(_cols);
      case LogicalKeyboardKey.arrowUp:
        _step(-_cols);
      case LogicalKeyboardKey.escape:
        widget.onBack();
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final compact = Nf.compact(context) && size.width > size.height;
    final narrow = size.width <= 760 && !compact;
    _cols = narrow ? 1 : (compact ? 2 : 3);
    final chapter = _chapters[_chapterOf(_current)];
    final title = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Codex',
          style: Nf.display(size: compact ? 28 : 42, weight: FontWeight.w900).copyWith(height: 1, shadows: const [Shadow(color: _ink, offset: Offset(0, 3))]),
        ),
        if (widget.winter) ...[
          const SizedBox(width: Nf.s2),
          Icon(Icons.ac_unit_rounded, size: compact ? 16 : 22, color: const Color(0xffa5ecff)),
        ],
      ],
    );
    final tabs = [
      for (final c in _chapters)
        MenuEntry(c.title, size: compact ? 17 : 20, primary: c == chapter, onPressed: () => _select(c.ids[0])),
    ];
    final back = NfButton('Back', size: BtnSize.sm, onPressed: widget.onBack);
    // the board keeps its tiles while the entry changes, the page is relit
    final board = _Board(chapter: chapter, current: _current, cols: _cols, compact: compact, winter: widget.winter, onSelect: _select);
    final page = _Page(_current, key: ValueKey(_current), compact: compact, narrow: narrow, winter: widget.winter, onSelect: _select);
    final Widget body;
    if (narrow) {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(height: 92, child: board),
          Expanded(child: page),
        ],
      );
    } else {
      body = Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(width: compact ? 198 : 322, child: RepaintBoundary(child: board)),
          Expanded(child: RepaintBoundary(child: page)),
        ],
      );
    }
    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: _onKey,
      child: ColoredBox(
        color: Nf.scrim,
        child: SafeArea(
          minimum: EdgeInsets.symmetric(horizontal: compact || narrow ? Nf.s3 : Nf.s6, vertical: compact ? Nf.s2 : Nf.s4),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1180, maxHeight: 760),
              child: Column(
                children: [
                  Row(
                    children: [
                      title,
                      if (narrow)
                        const Spacer()
                      else
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: Nf.s3),
                            child: FittedBox(fit: BoxFit.scaleDown, child: Row(spacing: compact ? Nf.s1 : Nf.s3, children: tabs)),
                          ),
                        ),
                      back,
                    ],
                  ),
                  if (narrow) Wrap(children: tabs),
                  SizedBox(height: compact ? Nf.s1 : Nf.s3),
                  Expanded(
                    child: CustomPaint(
                      painter: _Slab(widget.winter),
                      child: Padding(padding: const EdgeInsets.all(5), child: body),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The dark slab everything is laid out on: flat colour, a heavy ink outline
/// and a chipped, lit edge.
class _Slab extends CustomPainter {
  final bool winter;
  const _Slab(this.winter);

  @override
  void paint(Canvas c, Size s) {
    final path = chamferPath((Offset.zero & s).deflate(2), 12);
    c.drawPath(path, Paint()..color = winter ? const Color(0xff142131) : const Color(0xff191622));
    c.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 5
        ..color = _ink,
    );
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2
      ..color = winter ? const Color(0xff6d93b5) : const Color(0xff5d5475);
    final w = s.width;
    for (final (a, b) in [(0.0, 0.31), (0.32, 0.36), (0.375, 0.78), (0.8, 1.0)]) {
      c.drawLine(Offset(18 + (w - 36) * a, 6), Offset(18 + (w - 36) * b, 6), edge);
    }
  }

  @override
  bool shouldRepaint(_Slab old) => old.winter != winter;
}

/// The chapter's entries: a grid of figures, or a strip on narrow screens.
class _Board extends StatelessWidget {
  final _Chapter chapter;
  final String current;
  final int cols;
  final bool compact, winter;
  final ValueChanged<String> onSelect;
  const _Board({required this.chapter, required this.current, required this.cols, required this.compact, required this.winter, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    final w = compact ? 84.0 : (cols == 1 ? 76.0 : 92.0);
    final h = compact ? 66.0 : (cols == 1 ? 76.0 : 96.0);
    const gap = 6.0;
    final tiles = [
      for (final key in chapter.ids)
        _Tile(key, key: ValueKey(key), size: Size(w, h), active: key == current, winter: winter, onTap: () => onSelect(key)),
    ];
    if (cols == 1) {
      return ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.all(Nf.s2),
        itemCount: tiles.length,
        separatorBuilder: (_, _) => const SizedBox(width: gap),
        itemBuilder: (_, i) => tiles[i],
      );
    }
    return SingleChildScrollView(
      // a new chapter starts at its top
      key: ValueKey(chapter.title),
      padding: EdgeInsets.all(compact ? Nf.s2 : Nf.s3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(spacing: gap, runSpacing: gap, children: tiles),
          const SizedBox(height: Nf.s3),
          Text.rich(
            TextSpan(children: chapter.note),
            style: Nf.ui(size: compact ? Nf.fsXs : Nf.fsSm, color: Nf.muted, height: 1.35),
          ),
        ],
      ),
    );
  }
}

/// One entry on the board.
class _Tile extends StatefulWidget {
  final String id;
  final Size size;
  final bool active, winter;
  final VoidCallback onTap;
  const _Tile(this.id, {super.key, required this.size, required this.active, required this.winter, required this.onTap});

  @override
  State<_Tile> createState() => _TileState();
}

class _TileState extends State<_Tile> with TickerProviderStateMixin, IronMotion<_Tile> {
  @override
  void initState() {
    super.initState();
    if (widget.active) _reveal();
  }

  @override
  void didUpdateWidget(_Tile old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) _reveal();
  }

  /// Keeps the chosen tile in sight when the keys move past the edge.
  void _reveal() => WidgetsBinding.instance.addPostFrameCallback((_) {
    for (final policy in [ScrollPositionAlignmentPolicy.keepVisibleAtEnd, ScrollPositionAlignmentPolicy.keepVisibleAtStart]) {
      if (mounted) Scrollable.ensureVisible(context, alignmentPolicy: policy);
    }
  });

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final c = _colorOf(w.id);
    final name = _nameOf(w.id);
    final figure = Size(w.size.width - 14, w.size.height - 28);
    final content = Padding(
      padding: const EdgeInsets.fromLTRB(4, 6, 4, 3),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          CodexFigure(_kindOf(w.id), _idOf(w.id), size: figure, winter: w.winter),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              name,
              style: Nf.display(size: 14, weight: w.active ? FontWeight.w700 : FontWeight.w500, color: w.active ? Nf.text : Nf.muted).copyWith(height: 1.1),
            ),
          ),
        ],
      ),
    );
    return FocusableActionDetector(
      mouseCursor: SystemMouseCursors.click,
      onShowHoverHighlight: hoverChanged,
      onShowFocusHighlight: focusChanged,
      actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => fire(w.onTap))},
      child: Semantics(
        button: true,
        selected: w.active,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => fire(w.onTap),
          child: SizedBox.fromSize(
            size: w.size,
            child: CustomPaint(
              painter: _TilePlate(c, w.active, heat, flare),
              child: content,
            ),
          ),
        ),
      ),
    );
  }
}

class _TilePlate extends CustomPainter {
  final Color c;
  final bool active;
  final Animation<double> heat, flare;
  _TilePlate(this.c, this.active, this.heat, this.flare) : super(repaint: Listenable.merge([heat, flare]));

  @override
  void paint(Canvas canvas, Size s) {
    final path = chamferPath((Offset.zero & s).deflate(1.5), 6);
    const cold = Color(0xff100e17);
    final base = active ? Color.lerp(cold, c, 0.3)! : Color.lerp(cold, const Color(0xff3a2430), heat.value)!;
    canvas.drawPath(path, Paint()..color = Color.lerp(base, Nf.ember, 0.35 * flare.value)!);
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = active ? 2.5 : 2
        ..color = active ? Nf.ember : Color.lerp(_ink, const Color(0xff9a6240), heat.value)!,
    );
  }

  @override
  bool shouldRepaint(_TilePlate old) => old.c != c || old.active != active || old.heat != heat || old.flare != flare;
}

/// The chosen entry: its figure in the window, its text beside it.
class _Page extends StatelessWidget {
  final String id;
  final bool compact, narrow, winter;
  final ValueChanged<String> onSelect;
  const _Page(this.id, {super.key, required this.compact, required this.narrow, required this.winter, required this.onSelect});

  Color get _accent => winter ? const Color(0xff9eeaff) : const Color(0xffe0a366);

  @override
  Widget build(BuildContext context) {
    final c = _colorOf(id);
    final kind = _kindOf(id);
    final head = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          _nameOf(id),
          style: Nf.display(size: compact ? 28 : (narrow ? 32 : 42), weight: FontWeight.w900, color: Color.lerp(c, const Color(0xfffff4e0), 0.5)!)
              .copyWith(height: 1, shadows: const [Shadow(color: _ink, offset: Offset(0, 2))]),
        ),
        const SizedBox(height: Nf.s1),
        Text(_tagFor(id), style: Nf.ui(size: compact ? Nf.fsSm : Nf.fsMd, color: Nf.muted)),
        const SizedBox(height: Nf.s2),
        Wrap(spacing: Nf.s1, runSpacing: Nf.s1, children: [for (final t in _traits(id)) _Chip(t, c)]),
      ],
    );
    final text = [
      SizedBox(height: compact ? Nf.s2 : Nf.s4),
      ...switch (kind) {
        CodexKind.enemy => _enemyBody(id, _idOf(id), c),
        CodexKind.hero => _heroBody(_idOf(id), c),
        CodexKind.weapon => _weaponBody(_idOf(id), c),
      },
    ];
    Widget window(double w, double h) => _Window(id, size: Size(w, h), color: c, winter: winter);
    final Widget page;
    if (narrow) {
      page = ListView(
        padding: const EdgeInsets.fromLTRB(Nf.s3, 0, Nf.s3, Nf.s4),
        children: [
          Row(
            children: [
              window(136, 190),
              const SizedBox(width: Nf.s3),
              Expanded(child: head),
            ],
          ),
          ...text,
        ],
      );
    } else {
      page = LayoutBuilder(
        builder: (context, box) {
          // the window takes what the text can spare
          final w = compact ? 148.0 : (box.maxWidth * 0.37).clamp(190.0, 310.0);
          final h = math.min(box.maxHeight - (compact ? 8 : 24), w * 1.75);
          return Row(
            children: [
              window(w, h),
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(compact ? Nf.s2 : Nf.s4, compact ? Nf.s2 : Nf.s4, compact ? Nf.s3 : Nf.s5, compact ? Nf.s2 : Nf.s4),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [head, ...text]),
                  ),
                ),
              ),
            ],
          );
        },
      );
    }
    final simple = Nf.simple(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: Nf.still(context) ? 1 : 0, end: 1),
      duration: Duration(milliseconds: simple ? 110 : 240),
      curve: Curves.easeOutCubic,
      builder: (context, k, child) => simple ? Kindled(alpha: 0.4 + 0.6 * k, child: child) : Kindled(light: 0.3 + 0.7 * k, child: child),
      child: RepaintBoundary(child: page),
    );
  }

  List<String> _traits(String key) {
    final id = _idOf(key);
    return switch (_kindOf(key)) {
      CodexKind.enemy => codexEntries[id]?.traits ?? const [],
      CodexKind.hero => [characterDefs[id]!.ability.name, 'Cooldown ${jsNum(characterDefs[id]!.ability.cd)}s'],
      CodexKind.weapon => [for (final e in weaponDefs[id]!.evos) e.name],
    };
  }

  Widget _prose(String text) => Text(text, style: Nf.ui(size: compact ? Nf.fsMd : Nf.fsMd + 1, height: 1.4));

  /// A tinted box with a label, for tips, abilities and evolutions.
  Widget _callout(String label, Color c, List<Widget> body) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(Nf.s3),
        decoration: ShapeDecoration(color: Nf.mix(c, 0.07), shape: Nf.chamfer(Nf.rMd, color: Nf.mix(c, 0.4))),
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
      onTap: () => onSelect(key),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Container(
          margin: const EdgeInsets.only(top: Nf.s1),
          padding: const EdgeInsets.symmetric(horizontal: Nf.s2, vertical: Nf.s1),
          decoration: ShapeDecoration(color: const Color(0xff0f0d16), shape: Nf.chamfer(Nf.rSm, color: Nf.mix(c, 0.4))),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            CodexFigure(_kindOf(key), _idOf(key), size: const Size.square(32)),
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
            Text('›', style: Nf.ui(size: Nf.fsLg, color: _accent)),
          ]),
        ),
      ),
    );
  }

  List<Widget> _enemyBody(String key, String id, Color c) {
    final d = enemyDefs[id]!;
    final entry = codexEntries[id];
    final peers = [for (final k in _chapters[_chapterOf(key)].ids) enemyDefs[_idOf(k)]!];
    double max(double Function(EnemyDef e) f) => peers.map(f).reduce(math.max);
    return [
      StatBar('Health', d.hp, max((e) => e.hp), c, format: jsNum),
      StatBar('Damage', d.dmg, max((e) => e.dmg), c, format: jsNum),
      StatBar('Speed', d.speed, max((e) => e.speed), c, format: jsNum),
      StatBar('XP', d.xp, max((e) => e.xp), c, format: jsNum),
      const SizedBox(height: Nf.s4),
      const NfLabel('Behaviour'),
      const SizedBox(height: Nf.s2),
      _prose(entry?.text ?? ''),
      for (final (i, text) in (entry?.phases ?? const <String>[]).indexed) _phase(id, i, text, c),
      if (entry != null && entry.tip.isNotEmpty) ...[
        const SizedBox(height: Nf.s4),
        _callout('How to survive', _accent, [Text(entry.tip, style: Nf.ui(size: Nf.fsSm, height: 1.5))]),
      ],
    ];
  }

  /// One phase of a boss: what it looks like by then, and what it does.
  Widget _phase(String id, int i, String text, Color c) => Padding(
        padding: const EdgeInsets.only(top: Nf.s3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CodexFigure(CodexKind.enemy, id, size: Size.square(compact ? 52 : 68), winter: winter, phase: i),
            const SizedBox(width: Nf.s3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${const ['I', 'II', 'III'][i]}  ${bossScripts[id]!.phases[i].name}',
                    style: Nf.display(size: compact ? 16 : 18, weight: FontWeight.w700, color: Color.lerp(c, Colors.white, 0.4)!),
                  ),
                  Text(text, style: Nf.ui(size: Nf.fsSm, height: 1.4)),
                ],
              ),
            ),
          ],
        ),
      );

  List<Widget> _heroBody(String id, Color c) {
    final d = characterDefs[id]!;
    final heroes = characterDefs.values;
    double max(double Function(CharacterDef h) f) => heroes.map(f).reduce(math.max);
    final line = Nf.ui(size: Nf.fsSm, height: 1.5);
    return [
      StatBar('Health', d.hp, max((h) => h.hp), c, format: jsNum),
      StatBar('Speed', d.speed, max((h) => h.speed), c, format: jsNum),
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
      _link(_key(CodexKind.weapon, d.weapon), weaponDefs[d.weapon]!.desc),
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
      StatBar('Damage', w.base['dmg']!, max((w) => w.base['dmg']!), c, format: jsNum),
      StatBar('Rate', rate(w), max(rate), c, text: '${(rate(w) * 10).round() / 10}/s', format: jsNum),
      if (amount > 0) StatBar('Count', amount, max((w) => w.base['amount']!), c, format: jsNum),
      const SizedBox(height: Nf.s4),
      const NfLabel('How it works'),
      const SizedBox(height: Nf.s2),
      _prose(w.desc),
      for (final e in w.evos) ...[
        const SizedBox(height: Nf.s3),
        _callout('Evolution · ${e.name}', _accent, [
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
        for (final h in users) _link(_key(CodexKind.hero, h), characterDefs[h]!.title),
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
    padding: const EdgeInsets.symmetric(horizontal: Nf.s2, vertical: 1),
    decoration: ShapeDecoration(color: Color.lerp(_ink, c, 0.26), shape: Nf.chamfer(Nf.rSm, color: _ink, width: 1.5)),
    child: Text(text, style: Nf.display(size: 15, weight: FontWeight.w500, color: const Color(0xfff0e6d2))),
  );
}

/// A pointed chapel window with the entry standing on its sill, in front of a
/// moon of the entry's own colour.
class _Window extends StatelessWidget {
  final String id;
  final Size size;
  final Color color;
  final bool winter;
  const _Window(this.id, {required this.size, required this.color, required this.winter});

  /// The sill's height from the bottom, as a share of the window.
  static const _sill = 0.13;

  @override
  Widget build(BuildContext context) {
    final weapon = _kindOf(id) == CodexKind.weapon;
    final w = size.width * (weapon ? 0.5 : 0.76), h = size.height * (weapon ? 0.3 : 0.54);
    return SizedBox.fromSize(
      size: size,
      child: CustomPaint(
        painter: _WindowPainter(color, winter),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            // weapons hang in front of the moon, everyone else stands
            padding: EdgeInsets.only(bottom: size.height * (weapon ? 0.36 : _sill - 0.02)),
            child: CodexFigure(_kindOf(id), _idOf(id), size: Size(w, h), winter: winter),
          ),
        ),
      ),
    );
  }
}

class _WindowPainter extends CustomPainter {
  final Color color;
  final bool winter;
  const _WindowPainter(this.color, this.winter);

  @override
  void paint(Canvas c, Size s) {
    final cx = s.width / 2, k = s.width / 280;
    final hw = s.width * 0.38, sill = s.height * (1 - _Window._sill), spring = s.height * 0.36, apex = s.height * 0.05;
    Path arch(double grow, double base) => Path()
      ..moveTo(cx - hw - grow, base)
      ..lineTo(cx - hw - grow, spring)
      ..quadraticBezierTo(cx - (hw + grow) * 0.94, (spring + apex) / 2 - hw * 0.18 - grow * 0.4, cx, apex - grow * 1.3)
      ..quadraticBezierTo(cx + (hw + grow) * 0.94, (spring + apex) / 2 - hw * 0.18 - grow * 0.4, cx + hw + grow, spring)
      ..lineTo(cx + hw + grow, base)
      ..close();
    final ink = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..strokeWidth = math.max(2.5, 5 * k)
      ..color = _ink;
    final stone = winter ? const Color(0xff5d7598) : const Color(0xff575070);
    final frame = arch(s.height * 0.036, sill + 2);
    c.drawPath(frame, Paint()..color = stone);
    c.drawPath(frame, ink);
    // joints between the dressed stones
    final joint = Paint()
      ..strokeWidth = math.max(1.2, 2 * k)
      ..color = _ink.withValues(alpha: 0.7);
    for (final side in [-1.0, 1.0]) {
      for (var y = spring + 6; y < sill; y += (sill - spring) / 5) {
        c.drawLine(Offset(cx + side * hw, y), Offset(cx + side * (hw + s.height * 0.036), y + 1), joint);
      }
    }
    final open = arch(0, sill);
    c.save();
    c.clipPath(open);
    final sky = Rect.fromLTRB(cx - hw, apex, cx + hw, sill);
    c.drawRect(
      sky,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: winter ? const [Color(0xff1f3a58), Color(0xff7fa6c6)] : const [Color(0xff211f3d), Color(0xff645b86)],
        ).createShader(sky),
    );
    final moon = Offset(cx, s.height * 0.46);
    for (final (r, a) in [(1.02, 0.16), (0.8, 0.22), (0.58, 0.34)]) {
      c.drawCircle(moon, hw * r, Paint()..color = color.withValues(alpha: a));
    }
    // bare trees at both sides, leaning away from the light
    final wood = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..color = winter ? const Color(0xff1c3350) : const Color(0xff1b1830);
    void limb(double x, double y, double len, double a, double w, int depth) {
      final ex = x + math.cos(a) * len, ey = y + math.sin(a) * len;
      c.drawLine(Offset(x, y), Offset(ex, ey), wood..strokeWidth = w);
      if (depth == 0) return;
      limb(ex, ey, len * 0.7, a - 0.42, w * 0.6, depth - 1);
      limb(ex, ey, len * 0.6, a + 0.5, w * 0.6, depth - 1);
    }

    for (final (x, len, a) in [(-0.86, 0.17, -1.75), (0.9, 0.2, -1.35), (-0.56, 0.1, -1.5), (0.6, 0.09, -1.65)]) {
      limb(cx + hw * x, sill + 4, s.height * len, a, 7 * k, 4);
    }
    c.restore();
    c.drawPath(open, ink);
    // the sill, lit along its upper edge
    final slab = Rect.fromLTRB(cx - hw - 24 * k, sill, cx + hw + 24 * k, sill + s.height * 0.075);
    c.drawRect(slab, Paint()..color = stone);
    c.drawRect(Rect.fromLTWH(slab.left, slab.top, slab.width, slab.height * 0.34), Paint()..color = winter ? const Color(0xffdcebf8) : const Color(0xff7a7096));
    c.drawRect(slab, ink);
  }

  @override
  bool shouldRepaint(_WindowPainter old) => old.color != color || old.winter != winter;
}

/// Pixels of a rendered enemy figure, for tests.
@visibleForTesting
Future<Uint8List?> codexPortraitBytes(String id, {bool winter = false}) async {
  final sheet = offscreen(160, 160, (g) => drawCodexFigure(g.canvas, CodexKind.enemy, id, const Size.square(160), winter: winter));
  final b = await sheet.image.toByteData(format: ui.ImageByteFormat.png);
  sheet.dispose();
  return b?.buffer.asUint8List();
}
