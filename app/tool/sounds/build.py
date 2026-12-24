#!/usr/bin/env python3
"""Builds the game's sound effects (assets/sounds/*.ogg) from field recordings.

    python3 tool/sounds/build.py [name ...]      # from app/, needs numpy and ffmpeg

Every source is a CC0 recording (see SOURCES), downloaded once into
.dart_tool/sounds. Keep the recordings close and dry. Use short, quiet
attacks for repeated sounds and distinct materials for major events.
"""

import subprocess
import sys
import urllib.request
import zipfile
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

import numpy as np

SR = 44100
APP = Path(__file__).resolve().parents[2]
OUT = APP / 'assets/sounds'
CACHE = APP / '.dart_tool/sounds'

OGA = 'https://opengameart.org/sites/default/files/'
SOURCES = {  # pack: (file, page), all CC0
    'rpg': ('80-CC0-RPG-SFX_0.zip', '80-cc0-rpg-sfx'),
    'creature': ('80-CC0-creature-SFX_0.zip', '80-cc0-creature-sfx'),
    'wood': ('100-CC0-wood-metal-SFX.zip', '100-cc0-metal-and-wood-sfx'),
    'sfx': ('sfx_100_v2.zip', '100-cc0-sfx-2'),
    'sword': ('sword_-_starninjas_1.zip', '20-sword-sound-effects-attacks-and-clashes'),
    'gear': ('weapons-apparel.zip', 'fantasy-weapons-and-apparel-sfx-library'),
    'bones': ('bones_rattle.zip', 'bones-rattle'),
    'roar': ('monster_roar.wav', 'cc0-deep-monster-roar'),
    'meat': ('rippingintomeat_0.mp3', 'ripping-into-meat'),
    'blast': ('Chunky%20Explosion.mp3', 'chunky-explosion'),
}


# --- signal tools -----------------------------------------------------------

_clips = {}


def fetch(pack):
    """The pack's file, or its folder once unpacked."""
    file = SOURCES[pack][0]
    local = CACHE / file.replace('%20', '_')
    if not local.exists():
        CACHE.mkdir(parents=True, exist_ok=True)
        req = urllib.request.Request(OGA + file, headers={'User-Agent': 'Mozilla/5.0'})
        local.write_bytes(urllib.request.urlopen(req, timeout=60).read())
    if local.suffix != '.zip':
        return local
    folder = CACHE / pack
    if not folder.exists():
        zipfile.ZipFile(local).extractall(folder)
    return folder


def source(ref):
    """'pack/name' (or 'pack' for a single file) as mono samples."""
    if ref in _clips:
        return _clips[ref]
    pack, _, name = ref.partition('/')
    path = fetch(pack)
    if path.is_dir():
        found = [p for p in path.rglob('*') if p.stem in (name, 'sfx100v2_' + name) and '__MACOSX' not in p.parts]
        assert len(found) == 1, f'{ref}: {found}'
        path = found[0]
    raw = subprocess.run(['ffmpeg', '-nostdin', '-loglevel', 'error', '-i', path, '-ac', '1', '-ar', str(SR), '-f', 'f32le', '-'],
                         capture_output=True, check=True).stdout
    x = np.frombuffer(raw, np.float32).astype(np.float64)
    env = np.convolve(np.abs(x), np.ones(220) / 220, 'same')
    if name:  # without the silence around it
        on = np.flatnonzero(env > env.max() * 0.03)
        x = x[max(0, on[0] - 100):on[-1] + 1]
    _clips[ref] = x
    return x


def band(x, lo=0, hi=0, slope=2):
    n = len(x) + 4096
    f = np.fft.rfftfreq(n, 1 / SR)
    g = np.ones(len(f))
    if hi:
        g /= np.sqrt(1 + (f / hi) ** (2 * slope))
    if lo:
        g *= np.sqrt((f / lo) ** (2 * slope) / (1 + (f / lo) ** (2 * slope)))
    return np.fft.irfft(np.fft.rfft(x, n) * g, n)[:len(x)]


