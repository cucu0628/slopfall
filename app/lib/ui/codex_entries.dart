// Codex text, keyed by enemy id: what the enemy does, a few trait chips and a
// tip for dealing with it. Keep these in sync with the behaviours in the
// simulation (nightfall_sim systems/enemies.dart and systems/bosses/).

class CodexEntry {
  final String text;
  final List<String> traits;
  final String tip;

  /// What each phase of a boss brings; the names are in its script.
  final List<String> phases;
  const CodexEntry(this.text, this.traits, this.tip, [this.phases = const []]);
}

const Map<String, CodexEntry> codexEntries = {
  'bat': CodexEntry(
    "Fast and fragile. Arrives in flocks, zig-zags toward you and flies over obstacles.",
    ["Flying", "Flock"],
    "Area weapons and orbiting attacks clear a flock in one pass.",
  ),
  'zombie': CodexEntry(
    "A slow, sturdy walker that simply shambles toward you.",
    ["Sturdy"],
    "Easy to outpace. Just never let a crowd of them box you in.",
  ),
  'swarm': CodexEntry(
    "Tiny and weak on its own, but comes in packs of 7-11 to surround you.",
    ["Pack"],
    "Keep moving so the pack trails behind you, then sweep it with area damage.",
  ),
  'archer': CodexEntry(
    "Keeps its distance and shoots an arrow every few seconds.",
    ["Ranged"],
    "Arrows fly straight: strafe sideways, or dash in to close the gap.",
  ),
  'slime': CodexEntry(
    "A bulky blob that splits into two Slimelets when it dies.",
    ["Splits"],
    "Pop it away from other crowds so the Slimelets don't pile up.",
  ),
  'charger': CodexEntry(
    "When you get close it stops, shakes for a moment, then dashes in a straight line at high speed.",
    ["Charge"],
    "The shake is your warning. Step sideways out of its line.",
  ),
  'exploder': CodexEntry(
    "Runs at you, lights its fuse when close and blows up shortly after, hurting everything nearby.",
    ["Explodes"],
    "Kill it at range, or dash away the moment the fuse lights.",
  ),
  'ghost': CodexEntry(
    "Floats through walls. Every few seconds it fades out: while faded it cannot be hit or hurt you, and moves faster.",
    ["Flying", "Phasing"],
    "Save your burst for when it turns solid again.",
  ),
  'shaman': CodexEntry(
    "Hangs back and pulses a healing aura every 3.5 s, restoring 15% HP to nearby enemies (bosses only 1%).",
    ["Healer", "Keeps distance"],
    "Make it your first target: it undoes your damage on everything around it.",
  ),
  'slimelet': CodexEntry(
    "A small, quick slime. Pops out of dying Slimes and off the Slime King as it takes damage.",
    ["Fast"],
    "Weak alone. Any area attack mops them up.",
  ),
  'egg': CodexEntry(
    "Laid by the Brood Mother. Never moves or attacks, but hatches into 5 Swarmlings after 5 s.",
    ["Stationary", "Hatches"],
    "Break eggs within 5 seconds or face a fresh swarm.",
  ),
  'skeleton': CodexEntry(
    "Raised by the Necro Lord in a ring around it. A plain chaser, but they keep coming.",
    ["Summoned"],
    "Thin them out, but focus the Necro Lord: he keeps raising more.",
  ),
  'phylactery': CodexEntry(
    "Three of these hold the Necro Lord's soul in his second phase. As long as one stands he cannot be hurt.",
    ["Stationary", "Ward"],
    "Follow the chains and smash all three: he is left stunned and takes more damage.",
  ),
  'eyelet': CodexEntry(
    "Three small eyes keep watch over the Void Eye in its second phase. As long as one is open it cannot be hurt.",
    ["Stationary", "Ward"],
    "Close all three to leave the Void Eye stunned and taking more damage.",
  ),
  'slimeking': CodexEntry(
    "Leaps onto you and cannot be hit while airborne. Every 7% of HP he loses splits off two Slimelets.",
    ["Leap", "Goo", "Splits"],
    "The last leap of a chain winds him. That is your moment.",
    [
      "Single leaps that end in a shockwave, and globs of jelly.",
      "Leaps twice and slides across the field. Everything he touches is left covered in goo that slows you.",
      "Leaps three times, oozes goo as he walks and floods the ground around you. Escape through the splashes.",
    ],
  ),
  'necrolord': CodexEntry(
    "Keeps his distance behind rings and volleys of skulls, and raises Skeletons.",
    ["Ranged", "Summoner", "Ward"],
    "Skull rings have gaps, and every ring is turned to cover the gaps of the last.",
    [
      "Skull rings, aimed volleys and the first Skeletons.",
      "Hides behind three Soul Jars that must be smashed. Hands claw out of the ground in rows, and he steps through runes.",
      "Closes a prison of skulls around you with one way out. Steps from rune to rune, then needs a moment.",
    ],
  ),
  'broodmother': CodexEntry(
    "Skitters toward you in bursts, spits fans of webs that slow you and lays eggs that hatch into swarms.",
    ["Summoner", "Webs", "Pounce"],
    "Smash the eggs early. She lies stunned after a fall or the last pounce of a chain.",
    [
      "Webs, eggs and a single pounce.",
      "Pulls taut strands through where you stand. Climbs out of sight and drops on her shadow.",
      "Sprays pools of venom, drops twice in a row and pounces three times.",
    ],
  ),
  'golem': CodexEntry(
    "Slow but hits hard: a straight charge, a ground slam with a shockwave, and boulders thrown where you are heading.",
    ["Charge", "Slam", "Boulders"],
    "Stand behind a rock, wall or tree when he charges. Crashing into it stuns him.",
    [
      "One charge, one shockwave, a few boulders.",
      "Fissures run out from under him, then again in between. Further shockwaves have an opening to step through.",
      "His molten core lies bare: he walks on lava, and burning rocks rain down and leave it everywhere.",
    ],
  ),
  'wyrm': CodexEntry(
    "A serpent that weaves around you; its whole body hurts on contact. Breathes cones of ice and dives at you.",
    ["Serpent", "Ranged", "Dive"],
    "Never get pinned against its body. It lies exhausted after its rings of frost.",
    [
      "Ice breath, single dives and falling icicles.",
      "Coils around you before the middle freezes over, and sends out rings of frost with one opening each.",
      "Rows of icicles roll over you with a single hole in each. Dives three times in a row.",
    ],
  ),
  'voideye': CodexEntry(
    "Drifts around you spraying spirals of void orbs and sweeps the field with lasers.",
    ["Bullet hell", "Laser", "Ward"],
    "Move with the sweep of the laser, not against it. The eye tires after every one.",
    [
      "One spiral, one laser, bursts of orbs.",
      "Three Eyelets keep it warded until they are gone. Beams cut the ground into squares, and it blinks into your way, leaving rifts behind.",
      "Three lasers at once. It drags you in while rings roll out: aim for their openings.",
    ],
  ),
  'goldfang': CodexEntry(
    "A greedy goblin merchant who rarely replaces a boss. He never attacks, keeps just out of reach and escapes with his treasure after 25 seconds. Every third coin he drops is a fake that explodes. Catch him and his sack holds a unique weapon or perk.",
    ["Secret", "Fleeing", "Unique loot"],
    "Chase him with ranged weapons and dashes. Coins that do not fly to you are fakes.",
  ),
};