def loudness(x):
    """Loudest 50 ms after K-weighting (ITU-R BS.1770, as magnitudes)."""
    x = np.atleast_2d(x)
    n = x.shape[1] + 4096
    f = np.fft.rfftfreq(n, 1 / SR)
    k = 1 + 0.585 / (1 + (1500 / np.maximum(f, 1)) ** 4)
    k *= f ** 2 / (f ** 2 + 38 ** 2)
    y = np.fft.irfft(np.fft.rfft(x, n) * k, n)[:, :x.shape[1]]
    w = SR // 20
    c = np.concatenate([[0], np.cumsum((y ** 2).mean(0))])
    if len(c) <= w:
        return np.sqrt(c[-1] / w)
    return np.sqrt((c[w:] - c[:-w]).max() / w)


def clip(ref, gain=1, at=0, speed=1, start=0, dur=None, lo=40, hi=0, fin=0.002, fout=0.08, rev=False):
    """A piece of a recording. [speed] below 1 makes it longer, deeper and
    duller, like a slowed down tape. [start] and [dur] are in source and final
    seconds. All pieces are equally loud before [gain]."""
    x = source(ref)[int(start * SR):]
    if dur:
        x = x[:int(dur * speed * SR) + 2]
    if speed != 1:
        if speed > 1:
            x = band(x, hi=SR * 0.45 / speed, slope=6)
        x = np.interp(np.arange(0, len(x) - 1, speed), np.arange(len(x)), x)
    x = band(x, lo, hi)
    if rev:
        x = x[::-1].copy()
    a, b = int(min(fin * SR, len(x) / 2)), int(min(fout * SR, len(x) / 2))
    x[:a] *= np.sin(np.linspace(0, np.pi / 2, a)) ** 2
    x[len(x) - b:] *= np.cos(np.linspace(0, np.pi / 2, b)) ** 2
    return at, x * gain / (loudness(x) + 1e-9)


def mix(*parts):
    n = max(int(at * SR) + len(x) for at, x in parts)
    out = np.zeros(n)
    for at, x in parts:
        out[int(at * SR):int(at * SR) + len(x)] += x
    return out


def heavy(x, drive=1.5):
    """Presses the peaks down: more weight, more grit."""
    p = np.abs(x).max()
    return np.tanh(x / p * drive) * p


# --- the instruments of the night -------------------------------------------

def drum(at=0, gain=1.0, size=1.0):
    """A war drum: wood blows slowed down until they are hide and barrel."""
    return at, heavy(mix(
        clip('wood/wood_hit_09', 1, speed=0.62 / size, hi=1900, fout=0.2),
        clip('sfx/wood_hit_01', 0.8, 0.004, speed=0.42 / size, hi=420, fout=0.25),
        clip('wood/wood_slam_04', 0.25, speed=0.95, hi=6200),
    ), 2) * gain


def fire(name, gain=1.0, at=0, dur=0.4, speed=0.95, hi=8000, fin=0.02):
    return clip(f'rpg/spell_fire_0{name}', gain, at, speed, dur=dur, lo=90, hi=hi, fin=fin, fout=dur * 0.6)


def chain(i=1, gain=1.0, at=0, speed=0.95, dur=0.5, hi=8500):
    return clip(f'rpg/chain_0{i}', gain, at, speed, dur=dur, lo=250, hi=hi, fout=dur * 0.5)


FLESH = [2.7, 3.5, 12.7, 14.8, 16.75, 17.7]


def flesh(i, gain=1.0, at=0, dur=0.2, hi=7600):
    return clip('meat', gain, at, 0.95, start=FLESH[i % 6], dur=dur, lo=90, hi=hi, fout=dur * 0.6)


def rubble(i=1, gain=1.0, at=0, dur=0.6, speed=0.92, hi=7600):
    return clip(f'rpg/stones_0{i}', gain, at, speed, dur=dur, lo=100, hi=hi, fout=dur * 0.6)


# --- the sounds: loudness (dB), takes, recipe -------------------------------

def swing(i):
    return mix(
        clip(f'sfx/air_0{[1, 2, 3, 1][i]}', 0.46, speed=[0.96, 0.88, 0.72, 0.79][i], dur=0.14, lo=100, hi=3900, fin=0.02, fout=0.08),
        clip(f'sword/sword.{[3, 6, 4, 7][i]}', 0.34, 0.015, 0.91, dur=0.15, lo=160, hi=4800, fin=0.01, fout=0.08),
    )


def bolt(i):
    return mix(
        clip(['wood/wood_hit_09', 'sfx/hit_02', 'wood/wood_hit_08'][i], 1, dur=0.11, hi=3900),
        clip(f'wood/wood_cracking_0{i + 1}', 0.6, 0.012, dur=0.12, hi=6200),
        fire([6, 4, 3][i], 0.24, 0.01, 0.12, fin=0.003),
    )


def arrow(i):
    return mix(
        clip(['sfx/hit_02', 'wood/wood_hit_08', 'sfx/hit_01'][i], 0.8, speed=[1.0, 0.95, 1.05][i], hi=4550, dur=0.1),
        clip('wood/wood_hit_05', 0.55, 0.032, speed=1.1, dur=0.085),
        clip('gear/quiver-leather-squeeze-05', 0.6, speed=1.1, dur=0.1, hi=7700),
    )


def zap(i):
    return mix(
        clip('wood/wood_breaking_02', 0.8, speed=[0.88, 0.91, 0.85][i], dur=0.28, lo=150, hi=10500, fout=0.18),
        clip(f'wood/wood_cracking_0{i + 1}', 0.5, 0.03, 0.86, hi=9100),
        clip('sfx/thunder_01', 0.55, speed=[1.5, 1.35, 1.65][i], start=0.24, dur=0.32, hi=3150, fout=0.26),
    )


def frost(i):
    return mix(
        clip(f'sfx/glass_0{[2, 3, 6][i]}', 0.8, 0.01, 0.9, dur=0.18, hi=6800),
        clip('wood/wood_breaking_02', 1, speed=[0.89, 0.97, 1.08][i], dur=0.13, hi=6100),
    )


def nova(i):
    return mix(
        drum(0, 0.9, [0.85, 1][i]),
        clip(f'wood/metal_sheet_0{[5, 4][i]}', 0.52, 0.015, 0.89, dur=0.21, hi=4700),
    )


def deploy(i):
    return mix(
        clip('wood/wood_slam_04', 0.9, speed=[0.95, 0.92][i], hi=5250),
        clip('wood/metal_close_01', 0.5, 0.07, [0.88, 0.9][i], dur=0.25, hi=7700),
        clip('rpg/lock_02', 0.4, 0.17, 0.88, hi=7700),
    )


def hit(i):
    blow = ['wood/wood_hit_09', 'sfx/hit_02', 'sfx/wood_hit_02', 'rpg/misc_02', 'wood/wood_hit_08'][i]
    return mix(clip(blow, 1, speed=0.95, dur=0.1, hi=2275, fout=0.07), flesh(i, 0.55, 0, 0.09, 4550))


def kill(i):
    return mix(
        flesh(i, 0.48, 0, 0.15, 5250),
        clip(f'bones/{[0, 2, 3, 5, 8][i]}', 0.74, 0.01, 0.84, hi=6100),
        clip(f'bones/{[4, 6, 1, 0, 2][i]}', 0.25, 0.07, 0.82, hi=6650),
        clip('wood/wood_hit_05', 0.64, 0.01, 0.88, hi=3800),
    )


def gem(i):
    return mix(
        clip(f'rpg/item_gem_0{[3, 1, 2, 3][i]}', 0.8, speed=[0.88, 0.91, 0.83, 0.85][i], dur=0.13, lo=200, hi=7000, fout=0.09),
    )


def coin(i):
    return clip(f'rpg/item_coins_0{i + 1}', 1, speed=[0.88, 0.91, 0.87][i], dur=0.32, lo=200, hi=9100, fout=0.2)[1]


def dash(i):
    return mix(
        clip(f'gear/boots-leather-jump-0{i + 1}', 0.7, speed=0.94, dur=0.3, hi=4900, fout=0.2),
        clip('sfx/air_03', 1, speed=0.78 - 0.03 * i, dur=0.16, lo=120, hi=4550, fin=0.025, fout=0.1),
    )


def ability(i):
    return mix(
        drum(0, 1),
        fire(6, 0.38, 0.02, 0.23, 0.9, 5100),
        clip('rpg/spell_01', 0.6, 0.08, 0.86, hi=5250, fout=0.3),
        clip('rpg/creature_roar_01', 0.4, 0.1, 0.88, hi=2100),
    )


def pickup(i):
    return mix(
        clip('gear/quiver-leather-squeeze-05', 0.7, speed=0.92, dur=0.3, hi=6300),
        clip('rpg/item_wood_02', 0.7, 0.09, 0.88, hi=5250),
        clip('gear/belt-buckle-01', 0.35, 0.13, 0.86, hi=7700),
    )


def hurt(i):
    return mix(
        clip('wood/wood_hit_09', 1, speed=[0.88, 0.86, 0.89][i], hi=2450, fout=0.15),
        flesh(i + 2, 0.7, 0.01, 0.26, 7000),
        chain(1 + i % 2, 0.3, 0.02, 0.82, 0.3, 9100),
        clip('wood/metal_sheet_05', 0.3, 0, 0.88, dur=0.25, hi=5250),
    )


def death(i):
    return mix(
        clip('wood/metal_slam_01', 0.55, 0.65, 0.8),
        drum(0, 1.2, 0.8),
        clip('rpg/creature_die_01', 0.8, 0.05, 0.91, hi=3150, fout=0.3),
        flesh(3, 0.4, 0.02, 0.3),
        clip('wood/wood_falling_03', 0.4, 0.62, 0.86, hi=3850),
        chain(3, 0.25, 0.66, 0.81, 0.9, 7700),
    )


def explode(i):
    return mix(
        clip('blast', 1, speed=[0.95, 0.94, 1.1][i], dur=0.4, hi=3850, fout=0.25),
        clip('wood/wood_hit_09', 0.7, speed=0.82, hi=1400, fout=0.2),
        rubble(i + 1, 0.4, 0.05, 0.31, 0.84, 5950),
    )


def warn(i):
    def beat(at, g):
        return [
            drum(at, 0.8 * g, 1.2),
            clip('wood/metal_sheet_05', 0.5 * g, at, 0.88, hi=6300),
            clip('gear/sword-knife-clash-04', 0.7 * g, at, 0.96, dur=0.28, fout=0.15),
        ]
    return mix(*beat(0, 0.8), *beat(0.17, 1))


def wave(i):
    return mix(
        clip('gear/seax-unsheathe-01', 0.85, speed=0.95),
        drum(0.32, 1),
        clip('gear/sword-knife-clash-12', 0.62, 0.32, 0.88),
        chain(2, 0.24, 0.36),
    )


def boss(i):
    return heavy(mix(
        drum(0, 1.1, 0.8), drum(0.55, 0.7), drum(0.78, 0.8), drum(1.15, 1.2, 0.8),
        clip('roar', 1, 0.3, 0.92, start=0.1, dur=3, hi=5250, fin=0.12, fout=1.6),
        clip('creature/monster_07', 0.45, 0.4, 0.86, hi=4200, fout=0.4),
    ))


def phase(i):
    return heavy(mix(
        drum(0, 1.1, 0.8),
        clip('rpg/creature_roar_02', 1, 0.04, 0.88, hi=5250, fout=0.35),
        clip('rpg/creature_roar_03', 0.5, 0.1, 0.84, hi=4900, fout=0.5),
        rubble(3, 0.4, 0.08, 1.0, 0.83, 5600),
        clip('blast', 0.6, 0, 0.94, dur=1.2, hi=2450, fout=0.9),
    ))


def wardbreak(i):
    return mix(
        clip('wood/wood_breaking_01', 0.6, 0, 0.84, dur=0.4, hi=7000),
        clip('sfx/glass_02', 0.6, 0, 0.82, hi=9100),
        clip('sfx/glass_03', 0.5, 0.09, 0.8, hi=7700),
        clip('sfx/glass_06', 0.35, 0.22, 0.79, hi=7000),
        rubble(2, 0.45, 0.1, 0.8, 0.83, 6650),
        clip('sfx/thunder_01', 0.6, 0, 1.2, start=0.15, dur=0.6, hi=2450, fout=0.4),
    )


def growl(i):
    ref = ['rpg/creature_monster_04', 'rpg/creature_monster_03', 'creature/monster_07'][i]
    return clip(ref, 1, speed=0.88, dur=0.72, lo=65, hi=3600, fin=0.045, fout=0.23)[1]


def windup(i):
    return mix(
        clip(f'gear/sword-knife-clash-0{[4, 6, 8][i]}', 0.62, dur=0.25, hi=6200),
        drum(0.095, 0.85, 0.87),
    )


def levelup(i):
    return mix(
        clip('gear/sword-knife-clash-08', 1, 0.2, 0.92),
        drum(0.2, 0.8),
        clip('gear/knife-unsheathe-01', 0.65, 0, 0.95, dur=0.56, fout=0.14),
        chain(2, 0.2, 0.22, 0.83, 0.5),
    )


def chest(i):
    return mix(
        clip('wood/lock_open_01', 0.7, 0, 0.92, hi=8400),
        chain(3, 0.4, 0.3, 0.83, 0.9),
        drum(0.62, 0.7),
        fire(5, 0.5, 0.6, 1.2, 0.88, 6300),
    )


def victory(i):
    return mix(
        clip('gear/seax-unsheathe-01', 0.8, 0.25),
        clip('gear/sword-knife-clash-15', 1, 0.84),
        clip('rpg/item_coins_04', 0.58, 0.93),
        drum(0, 0.8), drum(0.42, 0.9), drum(0.84, 1.2, 0.8),
        clip('rpg/creature_die_01', 0.5, 0, 0.86, hi=2100, fout=0.5),
        chain(3, 0.32, 0.88, 0.94, 0.65),
    )


def chestland(i):
    return mix(
        clip('wood/wood_slam_03', 0.8, 0, 0.88, hi=4550),
        clip('sfx/wood_hit_01', 1, 0.01, 0.83, hi=1750, fout=0.2),
        chain(2, 0.35, 0.03, 0.82, 0.45, 9100),
        rubble(1, 0.25, 0.04, 0.4),
    )


def chestrattle(i):
    return mix(
        clip(['wood/wood_slam_02', 'wood/wood_hit_04', 'wood/wood_slam_01'][i], 0.9, 0, 0.92, hi=5600),
        clip('wood/wood_hit_08', 0.7, 0.09, 0.91 + 0.05 * i, hi=3500),
        chain(1 + i, 0.4, 0.02, 0.84, 0.35),
    )


def chestopen(i):
    return mix(
        clip('rpg/item_coins_04', 0.75, 0.22),
        clip('wood/wood_breaking_01', 0.6, 0, 0.86, hi=7000),
        clip('wood/wood_slam_03', 0.7, 0.02, 0.88, hi=4550),
        drum(0.02, 1),
        chain(3, 0.3, 0.06, 0.83, 0.9),
        fire(4, 0.8, 0.05, 1.3, 0.88, 7000),
    )


def lever(i):
    return mix(
        chain(1, 0.5, 0, 0.88, 0.3),
        clip('rpg/lock_01', 0.5, 0.02, 0.88, dur=0.25, hi=7700),
        clip('wood/metal_slam_01', 1, 0.24, 0.92, hi=4900, fout=0.15),
    )


def tick(i):
    return clip(['wood/wood_hit_05', 'wood/wood_hit_08', 'rpg/wood_03', 'wood/wood_hammer_02'][i], 1, speed=0.95, dur=0.055, lo=120, hi=5250, fout=0.035)[1]


def reel(i):
    return mix(
        clip('wood/wood_slam_04', 1, 0, 0.94 - 0.06 * i, hi=4200),
        clip('wood/metal_close_01', 0.45, 0.01, 0.86, dur=0.25, hi=6650),
    )


def reelrare(i):
    return mix(
        clip('gear/belt-buckle-01', 0.8),
        clip('rpg/item_coins_03', 0.6, 0.02, 0.88, hi=8400),
        fire(7, 0.6, 0, 0.5, 0.94),
    )


def jackpot(i):
    return mix(
        clip('rpg/item_coins_01', 0.95, 0.44),
        clip('rpg/item_coins_03', 0.85, 1.03),
        drum(0, 1.2, 0.8), drum(0.5, 0.8), drum(0.75, 1),
        clip('rpg/item_coins_04', 0.55, 0.15, 0.88, hi=8400, fout=0.8),
        clip('rpg/item_coins_02', 0.4, 0.8, 0.84, hi=7700, fout=0.5),
        fire(3, 0.7, 0.02, 2, 0.83, 6650),
    )


def select(i):
    return mix(
        clip('rpg/lock_02', 0.7, 0, 0.89, hi=7000),
        clip('wood/wood_hit_09', 0.7, 0, 0.94, hi=2100, dur=0.12),
    )


SOUNDS = {
    'select': (-24, 1, select),
    # weapon fire: all heroes equally loud
    'swing': (-27, 4, swing), 'bolt': (-28, 3, bolt), 'arrow': (-27, 3, arrow), 'zap': (-27, 3, zap),
    'frost': (-28, 3, frost), 'nova': (-27, 2, nova), 'deploy': (-27, 2, deploy),
    # heard all the time
    'hit': (-26, 5, hit), 'kill': (-25, 5, kill), 'gem': (-35, 4, gem), 'coin': (-29, 3, coin),
    # the player
    'dash': (-27, 2, dash), 'ability': (-20, 1, ability), 'pickup': (-23, 1, pickup),
    'hurt': (-18, 3, hurt), 'death': (-17, 1, death),
    # the night
    'explode': (-24, 3, explode), 'warn': (-19, 1, warn), 'wave': (-21, 1, wave), 'boss': (-17, 1, boss),
    'phase': (-18, 1, phase), 'wardbreak': (-20, 1, wardbreak), 'windup': (-22, 3, windup), 'growl': (-23, 3, growl),
    # good news
    'levelup': (-20, 1, levelup), 'chest': (-20, 1, chest), 'victory': (-18, 1, victory),
    # the chest screen
    'chestland': (-20, 1, chestland), 'chestrattle': (-24, 3, chestrattle), 'chestopen': (-19, 1, chestopen),
    'lever': (-23, 1, lever), 'tick': (-32, 4, tick), 'reel': (-23, 2, reel), 'reelrare': (-21, 1, reelrare),
    'jackpot': (-18, 1, jackpot),
}


def render(name, i):
    level, _, recipe = SOUNDS[name]
    x = np.atleast_2d(recipe(i))
    # nothing below what speakers can play, and no dead air at the end
    x = np.array([band(c, lo=45) for c in x])
    loud = np.flatnonzero(np.abs(x).max(0) > np.abs(x).max() * 0.002)
    x = x[:, :loud[-1] + 1]
    n = min(x.shape[1] // 4, SR // 8)
    x[:, -n:] *= np.linspace(1, 0, n) ** 2
    x[:, :44] *= np.linspace(0, 1, 44)
    x *= 10 ** (level / 20) / loudness(x)
    peak = np.abs(x).max()
    return x if peak < 0.85 else x * 0.85 / peak


def build(job):
    name, i = job
    x = render(name, i)
    subprocess.run(['ffmpeg', '-nostdin', '-y', '-loglevel', 'error', '-f', 'f32le', '-ar', str(SR), '-ac', str(x.shape[0]), '-i', '-',
                    '-c:a', 'libvorbis', '-q:a', '3', '-map_metadata', '-1', '-fflags', '+bitexact', '-flags:a', '+bitexact',
                    OUT / f'{name}_{i}.ogg'], input=x.T.astype(np.float32).tobytes(), check=True)
    return f'{name}_{i}  {x.shape[1] / SR:.2f} s  peak {np.abs(x).max():.2f}'


def main():
    names = sys.argv[1:] or list(SOUNDS)
    OUT.mkdir(parents=True, exist_ok=True)
    for pack in SOURCES:
        fetch(pack)
    for name in names:
        for old in OUT.glob(f'{name}_*.ogg'):
            old.unlink()
    with ProcessPoolExecutor() as pool:
        for line in pool.map(build, [(n, i) for n in names for i in range(SOUNDS[n][1])]):
            print(line)


if __name__ == '__main__':
    main()
